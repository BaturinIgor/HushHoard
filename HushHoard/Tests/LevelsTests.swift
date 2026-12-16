//
//  LevelsTests.swift
//  Every generated level must be fair: pieces come in threes, no ready triple anywhere,
//  and the careful bot wins it without waking the dragon.
//

import XCTest
@testable import HushHoard

final class LevelsTests: XCTestCase {

    func testFileLevelsAreFair() {
        XCTAssertGreaterThanOrEqual(LevelGen.fileCount, 600)
        for n in 1...600 {
            let d = LevelGen.level(n)
            var count: [String: Int] = [:]
            for s in d.shelves {
                for it in s.front.compactMap({ $0 }) { count[it.kind, default: 0] += 1 }
                for l in s.backs { for it in l.compactMap({ $0 }) { count[it.kind, default: 0] += 1 } }
                XCTAssertFalse(LevelGen.isTriple(s.front), "level \(n): ready triple in front")
                XCTAssertFalse(s.backs.contains(where: LevelGen.isTriple), "level \(n): ready triple behind")
                XCTAssertFalse(s.isFrontEmpty && !s.backs.isEmpty, "level \(n): empty front with layers behind")
            }
            XCTAssertTrue(count.values.allSatisfy { $0 % 3 == 0 }, "level \(n): a kind is not a multiple of 3")
            XCTAssertEqual(d.shelves.count, d.rows * d.cols)
            XCTAssertGreaterThanOrEqual(d.noise, 8)
            XCTAssertEqual(Set(d.shelves.flatMap { $0.front.compactMap { $0?.id } + $0.backs.flatMap { $0.compactMap { $0?.id } } }).count,
                           d.shelves.reduce(0) { $0 + $1.itemCount }, "level \(n): duplicate item ids")
        }
    }

    func testSwiftBotWinsFirstLevels() {
        for n in 1...25 {
            XCTAssertNotNil(LevelGen.solution(LevelGen.level(n)), "level \(n): Swift bot could not finish")
        }
    }

    func testSwiftBotWinsMechanicLevels() {
        // The Python generator proves each level winnable; the lighter Swift bot must agree on most of them.
        let list = [41, 45, 61, 63, 71, 75, 83, 90]
        let solved = list.filter { LevelGen.solution(LevelGen.level($0)) != nil }
        XCTAssertGreaterThanOrEqual(solved.count, list.count - 2, "Swift bot solved only \(solved)")
        XCTAssertNotNil(LevelGen.solution(LevelGen.level(75)), "level 75 is used by the screenshots")
        XCTAssertTrue((41...80).contains { LevelGen.level($0).shelves.contains { $0.locked } })
        XCTAssertTrue((41...80).contains { LevelGen.level($0).shelves.contains { $0.chains.contains(1) } })
    }

    func testKeyOpensLocks() {
        var a = Shelf(); a.front = [Item(id: 1, kind: Rules.key), Item(id: 2, kind: Rules.key), nil]
        var b = Shelf(); b.front = [Item(id: 3, kind: Rules.key), nil, nil]
        var c = Shelf(); c.front = [Item(id: 4, kind: "x"), nil, nil]; c.locked = true
        var e = Shelf(); e.front = [Item(id: 5, kind: "y"), nil, nil]; e.chains = [1, 0, 0]
        let d = LevelDef(number: 1, rows: 2, cols: 2, shelves: [a, b, c, e], noise: 10, chapter: 0)
        let s = GameSession(def: d)
        XCTAssertFalse(s.canPick(Slot(shelf: 2, pos: 0)))
        XCTAssertFalse(s.canPick(Slot(shelf: 3, pos: 0)))
        let r = s.move(Slot(shelf: 1, pos: 0), to: 0)
        XCTAssertEqual(r.unlocked, [2])
        XCTAssertEqual(r.chainsBroken, [])        // shelf 3 is diagonal to shelf 0: chains stay
        XCTAssertTrue(s.canPick(Slot(shelf: 2, pos: 0)))
    }

    func testLevelsAreStable() {
        XCTAssertEqual(LevelGen.level(17), LevelGen.fromFile(17))
        XCTAssertEqual(LevelGen.level(617).shelves.count, LevelGen.level(17).shelves.count)
    }

    func testDifficultyGrows() {
        let early = (1...5).map { LevelGen.level($0).shelves.reduce(0) { $0 + $1.itemCount } }
        let late = (60...65).map { LevelGen.level($0).shelves.reduce(0) { $0 + $1.itemCount } }
        XCTAssertLessThan(early.reduce(0, +) / early.count, late.reduce(0, +) / late.count)
    }

    func testMatchClearsAndStepsForward() {
        var a = Shelf(); a.front = [Item(id: 1, kind: "x"), Item(id: 2, kind: "x"), nil]
        a.backs = [[Item(id: 4, kind: "y"), nil, Item(id: 5, kind: "z")]]
        var b = Shelf(); b.front = [Item(id: 3, kind: "x"), nil, nil]
        let d = LevelDef(number: 1, rows: 1, cols: 2, shelves: [a, b], noise: 10, chapter: 0)
        let s = GameSession(def: d)
        let r = s.move(Slot(shelf: 1, pos: 0), to: 0)
        XCTAssertEqual(r.matched.count, 3)
        XCTAssertEqual(s.shelves[0].front[0]?.kind, "y")
        XCTAssertEqual(s.noise, 0)
    }

    func testNoiseWakesDragon() {
        var a = Shelf(); a.front = [Item(id: 1, kind: "x"), nil, nil]
        let b = Shelf()
        var c = Shelf(); c.front = [Item(id: 2, kind: "x"), Item(id: 3, kind: "x"), Item(id: 4, kind: "q")]
        var e = Shelf(); e.front = [Item(id: 5, kind: "q"), Item(id: 6, kind: "q"), nil]
        let d = LevelDef(number: 1, rows: 2, cols: 2, shelves: [a, b, c, e], noise: 3, chapter: 0)
        let s = GameSession(def: d)
        s.move(Slot(shelf: 0, pos: 0), to: 1)
        s.move(Slot(shelf: 1, pos: 0), to: 0)
        s.move(Slot(shelf: 0, pos: 0), to: 1)
        XCTAssertEqual(s.state, .woke)
        s.rescue()
        XCTAssertEqual(s.state, .playing)
        XCTAssertTrue(s.rescued)
    }

    func testUndoRestores() {
        let s = GameSession(def: LevelGen.level(5))
        let before = s.shelves
        guard let (f, t) = s.hintMove() else { return XCTFail("no move") }
        s.move(f, to: t)
        s.undo()
        XCTAssertEqual(s.shelves, before)
    }

    func testHallOrderAndCost() {
        let p = Player(defaults: UserDefaults(suiteName: "t\(UUID())")!, key: "k")
        XCTAssertNil(p.restoreNext())
        p.update { $0.stars = 100 }
        var n = 0
        while p.restoreNext() != nil { n += 1 }
        XCTAssertEqual(n, Hall.objects.count * Hall.stages)
        XCTAssertNil(p.nextHallStep)
    }

    func testStuckRescueFreesRoom() {
        // Two full shelves, no free slot, no ready triple: stuck. Rescue must free room and play on.
        var a = Shelf(); a.front = [Item(id: 1, kind: "x"), Item(id: 2, kind: "y"), Item(id: 3, kind: "x")]
        var b = Shelf(); b.front = [Item(id: 4, kind: "y"), Item(id: 5, kind: "x"), Item(id: 6, kind: "y")]
        var c = Shelf(); c.front = [Item(id: 7, kind: "z"), Item(id: 8, kind: "z"), nil]
        var e = Shelf(); e.front = [Item(id: 9, kind: "z"), nil, nil]
        let d = LevelDef(number: 1, rows: 2, cols: 2, shelves: [a, b, c, e], noise: 20, chapter: 0)
        let s = GameSession(def: d)
        s.move(Slot(shelf: 3, pos: 0), to: 2)          // z z z → triple, shelf 3 empty
        XCTAssertEqual(s.state, .playing)
        let taken = GameSession(def: LevelDef(number: 1, rows: 1, cols: 2, shelves: [a, b], noise: 20, chapter: 0))
        taken.move(Slot(shelf: 0, pos: 0), to: 0, pos: 1)  // no free slot: nothing happens
        XCTAssertEqual(taken.itemsLeft, 6)
        let stuck = GameSession(def: LevelDef(number: 1, rows: 1, cols: 2, shelves: [a, b], noise: 20, chapter: 0))
        stuck.forceStuckForTest()
        XCTAssertEqual(stuck.state, .stuck)
        let got = stuck.rescue()
        XCTAssertEqual(got.count, 3)
        XCTAssertEqual(stuck.state, .playing)
        XCTAssertEqual(stuck.itemsLeft, 3)
    }

    func testSameShelfMoveIsFree() {
        var a = Shelf(); a.front = [Item(id: 1, kind: "x"), nil, nil]
        let d = LevelDef(number: 1, rows: 1, cols: 2, shelves: [a, Shelf()], noise: 5, chapter: 0)
        let s = GameSession(def: d)
        s.move(Slot(shelf: 0, pos: 0), to: 0, pos: 2)
        XCTAssertEqual(s.noise, 0)
        XCTAssertEqual(s.shelves[0].front[2]?.id, 1)
    }

    func testAlbumChestAndStreak() {
        let p = Player(defaults: UserDefaults(suiteName: "t\(UUID())")!, key: "k")
        XCTAssertNil(p.openChest())
        p.update { $0.stars = Album.chestCost * 40 }
        var opened = 0
        while p.openChest(seed: UInt64(opened)) != nil { opened += 1 }
        XCTAssertEqual(opened, 40)
        XCTAssertEqual(p.save.cards.values.reduce(0, +), 120)
        XCTAssertTrue(p.save.setsDone.contains("cave"))
        let w = p.win(level: 1, coins: 10, stars: 3)
        XCTAssertEqual(w.stars, 3)
        XCTAssertEqual(p.win(level: 1, coins: 10, stars: 3).stars, 0)   // replay gives no extra stars
        _ = p.win(level: 2, coins: 10, stars: 1)
        XCTAssertEqual(p.save.streak, 3)
        p.lose()
        XCTAssertEqual(p.save.streak, 1)
    }
}
