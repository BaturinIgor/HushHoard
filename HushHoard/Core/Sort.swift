//
//  Sort.swift
//  The goods-sort core: shelves with 3 front slots and layers behind, triples clear,
//  the next layer steps forward, noise wakes the dragon. Pure Swift, no UI.
//

import Foundation

struct Item: Codable, Equatable, Hashable, Identifiable {
    let id: Int
    let kind: String
}

struct Shelf: Codable, Equatable {
    var front: [Item?] = [nil, nil, nil]
    /// Layers waiting behind the front row, nearest first.
    var backs: [[Item?]] = []
    /// Ice: frozen shelf, every triple anywhere cracks it by one.
    var ice = 0
    /// Chains on front items (per slot): the item can't be picked until a triple on a neighbour shelf.
    var chains: [Int] = [0, 0, 0]
    /// Padlock: the shelf opens when three keys are matched.
    var locked = false
    /// Cloth over the layers behind: they show only when they step forward.
    var hidden = false
    /// Cobweb: the shelf can't give or take items until a triple on a neighbour shelf tears it.
    var web = false
    /// Cage: items can be put in but not taken out; a triple inside opens it.
    var cage = false
    /// Bomb fuse in moves (0 = no bomb). At 0 it bangs (noise +3) and relights; a triple on this shelf defuses it.
    var fuse = 0

    /// Nothing can be put in or taken out.
    var blocked: Bool { ice > 0 || locked || web }
    /// Items can't be taken out (cage lets items in).
    var pickBlocked: Bool { blocked || cage }

    var isFrontEmpty: Bool { front.allSatisfy { $0 == nil } }
    var freeSlot: Int? { front.firstIndex { $0 == nil } }
    var itemCount: Int { front.compactMap { $0 }.count + backs.reduce(0) { $0 + $1.compactMap { $0 }.count } }
}

struct Slot: Equatable, Hashable { let shelf: Int; let pos: Int }

enum GameState: Equatable { case playing, won, woke, stuck }

/// What one move did, so the view can animate it.
struct MoveResult: Equatable {
    var placed = false
    var matched: [Item] = []
    var matchShelf: Int?
    var stepped: [Int] = []          // shelves whose back layer stepped forward
    var iceCracked: [Int] = []
    var chainsBroken: [Int] = []
    var unlocked: [Int] = []
    var webTorn: [Int] = []
    var cageOpened: [Int] = []
    var defused: [Int] = []
    var banged: [Int] = []
    var tailSwept = false
    var pulled: [Item] = []
    var combo = 0
}

/// Consequences of a triple shared by the game and the level bot (mirror: tools/levelbot.py after_triple).
enum Rules {
    static let key = "piece_key"
    static let rainbow = "piece_rainbow"
    static let fuseLength = 8
    static let bang = 3
    static let tailEvery = 10

    /// Three in a row of one kind; the rainbow stone stands in for any kind.
    static func isTriple(_ row: [Item?]) -> Bool {
        let f = row.compactMap { $0 }
        guard f.count == 3 else { return false }
        return Set(f.map(\.kind).filter { $0 != rainbow }).count <= 1
    }

    /// The kind a triple counts as (the non-rainbow one).
    static func tripleKind(_ row: [Item?]) -> String {
        row.compactMap { $0?.kind }.first { $0 != rainbow } ?? rainbow
    }

    /// Bomb fuses burn one tick per move. Returns the extra noise from bangs.
    static func tick(_ shelves: inout [Shelf], into r: inout MoveResult) -> Int {
        var extra = 0
        for i in shelves.indices where shelves[i].fuse > 0 {
            shelves[i].fuse -= 1
            if shelves[i].fuse == 0 { extra += bang; shelves[i].fuse = fuseLength; r.banged.append(i) }
        }
        return extra
    }

    /// Boss tail: the top row of shelves slides one place right (the last one wraps to the left).
    static func sweep(_ shelves: inout [Shelf], cols: Int) {
        guard shelves.count >= cols, cols > 1 else { return }
        let last = shelves[cols - 1]
        for c in stride(from: cols - 1, to: 0, by: -1) { shelves[c] = shelves[c - 1] }
        shelves[0] = last
    }

    /// After a rainbow triple the odd leftovers of that kind fly to the hoard too, so every kind stays in threes.
    static func magnet(_ shelves: inout [Shelf], kind: String) -> [Item] {
        var spots: [(Int, Int?, Int)] = []
        for i in shelves.indices { for k in 0..<3 where shelves[i].front[k]?.kind == kind { spots.append((i, nil, k)) } }
        for i in shelves.indices { for l in shelves[i].backs.indices { for k in 0..<3 where shelves[i].backs[l][k]?.kind == kind { spots.append((i, l, k)) } } }
        var pulled: [Item] = []
        for (i, l, k) in spots.prefix(spots.count % 3) {
            if let l { if let it = shelves[i].backs[l][k] { pulled.append(it) }; shelves[i].backs[l][k] = nil }
            else { if let it = shelves[i].front[k] { pulled.append(it) }; shelves[i].front[k] = nil; shelves[i].chains[k] = 0 }
        }
        for i in shelves.indices { shelves[i].backs.removeAll { $0.allSatisfy { $0 == nil } } }
        return pulled
    }

    /// A cage only lets in what completes its pair (or a rainbow stone): a wrong item would lock the level for good.
    static func cageAccepts(_ s: Shelf, kind: String) -> Bool {
        guard s.cage, kind != rainbow else { return true }
        let inside = Set(s.front.compactMap { $0?.kind }.filter { $0 != rainbow })
        return inside.isEmpty || inside == [kind]
    }

    /// Only rainbow stones left: they fly to the hoard on their own.
    static func onlyRainbows(_ shelves: [Shelf]) -> Bool {
        var any = false
        for s in shelves { for it in s.front.compactMap({ $0 }) + s.backs.flatMap({ $0.compactMap { $0 } }) { if it.kind != rainbow { return false }; any = true } }
        return any
    }

    static func afterTriple(_ shelves: inout [Shelf], at t: Int, cols: Int, kind: String, into r: inout MoveResult) {
        for i in shelves.indices where shelves[i].ice > 0 {
            shelves[i].ice -= 1
            r.iceCracked.append(i)
        }
        let c = t % cols
        for n in [c > 0 ? t - 1 : nil, c < cols - 1 ? t + 1 : nil, t - cols, t + cols].compactMap({ $0 })
        where shelves.indices.contains(n) {
            if shelves[n].chains.contains(where: { $0 > 0 }) { shelves[n].chains = [0, 0, 0]; r.chainsBroken.append(n) }
            if shelves[n].web { shelves[n].web = false; r.webTorn.append(n) }
        }
        if shelves[t].cage { shelves[t].cage = false; r.cageOpened.append(t) }
        if shelves[t].fuse > 0 { shelves[t].fuse = 0; r.defused.append(t) }
        if kind == key {
            for i in shelves.indices where shelves[i].locked { shelves[i].locked = false; r.unlocked.append(i) }
        }
    }
}

struct SessionSnapshot: Codable, Equatable {
    var shelves: [Shelf]
    var noise: Int
    var moves = 0
    var peak = 0
}

final class GameSession: ObservableObject {
    let def: LevelDef
    @Published private(set) var shelves: [Shelf]
    @Published private(set) var noise = 0
    @Published private(set) var state: GameState = .playing
    @Published private(set) var combo = 0
    @Published private(set) var matches = 0
    private(set) var history: [SessionSnapshot] = []
    private(set) var moves = 0
    /// Highest noise reached; the win's stars come from it.
    @Published private(set) var peakNoise = 0
    var rescued = false
    /// Paid continues bought in this level (each costs more).
    var continues = 0
    /// Extra noise room after failed attempts at this level ("the dragon sleeps deeper"). Stars still use the level's own limit.
    let pity: Int
    /// Lullabies sung in this attempt (the console can cap them with "lullaby_per_attempt").
    private(set) var lullabies = 0

    init(def: LevelDef, pity: Int = 0) {
        self.def = def
        self.shelves = def.shelves
        self.pity = max(0, pity)
    }

    var maxNoise: Int { def.noise + pity }
    var noiseFraction: Double { Double(noise) / Double(max(1, maxNoise)) }
    var canLullaby: Bool { state == .playing && noise > 0 && lullabies < max(1, RC.int("lullaby_per_attempt")) }
    var itemsLeft: Int { shelves.reduce(0) { $0 + $1.itemCount } }
    var totalItems: Int { def.shelves.reduce(0) { $0 + $1.itemCount } }

    func canPick(_ s: Slot) -> Bool {
        state == .playing && shelves.indices.contains(s.shelf) && !shelves[s.shelf].pickBlocked
            && shelves[s.shelf].front[s.pos] != nil && shelves[s.shelf].chains[s.pos] == 0
    }

    func canDrop(on shelf: Int) -> Bool {
        state == .playing && shelves.indices.contains(shelf) && !shelves[shelf].blocked && shelves[shelf].freeSlot != nil
    }

    /// Move the item in `from` to the shelf `to` (into `pos` if free, else the first free slot).
    @discardableResult
    func move(_ from: Slot, to: Int, pos: Int? = nil) -> MoveResult {
        var r = MoveResult()
        guard canPick(from), canDrop(on: to) || from.shelf == to else { return r }
        if from.shelf != to, let k = shelves[from.shelf].front[from.pos]?.kind, !Rules.cageAccepts(shelves[to], kind: k) { return r }
        var target = pos.flatMap { shelves[to].front[$0] == nil ? $0 : nil } ?? shelves[to].freeSlot
        if from.shelf == to { target = pos.flatMap { shelves[to].front[$0] == nil ? $0 : nil } }
        guard let t = target, !(from.shelf == to && from.pos == t) else { return r }
        let item = shelves[from.shelf].front[from.pos]
        if from.shelf == to {
            // Tidying inside one shelf is free: no noise, no combo reset.
            shelves[to].front[from.pos] = nil
            shelves[to].front[t] = item
            r.placed = true
            return r
        }
        pushHistory()
        shelves[from.shelf].front[from.pos] = nil
        shelves[to].front[t] = item
        moves += 1
        r.placed = true
        if stepForward(from.shelf) { r.stepped.append(from.shelf) }
        if let cleared = clearTriple(to) {
            r.matched = cleared
            r.matchShelf = to
            combo += 1
            matches += 1
            r.combo = combo
            noise = max(0, noise - (def.isBoss ? 3 : 2))   // boss: light sleeper, but a triple soothes more
            Rules.afterTriple(&shelves, at: to, cols: def.cols, kind: Rules.tripleKind(cleared), into: &r)
            if cleared.contains(where: { $0.kind == Rules.rainbow }) {
                r.pulled = Rules.magnet(&shelves, kind: Rules.tripleKind(cleared))
                for i in shelves.indices where i != to { if stepForward(i) { r.stepped.append(i) } }
            }
            if stepForward(to) { r.stepped.append(to) }
        } else {
            combo = 0
            noise = min(maxNoise, noise + 1)
        }
        let bang = Rules.tick(&shelves, into: &r)
        if bang > 0 { noise = min(maxNoise, noise + bang) }
        peakNoise = max(peakNoise, noise)
        if def.tail && moves % Rules.tailEvery == 0 { Rules.sweep(&shelves, cols: def.cols); r.tailSwept = true }
        evaluate()
        return r
    }

    private func stepForward(_ i: Int) -> Bool {
        var moved = false
        while shelves[i].isFrontEmpty, !shelves[i].backs.isEmpty {
            shelves[i].front = shelves[i].backs.removeFirst()
            shelves[i].chains = [0, 0, 0]
            moved = true
        }
        return moved
    }

    /// Boss tail: moves left until the next sweep (nil when the level has no tail).
    var tailIn: Int? { def.tail ? Rules.tailEvery - moves % Rules.tailEvery : nil }

    private func clearTriple(_ i: Int) -> [Item]? {
        let f = shelves[i].front
        guard Rules.isTriple(f), let a = f[0], let b = f[1], let c = f[2] else { return nil }
        shelves[i].front = [nil, nil, nil]
        shelves[i].chains = [0, 0, 0]
        return [a, b, c]
    }

    private func evaluate() {
        if Rules.onlyRainbows(shelves) {   // a lone rainbow stone can't be matched: it joins the hoard
            for i in shelves.indices { shelves[i].front = [nil, nil, nil]; shelves[i].backs = [] }
        }
        if itemsLeft == 0 { state = .won; return }
        if noise >= maxNoise { state = .woke; return }
        if !shelves.contains(where: { !$0.blocked && $0.freeSlot != nil }) { state = .stuck; return }
        // Free room but nothing can be lifted (every front item chained or behind a lock): also stuck.
        // No legal move at all (nothing liftable, or every free slot is a cage that takes none of them): stuck.
        let lift = shelves.indices.flatMap { i in (0..<3).filter { canPick(Slot(shelf: i, pos: $0)) }.map { Slot(shelf: i, pos: $0) } }
        let anyMove = lift.contains { sl in
            guard let k = shelves[sl.shelf].front[sl.pos]?.kind else { return false }
            return shelves.indices.contains { t in t != sl.shelf && !shelves[t].blocked && shelves[t].freeSlot != nil && Rules.cageAccepts(shelves[t], kind: k) }
        }
        if !anyMove { state = .stuck }
    }

    private func pushHistory() {
        history.append(SessionSnapshot(shelves: shelves, noise: noise, moves: moves, peak: peakNoise))
        if history.count > 30 { history.removeFirst() }
    }

    // MARK: boosters

    var canUndo: Bool { state == .playing && !history.isEmpty }

    func undo() {
        guard let h = history.popLast() else { return }
        shelves = h.shelves
        noise = h.noise
        moves = h.moves
        peakNoise = h.peak   // taking a move back also takes back the fright it gave the dragon (stars)
        combo = 0
        state = .playing
        evaluate()   // the board it returns to may itself be a dead end
    }

    /// Shuffle every item on unfrozen shelves (front and back), keeping slot shapes. Never leaves a ready triple.
    func shuffle(seed: UInt64 = UInt64(Date().timeIntervalSince1970 * 1000)) {
        var rng = SplitMix(seed)
        var pool: [Item] = []
        for s in shelves where !s.pickBlocked {
            for k in 0..<3 where s.chains[k] == 0 { if let it = s.front[k] { pool.append(it) } }
            for l in s.backs { pool += l.compactMap { $0 } }
        }
        for attempt in 0..<40 {
            var p = pool
            p.shuffle(using: &rng)
            var next = shelves
            for i in next.indices where !next[i].pickBlocked {
                for k in 0..<3 where next[i].front[k] != nil && next[i].chains[k] == 0 { next[i].front[k] = p.removeLast() }
                for l in next[i].backs.indices {
                    for k in 0..<3 where next[i].backs[l][k] != nil { next[i].backs[l][k] = p.removeLast() }
                }
            }
            let ready = next.contains { s in ([s.front] + s.backs).contains(where: Rules.isTriple) }
            if !ready || attempt == 39 {
                pushHistory()
                shelves = next
                break
            }
        }
        combo = 0
        if state == .stuck { state = .playing }
        evaluate()
    }

    /// Lullaby: the dragon falls asleep again.
    func lullaby() {
        history.removeAll()   // a booster can't be undone
        lullabies += 1
        noise = noise / 2
        if state == .woke { state = .playing; evaluate() }
    }

    /// Stars for a win: 3 if the dragon never got past half, 2 up to three quarters, else 1.
    var stars: Int {
        let f = Double(peakNoise) / Double(max(1, def.noise))
        return f <= 0.5 ? 3 : f <= 0.75 ? 2 : 1
    }

    /// Rescue after a loss (free once, then paid continues). Returns the items given to the dragon.
    @discardableResult
    func rescue() -> [Item] {
        let was = rescued
        history.removeAll()
        var taken: [Item] = []
        switch state {
        case .woke:
            noise = maxNoise / 3; state = .playing
            // Woke on the move that filled the last slot: the board is full too, so help with it as well.
            evaluate()
            if state == .stuck { taken = takeTriple(); evaluate(); if state == .stuck { shuffle() } }
        case .stuck:
            taken = takeTriple()
            evaluate()
            if state == .stuck { shuffle() }
        default:
            return []
        }
        // A rescue that could not help is not used up.
        rescued = state == .stuck ? was : true
        history.removeAll()   // the helper's shuffle must not be undone back into the lost board
        return taken
    }

    /// The dragon's helper carries three alike to the hoard: the kind with most items in front rows.
    private func takeTriple() -> [Item] {
        var count: [String: Int] = [:], front: [String: Int] = [:]
        for s in shelves where !s.pickBlocked {
            for it in s.front.compactMap({ $0 }) { count[it.kind, default: 0] += 1; front[it.kind, default: 0] += 1 }
            for l in s.backs { for it in l.compactMap({ $0 }) { count[it.kind, default: 0] += 1 } }
        }
        guard let kind = count.filter({ $0.value >= 3 }).keys.max(by: { (front[$0] ?? 0, $0) < (front[$1] ?? 0, $1) }) else { return [] }
        var taken: [Item] = []
        for i in shelves.indices where taken.count < 3 && !shelves[i].pickBlocked {
            for k in 0..<3 where taken.count < 3 { if let it = shelves[i].front[k], it.kind == kind { taken.append(it); shelves[i].front[k] = nil; shelves[i].chains[k] = 0 } }
        }
        for i in shelves.indices where taken.count < 3 && !shelves[i].pickBlocked {
            for l in shelves[i].backs.indices {
                for k in 0..<3 where taken.count < 3 { if let it = shelves[i].backs[l][k], it.kind == kind { taken.append(it); shelves[i].backs[l][k] = nil } }
            }
        }
        for i in shelves.indices {
            shelves[i].backs.removeAll { $0.allSatisfy { $0 == nil } }
            _ = stepForward(i)
        }
        if kind == Rules.key { for i in shelves.indices { shelves[i].locked = false } }
        state = .playing
        combo = 0
        return taken
    }

    // MARK: test / bot helpers

    /// Tests: re-check the board (a full board with no ready triple becomes .stuck).
    func forceStuckForTest() { evaluate() }

    /// The move a careful player would make next (used by tests and screenshots).
    func hintMove() -> (Slot, Int)? {
        let sim = Sim(shelves, cols: def.cols, tail: def.tail, moves: moves)
        guard let m = sim.moves().max(by: { sim.score($0) < sim.score($1) }) else { return nil }
        return (Slot(shelf: m.0, pos: m.1), m.2)
    }
}

/// Small deterministic RNG so every level is the same on every phone.
struct SplitMix: RandomNumberGenerator {
    private var s: UInt64
    init(_ seed: UInt64) { s = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        s &+= 0x9E3779B97F4A7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
