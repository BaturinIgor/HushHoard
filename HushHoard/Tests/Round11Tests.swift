//
//  Round11Tests.swift
//  Rules added after review round 11: pity after failed tries, honest album odds, the daily gift
//  against a clock set back, undo after a rescue, a level abandoned in danger.
//

import XCTest
@testable import HushHoard

final class Round11Tests: XCTestCase {
    private func player(level: Int = 1) -> Player {
        let p = Player(defaults: UserDefaults(suiteName: "t\(UUID())")!, key: "k")
        p.update { $0.level = level }
        return p
    }

    func testPityGrowsFromTheThirdTry() {
        XCTAssertEqual(Player.pity(fails: 0, from: 2, step: 2, cap: 6), 0)
        XCTAssertEqual(Player.pity(fails: 1, from: 2, step: 2, cap: 6), 0)
        XCTAssertEqual(Player.pity(fails: 2, from: 2, step: 2, cap: 6), 2)
        XCTAssertEqual(Player.pity(fails: 3, from: 2, step: 2, cap: 6), 4)
        XCTAssertEqual(Player.pity(fails: 30, from: 2, step: 2, cap: 6), 6)
        let p = player(level: 50)
        p.lose(level: 50); p.lose(level: 50)
        XCTAssertEqual(p.pity(level: 50), 2)
        XCTAssertEqual(p.pity(level: 51), 0, "only the level that was failed")
        p.lose(level: 51)
        XCTAssertEqual(p.pity(level: 50), 0, "another level starts its own count")
        p.lose(level: 51)
        XCTAssertEqual(p.pity(level: 51), 2)
        _ = p.win(level: 51, coins: 0, stars: 1)
        XCTAssertEqual(p.save.failCount, 0, "a win clears the count")
    }

    func testPityGivesRoomButNoStars() {
        // One shelf pair where every move is noise: with pity the dragon sleeps past the level's own limit.
        var a = Shelf(); a.front = [Item(id: 1, kind: "x"), Item(id: 2, kind: "y"), nil]
        var b = Shelf(); b.front = [Item(id: 3, kind: "y"), Item(id: 4, kind: "z"), nil]
        var c = Shelf(); c.front = [Item(id: 5, kind: "z"), Item(id: 6, kind: "x"), nil]
        let d = LevelDef(number: 1, rows: 1, cols: 3, shelves: [a, b, c], noise: 3, chapter: 0)
        func noisy(_ s: GameSession) {
            // x from shelf 0 to shelf 1, then back: two moves, no triple, +2 noise.
            s.move(Slot(shelf: 0, pos: 0), to: 1)
            if s.state == .playing { s.move(Slot(shelf: 1, pos: 2), to: 0) }
        }
        let plain = GameSession(def: d)
        noisy(plain); noisy(plain)
        XCTAssertEqual(plain.state, .woke, "limit 3: the third noisy move wakes the dragon")
        let kind = GameSession(def: d, pity: 4)
        XCTAssertEqual(kind.maxNoise, 7)
        noisy(kind); noisy(kind)
        XCTAssertEqual(kind.state, .playing, "four noisy moves fit under 3 + 4")
        XCTAssertEqual(kind.stars, 1, "stars are judged against the level's own limit")
    }

    func testAlbumFirstCardIsNewWhileAnyIsMissing() {
        let p = player(level: 30)   // two chapters open
        let open = Chapters.all.prefix(p.unlockedChapters).flatMap { $0.kinds }
        p.update { $0.stars = Album.chestCost * 400 }
        var chests = 0
        while Set(open).contains(where: { !p.owned($0) }) {
            guard let o = p.openChest(seed: UInt64(chests) &* 7919 &+ 3) else { return XCTFail("ran out of stars") }
            XCTAssertTrue(o.newCards.contains(o.cards[0]), "chest \(chests): the first card must be new")
            chests += 1
            if chests > open.count { return XCTFail("more chests than cards: the guarantee does not hold") }
        }
        XCTAssertLessThanOrEqual(chests, open.count)
    }

    func testAlbumSharesMatchTheOddsShown() {
        // Cards 2 and 3 of a chest: `newestShare` % from the newest chapter, the rest from any open chapter.
        let p = player(level: 70)   // four chapters open
        let n = p.unlockedChapters
        XCTAssertGreaterThanOrEqual(n, 3)
        let newest = Set(Chapters.all[n - 1].kinds)
        p.update { s in
            s.stars = Album.chestCost * 5000
            for ch in Chapters.all.prefix(n) { for k in ch.kinds { s.cards[k] = 1 } }   // album full: no guaranteed card
        }
        var fromNewest = 0, total = 0
        for i in 0..<4000 {
            guard let o = p.openChest(seed: UInt64(i) &* 104_729 &+ 11) else { return XCTFail("ran out of stars") }
            for k in o.cards { total += 1; if newest.contains(k) { fromNewest += 1 } }
        }
        let expected = Double(Album.newestShare) / 100 + (1 - Double(Album.newestShare) / 100) / Double(n)
        XCTAssertEqual(Double(fromNewest) / Double(total), expected, accuracy: 0.02)
    }

    func testDailyGiftIgnoresAClockSetBack() {
        let p = player()
        XCTAssertTrue(p.dailyReady)
        XCTAssertNotNil(p.claimDaily())
        XCTAssertFalse(p.dailyReady)
        p.update { $0.dailyLast = "2999-01-01" }   // as if today were long before the last claim
        XCTAssertFalse(p.dailyReady, "an earlier date gives nothing")
        XCTAssertNil(p.claimDaily())
        p.update { $0.dailyLast = "2000-01-01" }
        XCTAssertTrue(p.dailyReady, "a later day does")
    }

    func testNoUndoBackIntoTheLostBoard() {
        var a = Shelf(); a.front = [Item(id: 1, kind: "x"), Item(id: 2, kind: "y"), Item(id: 3, kind: "x")]
        var b = Shelf(); b.front = [Item(id: 4, kind: "y"), Item(id: 5, kind: "x"), Item(id: 6, kind: "y")]
        let s = GameSession(def: LevelDef(number: 1, rows: 1, cols: 2, shelves: [a, b], noise: 20, chapter: 0))
        s.forceStuckForTest()
        s.rescue()
        XCTAssertEqual(s.state, .playing)
        XCTAssertFalse(s.canUndo, "the helper's work can't be taken back")
    }

    func testLevelAbandonedInDangerCountsAsALoss() {
        let p = player(level: 12)
        p.update { $0.streak = 8 }
        p.markDanger(level: 12)
        p.settlePending()   // next launch
        XCTAssertEqual(p.save.streak, 4)
        XCTAssertEqual(p.save.failCount, 1)
        XCTAssertEqual(p.save.pendingLevel, 0)
        p.settlePending()
        XCTAssertEqual(p.save.streak, 4, "counted once")
        // A level finished after the scare is not a loss.
        p.markDanger(level: 12)
        _ = p.win(level: 12, coins: 0, stars: 1)
        p.settlePending()
        XCTAssertEqual(p.save.streak, 5)
    }

    func testFirstLevelsAreNeverTighterThanTheirFloor() {
        for n in 1...600 {
            let d = LevelGen.level(n)
            XCTAssertGreaterThanOrEqual(d.noise, n <= 6 ? 8 : n <= 20 ? 6 : 5, "level \(n)")
            XCTAssertLessThanOrEqual(d.noise, 30, "level \(n)")
        }
    }
}

final class HoardTests: XCTestCase {
    private func player() -> Player {
        let d = UserDefaults(suiteName: "hoard.\(UUID().uuidString)")!
        return Player(defaults: d, key: "t")
    }

    func testHoardCostsAndLimits() {
        XCTAssertEqual(Hall.hoardCost(rank: 1), 550)
        XCTAssertEqual(Hall.hoardCost(rank: 24), 4000)
        XCTAssertEqual((1...Hall.hoardMax).reduce(0) { $0 + Hall.hoardCost(rank: $1) }, 54_600)
        let p = player()
        p.update { $0.level = 5; $0.coins = 10_000 }
        XCTAssertNil(p.growHoard(), "closed before its level")
        p.update { $0.level = 20; $0.coins = 500 }
        XCTAssertNil(p.growHoard(), "not enough coins")
        p.update { $0.coins = 600 }
        XCTAssertEqual(p.growHoard(), 1)
        XCTAssertEqual(p.save.coins, 50)
    }

    func testEverySixthRankGivesBoostersAndHoardEnds() {
        let p = player()
        p.update { $0.level = 50; $0.coins = 100_000; $0.hoardRank = 5 }
        let before = p.booster("undo")
        XCTAssertEqual(p.growHoard(), 6)
        XCTAssertEqual(p.booster("undo"), before + 1)
        p.update { $0.hoardRank = Hall.hoardMax }
        XCTAssertNil(p.nextHoard)
        XCTAssertNil(p.growHoard())
    }

    func testOldSaveLoadsWithoutHoard() throws {
        let old = try JSONEncoder().encode(PlayerSave())
        var obj = try JSONSerialization.jsonObject(with: old) as! [String: Any]
        obj.removeValue(forKey: "hoardRank")
        let s = try JSONDecoder().decode(PlayerSave.self, from: JSONSerialization.data(withJSONObject: obj))
        XCTAssertEqual(s.hoardRank, 0)
    }
}

final class StoryTests: XCTestCase {
    /// Every story card has its texts, shows where it should and never blocks a rule card for good.
    func testStoryCards() {
        XCTAssertEqual(Intro.story.count, Chapters.all.count)
        for m in Intro.story {
            XCTAssertFalse(Intro.title(m).hasPrefix("intro_") || Intro.title(m).hasPrefix("chapter_"), m)
            XCTAssertNotEqual(L("intro_\(m)"), "intro_\(m)", m)
            XCTAssertFalse(Intro.art(m).isEmpty)
            for a in Intro.art(m) { XCTAssertNotNil(Art.image(a), a) }
        }
        XCTAssertEqual(Intro.first(for: LevelGen.level(1), seen: []), "story")
        XCTAssertNil(Intro.first(for: LevelGen.level(1), seen: ["story"]))
        XCTAssertEqual(Intro.first(for: LevelGen.level(21), seen: ["story", "noise"]), "dream_pirate")
        XCTAssertEqual(Intro.first(for: LevelGen.level(181), seen: []), "dream_pirate")
        XCTAssertNotEqual(Intro.first(for: LevelGen.level(161), seen: ["noise"])?.hasPrefix("dream_"), true)
    }
}

final class HoardPileTests: XCTestCase {
    /// The pile never gets smaller: not for a player who updates with a full hall, not with any rank.
    func testPileNeverShrinks() {
        XCTAssertEqual(Hall.hoardImage(totalStages: 24, rank: 0), "hoard_4")
        XCTAssertEqual(Hall.hoardImage(totalStages: 24, rank: 24), "hoard_8")
        XCTAssertEqual(Hall.hoardImage(totalStages: 0, rank: 6), "hoard_2")
        for stages in 0...24 {
            var last = 0
            for rank in 0...Hall.hoardMax {
                let n = Int(Hall.hoardImage(totalStages: stages, rank: rank).dropFirst(6)) ?? 0
                XCTAssertGreaterThanOrEqual(n, max(last, min(4, 1 + stages / 6)))
                XCTAssertNotNil(Art.image("hoard_\(n)"), "hoard_\(n)")
                XCTAssertGreaterThan(Hall.hoardScale(rank: rank + 1), Hall.hoardScale(rank: rank) - 0.0001)
                last = n
            }
        }
    }
}

final class MergeCoinsTests: XCTestCase {
    /// Two devices: one bought hoard ranks, the other earned coins. Neither the ranks nor the coins may be lost,
    /// and the rank coins must not come back.
    func testHoardMergeKeepsCoinsOfBothDevices() {
        var a = PlayerSave(); a.level = 30; a.hoardRank = 2; a.coins = 100
        var b = PlayerSave(); b.level = 30; b.hoardRank = 0; b.coins = 5000
        let owed = Hall.hoardCost(rank: 1) + Hall.hoardCost(rank: 2)
        for m in [CloudSave.merge(a, into: b), CloudSave.merge(b, into: a)] {
            XCTAssertEqual(m.hoardRank, 2)
            XCTAssertEqual(m.coins, max(100, 5000 - owed))
        }
        var c = b; c.coins = 50   // the poorer side can't pay: the wallet of the higher rank stands
        XCTAssertEqual(CloudSave.merge(c, into: a).coins, 100)
    }
}
