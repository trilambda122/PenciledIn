# Penciled In: security requirements and build checklist

Security is a prerequisite. No build is installed on an Apple TV until every item in the build checklist below passes.

## Exposure

The app has no server of its own, no user accounts or passwords, no payments, and no web views, and it collects no personal data. The risks that remain are:

1. An API key leaking through the repository, logs, or a crash report.
2. Tampered or malformed data arriving from a web service.
3. A link from a web service opening something other than a known streaming app.

## Requirements

| Area | Requirement |
| --- | --- |
| API keys | Stored only in `Config/Secrets.xcconfig`, which is git-ignored. Never committed, never logged, never placed in a test fixture. Each key is read-only and can be revoked and reissued. |
| Network | HTTPS only. App Transport Security stays fully on. No `NSAllowsArbitraryLoads`, no per-domain exceptions. |
| Request building | Build every URL with `URLComponents`. Never concatenate user input into a URL string. |
| Watchlist data | Stored only in the private iCloud database. |
| Web service responses | Treated as untrusted. Decode with strict `Codable` types. Reject malformed or unexpected data without crashing. Bound sizes: cap list lengths and string lengths read from a response. |
| Links into streaming apps | Opened only when the scheme and host match the allow-list of known streaming services. A link from a web service is never opened as received. |
| Images | Loaded only from the TMDB image host over HTTPS. |
| Third-party code | None. Apple frameworks only. |
| Logging | No keys, tokens, or full request URLs that contain a key. OMDb requires its key in the query string, so OMDb request URLs are never logged. |
| Privacy | No analytics, tracking, or advertising. A privacy manifest (`PrivacyInfo.xcprivacy`) declares the app's data use and any required-reason API use. |
| Future credentials | Any sign-in token or user secret added later is stored in the Keychain. |
| Accounts | Two-factor authentication on the Apple developer account and on GitHub. The GitHub repository is private. |

## Checks and when they run

| When | Check |
| --- | --- |
| Every commit | `scripts/secret-scan.sh` runs as the pre-commit hook and blocks any commit containing a key or token. |
| Every commit | The build has no warnings. Xcode's static analyzer reports nothing. |
| Every feature | Security tests cover the link allow-list and malformed-response handling. |
| Every merge to `main` | A security review of the changed code against the requirements table. |
| Every installed build | The full build checklist below, recorded in the log. |

## Build checklist

Complete every item before installing a build on an Apple TV.

- [ ] `git log -p` and the working tree contain no API key. The secret scan passes on the full history.
- [ ] `Config/Secrets.xcconfig` is listed in `.gitignore` and is not tracked.
- [ ] `Info.plist` has no App Transport Security exceptions.
- [ ] Every outgoing request uses HTTPS. Search the source for `http://` and confirm no matches outside comments and tests.
- [ ] No `print`, `Logger`, or `os_log` call outputs a key, token, or OMDb request URL.
- [ ] The link allow-list tests pass, including rejected cases: unknown scheme, unknown host, look-alike host, `javascript:` and `file:` URLs.
- [ ] The malformed-response tests pass for all three web services: empty body, wrong types, missing fields, oversized arrays, invalid UTF-8.
- [ ] No third-party package is present. `Package.resolved` lists no remote dependencies.
- [ ] The privacy manifest is present and accurate.
- [ ] The full test suite passes, and the static analyzer reports nothing.
- [ ] The build is tagged in Git.

## Build log

Record each installed build here.

| Date | Version and build | Git tag | Checklist passed | Sync checked on two Apple TVs | Streaming links checked | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| 2026-12-21 | 1.0 (1) | `v1.0-b1` | Not recorded at the time | Not recorded | Checked in use: HBO Max and Apple TV opened at the title; Netflix opened at its home; the Trailer button opened YouTube without the video | Row added on 2026-12-27 from the tag and from user testing notes. |
| 2026-12-27 | 1.1 (1) | `v1.1-b1` | Yes, every item, on the tagged commit | Not rechecked; the data model is unchanged since `v1.0-b1` | Trailer plays the video (`youtube://watch/<id>`), confirmed on the "Gym" Apple TV with this code before the version number was raised. Netflix opens at its home under the "Go to Netflix" label; five link forms were tried and none opens a title (`docs/API-NOTES.md`). | Adds the "Go to" label, the "Popular on streaming" shelf and the Discover service filter. Secret scan clean on the index and 29 commits. Analyzer reports nothing. 381 core, 17 app and 13 UI tests pass on the tvOS 27.3 simulator. The only build message is the App Intents metadata tool noting the app has no App Intents. |
| 2026-12-27 | 1.2 (1) | `v1.2-b1` | Yes, every item, on the tagged commit | Not rechecked; the data model is unchanged since `v1.0-b1` | No link code changed since `v1.1-b1`. | Adds the Discover decade filter. Its code was run on the "Gym" Apple TV from Xcode while still numbered 1.1, before this checklist was run; the owner reported it working. Secret scan clean on the index and 32 commits. Analyzer reports nothing. 394 core, 17 app and 14 UI tests pass on the tvOS 27.3 simulator. The only build message is the App Intents metadata tool noting the app has no App Intents. |

## Known limit of the personal build

Keys compiled into an app can be extracted by someone who has the app file. The app file exists only on the owner's devices, so the exposure is contained. A public release must move the keys to a small server that the app calls. That work is listed with the deferred App Store release in `docs/PLAN.md`.

## If a key leaks

1. Revoke the key at its provider and issue a new one.
2. Put the new key in `Config/Secrets.xcconfig`.
3. If the key reached Git, rewrite the history to remove it and force-push, then confirm with the secret scan.
4. Record the incident in the build log.
