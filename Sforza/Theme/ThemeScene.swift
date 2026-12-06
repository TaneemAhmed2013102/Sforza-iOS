//
//  ThemeScene.swift
//  Sforza
//
//  The scenery behind the app: the painting (Standard), cherry branches with falling petals (Sakura), scanlines and a
//  faint glyph rain (Terminal), a starfield with shooting stars and nebulae (Space), the user's colours as soft light
//  (custom). Every moving part is worked out from the time alone, drawn at no more than 30 frames a second, and
//  nothing moves when motion effects are off or the system asks for reduced motion.
//

import SwiftUI

/// The themed background, with its scene.
struct ThemeBackdrop: View {
    @Environment(AppearanceSettings.self) private var appearance
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let dark = scheme == .dark
        let moving = appearance.effects && !reduceMotion
        ZStack {
            theme.background
            switch appearance.look {
            case .standard:
                Image("painting")
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 28)
                    .overlay(theme.background.opacity(dark ? 0.9 : 0.8))
            case .sakura:
                SakuraScene(dark: dark, moving: moving)
            case .terminal:
                TerminalScene(dark: dark, moving: moving)
            case .space:
                SpaceScene(dark: dark, moving: moving)
            case .custom:
                CustomScene(colors: theme.scene, moving: moving)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A steady pseudo-random number in 0..<1 for a seed, so scenes need no stored state.
nonisolated private func noise(_ seed: Double) -> Double {
    let x = sin(seed * 12.9898 + 78.233) * 43758.5453
    return x - floor(x)
}

/// Redraws its content up to 30 times a second while moving; draws one still frame otherwise.
private struct SceneClock<Content: View>: View {
    let moving: Bool
    @ViewBuilder var content: (Double) -> Content

    var body: some View {
        if moving {
            TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
                content(timeline.date.timeIntervalSinceReferenceDate)
            }
        } else {
            content(0)
        }
    }
}

// MARK: - Sakura

private struct SakuraScene: View {
    let dark: Bool
    let moving: Bool

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let branchWidth = min(240, width * 0.55)
            ZStack(alignment: .top) {
                if dark {
                    // A soft moon behind the branches.
                    Circle()
                        .fill(RadialGradient(colors: [Color(hex: "#ffe9f0").opacity(0.55), .clear], center: .center, startRadius: 4, endRadius: 90))
                        .frame(width: 180, height: 180)
                        .offset(y: 40)
                }
                HStack(alignment: .top) {
                    Image(dark ? "branch-night" : "branch-day")
                        .resizable()
                        .scaledToFit()
                        .frame(width: branchWidth)
                        .scaleEffect(x: -1)
                    Spacer(minLength: 0)
                    Image(dark ? "branch-night" : "branch-day")
                        .resizable()
                        .scaledToFit()
                        .frame(width: branchWidth)
                }
                .opacity(dark ? 0.85 : 0.75)
                .offset(y: -branchWidth * 0.35)

                SceneClock(moving: moving) { time in
                    Canvas { context, size in
                        let petals = (1...4).map { context.resolve(Image("petal-\($0)")) }
                        let count = moving ? 14 : 0
                        for index in 0..<count {
                            let seed = Double(index) + 1
                            let period = 10 + noise(seed) * 8
                            let progress = ((time + noise(seed * 3) * period) / period).truncatingRemainder(dividingBy: 1)
                            // Petals leave the flowered middle of each branch and drift towards the centre.
                            let fromLeft = index % 2 == 0
                            let startX = fromLeft ? noise(seed * 5) * size.width * 0.35 : size.width * (0.65 + noise(seed * 5) * 0.35)
                            let drift = (fromLeft ? 1.0 : -1.0) * size.width * 0.25 * progress
                            let sway = sin(time * (0.6 + noise(seed * 7)) + seed) * 22
                            let x = startX + drift + sway
                            let y = 60 + progress * (size.height + 80) - 40
                            let petalSize = 13 + noise(seed * 11) * 10
                            var petal = context
                            petal.opacity = dark ? 0.9 : 0.8 * min(1, (1 - progress) * 4)
                            petal.translateBy(x: x, y: y)
                            petal.rotate(by: .radians(time * (0.8 + noise(seed * 13)) + seed))
                            petal.draw(petals[index % 4], in: CGRect(x: -petalSize / 2, y: -petalSize / 2, width: petalSize, height: petalSize))
                        }
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
        }
    }
}

// MARK: - Terminal

private struct TerminalScene: View {
    let dark: Bool
    let moving: Bool

    private static let glyphs = Array("01<>/\\{}[]#$%&*+=:;~")

    var body: some View {
        let green = dark ? Color(red: 57 / 255, green: 1, blue: 122 / 255) : Color(red: 20 / 255, green: 100 / 255, blue: 45 / 255)
        ZStack {
            SceneClock(moving: moving) { time in
                Canvas { context, size in
                    guard moving else { return }
                    // Now and then a short column of glyphs drifts down the background.
                    for column in 0..<6 {
                        let seed = Double(column) + 1
                        let period = 9 + noise(seed) * 9
                        let progress = ((time + noise(seed * 3) * period) / period).truncatingRemainder(dividingBy: 1)
                        let x = (Double(column) + 0.3 + noise(seed * 5) * 0.4) * size.width / 6
                        let headY = progress * (size.height + 240) - 120
                        for row in 0..<9 {
                            let y = headY - Double(row) * 16
                            guard y > -16, y < size.height else { continue }
                            let pick = Int(noise(seed * 17 + Double(row) + floor(time * 6)) * Double(Self.glyphs.count)) % Self.glyphs.count
                            let fade = (1 - Double(row) / 9) * (dark ? 0.22 : 0.16)
                            context.draw(
                                Text(String(Self.glyphs[pick])).font(.system(size: 13, design: .monospaced)).foregroundStyle(green.opacity(fade)),
                                at: CGPoint(x: x, y: y)
                            )
                        }
                    }
                }
            }
            // Scanlines.
            Canvas { context, size in
                var y = 0.0
                while y < size.height {
                    context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(green.opacity(dark ? 0.05 : 0.04)))
                    y += 3
                }
            }
            RadialGradient(colors: [.clear, .black.opacity(dark ? 0.45 : 0.06)], center: .center, startRadius: 120, endRadius: 700)
        }
    }
}

// MARK: - Space

private struct SpaceScene: View {
    let dark: Bool
    let moving: Bool

    var body: some View {
        let starColor = dark ? Color(red: 235 / 255, green: 238 / 255, blue: 1) : Color(red: 92 / 255, green: 96 / 255, blue: 170 / 255)
        ZStack {
            if dark {
                // Nebulae.
                RadialGradient(colors: [Color(hex: "#5b3fd1").opacity(0.35), .clear], center: UnitPoint(x: 0.15, y: 0.25), startRadius: 0, endRadius: 320)
                RadialGradient(colors: [Color(hex: "#1f7ad1").opacity(0.25), .clear], center: UnitPoint(x: 0.9, y: 0.7), startRadius: 0, endRadius: 360)
            } else {
                // A dawn sky.
                LinearGradient(colors: [Color(hex: "#e7e6ff"), Color(hex: "#fde8f1").opacity(0.7), .clear], startPoint: .top, endPoint: .bottom)
            }
            SceneClock(moving: moving) { time in
                Canvas { context, size in
                    let count = dark ? 140 : 60
                    for index in 0..<count {
                        let seed = Double(index) + 1
                        let x = noise(seed) * size.width
                        let y = noise(seed * 2.3) * size.height
                        let radius = 0.4 + noise(seed * 3.1) * (dark ? 1.3 : 0.9)
                        // Only every sixth star twinkles.
                        var alpha = 0.35 + noise(seed * 4.7) * 0.55
                        if index % 6 == 0 { alpha *= 0.55 + 0.45 * sin(time * (1 + noise(seed * 5.3) * 2) + seed) }
                        context.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                                     with: .color(starColor.opacity(alpha * (dark ? 1 : 0.6))))
                    }
                    guard moving else { return }
                    // A shooting star every few seconds.
                    let window = 4.5
                    let slot = floor(time / window)
                    let age = time - slot * window
                    if age < 1.1 {
                        let progress = age / 1.1
                        let start = CGPoint(x: noise(slot) * size.width * 0.8 + size.width * 0.1, y: noise(slot * 1.7) * size.height * 0.4)
                        let head = CGPoint(x: start.x - 220 * progress, y: start.y + 120 * progress)
                        let tail = CGPoint(x: head.x + 70, y: head.y - 38)
                        var path = Path()
                        path.move(to: tail)
                        path.addLine(to: head)
                        let life = sin(progress * .pi)
                        context.stroke(path, with: .linearGradient(Gradient(colors: [starColor.opacity(0), starColor.opacity(0.9 * life)]),
                                                                   startPoint: tail, endPoint: head), lineWidth: 1.6)
                    }
                }
            }
        }
    }
}

// MARK: - Your colours

private struct CustomScene: View {
    let colors: [Color]
    let moving: Bool

    var body: some View {
        SceneClock(moving: moving) { time in
            GeometryReader { proxy in
                ZStack {
                    ForEach(Array(colors.enumerated()), id: \.offset) { index, color in
                        let seed = Double(index) + 1
                        Circle()
                            .fill(color)
                            .frame(width: proxy.size.width * 0.9, height: proxy.size.width * 0.9)
                            .position(
                                x: proxy.size.width * (0.2 + 0.6 * noise(seed)) + sin(time * 0.07 + seed) * 50,
                                y: proxy.size.height * (0.15 + 0.7 * noise(seed * 3)) + cos(time * 0.05 + seed) * 60
                            )
                    }
                }
                .blur(radius: 70)
            }
        }
    }
}
