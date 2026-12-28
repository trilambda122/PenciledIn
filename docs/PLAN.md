# Penciled In: first-build plan

Exported from the planning document on 2026-12-21. Owner: Shane Schilling.
This file is the source of truth for scope. `CLAUDE.md` at the repository root holds the working rules.

## Summary

A personal, non-commercial Apple TV app that replaces IMDb and Rotten Tomatoes as the place the watchlist lives. It keeps one list of movies and TV shows, synced across every Apple TV in the house through iCloud.

Decisions made so far:

- **Platform:** tvOS only in the first build, written in SwiftUI in Xcode. No iPhone companion yet.
- **System of record:** the app owns the watchlist. The list starts empty; nothing is imported.
- **Sync:** iCloud (CloudKit), using the paid Apple developer account.
- **Title data:** TMDB (The Movie Database), free for non-commercial use.
- **Scores:** IMDb and Rotten Tomatoes scores shown while browsing, to help decide what to add.
- **Where to watch:** the streaming service for each title, with a button that opens the title in that service’s app where the service allows it.
- **CRUD:** full create, read, update and delete on watchlist entries.

* **Household:** one shared watchlist for the whole household in the first build.
* **TV shows:** tracked as a whole show, not by episode.
* **Name:** Penciled In. The name can change later because the project’s internal identifier is kept neutral.
* **Security:** a prerequisite. No build is installed until the security checks pass.

## Screens in the first build

The app has five screens.

| Screen | What it does |
| --- | --- |
| Watchlist | Poster grid of saved titles. Filter by movies or TV, watched or unwatched, and “my services”. Each card shows the logo of the main service streaming it. |
| Discover | Rows of popular-on-streaming, trending, now playing and upcoming titles, with a filter row for My Services or one streaming service and a second for the decade, which shows that decade's best-rated TV shows or movies, a shelf for each of six genres. (Popular on streaming and both filter rows were added after the first build, 2026-12-27; the genre shelves on 2026-12-28.) The focused card shows its scores. One click adds a title. |
| Search | Find any title on TMDB by name. Text entry by Siri dictation on the remote or the iPhone keyboard prompt. Results show scores on the focused card. |
| Detail | Synopsis, cast, runtime, trailer link, scores, and where to watch grouped by subscription, free, and rent or buy. Buttons: add or remove, mark watched, and “Watch on \[service\]”. |
| Settings | Pick the services you subscribe to and view the required data credits. |

## CRUD functions

Every watchlist entry can be created, read, updated and deleted from the Apple TV, and every change syncs to the other Apple TVs.

| Function | How it works in the app |
| --- | --- |
| Create | Add a title from Discover, Search or its detail screen. A title already on the list cannot be added twice. |
| Read | Browse the watchlist grid, filter and sort it, and open any title’s detail screen. |
| Update | Mark a title watched or unwatched, which records the date watched. Change the “my services” selection. |
| Delete | Remove a title from the list, with a confirmation prompt. Clear all watched titles in one action (proposed). |

Marking a title watched does not delete it. Watched titles stay on the list under the Watched filter until removed.

## Data sources

The app uses three free web services plus iCloud. IMDb and Rotten Tomatoes have no usable public API, so neither is called directly.

| Source | Provides | Cost | Condition or limit |
| --- | --- | --- | --- |
| [TMDB](https://developer.themoviedb.org/docs/faq) | Search, posters, details, cast, trailers, Discover lists, and where-to-watch data (supplied by JustWatch) | Free for non-commercial use | TMDB and JustWatch credits must appear in the app |
| OMDb | IMDb rating, Rotten Tomatoes critic score, Metacritic score | Free key | About 1,000 requests a day; scores are cached to stay under it |
| [Streaming Availability API](https://github.com/movieofthenight/streaming-availability-api) | Per-title links that open a title inside a streaming app | Free plan | Request cap on the free plan, to confirm at signup |
| iCloud (CloudKit) | Watchlist storage and sync across Apple TVs | Included in the developer account | Each Apple TV must be signed in to the same Apple Account |

[Watchmode](https://api.watchmode.com/docs) is the paid alternative for streaming links. It has links built for Apple TV, but only on paid plans.

## Architecture

The watchlist lives in the private iCloud database and everything else is fetched live.

- **Framework:** SwiftUI with SwiftData, hosted in CloudKit.
- **Stored per title:** TMDB ID, media type, title, poster path, date added, watched flag, and date watched.
- **Stored once:** the “my services” selection, also synced.
- **Fetched live:** synopsis, cast, scores and streaming availability, so they stay current. Scores are cached briefly.
- **API keys:** compiled into the app from a configuration file that is kept out of version control.
- **Installation:** from Xcode to each Apple TV, or through TestFlight for over-the-air updates. Builds last one year on the paid account.

## Code organization

The code follows MVVM (Model, View, ViewModel) in four layers, with all logic kept in a separate Swift package so it can be tested without the interface.

| Layer | Contains | Rule |
| --- | --- | --- |
| Views | SwiftUI screens and components | Display and input only. No networking, no business rules. |
| View models | One per screen, holding that screen’s state and actions | All decisions live here: filtering, sorting, what happens on a button press. Fully unit tested. |
| Services | TMDB, scores and streaming-link clients, the watchlist store, the link allow-list | Each sits behind a protocol, so tests substitute fakes and no test touches the network. |
| Models | The watchlist entry, plus plain types for titles, scores and availability | Data only. |

Conventions:

- **Core package:** view models, services and models live in a local Swift package named for the app’s core. The tvOS app target holds only views. A future iPhone app reuses the package unchanged.
- **Folders by feature:** Watchlist, Discover, Search, Detail and Settings each have their own folder of views and view model. Shared pieces such as the poster card sit in a common folder.
- **Dependencies passed in:** each view model receives its services when created. Nothing reaches for a global.
- **Data flow:** screens read the watchlist through SwiftData’s live queries, so iCloud changes appear automatically. Every write goes through the watchlist store, where the rules are enforced and tested.
- **Concurrency:** Swift 6 with strict concurrency checking and async/await throughout, so data-race bugs are caught at compile time.
- **Style:** Apple’s Swift API Design Guidelines, formatted by the swift-format tool that ships with Xcode.

## Security

Security is a prerequisite: no build is installed on an Apple TV until every check in this section passes.

The app’s exposure is small by design. It has no server of its own, no user accounts or passwords, no payments, no web views, and it collects no personal data. The risks that remain are leaked API keys, tampered or malformed data from the web services, and links that open other apps.

| Area | Requirement |
| --- | --- |
| API keys | Never committed to the repository, never written to logs, and stored only in the git-ignored configuration file. Keys are read-only and low-value, and each can be revoked and reissued. |
| Network | HTTPS only. App Transport Security stays fully on, with no exceptions. |
| Watchlist data | Stored only in your private iCloud database, which Apple encrypts in transit and at rest and which only your Apple Account can read. |
| Web service responses | Treated as untrusted. Responses are decoded strictly, and malformed or unexpected data is rejected without crashing. |
| Links into streaming apps | Opened only if they match an allow-list of known streaming services. A link returned by a web service is never opened as-is. |
| Third-party code | None. The app uses Apple frameworks only. Any package added later is pinned to a version and reviewed first. |
| Privacy | No analytics, tracking or advertising. Search terms go to TMDB only as needed to return results. A privacy manifest declares the app’s data use. |
| Future credentials | Any sign-in token or user secret added later is stored in the Keychain, never in plain storage. |
| Accounts | Two-factor authentication on the Apple developer account and on GitHub. The repository is private. |

Security checks:

1. **Every commit:** an automated secret scan blocks any commit that contains a key or token.
2. **Every commit:** Xcode’s static analyzer runs with warnings treated as errors.
3. **Every feature:** security tests cover the link allow-list and the handling of malformed responses, alongside the feature’s other tests.
4. **Every merge:** a security review of the changed code against this section before it reaches `main`.
5. **Every installed build:** a full pass of this section, recorded with the build’s version tag.

One limit applies to the personal build: keys compiled into an app can be extracted by someone who has the app file. The app file exists only on your own devices, so the exposure is contained. A public release would move the keys to a small server that the app calls, which is noted with the App Store release item.

## Design

The app follows Apple’s Human Interface Guidelines for tvOS and is built from native components, so it looks and behaves like Apple’s own TV app.

- **Native components first:** standard tvOS tab bar, shelves, poster cards and buttons. These bring the current system look, focus behaviour and motion without custom work, and they update with each tvOS release.
- **Focus is the interface:** every screen is designed around what is focused. Focused posters lift, tilt and show their title and scores; movement between items is predictable in all four directions.
- **Artwork carries the screen:** the detail screen uses full-width backdrop art with the title’s logo artwork over it, and text sits on a legible material layer. TMDB supplies posters, backdrops and logos.
- **Ten-foot legibility:** large type in the system font, high contrast, short labels, and content kept inside the TV-safe area.
- **No blank moments:** placeholder cards while artwork loads, cached images, and designed empty and error states for each screen.
- **Accessibility:** VoiceOver labels on every control, and support for Reduce Motion and Increase Contrast.
- **Layered app icon:** tvOS icons are built from layers that shift when focused. The icon is designed with the app, not added at the end. Its theme is a pencil-sketched ticket stub or movie poster, which supplies the film reference the name lacks.
- **Top Shelf (proposed):** when the app sits in the top row of the Home Screen, the next titles on the watchlist appear above it and open directly.

* **Chosen look:** a dark background with pencil details. The focus ring is a hand-drawn outline, the selected filter is circled by hand, watched titles get a penciled check and strike-through, and service labels are ticket stubs. A light paper version was considered and not chosen, because a bright screen is uncomfortable in a dark room.
* **Typefaces:** Bebas Neue, a condensed movie-poster face, for headings. Caveat, a handwriting face, for short pencil notes only. Apple’s system font for everything else.

Design process:

1. Mock up the five screens and agree the look before any interface code is written.
2. Build each screen to match its mockup.
3. Review each screen on a real Apple TV from couch distance, since the simulator hides focus, motion and legibility problems.

## Testing

Tests are written alongside each feature, and the full suite must pass before every commit.

| Layer | What it covers | How |
| --- | --- | --- |
| Unit tests | Watchlist rules (no duplicates, watched toggle and date, filters, sorting), decoding of TMDB, OMDb and streaming-link responses, score caching, and the link fallback logic | Swift Testing, run on every change |
| Data tests | Create, read, update and delete against the real data model | In-memory SwiftData store with CloudKit switched off |
| UI tests | The main flows: add from Search and Discover, mark watched, remove, filter | XCUITest on the Apple TV simulator |
| Manual checks | iCloud sync between two Apple TVs, and “Watch on \[service\]” links into each streaming app | On real devices; the simulator cannot verify either |

Two design rules make this possible:

- **No live API calls in tests:** every web service sits behind a protocol, and tests use saved sample responses. Tests stay fast and do not spend the free request quotas.
- **Logic outside the views:** filtering, sorting, deduplication and link selection live in plain Swift types that can be tested without the interface.

## Version control

The project is a Git repository from the first commit, with a private GitHub remote as the off-machine copy.

- **Branching:** `main` always builds and passes the suite. Each feature is built on its own branch and merged when its tests pass.
- **Commits:** small, one logical change each, with a message that says what changed and why.
- **Secrets:** the three API keys live in a git-ignored configuration file, with a committed template showing the expected names. Keys are never committed.
- **Ignored files:** Xcode user settings and build output are excluded through a standard `.gitignore`.
- **Tags:** each build installed on the Apple TVs gets a version tag, so any installed build can be traced to its code.

Automated runs on every push (Xcode Cloud or GitHub Actions) can be added later.

## Known limits

Five limits come from the data sources and from tvOS, not from the design.

- **Netflix links:** [community reports](https://community.home-assistant.io/t/appletv-integration-deep-link-urls-which-are-working/592862) say Netflix stopped accepting title links on Apple TV in September 2025. The button will likely open Netflix to its home screen. This needs testing on the device.
- **TV show scores:** OMDb usually returns only the IMDb rating for series. Rotten Tomatoes scores are reliable for movies.
- **Audience score:** the Rotten Tomatoes audience score is not available.
- **Text entry:** typing on the Apple TV remote is slow. Discover rows, Siri dictation and the iPhone keyboard prompt reduce it.
- **Region:** streaming availability is shown for the United States only.

## Deferred to a future version

These are left out now and can be added later without rework.

- **Personal fields:** your own rating, a priority flag and a short note on each entry
- **Companion apps:** iPhone or Mac versions for adding titles away from the TV
- **Separate lists:** one list per household member. Every entry is stored against a named list from the start, so more lists can be added without restructuring the data
- **Episode tracking:** episode-by-episode progress for TV shows
- **Alerts:** notice when a title arrives on or leaves a service
- **App Store release:** would need a commercial agreement with TMDB, a trademark clearance of the app name, and moving the API keys to a server

* **AI features:** natural-language search and “what should I watch tonight” picks
* **IMDb import:** one-time import of an existing IMDb watchlist from its CSV export

## Setup before coding starts

These steps need your Apple developer signing and your own accounts.

**1. Accounts and tools**

- [ ] Confirm your Apple Developer Program membership is active at developer.apple.com/account.
- [ ] Confirm two-factor authentication is on for your Apple Account and for GitHub.
- [ ] Update Xcode to the current version and install the tvOS platform when it prompts, so the Apple TV simulator is available.
- [ ] Check that every Apple TV in the house is signed in to the same Apple Account with iCloud on, and is running current tvOS.

**2. API keys**

- [ ] TMDB: create a free account at themoviedb.org, open Settings, then API, request a developer key for personal use, and copy the long “API Read Access Token”.
- [ ] OMDb: at omdbapi.com choose API Key, pick the free tier, and activate the key from the email it sends.
- [ ] Streaming Availability API: sign up for the free plan and copy the key.
- [ ] Store all three keys in your password manager. Do not paste them into this chat; you will enter them into a local file that never leaves your Mac.

**3. Xcode project**

- [ ] Create a new project: tvOS, App. Product name PenciledIn as one word (the display name Penciled In is set separately), your paid team, and a neutral bundle identifier such as com.yourname.watchlist.
- [ ] In the same dialog set Interface to SwiftUI, Storage to SwiftData, tick “Host in CloudKit”, and set Testing System to “Swift Testing with XCTest UI Tests”.
- [ ] When saving, tick “Create Git repository on my Mac”. The planning documents sit beside the .xcodeproj file in the same repository.
- [ ] In the target’s Signing & Capabilities tab, under iCloud, tick CloudKit and add a container named iCloud. followed by your bundle identifier.
- [ ] Run the empty app once on the Apple TV simulator to confirm it builds and signs.

**4. GitHub**

- [ ] Create a new private repository with no README, licence or .gitignore, and leave it empty. Created: https://github.com/trilambda122/PenciledIn

**5. Connect the project**

- [ ] Open this chat in the Claude desktop app on the Mac that has the project.
- [ ] Choose “Add folder” from the + menu and select the Penciled In project folder.

**Later, before the first install on a TV**

- [ ] Pair one Apple TV with Xcode: on the Apple TV open Settings, Remotes and Devices, Remote App and Devices, then in Xcode open Window, Devices and Simulators.
