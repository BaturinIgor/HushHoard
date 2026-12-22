//
//  HushHoardApp.swift
//

import SwiftUI
import UserNotifications
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Services.configure()
        UNUserNotificationCenter.current().delegate = NotifyTaps.shared
        return true
    }
}

@main
struct HushHoardApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                // The App Store event card opens "hushhoard://event": the event popup, shown as soon as the hall is on screen.
                .onOpenURL { url in
                    guard url.scheme == "hushhoard", url.host == "event" else { return }
                    Track.log("deeplink_event", [:])
                    Router.shared.openEvent()
                }
                .task {
                    Track.log("app_open", ["level": Player.shared.save.level])
                    Player.shared.settlePending()
                    Track.userProps()
                    Cloud.shared.push()   // held back until the consent answer is known (Cloud.allowed)
                    Store.shared.start()
                    Sound.shared.warmUp()
                    if !Services.isTesting {
                        CloudSave.start()
                        // A save restored from iCloud after a reinstall: don't start in the tutorial.
                        if Router.shared.screen == .level(1), Player.shared.save.level > 1 { Router.shared.go(.hall) }
                        GC.start(); Ads.shared.bootstrap(); RC.start()
                    }
                }
        }
        .onChange(of: phase) { p in
            if p != .active { Player.shared.flush() }
            if p == .background { Cloud.shared.flush(); Notify.schedule() }
            if p == .active, !Services.isTesting { Ads.shared.bootstrap() }
        }
    }
}

/// Which screen is on top. Screens change with a plain fade (lesson from Жуки: no slides, no system navigation).
enum Screen: Equatable {
    case hall
    case level(Int)
}

/// Popups that can open over any screen.
enum Sheet: Equatable { case shop, starter, daily, settings, chapters, album, event, rescue, notify, expedition, supplies, race }

final class Router: ObservableObject {
    static let shared = Router()
    @Published var screen: Screen = Player.shared.save.level <= 1 ? .level(1) : .hall
    @Published var toast: String?
    @Published var popup: Sheet?
    /// Bumped by replay() so the same level number builds a fresh session.
    @Published var round = 0

    func replay(_ n: Int) {
        Track.log("level_retry", ["level": n])
        withAnimation(.easeInOut(duration: 0.35)) { round += 1; screen = .level(n) }
    }

    /// A deep link waiting for the hall (first launch and mid-level: it opens when the player gets there).
    var pendingEvent = false
    func openEvent() { pendingEvent = true; takeDeepLink() }
    func takeDeepLink() {
        guard pendingEvent, screen == .hall else { return }
        pendingEvent = false
        show(.event)   // the popup itself says "opens at level 8" to a new player
    }

    func show(_ s: Sheet?) {
        if let s { Track.screen("\(s)") }
        withAnimation(.easeInOut(duration: 0.25)) { popup = s }
    }

    /// The starter chest offer, at most once a day, from level 6 on, until it is bought.
    func maybeOffer(minLevel: Int = RC.int("offer_min_level")) {
        let p = Player.shared
        guard p.save.level >= minLevel, !p.save.starterBought, p.save.offerShownDay != Daily.today(), popup == nil else { return }
        p.update { $0.offerShownDay = Daily.today() }
        show(.starter)
    }
    private var toastTask: Task<Void, Never>?

    func go(_ s: Screen) {
        switch s {
        case .hall: Track.screen("hall")
        case .level(let n): Track.screen("level"); _ = n
        }
        withAnimation(.easeInOut(duration: 0.35)) { screen = s }
    }

    func soon(_ feature: String) {
        Track.soonTap(feature)
        say(L("soon"))
    }

    func say(_ text: String) {
        toastTask?.cancel()
        withAnimation(.easeOut(duration: 0.2)) { toast = text }
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.3)) { self.toast = nil }
        }
    }
}

struct RootView: View {
    @StateObject private var router = Router.shared
    @ObservedObject private var store = Store.shared
    @State private var splash = !Services.isTesting

    var body: some View {
        ZStack {
            Color(red: 0.10, green: 0.08, blue: 0.07).ignoresSafeArea()
            switch router.screen {
            case .hall:
                HallView().transition(.opacity)
            case .level(let n):
                LevelScreen(level: n).id("\(n)-\(router.round)").transition(.opacity)
            }
            if let p = router.popup {
                Group {
                    switch p {
                    case .shop: ShopPopup { router.show(nil) }
                    case .starter: StarterOffer { router.show(nil) }
                    case .daily: DailyPopup { router.show(nil) }
                    case .settings: SettingsPopup { router.show(nil) }
                    case .chapters: ChaptersPopup { router.show(nil) }
                    case .album: AlbumPopup { router.show(nil) }
                    case .event: EventPopup { router.show(nil) }
                    case .rescue: RescueOffer { router.show(nil) }
                    case .notify: NotifyAsk { router.show(nil) }
                    case .expedition: ExpeditionPopup { router.show(nil) }
                    case .supplies: SuppliesPopup { router.show(nil) }
                    case .race: RacePopup { router.show(nil) }
                    }
                }
                .id(p)
                .transition(.opacity)
                .zIndex(80)
            }
            if let g = store.granted {
                RewardPopup(art: g.item.art, coins: g.coins, boosters: g.item.boosters) {
                    withAnimation(.easeInOut(duration: 0.25)) { store.granted = nil }
                }
                .transition(.opacity)
                .zIndex(90)
            }
            JuiceLayer().zIndex(95)
            if let t = router.toast {
                VStack {
                    Spacer()
                    Toast(text: t).padding(.bottom, 140)
                }
                .transition(.opacity)
                .allowsHitTesting(false)
                .zIndex(100)
            }
            if splash {
                ZStack {
                    Backdrop("bg_cave")
                    Color.black.opacity(0.35).ignoresSafeArea()
                    GeometryReader { g in
                        Sprite("logo").frame(width: min(g.size.width - 32, 520))
                            .position(x: g.size.width / 2, y: g.size.height * 0.42)
                    }
                }
                .transition(.opacity)
                .zIndex(200)
                .onAppear {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                        withAnimation(.easeInOut(duration: 0.5)) { splash = false }
                    }
                }
            }
        }
    }
}

/// Small plate with one line of text.
struct Toast: View {
    let text: String
    var body: some View {
        ZStack {
            Stretch("plate", cap: 0.3)
            GameText(text, size: 16, lines: 2).frame(width: 250)
        }
        .frame(width: 290, height: 58)
    }
}
