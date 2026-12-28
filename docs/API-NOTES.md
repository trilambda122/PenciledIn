# Penciled In: web service notes

Three web services supply data. Each sits behind a protocol in `PenciledInCore`. These notes were written during planning from general knowledge of the services, not from a live integration. Confirm every endpoint, parameter, and field against the provider's current documentation before relying on it, and save real sample responses into `Tests/Fixtures` with any key removed.

## TMDB (The Movie Database): `TitleCatalog`

- Documentation: https://developer.themoviedb.org
- Base URL: `https://api.themoviedb.org/3`
- Authentication: the API Read Access Token, sent as `Authorization: Bearer <token>`. Keep it out of the query string. A live call to `/authentication` with this token succeeded on 2026-12-21.
- Terms: free for non-commercial use, with attribution in the app.

Expected uses:

| Need | Endpoint |
| --- | --- |
| Search movies and TV together | `/search/multi` |
| Trending this week | `/trending/all/week` |
| Popular on streaming | `/discover/movie` and `/discover/tv` |
| Best of a decade, by genre | `/discover/movie` or `/discover/tv`, one request per shelf |
| Now playing in theaters | `/movie/now_playing` |
| Coming soon | `/movie/upcoming` |
| Movie detail | `/movie/{id}` with `append_to_response=credits,videos,watch/providers,external_ids,images` |
| TV detail | `/tv/{id}` with the same `append_to_response` |
| Where to watch, for the Watchlist's service stubs and My Services filter | `/movie/{id}/watch/providers` and `/tv/{id}/watch/providers` |
| IMDb ID of a title in a list, for looking up its scores | `/movie/{id}/external_ids` and `/tv/{id}/external_ids` |
| Image sizes and base URL | `/configuration` |

Status: implemented as `TMDBTitleCatalog` and confirmed against the live service on 2026-12-21. Saved responses are in `PenciledInCore/Tests/PenciledInCoreTests/Fixtures/tmdb`.

- `/configuration` is not called. The image host (`image.tmdb.org`) and sizes are fixed in `TMDBImage`, so the host can never come from a response.
- Detail requests add `include_image_language=en,null`; without it the appended `images` list has no logos.
- `/movie/now_playing` and `/movie/upcoming` are requested with `region=US`. Their items carry no `media_type`.
- "Popular on streaming" is two requests, `/discover/movie` and `/discover/tv`, confirmed live on 2026-12-27. Both send `sort_by=popularity.desc`, `watch_region=US`, `with_watch_monetization_types=flatrate` (included with a subscription) and `include_adult=false`. To look on particular services they add `with_watch_providers` with the TMDB provider numbers joined by `|`, which means any one of them. The two lists are mixed in turn, movie then show. Items carry no `media_type`; the path gives it.
- Both requests send `vote_count.gte=300` (added 2026-12-27). TMDB's popularity follows recent attention, so without it the shelf held titles with a dozen votes. At 300 those are gone, and a new release appears only once it has been rated that often. It does not remove long-running procedurals such as Law & Order and NCIS, which have thousands of votes.
- The TV request adds `without_genres=10763,10766,10767` (News, Soap, Talk). Without it the top of the list is daily talk shows and soaps.
- The shelves for a decade use the same discover requests with `sort_by=vote_average.desc`, a date range, and `vote_count.gte`, confirmed live on 2026-12-27. Movies are dated with `primary_release_date.gte` and `.lte`, TV shows with `first_air_date.gte` and `.lte`, so a show belongs to the decade it first aired in. "Older" sends only the `.lte` date, 1959-12-31. The streaming and provider parameters are unchanged, and the TV request keeps `without_genres`.
- The vote minimum depends on the era, because old titles and TV shows have far fewer votes. Movies: 1,000 from 2000 on, 300 before. TV shows: 300 from 2000 on, 100 for the 70s to 90s, 25 for the 60s and older. The 2020s, 80s, 60s and Older lists were checked at those values: each filled a shelf across all services (23 TV shows before 1960 was the smallest). Lower values let titles with a few dozen votes lead the recent decades. One service and an old decade can leave only a handful: Netflix had two 80s TV shows.
- Each decade shelf is one genre (added 2026-12-28, genre numbers confirmed live that day). The request adds `with_genres`, with the numbers joined by `|` for any one of them. Comedy 35, Drama 18, Crime 80 and Animation 16 are the same for movies and TV. Sci-Fi & Fantasy is 10765 for TV and `878|14` (Science Fiction, Fantasy) for movies. Action & Adventure is 10759 for TV and `28|12` (Action, Adventure) for movies.
- Every decade shelf but Animation adds 16 to `without_genres`, whose numbers are joined by commas to leave out a title with any one of them: `without_genres=16` for movies and `10763,10766,10767,16` for TV. Without this, animation led the 80s TV list, as TMDB's ratings favour it.
- Every decade shelf but Animation also sends `with_original_language=en` (added 2026-12-28, confirmed live that day). Sorted by rating, a third to a half of the old movies and recent TV shows on a shelf were made in another language; with it the 80s Sci-Fi & Fantasy movies go from 119 titles to 107, all made in English. It goes by the language a title was made in, so British and Australian titles stay and a dubbed title goes. The Animation shelf does not send it, since much of the best animation is Japanese: its 90s TV list is led by One Piece, Slam Dunk and Cardcaptor Sakura. Popular on streaming does not send it either; it was 1 title in 20 there.
- Across all services the 80s TV shelves held, on 2026-12-28: Comedy 34, Drama 24, Crime 13, Sci-Fi & Fantasy 13, Action & Adventure 12, Animation 27. One service and an old decade can leave a genre with nothing (Netflix had two 80s comedies and no 80s drama), so a shelf that comes back empty is not shown.
- The `link` inside `watch/providers` is a web page, not a streaming link. It is never read.
- Some logos are SVG files, which the interface cannot draw. The first PNG is used.
- The "my services" selection stores TMDB watch-provider numbers. Each service tile in Settings covers that service's own plans, confirmed against `/watch/providers/movie` and `/watch/providers/tv` for the US on 2026-12-21: Netflix 8, 175, 1796; HBO Max 1899; Hulu 15; Disney+ 337; Prime Video 9, 2100; Apple TV 350; Peacock 386, 387; Paramount+ 2303, 2616 (and the retired 531). The same service resold as a channel inside another app has its own number and is left out. TMDB renames and renumbers providers from time to time; check this list again if the My Services filter starts missing titles.

Notes:

- `/search/multi` also returns people. Filter to `media_type` of `movie` or `tv`.
- Where-to-watch data arrives under `watch/providers`, keyed by country. Use `US`. It is supplied by JustWatch and requires the JustWatch credit.
- The IMDb ID needed for OMDb is in `external_ids`.
- Title logo art for the Detail screen is in `images.logos`. Prefer an English logo; fall back to text.
- Poster and backdrop paths are relative. Build full URLs from the image base URL and a size.

## OMDb: `ScoreProvider`

- Documentation: https://www.omdbapi.com
- Base URL: `https://www.omdbapi.com/`
- Authentication: the key is a query parameter, `apikey`. Because the key is in the URL, never log an OMDb request URL.
- Lookup: by IMDb ID, with the `i` parameter. A live lookup of `tt0111161` with this key succeeded on 2026-12-21.
- Free tier: about 1,000 requests a day.

Notes:

- Scores arrive in a `Ratings` array as source and value pairs. Expect IMDb, Rotten Tomatoes, and Metacritic for movies.
- For TV series, usually only the IMDb rating is present. Show only the scores that are returned.
- Values are strings in different formats, such as `8.1/10`, `94%`, and `82/100`. Parse each defensively.
- A failed lookup returns HTTP 200 with `Response` set to `False`. Handle that as "no scores", not as an error screen.
- Cache scores per title for at least a day, in memory and on disk, to stay under the quota.

Status: implemented as `OMDbScoreProvider` behind `CachedScoreSource`, and confirmed against the live service on 2026-12-21. Saved responses are in `PenciledInCore/Tests/PenciledInCoreTests/Fixtures/omdb`, with the `Poster` field removed because it is never read.

- Scores are fetched only for the poster that focus rests on, after a short pause, not for every poster on screen.
- A first lookup costs two requests: TMDB for the IMDb ID, which is then kept, and OMDb for the scores.
- Scores are kept for 24 hours in `Caches/scores.json`. The file holds scores and public identifiers only.
- The app counts its OMDb requests per day (UTC) and stops at 900. Past that, only cached scores are shown until the next day.
- A rejected key and an exhausted quota both arrive as HTTP 401. Either way the poster shows no scores; nothing is reported to the viewer.
- The request URL contains the key, so it is never logged and never included in an error.

## Streaming Availability API: `StreamingLinkProvider`

- Source: https://github.com/movieofthenight/streaming-availability-api
- Purpose: per-title links that open a title inside a streaming app.
- Documentation: https://docs.movieofthenight.com (checked 2026-12-21).
- **This project uses a direct key**, issued by the provider's Developers Platform: base URL `https://api.movieofthenight.com/v4`, header `X-API-Key`. A live lookup of `tt0068646` with this key succeeded on 2026-12-21.
- Not used here: a key issued through RapidAPI would use base URL `https://streaming-availability.p.rapidapi.com` (no `/v4`) and the header `X-RapidAPI-Key`.
- Lookup: `GET /shows/{id}`. The ID is an IMDb ID such as `tt0068646`, or a TMDB ID written as `movie/<id>` for a movie and `tv/<id>` for a series.
- Parameters: `country=us` to return only US availability, and `series_granularity=show` to leave out season and episode data. Both keep the response small.
- The response holds `tmdbId` (written `movie/603` or `tv/1396`) and `streamingOptions`, keyed by lowercase country code. Each option has `service.id`, a `type` (`subscription`, `free`, `addon`, `rent`, `buy`), and a `link`. Confirmed live on 2026-12-21.
- The free plan allows 1,000 requests a month, reported in the `x-quota-granted`, `x-quota-used`, and `x-quota-reset` response headers.

Status: implemented as `StreamingAvailabilityLinkProvider` behind `CachedStreamingLinkProvider`, and confirmed against the live service on 2026-12-21. Saved responses are in `PenciledInCore/Tests/PenciledInCoreTests/Fixtures/streaming`, trimmed to the fields that are read. No screen uses it yet; the Detail screen will.

- An unknown title is HTTP 404, which is treated as "nowhere to watch", not as an error. A rejected key is HTTP 401.
- A response whose `tmdbId` is not the title that was asked for is discarded.
- **Every `link` is an ordinary `https` web address**, such as `https://www.netflix.com/title/70143836`. The service returns no app-specific links. A streaming app opens such a link only if it claims that web address on Apple TV. tvOS has no web browser, so when no app claims it the system reports the link cannot be opened and the fallback applies.
- Options are kept for the session (24 hours, 200 titles, in memory only), so reopening a title costs no request.
- Options on services the app does not know (Plex and Fandango at Home, for example) are dropped.

Rules for links:

- Never open a returned link directly. Pass it through `LinkAllowList`, which checks the scheme and host against the known streaming services.
- The allow-list goes further than checking: it rebuilds the link from the service's own host and the checked path. The query and fragment are dropped. The scheme must be `https`, the host must match one of the service's hosts exactly, and the path may hold only letters, digits, and `. _ ~ -` in single-slash segments. For Netflix the path must begin `/title/` or `/watch/`; for `www.amazon.com`, `/gp/video/`.
- `WatchLinkLauncher` asks the allow-list again immediately before handing any URL to the system.
- Try the title link first. If the system reports the link cannot be opened, open the streaming app's home instead.
- Netflix is reported to have stopped accepting title links on Apple TV in September 2025. Seen on a real Apple TV with v1.0-b1: "Watch on Netflix" opened Netflix at its home screen, while HBO Max and Apple TV opened at the title.
- A service whose app ignores title links is marked `opensTitleLinks: false` in `StandardLinkAllowList.services` (Netflix only, so far). Its button reads "Go to Netflix", as does the button for any title with no title link. The title link is still tried first, so nothing else changes if the app starts accepting links again.
- Request the link only when the viewer opens the Detail screen, not for every poster, to conserve the free quota.

Known services, in `StandardLinkAllowList.services`:

| Service | API id | Title link hosts | App home link |
| --- | --- | --- | --- |
| Netflix | `netflix` | `www.netflix.com` | `nflx://` |
| Prime Video | `prime` | `www.amazon.com`, `www.primevideo.com` | `aiv://` |
| Disney+ | `disney` | `www.disneyplus.com` | `disneyplus://` |
| HBO Max | `hbo` | `play.max.com`, `play.hbomax.com` | `hbomax://` |
| Hulu | `hulu` | `www.hulu.com` | `hulu://` |
| Apple TV | `apple` | `tv.apple.com` | `https://tv.apple.com/` |
| Peacock | `peacock` | `www.peacocktv.com` | `peacock://` |
| Paramount+ | `paramount` | `www.paramountplus.com` | `pplus://` |
| Pluto TV | `plutotv` | `pluto.tv` | `plutotv://` |
| Tubi | `tubi` | `tubitv.com` | `tubitv://` |

**Not yet confirmed. Check each on a real Apple TV before relying on it:**

- The app home links are the apps' commonly reported URL schemes. None is documented by its service and none has been tried on a device. A wrong one fails safely: the viewer is told the app could not be opened.
- Whether each app opens its `https` title link on Apple TV. Only Netflix, Prime Video, Apple TV, and Pluto TV title links have been seen in live responses; the hosts for the other six services are from general knowledge.
- The API ids for services not seen in a live response (`disney`, `hbo`, `hulu`, `peacock`, `paramount`, `tubi`). The TMDB provider numbers were confirmed against `/watch/providers` for the US on 2026-12-21.

- The link forms for services other than YouTube and Netflix, which were tried as described below.

Link forms tried on a real Apple TV on 2026-12-27, by sending each to the app with `scripts/try-links.sh` (Netflix 3.26.0, YouTube 4.54.01):

| Link | Result |
| --- | --- |
| `youtube://watch/<id>` | Played the video. **This is the form the Trailer button uses.** |
| `https://www.youtube.com/watch?v=<id>` | Played the video when handed straight to the app, but from Penciled In v1.0-b1 it opened YouTube without the video. Not used. |
| `youtube://watch?v=<id>`, `https://youtu.be/<id>` | Opened YouTube without the video. |
| `youtube://www.youtube.com/watch?v=<id>` | Opened nothing. |
| `https://www.netflix.com/title/<id>`, `https://www.netflix.com/watch/<id>`, `nflx://www.netflix.com/watch/<id>`, `nflx://title/<id>` | Opened Netflix at its home screen. |
| `nflx://www.netflix.com/title/<id>` | Opened nothing. |

- The Trailer button opens `youtube://watch/<id>`, built by the allow-list from TMDB's checked video identifier, and falls back to `youtube://`. The allow-list permits no other YouTube address. Still to confirm from an installed build.
- No Netflix form opens a title, so Netflix stays marked `opensTitleLinks: false` and its button reads "Go to Netflix".

Record the results in the build table in `docs/SECURITY.md`.

## Alternative for streaming links

Watchmode (https://api.watchmode.com/docs) has links built for Apple TV, but only on paid plans. It is the fallback if the free service's links prove unreliable on tvOS.

## Failure behavior for all three

- Time out requests after a few seconds; the interface must stay responsive.
- A failure in scores or streaming links never blocks the Detail screen. Show what is available.
- Never show a raw error from a service to the viewer.
