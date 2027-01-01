//
//  Combat.swift
//  Feudalism
//
//  Borba u potezu partije. Živi vojnici gađaju najbližeg neprijateljskog vojnika ili kralja
//  u dometu. Šteta skida postotak zdravlja; kralj na 0 zove killKing. Saveznici se ne napadaju.
//

import Foundation

enum CombatRules {
    /// Kralj ima 100 zdravlja, isto kao `kingHealthPercent`.
    static let kingMaxHealth: Double = 100
    /// Mač, koplje i konjanici bez luka.
    static let meleeRange: Double = 1.75
    /// Strijelci i konjanici strijelci.
    static let bowRange: Double = 6

    static func range(of soldier: Person) -> Double {
        let type = soldier.resolvedSoldierType ?? .swordsman
        return type.mainWeapon == .bow ? bowRange : meleeRange
    }

    static func maxHealth(of soldier: Person) -> Double {
        Double((soldier.resolvedSoldierType ?? .swordsman).health)
    }

    static func attackPower(of soldier: Person) -> Double {
        Double((soldier.resolvedSoldierType ?? .swordsman).attackPower)
    }

    /// Jedan pogodak skida `attack / maxHealth` cilja, u postocima.
    static func damagePercent(attack: Double, targetMaxHealth: Double) -> Double {
        guard targetMaxHealth > 0 else { return 100 }
        return attack / targetMaxHealth * 100
    }
}

extension GameState {
    /// Jedan borbeni potez. Poziva se iz `stepMatch` prije provjere pobjede.
    func tickCombat() {
        guard !isSandboxPlay, !isMapEditorMode else { return }
        let seats = realmSeats.seats
        guard seats.contains(where: \.kingAlive) else { return }

        struct Fighter {
            let id: String
            let factionId: String
            let row: Double
            let col: Double
            let layer: MapLayer
            let range: Double
            let attack: Double
        }
        struct Target {
            let id: String
            let factionId: String
            let row: Double
            let col: Double
            let layer: MapLayer
            let maxHealth: Double
            let isKing: Bool
        }

        let soldiers = people.people.filter {
            $0.role == .soldier && $0.healthPercent > 0 && $0.activity != .leaving
        }
        guard !soldiers.isEmpty else { return }

        let fighters: [Fighter] = soldiers.map { soldier in
            Fighter(
                id: soldier.id,
                factionId: soldier.factionId,
                row: soldier.row,
                col: soldier.col,
                layer: soldier.layer,
                range: CombatRules.range(of: soldier),
                attack: CombatRules.attackPower(of: soldier)
            )
        }

        var targets: [Target] = soldiers.map { soldier in
            Target(
                id: soldier.id,
                factionId: soldier.factionId,
                row: soldier.row,
                col: soldier.col,
                layer: soldier.layer,
                maxHealth: CombatRules.maxHealth(of: soldier),
                isKing: false
            )
        }
        for seat in seats where seat.kingAlive {
            targets.append(Target(
                id: "king:\(seat.id)",
                factionId: seat.id,
                row: seat.kingRow,
                col: seat.kingCol,
                layer: .surface,
                maxHealth: CombatRules.kingMaxHealth,
                isKing: true
            ))
        }

        var soldierDamage: [String: Double] = [:]
        var kingDamage: [String: Double] = [:]

        for fighter in fighters.sorted(by: { $0.id < $1.id }) {
            var best: (target: Target, distance: Double)?
            for target in targets {
                guard target.factionId != fighter.factionId else { continue }
                guard relation(between: fighter.factionId, and: target.factionId) == .enemy else { continue }
                guard target.layer == fighter.layer else { continue }
                let distance = hypot(target.row - fighter.row, target.col - fighter.col)
                guard distance <= fighter.range else { continue }
                if let current = best {
                    if distance > current.distance { continue }
                    if distance == current.distance, target.id >= current.target.id { continue }
                }
                best = (target, distance)
            }
            guard let hit = best else { continue }
            let damage = CombatRules.damagePercent(attack: fighter.attack, targetMaxHealth: hit.target.maxHealth)
            if hit.target.isKing {
                kingDamage[hit.target.factionId, default: 0] += damage
            } else {
                soldierDamage[hit.target.id, default: 0] += damage
            }
        }

        guard !soldierDamage.isEmpty || !kingDamage.isEmpty else { return }

        for (id, damage) in soldierDamage {
            people.update(id: id) { person in
                person.healthPercent = max(0, person.healthPercent - damage)
            }
        }
        for (factionId, damage) in kingDamage {
            guard let remaining = realmSeats.damageKing(factionId: factionId, amount: damage) else { continue }
            if remaining <= 0 {
                killKing(factionId: factionId)
            }
        }
        refreshPeopleCount()
        objectWillChange.send()
    }
}
