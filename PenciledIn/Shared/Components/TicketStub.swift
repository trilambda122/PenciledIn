import SwiftUI

/// A small label shaped like a ticket stub: square corners and a perforation
/// down its left edge. Service names and "On your list".
struct TicketStub: View {
    enum Kind {
        /// Cream with graphite text. The main service.
        case primary
        /// Raised surface with primary text. Other options.
        case secondary
    }

    enum Size {
        /// On a poster.
        case small
        /// In a row on the Detail screen.
        case large
    }

    let text: String
    var kind: Kind = .primary
    var size: Size = .small

    init(_ text: String, kind: Kind = .primary, size: Size = .small) {
        self.text = text
        self.kind = kind
        self.size = size
    }

    var body: some View {
        Text(text)
            .font(size == .small ? .stubLabel : .stubLabelLarge)
            .foregroundStyle(kind == .primary ? Palette.graphite : Palette.textPrimary)
            .lineLimit(1)
            // Keep to one line, but let a long name shorten with an ellipsis
            // when the stub is given less room than it wants.
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, size == .small ? 14 : 18)
            .padding(.trailing, size == .small ? 12 : 16)
            .padding(.vertical, size == .small ? 5 : 6)
            .ticketStubBackground(
                fill: kind == .primary ? Palette.stubCream : Palette.surfaceRaised,
                perforation: kind == .primary ? Palette.graphite : Palette.dashedLine)
    }
}

/// A score from one source, on a ticket stub. Show one only for a score the
/// service returned; never an empty stub.
struct ScoreStub: View {
    let source: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(source)
                .font(.metadata)
                .foregroundStyle(Palette.textSecondary)
            Text(value)
                .font(.scoreValue)
                .foregroundStyle(Palette.textPrimary)
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.leading, 26)
        .padding(.trailing, 24)
        .padding(.vertical, 12)
        .ticketStubBackground(fill: Palette.surface, perforation: Palette.dashedLine)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(source) score \(value)")
    }
}

extension View {
    /// The stub shape behind a label: a fill with square corners and a dashed
    /// line down the left edge.
    fileprivate func ticketStubBackground(fill: Color, perforation: Color) -> some View {
        background {
            RoundedRectangle(cornerRadius: 4)
                .fill(fill)
                .overlay(alignment: .leading) {
                    Perforation()
                        .stroke(perforation, style: StrokeStyle(lineWidth: 3, dash: [4, 4]))
                        .frame(width: 3)
                        .padding(.vertical, 2)
                        .padding(.leading, 1)
                }
        }
    }
}
