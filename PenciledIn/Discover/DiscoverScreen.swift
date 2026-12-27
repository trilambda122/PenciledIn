import PenciledInCore
import SwiftData
import SwiftUI

/// Discover: shelves of titles from TMDB, under a row of streaming service
/// filters and a row of decades. Selecting a poster adds it to the watchlist.
///
/// The view model decides which shelves a filter leaves on screen.
///
/// The watchlist entries come from a SwiftData query, so a title added here,
/// or on another Apple TV, is marked "On your list" as soon as it is saved.
struct DiscoverScreen: View {
    let viewModel: DiscoverViewModel

    @Query private var entries: [WatchlistEntry]
    @Query private var serviceSelections: [ServiceSelection]

    /// Side margins and poster spacing, from `docs/DESIGN.md` and the mockup.
    private static let sideMargin: CGFloat = 82
    private static let posterSpacing: CGFloat = 22

    var body: some View {
        let onList = viewModel.titleIDsOnList(entries)

        ScrollView {
            // The caption space under each shelf already separates it from
            // the next heading.
            VStack(alignment: .leading, spacing: -8) {
                DiscoverFilterBar(viewModel: viewModel, sideMargin: Self.sideMargin)
                    .padding(.bottom, 26)
                ForEach(viewModel.visibleShelves) { shelf in
                    VStack(alignment: .leading, spacing: 14) {
                        PencilHeading(viewModel.title(for: shelf), level: .shelf)
                            .accessibilityIdentifier("discover-\(shelf.rawValue)-heading")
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
        // Runs when the screen appears, when another filter or decade is
        // selected, and when the household's services change, here or on
        // another Apple TV.
        .task(
            id: Refresh(
                filterID: viewModel.filter.id, decade: viewModel.decade,
                services: serviceSelections.map(\.dateModified))
        ) {
            await viewModel.load()
        }
        .addErrorAlert(for: viewModel)
    }

    /// What makes the shelves load again.
    private struct Refresh: Equatable {
        let filterID: String
        let decade: Decade?
        let services: [Date]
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
            Text(viewModel.emptyMessage(for: shelf))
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

/// The filters across the top of Discover. The first row is the streaming
/// services: All, My Services, then one per service. The second is the
/// decades: Any, then each decade back to everything before 1960. One is
/// selected in each row, circled by hand, and both apply together.
struct DiscoverFilterBar: View {
    let viewModel: DiscoverViewModel
    let sideMargin: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FilterChipRow(chips: serviceChips, sideMargin: sideMargin)
            FilterChipRow(chips: decadeChips, sideMargin: sideMargin)
        }
    }

    private var serviceChips: [FilterChip] {
        DiscoverFilter.choices.map { filter in
            FilterChip(
                id: "discover-filter-\(filter.id)", title: filter.title, spokenTitle: nil,
                isSelected: viewModel.filter == filter
            ) {
                viewModel.filter = filter
            }
        }
    }

    private var decadeChips: [FilterChip] {
        let any = FilterChip(
            id: "discover-decade-any", title: "Any", spokenTitle: "Any decade",
            isSelected: viewModel.decade == nil
        ) {
            viewModel.decade = nil
        }
        return [any]
            + Decade.allCases.map { decade in
                FilterChip(
                    id: "discover-decade-\(decade.id)", title: decade.title,
                    spokenTitle: decade == .older ? "Before 1960" : nil,
                    isSelected: viewModel.decade == decade
                ) {
                    viewModel.decade = decade
                }
            }
    }
}

/// One filter in a row of them.
private struct FilterChip: Identifiable {
    /// Also the accessibility identifier.
    let id: String
    let title: String
    /// What VoiceOver says when the title alone would not be clear.
    let spokenTitle: String?
    let isSelected: Bool
    let select: () -> Void
}

/// A row of filters, of which one is selected.
private struct FilterChipRow: View {
    let chips: [FilterChip]
    let sideMargin: CGFloat

    var body: some View {
        // The row scrolls, so it still works if filters are added or the
        // text is larger than the screen is wide.
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(chips) { chip in
                    Button(chip.title, action: chip.select)
                        .buttonStyle(FilterButtonStyle(isSelected: chip.isSelected))
                        .accessibilityLabel(chip.spokenTitle ?? chip.title)
                        .accessibilityAddTraits(chip.isSelected ? .isSelected : [])
                        .accessibilityIdentifier(chip.id)
                }
            }
            .padding(.horizontal, sideMargin)
            // Room for the pencil circle and the focus underline.
            .padding(.vertical, 14)
        }
        .scrollClipDisabled()
        // Up from any poster, or from the row below, reaches this row.
        .focusSection()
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
