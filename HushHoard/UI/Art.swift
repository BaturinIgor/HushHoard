//
//  Art.swift
//  Every picture on screen comes from Igor's Gemini art (Resources/Art, cut by tools/cut_art.py).
//  Code never draws art: no shapes, no SF Symbols, no emoji. Missing art shows nothing.
//

import SwiftUI
import UIKit

enum Art {
    private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 160
        return c
    }()

    static func image(_ name: String) -> UIImage? {
        if let i = cache.object(forKey: name as NSString) { return i }
        let bundle = Bundle(for: BundleToken.self)
        let path = bundle.path(forResource: name, ofType: "png", inDirectory: "Art")
            ?? bundle.path(forResource: name, ofType: "jpg", inDirectory: "Art")
        guard let p = path, let img = UIImage(contentsOfFile: p) else { return nil }
        cache.setObject(img, forKey: name as NSString)
        return img
    }

    /// Decodes pictures ahead of time on a background queue. A PNG read from disk is only decoded
    /// when it is first drawn, and for the sparks of the first triple that was a 60 ms stall on the main thread.
    static func warm(_ names: [String], tints: [String] = []) {
        DispatchQueue.global(qos: .userInitiated).async {
            let bundle = Bundle(for: BundleToken.self)
            for name in Set(names + tints) {
                let cached = cache.object(forKey: name as NSString)
                guard let raw = cached ?? (bundle.path(forResource: name, ofType: "png", inDirectory: "Art")
                    ?? bundle.path(forResource: name, ofType: "jpg", inDirectory: "Art")).flatMap({ UIImage(contentsOfFile: $0) }) else { continue }
                cache.setObject(raw.preparingForDisplay() ?? raw, forKey: name as NSString)
            }
            DispatchQueue.main.async { for name in tints { _ = tint(name) } }
        }
    }

    private static var tints: [String: Color] = [:]
    /// Light version of a picture's main colour (colourful pixels weigh more than outlines): sparks take it.
    static func tint(_ name: String) -> Color {
        if let c = tints[name] { return c }
        var out = Color.white
        if let cg = image(name)?.cgImage {
            let w = 16, h = 16
            var px = [UInt8](repeating: 0, count: w * h * 4)
            px.withUnsafeMutableBytes { buf in
                guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            }
            var r = 0.0, g = 0.0, b = 0.0, n = 0.0
            for i in stride(from: 0, to: px.count, by: 4) where px[i + 3] > 200 {
                let R = Double(px[i]), G = Double(px[i + 1]), B = Double(px[i + 2])
                let sat = (max(R, G, B) - min(R, G, B)) / 255 + 0.05
                r += R * sat; g += G * sat; b += B * sat; n += sat
            }
            if n > 0 {
                out = Color(red: r / n / 255 * 0.6 + 0.4, green: g / n / 255 * 0.6 + 0.4, blue: b / n / 255 * 0.6 + 0.4)
            }
        }
        tints[name] = out
        return out
    }

    static func aspect(_ name: String) -> CGFloat {
        guard let i = image(name), i.size.height > 0 else { return 1 }
        return i.size.width / i.size.height
    }
}

private final class BundleToken {}

/// A sprite, scaled to fit.
struct Sprite: View {
    let name: String
    init(_ name: String) { self.name = name }

    var body: some View {
        if let i = Art.image(name) {
            // Pictures are decoration for VoiceOver: buttons and meters carry their own labels.
            Image(uiImage: i).resizable().interpolation(.high).scaledToFit().accessibilityHidden(true)
        } else {
            Color.clear
        }
    }
}

/// A framed piece of art (panel, plank, button) stretched without bending its corners.
struct Stretch: View {
    let name: String
    var cap: CGFloat = 0.32

    init(_ name: String, cap: CGFloat = 0.32) { self.name = name; self.cap = cap }

    var body: some View {
        GeometryReader { g in
            if let i = Art.image(name), let cg = i.cgImage, g.size.height > 0 {
                // Re-scale the art so its height equals the frame height: the caps keep their
                // proportions and only the middle stretches sideways (wide buttons, long plaques).
                let px = CGFloat(cg.height)
                // Scale to the frame height, but never so big that the side caps eat more than 90% of the width
                // (tall popups: the caps would spill past the frame).
                let byH = g.size.height / px
                let byW = g.size.width * 0.45 / max(1, CGFloat(cg.width) * cap)
                let k = min(byH, byW)
                let scaled = UIImage(cgImage: cg, scale: max(0.01, 1 / k), orientation: .up)
                let w = scaled.size.width * cap, h = scaled.size.height * 0.45
                Image(uiImage: scaled)
                    .resizable(capInsets: EdgeInsets(top: h, leading: w, bottom: h, trailing: w), resizingMode: .stretch)
                    .interpolation(.high)
                    .frame(width: g.size.width, height: g.size.height)
            } else {
                Color.clear
            }
        }
    }
}

/// Full-screen background: fills the screen without widening the layout (lesson from Bug Restorers).
struct Backdrop: View {
    let name: String
    init(_ name: String) { self.name = name }

    var body: some View {
        Color.clear
            .overlay(
                Group {
                    if let i = Art.image(name) {
                        Image(uiImage: i).resizable().scaledToFill()
                    }
                }
            )
            .clipped()
            .ignoresSafeArea()
    }
}

/// Art that fills its frame (cropping the edges), for small previews of backgrounds.
struct FillArt: View {
    let name: String
    init(_ name: String) { self.name = name }

    var body: some View {
        Color.clear
            .overlay(Group { if let i = Art.image(name) { Image(uiImage: i).resizable().scaledToFill() } })
            .clipped()
    }
}
