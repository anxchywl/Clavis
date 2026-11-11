from __future__ import annotations

import sqlite3
from datetime import timedelta
from pathlib import Path

import pytest

from app.commands.list_subjects import main
from app.domain.schedule import Booking, BookingStatus
from app.infrastructure.store.sqlite import SqliteBookingStore
from tests.conftest import STUDENT_UID, almaty, settings


def test_only_counts_are_printed(
    tmp_path: Path,
    capsys: pytest.CaptureFixture[str],
) -> None:
    database = tmp_path / "clavis.sqlite3"
    # a repeat, a short id, and two near misses on the uid shape
    subjects = [STUDENT_UID, STUDENT_UID, "student-a", "c" * 29, "d" * 27 + "-"]
    store = SqliteBookingStore(str(database))
    with store.write() as transaction:
        for number, subject in enumerate(subjects):
            transaction.insert(
                Booking(
                    id=f"booking-{number}",
                    subject=subject,
                    start=almaty(21, 9) + timedelta(hours=number),
                    status=BookingStatus.confirmed,
                )
            )

    # read while the service still holds the database open, as in production
    main([], settings(DATABASE_PATH=str(database)))
    store.close()

    assert capsys.readouterr().out == (
        "distinct subjects: 4\nfirebase uid shaped: 1\nother: 3\n"
    )


def test_a_missing_database_is_not_created(tmp_path: Path) -> None:
    database = tmp_path / "absent.sqlite3"

    with pytest.raises(sqlite3.OperationalError):
        main([], settings(DATABASE_PATH=str(database)))

    assert not database.exists()
