//
//  Themed.swift
//  Sforza
//
//  Lists and forms in the theme's colours, over its scene.
//

import SwiftUI

/// A `Form` whose rows are the theme's cards, over the theme's scene.
struct ThemedForm<Content: View>: View {
    @Environment(\.theme) private var theme
    @ViewBuilder var content: Content

    var body: some View {
        Form {
            Group { content }
                .listRowBackground(theme.card.opacity(0.88))
        }
        .scrollContentBackground(.hidden)
        .background { ThemeBackdrop() }
        .modifier(KeyboardDoneBar())
    }
}

/// A `List` whose rows are the theme's cards, over the theme's scene.
struct ThemedList<Content: View>: View {
    @Environment(\.theme) private var theme
    @ViewBuilder var content: Content

    var body: some View {
        List {
            Group { content }
                .listRowBackground(theme.card.opacity(0.88))
        }
        .scrollContentBackground(.hidden)
        .background { ThemeBackdrop() }
        .modifier(KeyboardDoneBar())
    }
}

/// Puts the theme's colours, type and contrast on a part of the app (the root, and each sheet).
struct ThemeRoot: ViewModifier {
    @Environment(AppearanceSettings.self) private var appearance

    func body(content: Content) -> some View {
        content
            .modifier(ThemeColors())
            .preferredColorScheme(appearance.mode.scheme)
    }
}

private struct ThemeColors: ViewModifier {
    @Environment(AppearanceSettings.self) private var appearance
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let palette = appearance.palette(dark: scheme == .dark)
        content
            .environment(\.theme, palette)
            .tint(palette.primary)
            .foregroundStyle(palette.foreground)
            .fontDesign(appearance.look.fontDesign)
    }
}

extension View {
    func themed() -> some View { modifier(ThemeRoot()) }
}

/// Sforza's portrait in the current theme.
struct ThemeLogo: View {
    @Environment(AppearanceSettings.self) private var appearance
    var size: CGFloat = 32

    var body: some View {
        Image(appearance.look.logo)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .background(Circle().fill(.white.opacity(appearance.look == .standard || appearance.look == .custom ? 0.9 : 0)))
            .clipShape(.circle)
            .accessibilityLabel("Sforza")
    }
}

/// The appearance window: theme, contrast, the user's own colours, effects and sounds.
struct AppearanceView: View {
    @Environment(AppearanceSettings.self) private var appearance
    @Environment(\.theme) private var theme

    var body: some View {
        @Bindable var appearance = appearance
        ThemedForm {
            Section {
                Picker("Contrast", selection: Binding(get: { appearance.mode }, set: { appearance.setMode($0) })) {
                    ForEach(ThemeMode.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                }
                .pickerStyle(.segmented)
            } footer: {
                Text("Light and dark are contrasts; every theme has both.")
            }
            Section("Theme") {
                ForEach(Look.allCases) { look in
                    LookRow(look: look, selected: appearance.look == look)
                }
            }
            if appearance.look == .custom {
                Section {
                    ColorPicker("Page", selection: hexBinding($appearance.custom.base), supportsOpacity: false)
                    ColorPicker("Primary", selection: hexBinding($appearance.custom.primary), supportsOpacity: false)
                    ColorPicker("Accent", selection: hexBinding($appearance.custom.accent), supportsOpacity: false)
                } header: {
                    Text("Your colours")
                } footer: {
                    Text("Turned into a light and a dark contrast; the primary colour only moves as far as its text needs to stay readable.")
                }
            }
            Section {
                Toggle("Motion effects", isOn: $appearance.effects)
                Toggle("Theme sounds", isOn: $appearance.sounds)
            } footer: {
                Text("Effects stay off while the system asks for reduced motion. Sakura, Terminal and Space each play a short sound as they spread over the screen.")
            }
            Section {
                Text("The CV and letter pages keep their own colours in every theme.")
                    .font(.footnote)
                    .foregroundStyle(theme.mutedForeground)
            }
        }
        .navigationTitle("Appearance")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct LookRow: View {
    let look: Look
    let selected: Bool
    @Environment(AppearanceSettings.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var center: CGPoint?

    var body: some View {
        let preview = ThemePalette.of(look, dark: scheme == .dark, custom: appearance.custom)
        Button {
            appearance.setLook(look, from: center)
        } label: {
            HStack(spacing: 12) {
                Image(look.logo)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(preview.background))
                    .clipShape(.circle)
                    .overlay(Circle().strokeBorder(preview.primary, lineWidth: 2))
                VStack(alignment: .leading, spacing: 2) {
                    Text(look.label).font(.headline)
                    Text(look.summary).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
                }
            }
        }
        .buttonStyle(.plain)
        .onGeometryChange(for: CGPoint.self) { proxy in
            let frame = proxy.frame(in: .global)
            return CGPoint(x: frame.minX + 30, y: frame.midY)
        } action: { center = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension View {
    /// The app's settings objects and theme, for previews.
    func previewEnvironment() -> some View {
        themed()
            .environment(AppearanceSettings())
    }
}
