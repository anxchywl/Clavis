# Repository rules

## Host and architecture

NUmer mounts the online-only `piano_room_feature` from a Clavis git tag in NUmer's
`pubspec.yaml`. The standalone `piano_room_app` is a development host. The dependency
direction is `piano_room_app -> piano_room_feature -> numer_ui`. Hosts use the
feature's public entry points. The feature never imports a host.

The host owns identity, theme, locale, and navigation chrome. NUmer wraps the
feature's nested navigator in `NumerModuleScaffold`. The feature's `onBooked` and
`onReleased` hooks let NUmer update the account's Upcoming items and reminders.
The host checks the account before applying late callbacks.

Domain is pure Dart. Application depends on domain interfaces. Presentation never
imports data. Data factories assemble dependencies. The backend keeps domain free
of frameworks and storage, puts application dependencies behind protocols, and
decides booking rules with server time. Never describe mocks as production enforcement.

## UI and localization

Use NUmer's `docs/DESIGN.md` and map existing module colours
to theme roles as described in section 9. The `numer_ui` package supplies tokens
and components, is pinned by a `numer-ui-v<version>` git tag, and changes only in
NUmer. Reuse existing `AppColors`, `AppTextStyles`, and `AppSpacing` tokens at
compatibility call sites. Use the `Numer*` API for new UI. Give every icon-only
control a tooltip or semantics label.

Every visible string belongs in the EN, RU, and KK ARB files in
`piano_room_feature/lib/src/l10n/arb/`. Follow NUmer's design copy rules.

## Identity and account events

For each HTTP attempt, await the host's `idToken({forceRefresh})` provider. Never
store or log tokens. On a 401, call `onSessionExpired` once per request. On true,
retry once by calling the provider again. On false or a second 401, use the existing
unauthorized path. Key module state on the account id (the Firebase uid in NUmer).

NUmer production uses `AUTH_ADAPTER=firebase`. The `numer_identity` resolver
verifies Firebase ID tokens, uses the uid as the student subject, and reads the
operator role on each request. Production Firebase mode requires
`FIREBASE_PROJECT_ID` and `ACCOUNT_EVENTS_SECRET`. The development adapter is
refused in production. The legacy `host` JWT adapter remains selectable there.

`backend/app/api/account_events.py` handles signed `POST /internal/v1/account-events`
deliveries and is idempotent on event id. A matching `account.deleted` event releases
confirmed slots whose start is at or after server time, deletes remembered booking
requests and the weekly limit, and replaces the subject on all booking rows with
`deleted-account`. It keeps the booking records and processed event ids.
Authenticated requests reject subjects whose `deleted_<uid>` event was processed.
A deletion for another issuer returns 503 and stays pending in NUmer.
`account.disabled` is acknowledged and recorded only.

## Conventions

Where this file is silent, follow section F of NUmer's `docs/numer2/DECISIONS.md`.

| Topic | Rule |
|---|---|
| Comments | Explain intent only where it is non-obvious. Use one lowercase line without trailing punctuation. Avoid docstrings and block comments. Fix existing comments only in files the task already edits. |
| Language | Use English for code, comments, docs, and commits. |
| Commits | Use a conventional prefix and a lowercase imperative subject. Omit a final period, body, and trailers. |
| Shape | Follow existing patterns. Prefer early returns, small single-purpose functions, descriptive names, and lower-snake-case Dart filenames with the appropriate suffix. |
| Leftovers | Omit debug prints, commented-out code, temporary variables, and emoji. |
| Errors | Catch the specific failures you handle and surface unhandled failures. |
| Scope | Keep changes scoped. Edit existing files where possible and avoid unrequested features, abstractions, dependencies, or error handling. |
| Secrets | Keep secrets out of code and build defines. |
| Docs | Give each subject one owner and fix affected docs in the same change. |
| Servers | Executors deliver server work as scripts and a runbook for the owner to run. Executors do not connect to servers. |

## Verification

Run `./scripts/verify.sh` and a standalone host build before reporting completion.
See [verification commands](docs/INFRASTRUCTURE.md#verify-changes). Keep feature line
coverage at least 85 percent and backend coverage at least 90 percent. Test meaningful
outcomes. Use `flutter_test` with hand-written fakes only and mirror the source tree.

## Known debt

- Production settings still allow and default to the legacy `host` JWT adapter, which conflicts with NUmer's Firebase-only production contract. See [backend/app/config.py:37](backend/app/config.py#L37) and [the production guard](backend/app/config.py#L176).
