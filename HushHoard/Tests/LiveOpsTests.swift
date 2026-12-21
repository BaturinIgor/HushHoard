//
//  LiveOpsTests.swift
//  Expedition, supplies and race rules.
//

import XCTest
@testable import HushHoard

final class LiveOpsTests: XCTestCase {
    private func player(level: Int) -> Player {
        let p = Player(defaults: UserDefaults(suiteName: "t\(UUID())")!, key: "k")
        p.update { $0.level = level }
        return p
    }

    func testExpeditionCostsAndRewards() {
        XCTAssertEqual(Expedition.cost(0), 36)
        XCTAssertEqual(Expedition.need(Expedition.steps), 1044, "about 104 levels: winnable in the 14 days at 8 levels a day")
        XCTAssertEqual(Expedition.need(Expedition.steps), (0..<Expedition.steps).reduce(0) { $0 + Expedition.cost($1) })
        XCTAssertNotNil(Expedition.reward(Expedition.steps - 1).skin)
        for s in 0..<Expedition.steps { XCTAssertNil(Expedition.goldReward(s).skin, "main prize is never sold") }
    }

    func testTriplesWalkTheExpedition() {
        let p = player(level: 20)
        p.onTriples(Expedition.cost(0) - 1)
        XCTAssertFalse(p.expReady)
        p.onTriples(1)
        XCTAssertTrue(p.expReady)
        let coins = p.save.coins
        XCTAssertEqual(p.expClaim()?.step, 0)
        XCTAssertEqual(p.save.coins, coins + Expedition.reward(0).coins)
        XCTAssertFalse(p.expReady)
        XCTAssertEqual(p.expStoryDue, 0)
        p.expStorySeen()
        XCTAssertNil(p.expStoryDue)
    }

    func testGoldenPathIsRetroactive() {
        let p = player(level: 20)
        p.onTriples(Expedition.need(3))
        for _ in 0..<3 { _ = p.expClaim() }
        p.update { s in var l = p.live(); l.expGold = l.expId; s.live = l }
        let coins = p.save.coins
        let r = p.expGoldCatchUp()
        XCTAssertEqual(r?.coins, (0..<3).reduce(0) { $0 + Expedition.goldReward($1).coins })
        XCTAssertEqual(p.save.coins, coins + (r?.coins ?? 0))
        XCTAssertNil(p.expGoldCatchUp())
    }

    func testLockedBelowMinLevel() {
        let p = player(level: 2)
        p.onTriples(1)
        XCTAssertEqual(p.live().expPearls, 0)
        XCTAssertFalse(p.supReady)
    }

    func testSuppliesTasksAndChest() {
        let p = player(level: 20)
        let tasks = Supplies.tasks(p.live().supId)
        XCTAssertEqual(tasks.count, 3)
        p.onTriples(Supplies.goal(.triples))
        for _ in 0..<Supplies.goal(.wins) { p.onWin(stars: 3, boosters: 0) }
        for i in 0..<3 { XCTAssertTrue(p.supDone(i), "\(tasks[i])"); XCTAssertNotNil(p.supClaim(i)) }
        XCTAssertNil(p.supClaim(0))
        XCTAssertNotNil(p.supChestClaim())
        XCTAssertNil(p.supChestClaim())
    }

    func testRaceWindowAndRivals() {
        let cal = LiveClock.cal
        let mon = cal.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 12))!
        let sat = cal.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 12))!
        XCTAssertNil(Race.start(mon))
        XCTAssertNotNil(Race.start(sat))
        XCTAssertEqual(Race.id(sat), Race.id(cal.date(byAdding: .day, value: 1, to: sat)!))
        let h = Race.finishHours(Race.id(sat))
        XCTAssertEqual(h, Race.finishHours(Race.id(sat)), "bots are stable across launches")
        XCTAssertTrue((0.8...2.5).contains(h[0]), "one quick rival makes first place a sprint")
        XCTAssertTrue(h.dropFirst().allSatisfy { (12...48).contains($0) })
        let end = Race.rivalProgress(Race.id(sat), start: Race.start(sat)!, now: Race.end(sat)!)
        XCTAssertTrue(end.allSatisfy { $0 == Race.goal })
    }

    func testEarnedRewardsSurviveTheCycleEnd() {
        let p = player(level: 30)
        p.onTriples(Supplies.goal(.triples))
        for _ in 0..<Supplies.goal(.wins) { p.onWin(stars: 3, boosters: 0) }
        // Fifteen days later: the supplies cycle and the expedition ended with everything unclaimed.
        p.update { $0.live = p.live() }
        let later = Date().addingTimeInterval(15 * 86_400)
        let coins = p.save.coins
        let r = p.settleLive(later)
        XCTAssertNotNil(r)
        XCTAssertEqual(p.save.coins, coins + (r?.coins ?? 0))
        XCTAssertGreaterThanOrEqual(r?.coins ?? 0, 3 * Supplies.taskCoins + Supplies.chest.coins)
        XCTAssertNil(p.settleLive(later), "paid out once")
    }

    func testOldSaveDecodes() throws {
        let data = #"{"level": 7, "coins": 50}"#.data(using: .utf8)!
        let s = try JSONDecoder().decode(PlayerSave.self, from: data)
        XCTAssertEqual(s.live, LiveSave())
    }

    func testPastWeekPaysOnceAndStaysClosed() {
        let p = player(level: 30)
        let now = Date()
        let past = Event.week(now.addingTimeInterval(-8 * 86_400))
        p.update { $0.eventWeek = past; $0.eventPoints = Event.steps.last!.need; $0.eventClaimed = 1; $0.eventTheme = "ev_spring" }
        let r = p.settleEvent(now)
        XCTAssertNotNil(r)
        XCTAssertEqual(r?.coins, Event.steps.dropFirst().reduce(0) { $0 + $1.coins })
        XCTAssertTrue(p.save.backgrounds.contains("ev_spring"))
        XCTAssertEqual(p.save.eventWeek, past, "the paid week stays stored")
        XCTAssertNil(p.settleEvent(now), "paid only once")
        XCTAssertGreaterThan(Event.index("2027-W01"), Event.index("2026-W52"))
        XCTAssertEqual(Event.index(""), -1)
    }

    func testConsoleValuesStayInRange() {
        XCTAssertEqual(RC.clamp("race_goal", 0), 10)
        XCTAssertEqual(RC.clamp("exp_cost_base", 100_000), 200)
        XCTAssertEqual(RC.clamp("race_goal", 150), 150)
        for (k, v) in RC.defaults { XCTAssertEqual(RC.clamp(k, v), v, "\(k): the shipped value is inside its range") }
        XCTAssertEqual(Event.needs("10,25,45,70,100"), [10, 25, 45, 70, 100])
        XCTAssertEqual(Event.needs("5,4,3"), Event.defaultNeeds, "a broken list falls back")
        XCTAssertEqual(Event.needs(""), Event.defaultNeeds)
    }

    func testRaceClockSetBackIsNotFirstPlace() {
        let p = player(level: 30)
        let sat = LiveClock.cal.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 12))!
        let id = Race.id(sat)
        p.update { $0.live.raceId = id; $0.live.raceJoin = sat.timeIntervalSince1970
                   $0.live.raceTriples = Race.goal; $0.live.raceDoneAt = sat.timeIntervalSince1970 - 7200 }
        let quick = Race.finishHours(id).filter { $0 < 0.05 }.count
        XCTAssertEqual(p.racePlace(sat.addingTimeInterval(3600)), 1 + quick)
    }
}
