from __future__ import annotations

import argparse
import asyncio
import json
import sys
from collections.abc import Iterable
from contextlib import closing
from pathlib import Path

from app.application.booking_service import BookingService
from app.domain.schedule import RoomPolicy
from app.infrastructure.clock import SystemClock
from app.infrastructure.store import SqliteBookingStore

DELETION_PREFIX = "deleted_"


def replay(database: Path, event_ids: Iterable[object]) -> None:
    subjects: dict[str, str] = {}
    for event_id in event_ids:
        if not isinstance(event_id, str) or not event_id.startswith(DELETION_PREFIX):
            raise ValueError("expected deletion event ids")
        subject = event_id.removeprefix(DELETION_PREFIX)
        if not 1 <= len(subject) <= 128:
            raise ValueError("expected deletion event ids with a valid subject")
        subjects[event_id] = subject
    if not database.is_file():
        raise ValueError("the restored database must already exist")

    with closing(SqliteBookingStore(str(database))) as store:
        service = BookingService(store=store, clock=SystemClock(), policy=RoomPolicy())

        async def apply() -> None:
            for event_id, subject in subjects.items():
                await service.forget_account(event_id=event_id, subject=subject)

        asyncio.run(apply())


def main() -> None:
    parser = argparse.ArgumentParser(description="Replay verified Clavis deletion IDs.")
    parser.add_argument("--database", type=Path, required=True)
    arguments = parser.parse_args()
    try:
        event_ids = json.load(sys.stdin)
        if not isinstance(event_ids, list):
            raise ValueError("expected a JSON array of deletion event ids")
        replay(arguments.database, event_ids)
    except json.JSONDecodeError:
        parser.error("expected a JSON array of deletion event ids")
    except ValueError as error:
        parser.error(str(error))


if __name__ == "__main__":  # pragma: no cover
    main()
