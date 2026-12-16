//
//  Player.swift
//  The save: level, coins, stars, boosters, the treasure hall. JSON in UserDefaults,
//  mirrored to Firestore by Cloud (players/{uid}) for future clans.
//

import Foundation
import Combine

struct PlayerSave: Codable, Equatable {
    var level = 1
    var coins = 100
    var stars = 0
    var boosters: [String: Int] = ["undo": 3, "shuffle": 2, "lullaby": 1]
    /// Treasure hall: stage 0…3 of each object (0 = ruined, not shown).
    var hall: [String: Int] = [:]
    var sound = true
    var music = true
    var firstWinSeen = false
}

/// The treasure hall meta: 8 objects × 3 stages, paid with stars from wins.
enum Hall {
    static let objects = ["carpet", "chandelier", "banners", "window", "armor", "showcase", "fountain", "throne"]
    static let stages = 3
    static func cost(_ obj: String, stage: Int) -> Int { [1, 2, 3][min(2, stage)] }
    /// Hoard pile under the dragon grows with the whole hall.
    static func hoardImage(totalStages: Int) -> String { "hoard_\(min(4, 1 + totalStages / 6))" }
}

final class Player: ObservableObject {
    static let shared = Player()

    @Published private(set) var save: PlayerSave
    private let key: String
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard, key: String = "hush.save.v1") {
        self.defaults = defaults
        self.key = key
        if let d = defaults.data(forKey: key), let s = try? JSONDecoder().decode(PlayerSave.self, from: d) {
            save = s
        } else {
            save = PlayerSave()
        }
    }

    func update(_ f: (inout PlayerSave) -> Void) {
        var s = save
        f(&s)
        guard s != save else { return }
        save = s
        if let d = try? JSONEncoder().encode(s) { defaults.set(d, forKey: key) }
    }

    func replace(_ s: PlayerSave) { update { $0 = s } }

    // MARK: results

    static func winCoins(level: Int, noiseLeftFraction: Double) -> Int {
        10 + min(20, level / 5) + Int((noiseLeftFraction * 10).rounded())
    }

    func win(level: Int, coins: Int) {
        update { s in
            if level == s.level { s.level += 1 }
            s.stars += 1
            s.coins += coins
        }
        Cloud.shared.push()
    }

    func booster(_ id: String) -> Int { save.boosters[id] ?? 0 }

    func useBooster(_ id: String) -> Bool {
        guard booster(id) > 0 else { return false }
        update { $0.boosters[id, default: 0] -= 1 }
        return true
    }

    /// Buy one booster for coins.
    func buyBooster(_ id: String, price: Int) -> Bool {
        guard save.coins >= price else { return false }
        update { s in s.coins -= price; s.boosters[id, default: 0] += 1 }
        return true
    }

    // MARK: hall

    func stage(_ obj: String) -> Int { save.hall[obj] ?? 0 }
    var hallStagesTotal: Int { Hall.objects.reduce(0) { $0 + stage($1) } }

    /// The next object to restore (in the fixed order) and its cost, nil when the hall is done.
    var nextHallStep: (obj: String, stage: Int, cost: Int)? {
        for st in 0..<Hall.stages {
            for o in Hall.objects where stage(o) == st {
                return (o, st + 1, Hall.cost(o, stage: st))
            }
        }
        return nil
    }

    @discardableResult
    func restoreNext() -> String? {
        guard let n = nextHallStep, save.stars >= n.cost else { return nil }
        update { s in
            s.stars -= n.cost
            s.hall[n.obj] = n.stage
        }
        Cloud.shared.push()
        return n.obj
    }
}
