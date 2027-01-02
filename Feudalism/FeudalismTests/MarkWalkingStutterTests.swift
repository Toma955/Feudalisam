import Foundation
import Testing
@testable import Feudalism

@Suite("MarkWalkingStutter")
struct MarkWalkingStutterTests {

    @Test("an unchanged unit-box mark stays selected and a delayed draft clear does not wipe it")
    func unchangedBoxMarkKeepsSelection() {
        let state = makeMatch()
        state.bindMatchRuntimes()
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 20, type: .swordsman))
        let mark = [MarkedPerson(id: "a-sword", name: "Mačevalac", colorHex: "FFFFFF")]
        state.markedPeople = mark
        let draftToken = state.markedPeopleEpoch
        state.applyUnitBoxMark(mark)
        #expect(state.markedPeople.map(\.id) == ["a-sword"])
        #expect(state.markedPeopleEpoch != draftToken)
        state.discardMarkDraft(ifEpoch: draftToken)
        #expect(state.markedPeople.map(\.id) == ["a-sword"])
    }

    @Test("a changed unit-box mark replaces the previous selection")
    func changedBoxMarkReplacesSelection() {
        let state = makeMatch()
        state.bindMatchRuntimes()
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 20, type: .swordsman))
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 21, type: .archer))
        state.markedPeople = [
            MarkedPerson(id: "a-sword", name: "Mačevalac", colorHex: "FFFFFF")
        ]
        state.applyUnitBoxMark([
            MarkedPerson(id: "a-bow", name: "Strijelac", colorHex: "FFFFFF")
        ])
        #expect(state.markedPeople.map(\.id) == ["a-bow"])
    }

    @Test("walking soldiers can be marked again and sent after an unchanged box preview")
    func remarkWalkingSoldiersAfterUnchangedPreview() {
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

        let walkers = [
            MarkedPerson(id: "a-sword", name: "Mačevalac", colorHex: "FFFFFF"),
            MarkedPerson(id: "a-bow", name: "Strijelac", colorHex: "FFFFFF")
        ]
        state.applyUnitBoxMark(walkers)
        state.applyUnitBoxMark(walkers)
        #expect(state.markedPeople.map(\.id) == ["a-sword", "a-bow"])
        #expect(state.visibleMoveDestinationSlots().count == 2)
        state.sendMarkedSoldiers(row: 36, col: 18)
        #expect(state.markedPeople.map(\.id) == ["a-sword", "a-bow"])
        #expect(state.moveOrderMarker?.row == 36)
        #expect(state.moveOrderMarker?.col == 18)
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
