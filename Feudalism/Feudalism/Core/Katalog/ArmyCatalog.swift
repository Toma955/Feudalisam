//
//  ArmyCatalog.swift
//  Feudalism
//
//  Katalog Vojska: svi vojnici — brzina, zdravlje, napad, jaše da/ne…
//  Vizualno za igrača, brojčano za AI lordove.
//

import CoreGraphics
import Foundation

struct ArmyCatalogEntry: Identifiable, Equatable {
    let id: String
    let name: String
    let speedFactor: Double
    let speedLabel: String
    let health: Int
    let attackPower: Int
    let mounted: Bool
    let hasShield: Bool
    let hasArmor: Bool
    let mainWeapon: String
    let goldCost: Int
    let equipmentText: String

    var mountedText: String { mounted ? "da" : "ne" }
    var shieldText: String { hasShield ? "da" : "ne" }
    var armorText: String { hasArmor ? "da" : "ne" }
    var speedNumberText: String {
        String(format: "%.2f", speedFactor)
    }

    var numbers: ArmyCatalogNumbers {
        ArmyCatalogNumbers(
            id: id,
            name: name,
            speedFactor: speedFactor,
            health: health,
            attackPower: attackPower,
            mounted: mounted ? 1 : 0,
            shield: hasShield ? 1 : 0,
            armor: hasArmor ? 1 : 0,
            mainWeapon: mainWeapon,
            goldCost: goldCost
        )
    }
}

struct ArmyCatalogNumbers: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let speedFactor: Double
    let health: Int
    let attackPower: Int
    /// 1 = jaše, 0 = ne.
    let mounted: Int
    let shield: Int
    let armor: Int
    let mainWeapon: String
    let goldCost: Int
}

enum ArmyCatalog {
    static let tableColumns: [(id: String, title: String, width: CGFloat)] = [
        ("name", "Naziv", 150),
        ("speed", "Brzina", 88),
        ("health", "Zdravlje", 64),
        ("attack", "Napad", 56),
        ("mounted", "Jaše", 48),
        ("shield", "Štit", 48),
        ("armor", "Oklop", 48),
        ("weapon", "Oružje", 72),
        ("cost", "Zlato", 48),
        ("gear", "Oprema", 160)
    ]

    static func allEntries() -> [ArmyCatalogEntry] {
        SoldierType.allCases.map { type in
            let gear = type.equipment
                .sorted { $0.key.rawValue < $1.key.rawValue }
                .map { "\($0.value)×\($0.key.displayName)" }
                .joined(separator: " + ")
            return ArmyCatalogEntry(
                id: type.id,
                name: type.displayName,
                speedFactor: type.speedFactor,
                speedLabel: type.speedText,
                health: type.health,
                attackPower: type.attackPower,
                mounted: type.isMounted,
                hasShield: type.hasShield,
                hasArmor: type.hasArmor,
                mainWeapon: type.mainWeapon.displayName,
                goldCost: type.gold,
                equipmentText: gear.isEmpty ? "—" : gear
            )
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func allNumbers() -> [ArmyCatalogNumbers] {
        allEntries().map(\.numbers)
    }
}
