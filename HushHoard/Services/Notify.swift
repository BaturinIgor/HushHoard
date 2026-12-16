//
//  Notify.swift
//  Local reminders only (no server, no tracking): one a day at 19:00 when the daily gift is waiting.
//  Asked once, after the 4th level, when the player is back in the hall.
//

import Foundation
import UserNotifications

enum Notify {
    static func ask() {
        guard !Services.isTesting else { return }
        Player.shared.update { $0.notifyAsked = true }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in
            Track.log("notify_permission", ["granted": ok ? 1 : 0])
            if ok { DispatchQueue.main.async { schedule() } }
        }
    }

    /// Next 3 evenings at 19:00, skipping today if the gift was already claimed.
    static func schedule() {
        guard Player.shared.save.notifyAsked, !Services.isTesting else { return }
        let c = UNUserNotificationCenter.current()
        c.removeAllPendingNotificationRequests()
        let cal = Calendar.current
        let claimedToday = !Player.shared.dailyReady
        for d in 0..<3 {
            guard var day = cal.date(byAdding: .day, value: d, to: Date()) else { continue }
            day = cal.date(bySettingHour: 19, minute: 0, second: 0, of: day) ?? day
            if day <= Date() || (d == 0 && claimedToday) { continue }
            let content = UNMutableNotificationContent()
            content.title = L("notify_title")
            content.body = L("notify_body")
            content.sound = .default
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: day)
            let req = UNNotificationRequest(identifier: "daily_\(d)", content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
            c.add(req)
        }
    }
}
