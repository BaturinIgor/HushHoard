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
            Image(uiImage: i).resizable().interpolation(.high).scaledToFit()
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
