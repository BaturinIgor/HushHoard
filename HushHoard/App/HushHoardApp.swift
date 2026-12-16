//
//  HushHoardApp.swift
//

import SwiftUI
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Services.configure()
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
                .task {
                    Track.log("app_open", ["level": Player.shared.save.level])
                    Cloud.shared.push(force: true)
                }
        }
        .onChange(of: phase) { p in
            if p == .background { Cloud.shared.flush() }
        }
    }
}

/// Which screen is on top. Screens change with a plain fade (lesson from Жуки: no slides, no system navigation).
enum Screen: Equatable {
    case hall
    case level(Int)
}

final class Router: ObservableObject {
    static let shared = Router()
    @Published var screen: Screen = Player.shared.save.level <= 1 ? .level(1) : .hall
    @Published var toast: String?
    private var toastTask: Task<Void, Never>?

    func go(_ s: Screen) {
        switch s {
        case .hall: Track.screen("hall")
        case .level: Track.screen("level")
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

    var body: some View {
        ZStack {
            Color(red: 0.10, green: 0.08, blue: 0.07).ignoresSafeArea()
            switch router.screen {
            case .hall:
                HallView().transition(.opacity)
            case .level(let n):
                LevelScreen(level: n).id(n).transition(.opacity)
            }
            if let t = router.toast {
                VStack {
                    Spacer()
                    Toast(text: t).padding(.bottom, 140)
                }
                .transition(.opacity)
                .allowsHitTesting(false)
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
            GameText(text, size: 18).padding(.horizontal, 24)
        }
        .frame(width: 290, height: 58)
    }
}
