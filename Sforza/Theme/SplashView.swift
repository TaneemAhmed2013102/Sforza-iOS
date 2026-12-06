//
//  SplashView.swift
//  Sforza
//
//  The opening of the app: Sforza's portrait in the current theme draws its ring, the name appears letter by letter,
//  then the whole thing lifts away and the board shows through.
//

import SwiftUI

struct SplashView: View {
    let onFinish: () -> Void

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var ring: CGFloat = 0
    @State private var portrait = false
    @State private var letters = 0
    @State private var tagline = false
    @State private var leaving = false

    private let word = Array("SFORZA")

    var body: some View {
        ZStack {
            ThemeBackdrop()
            VStack(spacing: 22) {
                ZStack {
                    Circle()
                        .stroke(theme.border, lineWidth: 3)
                    Circle()
                        .trim(from: 0, to: ring)
                        .stroke(
                            AngularGradient(colors: [theme.primary, theme.accent, theme.primary], center: .center),
                            style: StrokeStyle(lineWidth: 3, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                    ThemeLogo(size: 118)
                        .scaleEffect(portrait ? 1 : 0.6)
                        .opacity(portrait ? 1 : 0)
                }
                .frame(width: 140, height: 140)
                .shadow(color: theme.primary.opacity(0.25), radius: 18, y: 6)

                HStack(spacing: 6) {
                    ForEach(Array(word.enumerated()), id: \.offset) { index, letter in
                        Text(String(letter))
                            .font(.system(size: 34, weight: .bold, design: .serif))
                            .foregroundStyle(theme.foreground)
                            .opacity(index < letters ? 1 : 0)
                            .offset(y: index < letters ? 0 : 12)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Sforza")

                Text("Resume, cover letter and match scoring")
                    .font(.subheadline)
                    .foregroundStyle(theme.mutedForeground)
                    .opacity(tagline ? 1 : 0)
            }
            .scaleEffect(leaving ? 1.15 : 1)
            .blur(radius: leaving ? 8 : 0)
        }
        .opacity(leaving ? 0 : 1)
        .task { await play() }
    }

    private func play() async {
        if reduceMotion {
            portrait = true
            ring = 1
            letters = word.count
            tagline = true
            try? await Task.sleep(for: .milliseconds(700))
            withAnimation(.easeOut(duration: 0.3)) { leaving = true }
            try? await Task.sleep(for: .milliseconds(300))
            onFinish()
            return
        }
        withAnimation(.spring(duration: 0.6, bounce: 0.35)) { portrait = true }
        withAnimation(.easeInOut(duration: 0.9)) { ring = 1 }
        try? await Task.sleep(for: .milliseconds(350))
        for index in 1...word.count {
            withAnimation(.spring(duration: 0.35, bounce: 0.4)) { letters = index }
            try? await Task.sleep(for: .milliseconds(70))
        }
        withAnimation(.easeOut(duration: 0.4)) { tagline = true }
        try? await Task.sleep(for: .milliseconds(650))
        withAnimation(.easeIn(duration: 0.45)) { leaving = true }
        try? await Task.sleep(for: .milliseconds(450))
        onFinish()
    }
}
