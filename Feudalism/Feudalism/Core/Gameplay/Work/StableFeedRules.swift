//
//  StableFeedRules.swift
//  Feudalism
//
//  Štale koje nisu na plodnoj/travi (oblik štale) trebaju hranu iz skladišta:
//  lucerna (prioritet), inače sijeno, inače hmelj.
//  Tor na zelenom pase — ne troši hranu.
//

import Foundation

enum StableFeedRules {
    /// Redoslijed: lucerna → sijeno → hmelj.
    static let feedGoods: [Good] = [.lucerne, .hay, .hop]
    static let feedPerCycle = 1

    /// Treba li ova građevina hranu (staja za konje ili životinjska štala, ne tor).
    static func needsFeed(placement: Placement) -> Bool {
        if placement.objectId == Stable.objectId { return true }
        guard LivestockBarn.isLivestock(placement.objectId) else { return false }
        return !LivestockBarn.isYardFootprint(width: placement.width, height: placement.height)
    }

    /// Koju hranu uzeti; nil = nema ničega.
    static func pickFeed(in state: GameState, faction: String) -> Good? {
        feedGoods.first { state.goodAmount($0, of: faction) >= feedPerCycle }
    }

    static func consumeFeed(in state: GameState, faction: String) -> Bool {
        guard let good = pickFeed(in: state, faction: faction) else { return false }
        state.addGood(good, -feedPerCycle, to: faction)
        return true
    }
}
