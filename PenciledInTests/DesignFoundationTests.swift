//
//  DesignFoundationTests.swift
//  PenciledInTests
//

import SwiftUI
import Testing
import UIKit

@testable import PenciledIn

/// Checks on the design foundations that can be made without looking at the
/// screen. How the components look is checked in Xcode Previews against
/// `docs/mockups/`.
///
/// The app target's types are isolated to the main actor by default, so the
/// suite runs there too.
@MainActor
struct DesignFoundationTests {

    // MARK: Fonts

    @Test func bebasNeueIsBundledAndRegistered() throws {
        let font = try #require(UIFont(name: Typeface.heading, size: 40))

        #expect(font.familyName == "Bebas Neue")
    }

    @Test func caveatIsBundledAndRegistered() throws {
        let font = try #require(UIFont(name: Typeface.handwritten, size: 34))

        #expect(font.familyName == "Caveat")
    }

    /// Notes are set in Caveat Bold, which is a position on the font's weight
    /// axis and not a separate file.
    @Test func caveatHasABoldFace() {
        let faces = UIFont.fontNames(forFamilyName: "Caveat")

        #expect(faces.contains { $0.localizedCaseInsensitiveContains("bold") })
    }

    @Test func fontFilesAreListedInInfoPlist() throws {
        let listed = try #require(
            Bundle.main.object(forInfoDictionaryKey: "UIAppFonts") as? [String])

        #expect(Set(listed) == ["BebasNeue-Regular.ttf", "Caveat-VariableFont_wght.ttf"])
        for file in listed {
            let name = (file as NSString).deletingPathExtension
            #expect(Bundle.main.url(forResource: name, withExtension: "ttf") != nil, "\(file)")
        }
    }

    /// The SIL Open Font License asks that the licence travel with the font.
    @Test(arguments: ["BebasNeue-OFL", "Caveat-OFL"])
    func fontLicenceIsBundled(name: String) throws {
        let url = try #require(Bundle.main.url(forResource: name, withExtension: "txt"))
        let text = try String(contentsOf: url, encoding: .utf8)

        #expect(text.contains("SIL OPEN FONT LICENSE Version 1.1"))
    }

    // MARK: Colors

    /// The palette values in `docs/DESIGN.md`.
    @Test func paletteMatchesTheDesignSpecification() {
        #expect(Palette.Hex.background == 0x0E0F12)
        #expect(Palette.Hex.surface == 0x1C1E24)
        #expect(Palette.Hex.surfaceRaised == 0x2A2C33)
        #expect(Palette.Hex.textPrimary == 0xF4EFE4)
        #expect(Palette.Hex.textSecondary == 0xD8D3C7)
        #expect(Palette.Hex.textTertiary == 0xB9B4A8)
        #expect(Palette.Hex.pencilYellow == 0xF2C14E)
        #expect(Palette.Hex.stubCream == 0xFFF8EB)
        #expect(Palette.Hex.graphite == 0x2A2C34)
        #expect(Palette.Hex.dashedLine == 0x5A5D66)
    }

    struct Pairing: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let text: UInt32
        let background: UInt32
    }

    /// Every place the components put text on a color.
    nonisolated static let textPairings: [Pairing] = [
        Pairing(
            testDescription: "primary text on background", text: Palette.Hex.textPrimary,
            background: Palette.Hex.background),
        Pairing(
            testDescription: "secondary text on background", text: Palette.Hex.textSecondary,
            background: Palette.Hex.background),
        Pairing(
            testDescription: "tertiary text on background", text: Palette.Hex.textTertiary,
            background: Palette.Hex.background),
        Pairing(
            testDescription: "handwritten note on background", text: Palette.Hex.pencilYellow,
            background: Palette.Hex.background),
        Pairing(
            testDescription: "primary text on surface", text: Palette.Hex.textPrimary,
            background: Palette.Hex.surface),
        Pairing(
            testDescription: "secondary text on surface", text: Palette.Hex.textSecondary,
            background: Palette.Hex.surface),
        Pairing(
            testDescription: "tertiary text on surface", text: Palette.Hex.textTertiary,
            background: Palette.Hex.surface),
        Pairing(
            testDescription: "primary text on raised surface", text: Palette.Hex.textPrimary,
            background: Palette.Hex.surfaceRaised),
        Pairing(
            testDescription: "ticket stub text on cream", text: Palette.Hex.graphite,
            background: Palette.Hex.stubCream),
        Pairing(
            testDescription: "primary button text on yellow", text: Palette.Hex.background,
            background: Palette.Hex.pencilYellow),
    ]

    /// `docs/DESIGN.md`: text meets a 4.5 to 1 contrast ratio for every pairing.
    @Test(arguments: textPairings)
    func textMeetsTheContrastRatio(pairing: Pairing) {
        #expect(Self.contrastRatio(pairing.text, pairing.background) >= 4.5)
    }

    @Test func contrastRatioIsComputedCorrectly() {
        #expect(abs(Self.contrastRatio(0xFFFFFF, 0x000000) - 21) < 0.001)
        #expect(abs(Self.contrastRatio(0x777777, 0x777777) - 1) < 0.001)
        // A known reference pair: #767676 on white is 4.54 to 1.
        #expect(abs(Self.contrastRatio(0x767676, 0xFFFFFF) - 4.54) < 0.01)
    }

    /// The WCAG 2.1 contrast ratio between two `0xRRGGBB` colors.
    private static func contrastRatio(_ first: UInt32, _ second: UInt32) -> Double {
        func luminance(_ hex: UInt32) -> Double {
            func channel(_ shift: UInt32) -> Double {
                let value = Double((hex >> shift) & 0xFF) / 255
                return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
        }
        let lighter = max(luminance(first), luminance(second))
        let darker = min(luminance(first), luminance(second))
        return (lighter + 0.05) / (darker + 0.05)
    }

    // MARK: Layout values

    @Test func posterSizesMatchTheDesignSpecification() {
        #expect(PosterSize.grid.width == 220)
        #expect(PosterSize.grid.height == 330)
        #expect(PosterSize.shelf.width == 200)
        #expect(PosterSize.shelf.height == 300)
        #expect(PosterSize.cornerRadius == 14)
        #expect(PencilFocusModifier.outlineOutset == 12)
        #expect(PencilFocusModifier.focusedScale == 1.08)
    }

    // MARK: Hand-drawn shapes

    private let rect = CGRect(x: 0, y: 0, width: 220, height: 330)

    /// The outline must not shimmer between frames, so a shape drawn twice
    /// with the same size is exactly the same path.
    @Test func shapesAreIdenticalEveryTimeTheyAreDrawn() {
        #expect(
            SketchedRectangle(pass: .first).path(in: rect)
                == SketchedRectangle(pass: .first).path(in: rect))
        #expect(
            SketchedRectangle(pass: .second).path(in: rect)
                == SketchedRectangle(pass: .second).path(in: rect))
        #expect(PencilUnderline().path(in: rect) == PencilUnderline().path(in: rect))
        #expect(HandDrawnCircle().path(in: rect) == HandDrawnCircle().path(in: rect))
        #expect(
            PenciledCheckShape(pass: .first).path(in: rect)
                == PenciledCheckShape(pass: .first).path(in: rect))
    }

    /// The two passes differ, which is what makes a line look sketched twice.
    @Test func theTwoPassesOfALineDiffer() {
        #expect(
            SketchedRectangle(pass: .first).path(in: rect)
                != SketchedRectangle(pass: .second).path(in: rect))
        #expect(
            PenciledCheckShape(pass: .first).path(in: rect)
                != PenciledCheckShape(pass: .second).path(in: rect))
    }

    /// A sketched outline strays from the true rectangle by a few points, not more.
    @Test(arguments: [PencilPass.first, .second])
    func sketchedRectangleStaysCloseToItsRectangle(pass: PencilPass) {
        let bounds = SketchedRectangle(pass: pass).path(in: rect).boundingRect

        #expect(rect.insetBy(dx: -12, dy: -12).contains(bounds))
        #expect(bounds.contains(rect.insetBy(dx: 6, dy: 6)))
    }

    @Test func shapesDrawSomethingAtEverySize() {
        for size in [CGSize(width: 20, height: 10), CGSize(width: 1240, height: 700)] {
            let rect = CGRect(origin: .zero, size: size)
            #expect(!SketchedRectangle().path(in: rect).isEmpty)
            #expect(!PencilUnderline().path(in: rect).isEmpty)
            #expect(!HandDrawnCircle().path(in: rect).isEmpty)
            #expect(!PenciledCheckShape().path(in: rect).isEmpty)
            #expect(!Perforation().path(in: rect).isEmpty)
        }
    }

    /// The circle overshoots where it closes: it does not end where it began.
    @Test func handDrawnCircleOvershoots() throws {
        let rect = CGRect(x: 0, y: 0, width: 80, height: 46)
        var points: [CGPoint] = []
        // `Path.forEach` is the only way to read a path; it is not a sequence.
        // swift-format-ignore: ReplaceForEachWithForLoop
        HandDrawnCircle().path(in: rect).forEach { element in
            switch element {
            case .move(let point), .line(let point): points.append(point)
            default: break
            }
        }
        let first = try #require(points.first)
        let last = try #require(points.last)

        #expect(hypot(last.x - first.x, last.y - first.y) > 6)
    }
}
