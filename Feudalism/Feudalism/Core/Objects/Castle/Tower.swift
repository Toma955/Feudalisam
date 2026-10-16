//
//  Tower.swift
//  Feudalism
//
//  Pet tipova kula (Dvor → Kule): od najslabije do najjače helte.
//

import Foundation
import AppKit
import SceneKit

/// Tip kule za gradnju. Redoslijed = rastuća helta.
enum TowerKind: String, CaseIterable, Identifiable {
    /// Visoka uska okrugla — najmanje helte.
    case roundTall
    /// Niska kvadratna mala.
    case squareSmall
    /// Srednje kvadratna.
    case squareMedium
    /// Velika kvadratna.
    case squareLarge
    /// Velika okrugla — najviše helte.
    case roundLarge

    var id: String { rawValue }

    var objectId: String { "object_tower_\(rawValue)" }

    var localeKey: String { "tower_\(rawValue)" }

    var displayName: String {
        switch self {
        case .roundTall: return "Visoka uska okrugla"
        case .squareSmall: return "Niska kvadratna mala"
        case .squareMedium: return "Srednja kvadratna"
        case .squareLarge: return "Velika kvadratna"
        case .roundLarge: return "Velika okrugla"
        }
    }

    /// Tlocrt u ćelijama.
    var footprint: (width: Int, height: Int) {
        switch self {
        case .roundTall: return (4, 4)
        case .squareSmall: return (1, 1)
        case .squareMedium: return (2, 2)
        case .squareLarge: return (3, 3)
        case .roundLarge: return (3, 3)
        }
    }

    /// levels × hpPerLevel — prva najmanje, zadnja najviše.
    var healthLevels: Int {
        switch self {
        case .roundTall: return 4
        case .squareSmall: return 6
        case .squareMedium: return 8
        case .squareLarge: return 10
        case .roundLarge: return 14
        }
    }

    var hpPerLevel: Int { 10 }

    var maxHealth: Int { healthLevels * hpPerLevel }

    /// Koliko vojnika staje na ravnom vrhu kule.
    var soldierCapacity: Int { topFormationOffsets.count }

    /// Pomaci od središta tlocrta (u ćelijama) — raspored na vrhu.
    /// Visoka kula: 2-1-2 (pet osoba).
    var topFormationOffsets: [(row: Double, col: Double)] {
        switch self {
        case .roundTall:
            // 2-1-2 na 4×4 vrhu
            return [
                (-0.7, -0.7), (0.7, -0.7),
                (0, 0),
                (-0.7, 0.7), (0.7, 0.7)
            ]
        case .squareSmall:
            return [(0, 0)]
        case .squareMedium:
            return [
                (-0.25, -0.25), (0.25, -0.25),
                (-0.25, 0.25), (0.25, 0.25)
            ]
        case .squareLarge:
            return [
                (-0.7, -0.7), (0, -0.7), (0.7, -0.7),
                (-0.7, 0), (0, 0), (0.7, 0),
                (-0.7, 0.7), (0, 0.7), (0.7, 0.7)
            ]
        case .roundLarge:
            return [
                (-0.45, -0.45), (0.45, -0.45),
                (-0.55, 0), (0.55, 0),
                (-0.45, 0.45), (0.45, 0.45)
            ]
        }
    }

    /// Visina hoda na vrhu (world) — usklađeno s meshom u `BuildingShapes.tower`.
    var walkTopHeight: CGFloat {
        switch self {
        case .roundTall: return 12.0
        case .squareSmall: return 3.6
        case .squareMedium: return 5.2
        case .squareLarge: return 6.6
        case .roundLarge: return 7.2
        }
    }

    var systemImage: String {
        switch self {
        case .roundTall: return "cylinder.fill"
        case .squareSmall: return "cube.fill"
        case .squareMedium: return "square.fill"
        case .squareLarge: return "square.fill.on.square.fill"
        case .roundLarge: return "building.columns.fill"
        }
    }

    static func kind(for objectId: String) -> TowerKind? {
        allCases.first { $0.objectId == objectId }
    }

    static func isTower(_ objectId: String) -> Bool {
        kind(for: objectId) != nil
    }

    static var allObjectIds: [String] { allCases.map(\.objectId) }

    /// Dvije velike kule — teška oružja (trebuchet, veliki katapult, veliki samostrel).
    var allowsHeavyWeapons: Bool {
        self == .squareLarge || self == .roundLarge
    }
}

/// Što sprava ispaljuje / baca.
enum TowerProjectile: String, Codable, Equatable {
    case stone
    case arrow
    case fire

    var displayName: String {
        switch self {
        case .stone: return "kamen"
        case .arrow: return "strela"
        case .fire: return "vatra"
        }
    }
}

/// Oružje / uređaj na vrhu kule (botuni u statusu građevine).
enum TowerWeapon: String, Codable, Equatable, CaseIterable, Identifiable {
    case catapult
    case smallCrossbow
    case firePour
    case trebuchet
    case largeCatapult
    case largeCrossbow

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .catapult: return "Katapult"
        case .smallCrossbow: return "Mali samostrel"
        case .firePour: return "Izljevanje vatre"
        case .trebuchet: return "Trebuchet"
        case .largeCatapult: return "Veliki katapult"
        case .largeCrossbow: return "Veliki samostrel"
        }
    }

    var systemImage: String {
        switch self {
        case .catapult, .largeCatapult: return "hammer.fill"
        case .smallCrossbow, .largeCrossbow: return "scope"
        case .firePour: return "flame.fill"
        case .trebuchet: return "arrow.up.right"
        }
    }

    /// Samo na velikoj kvadratnoj / velikoj okrugloj.
    var requiresLargeTower: Bool {
        switch self {
        case .trebuchet, .largeCatapult, .largeCrossbow: return true
        case .catapult, .smallCrossbow, .firePour: return false
        }
    }

    /// Dvoje inženjera po spravi — nitko drugi ne upravlja.
    static let engineersPerWeapon = 2

    /// Privremeno 0 — kasnije se namjesti po spravi.
    static var costWood: Int = 0
    static var costGold: Int = 0

    /// Cijena: daske (drvo) + zlato (novac).
    var price: Price {
        Price(wood: Self.costWood, gold: Self.costGold)
    }

    /// Prikaz cijene dok su iznosi 0.
    var priceLabel: String {
        price.isFree ? "zlato + daske" : price.description
    }

    var projectile: TowerProjectile {
        switch self {
        case .catapult, .largeCatapult, .trebuchet: return .stone
        case .smallCrossbow, .largeCrossbow: return .arrow
        case .firePour: return .fire
        }
    }

    /// Broj projektila po ispaljivanju (samostreli: 1 strela).
    var projectilesPerShot: Int {
        switch self {
        case .smallCrossbow, .largeCrossbow: return 1
        case .firePour: return 1
        case .catapult, .largeCatapult, .trebuchet: return 1
        }
    }

    /// Domet u ćelijama.
    var rangeCells: Double {
        switch self {
        case .firePour: return 3
        case .smallCrossbow: return 10
        case .catapult: return 12
        case .largeCrossbow: return 16
        case .largeCatapult: return 18
        case .trebuchet: return 24
        }
    }

    /// Ubojitost (relativna). Veliki samostrel jači od malog.
    var damage: Int {
        switch self {
        case .firePour: return 18
        case .smallCrossbow: return 14
        case .catapult: return 28
        case .largeCrossbow: return 26
        case .largeCatapult: return 42
        case .trebuchet: return 55
        }
    }

    var fireSummary: String {
        switch projectile {
        case .arrow:
            return "1 strela · domet \(Int(rangeCells)) · šteta \(damage)"
        case .stone:
            return "kamen · domet \(Int(rangeCells)) · šteta \(damage)"
        case .fire:
            return "baca vatru · domet \(Int(rangeCells)) · šteta \(damage)"
        }
    }

    static let standard: [TowerWeapon] = [.catapult, .smallCrossbow, .firePour]
    static let heavy: [TowerWeapon] = [.trebuchet, .largeCatapult, .largeCrossbow]

    static func available(for kind: TowerKind) -> [TowerWeapon] {
        kind.allowsHeavyWeapons ? standard + heavy : standard
    }
}

// MARK: - Placeable tipovi (jedan po vrsti)

enum TowerRoundTall: PlaceableSceneKitObject {
    static let kind = TowerKind.roundTall
    static var objectId: String { kind.objectId }
    static var gameObject: GameObject { Tower.gameObject(kind) }
    static func loadSceneKitNode(from bundle: Bundle = .main) -> SCNNode? { Tower.loadNode(kind: kind) }
    static func reapplyTexture(to node: SCNNode, bundle: Bundle = .main) -> Bool { true }
}

enum TowerSquareSmall: PlaceableSceneKitObject {
    static let kind = TowerKind.squareSmall
    static var objectId: String { kind.objectId }
    static var gameObject: GameObject { Tower.gameObject(kind) }
    static func loadSceneKitNode(from bundle: Bundle = .main) -> SCNNode? { Tower.loadNode(kind: kind) }
    static func reapplyTexture(to node: SCNNode, bundle: Bundle = .main) -> Bool { true }
}

enum TowerSquareMedium: PlaceableSceneKitObject {
    static let kind = TowerKind.squareMedium
    static var objectId: String { kind.objectId }
    static var gameObject: GameObject { Tower.gameObject(kind) }
    static func loadSceneKitNode(from bundle: Bundle = .main) -> SCNNode? { Tower.loadNode(kind: kind) }
    static func reapplyTexture(to node: SCNNode, bundle: Bundle = .main) -> Bool { true }
}

enum TowerSquareLarge: PlaceableSceneKitObject {
    static let kind = TowerKind.squareLarge
    static var objectId: String { kind.objectId }
    static var gameObject: GameObject { Tower.gameObject(kind) }
    static func loadSceneKitNode(from bundle: Bundle = .main) -> SCNNode? { Tower.loadNode(kind: kind) }
    static func reapplyTexture(to node: SCNNode, bundle: Bundle = .main) -> Bool { true }
}

enum TowerRoundLarge: PlaceableSceneKitObject {
    static let kind = TowerKind.roundLarge
    static var objectId: String { kind.objectId }
    static var gameObject: GameObject { Tower.gameObject(kind) }
    static func loadSceneKitNode(from bundle: Bundle = .main) -> SCNNode? { Tower.loadNode(kind: kind) }
    static func reapplyTexture(to node: SCNNode, bundle: Bundle = .main) -> Bool { true }
}

enum Tower {
    static let placeableTypes: [PlaceableSceneKitObject.Type] = [
        TowerRoundTall.self,
        TowerSquareSmall.self,
        TowerSquareMedium.self,
        TowerSquareLarge.self,
        TowerRoundLarge.self
    ]

    static func gameObject(_ kind: TowerKind) -> GameObject {
        let fp = kind.footprint
        return GameObject(
            id: kind.objectId,
            name: kind.displayName,
            category: .dvorac,
            width: fp.width,
            height: fp.height,
            displayCode: "K",
            modelAssetName: nil
        )
    }

    static func loadNode(kind: TowerKind) -> SCNNode {
        BuildingShapes.tower(kind: kind)
    }
}
