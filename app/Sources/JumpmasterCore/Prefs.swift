import Foundation

/// How fast the pointer moves: the companion's flight, and the pointer
/// movement Jumpmaster posts (drag strokes, and the pause between arriving
/// and clicking). Settings > Pointer speed, or "move slower" / "speed up".
/// It paces movement only: what the safety gate confirms, and how long a
/// confirmation waits, do not depend on it.
public enum PointerPace: String, CaseIterable, Codable, Sendable {
    case slow, normal, fast

    public var factor: Double { self == .slow ? 0.65 : self == .fast ? 1.6 : 1 }

    /// The speed every plan and flight uses now.
    nonisolated(unsafe) public static var current: PointerPace = .normal

    /// A wait of `base` ms at this speed (never 0: the app must see the stroke).
    public func ms(_ base: Int) -> Int { max(1, Int((Double(base) / factor).rounded())) }

    /// Slow lets you see where the pointer is before the button goes down.
    public var settleBeforeClickMs: Int { self == .slow ? 140 : 0 }

    public var label: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    /// `slow | normal | fast | slower | faster` (the `prefs.set` words) from here.
    /// nil = not a speed word.
    public func applying(_ word: String) -> PointerPace? {
        let all = Self.allCases
        let i = all.firstIndex(of: self)!
        switch word {
        case "slower": return all[max(i - 1, 0)]
        case "faster": return all[min(i + 1, all.count - 1)]
        default: return PointerPace(rawValue: word)
        }
    }
}

/// The colours of what Jumpmaster writes on screen (speech bubble, notes,
/// answers): Settings > Overlay colours, or "make the overlay text white on
/// dark blue". nil everywhere = the default look, which follows light/dark.
/// A pair is only ever stored when it is readable (WCAG AA, 4.5:1).
public struct OverlayColors: Equatable, Codable, Sendable {
    public var text: UInt32
    public var background: UInt32

    public init(text: UInt32, background: UInt32) {
        self.text = text & 0xFFFFFF
        self.background = background & 0xFFFFFF
    }

    public static let minContrast = 4.5
    public static let night: UInt32 = 0x0B1B2B
    public static let paper: UInt32 = 0xFFFFFF

    /// The custom pair in use; nil = default look. Set by the app from its saved setting.
    nonisolated(unsafe) public static var current: OverlayColors?

    public static func luminance(_ hex: UInt32) -> Double {
        func ch(_ v: UInt32) -> Double {
            let c = Double(v) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * ch((hex >> 16) & 0xFF) + 0.7152 * ch((hex >> 8) & 0xFF) + 0.0722 * ch(hex & 0xFF)
    }

    public static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    public var contrast: Double { Self.contrast(text, background) }
    public var readable: Bool { contrast >= Self.minContrast }

    /// "#RRGGBB" (or "RRGGBB") -> value.
    public static func parse(_ s: String) -> UInt32? {
        let t = s.hasPrefix("#") ? String(s.dropFirst()) : s
        guard t.count == 6, t.allSatisfy(\.isHexDigit) else { return nil }
        return UInt32(t, radix: 16)
    }

    public static func hex(_ v: UInt32) -> String { String(format: "#%06X", v & 0xFFFFFF) }

    /// A colour that is readable against `hex`: night or white, whichever
    /// reads better; for the few mid-tones where neither reaches 4.5:1,
    /// black (black or white always does: the worse of the two is 4.58:1).
    public static func partner(for hex: UInt32) -> UInt32 {
        let best = contrast(hex, night) >= contrast(hex, paper) ? night : paper
        return contrast(hex, best) >= minContrast ? best : 0x000000
    }

    public enum Outcome: Equatable, Sendable {
        /// Use this pair. `adjusted`: the half the user did not name was changed to keep it readable.
        case set(OverlayColors, adjusted: Bool)
        /// Both halves were named and they are not readable together: nothing changes.
        case refused(String)
    }

    /// What a request for `text` and/or `background` becomes, starting from
    /// `current` (nil = default look). One half named: the other is kept if
    /// the pair stays readable, else it becomes night or white. Both named
    /// and unreadable: refused, with the measured ratio.
    public static func resolve(text: UInt32?, background: UInt32?, current: OverlayColors?) -> Outcome? {
        switch (text, background) {
        case (nil, nil):
            return nil
        case let (t?, b?):
            let pair = OverlayColors(text: t, background: b)
            guard pair.readable else {
                return .refused(String(format: "%@ text on %@ would be hard to read (contrast %.1f:1, it needs %.1f:1). "
                        + "The overlay colours were not changed.", hex(t), hex(b), pair.contrast, minContrast))
            }
            return .set(pair, adjusted: false)
        case let (t?, nil):
            if let c = current, contrast(t, c.background) >= minContrast {
                return .set(OverlayColors(text: t, background: c.background), adjusted: false)
            }
            return .set(OverlayColors(text: t, background: partner(for: t)), adjusted: current != nil)
        case let (nil, b?):
            if let c = current, contrast(c.text, b) >= minContrast {
                return .set(OverlayColors(text: c.text, background: b), adjusted: false)
            }
            return .set(OverlayColors(text: partner(for: b), background: b), adjusted: current != nil)
        }
    }

    /// The saved form ("#RRGGBB/#RRGGBB"); an unreadable or damaged value loads as nil.
    public var stored: String { "\(Self.hex(text))/\(Self.hex(background))" }
    public init?(stored: String) {
        let parts = stored.split(separator: "/").map(String.init)
        guard parts.count == 2, let t = Self.parse(parts[0]), let b = Self.parse(parts[1]) else { return nil }
        self.init(text: t, background: b)
        guard readable else { return nil }
    }
}

/// A `prefs.set` request applied to the current settings: the new values and
/// the sentence the overlay shows. Pure, so the app and the tests agree.
public enum PrefsRequest {
    public struct Result: Equatable, Sendable {
        public var pace: PointerPace
        public var colors: OverlayColors?
        public var message: String
    }

    public static func apply(_ p: PrefsSet, pace: PointerPace, colors: OverlayColors?) -> Result {
        var out = Result(pace: pace, colors: colors, message: "")
        var said: [String] = []
        if let word = p.pointer_speed, let next = pace.applying(word) {
            out.pace = next
            if next == pace, word == "slower" || word == "faster" {
                said.append("Pointer speed is already \(next.label), the \(word == "slower" ? "slowest" : "fastest") setting.")
            } else {
                said.append("Pointer speed: \(next.label).")
            }
        }
        if p.overlay_reset == true {
            out.colors = nil
            said.append("Overlay colours are back to the default.")
        } else {
            let text = p.overlay_text.flatMap(OverlayColors.parse), background = p.overlay_background.flatMap(OverlayColors.parse)
            switch OverlayColors.resolve(text: text, background: background, current: colors) {
            case .set(let pair, let adjusted)?:
                out.colors = pair
                var line = "Overlay colours: \(OverlayColors.hex(pair.text)) text on \(OverlayColors.hex(pair.background))."
                if adjusted { line += " The other colour was changed to keep it readable." }
                said.append(line)
            case .refused(let why)?:
                said.append(why)
            case nil:
                break
            }
        }
        out.message = said.joined(separator: " ")
        return out
    }
}

/// Settings > Models > Speed: two presets per provider. "Fastest" is the
/// lightest model the code knows for the provider; "Default" is a stronger
/// one where the code knows one. They are NOT benchmarked (tested_models.json
/// is empty), and Settings says so. The same table is in
/// src/jumpmaster/speed_presets.json; a test keeps the two equal.
public enum SpeedPreset: String, CaseIterable, Sendable {
    case standard = "default", fastest

    public var title: String { self == .standard ? "Default" : "Fastest" }

    /// vendor -> (default planner, fastest planner). A vendor that is not
    /// listed has no preset: its model is whatever its server serves.
    public static let planners: [String: (standard: String, fastest: String)] = [
        "openai": ("gpt-6.1-terra", "gpt-6-luna"),
        "gemini": ("gemini-3.8-flash", "gemini-3.1-flash-lite"),
        "openrouter": ("google/gemini-3.1-flash-lite", "google/gemini-3.1-flash-lite"),
        "anthropic": ("claude-haiku-5-5", "claude-haiku-5-5"),
        "deepseek": ("deepseek-flash", "deepseek-flash"),
        "ollama": ("qwen2.5vl:7b", "qwen2.5vl:7b"),
    ]
    /// The safety checker both presets use (the brain's default; without an
    /// OpenAI key it falls back to the offline checker).
    public static let decider = "openai:gpt-6-luna"
    public static let benchmarked = false

    public func planner(vendor: String) -> String? {
        Self.planners[vendor].map { self == .standard ? $0.standard : $0.fastest }
    }

    /// Which preset a model is, for the picker; nil = a model typed by hand.
    /// When both presets name the same model it reads as Default.
    public static func current(vendor: String, model: String) -> SpeedPreset? {
        guard let p = planners[vendor] else { return nil }
        let m = model.trimmingCharacters(in: .whitespacesAndNewlines)
        if m == p.standard { return .standard }
        return m == p.fastest ? .fastest : nil
    }

    public static func distinct(vendor: String) -> Bool { planners[vendor].map { $0.standard != $0.fastest } ?? false }

    /// The line under the picker: which models each preset uses.
    public static func summary(vendor: String) -> String {
        guard let p = planners[vendor] else {
            return "No presets for this provider: it uses the model you type. Safety checker: \(decider), or the offline checker without an OpenAI key."
        }
        let models = p.standard == p.fastest
            ? "Default and Fastest both plan with \(p.standard): no second model is known for this provider yet."
            : "Default plans with \(p.standard). Fastest plans with \(p.fastest)."
        return models + " Safety checker for both: \(decider), or the offline checker without an OpenAI key. Not benchmarked yet."
    }
}
