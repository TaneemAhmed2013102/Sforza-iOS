//
//  Appearance.swift
//  Sforza
//
//  The app's look: a theme (Standard, Sakura, Terminal, Space or the user's own colours), each in a light and a dark
//  contrast, with optional motion effects and switch sounds. Kept in the app's preferences.
//

import SwiftUI

/// The themes.
nonisolated enum Look: String, CaseIterable, Identifiable, Sendable {
    case standard, sakura, terminal, space, custom

    var id: String { rawValue }

    var label: String {
        switch self {
        case .standard: "Standard"
        case .sakura: "Sakura"
        case .terminal: "Terminal"
        case .space: "Space"
        case .custom: "Your colours"
        }
    }

    var summary: String {
        switch self {
        case .standard: "The painting and plain greys."
        case .sakura: "Blush pink, rose accents and cherry branches with falling petals. At night the branches glow under a soft moon."
        case .terminal: "Phosphor green on black, monospace type, scanlines and a faint glyph rain."
        case .space: "A twinkling starfield with shooting stars and nebulae; a dawn sky in light."
        case .custom: "Three colours of your own, turned into a light and a dark contrast."
        }
    }

    /// Sforza's portrait in this theme: an oni mask, a hood with sunglasses, a space helmet.
    var logo: String {
        switch self {
        case .sakura: "logo-sakura"
        case .terminal: "logo-terminal"
        case .space: "logo-space"
        case .standard, .custom: "logo-standard"
        }
    }

    /// The sound played while this theme spreads over the screen.
    var sound: String? {
        switch self {
        case .sakura: "switch-sakura"
        case .terminal: "switch-terminal"
        case .space: "switch-space"
        case .standard, .custom: nil
        }
    }

    var fontDesign: Font.Design {
        switch self {
        case .terminal: .monospaced
        case .sakura: .rounded
        default: .default
        }
    }
}

nonisolated enum ThemeMode: String, CaseIterable, Identifiable, Sendable {
    case light, dark, system

    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .light: "sun.max"
        case .dark: "moon"
        case .system: "circle.lefthalf.filled"
        }
    }

    var scheme: ColorScheme? {
        switch self {
        case .light: .light
        case .dark: .dark
        case .system: nil
        }
    }
}

/// The colours of one theme in one contrast.
nonisolated struct ThemePalette: Sendable {
    var background: Color
    var foreground: Color
    var card: Color
    var primary: Color
    var onPrimary: Color
    var muted: Color
    var mutedForeground: Color
    var accent: Color
    var border: Color
    /// The soft light behind the custom theme.
    var scene: [Color] = []

    static let fallback = ThemePalette.of(.standard, dark: false, custom: .default)
}

nonisolated struct CustomPalette: Equatable, Sendable {
    var base: String
    var primary: String
    var accent: String

    static let `default` = CustomPalette(base: "#e8eef7", primary: "#2f6fde", accent: "#f2a541")
}

extension ThemePalette {
    static func of(_ look: Look, dark: Bool, custom: CustomPalette) -> ThemePalette {
        switch (look, dark) {
        case (.standard, false):
            ThemePalette(background: .oklch(1, 0, 0), foreground: .oklch(0.145, 0, 0), card: .oklch(1, 0, 0),
                         primary: .oklch(0.205, 0, 0), onPrimary: .oklch(0.985, 0, 0), muted: .oklch(0.97, 0, 0),
                         mutedForeground: .oklch(0.556, 0, 0), accent: .oklch(0.97, 0, 0), border: .oklch(0.922, 0, 0))
        case (.standard, true):
            ThemePalette(background: .oklch(0.145, 0, 0), foreground: .oklch(0.985, 0, 0), card: .oklch(0.205, 0, 0),
                         primary: .oklch(0.922, 0, 0), onPrimary: .oklch(0.205, 0, 0), muted: .oklch(0.269, 0, 0),
                         mutedForeground: .oklch(0.708, 0, 0), accent: .oklch(0.269, 0, 0), border: .white.opacity(0.1))
        case (.sakura, false):
            ThemePalette(background: Color(hex: "#fff6f8"), foreground: Color(hex: "#4a2433"), card: .white,
                         primary: Color(hex: "#d45f7f"), onPrimary: .white, muted: Color(hex: "#f8e3e8"),
                         mutedForeground: Color(hex: "#95606f"), accent: Color(hex: "#fbd7e0"), border: Color(hex: "#f1cfd7"))
        case (.sakura, true):
            ThemePalette(background: Color(hex: "#1d1118"), foreground: Color(hex: "#fbe8ee"), card: Color(hex: "#28161f"),
                         primary: Color(hex: "#f4a6ba"), onPrimary: Color(hex: "#3a1424"), muted: Color(hex: "#33202b"),
                         mutedForeground: Color(hex: "#c99aaa"), accent: Color(hex: "#452636"), border: Color(hex: "#ffbed2").opacity(0.14))
        case (.terminal, false):
            ThemePalette(background: Color(hex: "#eef5e9"), foreground: Color(hex: "#0f3a1c"), card: Color(hex: "#f8fcf5"),
                         primary: Color(hex: "#157a36"), onPrimary: Color(hex: "#f2fff5"), muted: Color(hex: "#e3eedc"),
                         mutedForeground: Color(hex: "#4d7a59"), accent: Color(hex: "#d6ead0"), border: Color(hex: "#c4d9bd"))
        case (.terminal, true):
            ThemePalette(background: Color(hex: "#050a06"), foreground: Color(hex: "#66ff99"), card: Color(hex: "#08110a"),
                         primary: Color(hex: "#39ff7a"), onPrimary: Color(hex: "#021a08"), muted: Color(hex: "#0d1a10"),
                         mutedForeground: Color(hex: "#2fae5c"), accent: Color(hex: "#10261a"), border: Color(hex: "#39ff7a").opacity(0.22))
        case (.space, false):
            ThemePalette(background: Color(hex: "#f3f3ff"), foreground: Color(hex: "#1b1f4b"), card: .white,
                         primary: Color(hex: "#5b4bdb"), onPrimary: .white, muted: Color(hex: "#e9ebff"),
                         mutedForeground: Color(hex: "#5f6494"), accent: Color(hex: "#dfe4ff"), border: Color(hex: "#d8dcf6"))
        case (.space, true):
            ThemePalette(background: Color(hex: "#070a1c"), foreground: Color(hex: "#e7e9ff"), card: Color(hex: "#0e1330"),
                         primary: Color(hex: "#a193ff"), onPrimary: Color(hex: "#120d33"), muted: Color(hex: "#151b40"),
                         mutedForeground: Color(hex: "#9aa0d6"), accent: Color(hex: "#1d2454"), border: Color(hex: "#a0aaff").opacity(0.16))
        case (.custom, _):
            customPalette(custom, dark: dark)
        }
    }

    /// The user's three colours (page, primary, accent) turned into the theme's colours in one contrast: hues and
    /// chroma kept, lightness set for the contrast, the primary only moved as far as its text needs to stay readable.
    private static func customPalette(_ p: CustomPalette, dark: Bool) -> ThemePalette {
        let (_, bc, bh) = Color.oklch(hex: p.base)
        let (pl, pc, ph) = Color.oklch(hex: p.primary)
        let (_, ac, ah) = Color.oklch(hex: p.accent)
        let primaryL = dark ? min(max(pl, 0.7), 0.84) : min(max(pl, 0.42), 0.62)
        let onPrimary: Color = primaryL > 0.66 ? .oklch(0.2, min(pc, 0.05), ph) : .oklch(0.985, 0, 0)
        if dark {
            return ThemePalette(
                background: .oklch(0.165, min(bc, 0.03), bh), foreground: .oklch(0.96, min(bc, 0.015), bh),
                card: .oklch(0.21, min(bc, 0.032), bh), primary: .oklch(primaryL, pc, ph), onPrimary: onPrimary,
                muted: .oklch(0.27, min(bc, 0.03), bh), mutedForeground: .oklch(0.73, min(bc, 0.03), bh),
                accent: .oklch(0.31, min(ac, 0.07), ah), border: .white.opacity(0.11),
                scene: [.oklch(0.22, min(bc, 0.07), bh), .oklch(0.27, min(ac, 0.09), ah), .oklch(0.25, min(pc, 0.09), ph)]
            )
        }
        return ThemePalette(
            background: .oklch(0.975, min(bc, 0.025), bh), foreground: .oklch(0.22, min(pc, 0.04), ph),
            card: .oklch(0.995, min(bc, 0.01), bh), primary: .oklch(primaryL, pc, ph), onPrimary: onPrimary,
            muted: .oklch(0.945, min(bc, 0.03), bh), mutedForeground: .oklch(0.5, min(bc, 0.035), bh),
            accent: .oklch(0.93, min(ac, 0.07), ah), border: .oklch(0.9, min(bc, 0.03), bh),
            scene: [.oklch(0.93, min(bc, 0.07), bh), .oklch(0.9, min(ac, 0.09), ah), .oklch(0.88, min(pc, 0.09), ph)]
        )
    }
}

// MARK: - OKLCH

extension Color {
    /// A colour from OKLCH (lightness 0…1, chroma, hue in degrees), the space the web app's colours are defined in.
    nonisolated static func oklch(_ l: Double, _ c: Double, _ h: Double) -> Color {
        let a = c * cos(h * .pi / 180)
        let b = c * sin(h * .pi / 180)
        let l_ = l + 0.3963377774 * a + 0.2158037573 * b
        let m_ = l - 0.1055613458 * a - 0.0638541728 * b
        let s_ = l - 0.0894841775 * a - 1.2914855480 * b
        let (lc, mc, sc) = (l_ * l_ * l_, m_ * m_ * m_, s_ * s_ * s_)
        let r = 4.0767416621 * lc - 3.3077115913 * mc + 0.2309699292 * sc
        let g = -1.2684380046 * lc + 2.6097574011 * mc - 0.3413193965 * sc
        let bl = -0.0041960863 * lc - 0.7034186147 * mc + 1.7076147010 * sc
        let clamp = { (v: Double) in min(1, max(0, v)) }
        return Color(.sRGBLinear, red: clamp(r), green: clamp(g), blue: clamp(bl))
    }

    /// The OKLCH lightness, chroma and hue of "#rrggbb".
    nonisolated static func oklch(hex: String) -> (Double, Double, Double) {
        let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let value = UInt64(digits, radix: 16) ?? 0
        let linear = { (v: Double) in v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let r = linear(Double((value >> 16) & 0xFF) / 255)
        let g = linear(Double((value >> 8) & 0xFF) / 255)
        let b = linear(Double(value & 0xFF) / 255)
        let l = cbrt(0.4122214708 * r + 0.5363015887 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        let L = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        let A = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        let B = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        let hue = atan2(B, A) * 180 / .pi
        return (L, sqrt(A * A + B * B), hue < 0 ? hue + 360 : hue)
    }
}

// MARK: - Settings

/// The appearance the user chose. It is kept in the app's preferences and follows the Sforza account on import.
@Observable
final class AppearanceSettings {
    var mode: ThemeMode { didSet { save() } }
    var look: Look { didSet { save() } }
    var custom: CustomPalette { didSet { save() } }
    /// Moving scenery: petals, stars, glyph rain.
    var effects: Bool { didSet { save() } }
    /// A short sound while Sakura, Terminal or Space spreads over the screen.
    var sounds: Bool { didSet { save() } }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        mode = ThemeMode(rawValue: defaults.string(forKey: "appearance.mode") ?? "") ?? .system
        look = Look(rawValue: defaults.string(forKey: "appearance.look") ?? "") ?? .standard
        custom = CustomPalette(
            base: defaults.string(forKey: "appearance.base") ?? CustomPalette.default.base,
            primary: defaults.string(forKey: "appearance.primary") ?? CustomPalette.default.primary,
            accent: defaults.string(forKey: "appearance.accent") ?? CustomPalette.default.accent
        )
        effects = defaults.object(forKey: "appearance.effects") as? Bool ?? true
        sounds = defaults.object(forKey: "appearance.sounds") as? Bool ?? true
    }

    private func save() {
        defaults.set(mode.rawValue, forKey: "appearance.mode")
        defaults.set(look.rawValue, forKey: "appearance.look")
        defaults.set(custom.base, forKey: "appearance.base")
        defaults.set(custom.primary, forKey: "appearance.primary")
        defaults.set(custom.accent, forKey: "appearance.accent")
        defaults.set(effects, forKey: "appearance.effects")
        defaults.set(sounds, forKey: "appearance.sounds")
    }

    func palette(dark: Bool) -> ThemePalette {
        .of(look, dark: dark, custom: custom)
    }

    /// Takes on the appearance kept with a Sforza account.
    func adopt(_ remote: Remote.Appearance) {
        if let mode = remote.theme.flatMap(ThemeMode.init(rawValue:)) { self.mode = mode }
        if let look = remote.look.flatMap(Look.init(rawValue:)) { self.look = look }
        if let palette = remote.palette {
            custom = CustomPalette(
                base: palette.base ?? custom.base,
                primary: palette.primary ?? custom.primary,
                accent: palette.accent ?? custom.accent
            )
        }
        if let effects = remote.effects { self.effects = effects }
        if let sounds = remote.sounds { self.sounds = sounds }
    }
}

extension EnvironmentValues {
    /// The colours of the current theme and contrast.
    @Entry var theme: ThemePalette = .fallback
}
