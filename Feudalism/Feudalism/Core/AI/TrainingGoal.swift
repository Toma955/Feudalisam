//
//  TrainingGoal.swift
//  Feudalism
//
//  Cilj u treningu: ekonomski (farma, zlato…) ili vojni (vojnici…).
//

import Foundation

enum TrainingGoalKind: String, Codable, CaseIterable, Identifiable {
    case economic
    case military

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .economic: return "Ekonomski"
        case .military: return "Vojni"
        }
    }

    var systemImage: String {
        switch self {
        case .economic: return "leaf.fill"
        case .military: return "shield.lefthalf.filled"
        }
    }
}

/// Predlošci cilja — iznos se podešava u UI-ju.
enum TrainingGoalPreset: String, Codable, CaseIterable, Identifiable {
    case buildAppleFarm
    case earnGold
    case trainSoldiers

    var id: String { rawValue }

    var kind: TrainingGoalKind {
        switch self {
        case .buildAppleFarm, .earnGold: return .economic
        case .trainSoldiers: return .military
        }
    }

    var title: String {
        switch self {
        case .buildAppleFarm: return "Farma jabuka"
        case .earnGold: return "Zaradi zlato"
        case .trainSoldiers: return "Obuci vojnike"
        }
    }

    var detail: String {
        switch self {
        case .buildAppleFarm: return "Sagradi voćnjak jabuka."
        case .earnGold: return "Skupi zlato na zalihi."
        case .trainSoldiers: return "Imaj obučene vojnike."
        }
    }

    var systemImage: String {
        switch self {
        case .buildAppleFarm: return "apple.logo"
        case .earnGold: return "dollarsign.circle.fill"
        case .trainSoldiers: return "figure.stand"
        }
    }

    /// Zadani broj (1 farma, 100 zlata, 10 vojnika).
    var defaultTarget: Int {
        switch self {
        case .buildAppleFarm: return 1
        case .earnGold: return 100
        case .trainSoldiers: return 10
        }
    }

    var targetStep: Int {
        switch self {
        case .buildAppleFarm: return 1
        case .earnGold: return 25
        case .trainSoldiers: return 1
        }
    }

    var targetMin: Int { 1 }

    var targetMax: Int {
        switch self {
        case .buildAppleFarm: return 20
        case .earnGold: return 1_000_000
        case .trainSoldiers: return 200
        }
    }

    var unitLabel: String {
        switch self {
        case .buildAppleFarm: return "farma"
        case .earnGold: return "zlato"
        case .trainSoldiers: return "vojnik"
        }
    }

    var objectId: String? {
        switch self {
        case .buildAppleFarm: return AppleOrchard.objectId
        case .earnGold, .trainSoldiers: return nil
        }
    }

    static func presets(for kind: TrainingGoalKind) -> [TrainingGoalPreset] {
        allCases.filter { $0.kind == kind }
    }
}

struct TrainingGoal: Equatable, Codable {
    var preset: TrainingGoalPreset
    var target: Int

    var kind: TrainingGoalKind { preset.kind }

    static let standard = TrainingGoal(preset: .buildAppleFarm, target: 1)

    init(preset: TrainingGoalPreset, target: Int? = nil) {
        self.preset = preset
        let raw = target ?? preset.defaultTarget
        self.target = min(preset.targetMax, max(preset.targetMin, raw))
    }

    var summary: String {
        switch preset {
        case .buildAppleFarm:
            return target == 1 ? "Napravi farmu jabuka" : "Napravi \(target) farme jabuka"
        case .earnGold:
            return "Zaradi \(target.formatted()) zlata"
        case .trainSoldiers:
            return target == 1 ? "Obuci 1 vojnika" : "Obuci \(target) vojnika"
        }
    }

    /// Trenutni napredak (trenutno / cilj).
    func progress(in state: GameState, faction: String) -> (current: Int, target: Int) {
        (currentValue(in: state, faction: faction), target)
    }

    func isCompleted(in state: GameState, faction: String) -> Bool {
        currentValue(in: state, faction: faction) >= target
    }

    func currentValue(in state: GameState, faction: String) -> Int {
        switch preset {
        case .buildAppleFarm:
            guard let oid = preset.objectId else { return 0 }
            return state.mapLogic.allPlacements
                .map(\.placement)
                .filter { $0.objectId == oid && !$0.isDestroyed && state.owner(of: $0) == faction }
                .count
        case .earnGold:
            return state.goodAmount(.gold, of: faction)
        case .trainSoldiers:
            return state.soldierCount(of: faction)
        }
    }
}
