//
//  ScreenshotTests.swift
//  CI mode `screens`: renders the main screens on phone / SE / Pro Max / iPad in ru + en and fails
//  if anything is wider than the screen (lessons from Жуки: check every screen on every size).
//

import XCTest
import SwiftUI
@testable import HushHoard

@MainActor
final class ScreenshotTests: XCTestCase {

    private static var size = CGSize(width: 393, height: 852)
    private static var insets: (top: CGFloat, bottom: CGFloat) = (59, 34)
    private static let devices: [String: (CGSize, CGFloat, CGFloat)] = [
        "phone": (CGSize(width: 393, height: 852), 59, 34),
        "se": (CGSize(width: 375, height: 667), 20, 0),
        "promax": (CGSize(width: 440, height: 956), 62, 34),
        "ipad": (CGSize(width: 820, height: 1180), 24, 20),
        "store": (CGSize(width: 440, height: 956), 62, 34),
    ]
    private static var device = "phone"
    private static var captureWindow: UIWindow?

    private func session(level: Int, moves: Int) -> GameSession {
        let s = GameSession(def: LevelGen.level(level))
        for m in (LevelGen.solution(s.def) ?? []).prefix(moves) where s.state == .playing {
            s.move(Slot(shelf: m.0, pos: m.1), to: m.2)
        }
        return s
    }

    private func screens() -> [(String, AnyView)] {
        var list: [(String, AnyView)] = [("hall", AnyView(HallView()))]
        list.append(("level1", AnyView(LevelView(level: 1, session: session(level: 1, moves: 0)))))
        list.append(("level", AnyView(LevelView(level: 33, session: session(level: 33, moves: Self.device == "store" ? 0 : 6)))))
        list.append(("ice", AnyView(LevelView(level: 15, session: session(level: 15, moves: 0)))))   // frost blocks
        list.append(("mech", AnyView(LevelView(level: 73, session: session(level: 73, moves: 0)))))   // chains + padlock, as the store caption says
        if Self.device != "store" {
            for n in [85, 105, 125, 145] {
                list.append(("rule\(n)", AnyView(LevelView(level: n, session: session(level: n, moves: 0)))))
            }
        }
        list.append(("intro", AnyView(ZStack { LevelView(level: 63, session: session(level: 63, moves: 0))
            IntroCard(mechanic: "lock", width: min(Self.size.width - 32, 360)) {} })))
        if Self.device != "store" {
            list.append(("momo", AnyView(ZStack { LevelView(level: 1, session: session(level: 1, moves: 0))
                IntroCard(mechanic: "story", width: min(Self.size.width - 32, 360)) {} })))
            list.append(("dream", AnyView(ZStack { LevelView(level: 121, session: session(level: 121, moves: 0))
                IntroCard(mechanic: "dream_haunted", width: min(Self.size.width - 32, 360)) {} })))
        }
        let boss = session(level: 40, moves: 3)
        // store hook: the dragon is close to waking (moves without a match raise the noise)
        while boss.state == .playing, boss.noiseFraction < 0.72 {
            guard let f = boss.shelves.indices.lazy.compactMap({ i in (0..<3).first { boss.canPick(Slot(shelf: i, pos: $0)) }.map { Slot(shelf: i, pos: $0) } }).first,
                  let t = boss.shelves.indices.first(where: { $0 != f.shelf && boss.canDrop(on: $0) }) else { break }
            let before = boss.noise
            boss.move(f, to: t)
            if boss.noise <= before { break }
        }
        list.append(("boss", AnyView(LevelView(level: 40, session: boss))))
        list.append(("win", AnyView(LevelView(level: 3, session: session(level: 3, moves: 400)))))
        let woke = GameSession(def: LevelGen.level(9))
        while woke.state == .playing {
            guard let f = woke.shelves.indices.lazy.compactMap({ i in (0..<3).first { woke.canPick(Slot(shelf: i, pos: $0)) }.map { Slot(shelf: i, pos: $0) } }).first,
                  let t = woke.shelves.indices.first(where: { $0 != f.shelf && woke.canDrop(on: $0) }) else { break }
            woke.move(f, to: t)
        }
        list.append(("lose", AnyView(LevelView(level: 9, session: woke))))
        func over(_ v: some View) -> AnyView { AnyView(ZStack { HallView(); v }) }
        list.append(("shop", over(ShopPopup {})))
        list.append(("starter", over(StarterOffer {})))
        list.append(("daily", over(DailyPopup {})))
        list.append(("settings", over(SettingsPopup {})))
        list.append(("chapters", over(ChaptersPopup {})))
        list.append(("album", over(AlbumPopup {})))
        list.append(("album_odds", over(AlbumPopup(showOdds: true) {})))
        list.append(("event", over(EventPopup {})))
        list.append(("expedition", over(ExpeditionPopup(autoStory: false) {})))
        list.append(("story", over(StoryCard(index: 0) {})))
        list.append(("supplies", over(SuppliesPopup {})))
        list.append(("race", over(RacePopup {})))
        list.append(("chest", over(ChestReveal(opening: Album.Opening(cards: ["pi_03", "pi_07", "tr_crown"], newCards: ["pi_03", "pi_07"], dupeCoins: 15, finishedSets: ["cave"])) {})))
        list.append(("reward", over(RewardPopup(art: "shop_coin_packs_2", coins: 12000, boosters: [:]) {})))
        return list
    }

    func testRenderScreens() throws {
        guard let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty else {
            throw XCTSkip("SCREENSHOT_DIR not set")
        }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let saved = Player.shared.save
        defer { Player.shared.replace(saved) }
        var mid = PlayerSave()
        mid.level = 24; mid.stars = 3; mid.coins = 1240; mid.dailyDay = 2
        mid.cards = Dictionary(uniqueKeysWithValues: (Chapters.all[0].kinds.prefix(11) + Chapters.all[1].kinds.prefix(5)).map { ($0, 1) })
        mid.cards["tr_crown"] = 3; mid.streak = 4; mid.stars = 12
        mid.seenIntros = Intro.all; mid.hoardRank = 13
        mid.eventWeek = Event.week(); mid.eventPoints = 14; mid.eventClaimed = 1; mid.backgrounds = ["ev_lunar"]
        mid.hall = ["carpet": 2, "chandelier": 2, "banners": 1, "window": 1, "armor": 1, "showcase": 1, "fountain": 1, "throne": 1]
        Player.shared.replace(mid)

        let langsEnv = ProcessInfo.processInfo.environment["SCREENSHOT_LANGS"] ?? ""
        let langs = langsEnv.isEmpty ? ["ru", "en"] : langsEnv.split(separator: ",").map(String.init)
        let sizeNames = (ProcessInfo.processInfo.environment["SCREENSHOT_SIZES"] ?? "")
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { Self.devices[$0] != nil }
        let names = Set((ProcessInfo.processInfo.environment["SCREENSHOT_NAMES"] ?? "")
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
        let savedLang = Loc.lang
        defer { Loc.lang = savedLang }
        var written = 0
        var tooWide: [String] = []
        var black: [String] = []
        for device in (sizeNames.isEmpty ? ["phone", "se", "promax", "ipad"] : sizeNames) {
            let spec = Self.devices[device]!
            Self.device = device; Self.size = spec.0; Self.insets = (spec.1, spec.2)
            if device == "store" {
                // Store set: a believable mid-game player, not test numbers.
                var st = mid
                st.level = 87; st.coins = 3420; st.stars = 9; st.streak = 6
                st.hall = ["carpet": 3, "chandelier": 3, "banners": 2, "window": 2, "armor": 2, "showcase": 1, "fountain": 1, "throne": 1]
                st.eventPoints = 44; st.eventClaimed = 3
                Player.shared.replace(st)
            } else {
                Player.shared.replace(mid)
            }
            for lang in langs {
                Loc.lang = lang
                for (name, view) in screens() where names.isEmpty || names.contains(name) {
                    // One pool per screen: a long run (7 languages × 4 sizes) otherwise keeps every hosting
                    // controller and bitmap alive and the later frames come out black.
                    try autoreleasepool {
                        let host = UIHostingController(rootView: view)
                        if #available(iOS 16.4, *) { host.safeAreaRegions = [] }
                        let width = host.sizeThatFits(in: Self.size).width
                        if width > Self.size.width + 0.5 {
                            tooWide.append("\(name) [\(lang) \(device)]: \(Int(width)) > \(Int(Self.size.width))")
                        }
                        guard let img = snapshot(view, settle: name == "win" || name == "chest" ? 3.2 : 2.2),
                              let data = device == "store" ? img.pngData() : img.jpegData(compressionQuality: 0.75) else { return }
                        if Self.isBlack(img) { black.append("\(name) [\(lang) \(device)]") }
                        let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name)__\(lang)__\(device)." + (device == "store" ? "png" : "jpg"))
                        try data.write(to: url)
                        written += 1
                    }
                }
            }
        }
        XCTAssertTrue(black.isEmpty, "Black frames (capture failed, do not trust this run): " + black.prefix(12).joined(separator: ", "))
        XCTAssertGreaterThan(written, 0)
        if !tooWide.isEmpty {
            let report = tooWide.joined(separator: "\n")
            try? report.write(to: URL(fileURLWithPath: dir).appendingPathComponent("_too_wide.txt"), atomically: true, encoding: .utf8)
            XCTFail("Content wider than the window:\n" + report)
        }
    }

    /// A capture that failed is one flat black picture: sample it at 8×8 and look for any light.
    private static func isBlack(_ img: UIImage) -> Bool {
        var px = [UInt8](repeating: 0, count: 8 * 8 * 4)
        guard let cg = img.cgImage,
              let ctx = CGContext(data: &px, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 32,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 8, height: 8))
        return !stride(from: 0, to: px.count, by: 4).contains { Int(px[$0]) + Int(px[$0 + 1]) + Int(px[$0 + 2]) > 24 }
    }

    private static var warm = false

    private func snapshot<V: View>(_ view: V, settle: TimeInterval) -> UIImage? {
        let frame = CGRect(origin: .zero, size: Self.size)
        let window: UIWindow
        if let w = Self.captureWindow {
            window = w
        } else if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene); Self.captureWindow = window
        } else {
            window = UIWindow(frame: frame); Self.captureWindow = window
        }
        window.frame = frame
        let root = view
            .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: Self.insets.top) }
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: Self.insets.bottom) }
            .frame(width: Self.size.width, height: Self.size.height)
        let host = UIHostingController(rootView: root)
        if #available(iOS 16.4, *) { host.safeAreaRegions = [] }
        host.view.frame = frame
        window.rootViewController = host
        window.isHidden = false
        host.view.layoutIfNeeded()
        // The first shot of a run is on a cold simulator: give popups and fades extra time.
        RunLoop.main.run(until: Date().addingTimeInterval(settle + (Self.warm ? 0 : 3)))
        Self.warm = true
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = Self.device == "store" ? 3 : 1.5
        let img = UIGraphicsImageRenderer(size: Self.size, format: fmt).image { ctx in
            if !host.view.drawHierarchy(in: frame, afterScreenUpdates: true) { host.view.layer.render(in: ctx.cgContext) }
        }
        window.rootViewController = nil
        return img
    }
}
