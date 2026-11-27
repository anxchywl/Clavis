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

The store keeps the booking rows under `deleted-account`, including their slots and past attendance, and updates their modification timestamps. It records handled event ids and times so retries are harmless. Backups taken before the deletion still hold the subject until `BACKUP_KEEP` newer copies replace them. Restoring one brings the subject back, and NUmer does not resend a delivered event.

## CI and deployment

CI runs on pushes to `main` and on pull requests. Change filters gate the backend, Flutter, and deployment jobs. CI checks the backend (format, lint, types, bandit, tests with a 90 percent floor) and the Flutter packages (format, analyze, tests, 85 percent feature floor). It also builds a debug APK and shellchecks the deploy scripts. It validates both production compose shapes, builds the image, and scans the full history with gitleaks and the backend and standalone app lockfiles with osv-scanner. Actions are pinned to commit SHAs. `backend/tests/unit/test_ci_policy.py` fails the build if a pin, a permission block, a scan, or a deployment guard is removed.

A tag matching `v*.*.*` deploys. `Deploy` stops before touching anything if a secret is missing or CI has not passed on that exact commit. It connects over SSH with a pinned host key and runs `deploy/deploy.sh` in the checkout on the host. Then it checks `/health/ready` from outside. The owner can run the workflow with an older tested commit that supports Firebase and the live database schema.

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

The container runs as uid 10001 on a read-only root file system. The data volume is its only persistent writable mount. A temporary file system is also mounted for scratch files. `clavis-backup` takes an online SQLite backup once a day into the host backup directory, keeps the newest `BACKUP_KEEP` copies, and checks each copy's integrity. To restore one, stop `clavis-api`, copy the file over clavis.sqlite3 in the `clavis_clavis-data` volume, and start it again. The backups stay on the same disk, so they cover mistakes, not a lost host.

Before Compose replaces the API, the deploy script uses SQLite's online backup API. It writes an integrity-checked copy to `/var/backups/clavis/pre-deploy` and keeps the newest `BACKUP_KEEP` copies in that directory. A failed backup aborts the deployment. A first deployment with an empty volume skips the copy.

Automatic rollback reuses the production environment file, so the previous API image must support Firebase and its container must have been running before deployment. The script checks Firebase support in the image itself. If startup or readiness fails during the upgrade from a host-only image such as v0.1.x, the script stops the failed release and leaves the live schema and pre-deploy backup available for recovery. Recover with a tested Firebase image that supports the live schema.

For a Firebase-capable previous image, rollback stops the API and checks the live database against that image's schema version. It resets `PRAGMA user_version` from 2 to 1 before starting a schema 1 image. Schema 2 only added the handled account events table, so the table and any writes made since the backup stay in the live database. A database already supported by the previous image needs no version change. For any other downgrade, rollback stops with an error and leaves the pre-deploy copy available for recovery.

The service is one process with one connection. A second replica needs a shared database first.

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
