# Penciled In

A personal Apple TV app that keeps one household watchlist of movies and TV shows, with IMDb and Rotten Tomatoes scores and where each title is streaming.

## Where things are

| Path | Contents |
| --- | --- |
| `CLAUDE.md` | Working rules for any Claude coding session. Read first. |
| `docs/PLAN.md` | Scope and decisions for the first build. |
| `docs/DESIGN.md` | Design specification. |
| `docs/mockups/` | The approved screens as images. |
| `docs/SECURITY.md` | Security requirements and the per-build checklist. |
| `docs/API-NOTES.md` | Notes on the three web services. |
| `Config/Secrets.example.xcconfig` | Template for the API keys. |
| `Config/App.xcconfig` | The app target's base build configuration. Includes `Secrets.xcconfig` when it exists. |
| `scripts/` | The secret scan and the script that installs it as the pre-commit hook. |
| `PenciledIn.xcodeproj` | The Xcode project. |
| `PenciledIn/` | The app target: views only. |
| `PenciledInCore/` | The core Swift package: models, services, view models, and their tests. |

## Setup

1. Copy `Config/Secrets.example.xcconfig` to `Config/Secrets.xcconfig` and fill in the three API keys.
2. Run `scripts/install-hooks.sh` once per clone. It installs the secret scan as the Git pre-commit hook.
3. Open the Xcode project and run the app on the Apple TV simulator.

`Config/Secrets.xcconfig` is git-ignored and must never be committed.
