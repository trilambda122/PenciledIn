import SwiftUI

// The hand-drawn shapes. Each is built from fixed, slightly irregular points.
// Nothing here is random, so a shape is identical on every frame and never
// shimmers.

/// Which of the two strokes of a twice-drawn line this is. The second pass
/// uses different offsets, so the two strokes do not sit on top of each other.
nonisolated enum PencilPass: Sendable {
    case first
    case second
}

/// A rectangle drawn freehand: corners slightly off, edges slightly bowed, and
/// the line overshooting where it closes.
nonisolated struct SketchedRectangle: Shape {
    var pass: PencilPass = .first

    func path(in rect: CGRect) -> Path {
        // Corner offsets in points, clockwise from the top left.
        let cornerOffsets: [CGSize]
        // How far each edge bows at its middle: top, right, bottom, left.
        let bows: [CGFloat]
        // Where the stroke starts and ends, relative to the top-left corner.
        let lead: CGSize
        let tail: CGSize
        switch pass {
        case .first:
            cornerOffsets = [
                CGSize(width: -1, height: 2), CGSize(width: 2, height: -2),
                CGSize(width: 1, height: 3), CGSize(width: -2, height: 1),
            ]
            bows = [-2.5, 2, 2.5, -2]
            lead = CGSize(width: -7, height: 1)
            tail = CGSize(width: 1, height: -8)
        case .second:
            cornerOffsets = [
                CGSize(width: 3, height: -2), CGSize(width: -2, height: 2),
                CGSize(width: -3, height: -2), CGSize(width: 2, height: -3),
            ]
            bows = [2, -2.5, -1.5, 3]
            lead = CGSize(width: 2, height: 6)
            tail = CGSize(width: 9, height: -1)
        }

        func corner(_ x: CGFloat, _ y: CGFloat, _ index: Int) -> CGPoint {
            CGPoint(x: x + cornerOffsets[index].width, y: y + cornerOffsets[index].height)
        }
        let topLeft = corner(rect.minX, rect.minY, 0)
        let topRight = corner(rect.maxX, rect.minY, 1)
        let bottomRight = corner(rect.maxX, rect.maxY, 2)
        let bottomLeft = corner(rect.minX, rect.maxY, 3)

        var path = Path()
        path.move(to: CGPoint(x: topLeft.x + lead.width, y: topLeft.y + lead.height))
        path.addLine(to: topLeft)
        path.addQuadCurve(
            to: topRight, control: CGPoint(x: rect.midX, y: rect.minY + bows[0]))
        path.addQuadCurve(
            to: bottomRight, control: CGPoint(x: rect.maxX + bows[1], y: rect.midY))
        path.addQuadCurve(
            to: bottomLeft, control: CGPoint(x: rect.midX, y: rect.maxY + bows[2]))
        path.addQuadCurve(
            to: topLeft, control: CGPoint(x: rect.minX + bows[3], y: rect.midY))
        path.addLine(to: CGPoint(x: topLeft.x + tail.width, y: topLeft.y + tail.height))
        return path
    }
}

/// A single slightly wavy stroke, for under a heading.
nonisolated struct PencilUnderline: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.70))
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.35),
            control1: CGPoint(x: rect.minX + rect.width * 0.30, y: rect.minY),
            control2: CGPoint(x: rect.minX + rect.width * 0.68, y: rect.maxY)
        )
        return path
    }
}

/// An oval drawn freehand around something, slightly overshooting where it
/// closes. It circles the selected filter.
nonisolated struct HandDrawnCircle: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let steps = 72
        // Start near the top, a little left of center, go clockwise, and run
        // past the start by about a tenth of a turn.
        let start = -CGFloat.pi * 0.62
        let sweep = CGFloat.pi * 2.22

        var path = Path()
        for step in 0...steps {
            let progress = CGFloat(step) / CGFloat(steps)
            let angle = start + sweep * progress
            // A gentle wobble, and the line drifts outward as it goes, so the
            // end passes outside the start instead of meeting it.
            let wobble = 1 + 0.035 * sin(angle * 2 + 0.6)
            let drift = 0.90 + 0.14 * progress
            let point = CGPoint(
                x: center.x + cos(angle) * rect.width / 2 * wobble * drift,
                y: center.y + sin(angle) * rect.height / 2 * wobble * drift
            )
            if step == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        return path
    }
}

/// A check mark drawn freehand.
nonisolated struct PenciledCheckShape: Shape {
    var pass: PencilPass = .first

    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y)
        }
        var path = Path()
        switch pass {
        case .first:
            path.move(to: point(0.04, 0.56))
            path.addQuadCurve(to: point(0.36, 0.92), control: point(0.22, 0.66))
            path.addQuadCurve(to: point(0.97, 0.05), control: point(0.60, 0.42))
        case .second:
            path.move(to: point(0.09, 0.50))
            path.addQuadCurve(to: point(0.38, 0.86), control: point(0.20, 0.72))
            path.addQuadCurve(to: point(0.92, 0.10), control: point(0.66, 0.50))
        }
        return path
    }
}

/// A vertical dashed line: the perforation down the edge of a ticket stub.
nonisolated struct Perforation: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return path
    }
}
