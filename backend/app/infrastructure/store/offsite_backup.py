from __future__ import annotations

import hashlib
import json
import os
import re
import shutil
import subprocess  # nosec B404
import sys
from datetime import UTC, datetime, timedelta
from pathlib import Path
from tempfile import TemporaryDirectory
from urllib.parse import urlsplit

KEY_PATTERN = re.compile(
    r"clavis/(daily|pre-deploy)/clavis-([0-9]{8}T[0-9]{6}Z)\.sqlite3\.age"
)


class OffsiteBackupError(RuntimeError):
    pass


def _required(name: str) -> str:
    value = os.environ.get(name, "")
    if not value.strip():
        raise OffsiteBackupError(f"{name} is required")
    return value


def _retention_cutoff(now: datetime) -> str:
    try:
        days = int(os.environ.get("BACKUP_REMOTE_RETENTION_DAYS", "30"))
        if days > 0:
            return f"{now.astimezone(UTC) - timedelta(days=days):%Y%m%dT%H%M%SZ}"
    except (ValueError, OverflowError):
        pass
    raise OffsiteBackupError(
        "BACKUP_REMOTE_RETENTION_DAYS must be a positive day count"
    )


def _retention_keep() -> int:
    try:
        keep = int(os.environ.get("BACKUP_REMOTE_KEEP", "7"))
        if keep > 0:
            return keep
    except ValueError:
        pass
    raise OffsiteBackupError("BACKUP_REMOTE_KEEP must be a positive copy count")


def stderr_tail(stderr: str | bytes, env: dict[str, str] | None) -> str:
    if isinstance(stderr, bytes):
        stderr = stderr.decode(errors="replace")
    stderr = re.sub(r"\x1b\[[0-?]*[ -/]*[@-~]", "", stderr)
    stderr = "".join(char for char in stderr if char.isprintable() or char.isspace())
    settings = os.environ if env is None else env
    endpoint = settings.get("BACKUP_S3_ENDPOINT", "")
    sensitive = (
        endpoint,
        urlsplit(endpoint).hostname or "",
        settings.get("BACKUP_S3_BUCKET", ""),
        settings.get("BACKUP_S3_ACCESS_KEY_ID", ""),
        settings.get("BACKUP_S3_SECRET_ACCESS_KEY", ""),
        settings.get("BACKUP_AGE_RECIPIENT", ""),
        settings.get("AWS_ACCESS_KEY_ID", ""),
        settings.get("AWS_SECRET_ACCESS_KEY", ""),
        settings.get("AWS_SESSION_TOKEN", ""),
        settings.get("AWS_SECURITY_TOKEN", ""),
    )
    pattern = "|".join(
        [r"(?:https?|s3)://[^\s\"'<>]+"]
        + [
            re.escape(value)
            for value in sorted(sensitive, key=len, reverse=True)
            if value
        ]
    )
    redacted = re.sub(pattern, "[redacted]", stderr, flags=re.IGNORECASE)
    return " ".join(redacted.split())[-240:]


def _run(command: list[str], step: str, env: dict[str, str] | None = None) -> str:
    try:
        return subprocess.run(  # noqa: S603  # nosec B603
            command,
            check=True,
            capture_output=True,
            text=True,
            env=env,
            timeout=900,
        ).stdout
    except (subprocess.CalledProcessError, subprocess.TimeoutExpired) as error:
        tail = stderr_tail(error.stderr or "", env)
        detail = f": {tail}" if tail else ""
        raise OffsiteBackupError(f"{step} failed{detail}") from None
    except (OSError, UnicodeError):
        raise OffsiteBackupError(f"{step} failed") from None


def _digest(path: Path) -> str:
    with path.open("rb") as file:
        return hashlib.file_digest(file, "sha256").hexdigest()


class _Storage:
    def __init__(self) -> None:
        endpoint = _required("BACKUP_S3_ENDPOINT")
        try:
            parsed = urlsplit(endpoint)
            valid = parsed.scheme == "https" and parsed.hostname and not parsed.username
        except ValueError:
            valid = False
        if not valid:
            raise OffsiteBackupError("BACKUP_S3_ENDPOINT must be an HTTPS endpoint")
        self._bucket = _required("BACKUP_S3_BUCKET")
        self._command = [
            "aws",
            "--endpoint-url",
            endpoint,
            "--region",
            _required("BACKUP_S3_REGION"),
            "--output",
            "json",
            "--no-cli-pager",
            "--cli-connect-timeout",
            "10",
            "--cli-read-timeout",
            "60",
            "s3api",
        ]
        self._env = {
            key: val for key, val in os.environ.items() if not key.startswith("AWS_")
        }
        self._env.update(
            AWS_ACCESS_KEY_ID=_required("BACKUP_S3_ACCESS_KEY_ID"),
            AWS_SECRET_ACCESS_KEY=_required("BACKUP_S3_SECRET_ACCESS_KEY"),
            AWS_CONFIG_FILE=os.devnull,
            AWS_SHARED_CREDENTIALS_FILE=os.devnull,
            AWS_EC2_METADATA_DISABLED="true",
            AWS_REQUEST_CHECKSUM_CALCULATION="when_required",
            AWS_RESPONSE_CHECKSUM_VALIDATION="when_required",
        )

    def _call(self, step: str, operation: str, *args: str) -> dict[str, object]:
        output = _run(
            [*self._command, operation, "--bucket", self._bucket, *args],
            step,
            self._env,
        )
        try:
            result = json.loads(output or "{}")
        except ValueError:
            raise OffsiteBackupError(f"{step} returned invalid data") from None
        if not isinstance(result, dict):
            raise OffsiteBackupError(f"{step} returned invalid data")
        return result

    def upload_and_verify(self, key: str, encrypted: Path) -> datetime:
        size = encrypted.stat().st_size
        checksum = _digest(encrypted)
        self._call(
            "upload",
            "put-object",
            "--key",
            key,
            "--body",
            str(encrypted),
            "--metadata",
            json.dumps({"sha256": checksum}),
        )
        encrypted.unlink()
        result = self._call("download", "get-object", "--key", key, str(encrypted))
        if result.get("ContentLength") != size or encrypted.stat().st_size != size:
            raise OffsiteBackupError("size mismatch")
        metadata = result.get("Metadata")
        if (
            not isinstance(metadata, dict)
            or metadata.get("sha256") != checksum
            or _digest(encrypted) != checksum
        ):
            raise OffsiteBackupError("checksum mismatch")

        modified = result.get("LastModified")
        if isinstance(modified, str):
            try:
                timestamp = datetime.fromisoformat(modified)
                if timestamp.tzinfo is not None:
                    return timestamp
            except ValueError:
                pass
        raise OffsiteBackupError("download returned invalid LastModified")

    def prune(self, cutoff: str, keep: int) -> None:
        result = self._call("listing", "list-objects-v2", "--prefix", "clavis/")
        entries = result.get("Contents", [])
        if not isinstance(entries, list):
            raise OffsiteBackupError("listing returned invalid data")
        folders: dict[str, list[tuple[str, str]]] = {"daily": [], "pre-deploy": []}
        for entry in entries:
            key = entry.get("Key") if isinstance(entry, dict) else None
            if not isinstance(key, str):
                raise OffsiteBackupError("listing returned invalid data")
            match = KEY_PATTERN.fullmatch(key)
            if match:
                folders[match[1]].append((match[2], key))
        for objects in folders.values():
            for timestamp, key in sorted(objects, reverse=True)[keep:]:
                if timestamp < cutoff:
                    self._call("retention", "delete-object", "--key", key)


# the age limit spares a run that is still working in the same directory
def _remove_stale_work(directory: Path, now: datetime) -> None:
    cutoff = (now - timedelta(days=1)).timestamp()
    for work in directory.glob(".offsite-*"):
        if work.is_dir() and work.stat().st_mtime < cutoff:
            shutil.rmtree(work)


def copy_offsite(source: Path, *, kind: str, now: datetime) -> str:
    recipient = _required("BACKUP_AGE_RECIPIENT")
    cutoff = _retention_cutoff(now)
    keep = _retention_keep()
    storage = _Storage()
    key = f"clavis/{kind}/{source.name}.age"
    _remove_stale_work(source.parent, now)
    with TemporaryDirectory(prefix=".offsite-", dir=source.parent) as directory:
        work = Path(directory)
        encrypted = work / "backup.age"
        _run(
            ["age", "--recipient", recipient, "--output", str(encrypted), str(source)],
            "encryption",
        )
        modified = storage.upload_and_verify(key, encrypted)
        if now - modified <= timedelta(hours=1):
            storage.prune(cutoff, keep)
        else:
            print(
                "BACKUP OFFSITE PRUNE SKIPPED: "
                "backup time is more than one hour ahead of storage",
                file=sys.stderr,
            )
        if kind == "daily":
            status = source.parent / "offsite"
            status.mkdir(exist_ok=True)
            marker = work / "verified"
            marker.write_text(f"{key}\n")
            marker.replace(status / "verified")
    return key
