import SwiftUI

/// A Bebas Neue heading with a pencil underline. Screen and shelf headings.
struct PencilHeading: View {
    enum Level {
        /// The heading of a screen, 68 points.
        case screen
        /// The heading of a shelf, 46 points.
        case shelf
    }

    let text: String
    var level: Level = .screen

    init(_ text: String, level: Level = .screen) {
        self.text = text
        self.level = level
    }

    var body: some View {
        Text(text)
            .font(level == .screen ? .screenHeading : .shelfHeading)
            .textCase(.uppercase)
            .foregroundStyle(Palette.textPrimary)
            .lineLimit(1)
            .padding(.bottom, 8)
            .overlay(alignment: .bottom) {
                PencilUnderline()
                    .stroke(Palette.pencilYellow, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .frame(height: 8)
                    // The line runs a little past the text, as a drawn line would.
                    .padding(.trailing, -10)
                    .accessibilityHidden(true)
            }
            .accessibilityAddTraits(.isHeader)
    }
}

/// A small Bebas Neue label over a section, such as "Where to watch".
struct SectionLabel: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.sectionLabel)
            .textCase(.uppercase)
            .foregroundStyle(.tertiaryText)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A short handwritten phrase in pencil yellow, tilted slightly. Never use
/// this for anything the viewer must read to operate the app.
struct HandwrittenNote: View {
    let text: String
    var size: CGFloat = 34

    init(_ text: String, size: CGFloat = 34) {
        self.text = text
        self.size = size
    }

    var body: some View {
        Text(text)
            .font(.handwrittenNote(size: size))
            .foregroundStyle(Palette.pencilYellow)
            .lineLimit(1)
            .rotationEffect(.degrees(-2.5))
    }
}
