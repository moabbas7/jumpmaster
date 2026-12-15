#!/usr/bin/env swift
// Generate Jumpmaster's icons from the brand mark: a cursor arrow hanging
// under a small open parachute canopy (same geometry as
// Sources/JumpmasterClient/UI/Logo.swift, on a 28-unit grid).
//
//   swift app/scripts/make_icon.swift [output.icns]        the macOS app icon
//   swift app/scripts/make_icon.swift --png SIZE out.png    the app icon as one PNG
//   swift app/scripts/make_icon.swift --mark SIZE out.png [light|dark]
//                                                           the bare mark, transparent
//   swift app/scripts/make_icon.swift --wordmark out.png [light|dark]
//                                                           mark + "Jumpmaster", transparent
//   swift app/scripts/make_icon.swift --card out.png        1200x630 social card
import AppKit
import CoreGraphics
import Foundation

// The Jumpmaster palette. Nothing else is drawn, except these at a lower opacity.
let ink: UInt32 = 0x172630, primary: UInt32 = 0x31708E, sage: UInt32 = 0x687864
let sageOnDark: UInt32 = 0xA9B8A5, lightBlue: UInt32 = 0x8FC1E3, paper: UInt32 = 0xF7F9FB

func color(_ hex: UInt32, alpha: CGFloat = 1.0) -> CGColor {
    CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [
        CGFloat((hex >> 16) & 0xFF) / 255.0, CGFloat((hex >> 8) & 0xFF) / 255.0, CGFloat(hex & 0xFF) / 255.0, alpha,
    ])!
}

// ---- the mark (keep in step with Logo.swift)
let grid: CGFloat = 28
let tip = CGPoint(x: 11.5, y: 15.5)
let hem = [CGPoint(x: 2.5, y: 11.5), CGPoint(x: 10.2, y: 12.6), CGPoint(x: 17.8, y: 12.6), CGPoint(x: 25.5, y: 11.5)]
let arrowPts = [
    CGPoint(x: 11.5, y: 15.5), CGPoint(x: 20.6, y: 22.4), CGPoint(x: 16.4, y: 22.9), CGPoint(x: 18.7, y: 26.6),
    CGPoint(x: 16.6, y: 27.6), CGPoint(x: 14.4, y: 23.9), CGPoint(x: 11.5, y: 26.8),
]
func map(_ p: CGPoint, _ r: CGRect) -> CGPoint { CGPoint(x: r.minX + p.x * r.width / grid, y: r.minY + p.y * r.height / grid) }
func canopy(in r: CGRect) -> CGPath {
    let p = CGMutablePath()
    p.move(to: map(hem[0], r))
    p.addCurve(to: map(CGPoint(x: 14, y: 2.2), r), control1: map(CGPoint(x: 2.9, y: 6.2), r), control2: map(CGPoint(x: 7.6, y: 2.2), r))
    p.addCurve(to: map(hem[3], r), control1: map(CGPoint(x: 20.4, y: 2.2), r), control2: map(CGPoint(x: 25.1, y: 6.2), r))
    for i in stride(from: 2, through: 0, by: -1) {
        let a = hem[i + 1], b = hem[i]
        p.addQuadCurve(to: map(b, r), control: map(CGPoint(x: (a.x + b.x) / 2, y: min(a.y, b.y) - 2.6), r))
    }
    p.closeSubpath()
    return p
}
func lines(in r: CGRect) -> CGPath {
    let p = CGMutablePath()
    for h in hem { p.move(to: map(h, r)); p.addLine(to: map(tip, r)) }
    return p
}
func arrow(in r: CGRect) -> CGPath {
    let p = CGMutablePath()
    p.addLines(between: arrowPts.map { map($0, r) })
    p.closeSubpath()
    return p
}

/// The mark in flat colour. `body`: the canopy and the arrow; `line`: the
/// suspension lines; `gore`: the panel seams on the canopy (large sizes only).
func drawMark(_ ctx: CGContext, in r: CGRect, body: UInt32, line: UInt32, gore: UInt32) {
    ctx.saveGState()
    ctx.setStrokeColor(color(line))
    ctx.setLineWidth(max(0.6, r.width / grid * 0.9))
    ctx.setLineCap(.round)
    ctx.addPath(lines(in: r))
    ctx.strokePath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(canopy(in: r))
    ctx.setFillColor(color(body))
    ctx.fillPath()
    if r.width >= 96 {
        ctx.addPath(canopy(in: r))
        ctx.clip()
        ctx.setStrokeColor(color(gore, alpha: 0.45))
        ctx.setLineWidth(r.width / grid * 0.35)
        for h in [hem[1], hem[2]] {
            ctx.move(to: map(h, r))
            ctx.addQuadCurve(to: map(CGPoint(x: 14, y: 2.2), r), control: map(CGPoint(x: h.x < 14 ? 9.4 : 18.6, y: 5.5), r))
        }
        ctx.strokePath()
    }
    ctx.restoreGState()
    ctx.addPath(arrow(in: r))
    ctx.setFillColor(color(body))
    ctx.fillPath()
}

/// Light: primary with sage lines on the light background. Dark: light blue on ink.
func drawMark(_ ctx: CGContext, in r: CGRect, dark: Bool) {
    drawMark(ctx, in: r, body: dark ? lightBlue : primary, line: dark ? sageOnDark : sage, gore: dark ? ink : paper)
}

func bitmap(_ w: Int, _ h: Int, _ draw: (CGContext, CGSize) -> Void) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: w, height: h)
    NSGraphicsContext.saveGraphicsState()
    let nsctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsctx
    let ctx = nsctx.cgContext
    // Top-left origin, like SwiftUI.
    ctx.translateBy(x: 0, y: CGFloat(h))
    ctx.scaleBy(x: 1, y: -1)
    draw(ctx, CGSize(width: w, height: h))
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func drawIcon(size px: Int) -> NSBitmapImageRep {
    bitmap(px, px) { ctx, size in
        let s = size.width
        // Standard macOS icon inset and corner.
        let inset = s * (100.0 / 1024.0)
        let box = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
        let radius = box.width * 0.225
        let squircle = CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.018), blur: s * 0.032, color: color(ink, alpha: 0.32))
        ctx.addPath(squircle)
        ctx.setFillColor(color(paper))
        ctx.fillPath()
        ctx.restoreGState()
        let m = box.insetBy(dx: box.width * 0.17, dy: box.height * 0.17).offsetBy(dx: 0, dy: -box.height * 0.01)
        drawMark(ctx, in: m, dark: false)
        // A hairline rim so the icon holds its edge on light wallpapers.
        ctx.addPath(squircle)
        ctx.setStrokeColor(color(ink, alpha: 0.14))
        ctx.setLineWidth(max(1, s / 512))
        ctx.strokePath()
    }
}

func text(_ s: String, size: CGFloat, weight: NSFont.Weight, hex: UInt32, at p: CGPoint, ctx: CGContext, kern: CGFloat = 0) {
    // AppKit text draws bottom-up: flip back for the run.
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: NSColor(cgColor: color(hex))!, .kern: kern,
    ]
    let str = NSAttributedString(string: s, attributes: attrs)
    let b = str.size()
    ctx.saveGState()
    ctx.translateBy(x: p.x, y: p.y + b.height)
    ctx.scaleBy(x: 1, y: -1)
    str.draw(at: .zero)
    ctx.restoreGState()
}

func save(_ rep: NSBitmapImageRep, _ path: String) {
    guard let data = rep.representation(using: .png, properties: [:]) else { fputs("png failed\n", stderr); exit(1) }
    do { try data.write(to: URL(fileURLWithPath: path)) } catch { fputs("\(error)\n", stderr); exit(1) }
    print("wrote \(path)")
}

let args = Array(CommandLine.arguments.dropFirst())
if args.first == "--png", args.count >= 3, let n = Int(args[1]) {
    save(drawIcon(size: n), args[2])
} else if args.first == "--mark", args.count >= 3, let n = Int(args[1]) {
    let dark = args.count > 3 && args[3] == "dark"
    save(bitmap(n, n) { ctx, s in
        drawMark(ctx, in: CGRect(origin: .zero, size: s), dark: dark)
    }, args[2])
} else if args.first == "--wordmark", args.count >= 2 {
    let dark = args.count > 2 && args[2] == "dark"
    save(bitmap(960, 240) { ctx, _ in
        drawMark(ctx, in: CGRect(x: 24, y: 24, width: 192, height: 192), dark: dark)
        text("Jumpmaster", size: 112, weight: .bold, hex: dark ? paper : ink, at: CGPoint(x: 248, y: 50), ctx: ctx, kern: -3)
    }, args[1])
} else if args.first == "--card", args.count >= 2 {
    save(bitmap(1200, 630) { ctx, s in
        ctx.setFillColor(color(ink))
        ctx.fill(CGRect(origin: .zero, size: s))
        drawMark(ctx, in: CGRect(x: 790, y: 130, width: 340, height: 340), dark: true)
        text("Jumpmaster", size: 92, weight: .bold, hex: paper, at: CGPoint(x: 72, y: 120), ctx: ctx, kern: -2.5)
        text("The best open-source alternative", size: 40, weight: .semibold, hex: lightBlue, at: CGPoint(x: 76, y: 240), ctx: ctx, kern: -0.5)
        text("to OpenAI Skydive.", size: 40, weight: .semibold, hex: lightBlue, at: CGPoint(x: 76, y: 290), ctx: ctx, kern: -0.5)
        text("Just talk, and it does it.", size: 40, weight: .semibold, hex: lightBlue, at: CGPoint(x: 76, y: 340), ctx: ctx, kern: -0.5)
        text("Talk to your Mac. It clicks, types and scrolls,", size: 30, weight: .regular, hex: paper, at: CGPoint(x: 76, y: 420), ctx: ctx)
        text("with any model you choose.", size: 30, weight: .regular, hex: paper, at: CGPoint(x: 76, y: 464), ctx: ctx)
        text("MIT  ·  macOS 14+  ·  github.com/moabbas7/jumpmaster", size: 24, weight: .medium, hex: sageOnDark, at: CGPoint(x: 76, y: 530), ctx: ctx)
    }, args[1])
} else {
    let outPath = args.first ?? "app/Resources/AppIcon.icns"
    let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("jumpmaster-icon-\(UUID().uuidString).iconset")
    try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmpDir) }
    // iconutil's names: icon_<pt>x<pt>.png and the double-density one with an "at 2x" suffix.
    let entries: [(String, Int)] = [16, 32, 128, 256, 512].flatMap { pt -> [(String, Int)] in
        [("icon_\(pt)x\(pt).png", pt), ("icon_\(pt)x\(pt)" + "@" + "2x.png", pt * 2)]
    }
    for (name, px) in entries {
        guard let data = drawIcon(size: px).representation(using: .png, properties: [:]) else { exit(1) }
        try data.write(to: tmpDir.appendingPathComponent(name))
    }
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    proc.arguments = ["-c", "icns", tmpDir.path, "-o", outPath]
    try proc.run()
    proc.waitUntilExit()
    if proc.terminationStatus != 0 {
        fputs("iconutil failed with status \(proc.terminationStatus)\n", stderr)
        exit(1)
    }
    print("wrote \(outPath)")
}
