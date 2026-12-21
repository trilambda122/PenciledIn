import PenciledInCore
import SwiftData
import SwiftUI

/// Discover: three shelves of titles from TMDB. Selecting a poster adds it to
/// the watchlist.
///
/// The watchlist entries come from a SwiftData query, so a title added here,
/// or on another Apple TV, is marked "On your list" as soon as it is saved.
struct DiscoverScreen: View {
    let viewModel: DiscoverViewModel

    @Query private var entries: [WatchlistEntry]

    /// Side margins and poster spacing, from `docs/DESIGN.md` and the mockup.
    private static let sideMargin: CGFloat = 82
    private static let posterSpacing: CGFloat = 22

    var body: some View {
        let onList = viewModel.titleIDsOnList(entries)

        ScrollView {
            // The caption space under each shelf already separates it from
            // the next heading.
            VStack(alignment: .leading, spacing: -8) {
                ForEach(DiscoverShelf.allCases) { shelf in
                    VStack(alignment: .leading, spacing: 14) {
                        PencilHeading(shelf.title, level: .shelf)
                            .padding(.leading, Self.sideMargin)
                        content(of: shelf, onList: onList)
                    }
                }
            }
            .padding(.top, -22)
            .padding(.bottom, 60)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // The focused poster grows past its shelf; do not cut it off.
        .scrollClipDisabled()
        .ignoresSafeArea(edges: .horizontal)
        .background(Palette.background.ignoresSafeArea())
        .task {
            await viewModel.load()
        }
        .addErrorAlert(for: viewModel)
    }

    @ViewBuilder
    private func content(of shelf: DiscoverShelf, onList: Set<String>) -> some View {
        switch viewModel.content(for: shelf) {
        case .loading:
            PosterPlaceholderRow(size: .shelf, count: 8, spacing: Self.posterSpacing)
                .padding(.leading, Self.sideMargin)
                .padding(.bottom, TitleCard.captionHeight + 22)
        case .loaded(let titles):
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Self.posterSpacing) {
                    ForEach(titles) { title in
                        TitleCard(
                            title: title,
                            size: .shelf,
                            isOnList: onList.contains(title.id),
                            browser: viewModel,
                            identifier: "discover-\(shelf.rawValue)-\(title.id)"
                        )
                    }
                }
                .padding(.horizontal, Self.sideMargin)
            }
            .scrollClipDisabled()
            // Up and down move between shelves from any poster.
            .focusSection()
        case .empty:
            Text(DiscoverViewModel.emptyMessage)
                .font(.bodyText)
                .foregroundStyle(Palette.textSecondary)
                .padding(.leading, Self.sideMargin)
                .padding(.top, 30)
                .padding(.bottom, 60)
        case .failed:
            RetryMessage(message: DiscoverViewModel.failureMessage) {
                Task { await viewModel.retry(shelf) }
            }
            .padding(.leading, Self.sideMargin - 14)
            .padding(.bottom, 30)
            .accessibilityIdentifier("discover-\(shelf.rawValue)-failed")
        }
    }
}

#if DEBUG
    #Preview("Discover", traits: .fixedLayout(width: 1920, height: 1080)) {
        let dependencies = SampleData.dependencies(includePosters: true)
        RootView(dependencies: dependencies, tab: .discover)
            .modelContainer(dependencies.modelContainer)
    }

    #Preview("Discover, TMDB unavailable", traits: .fixedLayout(width: 1920, height: 1080)) {
        let dependencies = SampleData.dependencies(catalog: UnconfiguredTitleCatalog())
        RootView(dependencies: dependencies, tab: .discover)
            .modelContainer(dependencies.modelContainer)
    }
#endif
