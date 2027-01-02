import Foundation
import Testing
@testable import Feudalism

@Suite("MoveOrderPath")
struct MoveOrderPathTests {

    @Test("open earth path goes straight to the ordered cell")
    func openEarthPathIsStraight() {
        let surface = QuickMatch.makeEmptyEarthMap()
        let underground = GameMap.makeFilledUnderground(rows: surface.rows, cols: surface.cols)
        let logic = MapLogic(surface: surface, underground: underground, terrainKey: "quick-earth")
        let finder = PathFinder()
        let path = finder.path(
            in: logic,
            from: PathPoint(row: 60, col: 60),
            to: PathPoint(row: 100, col: 100)
        )
        #expect(path != nil)
        #expect(path?.count == 1)
        #expect(path?.last?.row == 100)
        #expect(path?.last?.col == 100)
    }

    @Test("send still orders the army and keeps the selection")
    func sendOrdersArmyAndKeepsSelection() {
        let state = makeQuickMatch()
        state.bindMatchRuntimes()
        guard let human = state.playerSeat else {
            Issue.record("Nema igračeve frakcije")
            return
        }
        let soldiers = state.people.people.filter {
            $0.factionId == human.id && $0.role == .soldier && $0.healthPercent > 0
        }
        #expect(soldiers.count == QuickMatch.soldiersPerSide)
        state.markedPeople = soldiers.map {
            MarkedPerson(id: $0.id, name: $0.displayName, colorHex: $0.colorHex)
        }
        state.sendMarkedSoldiers(row: 100, col: 100)
        #expect(state.markedPeople.count == soldiers.count)
        for soldier in soldiers {
            let ordered = state.people.person(id: soldier.id)
            #expect(ordered?.activity == .soldierMoving)
            #expect(ordered?.targetRow != soldier.row || ordered?.targetCol != soldier.col)
        }
    }

    @Test("a graphics tick starts the ordered army without dropping the move")
    func graphicsTickKeepsMoveOrder() {
        let state = makeQuickMatch()
        state.bindMatchRuntimes()
        guard let human = state.playerSeat else {
            Issue.record("Nema igračeve frakcije")
            return
        }
        let soldiers = state.people.people.filter {
            $0.factionId == human.id && $0.role == .soldier && $0.healthPercent > 0
        }
        state.markedPeople = soldiers.map {
            MarkedPerson(id: $0.id, name: $0.displayName, colorHex: $0.colorHex)
        }
        let starts = Dictionary(uniqueKeysWithValues: soldiers.map { ($0.id, ($0.row, $0.col)) })
        state.sendMarkedSoldiers(row: 100, col: 100)
        state.people.advance(dt: 0.05)
        let afterTick = soldiers.compactMap { state.people.person(id: $0.id) }
        #expect(afterTick.count == soldiers.count)
        #expect(afterTick.contains { person in
            guard let start = starts[person.id] else { return false }
            return person.pathTarget != nil || person.row != start.0 || person.col != start.1
        })
        for person in afterTick {
            #expect(person.activity == .soldierMoving || person.activity == .soldierIdle)
            #expect(hypot(person.targetRow - 100, person.targetCol - 100) < 16)
        }
        state.people.advance(dt: 1)
        let walked = soldiers.compactMap { state.people.person(id: $0.id) }
        #expect(walked.contains { person in
            guard let start = starts[person.id] else { return false }
            return person.row != start.0 || person.col != start.1
        })
    }

    @Test("walking soldiers keep their path while the map and target stay the same")
    func walkingSoldiersDoNotReplanOnUnchangedMap() {
        let state = makeQuickMatch()
        state.bindMatchRuntimes()
        state.syncPeoplePathVersion()
        guard let human = state.playerSeat else {
            Issue.record("Nema igračeve frakcije")
            return
        }
        let soldiers = state.people.people.filter {
            $0.factionId == human.id && $0.role == .soldier && $0.healthPercent > 0
        }
        state.markedPeople = soldiers.map {
            MarkedPerson(id: $0.id, name: $0.displayName, colorHex: $0.colorHex)
        }
        let boundFindPath = state.people.findPath
        var pathCalls = 0
        state.people.findPath = { person, from, to in
            pathCalls += 1
            return boundFindPath?(person, from, to)
        }
        state.sendMarkedSoldiers(row: 180, col: 180)
        state.tickPeople()
        let version = state.people.mapVersion
        let planned = pathCalls
        #expect(planned > 0)
        #expect(state.people.people.contains { $0.activity == .soldierMoving })
        for _ in 0..<8 {
            state.tickPeople()
            state.people.advance(dt: 0.05)
        }
        #expect(state.people.mapVersion == version)
        #expect(pathCalls == planned)
        #expect(state.people.people.contains { $0.factionId == human.id && $0.activity == .soldierMoving })
    }

    @Test("a map placement change raises the path version once")
    func placementChangeRaisesPathVersionOnce() {
        let state = makeQuickMatch()
        state.bindMatchRuntimes()
        state.syncPeoplePathVersion()
        let before = state.people.mapVersion
        state.tickPeople()
        #expect(state.people.mapVersion == before)
        state.bumpPlacementsVersion()
        state.tickPeople()
        let after = state.people.mapVersion
        #expect(after != before)
        state.tickPeople()
        #expect(state.people.mapVersion == after)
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
}
