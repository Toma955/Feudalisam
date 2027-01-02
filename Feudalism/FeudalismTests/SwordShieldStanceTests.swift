import Foundation
import Testing
@testable import Feudalism

@Suite("SwordShieldStance")
struct SwordShieldStanceTests {

    @Test("the stance control shows for selected soldiers, including a melee-only group")
    func stanceControlShowsForSoldiers() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 20, type: .swordsman))
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 21, type: .archer))
        #expect(state.selectionShowsCombatStanceButton() == false)
        state.markClickedPerson(id: "a-sword")
        #expect(state.selectionShowsCombatStanceButton())
        #expect(state.selectionShowsBowRangeButton() == false)
        state.markClickedPerson(id: "a-bow")
        #expect(state.selectionShowsCombatStanceButton())
        #expect(state.selectionShowsBowRangeButton())
    }

    @Test("sword or shield stays on those soldiers after the selection is cleared")
    func stancePersistsAfterSelectionClears() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 20, type: .swordsman))
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 21, type: .archer))
        state.markedPeople = [
            MarkedPerson(id: "a-sword", name: "Mačevalac", colorHex: "FFFFFF"),
            MarkedPerson(id: "a-bow", name: "Strijelac", colorHex: "FFFFFF")
        ]
        state.setMarkedCombatStance(.shield)
        let groupId = state.people.person(id: "a-sword")?.combatGroupId
        #expect(groupId != nil)
        #expect(state.people.person(id: "a-bow")?.combatGroupId == groupId)
        state.clearMarkedPeople()
        #expect(state.markedPeople.isEmpty)
        #expect(SoldierCombatBehavior.stance(of: state.people.person(id: "a-sword")!) == .shield)
        #expect(SoldierCombatBehavior.stance(of: state.people.person(id: "a-bow")!) == .shield)
        #expect(state.people.person(id: "a-sword")?.combatGroupId == groupId)
    }

    @Test("default sword soldiers still fight when an enemy is in range")
    func defaultSwordStillAutoFights() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 20, type: .swordsman))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 21, type: .swordsman))
        state.tickCombat()
        #expect(state.people.person(id: "a-sword")!.healthPercent < 100)
        #expect(state.people.person(id: "b-sword")!.healthPercent < 100)
    }

    @Test("a shield soldier does not start a fight when an enemy is already in range")
    func shieldDoesNotStartFight() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 20, type: .swordsman, stance: .shield))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 21, type: .swordsman, stance: .shield))
        state.tickCombat()
        #expect(state.people.person(id: "a-sword")!.healthPercent == 100)
        #expect(state.people.person(id: "b-sword")!.healthPercent == 100)
        #expect(state.lastCombatShots.isEmpty)
    }

    @Test("a shield soldier strikes back at the attacker in own range and does not pull the group")
    func shieldStrikesBackWithoutPullingGroup() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-hit", faction: "alpha", row: 20, col: 20, type: .swordsman, stance: .shield, group: "hold"))
        state.people.add(soldier(id: "a-near", faction: "alpha", row: 20, col: 18.5, type: .swordsman, stance: .shield, group: "hold"))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 21, type: .swordsman, stance: .sword))
        state.tickCombat()
        #expect(state.people.person(id: "a-hit")!.healthPercent < 100)
        #expect(state.people.person(id: "b-sword")!.healthPercent < 100)
        #expect(state.lastCombatShots.contains { $0.shooterId == "a-hit" })
        #expect(state.lastCombatShots.contains { $0.shooterId == "a-near" } == false)
        #expect(state.people.person(id: "a-near")?.activity != .soldierMoving)
    }

    @Test("a sword archer shoots on its own when an enemy enters bow range")
    func swordArcherShootsWhenEnemyEntersRange() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 20, type: .archer, stance: .sword))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 24, type: .swordsman, stance: .shield))
        state.tickCombat()
        #expect(state.lastCombatShots.contains { $0.shooterId == "a-bow" && $0.projectile == .arrow })
    }

    @Test("a shield archer does not shoot just because an enemy entered bow range")
    func shieldArcherHoldsFire() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 20, type: .archer, stance: .shield))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 24, type: .swordsman, stance: .shield))
        state.tickCombat()
        #expect(state.lastCombatShots.contains { $0.shooterId == "a-bow" } == false)
        #expect(state.people.person(id: "b-sword")!.healthPercent == 100)
    }

    @Test("sword melee in the same group walk toward an enemy that entered the group's fight")
    func swordMeleeJoinGroupFight() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 20, type: .archer, stance: .sword, group: "rush"))
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 18, type: .swordsman, stance: .sword, group: "rush"))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 24, type: .swordsman, stance: .shield))
        state.tickCombat()
        #expect(state.lastCombatShots.contains { $0.shooterId == "a-bow" })
        let melee = state.people.person(id: "a-sword")!
        #expect(melee.activity == .soldierMoving)
        #expect(melee.attackTargetId == "b-sword")
        #expect(hypot(melee.targetRow - 20, melee.targetCol - 24) < 0.01)
    }

    @Test("an ordered archer attack still works in shield stance")
    func orderedAttackStillWorksInShield() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 20, type: .archer, stance: .shield))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 24, type: .swordsman, stance: .shield))
        state.markClickedPerson(id: "a-bow")
        #expect(state.orderMarkedBowAttack(targetId: "b-sword"))
        #expect(state.lastCombatShots.contains { $0.shooterId == "a-bow" && $0.isBow })
        #expect(state.markedPeople.map(\.id) == ["a-bow"])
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

    private func soldier(
        id: String,
        faction: String,
        row: Double,
        col: Double,
        type: SoldierType,
        stance: CombatStance? = nil,
        group: String? = nil
    ) -> Person {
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
            soldierType: type,
            combatStance: stance,
            combatGroupId: group
        )
    }
}
