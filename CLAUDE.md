# Penciled In

A personal, non-commercial Apple TV (tvOS) app that keeps one household watchlist of movies and TV shows, synced across Apple TVs through iCloud. Owner: Shane Schilling.

This file holds the working rules. Read these before writing code:

- `docs/PLAN.md`: scope, data sources, architecture, testing, security. The source of truth for what to build.
- `docs/DESIGN.md`: colors, type, layout, components, and a description of each screen.
- `docs/mockups/`: the approved screens as 1920x1080 images. Match these.
- `docs/SECURITY.md`: security requirements and the checklist that gates every installed build.
- `docs/API-NOTES.md`: how the three web services are used.

## Rules that are not negotiable

1. **Security gates every build.** No build is installed on an Apple TV until `docs/SECURITY.md` passes in full.
2. **Secrets never enter Git or logs.** API keys live only in `Config/Secrets.xcconfig`, which is git-ignored. Never print, log, commit, or paste a key. Never put a key in a test fixture.
3. **Tests come with the feature.** Every feature ships with its tests in the same branch. The full suite passes before every commit.
4. **No third-party code.** Apple frameworks only. Do not add a Swift package, CocoaPod, or vendored source without asking Shane first.
5. **Stay in scope.** Build only what `docs/PLAN.md` lists for the first build. Everything under "Deferred to a future version" is out. If a task seems to need a deferred feature, stop and ask.
6. **Ask before changing the data model.** Once the CloudKit schema has been used on a real device, model changes need a migration plan. Ask first.

## Architecture: MVVM in four layers

| Layer | Lives in | Rule |
| --- | --- | --- |
| Views | The tvOS app target | SwiftUI only. Display and input. No networking, no business rules. |
| View models | `PenciledInCore` package | One per screen. `@Observable`. All decisions live here. Fully unit tested. |
| Services | `PenciledInCore` package | Each behind a protocol: `TitleCatalog` (TMDB), `ScoreProvider` (OMDb), `StreamingLinkProvider`, `WatchlistStore`, `LinkAllowList`. |
| Models | `PenciledInCore` package | Data only. |

- `PenciledInCore` is a local Swift package at the repository root. The app target imports it and holds only views. A future iPhone app will reuse it unchanged.
- Views are grouped by feature: `Watchlist`, `Discover`, `Search`, `Detail`, `Settings`, plus `Shared` for common components such as the poster card.
- View models receive their services through their initializer. No singletons, no globals.
- Screens read the watchlist through SwiftData `@Query`, so iCloud changes appear automatically. Every write goes through `WatchlistStore`, where the rules are enforced: no duplicate TMDB IDs, and marking watched records the date.
- Swift 6 language mode with strict concurrency. `async`/`await` throughout. No completion handlers.
- Follow Apple's Swift API Design Guidelines. Format with the `swift-format` that ships with Xcode.

## Data model

SwiftData with CloudKit (private database). CloudKit imposes constraints:

- Every stored property is optional or has a default value.
- No `@Attribute(.unique)`. Deduplicate on TMDB ID in `WatchlistStore`.
- Relationships are optional.

Stored per watchlist entry: TMDB ID, media type (movie or TV), title, poster path, date added, watched flag, date watched, and a list identifier. The first build has exactly one list and shows no list picker; the identifier exists so per-person lists can be added later without restructuring.

Stored once: the "my services" selection, also synced.

Everything else (synopsis, cast, scores, availability) is fetched live. Scores are cached briefly to stay under the OMDb daily quota.

A TV show is one entry, tracked as a whole show. There is no season or episode tracking.

## Testing

- Unit tests use Swift Testing and live in the `PenciledInCore` package tests.
- Data tests run against an in-memory SwiftData container with CloudKit off.
- UI tests use XCUITest on the Apple TV simulator and cover the main flows: add from Search and Discover, mark watched, remove, filter.
- No test makes a network call. Services are replaced by fakes that return saved sample responses from `Tests/Fixtures`.
- Security tests are required for the link allow-list and for malformed web service responses.
- iCloud sync and links into streaming apps are verified by hand on real devices. Record the result in `docs/SECURITY.md`.

Commands:

```
# Core logic, fast, no simulator
swift test --package-path PenciledInCore

# Full suite on the Apple TV simulator
xcodebuild test -scheme PenciledIn -destination 'platform=tvOS Simulator,name=Apple TV 4K (4th generation)'
```

Adjust the simulator name to one that `xcrun simctl list devices` shows.

## Git

- `main` always builds and passes the suite.
- One branch per feature, named `feature/<short-name>`. Merge when its tests pass and the security review of the changed code is done.
- Small commits, one logical change each. The message says what changed and why.
- Tag every build installed on an Apple TV: `v<version>-b<build>`.
- The pre-commit secret scan (`scripts/secret-scan.sh`) must be installed as a Git hook and must pass. Never bypass it with `--no-verify`.
- The remote is the private GitHub repository `https://github.com/trilambda122/PenciledIn`. Add it as `origin`. Do not push until the secret scan hook is installed and passes on the full history.

## Bugs and feature requests

- The list lives in GitHub Issues on the `origin` repository, not in a file. Read it with `gh issue list`.
- Two labels only: `bug` for something that is wrong, `enhancement` for something wanted.
- A commit that resolves an issue says so in its message, for example `Fixes #12`, so the issue closes when the commit reaches `main`.
- An issue is a request, not approval. The rules above still apply: stay in scope, and ask before changing the data model.

## Design

- Build from native tvOS components: the system `TabView` tab bar, system focus engine, standard buttons. The pencil motif goes on content, not on system chrome.
- Use the system font for interface text. The mockups show Inter only as a stand-in for it.
- Headings use Bebas Neue. Short handwritten notes use Caveat Bold. Bundle both font files with their licence files; both are distributed under the SIL Open Font License, which must be confirmed at download.
- Poster tiles in the mockups are placeholders with invented titles. The real app shows TMDB poster images, which carry their own title art. Do not overlay a text title on a real poster.
- Verify each screen with Xcode Previews against its image in `docs/mockups/`, then on a real Apple TV.
- Support VoiceOver labels on every control, Reduce Motion, and Increase Contrast.

## Project facts

- Display name: Penciled In. Product and module name: `PenciledIn`.
- CloudKit container: `iCloud.shane.PenciledIn`, created 2026-12-21. Do not rename the bundle identifier or the container; synced data is tied to them. The display name can change freely.
- Platform: tvOS only in the first build. Target the current tvOS release.
- Required credits in Settings: TMDB, JustWatch, and OMDb. Exact wording is in `docs/DESIGN.md`.
- Known limits are listed in `docs/PLAN.md`. Do not try to engineer around them without asking.

## First session tasks, in order

1. Confirm the repository root is this folder and that `git status` works. If no repository exists, run `git init` here so the docs and the Xcode project share one repository.
2. Confirm `.gitignore` is in place and that `Config/Secrets.xcconfig` is ignored. Then make the first commit.
3. Write `scripts/secret-scan.sh` and install it as the pre-commit hook. It must block any commit containing a value from `Config/Secrets.xcconfig` or a long token-like string in a tracked file. Once it passes on the full history, add the `origin` remote and push `main`.
4. Wire `Config/Secrets.xcconfig` into the app target's build configuration and expose the three keys to the app through `Info.plist` build settings. Ask Shane to fill in the key values himself; do not ask him to paste them into a chat.
5. Create the `PenciledInCore` local package with its test target, and add it to the app target.
6. Build the data model and `WatchlistStore` with full tests: create, read, update, delete, duplicate rejection, watched date.
7. Stop and report before starting any screen.
