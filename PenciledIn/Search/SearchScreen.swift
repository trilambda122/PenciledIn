import PenciledInCore
import SwiftData
import SwiftUI

/// Search: find any movie or TV show on TMDB by name and add it.
///
/// The search field and keyboard are the system's, which brings Siri
/// dictation and the iPhone keyboard prompt with them.
struct SearchScreen: View {
    @Bindable var viewModel: SearchViewModel

    @Query private var entries: [WatchlistEntry]

    private static let sideMargin: CGFloat = 82
    private static let columnSpacing: CGFloat = 36
    private static let columns = Array(
        repeating: GridItem(.fixed(PosterSize.grid.width), spacing: columnSpacing), count: 7)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    results
                    recentSearches
                }
                .padding(.horizontal, Self.sideMargin)
                .padding(.bottom, 60)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // The focused poster grows past its cell; do not cut it off.
            .scrollClipDisabled()
            .ignoresSafeArea(edges: .horizontal)
            .searchable(text: $viewModel.query, prompt: "Movies and TV shows")
            .background(Palette.background.ignoresSafeArea())
        }
        // A new letter cancels the search for the old text.
        .task(id: viewModel.query) {
            await viewModel.search()
        }
        .addErrorAlert(for: viewModel)
    }

    @ViewBuilder private var results: some View {
        switch viewModel.state {
        case .idle:
            Text(SearchViewModel.idleMessage)
                .font(.bodyText)
                .foregroundStyle(Palette.textSecondary)
                .padding(.top, 10)
        case .searching:
            PencilHeading(SearchViewModel.resultsHeading, level: .shelf)
            PosterPlaceholderRow(size: .grid, count: 7, spacing: Self.columnSpacing)
        case .results(let titles):
            PencilHeading(SearchViewModel.resultsHeading, level: .shelf)
            grid(titles)
        case .noResults:
            SketchMessage(title: "Nothing found", message: viewModel.noResultsMessage)
                .padding(.top, 20)
                .accessibilityIdentifier("search-no-results")
        case .failed:
            RetryMessage(message: SearchViewModel.failureMessage) {
                Task { await viewModel.retry() }
            }
            .padding(.leading, -14)
            .accessibilityIdentifier("search-failed")
        }
    }

    private func grid(_ titles: [TitleSummary]) -> some View {
        let onList = viewModel.titleIDsOnList(entries)

        return LazyVGrid(columns: Self.columns, alignment: .leading, spacing: 10) {
            ForEach(titles) { title in
                TitleCard(
                    title: title,
                    size: .grid,
                    isOnList: onList.contains(title.id),
                    browser: viewModel,
                    identifier: "search-result-\(title.id)"
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Up from the recent searches reaches the grid from any chip.
        .focusSection()
    }

    @ViewBuilder private var recentSearches: some View {
        if !viewModel.recentSearches.isEmpty {
            HStack(spacing: 18) {
                Text(SearchViewModel.recentSearchesLabel)
                    .font(.metadata)
                    .foregroundStyle(.tertiaryText)
                    .padding(.trailing, 6)
                ForEach(viewModel.recentSearches, id: \.self) { search in
                    Button(search) {
                        viewModel.useRecentSearch(search)
                    }
                    .buttonStyle(RecentSearchChipStyle())
                    .accessibilityHint("Searches again.")
                    .accessibilityIdentifier("search-recent-\(search)")
                }
            }
            .padding(.top, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .focusSection()
        }
    }
}

/// A recent search: a capsule with a dashed pencil outline. Focused, the
/// outline becomes a solid pencil-yellow line and the chip lifts slightly.
private struct RecentSearchChipStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Chip(configuration: configuration)
    }

    private struct Chip: View {
        let configuration: Configuration

        @Environment(\.isFocused) private var isFocused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            configuration.label
                .font(.metadata)
                .foregroundStyle(isFocused ? Palette.textPrimary : Palette.textSecondary)
                .lineLimit(1)
                .padding(.horizontal, 28)
                .padding(.vertical, 11)
                .background(isFocused ? Palette.surfaceRaised : .clear, in: Capsule())
                .overlay {
                    Capsule().stroke(
                        isFocused ? Palette.pencilYellow : Palette.dashedLine,
                        style: StrokeStyle(
                            lineWidth: isFocused ? 3 : 2, dash: isFocused ? [] : [7, 6])
                    )
                }
                .scaleEffect(isFocused && !reduceMotion ? 1.08 : 1)
                .opacity(configuration.isPressed ? 0.8 : 1)
                .animation(.easeInOut(duration: 0.2), value: isFocused)
        }
    }
}

#if DEBUG
    #Preview("Search results", traits: .fixedLayout(width: 1920, height: 1080)) {
        let dependencies = SampleData.dependencies(includePosters: true)
        let _ = dependencies.searchViewModel.useRecentSearch("matrix")
        RootView(dependencies: dependencies, tab: .search)
            .modelContainer(dependencies.modelContainer)
    }

    #Preview("Search, nothing typed", traits: .fixedLayout(width: 1920, height: 1080)) {
        let dependencies = SampleData.dependencies()
        RootView(dependencies: dependencies, tab: .search)
            .modelContainer(dependencies.modelContainer)
    }
#endif
