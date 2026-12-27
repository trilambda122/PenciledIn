import SwiftUI

/// A filter label, on the Watchlist and on Discover. Selected: circled in pencil. Focused: underlined in pencil
/// and lifted slightly.
struct FilterButtonStyle: ButtonStyle {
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
