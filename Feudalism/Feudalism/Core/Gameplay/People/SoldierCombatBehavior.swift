//
//  SoldierCombatBehavior.swift
//  Feudalism
//
//  Zajedničko ponašanje vojnika u borbi. Svaka vrsta i dalje drži svoje
//  karakteristike u SoldierType (brzina, zdravlje, napad) i svoj domet/projektil
//  u CombatRules. Ovdje su odluke koje su iste za svakog vojnika: mač ili štit,
//  kad krenuti u borbu, kad pucati, kad uzvratiti i kad grupa ulazi u borbu.
//

import Foundation

/// Stav vojnika u borbi. Mač je agresivan, štit je suzdržan.
enum CombatStance: String, Codable, Equatable {
    /// Agresivan: grupa ulazi u borbu, daljinski sami pucaju kad neprijatelj uđe u domet.
    case sword
    /// Suzdržan: ne kreće u borbu i ne lovi; uzvraća samo napadaču u vlastitom dometu.
    case shield
}

/// Odluke borbe koje dijele svi vojnici. Domet i napad i dalje dolaze od vrste.
enum SoldierCombatBehavior {
    /// Novi i stari vojnici kreću s mačem, da postojeća automatska borba ostane mač.
    static let defaultStance: CombatStance = .sword

    /// Krug oko vojnika: saveznici unutar ovog razmaka dijele borbu kad nema spremljene grupe.
    /// Ostaje 6, stara lokalna veličina. Dvostruki domet luka ovaj krug ne širi.
    static let fightCircleRadius: Double = 6

    static func stance(of soldier: Person) -> CombatStance {
        soldier.combatStance ?? defaultStance
    }

    /// Mač sam kreće na neprijatelja u vlastitom dometu.
    static func startsFight(_ stance: CombatStance) -> Bool {
        stance == .sword
    }

    /// Mač ide prema neprijatelju koji napada grupu ili uđe u njezinu borbu.
    static func chases(_ stance: CombatStance) -> Bool {
        stance == .sword
    }

    /// Mač uvlači ostale iz iste skupine ili kruga. Štit ne.
    static func pullsGroup(_ stance: CombatStance) -> Bool {
        stance == .sword
    }

    /// Štit ne otvara borbu; uzvraća samo ako ga netko već pogodi.
    static func holdsPosition(_ stance: CombatStance) -> Bool {
        stance == .shield
    }

    /// Strijelac, samostrijelac i kopljanik u maču sami pucaju kad neprijatelj uđe u njihov domet.
    static func autoShootsWhenEnemyEntersRange(stance: CombatStance, soldier: Person) -> Bool {
        startsFight(stance) && CombatRules.usesRangedAttack(soldier)
    }

    /// Štit smije udariti napadača samo ako je taj napadač već u vlastitom dometu ovog vojnika.
    static func canStrikeBack(
        stance: CombatStance,
        attackerInOwnRange: Bool,
        wasHit: Bool
    ) -> Bool {
        holdsPosition(stance) && wasHit && attackerInOwnRange
    }

    /// Ključ spremljene skupine, ili nil kad vojnik još nije dobio naredbu mač/štit.
    static func savedGroupKey(of soldier: Person) -> String? {
        guard let groupId = soldier.combatGroupId, !groupId.isEmpty else { return nil }
        return "\(soldier.factionId)|\(groupId)"
    }

    /// Dva vojnika iste frakcije u krugu borbe, ako nisu u spremljenoj skupini.
    static func sharesFightCircle(_ a: Person, _ b: Person) -> Bool {
        guard a.factionId == b.factionId, a.layer == b.layer else { return false }
        if let left = savedGroupKey(of: a), let right = savedGroupKey(of: b) {
            return left == right
        }
        return hypot(a.row - b.row, a.col - b.col) <= fightCircleRadius
    }
}
