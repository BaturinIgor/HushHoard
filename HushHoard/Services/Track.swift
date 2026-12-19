//
//  Analytics.swift
//  Firebase Analytics events. Without Firebase (tests, no plist) every call is a no-op.
//  Event list: docs/analytics_events.md
//

import Foundation
#if canImport(FirebaseCore)
import FirebaseCore
#endif
#if canImport(FirebaseAnalytics)
import FirebaseAnalytics
#endif
#if canImport(FirebaseCrashlytics)
import FirebaseCrashlytics
#endif

enum Services {
    /// True once FirebaseApp.configure() ran (plist present, not a unit-test host).
    static private(set) var firebaseOn = false

    static var isTesting: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }

    static func configure() {
        #if canImport(FirebaseCore)
        guard !isTesting, !firebaseOn,
              Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil
                || Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist", inDirectory: "Secrets") != nil
        else { return }
        if let p = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist")
                ?? Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist", inDirectory: "Secrets"),
           let opts = FirebaseOptions(contentsOfFile: p) {
            FirebaseApp.configure(options: opts)
            firebaseOn = true
            BuildTypeLabel.apply()
            // Consent mode v2: ad signals stay off until the Google consent form allows ads.
            consent(ads: false)
        }
        #endif
    }

    /// Consent mode v2. Game analytics (levels, funnels) are always on; ad storage and ad personalisation
    /// only after the UMP form says ads may be requested.
    static func consent(ads: Bool) {
        #if canImport(FirebaseAnalytics)
        guard firebaseOn else { return }
        // Where GDPR applies, both follow the player's answer in the Google form (TCF purpose 1 = storage).
        let d = UserDefaults.standard
        // Until the form has run once (no TCF data yet), everything stays denied.
        let known = ads || d.object(forKey: "IABTCF_gdprApplies") != nil
        let gdpr = d.integer(forKey: "IABTCF_gdprApplies") == 1
        let p = Array(d.string(forKey: "IABTCF_PurposeConsents") ?? "")
        func purpose(_ n: Int) -> Bool { !gdpr || (p.count >= n && p[n - 1] == "1") }
        let storage = known && purpose(1)
        let ad: ConsentStatus = ads && storage ? .granted : .denied
        let userData: ConsentStatus = ads && storage && purpose(7) ? .granted : .denied
        // Ads are always non-personalised (npa=1), so ad personalisation is never granted.
        Analytics.setConsent([.analyticsStorage: storage ? .granted : .denied, .adStorage: ad, .adUserData: userData, .adPersonalization: .denied])
        #endif
    }
}

enum Track {
    static func log(_ name: String, _ params: [String: Any] = [:]) {
        #if canImport(FirebaseAnalytics)
        guard Services.firebaseOn else { return }
        FirebaseAnalytics.Analytics.logEvent(name, parameters: params.isEmpty ? nil : params)
        #endif
    }

    static func setUser(_ key: String, _ value: String) {
        #if canImport(FirebaseAnalytics)
        guard Services.firebaseOn else { return }
        FirebaseAnalytics.Analytics.setUserProperty(value, forName: key)
        #endif
    }

    static func breadcrumb(_ text: String) {
        #if canImport(FirebaseCrashlytics)
        guard Services.firebaseOn else { return }
        Crashlytics.crashlytics().log(text)
        #endif
    }

    // MARK: game events (names ≤ 40 chars, params ≤ 25)

    static func levelStart(_ n: Int, items: Int, noise: Int) {
        log("level_start", ["level": n, "items": items, "noise_max": noise])
        breadcrumb("level_start \(n)")
    }
    static func levelEnd(_ n: Int, result: String, moves: Int, noise: Int, boosters: Int, seconds: Int) {
        log("level_end", ["level": n, "result": result, "moves": moves, "noise": noise, "boosters_used": boosters, "seconds": seconds])
        if result == "win" { log("level_win", ["level": n]) }
    }
    static func booster(_ id: String, level: Int) { log("booster_use", ["booster": id, "level": level]) }
    static func hall(_ obj: String, stage: Int, stars: Int) { log("hall_restore", ["object": obj, "stage": stage, "stars_spent": stars]) }
    static func spend(_ currency: String, _ amount: Int, on item: String) {
        log("spend_virtual_currency", ["virtual_currency_name": currency, "value": amount, "item_name": item])
    }
    static func earn(_ currency: String, _ amount: Int, from source: String) {
        log("earn_virtual_currency", ["virtual_currency_name": currency, "value": amount, "source": source])
    }
    static func screen(_ name: String) { log("screen_view", ["screen_name": name, "screen_class": name]) }
    static func soonTap(_ feature: String) { log("soon_tap", ["feature": feature]) }
    static func ad(_ event: String, placement: String) { log("ad_" + event, ["placement": placement]) }
}
