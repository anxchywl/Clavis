from __future__ import annotations

import sqlite3
from contextlib import closing
from datetime import UTC
from pathlib import Path

import pytest

from app.application.ports import RememberedRequest
from app.domain.schedule import Booking, BookingStatus, SlotTakenError
from app.infrastructure.store import SqliteBookingStore
from tests.conftest import almaty


def _booking(
    booking_id: str,
    hour: int = 10,
    *,
    day: int = 21,
    subject: str = "student-a",
    status: BookingStatus = BookingStatus.confirmed,
) -> Booking:
    return Booking(
        id=booking_id,
        subject=subject,
        start=almaty(day, hour).astimezone(UTC),
        status=status,
    )


def _remember(store: SqliteBookingStore, booking: Booking, key: str) -> None:
    with store.write() as tx:
        tx.insert(booking)
        tx.remember(
            booking.subject,
            key,
            RememberedRequest(slot_start=booking.start, booking_id=booking.id),
        )


def test_the_database_refuses_a_second_active_booking_for_a_slot() -> None:
    # the service checks first; this is the guard for when a check is wrong
    store = SqliteBookingStore(":memory:")
    with store.write() as tx:
        tx.insert(_booking("first"))
    with pytest.raises(SlotTakenError), store.write() as tx:
        tx.insert(_booking("second"))
    with store.write() as tx:
        tx.update_status(_booking("first").with_status(BookingStatus.released))
        tx.insert(_booking("second"))
    with store.read() as tx:
        assert tx.slot_is_taken(almaty(21, 10))
        assert [b.id for b in tx.bookings_between(almaty(21, 0), almaty(22, 0))] == [
            "first",
            "second",
        ]


def test_a_failed_transaction_leaves_nothing_behind() -> None:
    store = SqliteBookingStore(":memory:")
    with pytest.raises(RuntimeError), store.write() as tx:
        tx.insert(_booking("first"))
        tx.remember(
            "student-a",
            "request-key-0001",
            RememberedRequest(slot_start=almaty(21, 10), booking_id="first"),
        )
        raise RuntimeError("interrupted before commit")
    with store.read() as tx:
        assert tx.booking("first") is None
        assert tx.remembered("student-a", "request-key-0001") is None


def test_a_weekly_limit_is_stored_and_replaced() -> None:
    store = SqliteBookingStore(":memory:")
    with store.write() as tx:
        assert tx.weekly_limit("student-a") is None
        tx.set_weekly_limit("student-a", 1)
        tx.set_weekly_limit("student-a", 0)
    with store.read() as tx:
        assert tx.weekly_limit("student-a") == 0


def test_a_database_from_a_newer_service_is_not_touched(tmp_path: Path) -> None:
    path = tmp_path / "nested" / "clavis.sqlite3"
    SqliteBookingStore(str(path)).close()
    with sqlite3.connect(path) as connection:
        connection.execute("PRAGMA user_version = 99")
    with pytest.raises(RuntimeError, match="newer service"):
        SqliteBookingStore(str(path))


def test_forgetting_a_subject_releases_the_future_and_anonymises_the_rest() -> None:
    store = SqliteBookingStore(":memory:")
    now = almaty(21, 12)
    _remember(store, _booking("starting-now", 12), "request-key-0001")
    _remember(store, _booking("future", 15), "request-key-0002")
    _remember(
        store,
        _booking("completed", 9, status=BookingStatus.completed),
        "request-key-0003",
    )
    _remember(store, _booking("past", 11), "request-key-0004")
    _remember(store, _booking("other", 16, subject="student-b"), "request-key-0005")
    with store.write() as tx:
        tx.set_weekly_limit("student-a", 1)
        tx.set_weekly_limit("student-b", 0)

    with store.write() as tx:
        tx.forget_subject("student-a", now)

    with store.read() as tx:
        rows = {
            b.id: (b.subject, b.status)
            for b in tx.bookings_between(almaty(21, 0), almaty(22, 0))
        }
        assert rows == {
            "completed": ("deleted-account", BookingStatus.completed),
            "past": ("deleted-account", BookingStatus.confirmed),
            "starting-now": ("deleted-account", BookingStatus.released),
            "future": ("deleted-account", BookingStatus.released),
            "other": ("student-b", BookingStatus.confirmed),
        }
        for number in range(1, 5):
            assert tx.remembered("student-a", f"request-key-000{number}") is None
        assert tx.remembered("student-b", "request-key-0005") is not None
        assert tx.weekly_limit("student-a") is None
        assert tx.weekly_limit("student-b") == 0
        assert not tx.slot_is_taken(almaty(21, 15))
    with store.write() as tx:
        tx.insert(_booking("rebooked", 15, subject="student-b"))


def test_a_handled_event_is_remembered_once() -> None:
    store = SqliteBookingStore(":memory:")
    with store.write() as tx:
        assert not tx.was_processed("deleted_a")
        tx.mark_processed("deleted_a")
        tx.mark_processed("deleted_a")
    with store.read() as tx:
        assert tx.was_processed("deleted_a")


def test_a_version_one_database_gains_the_event_table(tmp_path: Path) -> None:
    path = tmp_path / "clavis.sqlite3"
    first = SqliteBookingStore(str(path))
    with first.write() as tx:
        tx.insert(_booking("kept"))
    first.close()
    with closing(sqlite3.connect(path)) as connection:
        connection.execute("DROP TABLE processed_account_events")
        connection.execute("PRAGMA user_version = 1")

    migrated = SqliteBookingStore(str(path))

    with migrated.write() as tx:
        assert tx.booking("kept") is not None
        tx.mark_processed("deleted_a")
    migrated.close()
    with closing(sqlite3.connect(path)) as connection:
        assert connection.execute("PRAGMA user_version").fetchone() == (2,)
