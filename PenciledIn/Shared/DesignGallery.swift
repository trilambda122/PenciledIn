#if DEBUG
    import PenciledInCore
    import SwiftUI

    /// Every shared component on one screen, for checking against
    /// `docs/mockups/` in Xcode Previews. It is not part of the app.
    struct DesignGallery: View {
        /// Pass a real poster URL to check artwork loading.
        var posterURL: URL?

        /// The components are split over two pages so each fits the screen.
        enum Page {
            case posters
            case detail
        }

        var page: Page = .posters

        var body: some View {
            Group {
                switch page {
                case .posters: postersPage
                case .detail: detailColumn
                }
            }
            .padding(.horizontal, 82)
            .padding(.vertical, 60)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Palette.background)
        }

        private var postersPage: some View {
            VStack(alignment: .leading, spacing: 34) {
                HStack(alignment: .firstTextBaseline, spacing: 44) {
                    PencilHeading("Watchlist")
                    HandwrittenNote("14 titles, newest first", size: 36)
                    Spacer()
                    filters
                }

                HStack(alignment: .top, spacing: 36) {
                    PosterCard(posterURL: nil, title: "The Long Tide", stub: "Netflix")
                    VStack(spacing: 30) {
                        PosterCard(posterURL: posterURL, title: "Paper Kingdom", stub: "Max")
                            .pencilFocus(true)
                        VStack(spacing: 2) {
                            Text("Paper Kingdom").font(.focusedCaptionTitle)
                                .foregroundStyle(Palette.textPrimary)
                            Text("IMDb 8.1 · RT 94%").font(.metadata)
                                .foregroundStyle(Palette.textSecondary)
                        }
                    }
                    PosterCard(posterURL: nil, title: "The Mapmaker", isWatched: true)
                    PosterCard(posterURL: posterURL, title: "The Matrix", isWatched: true)
                    VStack(spacing: 26) {
                        PosterCard(
                            posterURL: nil, title: "Low Orbit", size: .shelf, stub: "On your list")
                        HandwrittenNote("press to add")
                    }
                    PosterPlaceholder(title: nil)
                        .frame(width: 220, height: 330)
                        .clipShape(RoundedRectangle(cornerRadius: PosterSize.cornerRadius))
                }

                PencilHeading("Trending this week", level: .shelf)
            }
        }

        private var filters: some View {
            HStack(spacing: 46) {
                Text("All")
                    .font(.filterLabelSelected)
                    .foregroundStyle(Palette.textPrimary)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 6)
                    .overlay {
                        HandDrawnCircle()
                            .stroke(
                                Palette.pencilYellow,
                                style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    }
                ForEach(["Movies", "TV Shows", "Watched"], id: \.self) { filter in
                    Text(filter).font(.filterLabel).foregroundStyle(Palette.textSecondary)
                }
            }
        }

        private var detailColumn: some View {
            VStack(alignment: .leading, spacing: 14) {
                Text("Paper Kingdom").font(.detailTitle).textCase(.uppercase)
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                Text("2025 · Movie · 2h 08m · Drama, Mystery").font(.metadata)
                    .foregroundStyle(Palette.textSecondary)
                HandwrittenNote("penciled in December 14")
                HStack(spacing: 18) {
                    ScoreStub(source: "IMDb", value: "8.1")
                    ScoreStub(source: "Rotten Tomatoes", value: "94%")
                    ScoreStub(source: "Metacritic", value: "82")
                }
                HStack(spacing: 18) {
                    Button("Watch on Max") {}.buttonStyle(.pencilPrimary)
                    Button("Mark Watched") {}.buttonStyle(.pencilSecondary)
                    Button("Remove") {}.buttonStyle(.pencilSecondary)
                }
                .padding(.vertical, 8)
                SectionLabel("Where to watch")
                HStack(spacing: 14) {
                    Text("Subscription").font(.metadata).foregroundStyle(.tertiaryText)
                    TicketStub("Max", size: .large)
                    TicketStub("Apple TV", kind: .secondary, size: .large)
                    TicketStub("Prime Video", kind: .secondary, size: .large)
                }
            }
        }
    }

    #Preview("Posters and headings", traits: .fixedLayout(width: 1920, height: 1080)) {
        DesignGallery(
            posterURL: TMDBImage.url(path: "/dXNAPwY7VrqMAo51EKhhCJfaGb5.jpg", size: .poster))
    }

    #Preview("Detail components", traits: .fixedLayout(width: 1920, height: 1080)) {
        DesignGallery(page: .detail)
    }
#endif
