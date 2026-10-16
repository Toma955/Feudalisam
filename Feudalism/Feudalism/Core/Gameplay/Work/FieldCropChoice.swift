//
//  FieldCropChoice.swift
//  Feudalism
//
//  Izbor usjeva na farmi: pšenica/lucerna, kukuruz/suncokret, jabuke/banane, začini/kava.
//

import Foundation

enum FieldCropChoice: String, Codable, Equatable, CaseIterable {
    case wheat
    case lucerne
    case corn
    case sunflower
    case apple
    case banana
    case spices
    case coffee

    var displayName: String {
        switch self {
        case .wheat: return "Pšenica"
        case .lucerne: return "Lucerna"
        case .corn: return "Kukuruz"
        case .sunflower: return "Suncokret"
        case .apple: return "Jabuke"
        case .banana: return "Banane"
        case .spices: return "Začini"
        case .coffee: return "Kava"
        }
    }

    var outputGood: Good {
        switch self {
        case .wheat: return .wheat
        case .lucerne: return .lucerne
        case .corn: return .corn
        case .sunflower: return .sunflower
        case .apple: return .apple
        case .banana: return .banana
        case .spices: return .spices
        case .coffee: return .coffee
        }
    }

    /// Dodatni usputni proizvod (npr. sijeno uz pšenicu).
    var bonusOutputs: [Good: Int] {
        switch self {
        case .wheat: return [.hay: 1]
        default: return [:]
        }
    }

    var harvestAmount: Int {
        switch self {
        case .wheat, .corn, .apple, .banana: return 3
        case .lucerne, .sunflower: return 3
        case .spices, .coffee: return 2
        }
    }

    static func options(forFarm objectId: String) -> [FieldCropChoice] {
        switch objectId {
        case Farm.objectId: return [.wheat, .lucerne]
        case Corn.objectId: return [.corn, .sunflower]
        case AppleOrchard.objectId: return [.apple, .banana]
        case Spices.objectId: return [.spices, .coffee]
        default: return []
        }
    }

    static func `default`(forFarm objectId: String) -> FieldCropChoice? {
        options(forFarm: objectId).first
    }

    func cycle(durationTicks: Int) -> WorkCycle {
        var outputs = [outputGood: harvestAmount]
        for (good, amount) in bonusOutputs { outputs[good] = amount }
        return WorkCycle(kind: .field, durationTicks: durationTicks, inputs: [:], outputs: outputs)
    }
}
