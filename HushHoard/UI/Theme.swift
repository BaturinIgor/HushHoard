//
//  Theme.swift
//  Fonts, text with a soft outline, the press feel of every button, small animation helpers.
//

import SwiftUI
import UIKit

enum Theme {
    static let ink = Color(red: 0.33, green: 0.19, blue: 0.09)          // dark wood brown
    static let cream = Color(red: 1.0, green: 0.96, blue: 0.86)
    static let outline = Color(red: 0.27, green: 0.15, blue: 0.07)
    static let margin: CGFloat = 16

    /// Scripts our display fonts don't cover: a heavy system font keeps the chunky look (the outline does the rest).
    static var systemScript: Bool { ["ja", "ko", "zh-Hans", "zh-Hant", "th"].contains(Loc.lang) }

    static func font(_ size: CGFloat) -> Font {
        if systemScript { return .system(size: size, weight: .heavy, design: .rounded) }
        return UIFont(name: "Nunito-Black", size: size) != nil ? .custom("Nunito-Black", fixedSize: size) : .system(size: size, weight: .black, design: .rounded)
    }

    static func title(_ size: CGFloat) -> Font {
        if systemScript { return .system(size: size, weight: .black, design: .rounded) }
        return UIFont(name: "YesevaOne-Regular", size: size) != nil ? .custom("YesevaOne-Regular", fixedSize: size) : font(size)
    }
}

/// Game text: cream letters with a dark wood outline (8 offset copies, crisp at any size).
struct GameText: View {
    let text: String
    var size: CGFloat = 20
    var color: Color = Theme.cream
    var outline: Color = Theme.outline
    var title = false
    var lines = 1

    init(_ text: String, size: CGFloat = 20, color: Color = Theme.cream, outline: Color = Theme.outline, title: Bool = false, lines: Int = 1) {
        self.text = text; self.size = size; self.color = color; self.outline = outline; self.title = title; self.lines = lines
    }

    var body: some View {
        let f = title ? Theme.title(size) : Theme.font(size)
        let w = max(1.2, size / 11)
        ZStack {
            ForEach(0..<8, id: \.self) { i in
                let a = Double(i) * .pi / 4
                Text(text).font(f).foregroundColor(outline)
                    .offset(x: CGFloat(cos(a)) * w, y: CGFloat(sin(a)) * w)
            }
            Text(text).font(f).foregroundColor(color)
        }
        .multilineTextAlignment(.center)
        .lineLimit(lines)
        // Never below 12 pt (studio rule).
        .minimumScaleFactor(max(0.6, min(1, 12 / max(1, size))))
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Squash on press, spring back: every tappable thing in the game uses it.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(.spring(response: 0.25, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

/// Drives a repeating idle motion: flips `on` back and forth every `period` while `active` and the
/// game is awake. It settles to rest when the player has not touched the screen for a while, in
/// Low Power Mode, with Reduce Motion, or when the phone is warm (Juice.alive), because an endless
/// SwiftUI animation keeps the render loop busy on every frame.
struct Loop: ViewModifier {
    var active: Bool
    var period: Double
    @Binding var on: Bool
    @ObservedObject private var j = JuiceLife.shared

    func body(content: Content) -> some View {
        let run = active && j.alive && !Juice.still
        content
            .onAppear { apply(run) }
            .onChange(of: run) { apply($0) }
    }

    private func apply(_ run: Bool) {
        if run {
            on = false
            withAnimation(.easeInOut(duration: period).repeatForever(autoreverses: true)) { on = true }
        } else if on {
            withAnimation(.easeOut(duration: 0.3)) { on = false }   // settle, don't snap
        }
    }
}

/// Gentle repeating pulse (for the main call to action).
struct Pulse: ViewModifier {
    var amount: CGFloat = 0.05
    var active = true
    @State private var on = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(on ? 1 + amount : 1)
            .modifier(Loop(active: active, period: 0.9, on: $on))
    }
}

/// Bob up and down (idle life for characters and bubbles).
struct Bob: ViewModifier {
    var height: CGFloat = 6
    var period: Double = 1.6
    @State private var up = false

    func body(content: Content) -> some View {
        content
            .offset(y: up ? -height : 0)
            .modifier(Loop(active: true, period: period, on: $up))
    }
}

extension View {
    func pulse(_ amount: CGFloat = 0.05, active: Bool = true) -> some View { modifier(Pulse(amount: amount, active: active)) }
    func bob(_ h: CGFloat = 6, period: Double = 1.6) -> some View { modifier(Bob(height: h, period: period)) }
}

enum Haptic {
    private static var on: Bool { Player.shared.save.vibration }
    // One generator of each kind, kept warm: a fresh generator per tap answers late.
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let note = UINotificationFeedbackGenerator()
    static func tap() { Juice.shared.touched(); if on { light.impactOccurred(); light.prepare() } }
    /// A soft touch that is NOT the player's own (an item landing): does not count as activity.
    static func soft() { if on { light.impactOccurred(intensity: 0.6); light.prepare() } }
    static func thud() { if on { medium.impactOccurred(); medium.prepare() } }
    static func win() { if on { note.notificationOccurred(.success); note.prepare() } }
}

/// Shrinks a fixed-size row to fit `width` (measured, not guessed) and pins it to one side,
/// so rows in a list keep their columns lined up and never push past the panel.
struct FitWidth: ViewModifier {
    let width: CGFloat
    var alignment: Alignment = .leading
    @State private var natural: CGFloat = 0

    func body(content: Content) -> some View {
        let k = natural > width ? width / natural : 1
        return content
            .background(GeometryReader { g in Color.clear.preference(key: FitWidthKey.self, value: g.size.width) })
            .onPreferenceChange(FitWidthKey.self) { natural = $0 }
            .scaleEffect(k, anchor: alignment == .trailing ? .trailing : (alignment == .center ? .center : .leading))
            .frame(width: width, alignment: alignment)
    }
}

private struct FitWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
