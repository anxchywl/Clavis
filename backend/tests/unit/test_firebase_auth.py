from __future__ import annotations

import time

import pytest
from cryptography.hazmat.primitives.asymmetric.rsa import RSAPublicKey
from fastapi.testclient import TestClient
from numer_identity import KeysUnavailable
from numer_identity.testing import (
    hs256_token,
    make_test_keypair,
    sign_token,
    unsigned_token,
)

from app.domain.auth import AccountStatus
from app.domain.errors import UnauthorizedError
from app.infrastructure.auth import (
    create_firebase_resolver,
    create_principal_resolver,
)
from app.infrastructure.auth.resolvers import FirebasePrincipalResolver
from app.main import create_app
from tests.conftest import (
    FIREBASE_PROJECT,
    STUDENT_UID,
    bearer,
    firebase_claims,
    firebase_env,
    firebase_keys,
    firebase_token,
    settings,
)


class UnreachableKeySource:
    async def get(self, kid: str) -> RSAPublicKey | None:
        raise KeysUnavailable("no usable firebase public keys")


def resolver(**overrides: object) -> FirebasePrincipalResolver:
    built, _ = create_firebase_resolver(
        settings(**firebase_env(**overrides)),
        firebase_keys(),
    )
    return built


async def test_a_valid_token_identifies_the_firebase_user() -> None:
    identity = await resolver().resolve(firebase_token())

    assert identity.external_subject == STUDENT_UID
    assert identity.external_issuer == (
        f"https://securetoken.google.com/{FIREBASE_PROJECT}"
    )
    assert identity.display_name == "Test User"
    assert identity.account_status is AccountStatus.active
    assert identity.is_operator is False


@pytest.mark.parametrize(
    "email",
    [
        "student@example.org",
        "student@evilnu.edu.kz",
        "student@nu.edu.kz.example",
        "@nu.edu.kz",
        "student@example.org@nu.edu.kz",
        "nu.edu.kz",
        None,
    ],
)
@pytest.mark.parametrize(
    "route", ["/api/v1/clock", "/api/v1/operator/weeks/2026-09-21/bookings"]
)
def test_only_campus_users_can_access_booking_routes(
    route: str, email: str | None
) -> None:
    app = create_app(settings(**firebase_env()), firebase_key_source=firebase_keys())
    with TestClient(app) as client:
        response = client.get(
            route,
            headers=bearer(
                firebase_token(email=email, numer_roles=["clavis:operator"])
            ),
        )

    assert response.status_code == 403
    assert response.json()["error"]["code"] == "campus_account_required"


@pytest.mark.parametrize("verified", [False, None, "true"])
def test_an_unverified_campus_email_gets_the_campus_refusal(verified: object) -> None:
    app = create_app(settings(**firebase_env()), firebase_key_source=firebase_keys())
    with TestClient(app) as client:
        response = client.get(
            "/api/v1/clock",
            headers=bearer(firebase_token(email_verified=verified)),
        )

    assert response.status_code == 403
    assert response.json()["error"]["code"] == "campus_account_required"


@pytest.mark.parametrize("domain", ["campus.example", "@nu.edu.kz"])
def test_an_environment_override_cannot_change_the_campus_domain(
    domain: str, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setenv("FIREBASE_VERIFIED_EMAIL_DOMAIN", domain)
    app = create_app(
        settings(
            APP_ENV="production",
            **firebase_env(DEVELOPMENT_CLOCK=None, ACCOUNT_EVENTS_SECRET="test-value"),
        ),
        firebase_key_source=firebase_keys(),
    )
    with TestClient(app) as client:
        campus = client.get(
            "/api/v1/clock",
            headers=bearer(firebase_token(email="student@NU.EDU.KZ")),
        )
        external = client.get(
            "/api/v1/clock",
            headers=bearer(firebase_token(email="student@campus.example")),
        )

    assert campus.status_code == 200
    assert external.status_code == 403


@pytest.mark.parametrize(
    "token",
    [
        pytest.param(firebase_token(aud="another-project"), id="wrong audience"),
        pytest.param(
            firebase_token(iss="https://securetoken.google.com/another-project"),
            id="wrong issuer",
        ),
        pytest.param(firebase_token(exp=int(time.time()) - 300), id="expired"),
        pytest.param(
            hs256_token(firebase_claims(), b"s" * 32),
            id="hs256",
        ),
        pytest.param(unsigned_token(firebase_claims()), id="unsigned"),
        pytest.param(
            sign_token(firebase_claims(), make_test_keypair()[0]),
            id="foreign signature",
        ),
        pytest.param(
            sign_token(firebase_claims(), make_test_keypair()[0], kid="unknown"),
            id="unknown kid",
        ),
        pytest.param("", id="empty"),
    ],
)
async def test_a_token_that_cannot_be_trusted_is_refused(token: str) -> None:
    with pytest.raises(UnauthorizedError) as refused:
        await resolver().resolve(token)

    assert refused.value.code == "token_invalid"


@pytest.mark.parametrize(
    ("roles", "expected"),
    [
        pytest.param(["clavis:operator"], True, id="operator"),
        pytest.param(["gradus:operator", "clavis:operator"], True, id="among others"),
        pytest.param(["gradus:operator"], False, id="another module"),
        pytest.param([], False, id="no roles"),
        pytest.param(None, False, id="no claim"),
        pytest.param("clavis:operator", False, id="not a list"),
    ],
)
async def test_operator_access_comes_from_the_roles_claim(
    roles: object,
    expected: bool,
) -> None:
    identity = await resolver().resolve(firebase_token(numer_roles=roles))

    assert identity.is_operator is expected


async def test_the_roles_claim_and_operator_role_are_configurable() -> None:
    configured = resolver(
        FIREBASE_ROLES_CLAIM="campus_roles",
        FIREBASE_OPERATOR_ROLE="room:admin",
    )

    operator = await configured.resolve(firebase_token(campus_roles=["room:admin"]))
    student = await configured.resolve(firebase_token(numer_roles=["clavis:operator"]))

    assert operator.is_operator is True
    assert student.is_operator is False


def test_unreachable_keys_answer_unavailable_rather_than_unauthorized() -> None:
    app = create_app(
        settings(**firebase_env()),
        firebase_key_source=UnreachableKeySource(),
    )
    with TestClient(app, raise_server_exceptions=False) as client:
        response = client.get("/api/v1/clock", headers=bearer(firebase_token()))

    assert response.status_code == 503
    assert response.json()["error"]["code"] == "identity_unavailable"


def test_the_service_builds_and_closes_its_own_key_source() -> None:
    # a malformed token is refused before any key is fetched, so no network
    with TestClient(
        create_app(settings(**firebase_env())),
        raise_server_exceptions=False,
    ) as client:
        response = client.get("/api/v1/clock", headers=bearer("not-a-token"))

    assert response.status_code == 401


def test_the_synchronous_factory_does_not_build_a_firebase_resolver() -> None:
    with pytest.raises(ValueError, match="create_firebase_resolver"):
        create_principal_resolver(settings(**firebase_env()))


def test_the_firebase_factory_needs_a_project() -> None:
    with pytest.raises(ValueError, match="not configured"):
        create_firebase_resolver(settings())
