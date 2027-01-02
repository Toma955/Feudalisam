import Foundation
import Testing
@testable import Feudalism

@Suite("KeepArmySelection")
struct KeepArmySelectionTests {

    @Test("sending the marked army keeps the same selection for another order")
    func sendKeepsSelectionForAnotherOrder() {
        let state = makeMatch()
        state.bindMatchRuntimes()
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 20, type: .swordsman))
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 21, type: .archer))
        state.markedPeople = [
            MarkedPerson(id: "a-sword", name: "Mačevalac", colorHex: "FFFFFF"),
            MarkedPerson(id: "a-bow", name: "Strijelac", colorHex: "FFFFFF")
        ]
        state.sendMarkedSoldiers(row: 28, col: 28)
        #expect(state.markedPeople.map(\.id) == ["a-sword", "a-bow"])
        #expect(state.moveOrderMarker?.row == 28)
        #expect(state.visibleMoveDestinationSlots().count == 2)
        state.sendMarkedSoldiers(row: 36, col: 18)
        #expect(state.markedPeople.map(\.id) == ["a-sword", "a-bow"])
        #expect(state.moveOrderMarker?.row == 36)
        #expect(state.moveOrderMarker?.col == 18)
        #expect(state.people.person(id: "a-sword")?.activity == .soldierMoving)
        #expect(state.people.person(id: "a-bow")?.activity == .soldierMoving)
    }

    @Test("a ranged attack order keeps the player selection")
    func rangedAttackKeepsPlayerSelection() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 20, type: .archer))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 24, type: .swordsman))
        state.markClickedPerson(id: "a-bow")
        #expect(state.orderMarkedBowAttack(targetId: "b-sword"))
        #expect(state.markedPeople.map(\.id) == ["a-bow"])
        #expect(state.lastCombatShots.contains { $0.shooterId == "a-bow" && $0.isBow })
    }

    @Test("dismissing the army selection clears the mark and the destination marker")
    func dismissClearsSelectionAndMarker() {
        let state = makeMatch()
        state.bindMatchRuntimes()
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 20, type: .swordsman))
        state.markClickedPerson(id: "a-sword")
        state.sendMarkedSoldiers(row: 28, col: 28)
        #expect(state.markedPeople.map(\.id) == ["a-sword"])
        state.dismissArmySelection()
        #expect(state.markedPeople.isEmpty)
        #expect(state.moveOrderMarker == nil)
        #expect(state.groundMark == nil)
    }

    @Test("a new mark replaces the previous army selection")
    func newMarkReplacesOldSelection() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 20, type: .swordsman))
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 21, type: .archer))
        state.markClickedPerson(id: "a-sword")
        state.sendMarkedSoldiers(row: 28, col: 28)
        state.markClickedPerson(id: "a-bow")
        #expect(state.markedPeople.map(\.id) == ["a-bow"])
    }

    @Test("a fallen soldier leaves the kept selection")
    func fallenSoldierLeavesSelection() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 20, type: .swordsman))
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 21, type: .archer))
        state.markedPeople = [
            MarkedPerson(id: "a-sword", name: "Mačevalac", colorHex: "FFFFFF"),
            MarkedPerson(id: "a-bow", name: "Strijelac", colorHex: "FFFFFF")
        ]
        state.sendMarkedSoldiers(row: 28, col: 28)
        state.people.update(id: "a-sword") { $0.healthPercent = 0 }
        state.removeFallenSoldiers()
        #expect(state.markedPeople.map(\.id) == ["a-bow"])
    }

    @Test("an AI ranged attack still clears only the AI mark")
    func aiAttackLeavesPlayerSelection() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 24, type: .swordsman))
        state.people.add(soldier(id: "b-bow", faction: "beta", row: 20, col: 20, type: .archer))
        state.markClickedPerson(id: "a-sword")
        state.aiMarkedByFaction["beta"] = [
            MarkedPerson(id: "b-bow", name: "Strijelac", colorHex: "FFFFFF")
        ]
        #expect(state.orderMarkedBowAttack(targetId: "a-sword", factionId: "beta"))
        #expect((state.aiMarkedByFaction["beta"] ?? []).isEmpty)
        #expect(state.markedPeople.map(\.id) == ["a-sword"])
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
