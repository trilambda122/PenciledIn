import SwiftUI

/// The hand-drawn outline: two strokes, one bold and one lighter and slightly
/// offset, so the line looks sketched twice.
struct PencilOutline: View {
    var color: Color = Palette.pencilYellow

    var body: some View {
        ZStack {
            SketchedRectangle(pass: .first)
                .stroke(color, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            SketchedRectangle(pass: .second)
                .stroke(
                    color.opacity(0.75),
                    style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

/// How a focused item looks: the pencil outline 12 points outside its edge, a
/// lift to 1.08 scale, and a deep shadow.
///
/// With Reduce Motion on, the item does not scale. The outline cross-fades in.
struct PencilFocusModifier: ViewModifier {
    /// How far outside the item's edge the outline sits.
    static let outlineOutset: CGFloat = 12
    static let focusedScale: CGFloat = 1.08

    let isFocused: Bool
    var outlineColor: Color = Palette.pencilYellow

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay {
                PencilOutline(color: outlineColor)
                    .padding(-Self.outlineOutset)
                    .opacity(isFocused ? 1 : 0)
            }
            .scaleEffect(isFocused && !reduceMotion ? Self.focusedScale : 1)
            .shadow(color: .black.opacity(isFocused ? 0.55 : 0), radius: 22, y: 14)
            .animation(
                reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.28, bounce: 0.2),
                value: isFocused)
    }
}

extension View {
    /// Shows the pencil focus treatment when `isFocused` is true.
    func pencilFocus(_ isFocused: Bool, outlineColor: Color = Palette.pencilYellow) -> some View {
        modifier(PencilFocusModifier(isFocused: isFocused, outlineColor: outlineColor))
    }
}

/// A button style for content, such as a poster, that shows only the pencil
/// focus treatment. The system focus engine still decides what is focused.
struct PencilFocusButtonStyle: ButtonStyle {
    var outlineColor: Color = Palette.pencilYellow

    func makeBody(configuration: Configuration) -> some View {
        FocusedLabel(configuration: configuration, outlineColor: outlineColor)
    }

    private struct FocusedLabel: View {
        let configuration: Configuration
        let outlineColor: Color

        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label
                .opacity(configuration.isPressed ? 0.8 : 1)
                .pencilFocus(isFocused, outlineColor: outlineColor)
        }
    }
}

/// The app's text buttons. The primary button is pencil yellow; the others
/// sit on the raised surface.
struct PencilButtonStyle: ButtonStyle {
    enum Kind {
        case primary
        case secondary
    }

    var kind: Kind = .secondary

    func makeBody(configuration: Configuration) -> some View {
        StyledLabel(configuration: configuration, kind: kind)
    }

    private struct StyledLabel: View {
        let configuration: Configuration
        let kind: Kind

        @Environment(\.isFocused) private var isFocused
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(kind == .primary ? .buttonLabel.bold() : .buttonLabel)
                .foregroundStyle(kind == .primary ? Palette.background : Palette.textPrimary)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 32)
                .frame(minHeight: 70)
                .background(
                    kind == .primary ? Palette.pencilYellow : Palette.surfaceRaised,
                    in: RoundedRectangle(cornerRadius: 18)
                )
                .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
                // A yellow outline would vanish against the yellow button.
                .pencilFocus(
                    isFocused,
                    outlineColor: kind == .primary ? Palette.textPrimary : Palette.pencilYellow)
        }
    }
}

extension ButtonStyle where Self == PencilButtonStyle {
    static var pencilPrimary: PencilButtonStyle { PencilButtonStyle(kind: .primary) }
    static var pencilSecondary: PencilButtonStyle { PencilButtonStyle(kind: .secondary) }
}

extension ButtonStyle where Self == PencilFocusButtonStyle {
    /// For posters and other artwork: the pencil focus treatment and nothing else.
    static var pencilFocus: PencilFocusButtonStyle { PencilFocusButtonStyle() }
}
