import Foundation
import Testing
@testable import Feudalism

@Suite("ArcherAttackOrder")
struct ArcherAttackOrderTests {

    @Test("a selected archer ordered to attack an enemy records a bow shot toward that enemy")
    func orderedAttackRecordsBowShot() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 20, type: .archer))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 24, type: .swordsman))
        state.markClickedPerson(id: "a-bow")
        #expect(state.orderMarkedBowAttack(targetId: "b-sword"))
        #expect(state.lastCombatShots.contains {
            $0.shooterId == "a-bow" && $0.isBow && $0.toRow == 20 && $0.toCol == 24
        })
        #expect(state.pendingBowHits.contains { $0.targetPersonId == "b-sword" })
    }

    @Test("the shot reduces that enemy’s health when the arrow lands")
    func orderedShotDamagesWhenArrowLands() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 20, type: .archer))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 24, type: .swordsman))
        let before = state.people.person(id: "b-sword")!.healthPercent
        state.markClickedPerson(id: "a-bow")
        #expect(state.orderMarkedBowAttack(targetId: "b-sword"))
        #expect(state.people.person(id: "b-sword")!.healthPercent == before)
        state.landPendingBowHits()
        #expect(state.people.person(id: "b-sword")!.healthPercent < before)
    }

    @Test("an attack order does not target an ally")
    func attackOrderIgnoresAlly() {
        let state = makeMatch()
        state.campaign = CampaignSettings(type: .economic, economicTarget: 100_000)
        #expect(state.setRelation(.ally, between: "alpha", and: "beta") == nil)
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 20, type: .archer))
        state.people.add(soldier(id: "b-ally", faction: "beta", row: 20, col: 24, type: .swordsman))
        state.markClickedPerson(id: "a-bow")
        #expect(state.isEnemyAttackTarget("b-ally") == false)
        #expect(state.orderMarkedBowAttack(targetId: "b-ally") == false)
        #expect(state.lastCombatShots.contains { $0.shooterId == "a-bow" } == false)
        #expect(state.pendingBowHits.isEmpty)
        state.landPendingBowHits()
        #expect(state.people.person(id: "b-ally")!.healthPercent == 100)
        #expect(state.markedPeople.map(\.id) == ["a-bow"])
    }

    @Test("after the attack order the selection is cleared")
    func attackOrderClearsSelection() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 20, type: .archer))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 24, type: .swordsman))
        state.markClickedPerson(id: "a-bow")
        state.groundMark = GroundMark(originRow: 19, originCol: 19, farRow: 21, farCol: 21)
        #expect(state.markedPeople.map(\.id) == ["a-bow"])
        #expect(state.orderMarkedBowAttack(targetId: "b-sword"))
        #expect(state.markedPeople.isEmpty)
        #expect(state.groundMark == nil)
        #expect(state.attackHoverTargetId == nil)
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
