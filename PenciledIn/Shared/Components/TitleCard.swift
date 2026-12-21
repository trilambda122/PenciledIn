import PenciledInCore
import SwiftUI

/// A title from TMDB on a Discover shelf or in the Search results.
///
/// Selecting it adds the title to the watchlist. A title already on the list
/// carries an "On your list" stub. The focused card shows a line about the
/// title and, when it can be added, the handwritten "press to add".
struct TitleCard: View {
    let title: TitleSummary
    let size: PosterSize
    let isOnList: Bool
    /// The view model of the screen showing the card. It supplies the card's
    /// text and performs the add.
    let browser: any TitleBrowsing
    let identifier: String

    @FocusState private var isFocused: Bool

    /// The height kept under every poster for the focused card's caption, so
    /// the layout does not shift as focus moves.
    static let captionHeight: CGFloat = 78

    var body: some View {
        VStack(spacing: 22) {
            Button {
                browser.add(title)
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
            .accessibilityLabel(browser.accessibilityLabel(for: title, isOnList: isOnList))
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
