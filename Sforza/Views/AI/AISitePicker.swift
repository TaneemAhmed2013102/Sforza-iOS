//
//  AISitePicker.swift
//  Sforza
//
//  The choice between Claude, ChatGPT and Gemini: their own small logos in one capsule. The chosen one gets a turning
//  ring in the brand's colours and a soft highlight that glides between them.
//

import SwiftUI

extension AISite {
    /// The brand's colours, for the ring and glow.
    var colors: [Color] {
        switch self {
        case .claude: [Color(hex: "#D97757"), Color(hex: "#F0B89F"), Color(hex: "#D97757")]
        case .chatgpt: [Color(hex: "#10A37F"), Color(hex: "#7FD8BE"), Color(hex: "#10A37F")]
        case .gemini: [Color(hex: "#4796E3"), Color(hex: "#9177C7"), Color(hex: "#CA6673"), Color(hex: "#4796E3")]
        }
    }

    /// The site's own icon, from Google's public favicon service.
    var iconURL: URL {
        let domain = switch self {
        case .claude: "claude.ai"
        case .chatgpt: "chatgpt.com"
        case .gemini: "gemini.google.com"
        }
        return URL(string: "https://www.google.com/s2/favicons?domain=\(domain)&sz=128")!
    }

    /// Drawn while the real icon loads, or when there is no connection.
    var fallbackSymbol: String {
        switch self {
        case .claude: "asterisk"
        case .chatgpt: "circle.hexagongrid"
        case .gemini: "sparkle"
        }
    }
}

/// The site icons, loaded once and kept on the device so they show offline too.
@MainActor
enum AIIconCache {
    private static var memory: [AISite: UIImage] = [:]

    private static func file(_ site: AISite) -> URL {
        URL.cachesDirectory.appending(path: "ai-icon-\(site.rawValue).png")
    }

    static func image(for site: AISite) -> UIImage? {
        if let image = memory[site] { return image }
        if let data = try? Data(contentsOf: file(site)), let image = UIImage(data: data) {
            memory[site] = image
            return image
        }
        return nil
    }

    static func load(_ site: AISite) async -> UIImage? {
        if let image = image(for: site) { return image }
        guard let (data, response) = try? await URLSession.shared.data(from: site.iconURL),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let image = UIImage(data: data) else { return nil }
        try? data.write(to: file(site))
        memory[site] = image
        return image
    }
}

/// One site's logo on a rounded tile.
struct AISiteLogo: View {
    let site: AISite
    var size: CGFloat = 26
    @State private var icon: UIImage?

    var body: some View {
        Group {
            if let icon {
                Image(uiImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            } else {
                Image(systemName: site.fallbackSymbol)
                    .font(.system(size: size * 0.5, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: site.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        }
        .frame(width: size, height: size)
        .background(.white, in: .rect(cornerRadius: size * 0.26))
        .clipShape(.rect(cornerRadius: size * 0.26))
        .task {
            icon = AIIconCache.image(for: site)
            if icon == nil { icon = await AIIconCache.load(site) }
        }
        .accessibilityHidden(true)
    }
}

/// The three logos side by side in one capsule.
struct AISitePicker: View {
    @Binding var selection: AISite
    @Namespace private var namespace
    @State private var appeared = false
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(AISite.allCases.enumerated()), id: \.element) { index, site in
                item(site)
                    .scaleEffect(appeared ? 1 : 0.4)
                    .opacity(appeared ? 1 : 0)
                    .animation(.spring(response: 0.45, dampingFraction: 0.7).delay(Double(index) * 0.07), value: appeared)
            }
        }
        .padding(3)
        .background(theme.muted.opacity(0.8), in: .capsule)
        .overlay(Capsule().strokeBorder(theme.border))
        .onAppear { appeared = true }
    }

    private func item(_ site: AISite) -> some View {
        let selected = selection == site
        return Button {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { selection = site }
        } label: {
            ZStack {
                if selected {
                    Circle()
                        .fill(site.colors[0].opacity(0.16))
                        .matchedGeometryEffect(id: "selected", in: namespace)
                    TurningRing(colors: site.colors, moving: !reduceMotion)
                        .padding(1)
                        .transition(.opacity)
                }
                AISiteLogo(site: site, size: selected ? 24 : 21)
                    .saturation(selected ? 1 : 0.35)
                    .opacity(selected ? 1 : 0.75)
            }
            .frame(width: 36, height: 36)
            .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(site.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: selected)
    }
}

/// A ring in the brand's colours that keeps turning.
private struct TurningRing: View {
    let colors: [Color]
    let moving: Bool
    @State private var angle = 0.0

    var body: some View {
        Circle()
            .strokeBorder(AngularGradient(colors: colors, center: .center), lineWidth: 2)
            .rotationEffect(.degrees(angle))
            .onAppear {
                guard moving else { return }
                withAnimation(.linear(duration: 2.4).repeatForever(autoreverses: false)) { angle = 360 }
            }
    }
}
