//
//  ThemeTransition.swift
//  Sforza
//
//  A new theme or contrast spreads over the screen from the button that chose it, in a wobbling round shape, while
//  the theme's sound plays. The old screen is a picture laid on top; a growing hole in it shows the new one.
//

import AVFoundation
import SwiftUI
import UIKit

@MainActor
enum ThemeTransition {
    /// Where the last appearance button was, in screen points; the next change spreads from there.
    static var origin: CGPoint?

    private static var player: AVAudioPlayer?

    /// Runs `change` under a spreading reveal. A theme takes 1.3 seconds (as long as its sound), light or dark 1 second.
    static func perform(theme: Bool, sound: String?, from point: CGPoint? = nil, _ change: @escaping () -> Void) {
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        guard !reduceMotion,
              let window = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .flatMap(\.windows)
                .first(where: \.isKeyWindow),
              let snapshot = window.snapshotView(afterScreenUpdates: false)
        else {
            change()
            return
        }
        if let sound { play(sound) }

        window.addSubview(snapshot)
        change()

        let bounds = window.bounds
        let center = point ?? origin ?? CGPoint(x: bounds.maxX - 40, y: bounds.minY + 60)
        let corners = [CGPoint(x: bounds.minX, y: bounds.minY), CGPoint(x: bounds.maxX, y: bounds.minY),
                       CGPoint(x: bounds.minX, y: bounds.maxY), CGPoint(x: bounds.maxX, y: bounds.maxY)]
        let reach = corners.map { hypot($0.x - center.x, $0.y - center.y) }.max() ?? 1000
        let duration = theme ? 1.3 : 1.0

        let mask = CAShapeLayer()
        mask.fillRule = .evenOdd
        mask.path = holePath(in: bounds, center: center, radius: 1, phase: 0)
        snapshot.layer.mask = mask

        let animation = CAKeyframeAnimation(keyPath: "path")
        // Frames of a blob that grows and changes its wobble as it goes.
        let steps = 12
        animation.values = (0...steps).map { step in
            let t = Double(step) / Double(steps)
            return holePath(in: bounds, center: center, radius: max(1, reach * 1.15 * pow(t, 1.35)), phase: t * 3)
        }
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        CATransaction.begin()
        CATransaction.setCompletionBlock { snapshot.removeFromSuperview() }
        mask.path = holePath(in: bounds, center: center, radius: reach * 1.15, phase: 3)
        mask.add(animation, forKey: "reveal")
        CATransaction.commit()
    }

    /// The whole screen with a wobbling round hole: what of the old screen still shows.
    private static func holePath(in bounds: CGRect, center: CGPoint, radius: Double, phase: Double) -> CGPath {
        let path = CGMutablePath()
        path.addRect(bounds.insetBy(dx: -4, dy: -4))
        let points = 48
        var blob: [CGPoint] = []
        for index in 0..<points {
            let angle = Double(index) / Double(points) * 2 * .pi
            let wobble = 1 + 0.07 * sin(angle * 3 + phase * 2) + 0.04 * sin(angle * 5 - phase * 3)
            blob.append(CGPoint(x: center.x + cos(angle) * radius * wobble, y: center.y + sin(angle) * radius * wobble))
        }
        path.addLines(between: blob)
        path.closeSubpath()
        return path
    }

    private static func play(_ name: String) {
        guard let data = NSDataAsset(name: name)?.data else { return }
        // Mixes with what else is playing and stays quiet with the silent switch.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        player = try? AVAudioPlayer(data: data)
        player?.volume = 0.6
        player?.play()
    }
}

extension AppearanceSettings {
    /// Switches the theme with its reveal and sound.
    @MainActor
    func setLook(_ new: Look, from point: CGPoint? = nil) {
        guard new != look else { return }
        ThemeTransition.perform(theme: true, sound: sounds ? new.sound : nil, from: point) {
            self.look = new
        }
    }

    /// Switches light, dark or system with a quieter reveal (no sound).
    @MainActor
    func setMode(_ new: ThemeMode, from point: CGPoint? = nil) {
        guard new != mode else { return }
        ThemeTransition.perform(theme: false, sound: nil, from: point) {
            self.mode = new
        }
    }
}

/// The sun and moon button: flips between light and dark, spreading from where it sits.
struct ThemeToggleButton: View {
    @Environment(AppearanceSettings.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var center: CGPoint?

    var body: some View {
        Button {
            appearance.setMode(scheme == .dark ? .light : .dark, from: center)
        } label: {
            Image(systemName: scheme == .dark ? "sun.max" : "moon")
                .contentTransition(.symbolEffect(.replace))
        }
        .accessibilityLabel(scheme == .dark ? "Light appearance" : "Dark appearance")
        .onGeometryChange(for: CGPoint.self) { proxy in
            let frame = proxy.frame(in: .global)
            return CGPoint(x: frame.midX, y: frame.midY)
        } action: { center = $0 }
    }
}
