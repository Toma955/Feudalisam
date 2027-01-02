//
//  SoldierType.swift
//  Feudalism
//
//  Vrste vojnika koje se obučavaju na Treningu. Svaki treba jednu osobu (slobodnog seljaka),
//  oružje iz oružarnice i zlato. Lakši su brži, teži sporiji, ali izdržljiviji.
//  Konjanici uz to trebaju konja iz štale. Strijelac je najbrži; među konjanicima
//  laki konjanik strijelac je najbrži, a oklopljeni vitez najsporiji.
//

import Foundation

enum SoldierType: String, Codable, CaseIterable, Identifiable {
    case archer
    case armoredArcher
    case crossbowman
    case spearman
    case shieldSpearman
    case swordsman
    case shieldSwordsman
    case heavyInfantry
    case mountedArcher
    case lancer
    case knight

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .archer: return "Strijelac"
        case .armoredArcher: return "Strijelac u oklopu"
        case .crossbowman: return "Samostrijelac"
        case .spearman: return "Kopljanik"
        case .shieldSpearman: return "Kopljanik sa štitom"
        case .swordsman: return "Mačevalac"
        case .shieldSwordsman: return "Mačevalac sa štitom"
        case .heavyInfantry: return "Teški pješak"
        case .mountedArcher: return "Konjanik strijelac"
        case .lancer: return "Konjanik s kopljem"
        case .knight: return "Vitez"
        }
    }

    /// Oružje i oprema iz oružarnice.
    var equipment: [Good: Int] {
        switch self {
        case .archer: return [.bow: 1]
        case .armoredArcher: return [.bow: 1, .shield: 1]
        case .crossbowman: return [.crossbow: 1]
        case .spearman: return [.spear: 1]
        case .shieldSpearman: return [.spear: 1, .shield: 1]
        case .swordsman: return [.sword: 1]
        case .shieldSwordsman: return [.sword: 1, .shield: 1]
        case .heavyInfantry: return [.sword: 1, .shield: 1, .leather: 1]
        case .mountedArcher: return [.horse: 1, .bow: 1]
        case .lancer: return [.horse: 1, .spear: 1, .shield: 1]
        case .knight: return [.horse: 1, .sword: 1, .shield: 1, .leather: 1]
        }
    }

    var gold: Int {
        switch self {
        case .archer, .spearman: return 5
        case .crossbowman, .swordsman: return 8
        case .armoredArcher, .shieldSpearman: return 10
        case .shieldSwordsman: return 12
        case .heavyInfantry, .mountedArcher: return 15
        case .lancer: return 18
        case .knight: return 25
        }
    }

    /// Množitelj osnovne brzine hoda (1 = kao seljak).
    /// Strijelac 2.2 je najbrži. Konjanici: 2.05 / 1.9 / 1.7. Samostrijelac 1.35 je sredina pješaka.
    var speedFactor: Double {
        switch self {
        case .archer: return 2.2
        case .mountedArcher: return 2.05
        case .lancer: return 1.9
        case .knight: return 1.7
        case .crossbowman: return 1.35
        case .spearman: return 1.3
        case .armoredArcher, .swordsman: return 1.1
        case .shieldSpearman: return 1.0
        case .shieldSwordsman: return 0.9
        case .heavyInfantry: return 0.75
        }
    }

    /// Izdržljivost (zdravlje) za borbu; seljak ima 50.
    var health: Int {
        switch self {
        case .archer: return 60
        case .crossbowman: return 65
        case .spearman: return 70
        case .armoredArcher: return 90
        case .swordsman: return 100
        case .shieldSpearman: return 110
        case .shieldSwordsman: return 130
        case .heavyInfantry: return 170
        case .mountedArcher: return 90
        case .lancer: return 150
        case .knight: return 220
        }
    }

    /// Napadačka moć (katalog Vojska / borba).
    var attackPower: Int {
        switch self {
        case .archer: return 12
        case .armoredArcher: return 13
        case .crossbowman: return 30
        case .spearman: return 22
        case .swordsman: return 18
        case .shieldSpearman: return 24
        case .shieldSwordsman: return 20
        case .heavyInfantry: return 24
        case .mountedArcher: return 15
        case .lancer: return 26
        case .knight: return 30
        }
    }

    /// Oznaka brzine. Samo konjanik smije nositi riječ konj; brzi strijelac nije konj.
    var speedText: String {
        let label: String
        switch speedFactor {
        case 1.6...: label = "najbrži"
        case 1.3..<1.6: label = "vrlo brz"
        case 1.05..<1.3: label = "brz"
        case 0.95..<1.05: label = "srednji"
        case 0.8..<0.95: label = "spor"
        default: label = "vrlo spor"
        }
        return isMounted ? "\(label) (konj)" : label
    }

    /// Glavno oružje (za prikaz u ruci).
    var mainWeapon: Good {
        switch self {
        case .archer, .armoredArcher, .mountedArcher: return .bow
        case .crossbowman: return .crossbow
        case .spearman, .shieldSpearman, .lancer: return .spear
        case .swordsman, .shieldSwordsman, .heavyInfantry, .knight: return .sword
        }
    }

    var hasShield: Bool { equipment[.shield] != nil }
    var hasArmor: Bool { equipment[.leather] != nil }
    var isMounted: Bool { equipment[.horse] != nil }

    /// Stari zapis (samo oružje) → vrsta vojnika.
    static func legacy(weapon: Good?) -> SoldierType {
        switch weapon {
        case .bow: return .archer
        case .crossbow: return .crossbowman
        case .spear: return .spearman
        default: return .swordsman
        }
    }
}
