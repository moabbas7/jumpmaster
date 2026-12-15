import AppKit
import SwiftUI

/// The Jumpmaster mark: a cursor arrow hanging under a small open parachute
/// canopy. One geometry, on a 28-unit grid, for every place the mark is
/// drawn: the brand mark in windows, the menu-bar icon, and the small disc
/// in front of every word Jumpmaster draws on screen. app/scripts/make_icon.swift
/// and docs/favicon.svg repeat the same numbers.
public enum Logo {
    public static let grid: CGFloat = 28
    /// Where the suspension lines meet: the tip of the cursor arrow.
    static let tip = CGPoint(x: 11.5, y: 15.5)
    /// The canopy's lower edge, left to right: the ends of its three scallops.
    static let hem: [CGPoint] = [CGPoint(x: 2.5, y: 11.5), CGPoint(x: 10.2, y: 12.6), CGPoint(x: 17.8, y: 12.6), CGPoint(x: 25.5, y: 11.5)]
    /// The arrow: a classic pointer, tip first, clockwise.
    static let arrow: [CGPoint] = [
        CGPoint(x: 11.5, y: 15.5), CGPoint(x: 20.6, y: 22.4), CGPoint(x: 16.4, y: 22.9), CGPoint(x: 18.7, y: 26.6),
        CGPoint(x: 16.6, y: 27.6), CGPoint(x: 14.4, y: 23.9), CGPoint(x: 11.5, y: 26.8),
    ]

    static func map(_ p: CGPoint, _ r: CGRect) -> CGPoint {
        CGPoint(x: r.minX + p.x * r.width / grid, y: r.minY + p.y * r.height / grid)
    }

    /// The canopy: a dome with a scalloped hem.
    public static func canopy(in r: CGRect) -> CGPath {
        let p = CGMutablePath()
        p.move(to: map(hem[0], r))
        // The dome, hem end to hem end, over the top at y = 2.2.
        p.addCurve(to: map(CGPoint(x: 14, y: 2.2), r), control1: map(CGPoint(x: 2.9, y: 6.2), r), control2: map(CGPoint(x: 7.6, y: 2.2), r))
        p.addCurve(to: map(hem[3], r), control1: map(CGPoint(x: 20.4, y: 2.2), r), control2: map(CGPoint(x: 25.1, y: 6.2), r))
        // Back along the hem: three shallow scallops.
        for i in stride(from: 2, through: 0, by: -1) {
            let a = hem[i + 1], b = hem[i]
            p.addQuadCurve(to: map(b, r), control: map(CGPoint(x: (a.x + b.x) / 2, y: min(a.y, b.y) - 2.6), r))
        }
        p.closeSubpath()
        return p
    }

    /// The suspension lines, from each hem point to the arrow's tip.
    public static func lines(in r: CGRect) -> CGPath {
        let p = CGMutablePath()
        for h in hem {
            p.move(to: map(h, r))
            p.addLine(to: map(tip, r))
        }
        return p
    }

    public static func arrow(in r: CGRect) -> CGPath {
        let p = CGMutablePath()
        p.addLines(between: arrow.map { map($0, r) })
        p.closeSubpath()
        return p
    }

    /// One colour, for a template image or a glyph on a disc.
    public static func draw(in r: CGRect, color: NSColor, context: CGContext) {
        context.saveGState()
        context.setFillColor(color.cgColor)
        context.setStrokeColor(color.cgColor)
        context.addPath(canopy(in: r))
        context.fillPath()
        context.addPath(arrow(in: r))
        context.fillPath()
        context.setLineWidth(max(0.6, r.width / grid * 0.9))
        context.setLineCap(.round)
        context.addPath(lines(in: r))
        context.strokePath()
        context.restoreGState()
    }
}

/// The mark in colour: sunset canopy, pale lines, and an arrow in the given ink.
public struct LogoMark: View {
    public var size: CGFloat
    public var arrow: Color
    public var lines: Color
    public init(size: CGFloat = 16, arrow: Color = Theme.Palette.ink, lines: Color = Theme.Palette.ink2) {
        self.size = size
        self.arrow = arrow
        self.lines = lines
    }
    public var body: some View {
        Canvas { c, s in
            let r = CGRect(origin: .zero, size: s)
            c.stroke(Path(Logo.lines(in: r)), with: .color(lines), style: StrokeStyle(lineWidth: max(0.6, s.width / Logo.grid * 0.9), lineCap: .round))
            c.fill(Path(Logo.canopy(in: r)), with: .linearGradient(
                .init(colors: [Theme.Palette.canopyHi, Theme.Palette.canopy, Theme.Palette.canopyDeep]),
                startPoint: CGPoint(x: r.minX, y: r.minY), endPoint: CGPoint(x: r.maxX, y: r.midY)))
            c.fill(Path(Logo.arrow(in: r)), with: .color(arrow))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
