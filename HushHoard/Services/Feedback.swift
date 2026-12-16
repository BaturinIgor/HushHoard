//
//  Feedback.swift
//  Support mail with diagnostics (so support never has to ask), the system rating sheet only at happy
//  moments (boss win, hall object finished, 5-win streak; never after a loss or right after a purchase,
//  once per version, every 120 days at most), and player-level user properties for analytics.
//

import Foundation
import StoreKit
import UIKit

enum Support {
    static let email = "dawnwell.app+hushhoard@gmail.com"
    static var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?") + " ("
            + (Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?") + ")"
    }
    static var device: String {
        var s = utsname(); uname(&s)
        let raw = withUnsafeBytes(of: &s.machine) { b in String(decoding: b.prefix { $0 != 0 }, as: UTF8.self) }
        return raw.isEmpty ? UIDevice.current.model : raw
    }

    static func open() {
        let p = Player.shared.save
        Track.log("support_open", ["level": p.level])
        let body = L("support_hint") + "\n\n\n---\nApp: \(version)\niOS: \(UIDevice.current.systemVersion)\nDevice: \(device)"
            + "\nLevel: \(p.level)\nCoins: \(p.coins)\nPurchases: \(p.paidCount)\nLanguage: \(Locale.preferredLanguages.first ?? "?")"
        var c = URLComponents()
        c.queryItems = [URLQueryItem(name: "subject", value: "Hush Hoard · \(version)"), URLQueryItem(name: "body", value: body)]
        guard let u = URL(string: "mailto:" + email.replacingOccurrences(of: "+", with: "%2B") + "?" + (c.percentEncodedQuery ?? "")) else { return }
        UIApplication.shared.open(u, options: [:]) { ok in
            if !ok { UIPasteboard.general.string = email; Router.shared.say(L("support_copied")) }
        }
    }
}

enum Review {
    private static let d = UserDefaults.standard
    static var lastPurchase: Date? {
        get { d.object(forKey: "review.lastPurchase") as? Date }
        set { d.set(newValue, forKey: "review.lastPurchase") }
    }

    /// "boss", "hall", "streak5"
    static func happy(_ reason: String) {
        guard !Services.isTesting, Player.shared.save.level >= 12 else { return }
        if let p = lastPurchase, Date().timeIntervalSince(p) < 86_400 { return }
        if let last = d.object(forKey: "review.askedAt") as? Date, Date().timeIntervalSince(last) < 120 * 86_400 { return }
        guard d.string(forKey: "review.version") != Support.version else { return }
        d.set(Date(), forKey: "review.askedAt"); d.set(Support.version, forKey: "review.version")
        Track.log("review_prompt", ["reason": reason, "level": Player.shared.save.level])
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }) {
                SKStoreReviewController.requestReview(in: scene)
            }
        }
    }
}

extension Track {
    /// User properties for segmenting every report: progress bucket, payer, streak, hall, days since install.
    static func userProps() {
        let p = Player.shared.save
        let d = UserDefaults.standard
        if d.object(forKey: "installDate") == nil { d.set(Date(), forKey: "installDate") }
        let days = Int(Date().timeIntervalSince(d.object(forKey: "installDate") as? Date ?? Date()) / 86_400)
        let bucket = p.level <= 10 ? "1-10" : p.level <= 30 ? "11-30" : p.level <= 60 ? "31-60" : p.level <= 120 ? "61-120" : p.level <= 300 ? "121-300" : "300+"
        setUser("level_bucket", bucket)
        setUser("payer", p.paidCount > 0 ? "yes" : "no")
        setUser("starter", p.starterBought ? "yes" : "no")
        setUser("hall_stages", "\(p.hall.values.reduce(0, +))")
        setUser("days_installed", days < 1 ? "0" : days < 3 ? "1-2" : days < 7 ? "3-6" : days < 30 ? "7-29" : "30+")
        setUser("notify", p.notifyAsked ? "asked" : "no")
        let sessions = d.integer(forKey: "sessions") + 1
        d.set(sessions, forKey: "sessions")
        log("session_start", ["level": p.level, "coins": p.coins, "stars": p.stars, "session": sessions, "days": days,
                              "streak": p.streak, "event_points": Player.shared.eventPoints])
    }
}
