//
//  Cloud.swift
//  Player progress in Firestore `players/{uid}` (anonymous auth), written after wins and hall restorations,
//  at most once a minute. Keeps the save for future teams / clans; the game itself runs offline.
//

import Foundation
#if canImport(FirebaseAuth)
import FirebaseAuth
#endif
#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

final class Cloud {
    static let shared = Cloud()
    private var lastWrite = Date.distantPast
    private var pending = false

    /// Where GDPR applies nothing is written before the player has answered the consent form (TCF purpose 1 = storage);
    /// elsewhere writes start once the consent check has finished. Held-back progress goes out with `flush()`.
    static var allowed: Bool {
        let d = UserDefaults.standard
        guard d.object(forKey: "IABTCF_gdprApplies") != nil else { return Ads.shared.started }
        if d.integer(forKey: "IABTCF_gdprApplies") != 1 { return true }
        return (d.string(forKey: "IABTCF_PurposeConsents") ?? "").first == "1"
    }

    func push(force: Bool = false) {
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        guard Services.firebaseOn else { return }
        guard Self.allowed else { pending = true; return }
        guard force || Date().timeIntervalSince(lastWrite) > 60 else { pending = true; return }
        lastWrite = Date()
        pending = false
        let s = Player.shared.save
        let data: [String: Any] = [
            "level": s.level, "stars": s.stars, "coins": s.coins,
            "hall": s.hall, "boosters": s.boosters,
            "updated": FieldValue.serverTimestamp(), "platform": "ios",
            "version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
        ]
        Task {
            do {
                let uid: String
                if let u = Auth.auth().currentUser { uid = u.uid } else { uid = try await Auth.auth().signInAnonymously().user.uid }
                try await Firestore.firestore().collection("players").document(uid).setData(data, merge: true)
            } catch {
                Track.log("cloud_fail", ["error": String(error.localizedDescription.prefix(90))])
            }
        }
        #endif
    }

    /// On going to background: flush a write that was held back.
    func flush() { if pending { push(force: true) } }
}
