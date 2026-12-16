import AppKit
import JumpmasterCore
import SwiftUI

/// Jumpmaster design tokens. Every colour, font,
/// radius, spring and timing used by the overlay and the app comes from here.
/// The one style for failure and error text: the danger red, and nothing
/// else. Every error string is drawn through `.errorStyle()` (or `ErrorText`);
/// tests/test_error_style.py fails if one is drawn another way.
public enum ErrorStyle {
    public static let lightHex = Brand.danger
    public static let darkHex = Brand.dangerOnDark
    public static var color: Color { Theme.Palette.cutaway }
}

public extension View {
    /// Failure and error text. `on: false` leaves the view as it was, for a
    /// line that is an error only in some states.
    @ViewBuilder func errorStyle(_ on: Bool = true) -> some View {
        if on { foregroundStyle(ErrorStyle.color) } else { self }
    }
}

/// A line of failure text, in the error style.
public struct ErrorText: View {
    let text: String
    let font: Font
    public init(_ text: String, font: Font = Theme.Typography.callout) {
        self.text = text
        self.font = font
    }
    public var body: some View {
        Text(text).font(font).errorStyle().fixedSize(horizontal: false, vertical: true)
    }
}

public enum Theme {
    /// Light/dark colour from two hex values (alpha optional).
    static func dynamic(_ light: UInt32, _ dark: UInt32, la: CGFloat = 1, da: CGFloat = 1) -> Color {
        Color(nsColor: NSColor(name: nil) { app in
            let isDark = app.bestMatch(from: [.darkAqua, .vibrantDark, .accessibilityHighContrastDarkAqua]) != nil
            return isDark ? NSColor(hex: dark, alpha: da) : NSColor(hex: light, alpha: la)
        })
    }

    public enum Palette {
        public static let canopy = dynamic(Brand.primary, Brand.lightBlue)
        /// Text and icons on a canopy, hold or cutaway fill: white on light, ink on dark.
        public static let onCanopy = dynamic(Brand.white, Brand.ink)
        public static let canopySoft = dynamic(Brand.primary, Brand.lightBlue, la: 0.12, da: 0.16)
        public static let sky = dynamic(Brand.blue, Brand.lightBlue)
        public static let hold = dynamic(Brand.sage, Brand.sageOnDark)
        /// Sage as small text: ink at 12% over it on light, so it passes AA on the light background too.
        public static let holdText = dynamic(Brand.mix(Brand.sage, Brand.ink, 0.12), Brand.sageOnDark)
        /// Errors and failed states. Nothing else uses it.
        public static let cutaway = dynamic(Brand.danger, Brand.dangerOnDark)
        /// The confirmation pause before a send, delete, payment or credential step: the same red.
        public static let confirm = cutaway
        public static let landed = dynamic(Brand.primary, Brand.lightBlue)
        public static let ink = dynamic(Brand.ink, Brand.paper)
        public static let ink2 = dynamic(Brand.ink, Brand.paper, la: 0.78, da: 0.8)
        public static let ink3 = dynamic(Brand.ink, Brand.paper, la: 0.66, da: 0.66)
        public static let hairline = dynamic(Brand.ink, Brand.paper, la: 0.10, da: 0.10)
        public static let hairlineStrong = dynamic(Brand.ink, Brand.paper, la: 0.18, da: 0.18)
        public static let surface = dynamic(Brand.white, Brand.ink)
        /// Window background: the light background on light, ink on dark.
        public static let window = dynamic(Brand.paper, Brand.ink)
        public static let surfaceSunken = dynamic(Brand.paper, Brand.lightBlue, da: 0.08)
        public static let materialTint = dynamic(Brand.white, Brand.ink, la: 0.72, da: 0.78)
        /// Shadows and dark scrims: ink, used at a low opacity.
        public static let shade = Color(nsColor: NSColor(hex: Brand.ink))
        /// The backdrop behind demo and onboarding art.
        public static let backdrop = dynamic(Brand.primary, Brand.mix(Brand.ink, Brand.lightBlue, 0.14))
    }

    /// One flat fill for the Drop per state.
    public static func fill(for s: BuddyState) -> Color {
        switch s {
        case .waiting: return Palette.confirm
        case .paused: return Palette.hold
        case .error: return Palette.cutaway
        default: return Palette.canopy
        }
    }

    public enum Typography {
        public static let display = Font.system(size: 26, weight: .semibold)
        public static let title = Font.system(size: 15, weight: .semibold)
        public static let headline = Font.system(size: 13, weight: .semibold)
        public static let body = Font.system(size: 13)
        public static let bubble = Font.system(size: 13.5, weight: .medium)
        public static let label = Font.system(size: 12, weight: .semibold)
        public static let callout = Font.system(size: 12)
        public static let caption = Font.system(size: 11, weight: .medium)
        public static let mono = Font.system(size: 11, design: .monospaced)
        public static let monoStrong = Font.system(size: 11, weight: .semibold, design: .monospaced)
    }

    public enum Radius {
        public static let bubble: CGFloat = 14, popover: CGFloat = 14, window: CGFloat = 12, card: CGFloat = 10
        public static let field: CGFloat = 8, button: CGFloat = 7, segment: CGFloat = 7, keycap: CGFloat = 8
    }

    public enum Space {
        public static let s4: CGFloat = 4, s6: CGFloat = 6, s8: CGFloat = 8, s12: CGFloat = 12
        public static let s16: CGFloat = 16, s20: CGFloat = 20, s24: CGFloat = 24, s32: CGFloat = 32
        public static let popoverPadding: CGFloat = 14
    }

    public enum Motion {
        public static var reduce: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
        static func spring(_ r: Double, _ d: Double) -> Animation {
            reduce ? .easeOut(duration: 0.2) : .spring(response: r, dampingFraction: d)
        }
        public static var snappy: Animation { spring(0.28, 0.82) }
        public static var buddy: Animation { spring(0.42, 0.72) }
        public static var soft: Animation { spring(0.55, 0.90) }
        public static var pop: Animation { spring(0.32, 0.60) }
    }

    public enum Duration {
        public static let micro = 0.12, fast = 0.18, base = 0.24, slow = 0.40
    }

    public enum Buddy {
        public static let size: CGFloat = 28
        public static let tip = CGPoint(x: 3, y: 3)
        public static let tipToCenter = CGSize(width: 13, height: 13)
        public static let restOffset = CGSize(width: 24, height: 20)
        public static let breathPeriod: Double = 3.6
        public static func flightDuration(_ d: CGFloat) -> Double { min(max(Double(d) / 900, 0.55), 1.2) / speed.factor }

        /// How fast the companion glides to a target (Settings > Drawings).
        /// One setting for the flight and for posted pointer movement.
        public typealias Speed = PointerPace
        public static var speed: Speed {
            get { PointerPace.current }
            set { PointerPace.current = newValue }
        }
        public static func arcLift(_ d: CGFloat) -> CGFloat { min(d * 0.22, 110) }
        public static let trailSamples = 12
        public static let trailStep: Double = 0.022
        public static let maxTilt: Double = 40
        public static let pillGap: CGFloat = 22
    }

    public enum Accessibility {
        public static var increaseContrast: Bool { NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast }
        public static var reduceTransparency: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency }
    }
}

/// What the Drop shows. One mapping from protocol labels, in one place.
public enum BuddyState: String, CaseIterable, Sendable {
    case idle, listening, thinking, working, waiting, paused, error, done

    public init(label: String) {
        switch label {
        case "Listening": self = .listening
        case "Thinking": self = .thinking
        case "Working": self = .working
        case "Paused": self = .paused
        case "Waiting for you": self = .waiting
        default: self = .idle
        }
    }

    public var word: String {
        switch self {
        case .idle: return ""
        case .listening: return "Listening"
        case .thinking: return "Thinking"
        case .working: return "Working"
        case .waiting: return "Waiting for you"
        case .paused: return "Paused"
        case .error: return "Error"
        case .done: return "Done"
        }
    }

    public var dot: Color {
        switch self {
        case .waiting: return Theme.Palette.confirm
        case .paused: return Theme.Palette.hold
        case .error: return Theme.Palette.cutaway
        case .done: return Theme.Palette.landed
        default: return Theme.Palette.canopy
        }
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

extension Theme {
    /// Colours of what Jumpmaster writes on screen: the user's pair when one
    /// is set (Settings > Overlay colours), else the default look.
    public enum Overlay {
        public static var ink: Color { OverlayColors.current.map { Color(nsColor: NSColor(hex: $0.text)) } ?? Palette.ink }
        public static var ink2: Color { OverlayColors.current.map { Color(nsColor: NSColor(hex: $0.text)).opacity(0.8) } ?? Palette.ink2 }
        public static var sunken: Color { OverlayColors.current.map { Color(nsColor: NSColor(hex: $0.text)).opacity(0.12) } ?? Palette.surfaceSunken }
        public static var background: Color? { OverlayColors.current.map { Color(nsColor: NSColor(hex: $0.background)) } }
    }
}

/// Material that honours Reduce Transparency and Increase Contrast, and the
/// user's overlay background when one is set (then it is solid, so the text
/// contrast that was checked is the contrast on screen).
public struct FloatingSurface<S: Shape>: ViewModifier {
    let shape: S
    let material: Material
    public func body(content: Content) -> some View {
        let solid = Theme.Accessibility.reduceTransparency || Theme.Accessibility.increaseContrast
            || ProcessInfo.processInfo.environment["JUMPMASTER_SOLID"] == "1"
        content
            .background {
                if let custom = Theme.Overlay.background {
                    shape.fill(custom)
                } else if solid {
                    shape.fill(Theme.Palette.surface)
                } else {
                    shape.fill(material).overlay(shape.fill(Theme.Palette.materialTint))
                }
            }
            .overlay(shape.stroke(Theme.Accessibility.increaseContrast ? Theme.Palette.ink.opacity(0.35) : Theme.Palette.hairline,
                                  lineWidth: Theme.Accessibility.increaseContrast ? 1 : 0.5))
            .shadow(color: Theme.Palette.shade.opacity(0.16), radius: 9, y: 6)
            .shadow(color: Theme.Palette.shade.opacity(0.10), radius: 1, y: 1)
    }
}

extension View {
    public func floatingSurface<S: Shape>(_ shape: S, material: Material = .ultraThinMaterial) -> some View {
        modifier(FloatingSurface(shape: shape, material: material))
    }
}
