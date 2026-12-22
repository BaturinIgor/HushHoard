//
//  Components.swift
//  Pills, art buttons, booster buttons, the noise meter, popups. Fixed widths: numbers change, layout does not.
//

import SwiftUI

/// Currency plate: icon on the left, number in a fixed slot.
struct CurrencyPill: View {
    let icon: String
    let value: String
    var width: CGFloat = 104
    /// With an amount the number counts up; with a key the pill catches reward flocks and hops.
    var amount: Int? = nil
    var key: String? = nil

    var body: some View {
        ZStack(alignment: .leading) {
            Stretch("plate", cap: 0.3).frame(width: width, height: width * 0.4)
            Sprite(icon).frame(width: width * 0.42, height: width * 0.42).offset(x: -width * 0.1)
            Group {
                if let a = amount { TickNumber(value: a, size: width * 0.19, key: key) } else { GameText(value, size: width * 0.19) }
            }
                .frame(width: width * 0.6)
                .offset(x: width * 0.32)
        }
        .frame(width: width, height: width * 0.44)
        .juiceTarget(key)
    }
}

/// Big art button (btn_green, btn_gold, btn_red) with one or two lines of text.
struct ArtButton: View {
    let art: String
    let title: String
    var subtitle: String? = nil
    var icon: String? = nil
    var width: CGFloat = 250
    var height: CGFloat = 78
    var enabled = true
    var action: () -> Void

    var body: some View {
        Button(action: { if enabled { Haptic.tap(); action() } }) {
            ZStack {
                Stretch(art, cap: 0.3)
                HStack(spacing: 8) {
                    if let i = icon { Sprite(i).frame(width: height * 0.5, height: height * 0.5) }
                    VStack(spacing: 0) {
                        GameText(title, size: height * 0.3)
                        if let s = subtitle { GameText(s, size: max(12, height * 0.2)) }
                    }
                }
                .padding(.horizontal, height * 0.3)
            }
            .frame(width: width, height: height)
            .saturation(enabled ? 1 : 0)
        }
        .buttonStyle(PressStyle())
    }
}

/// Square booster button with a count badge; greyed out (never hidden) when it can't be used.
struct BoosterButton: View {
    let icon: String
    let count: Int
    var size: CGFloat = 62
    var enabled = true
    var price: Int? = nil
    var action: () -> Void

    /// Stone tile with the booster inside, a big round counter on the top-right corner (inside the tile),
    /// or a coin price plate under it when none are left. Greyed when it can't be used.
    var body: some View {
        Button(action: { guard enabled || (count == 0 && price != nil) else { Haptic.thud(); return }; Haptic.tap(); action() }) {
            ZStack(alignment: .topTrailing) {
                ZStack {
                    Stretch("panel_stone", cap: 0.3)
                    Sprite(icon)
                        .frame(width: size * 0.7, height: size * 0.7)
                        .saturation(enabled ? 1 : 0)
                        .opacity(enabled ? 1 : 0.6)
                }
                .frame(width: size, height: size)
                if count > 0 || price == nil {
                    ZStack {
                        Sprite("badge")
                        GameText(count > 0 ? "\(count)" : "+", size: 16)
                    }
                    .frame(width: 30, height: 30)
                    .offset(x: 8, y: -8)
                }
            }
            .overlay(alignment: .bottom) {
                if count == 0, let p = price {
                    ZStack {
                        Stretch("plate", cap: 0.3)
                        HStack(spacing: 2) {
                            Sprite("ico_gold").frame(width: 14, height: 14)
                            GameText("\(p)", size: 13)
                        }
                    }
                    .frame(width: 58, height: 24)
                    .offset(y: 14)
                }
            }
            .frame(width: size + 16, height: size + 16)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(Text(L(icon == "act_undo" ? "undo" : icon == "act_shuffle" ? "shuffle" : "lullaby")))
        .accessibilityValue(Text("\(count)"))
    }
}

/// Round action icon (settings, map, gift, shop) with an optional red dot.
struct IconButton: View {
    let icon: String
    var label: String? = nil
    var size: CGFloat = 48
    var labelWidth: CGFloat? = nil
    var plaque = false
    var dot = false
    let action: () -> Void

    var body: some View {
        Button(action: { Haptic.tap(); Sound.shared.play(.click); action() }) {
            VStack(spacing: 0) {
                ZStack(alignment: .topTrailing) {
                    if plaque { Sprite("icon_plaque").frame(width: size + 4, height: size + 4) }
                    Sprite(icon).frame(width: plaque ? size * 0.78 : size, height: plaque ? size * 0.78 : size)
                        .frame(width: size + 4, height: size + 4)
                    if dot {
                        Sprite("badge").frame(width: size * 0.36, height: size * 0.36)
                            .pulse(0.12)
                            .offset(x: 4, y: -4)
                    }
                }
                .frame(width: size + 4, height: size + 4)
                .hop(dot)   // something new waits here
                if let l = label { GameText(l, size: 12).frame(width: labelWidth ?? size + 12) }
            }
        }
        .buttonStyle(PressStyle())
    }
}

/// Noise meter: frame, fill clipped to the noise, sleeping / awake dragon badge on the left.
struct NoiseMeter: View {
    let fraction: Double
    var width: CGFloat = 200
    var value: Int? = nil
    var limit: Int? = nil

    var body: some View {
        let h = width * Art.aspectInv("meter_frame")
        // The frame's window is painted dark and opaque, so the fill has to sit ON the frame,
        // inside the window (8.6 %…91.6 % across, 31.5 %…68.5 % down the picture).
        let f = CGFloat(min(1, max(0, fraction)))
        ZStack(alignment: .leading) {
            Sprite("meter_frame").frame(width: width, height: h)
            Sprite("meter_fill")
                .frame(width: width * 0.83, height: h * 0.37)
                // Same picture, warmer as the stars go: gold up to 50 %, orange to 75 %, red above.
                .hueRotation(.degrees(fraction <= 0.5 ? 14 : fraction <= 0.75 ? 0 : -24))
                .saturation(fraction <= 0.75 ? 1 : 1.25)
                .mask(alignment: .leading) {
                    // The dragon badge hides the first sixth of the window: the bar starts at its edge,
                    // so even 1 of 12 shows a sliver.
                    Rectangle().frame(width: f > 0 ? width * (0.14 + 0.69 * f) : 0)
                }
                .offset(x: width * 0.086)
                .animation(.spring(response: 0.45, dampingFraction: 0.7), value: fraction)
            if let v = value, let l = limit {
                GameText("\(v)/\(l)", size: max(12, h * 0.42))
                    .frame(width: width * 0.66)
                    .offset(x: width * 0.25)
            }
            Sprite(fraction >= 0.999 ? "meter_icon_awake" : "meter_icon_sleep")
                .frame(width: h * 1.5, height: h * 1.5)
                .offset(x: -h * 0.6)
                .modifier(Shake(active: fraction >= 0.6 && fraction < 0.999))
        }
        .frame(width: width, height: h * 1.5)
        .padding(.leading, h * 0.6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(L("intro_noise_title")))
        .accessibilityValue(Text(value != nil && limit != nil ? "\(value ?? 0) / \(limit ?? 0)" : "\(Int(fraction * 100)) %"))
    }
}

/// Fast small wobble (the meter and the dragon when noise is high).
struct Shake: ViewModifier {
    var active: Bool
    @State private var on = false
    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(active ? (on ? 3 : -3) : 0))
            .modifier(Loop(active: active, period: 0.12, on: $on))
    }
}

/// Dimmed veil behind popups (a plain dark layer, not drawn art).
struct Scrim: View {
    var body: some View { Color.black.opacity(0.55).ignoresSafeArea() }
}

/// Parchment popup with content, centred, never wider than the screen.
struct Popup<Content: View>: View {
    let width: CGFloat
    @ViewBuilder var content: () -> Content
    @State private var shown = false
    @State private var contentH: CGFloat = 0

    var body: some View {
        GeometryReader { g in
            // A popup taller than the screen (iPhone SE) is scaled down to fit, never cut.
            let room = g.size.height - 24
            let fit = contentH > room && contentH > 0 ? room / contentH : 1
            ZStack {
                Scrim()
                VStack(spacing: 14) { content() }
                    .padding(.horizontal, width * 0.135 + 12)
                    .padding(.top, 30)
                    .padding(.bottom, 42)   // clear of the scroll's bottom roller
                    .frame(width: width)
                    .background(Stretch("panel_parchment", cap: 0.3))
                    .fixedSize(horizontal: false, vertical: true)
                    .background(GeometryReader { p in Color.clear.preference(key: PopupHeightKey.self, value: p.size.height) })
                    .onPreferenceChange(PopupHeightKey.self) { contentH = $0 }
                    .scaleEffect((shown ? 1 : 0.97) * fit)
                    .opacity(shown ? 1 : 0)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .onAppear { withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { shown = true } }
    }
}

private struct PopupHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

extension Art {
    /// height / width of a sprite (1 when missing).
    static func aspectInv(_ name: String) -> CGFloat {
        let a = aspect(name)
        return a > 0 ? 1 / a : 1
    }
}
