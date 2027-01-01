import Foundation
import Testing
@testable import Feudalism

@Suite("GroupBarArrowsClear")
struct GroupBarArrowsClearTests {

    @Test("a mixed selection groups by soldier type and choosing one type keeps only that type")
    func mixedSelectionGroupsByType() {
        let state = makeMatch()
        state.people.add(soldier(id: "sword-1", faction: "alpha", row: 20, col: 20, type: .swordsman))
        state.people.add(soldier(id: "sword-2", faction: "alpha", row: 20, col: 21, type: .swordsman))
        state.people.add(soldier(id: "sword-3", faction: "alpha", row: 21, col: 20, type: .swordsman))
        state.people.add(soldier(id: "bow-1", faction: "alpha", row: 21, col: 21, type: .archer))
        state.people.add(soldier(id: "bow-2", faction: "alpha", row: 22, col: 20, type: .archer))
        state.markedPeople = [
            MarkedPerson(id: "sword-1", name: "Mačevalac", colorHex: "FFFFFF"),
            MarkedPerson(id: "sword-2", name: "Mačevalac", colorHex: "FFFFFF"),
            MarkedPerson(id: "sword-3", name: "Mačevalac", colorHex: "FFFFFF"),
            MarkedPerson(id: "bow-1", name: "Strijelac", colorHex: "FFFFFF"),
            MarkedPerson(id: "bow-2", name: "Strijelac", colorHex: "FFFFFF"),
            MarkedPerson(id: MarkedPerson.kingId("alpha"), name: "Kralj", colorHex: "2E86AB")
        ]

        let groups = state.markedSelectionGroups()
        #expect(groups.contains { $0.isKing && $0.count == 1 && $0.name == "Kralj" })
        let swords = groups.first { $0.id == "soldier:swordsman" }
        let bows = groups.first { $0.id == "soldier:archer" }
        #expect(swords?.name == "Mačevalac")
        #expect(swords?.count == 3)
        #expect(bows?.name == "Strijelac")
        #expect(bows?.count == 2)
        #expect(groups.filter { !$0.isKing }.count == 2)

        guard let swords else {
            Issue.record("Mješovita grupa treba unos Mačevalac")
            return
        }
        state.selectOnlyMarkedGroup(swords)
        #expect(Set(state.markedPeople.map(\.id)) == Set(["sword-1", "sword-2", "sword-3"]))
        #expect(state.markedPeople.contains { $0.id.hasPrefix("king:") } == false)
        #expect(state.markedSelectionGroups().count == 1)
        #expect(state.markedSelectionGroups().first?.name == "Mačevalac")
        #expect(state.markedSelectionGroups().first?.soldierType == .swordsman)
    }

    @Test("several swordsmen and several spearmen make one group each, and choosing spearmen keeps only spearmen")
    func swordsmenAndSpearmenGroupThenSelectSpearmen() {
        let state = makeMatch()
        state.people.add(soldier(id: "sword-1", faction: "alpha", row: 20, col: 20, type: .swordsman))
        state.people.add(soldier(id: "sword-2", faction: "alpha", row: 20, col: 21, type: .swordsman))
        state.people.add(soldier(id: "sword-3", faction: "alpha", row: 21, col: 20, type: .swordsman))
        state.people.add(soldier(id: "spear-1", faction: "alpha", row: 21, col: 21, type: .spearman))
        state.people.add(soldier(id: "spear-2", faction: "alpha", row: 22, col: 20, type: .spearman))
        state.people.add(soldier(id: "spear-3", faction: "alpha", row: 22, col: 21, type: .spearman))
        state.markedPeople = [
            MarkedPerson(id: "sword-1", name: "Mačevalac", colorHex: "FFFFFF"),
            MarkedPerson(id: "sword-2", name: "Mačevalac", colorHex: "FFFFFF"),
            MarkedPerson(id: "sword-3", name: "Mačevalac", colorHex: "FFFFFF"),
            MarkedPerson(id: "spear-1", name: "Kopljanik", colorHex: "FFFFFF"),
            MarkedPerson(id: "spear-2", name: "Kopljanik", colorHex: "FFFFFF"),
            MarkedPerson(id: "spear-3", name: "Kopljanik", colorHex: "FFFFFF"),
            MarkedPerson(id: MarkedPerson.kingId("alpha"), name: "Kralj", colorHex: "2E86AB")
        ]

        let groups = state.markedSelectionGroups()
        #expect(groups.filter { $0.soldierType == .swordsman }.count == 1)
        #expect(groups.filter { $0.soldierType == .spearman }.count == 1)
        #expect(groups.filter { !$0.isKing }.count == 2)
        let swords = groups.first { $0.soldierType == .swordsman }
        let spears = groups.first { $0.soldierType == .spearman }
        #expect(swords?.name == "Mačevalac")
        #expect(swords?.count == 3)
        #expect(spears?.name == "Kopljanik")
        #expect(spears?.count == 3)
        #expect(groups.contains { $0.isKing && $0.count == 1 })
        #expect(Set(SoldierType.allCases.map(\.displayName)).count == SoldierType.allCases.count)

        guard let spears else {
            Issue.record("Mješovita grupa treba unos Kopljanik")
            return
        }
        state.selectOnlyMarkedGroup(spears)
        #expect(Set(state.markedPeople.map(\.id)) == Set(["spear-1", "spear-2", "spear-3"]))
        #expect(state.markedPeople.contains { $0.id.hasPrefix("king:") } == false)
        #expect(state.people.people.filter { state.markedPeople.map(\.id).contains($0.id) }.allSatisfy { $0.resolvedSoldierType == .spearman })
        #expect(state.markedSelectionGroups().count == 1)
        #expect(state.markedSelectionGroups().first?.soldierType == .spearman)
        #expect(state.markedSelectionGroups().first?.name == "Kopljanik")
    }

    @Test("a bow shot reduces target health and is recorded as a bow shot")
    func bowShotRecordsAndDamages() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 20, type: .archer))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 24, type: .swordsman))
        let before = state.people.person(id: "b-sword")!.healthPercent
        state.tickCombat()
        #expect(state.lastCombatShots.contains { $0.shooterId == "a-bow" && $0.isBow })
        #expect(state.people.person(id: "b-sword")!.healthPercent == before)
        state.landPendingBowHits()
        #expect(state.people.person(id: "b-sword")!.healthPercent < before)

        let kingFight = makeMatch()
        kingFight.people.add(soldier(id: "a-mounted", faction: "alpha", row: 10, col: 8, type: .mountedArcher))
        let kingBefore = kingFight.seat(of: "beta")!.kingHealthPercent
        kingFight.tickCombat()
        #expect(kingFight.lastCombatShots.contains { $0.shooterId == "a-mounted" && $0.isBow })
        #expect(kingFight.seat(of: "beta")!.kingHealthPercent == kingBefore)
        kingFight.landPendingBowHits()
        #expect(kingFight.seat(of: "beta")!.kingHealthPercent < kingBefore)

        let armored = makeMatch()
        armored.people.add(soldier(id: "a-armored", faction: "alpha", row: 30, col: 30, type: .armoredArcher))
        armored.people.add(soldier(id: "b-spear", faction: "beta", row: 30, col: 34, type: .spearman))
        armored.tickCombat()
        #expect(armored.lastCombatShots.contains { $0.shooterId == "a-armored" && $0.isBow })
        armored.landPendingBowHits()
        #expect(armored.people.person(id: "b-spear")!.healthPercent < 100)

        let melee = makeMatch()
        melee.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 20, type: .swordsman))
        melee.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 21, type: .swordsman))
        melee.tickCombat()
        #expect(melee.lastCombatShots.contains { $0.isBow } == false)
        #expect(melee.people.person(id: "b-sword")!.healthPercent < 100)
    }

    @Test("sending marked soldiers clears the selection")
    func sendClearsSelection() {
        let state = makeMatch()
        state.bindMatchRuntimes()
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 20, type: .swordsman))
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 21, type: .archer))
        state.markClickedPerson(id: "a-sword")
        state.markedPeople.append(MarkedPerson(id: "a-bow", name: "Strijelac", colorHex: "FFFFFF"))
        state.groundMark = GroundMark(originRow: 19, originCol: 19, farRow: 21, farCol: 22)
        #expect(state.markedPeople.count == 2)
        state.sendMarkedSoldiers(row: 28, col: 28)
        #expect(state.people.person(id: "a-sword")?.activity == .soldierMoving)
        #expect(state.people.person(id: "a-bow")?.activity == .soldierMoving)
        #expect(state.markedPeople.isEmpty)
        #expect(state.groundMark == nil)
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
