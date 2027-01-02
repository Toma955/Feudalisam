import Foundation
import Testing
@testable import Feudalism

@Suite("RemarkMovingSoldiers")
struct RemarkMovingSoldiersTests {

    @Test("a delayed draft clear does not wipe a newer mark")
    func staleDraftClearKeepsNewerMark() {
        let state = makeMatch()
        state.bindMatchRuntimes()
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 20, type: .swordsman))
        state.markedPeople = [
            MarkedPerson(id: "a-sword", name: "Mačevalac", colorHex: "FFFFFF")
        ]
        let draftToken = state.markedPeopleEpoch
        state.markClickedPerson(id: "a-sword")
        state.discardMarkDraft(ifEpoch: draftToken)
        #expect(state.markedPeople.map(\.id) == ["a-sword"])
    }

    @Test("a draft clear with the current token still drops the mark")
    func currentDraftClearDropsMark() {
        let state = makeMatch()
        state.bindMatchRuntimes()
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 20, type: .swordsman))
        state.markedPeople = [
            MarkedPerson(id: "a-sword", name: "Mačevalac", colorHex: "FFFFFF")
        ]
        state.moveOrderMarker = MoveOrderMarker(row: 28, col: 28, layer: .surface)
        let token = state.markedPeopleEpoch
        state.discardMarkDraft(ifEpoch: token)
        #expect(state.markedPeople.isEmpty)
        #expect(state.groundMark == nil)
        #expect(state.moveOrderMarker == nil)
    }

    @Test("walking soldiers can be marked again and sent to a new cell")
    func remarkWalkingSoldiersAndSendAgain() {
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
        #expect(state.people.person(id: "a-sword")?.activity == .soldierMoving)
        #expect(state.people.person(id: "a-bow")?.activity == .soldierMoving)

        let draftToken = state.markedPeopleEpoch
        state.markClickedPerson(id: "a-sword")
        state.discardMarkDraft(ifEpoch: draftToken)
        #expect(state.markedPeople.map(\.id) == ["a-sword"])

        state.markedPeople = [
            MarkedPerson(id: "a-sword", name: "Mačevalac", colorHex: "FFFFFF"),
            MarkedPerson(id: "a-bow", name: "Strijelac", colorHex: "FFFFFF")
        ]
        state.sendMarkedSoldiers(row: 36, col: 18)
        #expect(state.markedPeople.map(\.id) == ["a-sword", "a-bow"])
        #expect(state.people.person(id: "a-sword")?.activity == .soldierMoving)
        #expect(state.people.person(id: "a-bow")?.activity == .soldierMoving)
        #expect(state.moveOrderMarker?.row == 36)
        #expect(state.moveOrderMarker?.col == 18)
        let sword = state.people.person(id: "a-sword")
        let bow = state.people.person(id: "a-bow")
        #expect(hypot((sword?.targetRow ?? 0) - 36, (sword?.targetCol ?? 0) - 18) < 4)
        #expect(hypot((bow?.targetRow ?? 0) - 36, (bow?.targetCol ?? 0) - 18) < 4)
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
