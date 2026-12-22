import PenciledInCore
import SwiftUI

/// A title from TMDB on a Discover shelf or in the Search results.
///
/// Selecting it adds the title to the watchlist. A title already on the list
/// carries an "On your list" stub, and selecting it opens its details. A long
/// press opens the details of either. The focused card shows its scores, or what
/// it is until they arrive, and the handwritten "press to add" when it can be
/// added.
struct TitleCard: View {
    let title: TitleSummary
    let size: PosterSize
    let isOnList: Bool
    /// The view model of the screen showing the card. It supplies the card's
    /// text and performs the add.
    let browser: any TitleBrowsing
    let identifier: String

    @FocusState private var isFocused: Bool
    @Environment(\.openDetail) private var openDetail
    /// When a long press was last recognized on this card.
    @State private var longPressedAt: Date?

    /// The height kept under every poster for the focused card's caption, so
    /// the layout does not shift as focus moves.
    static let captionHeight: CGFloat = 78

    var body: some View {
        VStack(spacing: 22) {
            Button {
                // Letting go after a long press also counts as a press. That
                // one has already opened the details, so it is ignored. The
                // time limit means a press can never be swallowed later on.
                if let pressed = longPressedAt {
                    longPressedAt = nil
                    if Date.now.timeIntervalSince(pressed) < 5 { return }
                }
                switch browser.selectionAction(isOnList: isOnList) {
                case .add: browser.add(title)
                case .openDetail: openDetail(title)
                }
            } label: {
                PosterCard(
                    posterURL: TMDBImage.url(path: title.posterPath, size: .poster),
                    title: title.title,
                    size: size,
                    stub: browser.stub(isOnList: isOnList)
                )
            }
            .buttonStyle(.pencilFocus)
            .focused($isFocused)
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.6).onEnded { _ in
                    longPressedAt = .now
                    openDetail(title)
                }
            )
            .accessibilityAction(named: "Details") {
                openDetail(title)
            }
            .accessibilityLabel(browser.accessibilityLabel(for: title, isOnList: isOnList))
            .accessibilityValue(browser.spokenScores(for: title) ?? "")
            .accessibilityHint(browser.accessibilityHint(isOnList: isOnList) ?? "")
            .accessibilityIdentifier(identifier)

            VStack(spacing: 0) {
                Text(browser.caption(for: title))
                    .font(.metadata)
                    .foregroundStyle(Palette.textSecondary)
                if let note = browser.note(isOnList: isOnList) {
                    HandwrittenNote(note, size: 32)
                }
            }
            .lineLimit(1)
            .frame(width: size.width + 30, height: Self.captionHeight, alignment: .top)
            .opacity(isFocused ? 1 : 0)
            .accessibilityHidden(true)
        }
        .frame(width: size.width)
        .zIndex(isFocused ? 1 : 0)
        // Scores are fetched for the poster focus rests on. Moving on before
        // the pause ends cancels the fetch.
        .task(id: isFocused) {
            if isFocused {
                await browser.loadScores(for: title)
            }
        }
    }
}

extension View {
    /// Shows the browsing view model's error message, when it has one.
    func addErrorAlert(for browser: any TitleBrowsing) -> some View {
        alert(
            "Something went wrong",
            isPresented: Binding(
                get: { browser.errorMessage != nil },
                set: { if !$0 { browser.dismissError() } })
        ) {
            Button("OK") { browser.dismissError() }
        } message: {
            Text(browser.errorMessage ?? "")
        }
    }
}
