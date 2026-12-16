//
//  Event.swift
//  Weekly treasure event: every week (Mon–Sun, local time) has a theme. Stars won in any level that week
//  fill a 5-step track. The last step gives that theme's level background, which can't be bought.
//

import Foundation

enum Event {
    struct Step { let need: Int; let coins: Int; let boosters: [String: Int]; let bg: Bool }
    static let steps: [Step] = [
        Step(need: 5, coins: 80, boosters: [:], bg: false),
        Step(need: 12, coins: 0, boosters: ["undo": 1, "shuffle": 1], bg: false),
        Step(need: 22, coins: 200, boosters: [:], bg: false),
        Step(need: 35, coins: 0, boosters: ["lullaby": 2], bg: false),
        Step(need: 50, coins: 300, boosters: [:], bg: true),
    ]
    static let themes = ["ev_newyear", "ev_valentine", "ev_spring", "ev_summer", "ev_halloween", "ev_lunar"]
    static let minLevel = 8

    private static var cal: Calendar { var c = Calendar(identifier: .iso8601); c.timeZone = .current; return c }

    /// "2026-W51"
    static func week(_ d: Date = Date()) -> String {
        let c = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: d)
        return String(format: "%04d-W%02d", c.yearForWeekOfYear ?? 0, c.weekOfYear ?? 0)
    }

    static func theme(_ d: Date = Date()) -> String {
        let c = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: d)
        let n = (c.yearForWeekOfYear ?? 0) * 53 + (c.weekOfYear ?? 0)
        return themes[n % themes.count]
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
        let wk = Event.week()
        update { s in
            if s.eventWeek != wk { s.eventWeek = wk; s.eventPoints = 0; s.eventClaimed = 0 }
            s.eventPoints += n
        }
    }

    /// Claims the next step; returns it.
    func claimEvent() -> Event.Step? {
        guard eventClaimable else { return nil }
        let step = Event.steps[eventClaimed], theme = Event.theme()
        update { s in
            s.eventClaimed += 1
            s.coins += step.coins
            for (k, v) in step.boosters { s.boosters[k, default: 0] += v }
            if step.bg, !s.backgrounds.contains(theme) { s.backgrounds.append(theme); s.background = theme }
        }
        Track.log("event_claim", ["step": eventClaimed, "theme": theme, "points": eventPoints, "week": Event.week()])
        return step
    }
}
