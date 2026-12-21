import SwiftUI

/// The two poster sizes in `docs/DESIGN.md`.
enum PosterSize {
    /// Watchlist and Search grids: 220 by 330.
    case grid
    /// Discover shelves: 200 by 300.
    case shelf

    var width: CGFloat { self == .grid ? 220 : 200 }
    var height: CGFloat { self == .grid ? 330 : 300 }

    static let cornerRadius: CGFloat = 14
}

/// A poster tile.
///
/// It shows the TMDB poster, which carries its own title art, so no text title
/// is laid over a real poster. The title appears on the tile only when there
/// is no artwork to show. While the poster loads, the tile is a pencil sketch.
struct PosterCard: View {
    /// The poster image URL. Build it with `TMDBImage` in PenciledInCore.
    let posterURL: URL?
    /// The title, shown only when there is no artwork.
    let title: String
    var size: PosterSize = .grid
    /// Watched titles are dimmed and carry a penciled check.
    var isWatched = false
    /// A ticket-stub label at the top left, such as the main service.
    var stub: String?

    var body: some View {
        ZStack(alignment: .topLeading) {
            artwork

            if isWatched {
                // Color never carries meaning alone: the check says "watched",
                // and the dimming supports it.
                Palette.background.opacity(0.62)
                PenciledCheck()
                    .frame(width: 70, height: 60)
                    .padding(20)
            } else if let stub {
                TicketStub(stub)
                    .padding(18)
                    .frame(maxWidth: size.width, alignment: .leading)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: PosterSize.cornerRadius))
    }

    @ViewBuilder private var artwork: some View {
        if let posterURL {
            // AsyncImage caches by the server's HTTP headers, so a poster that
            // has loaded once is not downloaded again.
            AsyncImage(url: posterURL, transaction: Transaction(animation: .easeIn(duration: 0.25)))
            {
                phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                        .frame(width: size.width, height: size.height)
                        .transition(.opacity)
                case .failure:
                    PosterPlaceholder(title: title)
                case .empty:
                    PosterPlaceholder(title: nil)
                @unknown default:
                    PosterPlaceholder(title: nil)
                }
            }
        } else {
            PosterPlaceholder(title: title)
        }
    }
}

/// What a poster tile shows without artwork: its outline as a pencil sketch on
/// the surface color, with the title when there is no artwork at all.
struct PosterPlaceholder: View {
    /// The title to show, or `nil` while artwork is still loading.
    let title: String?

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Palette.surface
            SketchedRectangle(pass: .second)
                .stroke(
                    Palette.dashedLine,
                    style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
                )
                .padding(14)
            if let title {
                Text(title)
                    .font(.posterTitle)
                    .textCase(.uppercase)
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                    .padding(26)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The hand-drawn check on a watched title, drawn twice like the focus outline.
struct PenciledCheck: View {
    var color: Color = Palette.textPrimary

    var body: some View {
        ZStack {
            PenciledCheckShape(pass: .first)
                .stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
            PenciledCheckShape(pass: .second)
                .stroke(
                    color.opacity(0.75),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}
