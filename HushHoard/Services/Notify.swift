//
//  Notify.swift
//  Local reminders only (no server, no tracking): one a day at 19:00 when the daily gift is waiting.
//  Asked once, after the 4th level, when the player is back in the hall.
//

import Foundation
import UserNotifications

/// Counts reminder taps (notify_open) so each reminder line can be judged by how many players it brings back.
final class NotifyTaps: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotifyTaps()
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        let kind = response.notification.request.content.userInfo["kind"] as? String ?? "unknown"
        DispatchQueue.main.async { Track.log("notify_open", ["kind": kind, "level": Player.shared.save.level]) }
        done()
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent n: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([])   // never interrupt a level that is being played
    }
}

enum Notify {
    static func ask() {
        guard !Services.isTesting else { return }
        Player.shared.update { $0.notifyAsked = true }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { ok, _ in
            Track.log("notify_permission", ["granted": ok ? 1 : 0])
            if ok { DispatchQueue.main.async { schedule() } }
        }
    }

    /// Evenings 0/1/2/4/6/9/13 days ahead at 19:00, each with its own line (gift, event, hall, dragon, comeback).
    static func schedule() {
        guard Player.shared.save.notifyAsked, !Services.isTesting else { return }
        let c = UNUserNotificationCenter.current()
        c.removeAllPendingNotificationRequests()
        let cal = Calendar.current
        let p = Player.shared
        let claimedToday = !p.dailyReady
        let hallReady = p.nextHallStep.map { p.save.stars >= $0.cost } ?? false
        // Live layers first: race start on Friday, quest ending with steps left. They take that evening.
        var special: [(Date, String)] = []
        let now = Date(), day0 = LiveClock.day(now), wd = day0 % 7
        if p.save.level >= Race.minLevel, RC.int("race_on") == 1 {
            let fri = LiveClock.start(ofDay: day0 - wd + 4 + (wd >= 4 ? 7 : 0))
            special.append((cal.date(bySettingHour: 19, minute: 0, second: 0, of: fri) ?? fri, "notify_race"))
        }
        if p.expOn, p.live().expStep < Expedition.steps {
            let last = Expedition.end(now).addingTimeInterval(-86_400)
            special.append((cal.date(bySettingHour: 19, minute: 0, second: 0, of: last) ?? last, "notify_exp"))
        }
        if p.supOn, !p.live().supChest, p.live().supProg.contains(where: { $0 > 0 }) {   // only when the player started the tasks
            let last = Supplies.end(now).addingTimeInterval(-6 * 3600)   // 18:00 on the last day
            special.append((last, "notify_sup"))
        }
        if p.eventOn, p.eventPoints > 0, p.eventClaimed < Event.steps.count {
            let sun = LiveClock.start(ofDay: day0 - wd + 6)   // Sunday: last day of the weekly event
            special.append((cal.date(bySettingHour: 19, minute: 0, second: 0, of: sun) ?? sun, "notify_event_end"))
        }
        special = special.filter { $0.0 > now }
        // At most one reminder an evening: the first live reminder of a day wins.
        var days = Set<DateComponents>()
        special = special.filter { days.insert(cal.dateComponents([.year, .month, .day], from: $0.0)).inserted }
        for (i, (date, key)) in special.enumerated() {
            let content = UNMutableNotificationContent()
            content.title = L("notify_title"); content.body = L(key); content.sound = .default
            content.userInfo = ["kind": key]
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            c.add(UNNotificationRequest(identifier: "hush_live_\(i)", content: content,
                                        trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }
        for (k, d) in [0, 1, 2, 4, 6, 9, 13].enumerated() {
            guard var day = cal.date(byAdding: .day, value: d, to: Date()) else { continue }
            day = cal.date(bySettingHour: 19, minute: 0, second: 0, of: day) ?? day
            if day <= Date() || (d == 0 && claimedToday) { continue }
            if special.contains(where: { cal.isDate($0.0, inSameDayAs: day) }) { continue }
            let key: String
            switch k {
            case 0, 1: key = "notify_gift"
            case 2: key = p.eventOn ? "notify_event" : "notify_gift"
            case 3: key = hallReady ? "notify_hall" : "notify_dragon"
            case 5: key = p.eventOn ? "notify_event" : "notify_dragon"
            default: key = "notify_back"
            }
            let content = UNMutableNotificationContent()
            content.title = L("notify_title")
            content.body = L(key)
            content.sound = .default
            content.userInfo = ["kind": key]
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: day)
            c.add(UNNotificationRequest(identifier: "hush_\(d)", content: content,
                                        trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }
    }
}
