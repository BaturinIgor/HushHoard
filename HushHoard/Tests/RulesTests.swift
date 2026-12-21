import XCTest
@testable import HushHoard

/// New board rules from level 81 (web, bomb, cage, rainbow) and the boss tail sweep.
final class RulesTests: XCTestCase {
    private func it(_ id: Int, _ k: String) -> Item { Item(id: id, kind: k) }

    func testUndoTakesBackThePeak() {
        let s = GameSession(def: LevelGen.level(5))
        var tries = 0
        while s.noise == 0, tries < 20, s.state == .playing {
            tries += 1
            guard let f = s.shelves.indices.lazy.compactMap({ i in (0..<3).first { s.canPick(Slot(shelf: i, pos: $0)) }.map { Slot(shelf: i, pos: $0) } }).first,
                  let t = s.shelves.indices.first(where: { $0 != f.shelf && s.canDrop(on: $0) }) else { break }
            _ = s.move(f, to: t)
        }
        XCTAssertGreaterThan(s.peakNoise, 0)
        while s.canUndo { s.undo() }
        XCTAssertEqual(s.noise, 0)
        XCTAssertEqual(s.peakNoise, 0, "undo must give the stars back too")
    }

    func testRainbowIsWild() {
        XCTAssertTrue(Rules.isTriple([it(1, "a"), it(2, Rules.rainbow), it(3, "a")]))
        XCTAssertFalse(Rules.isTriple([it(1, "a"), it(2, Rules.rainbow), it(3, "b")]))
        XCTAssertEqual(Rules.tripleKind([it(2, Rules.rainbow), it(1, "a"), it(3, "a")]), "a")
    }

    func testMagnetKeepsKindsInThrees() {
        var s = [Shelf(), Shelf()]
        s[0].front = [it(1, "a"), nil, nil]
        s[1].backs = [[it(2, "a"), nil, nil]]
        s[1].front = [it(3, "a"), it(4, "a"), it(5, "a")]
        // Five "a" left after a rainbow triple took one: the two odd ones fly away.
        let pulled = Rules.magnet(&s, kind: "a")
        XCTAssertEqual(pulled.count, 2)
        XCTAssertEqual(s.flatMap { $0.front.compactMap { $0 } + $0.backs.flatMap { $0.compactMap { $0 } } }.count, 3)
    }

    func testTripleTearsNeighbourWebAndOpensOwnCageAndFuse() {
        var s = Array(repeating: Shelf(), count: 6)   // 3 columns × 2 rows
        s[1].web = true; s[4].web = true; s[5].web = true
        s[0].cage = true; s[0].fuse = 4
        var r = MoveResult()
        Rules.afterTriple(&s, at: 0, cols: 3, kind: "a", into: &r)
        XCTAssertFalse(s[1].web)          // right neighbour
        XCTAssertTrue(s[4].web)           // diagonal stays
        XCTAssertFalse(s[0].cage)
        XCTAssertEqual(s[0].fuse, 0)
        XCTAssertEqual(r.webTorn, [1])
        XCTAssertEqual(r.cageOpened, [0])
        XCTAssertEqual(r.defused, [0])
    }

    func testBlockedRules() {
        var a = Shelf(); a.web = true
        XCTAssertTrue(a.blocked)
        var b = Shelf(); b.cage = true
        XCTAssertFalse(b.blocked)          // items can go in
        XCTAssertTrue(b.pickBlocked)       // but not out
    }

    func testBombBangsAndRelights() {
        var s = [Shelf()]; s[0].fuse = 1
        var r = MoveResult()
        XCTAssertEqual(Rules.tick(&s, into: &r), Rules.bang)
        XCTAssertEqual(s[0].fuse, Rules.fuseLength)
        XCTAssertEqual(r.banged, [0])
    }

    func testTailSweepRotatesTopRowOnly() {
        var s = (0..<6).map { i -> Shelf in var x = Shelf(); x.front = [Item(id: i, kind: "k\(i)"), nil, nil]; return x }
        Rules.sweep(&s, cols: 3)
        XCTAssertEqual(s.map { $0.front[0]?.id }, [2, 0, 1, 3, 4, 5])
    }

    func testOnlyRainbowsLeftWins() {
        var s = [Shelf()]; s[0].front = [it(1, Rules.rainbow), nil, nil]
        XCTAssertTrue(Rules.onlyRainbows(s))
        s[0].front[1] = it(2, "a")
        XCTAssertFalse(Rules.onlyRainbows(s))
    }
}
