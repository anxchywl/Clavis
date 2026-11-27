from __future__ import annotations

import hashlib
import os
import sqlite3
import sys
from contextlib import closing
from datetime import UTC, datetime
from pathlib import Path

import pytest

from app.infrastructure.store import backup

NOW = datetime(2026, 9, 21, 3, 0, tzinfo=UTC)
NAME = "clavis-20260921T030000Z.sqlite3"
AGE = """\
import os
import sys
from pathlib import Path

assert sys.argv[1:3] == ["--recipient", os.environ["BACKUP_AGE_RECIPIENT"]]
assert sys.argv[3] == "--output"
if os.environ.get("FAKE_S3_FAILURE") == "age":
    sys.exit(os.environ["BACKUP_S3_ENDPOINT"])
Path(sys.argv[4]).write_bytes(b"fake age:" + Path(sys.argv[5]).read_bytes())
"""
AWS = """\
import json
import os
import sys
from pathlib import Path

args = sys.argv[1:]
directory = Path(os.environ["FAKE_S3_DIR"])
failure = os.environ.get("FAKE_S3_FAILURE")
assert args[:4] == ["--endpoint-url", os.environ["BACKUP_S3_ENDPOINT"],
                    "--region", os.environ["BACKUP_S3_REGION"]]
assert os.environ["AWS_ACCESS_KEY_ID"] == os.environ["BACKUP_S3_ACCESS_KEY_ID"]
assert os.environ["AWS_SECRET_ACCESS_KEY"] == os.environ["BACKUP_S3_SECRET_ACCESS_KEY"]
assert os.environ["AWS_CONFIG_FILE"] == "/dev/null"
assert os.environ["AWS_SHARED_CREDENTIALS_FILE"] == "/dev/null"
assert "AWS_SESSION_TOKEN" not in os.environ
args = args[args.index("s3api") + 1:]
command = args[0]
assert args[args.index("--bucket") + 1] == os.environ["BACKUP_S3_BUCKET"]
if failure == command:
    sys.exit(os.environ["BACKUP_S3_BUCKET"] + os.environ["BACKUP_S3_SECRET_ACCESS_KEY"])
if command == "list-objects-v2":
    assert args[args.index("--prefix") + 1] == "clavis/"
    print(json.dumps({"Contents": [{"Key": path.relative_to(directory).as_posix()}
                                   for path in directory.rglob("*.age")]}))
    sys.exit(0)
key = args[args.index("--key") + 1]
object_path = directory / key
metadata_path = object_path.with_suffix(".json")
if command == "put-object":
    object_path.parent.mkdir(parents=True, exist_ok=True)
    object_path.write_bytes(Path(args[args.index("--body") + 1]).read_bytes())
    metadata_path.write_text(args[args.index("--metadata") + 1])
elif command == "get-object":
    content = object_path.read_bytes()
    if failure == "size":
        content += b"x"
    if failure == "checksum":
        content = b"X" + content[1:]
    Path(args[-1]).write_bytes(content)
    print(json.dumps({"ContentLength": len(content),
                      "Metadata": json.loads(metadata_path.read_text())}))
elif command == "delete-object":
    object_path.unlink()
else:
    sys.exit("unexpected storage command")
"""


@pytest.fixture
def storage(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Path:
    directory = tmp_path / "objects"
    for name, script in {"age": AGE, "aws": AWS}.items():
        executable = tmp_path / name
        executable.write_text(f"#!{sys.executable}\n{script}")
        executable.chmod(0o700)
    monkeypatch.setenv("PATH", f"{tmp_path}:{os.environ['PATH']}")
    monkeypatch.setenv("FAKE_S3_DIR", str(directory))
    monkeypatch.setenv("BACKUP_S3_ENDPOINT", "https://<endpoint>")
    monkeypatch.setenv("BACKUP_S3_REGION", "test-region")
    monkeypatch.setenv("BACKUP_S3_BUCKET", "test-value")
    monkeypatch.setenv("BACKUP_S3_ACCESS_KEY_ID", "test-access")
    monkeypatch.setenv("BACKUP_S3_SECRET_ACCESS_KEY", "test-secret")
    monkeypatch.setenv("BACKUP_AGE_RECIPIENT", "test-recipient")
    monkeypatch.setenv("AWS_SESSION_TOKEN", "unrelated-token")
    monkeypatch.delenv("BACKUP_REMOTE_RETENTION_DAYS", raising=False)
    return directory


def _run_backup(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, *, kind: str = "daily"
) -> Path:
    class FixedDatetime(datetime):
        @classmethod
        def now(cls, tz=None):
            return NOW

    monkeypatch.setattr(backup, "datetime", FixedDatetime)
    database = tmp_path / "source.sqlite3"
    with closing(sqlite3.connect(database)) as db, db:
        db.execute("CREATE TABLE sentinel (value TEXT)")
        db.execute("INSERT INTO sentinel VALUES ('before-backup')")
    directory = tmp_path / "backups"
    directory.mkdir()
    (directory / "clavis-20260920T030000Z.sqlite3").touch()
    backup.main(
        [
            "--database",
            str(database),
            "--directory",
            str(directory),
            "--keep",
            "1",
            "--offsite",
            kind,
        ]
    )
    return directory


def _seed_object(storage: Path, key: str) -> Path:
    target = storage / key
    target.parent.mkdir(parents=True, exist_ok=True)
    target.touch()
    return target


def test_daily_backup_encrypts_verifies_and_prunes_only_expired_clavis_objects(
    storage: Path, tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    expired = [
        _seed_object(storage, f"clavis/{kind}/clavis-20260822T025959Z.sqlite3.age")
        for kind in ("daily", "pre-deploy")
    ]
    retained = [
        _seed_object(storage, key)
        for key in (
            "clavis/daily/clavis-20260822T030000Z.sqlite3.age",
            "clavis/daily/other.sqlite3.age",
            "clavis/daily/extra/clavis-20260801T030000Z.sqlite3.age",
            "another/daily/clavis-20260801T030000Z.sqlite3.age",
        )
    ]

    backups = _run_backup(tmp_path, monkeypatch)

    uploaded = storage / "clavis" / "daily" / f"{NAME}.age"
    encrypted = uploaded.read_bytes()
    assert encrypted == b"fake age:" + (backups / NAME).read_bytes()
    assert (
        hashlib.sha256(encrypted).hexdigest()
        in uploaded.with_suffix(".json").read_text()
    )
    assert all(not obj.exists() for obj in expired)
    assert all(obj.exists() for obj in retained)
    assert list(backups.glob("*.sqlite3")) == [backups / NAME]
    assert list((backups / "offsite").iterdir()) == [backups / "offsite" / "verified"]


def test_pre_deploy_backup_uses_its_own_prefix_and_configured_retention(
    storage: Path, tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setenv("BACKUP_REMOTE_RETENTION_DAYS", "2")
    expired = _seed_object(storage, "clavis/daily/clavis-20260918T030000Z.sqlite3.age")

    backups = _run_backup(tmp_path, monkeypatch, kind="pre-deploy")

    assert (storage / "clavis" / "pre-deploy" / f"{NAME}.age").is_file()
    assert not expired.exists()
    assert (backups / NAME).is_file()
    assert not (backups / "offsite").exists()


@pytest.mark.parametrize(
    ("failure", "reason"),
    [
        ("age", "encryption"),
        ("put-object", "upload"),
        ("get-object", "download"),
        ("size", "size mismatch"),
        ("checksum", "checksum mismatch"),
        ("list-objects-v2", "listing"),
        ("delete-object", "retention"),
    ],
)
def test_offsite_failure_is_reported_without_losing_local_backup(
    storage: Path,
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
    capsys: pytest.CaptureFixture[str],
    failure: str,
    reason: str,
) -> None:
    monkeypatch.setenv("FAKE_S3_FAILURE", failure)
    expired = _seed_object(storage, "clavis/daily/clavis-20260801T030000Z.sqlite3.age")

    backups = _run_backup(tmp_path, monkeypatch)

    captured = capsys.readouterr()
    assert f"BACKUP OFFSITE FAILED: {reason}" in captured.err
    for name in (
        "BACKUP_S3_ENDPOINT",
        "BACKUP_S3_BUCKET",
        "BACKUP_S3_SECRET_ACCESS_KEY",
    ):
        assert os.environ[name] not in captured.out + captured.err
    assert expired.exists()
    assert sorted(backups.iterdir()) == [backups / NAME]
    with closing(sqlite3.connect(backups / NAME)) as db:
        assert db.execute("SELECT value FROM sentinel").fetchone() == ("before-backup",)


@pytest.mark.parametrize(
    ("name", "value"),
    [
        ("BACKUP_AGE_RECIPIENT", ""),
        ("BACKUP_S3_REGION", ""),
        ("BACKUP_S3_ENDPOINT", "invalid"),
        ("BACKUP_REMOTE_RETENTION_DAYS", "0"),
    ],
)
def test_bad_offsite_configuration_is_visible_and_local_rotation_still_runs(
    storage: Path,
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
    capsys: pytest.CaptureFixture[str],
    name: str,
    value: str,
) -> None:
    monkeypatch.setenv(name, value)

    backups = _run_backup(tmp_path, monkeypatch)

    assert f"BACKUP OFFSITE FAILED: {name}" in capsys.readouterr().err
    assert sorted(backups.iterdir()) == [backups / NAME]
    assert not storage.exists()
