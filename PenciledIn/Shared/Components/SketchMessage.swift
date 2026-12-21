import SwiftUI

/// A short message under a sketch of three blank posters. Screens show it
/// when they have nothing to list.
struct SketchMessage: View {
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 26) {
            sketch
            Text(title)
                .font(.shelfHeading)
                .textCase(.uppercase)
                .foregroundStyle(Palette.textPrimary)
            Text(message)
                .font(.bodyText)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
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

/// A plain message with a retry button, for a request that failed. The
/// message is the app's own wording, never text from a web service.
struct RetryMessage: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        HStack(spacing: 36) {
            Text(message)
                .font(.bodyText)
                .foregroundStyle(Palette.textSecondary)
            Button("Try Again", action: retry)
                .buttonStyle(.pencilSecondary)
        }
        .padding(.vertical, 30)
        // Room for the button's focus outline.
        .padding(.horizontal, 14)
    }
}

/// A row of blank poster sketches, shown while titles load.
struct PosterPlaceholderRow: View {
    let size: PosterSize
    let count: Int
    let spacing: CGFloat

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(0..<count, id: \.self) { _ in
                PosterPlaceholder(title: nil)
                    .frame(width: size.width, height: size.height)
                    .clipShape(RoundedRectangle(cornerRadius: PosterSize.cornerRadius))
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Loading")
    }
}
