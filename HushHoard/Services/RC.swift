//
//  RC.swift
//  Firebase Remote Config: balance knobs that can be tuned (and A/B tested) without an update.
//  Defaults below are the shipped balance; fetched values apply from the next launch screen on.
//

import Foundation
#if canImport(FirebaseRemoteConfig)
import FirebaseRemoteConfig
#endif

enum RC {
    static let defaults: [String: Int] = [
        "noise_extra": 0,          // added to every level's noise limit
        "noise_extra_after_60": 0, // extra slack only from level 61 on
        "continue_1": 250, "continue_2": 500, "continue_3": 900,
        "offer_min_level": 6,      // starter chest offer starts here
        "daily_coins_x": 1,        // multiplier for coin days of the daily gift
        "win_coins_bonus": 0,      // flat bonus on every win
        "event_on": 1,             // weekly event switch
        // Live layers (switches, unlock levels, pacing, rewards)
        "free_rescue_until": 40,   // free lullaby/helper on levels up to this (and on the 5 levels before each boss)
        "exp_on": 1, "sup_on": 1, "race_on": 1,
        "exp_min_level": 14, "sup_min_level": 8, "race_min_level": 20,
        "exp_cost_base": 6,        // pearls per step = base + step / 2
        "race_goal": 50,           // triples to finish the weekend race
        "race_bot_min_h": 10, "race_bot_max_h": 40,
        "sup_task_coins": 60, "sup_chest_coins": 200,
        "album_chest_coins": 600,  // album chest bought with coins instead of stars
    ]

    /// Shipped text defaults: real Lunar New Year weeks (2027-02-06, 2028-01-26).
    static let stringDefaults: [String: String] = [
        "event_calendar": "2027-W05:ev_lunar,2028-W04:ev_lunar",
    ]

    /// A text value set in the console (default when not set), e.g. event_theme = "ev_lunar" to force this week's theme.
    static func string(_ key: String) -> String {
        #if canImport(FirebaseRemoteConfig)
        if Services.firebaseOn {
            let v = RemoteConfig.remoteConfig().configValue(forKey: key)
            if v.source != .static { return v.stringValue }
        }
        #endif
        return stringDefaults[key] ?? ""
    }

    static func int(_ key: String) -> Int {
        #if canImport(FirebaseRemoteConfig)
        if Services.firebaseOn {
            let v = RemoteConfig.remoteConfig().configValue(forKey: key)
            if v.source != .static { return v.numberValue.intValue }
        }
        #endif
        return defaults[key] ?? 0
    }

    static func start() {
        #if canImport(FirebaseRemoteConfig)
        guard Services.firebaseOn else { return }
        let rc = RemoteConfig.remoteConfig()
        let s = RemoteConfigSettings()
        s.minimumFetchInterval = 3600
        rc.configSettings = s
        rc.setDefaults(defaults.mapValues { NSNumber(value: $0) })
        rc.fetchAndActivate { _, _ in }
        #endif
    }

    /// Level with live noise tuning applied.
    static func tuned(_ d: LevelDef) -> LevelDef {
        let extra = int("noise_extra") + (d.number > 60 ? int("noise_extra_after_60") : 0)
        guard extra != 0 else { return d }
        return LevelDef(number: d.number, rows: d.rows, cols: d.cols, shelves: d.shelves,
                        noise: max(6, d.noise + extra), chapter: d.chapter)
    }
}
