import PenciledInCore
import SwiftData
import SwiftUI

/// Everything about one title, over its backdrop art, with the buttons that
/// change it on the watchlist and open it in a streaming app.
///
/// It covers the whole screen; the Menu button returns to where it was opened
/// from. The view model decides what is shown and what each button does.
struct DetailScreen: View {
    @State private var viewModel: DetailViewModel

    @Query private var entries: [WatchlistEntry]
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusedButton: DetailButton?
    @State private var entryToRemove: WatchlistEntry?

    /// From `docs/DESIGN.md`: the content column and the backdrop beside it.
    private static let columnWidth: CGFloat = 960
    private static let leftMargin: CGFloat = 100
    private static let backdropWidth: CGFloat = 1240

    init(viewModel: DetailViewModel) {
        self._viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        let entry = viewModel.entry(in: entries)

        VStack(alignment: .leading, spacing: 0) {
            DetailTitle(title: viewModel.displayTitle, logoPath: viewModel.logoPath)

            Text(viewModel.metadataLine)
                .font(.detailMetadata)
                .foregroundStyle(Palette.textSecondary)
                .lineLimit(1)
                .padding(.top, 14)
                .accessibilityIdentifier("detail-metadata")

            // The space is kept when the title is not on the list, so
            // adding it does not shift the screen.
            HandwrittenNote(entry.map(viewModel.penciledInNote(for:)) ?? " ", size: 36)
                .opacity(entry == nil ? 0 : 1)
                .accessibilityHidden(entry == nil)
                .accessibilityIdentifier("detail-note")
                .padding(.top, 2)

            facts
                .padding(.top, 20)

            buttons(entry: entry)
                .padding(.top, 28)

            whereToWatch
            cast
        }
        .frame(width: Self.columnWidth, alignment: .leading)
        .padding(.leading, Self.leftMargin)
        .padding(.top, 44)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // The background fills the whole screen, whatever the column's height.
        .background {
            ZStack {
                Palette.background
                DetailBackdrop(path: viewModel.backdropPath, width: Self.backdropWidth)
            }
        }
        .ignoresSafeArea()
        .task {
            await viewModel.load()
        }
        .onChange(of: viewModel.watchButtonTitle) { old, new in
            // The main button arrives after the others. Move focus to it,
            // unless the viewer has already moved on.
            if old == nil, new != nil, focusedButton == .list || focusedButton == nil {
                focusedButton = .watch
            }
        }
        .alert("Remove from your watchlist?", item: $entryToRemove) { entry in
            Button("Remove", role: .destructive) {
                if viewModel.remove(entry) {
                    dismiss()
                }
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

    // MARK: Scores and synopsis

    /// The scores and the synopsis, or their sketch while they load, or a
    /// retry when they could not be loaded. The height is fixed so the
    /// buttons below do not move.
    @ViewBuilder private var facts: some View {
        VStack(alignment: .leading, spacing: 24) {
            switch viewModel.content {
            case .loading:
                DetailLoadingSketch()
            case .failed:
                RetryMessage(message: "This title's details could not be loaded.") {
                    Task { await viewModel.retry() }
                }
                .padding(.leading, -14)
                .accessibilityIdentifier("detail-failed")
            case .loaded:
                if !viewModel.scoreLines.isEmpty {
                    HStack(spacing: 18) {
                        ForEach(viewModel.scoreLines) { line in
                            ScoreStub(source: line.source, value: line.value)
                        }
                    }
                    .accessibilityIdentifier("detail-scores")
                }
                if let synopsis = viewModel.synopsis {
                    Text(synopsis)
                        .font(.bodyText)
                        .foregroundStyle(Palette.textPrimary)
                        .lineSpacing(5)
                        .lineLimit(viewModel.scoreLines.isEmpty ? 6 : 3)
                        .accessibilityIdentifier("detail-synopsis")
                }
            }
        }
        .frame(height: 244, alignment: .topLeading)
    }

    // MARK: Buttons

    private func buttons(entry: WatchlistEntry?) -> some View {
        // Wide enough apart that a focused button's outline clears the next.
        HStack(spacing: 30) {
            if let watchTitle = viewModel.watchButtonTitle {
                Button(watchTitle) {
                    Task { await viewModel.watch() }
                }
                .buttonStyle(.pencilPrimary)
                .focused($focusedButton, equals: .watch)
                .accessibilityIdentifier("detail-watch")
            }

            if let entry {
                Button(viewModel.watchedActionTitle(for: entry)) {
                    viewModel.toggleWatched(entry)
                }
                .buttonStyle(.pencilSecondary)
                .focused($focusedButton, equals: .list)
                .accessibilityIdentifier("detail-watched")
            } else {
                Button("Add to Watchlist") {
                    viewModel.add()
                }
                // With nothing to watch it on, adding is the main thing to do.
                .buttonStyle(
                    PencilButtonStyle(
                        kind: viewModel.watchButtonTitle == nil ? .primary : .secondary)
                )
                .focused($focusedButton, equals: .list)
                .accessibilityIdentifier("detail-add")
            }

            if viewModel.hasTrailer {
                Button("Trailer") {
                    Task { await viewModel.playTrailer() }
                }
                .buttonStyle(.pencilSecondary)
                .focused($focusedButton, equals: .trailer)
                .accessibilityHint("Plays on YouTube.")
                .accessibilityIdentifier("detail-trailer")
            }

            if let entry {
                Button("Remove") {
                    entryToRemove = entry
                }
                .buttonStyle(.pencilSecondary)
                .focused($focusedButton, equals: .remove)
                .accessibilityLabel("Remove from watchlist")
                .accessibilityIdentifier("detail-remove")
            }
        }
        // Room for the focus outline at the column's left edge.
        .padding(.leading, 4)
    }

    // MARK: Where to watch

    @ViewBuilder private var whereToWatch: some View {
        let groups = viewModel.whereToWatch
        if !groups.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel("Where to watch")
                    .padding(.bottom, 4)
                ForEach(groups) { group in
                    HStack(spacing: 12) {
                        Text(group.label)
                            .font(.bodyText)
                            .foregroundStyle(.tertiaryText)
                            .frame(width: 172, alignment: .leading)
                        ForEach(group.services) { service in
                            TicketStub(
                                service.name, kind: service.isHighlighted ? .primary : .secondary,
                                size: .large)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        "\(group.label): \(group.services.map(\.name).joined(separator: ", "))")
                }
                Text("Streaming data from JustWatch")
                    .font(.credit)
                    .foregroundStyle(.tertiaryText)
                    .padding(.top, 4)
            }
            .padding(.top, 30)
            .accessibilityIdentifier("detail-where-to-watch")
        }
    }

    // MARK: Cast

    @ViewBuilder private var cast: some View {
        let members = viewModel.cast
        if !members.isEmpty {
            VStack(alignment: .leading, spacing: 18) {
                SectionLabel("Cast")
                HStack(spacing: 30) {
                    ForEach(members) { member in
                        CastChip(member: member)
                    }
                }
                // The row may run past the column, over the dark foot of the
                // backdrop.
                .fixedSize()
            }
            .padding(.top, 22)
            .accessibilityIdentifier("detail-cast")
        }
    }
}

/// The buttons focus can rest on.
private enum DetailButton: Hashable {
    case watch
    /// Add, or Mark Watched: whichever the title's place on the list calls for.
    case list
    case trailer
    case remove
}

/// The title: its TMDB logo art when there is some, otherwise its name in
/// Bebas Neue.
private struct DetailTitle: View {
    let title: String
    let logoPath: String?

    private static let height: CGFloat = 150

    var body: some View {
        Group {
            if let url = TMDBImage.url(path: logoPath, size: .logo) {
                AsyncImage(url: url, transaction: Transaction(animation: .easeIn(duration: 0.25))) {
                    phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 620, maxHeight: Self.height, alignment: .bottomLeading)
                            .transition(.opacity)
                    case .failure:
                        name
                    default:
                        Color.clear
                    }
                }
            } else {
                name
            }
        }
        .frame(height: Self.height, alignment: .bottomLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("detail-title")
    }

    private var name: some View {
        Text(title)
            .font(.detailTitle)
            .textCase(.uppercase)
            .foregroundStyle(Palette.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.45)
    }
}

/// The backdrop art on the right of the screen, under a scrim that darkens
/// toward the text on the left and toward the foot.
private struct DetailBackdrop: View {
    let path: String?
    let width: CGFloat

    var body: some View {
        ZStack {
            if let url = TMDBImage.url(path: path, size: .backdrop) {
                AsyncImage(url: url, transaction: Transaction(animation: .easeIn(duration: 0.4))) {
                    phase in
                    if case .success(let image) = phase {
                        image
                            .resizable()
                            .scaledToFill()
                            .transition(.opacity)
                    }
                }
                .frame(width: width)
                .frame(maxHeight: .infinity)
                .clipped()
            }
            LinearGradient(
                stops: [
                    .init(color: Palette.background, location: 0),
                    .init(color: Palette.background.opacity(0.82), location: 0.22),
                    .init(color: Palette.background.opacity(0.25), location: 0.6),
                    .init(color: .clear, location: 1),
                ], startPoint: .leading, endPoint: .trailing)
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.5),
                    .init(color: Palette.background.opacity(0.8), location: 0.8),
                    .init(color: Palette.background.opacity(0.92), location: 1),
                ], startPoint: .top, endPoint: .bottom)
        }
        .frame(width: width)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        .accessibilityHidden(true)
    }
}

/// Stands in for the scores and synopsis while they load: three blank stubs
/// and three lines, sketched.
private struct DetailLoadingSketch: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 18) {
                ForEach([100, 208, 146], id: \.self) { width in
                    SketchedRectangle(pass: .second)
                        .stroke(
                            Palette.dashedLine,
                            style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
                        )
                        .frame(width: CGFloat(width), height: 92)
                }
            }
            VStack(alignment: .leading, spacing: 20) {
                ForEach([860, 900, 560], id: \.self) { width in
                    PencilUnderline()
                        .stroke(
                            Palette.dashedLine, style: StrokeStyle(lineWidth: 3, lineCap: .round)
                        )
                        .frame(width: CGFloat(width), height: 8)
                }
            }
            .padding(.top, 10)
        }
        .accessibilityElement()
        .accessibilityLabel("Loading")
    }
}

/// A cast member: their photograph, or their initials, and their name.
private struct CastChip: View {
    let member: CastMember

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(Palette.surfaceRaised)
                Text(DetailViewModel.initials(of: member.name))
                    .font(.stubLabelLarge)
                    .foregroundStyle(Palette.textPrimary)
                if let url = TMDBImage.url(path: member.profilePath, size: .profile) {
                    AsyncImage(url: url) { phase in
                        if case .success(let image) = phase {
                            image
                                .resizable()
                                .scaledToFill()
                        }
                    }
                }
            }
            .frame(width: 64, height: 64)
            .clipShape(Circle())
            .accessibilityHidden(true)

            Text(member.name)
                .font(.metadata)
                .foregroundStyle(Palette.textPrimary)
                .lineLimit(1)
        }
    }
}

#if DEBUG
    #Preview("On the list", traits: .fixedLayout(width: 1920, height: 1080)) {
        let dependencies = SampleData.dependencies(includePosters: true)
        DetailScreen(viewModel: dependencies.makeDetailViewModel(for: SampleData.matrixSummary))
            .modelContainer(dependencies.modelContainer)
    }

    #Preview("Not on the list, no art", traits: .fixedLayout(width: 1920, height: 1080)) {
        let dependencies = SampleData.dependencies(seeded: false)
        DetailScreen(viewModel: dependencies.makeDetailViewModel(for: SampleData.matrixSummary))
            .modelContainer(dependencies.modelContainer)
    }
#endif
