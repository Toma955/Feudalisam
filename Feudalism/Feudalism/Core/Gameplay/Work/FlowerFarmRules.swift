//
//  FlowerFarmRules.swift
//  Feudalism
//
//  Farma cvijeća: do 4 košnice (po jedna na polje, 4 daske) + radionica svijeća od voska.
//  Bez košnica → više svijeća; svaka košnica smanjuje svijeće i daje med.
//  Vosak se ne radi na farmi — samo u stroju za vosak (CandleShop).
//

import Foundation

enum FlowerFarmRules {
    static let plotCount = 4
    static let hiveWoodCost = 4
    /// Max svijeća kad nema košnica (radionica uključena).
    static let maxCandles = 4
    /// Med po košnici po berbi.
    static let honeyPerHive = 1
    static let flowersPerHarvest = 2

    static var hivePrice: Price { Price(wood: hiveWoodCost) }

    static func hiveCount(_ state: BuildingState) -> Int {
        state.flowerHives.filter { $0 }.count
    }

    /// Svijeće po berbi: max − broj košnica (0 košnica = više svijeća).
    static func candleOutput(hiveCount: Int, makesCandles: Bool) -> Int {
        guard makesCandles else { return 0 }
        return max(0, maxCandles - hiveCount)
    }

    static func cycle(state: BuildingState) -> WorkCycle {
        let hives = hiveCount(state)
        var outputs: [Good: Int] = [.flowers: flowersPerHarvest]
        if hives > 0 {
            outputs[.honey] = honeyPerHive * hives
        }
        let candles = candleOutput(hiveCount: hives, makesCandles: state.flowerMakesCandles)
        var inputs: [Good: Int] = [:]
        if candles > 0 {
            outputs[.candle] = candles
            inputs[.wax] = candles
        }
        return WorkCycle(kind: .field, durationTicks: 18, inputs: inputs, outputs: outputs)
    }
}
