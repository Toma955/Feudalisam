import Foundation
import Testing
@testable import Feudalism

@Suite("MoveDestinationSlots")
struct MoveDestinationSlotTests {

    @Test("send lists the same formation slots the soldiers were given")
    func sendShowsAssignedFormationSlots() {
        let state = makeMatch()
        state.bindMatchRuntimes()
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 20, type: .swordsman))
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 21, type: .archer))
        state.people.add(soldier(id: "a-spear", faction: "alpha", row: 21, col: 20, type: .spearman))
        state.markedPeople = [
            MarkedPerson(id: "a-sword", name: "Mačevalac", colorHex: "FFFFFF"),
            MarkedPerson(id: "a-bow", name: "Strijelac", colorHex: "FFFFFF"),
            MarkedPerson(id: "a-spear", name: "Kopljanik", colorHex: "FFFFFF")
        ]
        state.sendMarkedSoldiers(row: 28, col: 28)
        #expect(state.markedPeople.count == 3)
        let slots = state.visibleMoveDestinationSlots()
        #expect(slots.count == 3)
        for id in ["a-sword", "a-bow", "a-spear"] {
            let person = state.people.person(id: id)
            let slot = slots.first { $0.personId == id }
            #expect(person?.activity == .soldierMoving)
            #expect(slot != nil)
            #expect(slot?.row == person?.targetRow)
            #expect(slot?.col == person?.targetCol)
        }
        let unique = Set(slots.map { "\($0.row),\($0.col)" })
        #expect(unique.count == 3)
        #expect(slots.contains { $0.row == 28 && $0.col == 28 })
    }

    @Test("marking walking soldiers shows only their destination slots")
    func remarkingWalkersShowsTheirSlots() {
        let state = makeMatch()
        state.bindMatchRuntimes()
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 20, type: .swordsman))
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 21, type: .archer))
        state.markedPeople = [
            MarkedPerson(id: "a-sword", name: "Mačevalac", colorHex: "FFFFFF"),
            MarkedPerson(id: "a-bow", name: "Strijelac", colorHex: "FFFFFF")
        ]
        state.sendMarkedSoldiers(row: 28, col: 28)
        #expect(state.visibleMoveDestinationSlots().count == 2)
        state.markedPeople = [
            MarkedPerson(id: "a-bow", name: "Strijelac", colorHex: "FFFFFF")
        ]
        let slots = state.visibleMoveDestinationSlots()
        #expect(slots.count == 1)
        #expect(slots.first?.personId == "a-bow")
        #expect(slots.first?.row == state.people.person(id: "a-bow")?.targetRow)
        #expect(slots.first?.col == state.people.person(id: "a-bow")?.targetCol)
    }

    @Test("a destination slot leaves when that soldier has arrived")
    func arrivedSoldierDropsSlot() {
        let state = makeMatch()
        state.bindMatchRuntimes()
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 20, type: .swordsman))
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 21, type: .archer))
        state.markedPeople = [
            MarkedPerson(id: "a-sword", name: "Mačevalac", colorHex: "FFFFFF"),
            MarkedPerson(id: "a-bow", name: "Strijelac", colorHex: "FFFFFF")
        ]
        state.sendMarkedSoldiers(row: 28, col: 28)
        guard let sword = state.people.person(id: "a-sword") else {
            Issue.record("Nema mačevaoca")
            return
        }
        state.people.update(id: "a-sword") {
            $0.row = sword.targetRow
            $0.col = sword.targetCol
            $0.activity = .soldierIdle
        }
        let slots = state.visibleMoveDestinationSlots()
        #expect(slots.contains { $0.personId == "a-sword" } == false)
        #expect(slots.contains { $0.personId == "a-bow" })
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
