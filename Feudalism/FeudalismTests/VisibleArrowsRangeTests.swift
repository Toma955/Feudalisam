import Foundation
import Testing
@testable import Feudalism

@Suite("VisibleArrowsRange")
struct VisibleArrowsRangeTests {

    @Test("an archer shot stays available for drawing until the projectile can be shown, and is recorded as an arrow")
    func archerShotStaysUntilDrawn() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 20, type: .archer))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 24, type: .swordsman))
        state.tickCombat()
        #expect(state.lastCombatShots.contains {
            $0.shooterId == "a-bow" && $0.projectile == .arrow && $0.isBow
        })
        #expect(state.undrawnCombatShots.contains {
            $0.shooterId == "a-bow" && $0.projectile == .arrow
        })

        let before = state.people.person(id: "b-sword")!.healthPercent
        state.people.update(id: "b-sword") { person in
            person.row = 80
            person.col = 80
            person.targetRow = 80
            person.targetCol = 80
        }
        state.tickCombat()
        #expect(state.lastCombatShots.contains { $0.shooterId == "a-bow" } == false)
        #expect(state.undrawnCombatShots.contains {
            $0.shooterId == "a-bow" && $0.projectile == .arrow
        })

        let drawn = state.takeUndrawnCombatShots()
        #expect(drawn.contains { $0.shooterId == "a-bow" && $0.projectile == .arrow })
        #expect(state.undrawnCombatShots.isEmpty)
        #expect(state.pendingBowHits.contains { $0.targetPersonId == "b-sword" })
        #expect(state.people.person(id: "b-sword")!.healthPercent == before)
        state.landPendingBowHits()
        #expect(state.people.person(id: "b-sword")!.healthPercent < before)
    }

    @Test("selecting archers can turn the range circles on, and the circle radius matches bow range")
    func selectingArchersShowsBowRangeCircles() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 20, type: .archer))
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 21, type: .swordsman))
        state.markClickedPerson(id: "a-sword")
        #expect(state.selectionShowsBowRangeButton() == false)
        #expect(state.selectedRangeCircles().isEmpty)

        state.markClickedPerson(id: "a-bow")
        #expect(state.selectionShowsBowRangeButton())
        #expect(state.showsArcherRangeCircles == false)
        #expect(state.selectedRangeCircles().isEmpty)

        state.toggleArcherRangeCircles()
        #expect(state.showsArcherRangeCircles)
        let circles = state.selectedRangeCircles()
        #expect(circles.count == 1)
        #expect(circles.first?.personId == "a-bow")
        #expect(circles.first?.range == CombatRules.bowRange)
        #expect(circles.first?.range == 12)

        state.toggleArcherRangeCircles()
        #expect(state.showsArcherRangeCircles == false)
        #expect(state.selectedRangeCircles().isEmpty)
        #expect(state.selectionShowsBowRangeButton())
    }

    @Test("clearing the selection turns the circles off")
    func clearingSelectionHidesRangeCircles() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 20, type: .archer))
        state.people.add(soldier(id: "a-armored", faction: "alpha", row: 20, col: 20, type: .armoredArcher))
        state.markedPeople = [
            MarkedPerson(id: "a-bow", name: "Strijelac", colorHex: "FFFFFF"),
            MarkedPerson(id: "a-armored", name: "Oklopljeni strijelac", colorHex: "FFFFFF")
        ]
        #expect(state.selectionShowsBowRangeButton())
        state.toggleArcherRangeCircles()
        #expect(state.selectedRangeCircles().count == 1)
        #expect(state.selectedRangeCircles().first?.range == CombatRules.bowRange)

        state.clearMarkedPeople()
        #expect(state.markedPeople.isEmpty)
        #expect(state.showsArcherRangeCircles == false)
        #expect(state.selectionShowsBowRangeButton() == false)
        #expect(state.selectedRangeCircles().isEmpty)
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
