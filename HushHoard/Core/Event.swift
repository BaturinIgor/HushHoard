//
//  Event.swift
//  Weekly treasure event: every week (Mon–Sun, local time) has a theme. Stars won in any level that week
//  fill a 5-step track. The last step gives that theme's level background, which can't be bought.
//

import Foundation

enum Event {
    struct Step { let need: Int; let coins: Int; let boosters: [String: Int]; let bg: Bool }
    private static let prizes: [(coins: Int, boosters: [String: Int], bg: Bool)] = [
        (80, [:], false), (0, ["undo": 1, "shuffle": 1], false), (200, [:], false), (0, ["lullaby": 2], false), (300, [:], true),
    ]
    static let defaultNeeds = [10, 22, 38, 58, 80]
    /// Stars for each step: the console key "event_steps" ("10,22,38,58,80"), used only when it is five rising numbers.
    static func needs(_ text: String) -> [Int] {
        let v = text.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        guard v.count == prizes.count, v[0] >= 1, v.last! <= 999, zip(v, v.dropFirst()).allSatisfy({ $0 < $1 }) else { return defaultNeeds }
        return v
    }
    static var steps: [Step] {
        let n = needs(RC.string("event_steps"))
        return prizes.indices.map { Step(need: n[$0], coins: prizes[$0].coins, boosters: prizes[$0].boosters, bg: prizes[$0].bg) }
    }
    static let themes = ["ev_newyear", "ev_valentine", "ev_spring", "ev_summer", "ev_halloween", "ev_lunar"]
    static let minLevel = 8

    private static var cal: Calendar { var c = Calendar(identifier: .iso8601); c.timeZone = .current; return c }

    /// Week number for comparisons ("2026-W51" → 2026·53 + 51), -1 when empty.
    static func index(_ w: String) -> Int {
        let p = w.split(separator: "-")
        guard p.count == 2, let y = Int(p[0]), let n = Int(p[1].dropFirst()) else { return -1 }
        return y * 53 + n
    }

    /// "2026-W51"
    static func week(_ d: Date = Date()) -> String {
        let c = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: d)
        return String(format: "%04d-W%02d", c.yearForWeekOfYear ?? 0, c.weekOfYear ?? 0)
    }

    /// Theme by the real calendar (the week's Thursday decides the month).

    /// Holiday themes only around the holiday; other weeks rotate the season's themes, so no theme runs
    /// for months. Remote Config "event_theme" overrides the week (e.g. the real Lunar New Year date).
    /// Themes with their own 3:1 banner art (prompts 89–94); others show the level background.
    static let bannered: Set<String> = Set(themes)
    static var banner: String { let t = theme(); return bannered.contains(t) ? "banner_" + t : "bg_" + t }

    static func theme(_ d: Date = Date()) -> String {
        let forced = RC.string("event_theme")
        if themes.contains(forced) { return forced }
        // Remote Config "event_calendar": "2027-W05:ev_lunar,2026-W51:ev_newyear" pins exact weeks (real holiday dates).
        let wkId = week(d)
        for pair in RC.string("event_calendar").split(separator: ",") {
            let kv = pair.split(separator: ":")
            if kv.count == 2, kv[0].trimmingCharacters(in: .whitespaces) == wkId {
                let t = kv[1].trimmingCharacters(in: .whitespaces)
                if themes.contains(t) { return t }
            }
        }
        let thu = cal.dateInterval(of: .weekOfYear, for: d).map { $0.start.addingTimeInterval(3.5 * 86_400) } ?? d
        let m = cal.component(.month, from: thu), day = cal.component(.day, from: thu)
        let wk = cal.component(.weekOfYear, from: thu)
        if (m == 12 && day >= 11) || (m == 1 && day <= 8) { return "ev_newyear" }
        if m == 2 && (8...16).contains(day) { return "ev_valentine" }
        if (m == 10 && day >= 20) || (m == 11 && day <= 2) { return "ev_halloween" }
        let pool: [String]
        switch m {
        case 3, 4, 5: pool = ["ev_spring", "ev_lunar", "ev_spring", "ev_valentine"]
        case 6, 7, 8: pool = ["ev_summer", "ev_spring", "ev_summer", "ev_lunar"]
        case 9, 10: pool = ["ev_summer", "ev_halloween", "ev_lunar"]
        case 11: pool = ["ev_lunar", "ev_summer"]
        default: pool = ["ev_lunar", "ev_spring", "ev_valentine"]
        }
        return pool[wk % pool.count]
    }

    static func daysLeft(_ d: Date = Date()) -> Int {
        guard let end = cal.dateInterval(of: .weekOfYear, for: d)?.end else { return 0 }
        return max(1, Int(ceil(end.timeIntervalSince(d) / 86_400)))
    }
}

extension Player {
    var eventOn: Bool { save.level >= Event.minLevel && RC.int("event_on") == 1 }

    /// Stars collected in this week's event (0 when the stored week is an old one).
    var eventPoints: Int { save.eventWeek == Event.week() ? save.eventPoints : 0 }
    var eventClaimed: Int { save.eventWeek == Event.week() ? save.eventClaimed : 0 }
    var eventClaimable: Bool { eventOn && eventClaimed < Event.steps.count && eventPoints >= Event.steps[eventClaimed].need }

    func addEventPoints(_ n: Int) {
        guard eventOn, n > 0 else { return }
        _ = settleLive()   // a past week's unclaimed steps are paid before the new week starts
        let wk = Event.week()
        // Clock moved back a little: the newer stored week keeps its points, nothing is reopened.
        // A stored week far in the future (clock was set ahead) is dropped without paying, so the event never jams.
        let ahead = Event.index(save.eventWeek) - Event.index(wk)
        if ahead > 0 && ahead <= 2 { return }
        update { s in
            if s.eventWeek != wk { s.eventWeek = wk; s.eventPoints = 0; s.eventClaimed = 0 }
            s.eventTheme = Event.theme()
            s.eventPoints += n
        }
    }

    /// Steps a past week's stars already earned but the player never claimed (granted by settleLive).
    func settleEvent(_ now: Date = Date()) -> LiveReward? {
        let s0 = save
        guard !s0.eventWeek.isEmpty, s0.eventWeek < Event.week(now) else { return nil }   // only weeks really past (clock back never pays out)
        var r = LiveReward(), bg: String? = nil, i = s0.eventClaimed
        while i < Event.steps.count && s0.eventPoints >= Event.steps[i].need {
            let st = Event.steps[i]; r.coins += st.coins
            for (k, v) in st.boosters { r.boosters[k, default: 0] += v }
            if st.bg { if s0.eventTheme.isEmpty || s0.backgrounds.contains(s0.eventTheme) { r.coins += 500 } else { bg = s0.eventTheme } }
            i += 1
        }
        guard i > s0.eventClaimed else { return nil }
        update { s in
            s.eventClaimed = i   // the week stays stored, so moving the clock back can't reopen it
            if let bg { s.backgrounds.append(bg); s.background = bg }
        }
        guard r.coins > 0 || !r.boosters.isEmpty else { return nil }
        Track.log("event_settle", ["coins": r.coins, "bg": bg ?? ""])
        return r
    }

    /// Claims the next step; returns it.
    func claimEvent() -> Event.Step? {
        guard eventClaimable else { return nil }
        let step = Event.steps[eventClaimed], theme = Event.theme()
        update { s in
            s.eventClaimed += 1
            s.coins += step.coins
            for (k, v) in step.boosters { s.boosters[k, default: 0] += v }
            if step.bg {
                if s.backgrounds.contains(theme) { s.coins += 500 }   // already owned: gold instead
                else { s.backgrounds.append(theme); s.background = theme }
            }
        }
        Track.log("event_claim", ["step": eventClaimed, "theme": theme, "points": eventPoints, "week": Event.week()])
        return step
    }
}
