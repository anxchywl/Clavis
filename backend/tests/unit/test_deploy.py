from __future__ import annotations

import os
import sqlite3
import subprocess
import sys
from contextlib import closing
from pathlib import Path

import pytest

from app.infrastructure.store import SqliteBookingStore

ROOT = Path(__file__).parents[3]

DOCKER = """\
import os
import sqlite3
import subprocess
import sys
from enum import StrEnum
from pathlib import Path
from types import SimpleNamespace

directory = Path(os.environ["TEST_DEPLOY_DIR"])
database = directory / "clavis.sqlite3"
version = os.environ["TEST_DEPLOY_VERSION"]
previous = os.environ["TEST_DEPLOY_PREVIOUS"] == "yes"
args = sys.argv[1:]
command = args[0]
if command == "compose":
    command = args[5]
image = os.environ.get("BACKEND_IMAGE")

def record(event):
    with (directory / "events").open("a") as log:
        log.write(event + "\\n")

def current_version(db):
    return db.execute("PRAGMA user_version").fetchone()[0]

if command == "ps":
    if previous and (os.environ["TEST_DEPLOY_RUNNING"] == "yes" or "-aq" in args):
        print("old-container")
elif command == "inspect":
    print("clavis-backend:old")
elif args[0] == "run":
    adapters = {"host": "host", "development": "development"}
    if os.environ["TEST_DEPLOY_FIREBASE"] == "yes":
        adapters["firebase"] = "firebase"
    sys.modules["app.config"] = SimpleNamespace(
        AuthAdapter=StrEnum("AuthAdapter", adapters)
    )
    sys.modules["app.infrastructure.store.sqlite"] = SimpleNamespace(SCHEMA_VERSION=1)
    exec(args[args.index("-c") + 1])
elif command == "build":
    pass
elif command == "run" and "app.infrastructure.store.backup" in args:
    record("backup")
    if os.environ["TEST_DEPLOY_FAIL_BACKUP"] == "yes":
        sys.exit(1)
    flags = args[args.index("app.infrastructure.store.backup") + 1:]
    (directory / "backup-flags").write_text("\\n".join(flags))
    target = directory / flags[flags.index("--directory") + 1].removeprefix("/backups/")
    flags[flags.index("--directory") + 1] = str(target)
    sys.exit(subprocess.call(
        [sys.executable, "-m", "app.infrastructure.store.backup", *flags,
         "--database", str(database)],
        cwd=os.environ["TEST_BACKEND_DIR"],
    ))
elif command == "stop":
    record("stop")
elif command == "run":
    record("reset")
    assert (directory / "events").read_text().splitlines()[-2] == "stop"
    python_args = args[args.index("clavis-backup") + 1:]
    python_args = [str(database) if arg == "/data/clavis.sqlite3" else arg
                   for arg in python_args]
    sys.exit(subprocess.call([sys.executable, *python_args]))
elif command == "up":
    with sqlite3.connect(database) as db:
        if image == "clavis-backend:old":
            record(f"start old at {current_version(db)}")
            sys.exit(current_version(db) > 1)
        record("start new")
        db.execute("CREATE TABLE processed_account_events (id TEXT PRIMARY KEY)")
        db.execute("INSERT INTO processed_account_events VALUES ('later-event')")
        if previous:
            db.execute("INSERT INTO sentinel VALUES ('after-backup')")
        db.execute("PRAGMA user_version = " + version)
else:
    sys.exit(f"unexpected docker command: {command}")
"""


@pytest.fixture
def deployment(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Path:
    env_file = tmp_path / "production.env"
    env_file.write_text(
        "APP_ENV=production\nAUTH_ADAPTER=firebase\n"
        "FIREBASE_PROJECT_ID=demo-project\nACCOUNT_EVENTS_SECRET=test-value\n"
        "CLAVIS_API_DOMAIN=clavis.invalid\n"
    )
    commands = {
        "docker": f"#!{sys.executable}\n{DOCKER}",
        "git": "#!/bin/sh\nexit 0\n",
        "stat": "#!/bin/sh\necho 10001\n",
        "sleep": "#!/bin/sh\nexit 0\n",
        "curl": """#!/bin/sh
test "$TEST_DEPLOY_READY" = yes && exit 0
for arg; do
    if [ "$arg" = "--show-error" ]; then
        echo "curl: readiness request failed" >&2
        break
    fi
done
exit 22
""",
    }
    for name, script in commands.items():
        executable = tmp_path / name
        executable.write_text(script)
        executable.chmod(0o700)
    monkeypatch.setenv("PATH", f"{tmp_path}:{os.environ['PATH']}")
    monkeypatch.setenv("ENV_FILE", str(env_file))
    monkeypatch.setenv("DEPLOY_REF", "new")
    monkeypatch.setenv("DEPLOYMENT_TARGET", "dedicated")
    monkeypatch.setenv("TEST_BACKEND_DIR", str(ROOT / "backend"))
    monkeypatch.setenv("TEST_DEPLOY_DIR", str(tmp_path))
    monkeypatch.setenv("TEST_DEPLOY_READY", "no")
    monkeypatch.setenv("TEST_DEPLOY_VERSION", "2")
    monkeypatch.setenv("TEST_DEPLOY_PREVIOUS", "yes")
    monkeypatch.setenv("TEST_DEPLOY_RUNNING", "yes")
    monkeypatch.setenv("TEST_DEPLOY_FIREBASE", "yes")
    monkeypatch.setenv("TEST_DEPLOY_FAIL_BACKUP", "no")
    monkeypatch.setenv("BACKUP_AGE_RECIPIENT", "")
    database = tmp_path / "clavis.sqlite3"
    SqliteBookingStore(str(database)).close()
    with closing(sqlite3.connect(database)) as connection, connection:
        connection.execute("DROP TABLE processed_account_events")
        connection.execute("PRAGMA user_version = 1")
        connection.execute("CREATE TABLE sentinel (value TEXT)")
        connection.execute("INSERT INTO sentinel VALUES ('before-backup')")
    return tmp_path


def run_script(name: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(  # noqa: S603
        [str(ROOT / "deploy" / f"{name}.sh")],
        capture_output=True,
        text=True,
        check=False,
        timeout=30,
    )


def test_preflight_refuses_a_fully_configured_host_adapter(deployment: Path) -> None:
    env_file = deployment / "production.env"
    env_file.write_text(
        env_file.read_text().replace("AUTH_ADAPTER=firebase", "AUTH_ADAPTER=host")
        + "HOST_JWT_ISSUER=https://issuer.example\nHOST_JWT_PUBLIC_KEY=test-key\n"
    )

    result = run_script("preflight")

    assert result.returncode == 1
    assert "AUTH_ADAPTER must be firebase" in result.stderr


def test_deploy_takes_an_online_backup_before_starting_the_new_image(
    deployment: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setenv("TEST_DEPLOY_READY", "yes")

    result = run_script("deploy")

    assert result.returncode == 0, result.stderr
    assert (deployment / "events").read_text().splitlines() == ["backup", "start new"]
    flags = (deployment / "backup-flags").read_text().splitlines()
    assert flags[flags.index("--offsite") + 1] == "pre-deploy"
    assert "BACKUP OFFSITE FAILED: BACKUP_AGE_RECIPIENT" in result.stderr
    (backup,) = (deployment / "pre-deploy").glob("*.sqlite3")
    with closing(sqlite3.connect(backup)) as db:
        assert db.execute("PRAGMA user_version").fetchone() == (1,)
        assert db.execute("SELECT value FROM sentinel").fetchall() == [
            ("before-backup",)
        ]


def test_failed_backup_leaves_the_previous_service_running(
    deployment: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setenv("TEST_DEPLOY_FAIL_BACKUP", "yes")

    assert run_script("deploy").returncode == 1
    assert (deployment / "events").read_text().splitlines() == ["backup"]


def test_failed_deploy_resets_schema_before_restarting_the_old_image(
    deployment: Path,
) -> None:
    assert run_script("deploy").returncode == 1
    assert (deployment / "events").read_text().splitlines() == [
        "backup",
        "start new",
        "stop",
        "reset",
        "start old at 1",
    ]
    with closing(sqlite3.connect(deployment / "clavis.sqlite3")) as db:
        assert db.execute("PRAGMA user_version").fetchone() == (1,)
        assert db.execute("SELECT id FROM processed_account_events").fetchone() == (
            "later-event",
        )
        assert db.execute("SELECT value FROM sentinel").fetchall() == [
            ("before-backup",),
            ("after-backup",),
        ]


def test_rollback_refuses_an_unknown_downgrade(
    deployment: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setenv("TEST_DEPLOY_VERSION", "3")

    result = run_script("deploy")

    assert result.returncode == 1
    assert (deployment / "events").read_text().splitlines() == [
        "backup",
        "start new",
        "stop",
        "reset",
    ]
    with closing(sqlite3.connect(deployment / "clavis.sqlite3")) as db:
        assert db.execute("PRAGMA user_version").fetchone() == (3,)


def test_rollback_refuses_a_host_only_image(
    deployment: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setenv("TEST_DEPLOY_FIREBASE", "no")

    result = run_script("deploy")

    assert result.returncode == 1
    assert (deployment / "events").read_text().splitlines() == [
        "backup",
        "start new",
        "stop",
    ]
    assert "previous backend image does not support Firebase" in result.stderr
    with closing(sqlite3.connect(deployment / "clavis.sqlite3")) as db:
        assert db.execute("PRAGMA user_version").fetchone() == (2,)


def test_failed_deploy_does_not_restore_a_stopped_container(
    deployment: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setenv("TEST_DEPLOY_RUNNING", "no")

    assert run_script("deploy").returncode == 1
    assert (deployment / "events").read_text().splitlines() == ["backup", "start new"]


def test_failed_readiness_reports_curl_errors(deployment: Path) -> None:
    result = run_script("deploy")

    assert result.returncode == 1
    assert "curl: readiness request failed" in result.stderr


def test_first_deploy_can_start_without_a_database(
    deployment: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    (deployment / "clavis.sqlite3").unlink()
    monkeypatch.setenv("TEST_DEPLOY_PREVIOUS", "no")
    monkeypatch.setenv("TEST_DEPLOY_READY", "yes")

    result = run_script("deploy")

    assert result.returncode == 0, result.stderr
    assert (deployment / "events").read_text().splitlines() == ["backup", "start new"]
