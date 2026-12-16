//
//  Store.swift
//  StoreKit 2: coin packs (consumable) and the one-time starter chest (non-consumable).
//  The first coin pack ever bought gives double coins. Contents are granted once per transaction id;
//  unfinished transactions are granted on launch.
//

import Foundation
import StoreKit
import SwiftUI

struct ShopItem: Identifiable, Equatable {
    let id: String          // App Store product id
    let art: String
    let coins: Int
    let boosters: [String: Int]
    let fallbackPrice: String   // shown until the App Store answers (screenshots, no network)
    var label: String? = nil    // "popular", "best"
    var bonus: Int = 0          // % more coins per dollar than the smallest pack

    static let prefix = "com.dawnwell.hushhoard."
    static let starter = ShopItem(id: prefix + "starter", art: "offer_starter", coins: 1000,
                                  boosters: ["undo": 3, "shuffle": 3, "lullaby": 3], fallbackPrice: "$0.99")
    /// Offered on the lose screen when coins don't cover a continue.
    static let rescue = ShopItem(id: prefix + "rescue", art: "shop_coin_packs_2", coins: 1500,
                                 boosters: ["lullaby": 2], fallbackPrice: "$1.99")
    /// Golden egg piggy bank: gives what the egg holds (Player.save.piggy), at least Piggy.open.
    static let piggy = ShopItem(id: prefix + "piggy", art: "lg_egg_gold", coins: 0, boosters: [:], fallbackPrice: "$2.99")
    static let coinPacks: [ShopItem] = [
        ShopItem(id: prefix + "coins500", art: "shop_coin_packs_0", coins: 500, boosters: [:], fallbackPrice: "$0.99"),
        ShopItem(id: prefix + "coins2800", art: "shop_coin_packs_1", coins: 2800, boosters: [:], fallbackPrice: "$4.99", label: "popular", bonus: 12),
        ShopItem(id: prefix + "coins6000", art: "shop_coin_packs_2", coins: 6000, boosters: [:], fallbackPrice: "$9.99", bonus: 20),
        ShopItem(id: prefix + "coins13000", art: "shop_coin_packs_3", coins: 13000, boosters: [:], fallbackPrice: "$19.99", bonus: 30),
        ShopItem(id: prefix + "coins28000", art: "shop_coin_packs_4", coins: 28000, boosters: [:], fallbackPrice: "$39.99", bonus: 40),
        ShopItem(id: prefix + "coins75000", art: "shop_coin_packs_5", coins: 75000, boosters: [:], fallbackPrice: "$99.99", label: "best", bonus: 50),
    ]
    /// What the shop grid shows: the $39.99 pack stays sellable but is not listed (room for the golden egg).
    static var shopPacks: [ShopItem] { coinPacks.filter { !$0.id.hasSuffix("coins28000") } }
    /// Expedition golden path: a second reward line for the current 14-day expedition (retroactive).
    static let goldpath = ShopItem(id: prefix + "goldpath", art: "chest_gold", coins: 0, boosters: [:], fallbackPrice: "$4.99")
    static var all: [ShopItem] { [starter, rescue, piggy, goldpath] + coinPacks }
    static func find(_ id: String) -> ShopItem? { all.first { $0.id == id } }
}

@MainActor
final class Store: ObservableObject {
    static let shared = Store()
    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var busy: String?
    /// What the last purchase granted (coins after the first-purchase double), shown in RewardPopup.
    @Published var granted: (item: ShopItem, coins: Int)?
    private var updates: Task<Void, Never>?

    func start() {
        guard updates == nil, !Services.isTesting else { return }
        updates = Task { [weak self] in
            for await r in StoreKit.Transaction.updates { await self?.handle(r) }
        }
        Task {
            if let ps = try? await Product.products(for: ShopItem.all.map(\.id)) {
                products = Dictionary(uniqueKeysWithValues: ps.map { ($0.id, $0) })
            }
            for await r in StoreKit.Transaction.unfinished { await handle(r) }
        }
    }

    /// Retry loading products (no network at launch).
    func refresh() {
        guard products.isEmpty, !Services.isTesting else { return }
        Task { if let ps = try? await Product.products(for: ShopItem.all.map(\.id)) {
            products = Dictionary(uniqueKeysWithValues: ps.map { ($0.id, $0) }) } }
    }

    func price(_ item: ShopItem) -> String { products[item.id]?.displayPrice ?? item.fallbackPrice }

    func buy(_ item: ShopItem) async {
        guard busy == nil else { return }
        if products[item.id] == nil, !Services.isTesting,
           let ps = try? await Product.products(for: ShopItem.all.map(\.id)), !ps.isEmpty {
            products = Dictionary(uniqueKeysWithValues: ps.map { ($0.id, $0) })   // offline at launch: load now
        }
        guard let p = products[item.id] else { Router.shared.say(L("store_off")); return }
        busy = item.id
        defer { busy = nil }
        Track.log("purchase_tap", ["item": short(item.id)])
        do {
            switch try await p.purchase() {
            case .success(let r): await handle(r)
            case .pending: Router.shared.say(L("store_pending"))
            case .userCancelled: Track.log("purchase_cancel", ["item": short(item.id)])
            @unknown default: break
            }
        } catch {
            Track.log("purchase_error", ["item": short(item.id)])
            Router.shared.say(L("store_off"))
        }
    }

    /// Restore: the starter chest is non-consumable; spent coins can't come back.
    func restore() async {
        do { try await AppStore.sync() } catch {
            Router.shared.say(L("restore_fail")); return
        }
        var n = 0
        for await r in StoreKit.Transaction.currentEntitlements { n += 1; await handle(r) }
        Router.shared.say(L(n > 0 ? "restored" : "restore_none"))
    }

    private func handle(_ r: VerificationResult<StoreKit.Transaction>) async {
        guard case .verified(let t) = r else { return }
        if t.revocationDate == nil, let item = ShopItem.find(t.productID) { grant(item, tx: String(t.id), price: t.price) }
        await t.finish()
    }

    private func grant(_ item: ShopItem, tx: String, price: Decimal?) {
        Review.lastPurchase = Date()
        let pl = Player.shared
        guard !pl.save.grantedTx.contains(tx) else { return }
        let isPack = ShopItem.coinPacks.contains(item)
        let doubled = isPack && !pl.save.firstPackBought
        var coins = item == .piggy ? max(pl.save.piggy, Piggy.open) : item.coins * (doubled ? 2 : 1)
        pl.update { s in
            s.grantedTx.append(tx)
            if s.grantedTx.count > 200 { s.grantedTx.removeFirst(s.grantedTx.count - 200) }
            s.coins += coins
            for (k, v) in item.boosters { s.boosters[k, default: 0] += v }
            if item == .starter { s.starterBought = true }
            if isPack { s.firstPackBought = true }
            if item == .piggy { s.piggy = 0 }
            if item == .goldpath { var l = pl.live(); l.expGold = l.expId; s.live = l }
            s.paidCount += 1
        }
        if item == .goldpath, let r = pl.expGoldCatchUp() { coins += r.coins }
        Cloud.shared.push(force: true)
        Sound.shared.play(.chest)
        withAnimation(.easeInOut(duration: 0.25)) { Router.shared.popup = nil; granted = (item, coins) }
        let usd = price.map { NSDecimalNumber(decimal: $0).doubleValue } ?? 0
        Track.log("iap_purchase", ["item": short(item.id), "value": usd, "currency": products[item.id]?.priceFormatStyle.currencyCode ?? "USD",
                                   "paid_count": pl.save.paidCount,
                                   "level": pl.save.level, "doubled": doubled ? 1 : 0])
        Track.setUser("payer", "yes")
    }

    private func short(_ id: String) -> String { id.replacingOccurrences(of: ShopItem.prefix, with: "") }
}
