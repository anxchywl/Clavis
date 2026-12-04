from __future__ import annotations

import os
import sqlite3
import subprocess
import sys
from contextlib import closing
from pathlib import Path

import pytest

SCRIPT = Path(__file__).parents[3] / "deploy" / "restore_offsite.sh"
FAKES = """\
import hashlib
import json
import os
import shlex
import sqlite3
import subprocess
import sys
from pathlib import Path

command = Path(sys.argv[0]).name
root = Path(os.environ["FAKE_RESTORE_ROOT"])
failure = os.environ.get("FAKE_RESTORE_FAILURE")
args = sys.argv[1:]

def record(event):
    with (root / "events").open("a") as log:
        print(event, file=log)

if command == "aws":
    if failure == "download":
        print("old diagnostic " * 50, file=sys.stderr)
        sys.exit("request rejected: " + " ".join(os.environ[name] for name in (
            "BACKUP_S3_ENDPOINT", "BACKUP_S3_BUCKET", "AWS_ACCESS_KEY_ID",
            "AWS_SECRET_ACCESS_KEY")))
    assert args[args.index("--key") + 1] == os.environ["CLAVIS_RESTORE_KEY"]
    ciphertext = b"fake age:" + (root / "snapshot.sqlite3").read_bytes()
    Path(args[-1]).write_bytes(ciphertext)
    checksum = hashlib.sha256(ciphertext).hexdigest()
    if failure == "checksum":
        checksum = "bad"
    print(json.dumps({"ContentLength": len(ciphertext),
                      "Metadata": {"sha256": checksum}}))
elif command == "age":
    assert args[args.index("--identity") + 1] == os.environ["CLAVIS_AGE_IDENTITY_FILE"]
    payload = Path(args[-1]).read_bytes().removeprefix(b"fake age:")
    Path(args[args.index("--output") + 1]).write_bytes(payload)
elif command == "node":
    assert Path.cwd() == Path(os.environ["NUMER_FUNCTIONS_DIR"])
    assert "account.deleted" in sys.stdin.read()
    record("export")
    print('["deleted_from_numer"]')
elif command == "docker":
    if args[0] == "ps":
        print(os.environ.get("FAKE_RESTORE_CONTAINERS", ""))
        sys.exit(0)
    assert args[0] == "compose"
    assert args[args.index("--env-file") + 1] == os.environ["ENV_FILE"]
    shared = any(arg.endswith("docker-compose.shared-host.yml") for arg in args)
    assert shared == (os.environ.get("FAKE_RESTORE_TARGET") != "dedicated")
    assert os.environ["BACKEND_IMAGE"] == "clavis-backend:restore-test"
    if "stop" in args:
        record("stop")
    elif "up" in args:
        assert "--wait" in args
        with sqlite3.connect(root / "data" / "clavis.sqlite3") as db:
            assert db.execute("PRAGMA user_version").fetchone() == (2,)
        record("reopen")
    else:
        assert {"--rm", "--no-deps", "-T", "--pull", "never"}.issubset(args)
        assert args[args.index("--entrypoint") + 1] == "sh"
        script = args[args.index("-ec") + 1]
        if "app.infrastructure.store.backup" in script:
            assert "--if-exists" in script
            assert "--offsite" not in script
            record("safety copy")
        else:
            record("image restore")
            script = script.replace(
                ".venv/bin/python", shlex.quote(str(root / "image-python"))
            )
            assert args[-1] == "/data"
            argv = ["sh", "-ec", script, "restore", str(root / "data")]
            sys.exit(subprocess.call(argv))
elif command == "image-python":
    if "app.infrastructure.store.replay_account_deletions" in args:
        record("replay")
        if failure == "replay":
            sys.exit(1)
        with sqlite3.connect(args[args.index("--database") + 1]) as db:
            ids = json.load(sys.stdin)
            db.executemany("INSERT INTO sentinel VALUES (?)", [(i,) for i in ids])
            db.execute("PRAGMA user_version = 2")
    else:
        os.execv(sys.executable, [sys.executable, *args])
else:
    sys.exit("unexpected restore command")
"""


@pytest.fixture
def recovery(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Path:
    for name in ("aws", "age", "node", "docker", "image-python", "uv"):
        executable = tmp_path / name
        executable.write_text(f"#!{sys.executable}\n{FAKES}")
        executable.chmod(0o700)
    monkeypatch.setenv("PATH", f"{tmp_path}:{os.environ['PATH']}")
    monkeypatch.setenv("FAKE_RESTORE_ROOT", str(tmp_path))
    monkeypatch.setenv("DEPLOYMENT_TARGET", "shared-host")
    monkeypatch.setenv("BACKEND_IMAGE", "clavis-backend:restore-test")
    monkeypatch.setenv("BACKUP_S3_ENDPOINT", "placeholder")
    monkeypatch.setenv("BACKUP_S3_REGION", "test-region")
    monkeypatch.setenv("BACKUP_S3_BUCKET", "placeholder")
    monkeypatch.setenv(
        "CLAVIS_RESTORE_KEY", "clavis/daily/clavis-20260921T030000Z.sqlite3.age"
    )
    monkeypatch.setenv("CLAVIS_AGE_IDENTITY_FILE", str(tmp_path / "identity file"))
    monkeypatch.setenv("GCLOUD_PROJECT", "test-project")
    monkeypatch.setenv("CLAVIS_ACCOUNT_EVENT_ISSUER", "test-issuer")
    monkeypatch.setenv("NUMER_FUNCTIONS_DIR", str(tmp_path / "functions checkout"))
    monkeypatch.setenv("ENV_FILE", str(tmp_path / "production env"))
    monkeypatch.setenv("CLAVIS_PRE_RESTORE_DB", str(tmp_path / "pre-restore.sqlite3"))
    monkeypatch.delenv("CLAVIS_SKIP_SAFETY_BACKUP", raising=False)
    (tmp_path / "identity file").touch()
    (tmp_path / "production env").touch()
    (tmp_path / "functions checkout").mkdir()
    (tmp_path / "data").mkdir()
    with closing(sqlite3.connect(tmp_path / "snapshot.sqlite3")) as db, db:
        db.execute("CREATE TABLE sentinel (value TEXT)")
        db.execute("INSERT INTO sentinel VALUES ('snapshot')")
        db.execute("PRAGMA user_version = 1")
    with closing(sqlite3.connect(tmp_path / "pre-restore.sqlite3")) as db, db:
        db.execute("CREATE TABLE processed_account_events (id TEXT)")
        db.execute("INSERT INTO processed_account_events VALUES ('deleted_from_live')")
        db.execute("INSERT INTO processed_account_events VALUES ('disabled_event')")
    return tmp_path / "private recovery"


def run_restore(action: str, workspace: Path) -> subprocess.CompletedProcess[str]:
    return subprocess.run(  # noqa: S603
        [
            "/bin/sh",
            "-c",
            '"$@"; status=$?; echo caller-alive; exit "$status"',
            "caller",
            str(SCRIPT),
            action,
            str(workspace),
        ],
        capture_output=True,
        text=True,
        check=False,
        timeout=30,
    )


def test_restore_replays_in_the_image_before_installing_and_reopening(
    recovery: Path,
) -> None:
    for action in ("prepare", "export", "install"):
        result = run_restore(action, recovery)
        assert result.returncode == 0, result.stderr

    assert (recovery.parent / "events").read_text().splitlines() == [
        "stop",
        "safety copy",
        "export",
        "stop",
        "image restore",
        "replay",
        "reopen",
    ]
    with closing(sqlite3.connect(recovery.parent / "data" / "clavis.sqlite3")) as db:
        assert db.execute("SELECT value FROM sentinel ORDER BY value").fetchall() == [
            ("deleted_from_live",),
            ("deleted_from_numer",),
            ("snapshot",),
        ]
    assert (recovery / "restored.sqlite3").read_bytes() == (
        recovery.parent / "snapshot.sqlite3"
    ).read_bytes()
    assert sorted(path.name for path in recovery.iterdir()) == [
        "deletions.json",
        "restored.sqlite3",
    ]
    assert recovery.stat().st_mode & 0o777 == 0o700
    assert not list((recovery.parent / "data").glob(".restore.*"))


def test_failed_replay_preserves_recovery_files_and_does_not_reopen(
    recovery: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    for action in ("prepare", "export"):
        result = run_restore(action, recovery)
        assert result.returncode == 0, result.stderr
    monkeypatch.setenv("FAKE_RESTORE_FAILURE", "replay")

    result = run_restore("install", recovery)

    assert result.returncode != 0
    assert "caller-alive" in result.stdout
    assert (recovery.parent / "events").read_text().splitlines()[-1] == "replay"
    assert not list((recovery.parent / "data").iterdir())
    assert sorted(path.name for path in recovery.iterdir()) == [
        "deletions.json",
        "restored.sqlite3",
    ]


@pytest.mark.parametrize(
    ("containers", "target"),
    [("wished-caddy", "shared-host"), ("another-service", "dedicated")],
)
def test_restore_detects_the_deployment_target(
    recovery: Path, monkeypatch: pytest.MonkeyPatch, containers: str, target: str
) -> None:
    monkeypatch.delenv("DEPLOYMENT_TARGET")
    monkeypatch.setenv("FAKE_RESTORE_CONTAINERS", containers)
    monkeypatch.setenv("FAKE_RESTORE_TARGET", target)

    result = run_restore("prepare", recovery)

    assert result.returncode == 0, result.stderr


def test_failed_download_reports_a_short_redacted_diagnostic(
    recovery: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    secrets = {
        "BACKUP_S3_ENDPOINT": "https://storage.invalid",
        "BACKUP_S3_BUCKET": "test-bucket",
        "AWS_ACCESS_KEY_ID": "test-access",
        "AWS_SECRET_ACCESS_KEY": "test-secret",
    }
    for name, value in secrets.items():
        monkeypatch.setenv(name, value)
    monkeypatch.setenv("FAKE_RESTORE_FAILURE", "download")

    result = run_restore("prepare", recovery)

    assert result.returncode != 0
    assert "Clavis backup download failed: " in result.stderr
    assert "request rejected: [redacted]" in result.stderr
    assert len(result.stderr) < 384
    assert not any(value in result.stderr for value in secrets.values())
    assert "caller-alive" in result.stdout
    assert not (recovery.parent / "events").exists()
    assert list(recovery.iterdir()) == []


def test_bad_download_checksum_cleans_scratch_without_stopping_services(
    recovery: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setenv("FAKE_RESTORE_FAILURE", "checksum")

    result = run_restore("prepare", recovery)

    assert result.returncode != 0
    assert "checksum mismatch" in result.stderr
    assert "caller-alive" in result.stdout
    assert not (recovery.parent / "events").exists()
    assert list(recovery.iterdir()) == []
