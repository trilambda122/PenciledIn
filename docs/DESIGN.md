# Penciled In: design specification

The approved look is a dark background with pencil details. The images in `docs/mockups/` are the reference. This file gives the values behind them.

All sizes are in points on a 1920x1080 canvas, which is the tvOS layout size.

## Principles

1. Native components first. The tab bar, focus movement, and buttons are the system's.
2. Focus is the interface. Every screen is designed around the focused item.
3. Artwork carries the screen. Interface elements stay quiet around posters and backdrops.
4. The pencil motif appears in details: outlines, underlines, checks, ticket stubs, and a few handwritten notes.
5. Ten-foot legibility. No interface text smaller than 19 points, and body text at 26 or larger.

## Colors

| Role | Hex | Used for |
| --- | --- | --- |
| Background | `#0E0F12` | Every screen |
| Surface | `#1C1E24` | Tab bar, cards, search field, unselected tiles |
| Surface raised | `#2A2C33` | Secondary buttons, watched tiles |
| Text primary | `#F4EFE4` | Headings, body, selected tab background |
| Text secondary | `#D8D3C7` | Metadata, unselected filters |
| Text tertiary | `#B9B4A8` | Section labels, hints, unselected tabs |
| Pencil yellow (accent) | `#F2C14E` | Focus outline, underlines, handwritten notes, primary button |
| Stub cream | `#FFF8EB` | Ticket-stub labels |
| Graphite | `#2A2C34` | Text and perforation on ticket stubs |
| Dashed line | `#5A5D66` | Perforation on dark stubs, dashed outlines |

Text on the background meets a 4.5 to 1 contrast ratio for every pairing above. Keep it that way when adding colors.

## Type

| Style | Typeface | Size | Weight |
| --- | --- | --- | --- |
| Detail title, when no logo art exists | Bebas Neue | 128 | Regular |
| Screen heading | Bebas Neue | 68 | Regular |
| Shelf heading | Bebas Neue | 46 | Regular |
| Section label | Bebas Neue | 34 | Regular |
| Handwritten note | Caveat | 32 to 38 | Bold |
| Tab label | System | 28 | Semibold |
| Button label | System | 28 | Semibold or Bold |
| Body | System | 26 to 28 | Regular |
| Filter label | System | 26 | Regular, Semibold when selected |
| Focused caption title | System | 24 | Bold |
| Metadata and scores line | System | 21 to 27 | Regular |
| Ticket-stub label | System | 19 | Bold |

Bebas Neue is all capitals; set heading text in uppercase. Use Caveat only for short phrases, never for anything the viewer must read to operate the app.

## Layout

- Side margins: 82.
- Tab bar: centered at the top, 40 from the top edge.
- Watchlist and Search grids: 7 columns. Poster 220 wide by 330 tall. Column gap 36, row gap 28.
- Discover shelves: 8 posters across. Poster 200 by 300. Gap 22.
- Corner radius: posters 14, cards 18 to 20, ticket stubs 4, primary buttons 18.
- Detail screen: content column 960 wide, 100 from the left edge. Backdrop art fills the right 1240, under a left-to-right dark scrim so text stays legible.

## Components

**Focus outline.** A hand-drawn rectangle around the focused item, 12 outside its edge. Two strokes in pencil yellow: one 5 wide, and a second 2.5 wide at 75 percent opacity, slightly offset, so the line looks sketched twice. The focused item also scales to 1.08 and gains a deep shadow. Draw the outline as a SwiftUI `Shape` with fixed, slightly irregular control points. Do not randomize it at run time; it must not shimmer between frames.

**Pencil underline.** A single slightly wavy yellow stroke, 4 wide, under each Bebas Neue heading.

**Hand-drawn circle.** The selected filter on the Watchlist is circled with a yellow stroke, 3 wide, that slightly overshoots where it closes.

**Ticket-stub label.** A small label with square corners (radius 4) and a dashed line down its left edge, like a perforation. Cream with graphite text for the primary service; raised surface with primary text for secondary options. Used for service names, "On your list", and score cards.

**Penciled check.** Watched titles show a hand-drawn check mark, drawn twice like the focus outline, and the poster is dimmed. In the mockups the placeholder title is struck through; on a real poster, dim the image and show only the check.

**Handwritten note.** Caveat Bold in pencil yellow, rotated 2 to 3 degrees counterclockwise. The first build uses three: the count beside the Watchlist heading, "press to add" under a focused title that is not on the list, and "penciled in" with the date added on the Detail screen.

**Loading placeholder.** While a poster loads, show its outline as a pencil sketch on the surface color, then fade the artwork in.

## Screens

**Watchlist** (`01-watchlist.png`). Heading with the handwritten count. Filters on the same row: All, Movies, TV Shows, Unwatched, Watched, My Services. Poster grid below. Each poster carries a ticket-stub label naming its main service. The focused poster shows its title and its scores beneath it. Selecting a poster opens Detail.

**Discover** (`02-discover.png`; the mockup predates the filter row and the first shelf, added 2026-12-27). A filter row across the top in the Watchlist's filter style: All, My Services, then one per subscription service in the order Settings lists them. One is selected at a time and circled in pencil; the selection lasts until the app is closed. Four shelves: Popular on streaming, Trending this week, Now playing in theaters, Coming soon. Under any filter but All, only the first shelf is shown, narrowed to that filter and headed "Popular on Netflix" or "Popular on my services": trending cannot be narrowed to a service, and the theatrical shelves are on none. My Services with no services chosen points the viewer to Settings. A second filter row beneath the first holds the decades (added 2026-12-27): Any, 2020s, 2010s, 2000s, 90s, 80s, 70s, 60s, Older. One is selected, circled in pencil, and it applies together with the service filter. With a decade selected, the decade row gains a second group set apart at its end: TV Shows and Movies, one selected, TV Shows to begin with (added 2026-12-28). The screen then shows a shelf for each genre of that kind, best rated first: Comedy, Drama, Crime, Sci-Fi & Fantasy, Action & Adventure, Animation. The heading is the genre alone, since the circled filters already say the decade, kind and service; VoiceOver reads it in full, "Comedy, 80s TV shows". Animation appears only on its own shelf, because it would otherwise lead every other one. The shelves hold titles made in English, except Animation, which keeps titles in any language so that anime stays (added 2026-12-28). A title of two genres is on both shelves. A genre with nothing has no shelf, and if none has anything a line says so and suggests another service or the other kind. None of these selections is saved. The focused poster shows its scores and "press to add". A title already on the watchlist shows an "On your list" stub. Selecting adds the title; a long press opens Detail. Selecting a title that is already on the watchlist opens Detail, since there is nothing to add.

**Search** (`03-search.png`). A search field with the dictation hint, the system keyboard, and a results grid. Recent searches appear below as dashed-outline chips. Result posters behave as in Discover.

**Detail** (`04-detail.png`). The title as TMDB logo art when available, otherwise in Bebas Neue. A metadata line, the "penciled in" date note, three score stubs (IMDb, Rotten Tomatoes, Metacritic), the synopsis, and a row of buttons: "Watch on [service]" as the primary button, then Mark Watched, Trailer, and Remove. The primary button reads "Go to [service]" when it can only open the service's app at its home screen: the title has no title link, or the app is known to ignore one (Netflix). Below that, where to watch grouped by subscription and by rent or buy, the JustWatch credit, and the cast. Omit any score the service does not return; do not show an empty stub.

**Settings** (`05-settings.png`). A grid of service tiles to mark as subscribed, a sync status card, the data credits card, and the version. Two services have been renamed since the mockup was drawn, and the app uses the current names: Max is HBO Max, and Apple TV+ is Apple TV.

Required credit wording:

- "This product uses the TMDB API but is not endorsed or certified by TMDB."
- "Streaming availability is provided by JustWatch."
- "Ratings are provided by OMDb."

**App icon** (`06-app-icon.png`). A pencil sketching a ticket stub on ruled paper, in three layers for the tvOS parallax effect: ruled paper at the back, the sketched ticket stub in the middle, the yellow pencil in front. Also provide the Top Shelf image using the same artwork.

## States every screen needs

- Loading: pencil-sketch placeholders, never a blank screen or a bare spinner.
- Empty: a short message and a sketch illustration. The empty Watchlist points the viewer to Discover.
- Error: a plain message with a retry button. Never show a raw error string from a web service.
- Offline: the Watchlist still shows saved titles from local data.

## Accessibility

- Every control has a VoiceOver label. Posters read as the title, the media type, and watched or unwatched.
- With Reduce Motion on, skip the focus scale animation and cross-fade instead.
- With Increase Contrast on, raise tertiary text to the secondary color.
- Color never carries meaning alone: watched is shown by the check as well as the dimming.

## What the mockups do not show

- Real artwork. Posters and backdrops come from TMDB and will look far richer than the flat tiles.
- The system font. Inter stands in for it.
- Top Shelf. When the app is in the top row of the Home Screen, show the next unwatched titles, each opening its Detail screen.
- The light paper theme. It was considered and not chosen.
