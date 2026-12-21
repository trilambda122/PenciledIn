import SwiftUI

/// The colors in `docs/DESIGN.md`. Every screen uses these and nothing else.
///
/// Text on the background meets a 4.5 to 1 contrast ratio for every pairing.
/// The app's tests check that, so keep `Hex` as the single source of values.
nonisolated enum Palette {
    /// The raw values, as `0xRRGGBB`.
    enum Hex {
        static let background: UInt32 = 0x0E0F12
        static let surface: UInt32 = 0x1C1E24
        static let surfaceRaised: UInt32 = 0x2A2C33
        static let textPrimary: UInt32 = 0xF4EFE4
        static let textSecondary: UInt32 = 0xD8D3C7
        static let textTertiary: UInt32 = 0xB9B4A8
        static let pencilYellow: UInt32 = 0xF2C14E
        static let stubCream: UInt32 = 0xFFF8EB
        static let graphite: UInt32 = 0x2A2C34
        static let dashedLine: UInt32 = 0x5A5D66
    }

    /// Every screen.
    static let background = Color(hex: Hex.background)
    /// Tab bar, cards, search field, unselected tiles.
    static let surface = Color(hex: Hex.surface)
    /// Secondary buttons, watched tiles.
    static let surfaceRaised = Color(hex: Hex.surfaceRaised)
    /// Headings, body, selected tab background.
    static let textPrimary = Color(hex: Hex.textPrimary)
    /// Metadata, unselected filters.
    static let textSecondary = Color(hex: Hex.textSecondary)
    /// Section labels, hints, unselected tabs. Prefer `TertiaryTextStyle`,
    /// which respects Increase Contrast.
    static let textTertiary = Color(hex: Hex.textTertiary)
    /// Focus outline, underlines, handwritten notes, primary button.
    static let pencilYellow = Color(hex: Hex.pencilYellow)
    /// Ticket-stub labels.
    static let stubCream = Color(hex: Hex.stubCream)
    /// Text and perforation on ticket stubs.
    static let graphite = Color(hex: Hex.graphite)
    /// Perforation on dark stubs, dashed outlines.
    static let dashedLine = Color(hex: Hex.dashedLine)
}

extension Color {
    /// A color from a `0xRRGGBB` value.
    nonisolated init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

/// Tertiary text. With Increase Contrast on, it rises to the secondary color.
nonisolated struct TertiaryTextStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        environment.colorSchemeContrast == .increased
            ? Palette.textSecondary : Palette.textTertiary
    }
}

extension ShapeStyle where Self == TertiaryTextStyle {
    /// Section labels and hints. Respects Increase Contrast.
    static var tertiaryText: TertiaryTextStyle { TertiaryTextStyle() }
}
