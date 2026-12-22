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
        // Sizes from the round-11 bot runs: the old 294 pearls were one evening of play, the old 50 triples three levels.
        "exp_cost_base": 36,       // pearls per step = base + step / 2 (1 044 in all: day 13 at 8 levels a day, day 6 at 20)
        "race_goal": 150,          // triples to finish the weekend race (about one ordinary day of play)
        "race_bot_min_h": 12, "race_bot_max_h": 48,
        "race_fast_min_m": 48, "race_fast_max_m": 150,   // the one quick rival, minutes for the whole goal
        "sup_goal_triples": 150, "sup_goal_wins": 15, "sup_goal_stars3": 8, "sup_goal_clean": 5,
        "sup_task_coins": 60, "sup_chest_coins": 200,
        "album_chest_coins": 600,  // album chest bought with coins instead of stars
        // Pity: after failed attempts at one level the dragon sleeps deeper. Extra noise room =
        // min(pity_max, pity_step × (attempt − pity_from)): +2 on the third try, +4 on the fourth, +6 from the fifth.
        "pity_from": 2, "pity_step": 2, "pity_max": 6,
"hoard_min_level": 20, "hoard_base": 400, "hoard_step": 150,   // dragon's hoard: rank r costs base + step × r coins
                "lullaby_per_attempt": 2,  // lullabies allowed in one attempt (the hoard is the coin sink, so a level cannot be bought with coins alone)
    ]

    /// Allowed range for every key: a typo in the console can't make a goal of 0 or a price of a million.
    static let ranges: [String: ClosedRange<Int>] = [
        "noise_extra": -4...10, "noise_extra_after_60": -4...10,
        "continue_1": 50...5000, "continue_2": 50...5000, "continue_3": 50...5000,
        "offer_min_level": 1...600, "daily_coins_x": 1...5, "win_coins_bonus": 0...200, "event_on": 0...1,
        "free_rescue_until": 0...600, "exp_on": 0...1, "sup_on": 0...1, "race_on": 0...1,
        "exp_min_level": 1...600, "sup_min_level": 1...600, "race_min_level": 1...600,
        "exp_cost_base": 2...200, "race_goal": 10...1000,
        "race_bot_min_h": 4...71, "race_bot_max_h": 5...72, "race_fast_min_m": 10...600, "race_fast_max_m": 11...900,
        "sup_goal_triples": 10...1000, "sup_goal_wins": 1...100, "sup_goal_stars3": 1...100, "sup_goal_clean": 1...100,
        "pity_from": 1...50, "pity_step": 0...5, "pity_max": 0...12, "lullaby_per_attempt": 1...99,
        "hoard_min_level": 1...600, "hoard_base": 100...10000, "hoard_step": 0...2000,
        "sup_task_coins": 0...1000, "sup_chest_coins": 0...5000, "album_chest_coins": 100...10000,
    ]
    static func clamp(_ key: String, _ v: Int) -> Int {
        guard let r = ranges[key] else { return v }
        return min(r.upperBound, max(r.lowerBound, v))
    }

    /// Shipped text defaults: real Lunar New Year weeks (2027-02-06, 2028-01-26).
    static let stringDefaults: [String: String] = [
        "event_calendar": "2027-W05:ev_lunar,2028-W04:ev_lunar",
        "event_steps": "10,22,38,58,80",   // stars for the five steps of the weekly event (8 levels a day gets there on day 5)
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
            if v.source != .static { return clamp(key, v.numberValue.intValue) }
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
