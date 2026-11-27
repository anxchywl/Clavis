from __future__ import annotations

import hashlib
import hmac
import json
import logging
import time
from collections.abc import Iterator
from pathlib import Path
from typing import Any

import pytest
from fastapi.testclient import TestClient
from pydantic import SecretStr

from app.application.booking_service import BookingOutcome, BookingService
from app.config import Settings
from app.domain.schedule import Booking
from app.main import create_app
from tests.conftest import (
    FIREBASE_PROJECT,
    OTHER_UID,
    STUDENT_UID,
    almaty,
    bearer,
    firebase_env,
    firebase_keys,
    firebase_token,
    settings,
    slot,
)

SECRET = "test-account-events-secret"
PATH = "/internal/v1/account-events"
ISSUER = f"https://securetoken.google.com/{FIREBASE_PROJECT}"


def _settings(tmp_path: Path, **overrides: object) -> Settings:
    return settings(
        **firebase_env(
            DATABASE_PATH=str(tmp_path / "clavis.sqlite3"),
            ACCOUNT_EVENTS_SECRET=SECRET,
            **overrides,
        )
    )


@pytest.fixture
def events_client(tmp_path: Path) -> Iterator[TestClient]:
    application = create_app(_settings(tmp_path), firebase_key_source=firebase_keys())
    with TestClient(application, raise_server_exceptions=False) as client:
        yield client


def _body(**overrides: str) -> bytes:
    return json.dumps(
        {
            "id": f"deleted_{STUDENT_UID}",
            "type": "account.deleted",
            "issuer": ISSUER,
            "subject": STUDENT_UID,
            "occurredAt": "2026-09-20T16:00:00.000Z",
            **overrides,
        }
    ).encode()


def _signature(body: bytes, *, secret: str = SECRET, age: int = 0) -> str:
    sent = int(time.time()) - age
    digest = hmac.new(
        secret.encode(), f"{sent}.".encode() + body, hashlib.sha256
    ).hexdigest()
    return f"t={sent},v1={digest}"


def _send(client: TestClient, body: bytes, signature: str | None = None) -> Any:
    return client.post(
        PATH,
        content=body,
        headers={
            "Content-Type": "application/json",
            "X-Numer-Signature": signature or _signature(body),
        },
    )


def _book(client: TestClient, hour: int, key: str, uid: str = STUDENT_UID) -> str:
    response = client.post(
        "/api/v1/bookings",
        json={"slotId": slot(21, hour)},
        headers={**bearer(firebase_token(uid)), "Idempotency-Key": key},
    )
    assert response.status_code == 201, response.text
    booking_id: str = response.json()["data"]["id"]
    return booking_id


def _service(client: TestClient) -> BookingService:
    service: BookingService = client.app.state.booking_service  # type: ignore[attr-defined]
    return service


def _stored(client: TestClient, booking_id: str) -> tuple[str, str]:
    with _service(client)._store.read() as tx:  # noqa: SLF001
        booking: Booking | None = tx.booking(booking_id)
    assert booking is not None
    return booking.subject, booking.status.value


def test_a_deleted_account_releases_and_anonymises_its_bookings(
    events_client: TestClient,
) -> None:
    mine = _book(events_client, 10, "request-key-0001")
    theirs = _book(events_client, 11, "request-key-0002", OTHER_UID)

    response = _send(events_client, _body())

    assert response.status_code == 204
    assert response.content == b""
    assert _stored(events_client, mine) == ("deleted-account", "released")
    assert _stored(events_client, theirs) == (OTHER_UID, "confirmed")


def test_a_repeated_event_changes_nothing(events_client: TestClient) -> None:
    mine = _book(events_client, 10, "request-key-0001")
    assert _send(events_client, _body()).status_code == 204
    later = _book(events_client, 10, "request-key-0002", OTHER_UID)

    assert _send(events_client, _body()).status_code == 204

    assert _stored(events_client, mine) == ("deleted-account", "released")
    assert _stored(events_client, later) == (OTHER_UID, "confirmed")


def test_a_token_issued_before_deletion_cannot_book(events_client: TestClient) -> None:
    headers = {**bearer(firebase_token()), "Idempotency-Key": "request-key-0001"}
    assert _send(events_client, _body()).status_code == 204

    response = events_client.post(
        "/api/v1/bookings",
        json={"slotId": slot(21, 10)},
        headers=headers,
    )

    assert response.status_code == 401
    assert response.json()["error"]["code"] == "token_invalid"
    with _service(events_client)._store.read() as tx:  # noqa: SLF001
        assert not tx.bookings_between(almaty(21, 10), almaty(21, 11))
        assert tx.remembered(STUDENT_UID, "request-key-0001") is None


def test_an_operator_cannot_set_the_limit_for_a_deleted_student(
    events_client: TestClient,
) -> None:
    path = f"/api/v1/operator/students/{STUDENT_UID}/weekly-limit"
    headers = bearer(firebase_token(OTHER_UID, numer_roles=["clavis:operator"]))
    assert (
        events_client.put(path, json={"limit": 1}, headers=headers).status_code == 200
    )
    assert _send(events_client, _body()).status_code == 204

    response = events_client.put(path, json={"limit": 2}, headers=headers)

    assert response.status_code == 404
    assert response.json()["error"]["code"] == "student_not_found"
    with _service(events_client)._store.read() as tx:  # noqa: SLF001
        assert tx.weekly_limit(STUDENT_UID) is None


def test_a_deletion_can_finish_before_an_in_flight_booking_writes(
    events_client: TestClient, monkeypatch: pytest.MonkeyPatch
) -> None:
    service = _service(events_client)
    book = service.book

    async def book_after_deletion(
        *, subject: str, slot: str, idempotency_key: str
    ) -> BookingOutcome:
        await service.forget_account(event_id=f"deleted_{subject}", subject=subject)
        return await book(subject=subject, slot=slot, idempotency_key=idempotency_key)

    monkeypatch.setattr(service, "book", book_after_deletion)

    response = events_client.post(
        "/api/v1/bookings",
        json={"slotId": slot(21, 10)},
        headers={**bearer(firebase_token()), "Idempotency-Key": "request-key-0001"},
    )

    assert response.status_code == 401
    with service._store.read() as tx:  # noqa: SLF001
        assert not tx.bookings_between(almaty(21, 10), almaty(21, 11))


@pytest.mark.parametrize(
    ("method", "path"),
    [
        ("GET", "/api/v1/clock"),
        ("GET", "/api/v1/weeks/2026-09-21"),
        ("POST", "/api/v1/bookings/some-booking/release"),
        ("GET", "/api/v1/operator/weeks/2026-09-21/bookings"),
    ],
)
def test_a_deleted_account_cannot_sign_in(
    events_client: TestClient, method: str, path: str
) -> None:
    headers = bearer(firebase_token(numer_roles=["clavis:operator"]))
    assert _send(events_client, _body()).status_code == 204

    response = events_client.request(method, path, headers=headers)

    assert response.status_code == 401
    assert response.json()["error"]["code"] == "token_invalid"


@pytest.mark.parametrize(
    "signature",
    [
        _signature(_body(), secret="another-secret"),
        _signature(_body(subject=OTHER_UID)),
        "t=1,v1=00",
        "nonsense",
    ],
)
def test_a_bad_signature_is_refused(
    events_client: TestClient,
    signature: str,
) -> None:
    mine = _book(events_client, 10, "request-key-0001")

    response = _send(events_client, _body(), signature)

    assert response.status_code == 401
    assert response.json()["error"]["code"] == "signature_invalid"
    assert _stored(events_client, mine) == (STUDENT_UID, "confirmed")


def test_a_missing_signature_is_refused(events_client: TestClient) -> None:
    response = events_client.post(PATH, content=_body())

    assert response.status_code == 401
    assert response.json()["error"]["code"] == "signature_invalid"


def test_a_stale_signature_is_refused(events_client: TestClient) -> None:
    mine = _book(events_client, 10, "request-key-0001")
    body = _body()

    response = _send(events_client, body, _signature(body, age=600))

    assert response.status_code == 401
    assert _stored(events_client, mine) == (STUDENT_UID, "confirmed")


def test_a_disabled_account_event_is_acknowledged_without_a_change(
    events_client: TestClient,
) -> None:
    mine = _book(events_client, 10, "request-key-0001")
    event_id = f"disabled_{STUDENT_UID}"

    response = _send(events_client, _body(id=event_id, type="account.disabled"))

    assert response.status_code == 204
    assert _stored(events_client, mine) == (STUDENT_UID, "confirmed")
    with _service(events_client)._store.read() as tx:  # noqa: SLF001
        assert tx.was_processed(event_id)


def test_a_deletion_for_another_issuer_can_be_retried(
    events_client: TestClient,
    caplog: pytest.LogCaptureFixture,
) -> None:
    mine = _book(events_client, 10, "request-key-0001")
    body = _body(issuer="https://securetoken.google.com/another")

    response = _send(events_client, body)

    assert response.status_code == 503
    assert response.json()["error"]["code"] == "account_events_issuer_mismatch"
    assert _stored(events_client, mine) == (STUDENT_UID, "confirmed")
    with _service(events_client)._store.read() as tx:  # noqa: SLF001
        assert not tx.was_processed(f"deleted_{STUDENT_UID}")

    warnings = [r for r in caplog.records if r.levelno >= logging.WARNING]
    assert [r.getMessage() for r in warnings] == [
        f"account deletion left pending for another issuer: deleted_{STUDENT_UID}"
    ]
    assert _send(events_client, _body()).status_code == 204
    assert _stored(events_client, mine) == ("deleted-account", "released")


@pytest.mark.parametrize("event_type", ["account.deleted", "account.disabled"])
def test_expected_events_log_no_warning(
    events_client: TestClient,
    caplog: pytest.LogCaptureFixture,
    event_type: str,
) -> None:
    event_id = f"{event_type.removeprefix('account.')}_{STUDENT_UID}"
    assert _send(events_client, _body(id=event_id, type=event_type)).status_code == 204

    assert not [r for r in caplog.records if r.levelno >= logging.WARNING]


@pytest.mark.parametrize("secret", [None, ""])
def test_without_a_secret_the_endpoint_is_unavailable(
    tmp_path: Path,
    secret: str | None,
) -> None:
    application = create_app(
        _settings(tmp_path).model_copy(
            update={
                "account_events_secret": None if secret is None else SecretStr(secret)
            }
        ),
        firebase_key_source=firebase_keys(),
    )
    with TestClient(application, raise_server_exceptions=False) as client:
        response = _send(client, _body())

    assert response.status_code == 503
    assert response.json()["error"]["code"] == "account_events_unconfigured"


def test_a_failure_inside_the_transaction_asks_for_a_retry(
    events_client: TestClient,
) -> None:
    mine = _book(events_client, 10, "request-key-0001")
    service = _service(events_client)
    database = service._store._db  # type: ignore[attr-defined]  # noqa: SLF001
    database.execute(
        "CREATE TRIGGER refuse BEFORE INSERT ON processed_account_events "
        "BEGIN SELECT RAISE(ABORT, 'refused'); END"
    )

    assert _send(events_client, _body()).status_code == 500
    assert _stored(events_client, mine) == (STUDENT_UID, "confirmed")

    database.execute("DROP TRIGGER refuse")
    assert _send(events_client, _body()).status_code == 204
    assert _stored(events_client, mine) == ("deleted-account", "released")


def test_the_endpoint_is_not_in_the_api_description(tmp_path: Path) -> None:
    application = create_app(
        _settings(tmp_path, API_DOCS_ENABLED=True),
        firebase_key_source=firebase_keys(),
    )
    with TestClient(application) as client:
        paths = client.get("/openapi.json").json()["paths"]

    assert "/api/v1/bookings" in paths
    assert PATH not in paths
