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
    var combo = 0
}

struct SessionSnapshot: Codable, Equatable {
    var shelves: [Shelf]
    var noise: Int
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
    var rescued = false

    init(def: LevelDef) {
        self.def = def
        self.shelves = def.shelves
    }

    var maxNoise: Int { def.noise }
    var noiseFraction: Double { Double(noise) / Double(max(1, def.noise)) }
    var itemsLeft: Int { shelves.reduce(0) { $0 + $1.itemCount } }
    var totalItems: Int { def.shelves.reduce(0) { $0 + $1.itemCount } }

    func canPick(_ s: Slot) -> Bool {
        state == .playing && shelves.indices.contains(s.shelf) && shelves[s.shelf].ice == 0 && shelves[s.shelf].front[s.pos] != nil
    }

    func canDrop(on shelf: Int) -> Bool {
        state == .playing && shelves.indices.contains(shelf) && shelves[shelf].ice == 0 && shelves[shelf].freeSlot != nil
    }

    /// Move the item in `from` to the shelf `to` (into `pos` if free, else the first free slot).
    @discardableResult
    func move(_ from: Slot, to: Int, pos: Int? = nil) -> MoveResult {
        var r = MoveResult()
        guard canPick(from), canDrop(on: to) || from.shelf == to else { return r }
        var target = pos.flatMap { shelves[to].front[$0] == nil ? $0 : nil } ?? shelves[to].freeSlot
        if from.shelf == to { target = pos.flatMap { shelves[to].front[$0] == nil ? $0 : nil } }
        guard let t = target, !(from.shelf == to && from.pos == t) else { return r }
        pushHistory()
        let item = shelves[from.shelf].front[from.pos]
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
            noise = max(0, noise - 2)
            for i in shelves.indices where shelves[i].ice > 0 {
                shelves[i].ice -= 1
                r.iceCracked.append(i)
            }
            if stepForward(to) { r.stepped.append(to) }
        } else {
            combo = 0
            noise = min(def.noise, noise + 1)
        }
        evaluate()
        return r
    }

    private func stepForward(_ i: Int) -> Bool {
        var moved = false
        while shelves[i].isFrontEmpty, !shelves[i].backs.isEmpty {
            shelves[i].front = shelves[i].backs.removeFirst()
            moved = true
        }
        return moved
    }

    private func clearTriple(_ i: Int) -> [Item]? {
        let f = shelves[i].front
        guard let a = f[0], let b = f[1], let c = f[2], a.kind == b.kind, b.kind == c.kind else { return nil }
        shelves[i].front = [nil, nil, nil]
        return [a, b, c]
    }

    private func evaluate() {
        if itemsLeft == 0 { state = .won; return }
        if noise >= def.noise { state = .woke; return }
        if !shelves.contains(where: { $0.ice == 0 && $0.freeSlot != nil }) { state = .stuck }
    }

    private func pushHistory() {
        history.append(SessionSnapshot(shelves: shelves, noise: noise))
        if history.count > 30 { history.removeFirst() }
    }

    // MARK: boosters

    var canUndo: Bool { state == .playing && !history.isEmpty }

    func undo() {
        guard let h = history.popLast() else { return }
        shelves = h.shelves
        noise = h.noise
        combo = 0
        state = .playing
    }

    /// Shuffle every item on unfrozen shelves (front and back), keeping slot shapes. Never leaves a ready triple.
    func shuffle(seed: UInt64 = UInt64(Date().timeIntervalSince1970 * 1000)) {
        var rng = SplitMix(seed)
        var pool: [Item] = []
        for s in shelves where s.ice == 0 {
            pool += s.front.compactMap { $0 }
            for l in s.backs { pool += l.compactMap { $0 } }
        }
        for attempt in 0..<40 {
            var p = pool
            p.shuffle(using: &rng)
            var next = shelves
            for i in next.indices where next[i].ice == 0 {
                for k in 0..<3 where next[i].front[k] != nil { next[i].front[k] = p.removeLast() }
                for l in next[i].backs.indices {
                    for k in 0..<3 where next[i].backs[l][k] != nil { next[i].backs[l][k] = p.removeLast() }
                }
            }
            let ready = next.contains { s in ([s.front] + s.backs).contains(where: LevelGen.isTriple) }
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
        noise = 0
        if state == .woke { state = .playing }
    }

    /// Rescue after a loss.
    func rescue() {
        rescued = true
        switch state {
        case .woke: noise = def.noise / 3; state = .playing
        case .stuck: shuffle()
        default: break
        }
    }

    // MARK: test / bot helpers

    /// The best move a careful player sees: complete a triple, else build a pair, else any legal move.
    func hintMove() -> (Slot, Int)? {
        let fronts: [(Slot, Item)] = shelves.indices.flatMap { i in
            shelves[i].ice > 0 ? [] : (0..<3).compactMap { k in shelves[i].front[k].map { (Slot(shelf: i, pos: k), $0) } }
        }
        for i in shelves.indices where canDrop(on: i) {
            let f = shelves[i].front.compactMap { $0 }
            if f.count == 2, f[0].kind == f[1].kind, let src = fronts.first(where: { $0.1.kind == f[0].kind && $0.0.shelf != i }) {
                return (src.0, i)
            }
        }
        for i in shelves.indices where canDrop(on: i) {
            let f = shelves[i].front.compactMap { $0 }
            if f.count == 1, let src = fronts.first(where: { $0.1.kind == f[0].kind && $0.0.shelf != i
                && shelves[$0.0.shelf].front.compactMap({ $0 }).count != 2 }) {
                return (src.0, i)
            }
        }
        // free a shelf: move a lone item from a shelf that would then step forward
        for (s, _) in fronts where shelves[s.shelf].front.compactMap({ $0 }).count == 1 && !shelves[s.shelf].backs.isEmpty {
            if let t = shelves.indices.first(where: { $0 != s.shelf && canDrop(on: $0) }) { return (s, t) }
        }
        for (s, _) in fronts {
            if let t = shelves.indices.first(where: { $0 != s.shelf && canDrop(on: $0) }) { return (s, t) }
        }
        return nil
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
