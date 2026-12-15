import Foundation

/// The Jumpmaster palette. These are the only colours the app draws, apart
/// from white and these same colours at a lower opacity (`mix` is that
/// opacity worked out over a known background, for places that need a solid).
public enum Brand {
    /// Dark-mode background; main text on light.
    public static let ink: UInt32 = 0x172630
    /// Buttons, links and the brand colour on light backgrounds (white text on it).
    public static let primary: UInt32 = 0x31708E
    /// Fills, borders, icons and large text. Never normal-size text on light.
    public static let blue: UInt32 = 0x5085A5
    /// Secondary accent on light.
    public static let sage: UInt32 = 0x687864
    /// Secondary accent on dark.
    public static let sageOnDark: UInt32 = 0xA9B8A5
    /// Dark mode only: buttons (ink text on it) and links.
    public static let lightBlue: UInt32 = 0x8FC1E3
    /// Page background on light; text on dark.
    public static let paper: UInt32 = 0xF7F9FB
    public static let white: UInt32 = 0xFFFFFF
    /// Danger: errors, failed states and the confirmation pause only (white text on it).
    public static let danger: UInt32 = 0xB42318
    /// Danger on dark (ink text on it).
    public static let dangerOnDark: UInt32 = 0xF97066

    /// `top` at `alpha` over `base`, as one solid colour.
    public static func mix(_ base: UInt32, _ top: UInt32, _ alpha: Double) -> UInt32 {
        func ch(_ shift: UInt32) -> UInt32 {
            let b = Double((base >> shift) & 0xFF), t = Double((top >> shift) & 0xFF)
            return UInt32((b + (t - b) * alpha).rounded()) & 0xFF
        }
        return ch(16) << 16 | ch(8) << 8 | ch(0)
    }
}
