import SwiftUI

/// The names of the bundled typefaces. See `Fonts/README.md`.
nonisolated enum Typeface {
    /// Bebas Neue, a condensed all-capitals face, for headings.
    static let heading = "BebasNeue-Regular"
    /// Caveat, a handwriting face, for short notes only.
    static let handwritten = "Caveat"
}

/// The type styles in `docs/DESIGN.md`. Sizes are in points on the
/// 1920x1080 tvOS canvas. No interface text is smaller than 19 points.
extension Font {
    // MARK: Bebas Neue. Set the text in uppercase.

    /// The Detail title, when no logo art exists.
    static let detailTitle = Font.custom(Typeface.heading, fixedSize: 128)
    static let screenHeading = Font.custom(Typeface.heading, fixedSize: 68)
    static let shelfHeading = Font.custom(Typeface.heading, fixedSize: 46)
    static let sectionLabel = Font.custom(Typeface.heading, fixedSize: 34)

    /// A title set on a poster tile that has no artwork.
    static let posterTitle = Font.custom(Typeface.heading, fixedSize: 40)

    // MARK: Caveat Bold. Short phrases only, never anything needed to operate the app.

    /// A handwritten note, 32 to 38 points.
    static func handwrittenNote(size: CGFloat = 34) -> Font {
        Font.custom(Typeface.handwritten, fixedSize: min(max(size, 32), 38)).weight(.bold)
    }

    // MARK: System font

    static let tabLabel = Font.system(size: 28, weight: .semibold)
    static let buttonLabel = Font.system(size: 28, weight: .semibold)
    static let bodyText = Font.system(size: 28, weight: .regular)
    static let filterLabel = Font.system(size: 26, weight: .regular)
    static let filterLabelSelected = Font.system(size: 26, weight: .semibold)
    static let focusedCaptionTitle = Font.system(size: 24, weight: .bold)
    static let metadata = Font.system(size: 24, weight: .regular)
    /// The line under the Detail title.
    static let detailMetadata = Font.system(size: 27, weight: .regular)
    /// A data credit beside the data it credits.
    static let credit = Font.system(size: 21, weight: .regular)
    static let scoreValue = Font.system(size: 38, weight: .heavy)
    /// A service tile's name and the state beneath it, on Settings.
    static let tileTitle = Font.system(size: 29, weight: .bold)
    static let tileStatus = Font.system(size: 23, weight: .semibold)
    static let stubLabel = Font.system(size: 19, weight: .bold)
    static let stubLabelLarge = Font.system(size: 26, weight: .semibold)
}
