import Foundation
import Testing
@testable import Feudalism

@Suite("CrossbowSpearThrow")
struct CrossbowSpearThrowTests {

    @Test("crossbowman exists, is in Brza partija, and hits harder than the archer at longer range")
    func crossbowmanInQuickMatchLongerRangeStrongerHit() {
        #expect(SoldierType.allCases.contains(.crossbowman))
        #expect(SoldierType.crossbowman.displayName == "Samostrijelac")
        #expect(SoldierType.crossbowman.equipment[.crossbow] == 1)
        #expect(Good.crossbow.displayName == "samostrijel")

        let state = makeQuickMatch()
        for seat in state.realmSeats.seats {
            let soldiers = state.people.people.filter {
                $0.factionId == seat.id && $0.role == .soldier && $0.healthPercent > 0
            }
            #expect(soldiers.contains { $0.resolvedSoldierType == .crossbowman })
            #expect(soldiers.filter { $0.resolvedSoldierType == .crossbowman }.count == QuickMatch.soldiersPerOtherType)
            #expect(soldiers.filter { $0.resolvedSoldierType == .archer }.count >= 40)
            #expect(Set(soldiers.compactMap(\.resolvedSoldierType)) == Set(SoldierType.allCases))
        }

        let bow = person(type: .archer)
        let crossbow = person(type: .crossbowman)
        #expect(CombatRules.range(of: crossbow) > CombatRules.range(of: bow))
        #expect(CombatRules.range(of: crossbow) == CombatRules.crossbowRange)
        #expect(CombatRules.range(of: bow) == CombatRules.bowRange)
        #expect(CombatRules.crossbowRange > CombatRules.bowRange)
        #expect(CombatRules.crossbowRange == 14.4)
        #expect(CombatRules.bowRange == 12)
        #expect(CombatRules.crossbowRange > CombatRules.spearThrowRange)

        let archerHit = damageFrom(type: .archer)
        let crossbowHit = damageFrom(type: .crossbowman)
        #expect(crossbowHit > archerHit)
        #expect(CombatRules.attackPower(of: crossbow) == 30)
        #expect(CombatRules.attackPower(of: bow) == 12)
        #expect(CombatRules.attackPower(of: crossbow) > CombatRules.attackPower(of: bow))
    }

    @Test("spearman throw range is much shorter than bow range, and a spear throw does more damage than an archer shot")
    func spearThrowShorterAndStrongerThanArrow() {
        let bow = person(type: .archer)
        let spear = person(type: .spearman)
        let shieldSpear = person(type: .shieldSpearman)
        #expect(CombatRules.range(of: spear) == CombatRules.spearThrowRange)
        #expect(CombatRules.range(of: shieldSpear) == CombatRules.spearThrowRange)
        #expect(CombatRules.spearThrowRange < CombatRules.bowRange)
        #expect(CombatRules.spearThrowRange * 2 <= CombatRules.bowRange)
        #expect(CombatRules.range(of: person(type: .lancer)) == CombatRules.meleeRange)
        #expect(CombatRules.range(of: person(type: .swordsman)) == CombatRules.meleeRange)

        let arrow = damageFrom(type: .archer)
        let thrown = damageFrom(type: .spearman)
        let shieldThrown = damageFrom(type: .shieldSpearman)
        #expect(thrown > arrow)
        #expect(shieldThrown > arrow)
        #expect(damageFrom(type: .crossbowman) > thrown)
    }

    @Test("an ordered spear throw records a spear projectile and reduces health when it lands")
    func orderedSpearThrowRecordsAndDamagesOnLanding() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-spear", faction: "alpha", row: 20, col: 20, type: .spearman))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 22, type: .swordsman))
        let before = state.people.person(id: "b-sword")!.healthPercent
        state.markClickedPerson(id: "a-spear")
        #expect(state.selectionHasRangedSoldiers())
        #expect(state.orderMarkedBowAttack(targetId: "b-sword"))
        #expect(state.lastCombatShots.contains {
            $0.shooterId == "a-spear" && $0.projectile == .spear && $0.toRow == 20 && $0.toCol == 22
        })
        #expect(state.pendingBowHits.contains { $0.targetPersonId == "b-sword" })
        #expect(state.people.person(id: "b-sword")!.healthPercent == before)
        state.landPendingBowHits()
        #expect(state.people.person(id: "b-sword")!.healthPercent < before)
    }

    @Test("an ordered crossbow shot records a crossbow projectile and reduces health when it lands")
    func orderedCrossbowShotRecordsAndDamagesOnLanding() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-cross", faction: "alpha", row: 20, col: 20, type: .crossbowman))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 24, type: .swordsman))
        let before = state.people.person(id: "b-sword")!.healthPercent
        state.markClickedPerson(id: "a-cross")
        #expect(state.selectionHasRangedSoldiers())
        #expect(state.orderMarkedBowAttack(targetId: "b-sword"))
        #expect(state.lastCombatShots.contains {
            $0.shooterId == "a-cross" && $0.projectile == .bolt && $0.toRow == 20 && $0.toCol == 24
        })
        #expect(state.pendingBowHits.contains { $0.targetPersonId == "b-sword" })
        #expect(state.people.person(id: "b-sword")!.healthPercent == before)
        state.landPendingBowHits()
        #expect(state.people.person(id: "b-sword")!.healthPercent < before)
    }

    private func damageFrom(type: SoldierType) -> Double {
        let state = makeMatch()
        state.people.add(soldier(id: "a-hit", faction: "alpha", row: 20, col: 20, type: type))
        state.people.add(soldier(id: "b-target", faction: "beta", row: 20, col: 22, type: .swordsman))
        let before = state.people.person(id: "b-target")!.healthPercent
        state.tickCombat()
        state.landPendingBowHits()
        return before - state.people.person(id: "b-target")!.healthPercent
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

    private func makeMatch() -> GameState {
        let state = GameState(mapSize: .size200)
        state.isSandboxPlay = false
        state.campaign = .standard
        state.setRealms([
            Realm(id: "alpha", name: "Alpha", lordType: .human),
            Realm(id: "beta", name: "Beta", lordType: .computer)
        ])
        state.realmSeats.restoreSeats([
            seat(id: "alpha", name: "Alpha", kingRow: 4, kingCol: 4, player: true),
            seat(id: "beta", name: "Beta", kingRow: 10, kingCol: 11, player: false)
        ])
        state.resetRelations()
        return state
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

    private func person(type: SoldierType) -> Person {
        soldier(id: type.id, faction: "alpha", row: 10, col: 10, type: type)
    }

    private func soldier(id: String, faction: String, row: Double, col: Double, type: SoldierType) -> Person {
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
}
