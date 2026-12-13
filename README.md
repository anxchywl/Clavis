# Clavis

A booking app for the NU Piano Room (Block D6, Room 055). Students see the
week's one-hour slots, book up to two a week, and release a slot they cannot
use.

NUmer hosts the Piano Room feature with Firebase sign-in. The backend enforces
booking rules with server time. The standalone app is a debug demo with sample
data and an optional development backend.

## Features

- The whole week on one screen: seven days by thirteen hours from 09:00 to
  22:00, with other students' hours shown only as taken
- Pick up to two hours and book them with one tap
- A tap on your own hour releases it
- This week and the next, turned by a word or a swipe
- Booking for next week opens on Sunday from 21:00 to 22:00, Almaty time, and a
  host can offer a bell that reminds of it
- English, Russian and Kazakh, in light and dark mode
- A backend that commits each booking atomically, replays retries safely and
  decides every rule with server time
- Operator endpoints for attendance and penalties

## Getting started

Flutter 3.38.5, Python 3.12, `uv`, and Docker for the container. The app runs
on iOS, Android and web.

On sample data, with no backend:

```bash
cd piano_room_feature && flutter pub get && flutter gen-l10n
cd ../piano_room_app && flutter pub get && flutter run
```

Add `--dart-define=PIANO_LOCALE=ru` or `kk` to change the language, and
`--dart-define=PIANO_SCENARIO=conflict` to load another sample case.

Run `./scripts/verify.sh` for backend and Flutter checks, tests, and coverage
floors. [Development and verification](docs/INFRASTRUCTURE.md) covers settings,
sample cases, and the local backend.

## Structure

`piano_room_app -> piano_room_feature -> numer_ui`

| Package | Holds |
|---|---|
| `piano_room_app` | The development host: theme, locale, and a sample or remote session |
| `piano_room_feature` | The feature itself: domain rules, controller, screen, strings and the HTTP client |
| `numer_ui` | NUmer's design tokens and components, fetched from the NUmer repository by git tag |
| `backend` | The FastAPI service: booking rules, SQLite store, token verification |
| `docker`, `deploy` | Compose files and the preflight and deploy scripts |

## Documentation

| File | Owns |
|---|---|
| [docs/PRODUCT.md](docs/PRODUCT.md) | Booking rules and what the demo leaves out |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Layers and how they depend on each other |
| [docs/API.md](docs/API.md) | Endpoints, wire shapes, error codes and the security contract |
| [docs/INFRASTRUCTURE.md](docs/INFRASTRUCTURE.md) | Toolchain, sample cases, settings, checks and deployment |
| [AGENTS.md](AGENTS.md) | Coding rules for anyone working here |

## Limits

- **Room eligibility.** The access list and university email domain are room
  rules without an app or backend check.
- **One server process.** Bookings live in one SQLite file. That is enough for
  one room, but a second replica would need a shared database.
- **No operator screen.** Attendance and penalties go through the operator
  endpoints only.
