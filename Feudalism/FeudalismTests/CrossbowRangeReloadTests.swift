import Foundation
import Testing
@testable import Feudalism

@Suite("CrossbowRangeReload")
struct CrossbowRangeReloadTests {

    @Test("a crossbowman fires a bolt past bow range and the bolt damage lands on arrival")
    func crossbowFiresPastBowRangeAndDamagesOnLanding() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-cross", faction: "alpha", row: 20, col: 20, type: .crossbowman))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 33, type: .swordsman))
        let distance = hypot(20.0 - 20.0, 33.0 - 20.0)
        #expect(distance > CombatRules.bowRange)
        #expect(distance <= CombatRules.crossbowRange)

        let before = state.people.person(id: "b-sword")!.healthPercent
        state.tickCombat()
        #expect(state.lastCombatShots.contains {
            $0.shooterId == "a-cross" && $0.projectile == .bolt && $0.toRow == 20 && $0.toCol == 33
        })
        #expect(state.undrawnCombatShots.contains {
            $0.shooterId == "a-cross" && $0.projectile == .bolt
        })
        #expect(state.pendingBowHits.contains { $0.targetPersonId == "b-sword" })
        #expect(state.people.person(id: "b-sword")!.healthPercent == before)
        state.landPendingBowHits()
        #expect(state.people.person(id: "b-sword")!.healthPercent < before)
        #expect(CombatRules.isReloading(state.people.person(id: "a-cross")!))
    }

    @Test("an ordered crossbow shot uses the new range and records a bolt")
    func orderedCrossbowShotUsesLongerRange() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-cross", faction: "alpha", row: 20, col: 20, type: .crossbowman))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 33, type: .swordsman))
        state.markClickedPerson(id: "a-cross")
        #expect(state.selectionHasRangedSoldiers())
        #expect(state.orderMarkedBowAttack(targetId: "b-sword"))
        #expect(state.lastCombatShots.contains {
            $0.shooterId == "a-cross" && $0.projectile == .bolt && $0.toRow == 20 && $0.toCol == 33
        })
        #expect(state.people.person(id: "a-cross")?.activity != .soldierMoving)
        #expect(state.pendingBowHits.contains { $0.targetPersonId == "b-sword" })
    }

    @Test("a reloading crossbowman does not fire, and fires again after three seconds of match time")
    func crossbowReloadBlocksThenAllowsTheNextShot() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-cross", faction: "alpha", row: 20, col: 20, type: .crossbowman))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 24, type: .swordsman))
        state.tickCombat()
        #expect(state.lastCombatShots.contains { $0.shooterId == "a-cross" && $0.projectile == .bolt })
        #expect(state.people.person(id: "a-cross")?.rangedReloadRemaining == CombatRules.crossbowReloadSeconds)

        state.landPendingBowHits()
        state.tickCombat()
        #expect(state.lastCombatShots.contains { $0.shooterId == "a-cross" } == false)
        #expect(state.pendingBowHits.isEmpty)

        state.advanceCrossbowReload(dt: CombatRules.crossbowReloadSeconds - 0.1)
        #expect(CombatRules.isReloading(state.people.person(id: "a-cross")!))
        state.tickCombat()
        #expect(state.lastCombatShots.contains { $0.shooterId == "a-cross" } == false)

        state.advanceCrossbowReload(dt: 0.1)
        #expect(CombatRules.isReloading(state.people.person(id: "a-cross")!) == false)
        state.tickCombat()
        #expect(state.lastCombatShots.contains { $0.shooterId == "a-cross" && $0.projectile == .bolt })
    }

    @Test("an archer still fires on the next combat tick")
    func archerKeepsItsFireRate() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 20, type: .archer))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 24, type: .swordsman))
        state.tickCombat()
        #expect(state.lastCombatShots.contains { $0.shooterId == "a-bow" && $0.projectile == .arrow })
        #expect(state.people.person(id: "a-bow")?.rangedReloadRemaining == nil)
        state.landPendingBowHits()
        state.tickCombat()
        #expect(state.lastCombatShots.contains { $0.shooterId == "a-bow" && $0.projectile == .arrow })
    }

    @Test("selecting a crossbowman can show a range circle at the new crossbow range")
    func selectedCrossbowmanShowsLongerRangeCircle() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-cross", faction: "alpha", row: 20, col: 20, type: .crossbowman))
        state.markClickedPerson(id: "a-cross")
        #expect(state.selectionShowsBowRangeButton())
        state.toggleArcherRangeCircles()
        let circles = state.selectedRangeCircles()
        #expect(circles.count == 1)
        #expect(circles.first?.range == CombatRules.crossbowRange)
        #expect(circles.first?.range == 14.4)
        #expect((circles.first?.range ?? 0) > CombatRules.bowRange)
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
