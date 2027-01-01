import Foundation
import Testing
@testable import Feudalism

@Suite("SoldierTypeQuickMatch")
struct SoldierTypeQuickMatchTests {

    @Test("quick match includes every SoldierType on both sides")
    func quickMatchHasEveryTypeOnBothSides() {
        let state = makeQuickMatch()
        let seats = state.realmSeats.seats
        #expect(seats.count == 2)
        for seat in seats {
            let soldiers = state.people.people.filter {
                $0.factionId == seat.id && $0.role == .soldier && $0.healthPercent > 0
            }
            let types = Set(soldiers.compactMap(\.resolvedSoldierType))
            #expect(types == Set(SoldierType.allCases))
            #expect(soldiers.count == QuickMatch.soldiersPerSide)
            #expect(soldiers.filter { $0.resolvedSoldierType == .archer }.count >= 40)
            #expect(soldiers.filter { $0.resolvedSoldierType == .archer }.count == QuickMatch.archersPerSide)
            for type in SoldierType.allCases {
                let ofType = soldiers.filter { $0.resolvedSoldierType == type }
                #expect(ofType.isEmpty == false)
                if type == .archer {
                    #expect(ofType.count >= 40)
                } else {
                    #expect(ofType.count == QuickMatch.soldiersPerOtherType)
                }
            }
            let cells = Set(soldiers.map { "\(Int($0.row.rounded())),\(Int($0.col.rounded()))" })
            #expect(cells.count == soldiers.count)
            let nearest = soldiers.map { hypot($0.row - seat.kingRow, $0.col - seat.kingCol) }.min() ?? .infinity
            #expect(nearest < 6)
        }
        let human = seats.first { $0.isPlayerFaction }!
        let opponent = seats.first { !$0.isPlayerFaction }!
        let humanSoldiers = state.people.people.filter { $0.factionId == human.id && $0.role == .soldier }
        let enemySoldiers = state.people.people.filter { $0.factionId == opponent.id && $0.role == .soldier }
        let gap = humanSoldiers.flatMap { h in
            enemySoldiers.map { hypot(h.row - $0.row, h.col - $0.col) }
        }.min() ?? 0
        #expect(gap > 40)
    }

    @Test("each type keeps its own speed, health, and attack from SoldierType")
    func eachTypeKeepsCatalogStats() {
        let state = makeQuickMatch()
        for type in SoldierType.allCases {
            let soldier = state.people.people.first { $0.resolvedSoldierType == type && $0.role == .soldier }
            #expect(soldier != nil)
            guard let soldier else { continue }
            #expect(soldier.speedFactor == type.speedFactor)
            #expect(CombatRules.maxHealth(of: soldier) == Double(type.health))
            #expect(CombatRules.attackPower(of: soldier) == Double(type.attackPower))
        }
        #expect(SoldierType.mountedArcher.speedFactor > SoldierType.heavyInfantry.speedFactor)
        #expect(SoldierType.knight.health > SoldierType.archer.health)
        #expect(SoldierType.knight.attackPower > SoldierType.archer.attackPower)
    }

    @Test("bow types use bow range, others use melee range")
    func bowTypesUseBowRange() {
        for type in SoldierType.allCases {
            let soldier = person(type: type)
            switch CombatRules.attackKind(of: soldier) {
            case .bow:
                #expect(CombatRules.usesBow(soldier))
                #expect(CombatRules.range(of: soldier) == CombatRules.bowRange)
            case .crossbow:
                #expect(CombatRules.usesBow(soldier) == false)
                #expect(CombatRules.range(of: soldier) == CombatRules.crossbowRange)
            case .spearThrow:
                #expect(CombatRules.usesBow(soldier) == false)
                #expect(CombatRules.range(of: soldier) == CombatRules.spearThrowRange)
            case .melee:
                #expect(CombatRules.usesBow(soldier) == false)
                #expect(CombatRules.range(of: soldier) == CombatRules.meleeRange)
            }
        }
        #expect(CombatRules.usesBow(person(type: .archer)))
        #expect(CombatRules.usesBow(person(type: .armoredArcher)))
        #expect(CombatRules.usesBow(person(type: .mountedArcher)))
        #expect(CombatRules.range(of: person(type: .crossbowman)) == CombatRules.crossbowRange)
        #expect(CombatRules.range(of: person(type: .spearman)) == CombatRules.spearThrowRange)
        #expect(CombatRules.range(of: person(type: .knight)) == CombatRules.meleeRange)
    }

    @Test("mounted types are marked mounted")
    func mountedTypesAreMarkedMounted() {
        let mounted: Set<SoldierType> = [.mountedArcher, .lancer, .knight]
        for type in SoldierType.allCases {
            #expect(type.isMounted == mounted.contains(type))
            #expect(person(type: type).resolvedSoldierType?.isMounted == type.isMounted)
        }
        #expect(SoldierType.mountedArcher.equipment[.horse] == 1)
        #expect(SoldierType.lancer.equipment[.horse] == 1)
        #expect(SoldierType.knight.equipment[.horse] == 1)
        #expect(SoldierType.archer.isMounted == false)
        #expect(SoldierType.heavyInfantry.isMounted == false)
    }

    @Test("the player can select, send, and fight with every type")
    func playerCanSelectSendAndFightEveryType() {
        let state = makeQuickMatch()
        guard let human = state.realmSeats.seats.first(where: { $0.isPlayerFaction }) else {
            Issue.record("Brza partija treba ljudskog igrača")
            return
        }
        let soldiers = state.people.people.filter {
            $0.factionId == human.id && $0.role == .soldier
        }
        #expect(soldiers.count == QuickMatch.soldiersPerSide)
        #expect(soldiers.filter { $0.resolvedSoldierType == .archer }.count >= 40)
        state.bindMatchRuntimes()
        for type in SoldierType.allCases {
            guard let soldier = soldiers.first(where: { $0.resolvedSoldierType == type }) else {
                Issue.record("Nedostaje \(type)")
                continue
            }
            #expect(soldier.canBeMarked)
            state.markClickedPerson(id: soldier.id)
            #expect(state.markedPeople.map(\.id) == [soldier.id])
            let start = state.people.person(id: soldier.id)!
            state.sendMarkedSoldiers(row: Int(start.row) + 8, col: Int(start.col) + 8)
            let ordered = state.people.person(id: soldier.id)!
            #expect(ordered.activity == .soldierMoving)
            state.people.advance(dt: 0.4)
            let walked = state.people.person(id: soldier.id)!
            #expect(walked.row != start.row || walked.col != start.col)
        }

        let duel = GameState(mapSize: .size200)
        duel.isSandboxPlay = false
        duel.campaign = .standard
        duel.setRealms([
            Realm(id: "alpha", name: "Alpha", lordType: .human),
            Realm(id: "beta", name: "Beta", lordType: .computer)
        ])
        duel.realmSeats.restoreSeats([
            seat(id: "alpha", name: "Alpha", kingRow: 4, kingCol: 4, player: true),
            seat(id: "beta", name: "Beta", kingRow: 40, kingCol: 40, player: false)
        ])
        duel.resetRelations()
        for (i, type) in SoldierType.allCases.enumerated() {
            duel.people.add(person(id: "a-\(type.id)", faction: "alpha", row: 20, col: 20 + Double(i), type: type))
            duel.people.add(person(id: "b-\(type.id)", faction: "beta", row: 20.8, col: 20 + Double(i), type: type))
        }
        duel.tickCombat()
        duel.landPendingBowHits()
        for type in SoldierType.allCases {
            #expect(duel.people.person(id: "a-\(type.id)")!.healthPercent < 100)
            #expect(duel.people.person(id: "b-\(type.id)")!.healthPercent < 100)
        }
    }

    private func makeQuickMatch() -> GameState {
        let state = GameState(mapSize: .size200)
        state.startQuickConflict(
            humanName: "Igrač",
            aiProfile: AILordProfileStore.shared.realmLordProfiles.first,
            presentation: .simulator
        )
        return state
    }

    private func person(type: SoldierType) -> Person {
        person(id: type.id, faction: "alpha", row: 10, col: 10, type: type)
    }

    private func person(id: String, faction: String, row: Double, col: Double, type: SoldierType) -> Person {
        Person(
            id: id,
            factionId: faction,
            colorHex: "FFFFFF",
            role: .soldier,
            activity: .soldierIdle,
            row: row,
            col: col,
            targetRow: row,
            targetCol: col,
            healthPercent: 100,
            weapon: type.mainWeapon,
            soldierType: type
        )
    }

    private func seat(id: String, name: String, kingRow: Double, kingCol: Double, player: Bool) -> RealmSeat {
        RealmSeat(
            id: id,
            realmIds: [id],
            displayName: name,
            colorHex: player ? "2E86AB" : "E74C3C",
            castleRow: kingRow,
            castleCol: kingCol,
            kingRow: kingRow,
            kingCol: kingCol,
            destinationRow: Int(kingRow),
            destinationCol: Int(kingCol),
            patrolIndex: 0,
            pauseRemaining: 0,
            walkPhase: 0,
            facing: 0,
            kingHealthPercent: 100,
            kingAlive: true,
            isPlayerFaction: player
        )
    }
}
