from __future__ import annotations

import argparse
import re
import sqlite3
from contextlib import closing
from pathlib import Path

from app.config import Settings, get_settings

# the usual shape of a firebase uid
FIREBASE_UID = re.compile(r"[A-Za-z0-9]{28}")


# counts only, so the output can be shared without naming a student
def count_subjects(database: Path) -> tuple[int, int, int]:
    uri = f"{database.resolve().as_uri()}?mode=ro"
    with closing(sqlite3.connect(uri, uri=True)) as connection:
        rows = connection.execute("SELECT DISTINCT subject FROM bookings").fetchall()
    shaped = sum(1 for (subject,) in rows if FIREBASE_UID.fullmatch(subject))
    return len(rows), shaped, len(rows) - shaped


def main(argv: list[str] | None = None, settings: Settings | None = None) -> None:
    parser = argparse.ArgumentParser(description="Count booking subjects.")
    parser.parse_args(argv)
    active = settings or get_settings()
    total, shaped, other = count_subjects(Path(active.database_path))
    print(f"distinct subjects: {total}")
    print(f"firebase uid shaped: {shaped}")
    print(f"other: {other}")


if __name__ == "__main__":  # pragma: no cover
    main()
