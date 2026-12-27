# Development and verification

This repository was tested with Flutter 3.38.5, Dart 3.10.4, Python 3.12, and `uv` 0.11. The sample mode needs no service or credential.

## Run the demo on sample data

```sh
cd piano_room_feature
flutter pub get
flutter gen-l10n
cd ../piano_room_app
flutter pub get
flutter run -d chrome
```

Standalone access works only in debug mode. Set `ENABLE_DEV_ACCESS=false` to close it in debug. Profile and release builds always show the localized closed screen.

Use `PIANO_LOCALE=en`, `ru`, or `kk` to set the language. Without it, the app uses the device locale and falls back to English.

Use `PIANO_SCENARIO` with one of these values:

`normal`, `offline`, `conflict`, `penalty`, `empty`, `closed`, `upcoming`, `dropped`, `noShow`

Unknown values fail instead of loading a default fixture. The demo runs at a fixed time, and its data resets on restart.

## Run against the backend

Copy `.env.example` to an untracked .env file at the repository root, and set `DEVELOPMENT_AUTH_TOKEN` and `DEVELOPMENT_OPERATOR_AUTH_TOKEN` to two different random values. Set `DEVELOPMENT_CLOCK=2026-09-20T21:15:00+05:00` to simulate the Sunday booking window on any day.

```sh
uv sync --project backend --extra dev
uv run --project backend uvicorn app.main:create_app --factory --app-dir backend --reload --port 8000
```

Set `LOCAL_PIANO_API_URL` to the URL of your local backend and export the same disposable student token as `DEVELOPMENT_AUTH_TOKEN`. Then run the debug demo:

```sh
cd piano_room_app
flutter run \
  --dart-define=PIANO_BACKEND=remote \
  --dart-define=PIANO_API_BASE_URL="$LOCAL_PIANO_API_URL" \
  --dart-define=PIANO_ACCESS_TOKEN="$DEVELOPMENT_AUTH_TOKEN" \
  --dart-define=PIANO_STUDENT_ID=student-a
```

Plain HTTP is allowed only for local development hosts in a debug build. A malformed
URL or missing token or student id shows the localized misconfiguration screen.
Pass the local URL explicitly because an omitted URL selects the app's built-in
backend default. Use only disposable local tokens in this demo.

`docker compose --env-file .env -f docker/docker-compose.yml up --build` runs the same service in a container, with the database on a named volume.

## Production sign-in

Open Piano Room inside NUmer and sign in with a verified campus email.

## Settings

The service reads its settings from the environment. `.env.example` lists them with comments. The main rules:

- `APP_ENV` defaults to `production`, which refuses `DEVELOPMENT_CLOCK`, API docs, and plain HTTP origins. Wildcard CORS is refused in every environment.
- Set `AUTH_ADAPTER` explicitly. Production requires `firebase`, `FIREBASE_PROJECT_ID`, and `ACCOUNT_EVENTS_SECRET` for [account events](#account-events). [API.md](API.md) describes the adapters, campus email domain, and role settings.
- `DATABASE_PATH` points at one SQLite file. In the container it is clavis.sqlite3 on the data volume.
- `/health/live` answers if the process is up. `/health/ready` also checks the database.

## Identity library

`numer-identity` is a git dependency from the public NUmer repository, pinned by tag and locked to a commit in `backend/uv.lock`. `uv sync` therefore needs `git` and access to GitHub. The image installs `git` in its builder stage only; the runtime stage copies the virtual environment and carries no `git`.

## Switching to Firebase sign-in

The database keys students on a bare subject, so rows written under host student ids do not belong to anyone once the subject is a Firebase uid. Count them first. This opens the database read-only and prints three numbers, never a subject: distinct subjects in `bookings`, how many look like a Firebase uid (28 letters or digits), and how many do not.

```sh
docker exec clavis-api .venv/bin/python -m app.commands.list_subjects
```

An image built before the command existed can run it from a checkout, on the host:

```sh
docker exec -i clavis-api .venv/bin/python - < backend/app/commands/list_subjects.py
```

Locally, run `uv run python -m app.commands.list_subjects` in `backend/` with `DATABASE_PATH` pointing at the database.

Then set `AUTH_ADAPTER=firebase`, `FIREBASE_PROJECT_ID` and `ACCOUNT_EVENTS_SECRET` in the production environment file and deploy. The Firebase adapter accepts Firebase ID tokens in place of legacy host tokens.

## Account events

NUmer calls `POST /internal/v1/account-events` when an account is deleted. The endpoint takes no user token and is left out of the API description. It requires a body signed in `X-Numer-Signature` with `ACCOUNT_EVENTS_SECRET`, at most five minutes from server time. A handled event gets 204, a missing or wrong signature gets 401, and an unset secret gets 503. NUmer retries non-2xx responses for up to 72 hours and alerts on delivery failure.

`account.deleted` for the issuer of `FIREBASE_PROJECT_ID` releases the student's confirmed bookings whose start is at or after server time, deletes their remembered requests and weekly limit, and replaces their subject on every booking with `deleted-account`. The cleanup and the processed event record share one transaction. An `account.disabled` event is acknowledged and recorded without changing booking data.

Authenticated requests look up `deleted_<uid>` by event id and return 401 if the deletion was processed, even while the token still verifies. Booking creation checks inside its write transaction so it cannot recreate a booking under a deleted UID. A deletion for another issuer returns 503, logs a warning containing only the event id, and leaves the event queued in NUmer for retry.

The store keeps the booking rows under `deleted-account`, including their slots and past attendance, and updates their modification timestamps. It records handled event ids and times so retries are harmless. Backups taken before a deletion still hold the subject until rotation. Follow the [account deletion replay](#replay-account-deletions) before reopening a restored database.

## CI and deployment

CI runs on pushes to `main` and on pull requests. Change filters gate the backend, Flutter, and deployment jobs. CI checks the backend (format, lint, types, bandit, tests with a 90 percent floor) and the Flutter packages (format, analyze, tests, 85 percent feature floor). It also builds a debug APK and shellchecks the deploy scripts. It validates both production compose shapes, builds the image, and scans the full history with gitleaks and the backend and standalone app lockfiles with osv-scanner. Actions are pinned to commit SHAs. `backend/tests/unit/test_ci_policy.py` fails the build if a pin, a permission block, a scan, or a deployment guard is removed.

A push to `main` deploys the backend by itself once every CI job passed, when something under `backend/`, `docker/` or `deploy/` changed and the repository variable `DEPLOY_ENABLED` is `true`. A Flutter change never touches the server, and a tag deploys nothing. The host has one deploy lock for all modules, so two never build at once. `Deploy` stops before touching anything if a secret is missing. Started by hand, it also requires that CI passed on that exact commit. It connects over SSH with a pinned host key and runs `deploy/deploy.sh` in the checkout on the host. Then it checks `/health/ready` from outside. The owner can run the workflow with an older tested commit that supports Firebase and the live database schema.

| Name | Kind, in the `production` environment | Value |
|---|---|---|
| `SSH_HOST` | secret | the shared host |
| `SSH_USER` | secret | `deploy`, which owns the checkout and may run docker |
| `SSH_PRIVATE_KEY` | secret | a key used only by this repository's workflow |
| `SSH_KNOWN_HOSTS` | secret | `ssh-keyscan` output for the host |
| `DEPLOY_PATH` | secret | checkout path on the server |
| `CLAVIS_API_DOMAIN` | variable | deployment domain |

`deploy/deploy.sh` runs `deploy/preflight.sh`, builds the image for the commit, takes a pre-deploy backup, starts the release, and waits for `/health/ready` over HTTPS. Preflight checks the Firebase production settings, the clean checkout, and ownership of the backup directory. It also rejects development tokens, a development clock, and enabled API docs.

Copy `deploy/production.env.example` to `.env.production` at the checkout root and limit access to the deploy user. Fill in the Firebase project id and account events secret before deploying.

In shared-host mode, Clavis joins the existing reverse proxy network and publishes no port. The Wished repository owns the proxy configuration.

The API container runs as uid 10001 on a read-only root file system. The data volume is its only persistent writable mount. A temporary file system is also mounted for scratch files. `clavis-backup` takes an online SQLite snapshot once a day into the host backup directory and keeps the newest `BACKUP_KEEP` copies.

Before Compose replaces the API, the deploy script uses SQLite's online backup API. It writes an integrity-checked copy to `/var/backups/clavis/pre-deploy` and keeps the newest `BACKUP_KEEP` copies in that directory. A failed backup aborts the deployment. A first deployment with an empty volume skips the copy.

Automatic rollback reuses the production environment file, so the previous API image must support Firebase and its container must have been running before deployment. The script checks Firebase support in the image itself. If startup or readiness fails during the upgrade from a host-only image such as v0.1.x, the script stops the failed release and leaves the live schema and pre-deploy backup available for recovery. Recover with a tested Firebase image that supports the live schema.

For a Firebase-capable previous image, rollback stops the API and checks the live database against that image's schema version. It resets `PRAGMA user_version` from 2 to 1 before starting a schema 1 image. Schema 2 only added the handled account events table, so the table and any writes made since the backup stay in the live database. A database already supported by the previous image needs no version change. For any other downgrade, rollback stops with an error and leaves the pre-deploy copy available for recovery.

The service is one process with one connection. A second replica needs a shared database first.

## Off-site backups

After each verified daily or pre-deploy SQLite snapshot, Clavis encrypts the file with `age` and sends it to the private S3 bucket under `clavis/daily/` or `clavis/pre-deploy/`. It stores the ciphertext's SHA-256 as object metadata and downloads the object to compare its byte count and checksum. Both runs prune both prefixes after verification. Each retains the newest `BACKUP_REMOTE_KEEP` snapshots per prefix by UTC filename timestamp, regardless of age. Only older snapshots beyond that count and older than `BACKUP_REMOTE_RETENTION_DAYS` are eligible for deletion. Pruning is skipped when the local backup time is more than one hour ahead of the verified object's server `LastModified`, and the run emits `BACKUP OFFSITE PRUNE SKIPPED` while still reporting success. Missing or invalid `LastModified` fails verification without pruning.

An off-site error emits `BACKUP OFFSITE FAILED` with the failed step and, for tool failures, a short redacted diagnostic when available. The local copy and its rotation have already finished. A local failure still fails the backup command and aborts a pre-deploy backup. A successful off-site run emits `BACKUP OFFSITE OK` with the object key. The daily job updates `/var/backups/clavis/offsite/verified` after successful readback and any applicable pruning. A killed run can leave an `.offsite-*` work folder beside the local snapshots. The next off-site run for that directory removes folders unchanged for more than a day.

### Future-dated keys

A host with a fast clock writes keys dated in the future. They sort as the newest snapshots, so each one takes a `BACKUP_REMOTE_KEEP` place until its date falls behind newer snapshots, and retention cannot delete it before that date is older than `BACKUP_REMOTE_RETENTION_DAYS`. Correct the host clock and confirm a new `BACKUP OFFSITE OK`. Then list `clavis/daily/` and `clavis/pre-deploy/` with storage credentials that can delete, and delete each key whose UTC filename timestamp is later than the current time. Keep any such object that is the only usable snapshot until a correctly dated one has been verified. On a versioned or locked bucket, the lifecycle and retention settings still govern the old versions.

### Owner setup

1. Create a private S3-compatible bucket on storage independent of the Clavis host. Scope backup credentials to list the `clavis/` prefix and put, get, and delete objects under `clavis/daily/` and `clavis/pre-deploy/`. The checksum verifies the bytes against the object's metadata. A writer who replaces the object can replace that metadata too. Enable object versioning or Object Lock where supported, and keep version deletion and retention-policy changes outside the backup credentials. Set lifecycle expiration for noncurrent versions and delete markers to match your retention policy. Allow outbound HTTPS from the backup container to storage.
2. Generate an `age` identity and keep its private key in a recovery location independent of the host. Keep old identities until the backups encrypted to them expire. Set these values in `.env.production` from [the example](../deploy/production.env.example).

   | Variable | Owner value |
   |---|---|
   | `BACKUP_AGE_RECIPIENT` | Public `age` recipient |
   | `BACKUP_S3_ENDPOINT` | HTTPS S3 endpoint |
   | `BACKUP_S3_REGION` | S3 signing region |
   | `BACKUP_S3_BUCKET` | Private backup bucket |
   | `BACKUP_S3_ACCESS_KEY_ID`, `BACKUP_S3_SECRET_ACCESS_KEY` | Scoped backup credentials |
   | `BACKUP_REMOTE_RETENTION_DAYS` | Positive whole days, default `30` |
   | `BACKUP_REMOTE_KEEP` | Positive minimum copies per remote prefix, default `7` |
   | `BACKUP_KEEP` | Existing local copies per directory, default `14` |

3. Bind-mount `/var/backups/clavis/offsite` read-only in the NUmer monitor and add `clavis-offsite|<monitor mount path>|26` to its `BACKUPS` setting. Create the host directory with owner uid 10001 if the daily job has yet to create it. The `BACKUP STALE clavis-offsite` alert tracks the last successful daily off-site run. If you collect container and deploy logs, alert on `BACKUP OFFSITE FAILED` for immediate failures and on `BACKUP OFFSITE PRUNE SKIPPED` for a host clock that runs ahead.
4. Check for a fresh verification marker and run a staging restore from the remote copy. The backup service and its one-off containers have a 128 MB memory limit. In staging, exercise the daily and pre-deploy runs with a representative database and remote object count. Check that encryption, upload, readback, and pruning fit within the limit.

### Restore prerequisites

- Use a trusted recovery machine with a Clavis checkout containing [the restore script](../deploy/restore_offsite.sh). Install a POSIX shell, standard file utilities (including `mktemp` and `tar`), Python 3.11 or newer with SQLite support, AWS CLI v2, and `age`. Use a private, absolute workspace path with an existing writable parent and enough space for the encrypted copy, decrypted database, and temporary install archive.
- Use Docker with Compose v2 that supports `run --pull never` and `up --wait`. Point it at the destination stack's engine, with permission to stop, run, and start its services. Set `COMPOSE_PROJECT_NAME` if the stack uses a project name other than `clavis`. Have a readable `.env.production` for that stack, or set `ENV_FILE` to its path. As in `deploy/deploy.sh`, the script selects shared-host mode when the engine runs the `wished-caddy` container and dedicated mode otherwise. Set `DEPLOYMENT_TARGET` to `shared-host` or `dedicated` to override this, for example while the shared proxy is stopped. Shared-host mode needs its external network. Ensure the data volume and the host backup mount are available on that engine, writable by uid 10001, and have room for the restored database and safety copy. Pause deploys and any other database writers until recovery is complete.
- Export `BACKEND_IMAGE` with an already available, tested image reference on that engine. Use an image that contains the replay module and supports the snapshot schema and the target Firebase configuration. Keep that image reference fixed through the restore. The same image replays deletions, installs the database, and starts the services.
- For `prepare`, set `BACKUP_S3_ENDPOINT`, `BACKUP_S3_REGION`, and `BACKUP_S3_BUCKET` from recovery configuration. Configure the AWS CLI with read-only credentials for the backup prefixes. Set `CLAVIS_RESTORE_KEY` to the selected object key and `CLAVIS_AGE_IDENTITY_FILE` to its readable private identity file. Prefer the most recent usable snapshot. The key timestamp is UTC.
- For `export`, set `NUMER_FUNCTIONS_DIR` to the NUmer checkout's `functions` directory, with its required Node.js version and dependencies installed. Use authorized Firebase Admin Application Default Credentials with Firestore read access. Export `GCLOUD_PROJECT` for the project holding `accountEvents` and `CLAVIS_ACCOUNT_EVENT_ISSUER` for the exact Firebase token issuer of Clavis's configured project. Ensure the Firebase Admin SDK is pointed at the intended project.
- If a verified standalone SQLite snapshot taken immediately before the restore is available, set `CLAVIS_PRE_RESTORE_DB` to its path on the recovery machine before running `export`. The safety copy taken by `prepare` can serve this purpose. If the Docker engine is on another machine, transfer the safety copy securely before using it.

### Download, verify and decrypt

Run the script from the Clavis checkout as a separate process. Set `workspace` to the chosen absolute path, which must be new for `prepare`.

```sh
./deploy/restore_offsite.sh prepare "$workspace"
```

`prepare` downloads the ciphertext, checks its size and SHA-256, decrypts it, and checks SQLite integrity. A failed download prints the end of the AWS CLI error, with URLs and the storage values set in the environment redacted. Review it before sharing, because credentials read from an AWS profile are not matched. It then stops the API and daily backup and takes a local safety copy under `/var/backups/clavis/pre-deploy` if the live database exists. If the live database is known to be unreadable, set `CLAVIS_SKIP_SAFETY_BACKUP=1` for `prepare`. Continue after `prepare` succeeds. The verified database stays in the private workspace for later steps. Use a new workspace if you retry `prepare`.

### Replay account deletions

With both services stopped, export every retained deletion for this Firebase issuer, including those Clavis already acknowledged. If `CLAVIS_PRE_RESTORE_DB` is set, the script also includes the processed deletion IDs from that copy. This can cover events that have expired in NUmer.

```sh
./deploy/restore_offsite.sh export "$workspace"
```

Review the resulting `deletions.json` before installation. It must cover every deletion since the selected snapshot, plus any older deletions absent from the snapshot's `processed_account_events` table. NUmer retains fully delivered events for 90 days. If the exports leave a gap, keep Clavis offline until the missing IDs are recovered and added to the JSON array. Replaying IDs already present is safe. The replay applies the normal Clavis deletion cleanup and records each ID in the same transaction.

### Restore and reopen

After verifying deletion coverage, run:

```sh
./deploy/restore_offsite.sh install "$workspace"
```

The script uses `docker compose run` with `BACKEND_IMAGE` to replay the deletions on a temporary copy. It checks SQLite integrity again and copies the database into the live volume. It starts the API and backup service only after replay and installation succeed. A failed script step cleans its temporary files and preserves the verified database and deletion export in the workspace.

Confirm readiness, check the restored slots and expected deletion records, and verify delivery of any pending NUmer deletions. NUmer's `functions/scripts/requeue_account_events.js --id <event-id> --apply` can retry failed deliveries when the handler is reachable. Remove the private workspace after confirming recovery.

## Verify changes

From the repository root:

```sh
./scripts/verify.sh
cd piano_room_app
flutter build web --debug --no-pub --no-web-resources-cdn --output ../build/standalone-web
```

The standalone build is a separate check. The script checks the backend with ruff, mypy, bandit, and pytest with a 90 percent coverage floor. It then generates localization files, checks formatting, analyzes all Flutter packages, runs their tests, checks layer boundaries on both sides, and requires at least 85 percent feature line coverage.

Backend tests cover the booking rules, the window edges, quota and penalties, idempotent retries, double booking at the database, release deadlines, attendance, privacy between students, token verification, signed account events, configuration guards, and error envelopes. Feature tests cover the HTTP client's parsing, error mapping, clock offset, timeouts, and HTTPS rule. They also cover policy boundaries, privacy, conflicts, stale data, lifecycle changes, responsive layouts, large text, light and dark themes, all locales, labels, contrast, and target sizes.

These tests do not replace a physical-device profile run or a manual TalkBack and VoiceOver review.
