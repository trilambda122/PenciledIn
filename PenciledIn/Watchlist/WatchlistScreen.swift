import PenciledInCore
import SwiftData
import SwiftUI

/// The Watchlist: the household's saved titles as a poster grid, with filters.
///
/// The entries come from a SwiftData query, so a change made on another Apple
/// TV appears here when iCloud delivers it. The view model decides what is
/// visible and what each button does.
struct WatchlistScreen: View {
    let viewModel: WatchlistViewModel

    @Query(sort: \WatchlistEntry.dateAdded, order: .reverse)
    private var entries: [WatchlistEntry]
    @Query private var serviceSelections: [ServiceSelection]

    @FocusState private var focusedTitleID: String?
    @State private var selectedEntry: WatchlistEntry?
    @State private var entryToRemove: WatchlistEntry?

    /// Side margins, from `docs/DESIGN.md`.
    private static let sideMargin: CGFloat = 82
    private static let columns = Array(
        repeating: GridItem(.fixed(PosterSize.grid.width), spacing: 36), count: 7)

    var body: some View {
        let visibleEntries = viewModel.visibleEntries(from: entries)

        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                header(visibleEntries: visibleEntries)

                if let emptyState = viewModel.emptyState(
                    allEntries: entries, visibleEntries: visibleEntries)
                {
                    WatchlistEmptyView(state: emptyState)
                } else {
                    grid(visibleEntries)
                }
            }
            .padding(.horizontal, Self.sideMargin)
            .padding(.bottom, 60)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // The focused poster grows past its cell; do not cut it off.
        .scrollClipDisabled()
        .ignoresSafeArea(edges: .horizontal)
        .background(Palette.background.ignoresSafeArea())
        .task(id: entries.map(\.titleID)) {
            await viewModel.loadAvailability(for: entries)
        }
        .task(id: serviceSelections.map(\.dateModified)) {
            viewModel.refreshSubscribedServices()
        }
        // Until the Detail screen exists, selecting a poster offers the two
        // changes that screen will make.
        .confirmationDialog(
            selectedEntry?.title ?? "", item: $selectedEntry, titleVisibility: .visible
        ) { entry in
            Button(viewModel.watchedActionTitle(for: entry)) {
                viewModel.toggleWatched(entry)
            }
            Button("Remove from Watchlist", role: .destructive) {
                entryToRemove = entry
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Remove from your watchlist?", item: $entryToRemove) { entry in
            Button("Remove", role: .destructive) {
                viewModel.remove(entry)
            }
            Button("Cancel", role: .cancel) {}
        } message: { entry in
            Text("\(entry.title) will be removed on every Apple TV.")
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.dismissError() } })
        ) {
            Button("OK") { viewModel.dismissError() }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    private func header(visibleEntries: [WatchlistEntry]) -> some View {
        HStack(alignment: .center, spacing: 44) {
            PencilHeading("Watchlist")
            if let note = viewModel.countNote(for: visibleEntries) {
                HandwrittenNote(note, size: 36)
                    .accessibilityIdentifier("watchlist-count")
            }
            Spacer(minLength: 20)
            WatchlistFilterBar(viewModel: viewModel)
        }
        // Pressing up from any poster reaches the filters, though they sit
        // over the right half of the grid only.
        .focusSection()
        // Close the gap the system leaves under the tab bar, to match the
        // mockup.
        .padding(.top, -28)
    }

    private func grid(_ visibleEntries: [WatchlistEntry]) -> some View {
        LazyVGrid(columns: Self.columns, alignment: .leading, spacing: 28) {
            ForEach(visibleEntries, id: \.persistentModelID) { entry in
                cell(for: entry)
            }
        }
        // Pressing down from any filter reaches the grid, even when a short
        // list leaves nothing directly beneath that filter.
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusSection()
    }

    private func cell(for entry: WatchlistEntry) -> some View {
        let isFocused = focusedTitleID == entry.titleID

        return VStack(spacing: 24) {
            Button {
                selectedEntry = entry
            } label: {
                PosterCard(
                    posterURL: TMDBImage.url(path: entry.posterPath, size: .poster),
                    title: entry.title,
                    isWatched: entry.isWatched,
                    stub: viewModel.stubText(for: entry)
                )
            }
            .buttonStyle(.pencilFocus)
            .focused($focusedTitleID, equals: entry.titleID)
            .accessibilityLabel(viewModel.accessibilityLabel(for: entry))
            .accessibilityIdentifier("watchlist-poster-\(entry.titleID)")

            // The focused poster shows its title beneath it. The space is
            // always reserved so the grid does not shift as focus moves.
            VStack(spacing: 2) {
                Text(entry.title)
                    .font(.focusedCaptionTitle)
                    .foregroundStyle(Palette.textPrimary)
                Text(viewModel.caption(for: entry))
                    .font(.metadata)
                    .foregroundStyle(Palette.textSecondary)
            }
            .lineLimit(1)
            .frame(width: PosterSize.grid.width + 30, height: 60)
            .opacity(isFocused ? 1 : 0)
            .accessibilityHidden(true)
        }
        .frame(width: PosterSize.grid.width)
        .zIndex(isFocused ? 1 : 0)
    }
}

/// The filters across the top of the Watchlist. The selected one is circled
/// by hand.
struct WatchlistFilterBar: View {
    let viewModel: WatchlistViewModel

    var body: some View {
        HStack(spacing: 10) {
            ForEach(WatchlistFilter.allCases) { filter in
                Button(filter.title) {
                    viewModel.filter = filter
                }
                .buttonStyle(FilterButtonStyle(isSelected: viewModel.filter == filter))
                .accessibilityAddTraits(viewModel.filter == filter ? .isSelected : [])
                .accessibilityIdentifier("watchlist-filter-\(filter.rawValue)")
            }
        }
    }
}

/// A filter label. Selected: circled in pencil. Focused: underlined in pencil
/// and lifted slightly.
private struct FilterButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        Label(configuration: configuration, isSelected: isSelected)
    }

    private struct Label: View {
        let configuration: Configuration
        let isSelected: Bool

        @Environment(\.isFocused) private var isFocused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            configuration.label
                .font(isSelected ? .filterLabelSelected : .filterLabel)
                .foregroundStyle(
                    isSelected || isFocused ? Palette.textPrimary : Palette.textSecondary
                )
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 22)
                .padding(.vertical, 9)
                .overlay {
                    if isSelected {
                        HandDrawnCircle()
                            .stroke(
                                Palette.pencilYellow,
                                style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
                            )
                            .accessibilityHidden(true)
                    }
                }
                .overlay(alignment: .bottom) {
                    PencilUnderline()
                        .stroke(
                            Palette.pencilYellow, style: StrokeStyle(lineWidth: 4, lineCap: .round)
                        )
                        .frame(height: 8)
                        .padding(.horizontal, 14)
                        .offset(y: 10)
                        .opacity(isFocused ? 1 : 0)
                        .accessibilityHidden(true)
                }
                .scaleEffect(isFocused && !reduceMotion ? 1.08 : 1)
                .opacity(configuration.isPressed ? 0.8 : 1)
                .animation(.easeInOut(duration: 0.2), value: isFocused)
        }
    }
}

/// What the Watchlist shows when there is nothing to list: a short message
/// and a sketch.
struct WatchlistEmptyView: View {
    let state: WatchlistEmptyState

    var body: some View {
        VStack(spacing: 26) {
            sketch
            Text(state.title)
                .font(.shelfHeading)
                .textCase(.uppercase)
                .foregroundStyle(Palette.textPrimary)
            Text(state.message)
                .font(.bodyText)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 110)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("watchlist-empty")
    }

    /// Three blank posters, loosely fanned, as if sketched on a pad.
    private var sketch: some View {
        ZStack {
            blankPoster.rotationEffect(.degrees(-9)).offset(x: -92, y: 10)
            blankPoster.rotationEffect(.degrees(7)).offset(x: 92, y: 12)
            blankPoster
        }
        .frame(height: 250)
        .accessibilityHidden(true)
    }

    private var blankPoster: some View {
        PosterPlaceholder(title: nil)
            .frame(width: 150, height: 225)
            .clipShape(RoundedRectangle(cornerRadius: PosterSize.cornerRadius))
            .shadow(color: .black.opacity(0.5), radius: 10, y: 6)
    }
}

#if DEBUG
    #Preview("Watchlist", traits: .fixedLayout(width: 1920, height: 1080)) {
        let dependencies = SampleData.dependencies(includePosters: true)
        RootView(dependencies: dependencies)
            .modelContainer(dependencies.modelContainer)
    }

    #Preview("Empty", traits: .fixedLayout(width: 1920, height: 1080)) {
        let dependencies = SampleData.dependencies(seeded: false)
        RootView(dependencies: dependencies)
            .modelContainer(dependencies.modelContainer)
    }
#endif
