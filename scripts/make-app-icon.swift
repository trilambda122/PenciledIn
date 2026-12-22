// make-app-icon.swift: draws the app icon's three layers and the Top Shelf
// images into the asset catalog.
//
//   swift scripts/make-app-icon.swift
//
// The artwork follows docs/mockups/06-app-icon.png: ruled paper at the back,
// a sketched ticket stub in the middle, and the yellow pencil in front. tvOS
// shifts the layers apart when the icon is focused. Run from the repository
// root. It uses only Apple frameworks and the bundled Bebas Neue.

import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: Colors, from docs/DESIGN.md

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

let paper = color(0xF4EFE4)
let rule = color(0xE3DBCA)
let graphite = color(0x2A2C34)
let pencilYellow = color(0xF2C14E)
let pencilShade = color(0xD9A537)
let wood = color(0xE8CBA2)
let ferrule = color(0xB7B2A6)
let eraser = color(0xE8878C)

// MARK: The design space

/// The icon is drawn in an 800 by 480 space with the origin at the top left,
/// then scaled to each size.
let designSize = CGSize(width: 800, height: 480)

let headingFont: CTFont = {
    let url = URL(fileURLWithPath: "PenciledIn/Fonts/BebasNeue-Regular.ttf")
    guard
        let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL)
            as? [CTFontDescriptor], let descriptor = descriptors.first
    else { fatalError("Run from the repository root: Bebas Neue was not found.") }
    return CTFontCreateWithFontDescriptor(descriptor, 100, nil)
}()

/// The outline of a line of text, centered on `center`, in top-left
/// coordinates.
func textPath(_ text: String, size: CGFloat, center: CGPoint, tracking: CGFloat = 0) -> CGPath {
    let font = CTFontCreateCopyWithAttributes(headingFont, size, nil, nil)
    var characters = Array(text.utf16)
    var glyphs = [CGGlyph](repeating: 0, count: characters.count)
    CTFontGetGlyphsForCharacters(font, &characters, &glyphs, characters.count)
    var advances = [CGSize](repeating: .zero, count: glyphs.count)
    CTFontGetAdvancesForGlyphs(font, .horizontal, glyphs, &advances, glyphs.count)

    let path = CGMutablePath()
    var x: CGFloat = 0
    for (glyph, advance) in zip(glyphs, advances) {
        // Glyph outlines have y pointing up; the design space has it down.
        var flip = CGAffineTransform(translationX: x, y: 0).scaledBy(x: 1, y: -1)
        if let outline = CTFontCreatePathForGlyph(font, glyph, &flip) {
            path.addPath(outline)
        }
        x += advance.width + tracking
    }
    let box = path.boundingBoxOfPath
    var move = CGAffineTransform(translationX: center.x - box.midX, y: center.y - box.midY)
    return path.copy(using: &move) ?? path
}

// MARK: Back: ruled paper

func drawPaper(in context: CGContext, size: CGSize, lineSpacing: CGFloat, lineWidth: CGFloat) {
    context.setFillColor(paper)
    context.fill(CGRect(origin: .zero, size: size))
    context.setStrokeColor(rule)
    context.setLineWidth(lineWidth)
    var y = lineSpacing
    while y < size.height - 1 {
        context.move(to: CGPoint(x: 0, y: y))
        context.addLine(to: CGPoint(x: size.width, y: y))
        y += lineSpacing
    }
    context.strokePath()
}

// MARK: Middle: the sketched ticket stub

/// The ticket's outline, centered on the origin: a rounded rectangle with a
/// half-round bite out of each short side.
func ticketOutline(width: CGFloat, height: CGFloat, corner: CGFloat, notch: CGFloat) -> CGPath {
    let left = -width / 2
    let right = width / 2
    let top = -height / 2
    let bottom = height / 2
    let path = CGMutablePath()
    path.move(to: CGPoint(x: left + corner, y: top))
    path.addLine(to: CGPoint(x: right - corner, y: top))
    path.addArc(
        tangent1End: CGPoint(x: right, y: top), tangent2End: CGPoint(x: right, y: top + corner),
        radius: corner)
    path.addLine(to: CGPoint(x: right, y: -notch))
    path.addArc(
        center: CGPoint(x: right, y: 0), radius: notch, startAngle: -.pi / 2, endAngle: .pi / 2,
        clockwise: true)
    path.addLine(to: CGPoint(x: right, y: bottom - corner))
    path.addArc(
        tangent1End: CGPoint(x: right, y: bottom),
        tangent2End: CGPoint(x: right - corner, y: bottom),
        radius: corner)
    path.addLine(to: CGPoint(x: left + corner, y: bottom))
    path.addArc(
        tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: left, y: bottom - corner),
        radius: corner)
    path.addLine(to: CGPoint(x: left, y: notch))
    path.addArc(
        center: CGPoint(x: left, y: 0), radius: notch, startAngle: .pi / 2, endAngle: -.pi / 2,
        clockwise: true)
    path.addLine(to: CGPoint(x: left, y: top + corner))
    path.addArc(
        tangent1End: CGPoint(x: left, y: top), tangent2End: CGPoint(x: left + corner, y: top),
        radius: corner)
    path.closeSubpath()
    return path
}

func starPath(center: CGPoint, outer: CGFloat, inner: CGFloat) -> CGPath {
    let path = CGMutablePath()
    for index in 0..<10 {
        let radius = index.isMultiple(of: 2) ? outer : inner
        let angle = CGFloat(index) * .pi / 5 - .pi / 2
        let point = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
        if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
    }
    path.closeSubpath()
    return path
}

/// Strokes a path twice, the second pass lighter and slightly off, so the
/// line looks sketched, as the focus outline does in the app.
func sketch(_ path: CGPath, in context: CGContext, width: CGFloat, dash: [CGFloat] = []) {
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.setLineDash(phase: 0, lengths: dash)

    context.saveGState()
    context.translateBy(x: 2.2, y: 1.6)
    context.rotate(by: 0.006)
    context.setStrokeColor(graphite.copy(alpha: 0.38) ?? graphite)
    context.setLineWidth(width * 0.5)
    context.addPath(path)
    context.strokePath()
    context.restoreGState()

    context.setStrokeColor(graphite)
    context.setLineWidth(width)
    context.addPath(path)
    context.strokePath()
    context.setLineDash(phase: 0, lengths: [])
}

func drawTicket(in context: CGContext) {
    context.saveGState()
    context.translateBy(x: 392, y: 238)
    context.rotate(by: -7.5 * .pi / 180)

    let width: CGFloat = 452
    let height: CGFloat = 226
    let outline = ticketOutline(width: width, height: height, corner: 16, notch: 31)
    // The ticket is paper too, so the ruled lines do not run through it.
    context.setFillColor(paper)
    context.addPath(outline)
    context.fillPath()
    sketch(outline, in: context, width: 6.5)

    // The perforation between the ticket and its stub.
    let tear = CGMutablePath()
    let tearX = width / 2 - 128
    tear.move(to: CGPoint(x: tearX, y: -height / 2 + 14))
    tear.addLine(to: CGPoint(x: tearX, y: height / 2 - 14))
    sketch(tear, in: context, width: 4, dash: [9, 11])

    // The lettering, in outline.
    let textCenterX = (-width / 2 + tearX) / 2 + 6
    sketch(
        textPath("ADMIT", size: 78, center: CGPoint(x: textCenterX, y: -46), tracking: 3),
        in: context, width: 2.8)
    sketch(
        textPath("ONE", size: 78, center: CGPoint(x: textCenterX, y: 30), tracking: 3),
        in: context, width: 2.8)

    sketch(
        starPath(center: CGPoint(x: (tearX + width / 2) / 2 - 6, y: -8), outer: 34, inner: 14),
        in: context, width: 3.6)

    // A few strokes of shading in the corner.
    let hatch = CGMutablePath()
    for index in 0..<3 {
        let x = -width / 2 + 34 + CGFloat(index) * 20
        hatch.move(to: CGPoint(x: x, y: height / 2 - 18))
        hatch.addLine(to: CGPoint(x: x + 20, y: height / 2 - 44))
    }
    sketch(hatch, in: context, width: 3.2)
    context.restoreGState()
}

// MARK: Front: the pencil

func drawPencil(in context: CGContext) {
    let tip = CGPoint(x: 284, y: 418)
    let end = CGPoint(x: 757, y: 252)
    let length = hypot(end.x - tip.x, end.y - tip.y)
    let half: CGFloat = 23

    context.saveGState()
    context.translateBy(x: tip.x, y: tip.y)
    context.rotate(by: atan2(end.y - tip.y, end.x - tip.x))
    // Now the pencil lies along the x axis, its point at the origin.

    let coneEnd: CGFloat = 70
    let bodyEnd = length - 92
    let ferruleEnd = length - 52

    // A soft shadow lifts the pencil off the sketch.
    context.setShadow(
        offset: CGSize(width: 0, height: -9), blur: 14, color: color(0x2A2C34, alpha: 0.28))
    context.beginTransparencyLayer(auxiliaryInfo: nil)

    // The sharpened wood.
    context.setFillColor(wood)
    context.move(to: .zero)
    context.addLine(to: CGPoint(x: coneEnd, y: -half))
    context.addLine(to: CGPoint(x: coneEnd, y: half))
    context.closePath()
    context.fillPath()

    // The point.
    let pointEnd: CGFloat = 24
    let pointHalf = half * pointEnd / coneEnd
    context.setFillColor(graphite)
    context.move(to: .zero)
    context.addLine(to: CGPoint(x: pointEnd, y: -pointHalf))
    context.addLine(to: CGPoint(x: pointEnd, y: pointHalf))
    context.closePath()
    context.fillPath()

    // The painted body, with a darker band along it.
    context.setFillColor(pencilYellow)
    context.fill(CGRect(x: coneEnd, y: -half, width: bodyEnd - coneEnd, height: half * 2))
    context.setFillColor(pencilShade)
    context.fill(CGRect(x: coneEnd, y: -5, width: bodyEnd - coneEnd, height: 12))

    // The metal band and the eraser.
    context.setFillColor(ferrule)
    context.fill(CGRect(x: bodyEnd, y: -half, width: ferruleEnd - bodyEnd, height: half * 2))
    context.setFillColor(eraser)
    let eraserRect = CGRect(x: ferruleEnd, y: -half, width: length - ferruleEnd, height: half * 2)
    context.addPath(
        CGPath(
            roundedRect: eraserRect.insetBy(dx: -6, dy: 0).offsetBy(dx: 6, dy: 0),
            cornerWidth: 11, cornerHeight: 11, transform: nil))
    context.fillPath()
    context.setFillColor(ferrule)
    context.fill(CGRect(x: bodyEnd, y: -half, width: ferruleEnd - bodyEnd, height: half * 2))

    context.endTransparencyLayer()
    context.restoreGState()
}

// MARK: Rendering

/// A bitmap `size` pixels, with the origin at the top left.
func makeContext(_ size: CGSize, opaque: Bool) -> CGContext {
    let info =
        opaque
        ? CGImageAlphaInfo.noneSkipLast.rawValue : CGImageAlphaInfo.premultipliedLast.rawValue
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
        let context = CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
            bytesPerRow: 0, space: space, bitmapInfo: info)
    else { fatalError("Could not create a bitmap of \(size).") }
    context.translateBy(x: 0, y: size.height)
    context.scaleBy(x: 1, y: -1)
    context.interpolationQuality = .high
    return context
}

func write(_ context: CGContext, to path: String) {
    let url = URL(fileURLWithPath: path)
    guard let image = context.makeImage(),
        let destination = CGImageDestinationCreateWithURL(
            url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { fatalError("Could not write \(path).") }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("Could not write \(path).") }
    print("wrote \(path)")
}

enum Layer: String, CaseIterable {
    case back = "Back"
    case middle = "Middle"
    case front = "Front"
}

/// One layer of the icon at `size` pixels.
func renderLayer(_ layer: Layer, size: CGSize) -> CGContext {
    let context = makeContext(size, opaque: layer == .back)
    context.scaleBy(x: size.width / designSize.width, y: size.height / designSize.height)
    switch layer {
    case .back: drawPaper(in: context, size: designSize, lineSpacing: 90, lineWidth: 3)
    case .middle: drawTicket(in: context)
    case .front: drawPencil(in: context)
    }
    return context
}

/// The Top Shelf image: the same artwork on a wide sheet of ruled paper,
/// beside the app's name.
func renderTopShelf(size: CGSize, scale: CGFloat) -> CGContext {
    let context = makeContext(size, opaque: true)
    context.scaleBy(x: scale, y: scale)
    let width = size.width / scale
    let height = size.height / scale
    drawPaper(
        in: context, size: CGSize(width: width, height: height), lineSpacing: 120, lineWidth: 3.5)

    // The artwork, a little larger than on the icon, left of center.
    let artScale: CGFloat = 1.3
    context.saveGState()
    context.translateBy(
        x: width * 0.29 - designSize.width * artScale / 2,
        y: (height - designSize.height * artScale) / 2)
    context.scaleBy(x: artScale, y: artScale)
    drawTicket(in: context)
    drawPencil(in: context)
    context.restoreGState()

    // The name, in the app's heading face, over a pencil underline.
    let name = textPath(
        "PENCILED IN", size: 180, center: CGPoint(x: width * 0.745, y: height / 2 - 14),
        tracking: 4)
    context.setFillColor(graphite)
    context.addPath(name)
    context.fillPath()

    let box = name.boundingBoxOfPath
    let underline = CGMutablePath()
    underline.move(to: CGPoint(x: box.minX - 6, y: box.maxY + 34))
    underline.addCurve(
        to: CGPoint(x: box.maxX + 14, y: box.maxY + 30),
        control1: CGPoint(x: box.minX + box.width * 0.3, y: box.maxY + 24),
        control2: CGPoint(x: box.minX + box.width * 0.7, y: box.maxY + 42))
    context.setStrokeColor(pencilShade)
    context.setLineWidth(9)
    context.setLineCap(.round)
    context.addPath(underline)
    context.strokePath()
    return context
}

let brand = "PenciledIn/Assets.xcassets/App Icon & Top Shelf Image.brandassets"

for layer in Layer.allCases {
    let small = "\(brand)/App Icon.imagestack/\(layer.rawValue).imagestacklayer/Content.imageset"
    write(
        renderLayer(layer, size: CGSize(width: 400, height: 240)),
        to: "\(small)/\(layer.rawValue).png")
    write(
        renderLayer(layer, size: CGSize(width: 800, height: 480)),
        to: "\(small)/\(layer.rawValue)@2x.png")

    let large =
        "\(brand)/App Icon - App Store.imagestack/\(layer.rawValue).imagestacklayer/Content.imageset"
    write(
        renderLayer(layer, size: CGSize(width: 1280, height: 768)),
        to: "\(large)/\(layer.rawValue).png")
}

for (folder, width) in [("Top Shelf Image", 1920), ("Top Shelf Image Wide", 2320)] {
    for scale in [1, 2] {
        let size = CGSize(width: width * scale, height: 720 * scale)
        let suffix = scale == 1 ? "" : "@2x"
        write(
            renderTopShelf(size: size, scale: CGFloat(scale)),
            to: "\(brand)/\(folder).imageset/TopShelf\(suffix).png")
    }
}
