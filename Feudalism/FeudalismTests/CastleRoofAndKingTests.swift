import Foundation
import Testing
@testable import Feudalism

@Suite("CastleRoofAndKing")
struct CastleRoofAndKingTests {

    @Test("castle roof walk height is the castle cube height")
    func roofHeightMatchesCastle() {
        let state = makeQuickMatch()
        guard let seat = state.playerSeat else {
            Issue.record("Nema igračeve frakcije")
            return
        }
        let row = Int(seat.castleRow.rounded())
        let col = Int(seat.castleCol.rounded())
        #expect(seat.castleContains(row: row, col: col))
        #expect(CastleWalk.walkElevation(state: state, row: row, col: col) == CastleWalk.castleRoofWalkHeight)
        #expect(CastleWalk.castleRoofWalkHeight == MapScale.meters(ObjectDimensions.castle.heightCells))
        #expect(CastleWalk.walkElevation(state: state, row: row + 12, col: col + 12) == 0)
    }

    @Test("quick match kings start on their own castle roof")
    func kingsStartOnRoof() {
        let state = makeQuickMatch()
        #expect(state.realmSeats.seats.count == 2)
        for seat in state.realmSeats.seats {
            #expect(seat.kingAlive)
            #expect(seat.castleContains(row: seat.kingRow, col: seat.kingCol))
            #expect(seat.kingHealthPercent == 100)
        }
    }

    @Test("a saved king off the roof returns to his castle roof")
    func savedKingSnapsBackToRoof() {
        let state = makeQuickMatch()
        guard var seat = state.playerSeat else {
            Issue.record("Nema igračeve frakcije")
            return
        }
        seat.kingRow = seat.castleRow + 12
        seat.kingCol = seat.castleCol + 12
        state.realmSeats.restoreSeats([seat] + state.realmSeats.seats.filter { $0.id != seat.id })
        #expect(state.playerSeat?.castleContains(row: state.playerSeat?.kingRow ?? 0, col: state.playerSeat?.kingCol ?? 0) == false)
        state.settleCastleRoofOccupants()
        guard let settled = state.playerSeat else {
            Issue.record("Kralj nije vraćen")
            return
        }
        #expect(settled.castleContains(row: settled.kingRow, col: settled.kingCol))
    }

    @Test("foot soldiers can path onto the castle roof without stairs")
    func footSoldierPathsOntoRoof() {
        let state = makeQuickMatch()
        state.bindMatchRuntimes()
        guard let seat = state.playerSeat,
              let soldier = state.people.people.first(where: {
                  $0.factionId == seat.id && $0.role == .soldier && $0.isMounted == false
              }) else {
            Issue.record("Nema pješaka")
            return
        }
        let roof = PathPoint(row: seat.castleRow, col: seat.castleCol)
        let path = state.people.findPath?(soldier, PathPoint(row: soldier.row, col: soldier.col), roof)
        #expect(path != nil)
        #expect(path?.contains { point in
            seat.castleContains(row: Int(point.row.rounded()), col: Int(point.col.rounded()))
        } == true)
        #expect(CastleWalk.canStep(
            state: state,
            role: .soldier,
            layer: .surface,
            fromRow: Int(seat.castleRow.rounded()) - 5,
            fromCol: Int(seat.castleCol.rounded()),
            toRow: seat.castleFootprint.row,
            toCol: Int(seat.castleCol.rounded()),
            mounted: false
        ))
    }

    @Test("cavalry cannot enter the castle footprint")
    func cavalryCannotEnterCastle() {
        let state = makeQuickMatch()
        state.bindMatchRuntimes()
        guard let seat = state.playerSeat,
              var knight = state.people.people.first(where: {
                  $0.factionId == seat.id && $0.resolvedSoldierType == .knight
              }) else {
            Issue.record("Nema viteza")
            return
        }
        knight.row = seat.castleRow + 12
        knight.col = seat.castleCol
        let roof = PathPoint(row: seat.castleRow, col: seat.castleCol)
        let path = state.people.findPath?(knight, PathPoint(row: knight.row, col: knight.col), roof)
        if let path {
            #expect(path.contains { point in
                seat.castleContains(row: Int(point.row.rounded()), col: Int(point.col.rounded()))
            } == false)
        }
        #expect(CastleWalk.canStep(
            state: state,
            role: .soldier,
            layer: .surface,
            fromRow: seat.castleFootprint.row - 1,
            fromCol: Int(seat.castleCol.rounded()),
            toRow: seat.castleFootprint.row,
            toCol: Int(seat.castleCol.rounded()),
            mounted: true
        ) == false)
    }

    @Test("mixed move onto the castle puts foot units on the roof and cavalry beside it")
    func mixedOrderSplitsRoofAndGround() {
        let state = makeQuickMatch()
        state.bindMatchRuntimes()
        guard let seat = state.playerSeat else {
            Issue.record("Nema igračeve frakcije")
            return
        }
        let foot = state.people.people.first {
            $0.factionId == seat.id && $0.role == .soldier && $0.isMounted == false
        }
        let horse = state.people.people.first {
            $0.factionId == seat.id && $0.isMounted
        }
        guard let foot, let horse else {
            Issue.record("Nema mješovite vojske")
            return
        }
        state.markedPeople = [
            MarkedPerson(id: foot.id, name: foot.displayName, colorHex: foot.colorHex),
            MarkedPerson(id: horse.id, name: horse.displayName, colorHex: horse.colorHex)
        ]
        state.sendMarkedSoldiers(row: Int(seat.castleRow.rounded()), col: Int(seat.castleCol.rounded()))
        let orderedFoot = state.people.person(id: foot.id)
        let orderedHorse = state.people.person(id: horse.id)
        #expect(seat.castleContains(
            row: Int((orderedFoot?.targetRow ?? -1).rounded()),
            col: Int((orderedFoot?.targetCol ?? -1).rounded())
        ))
        #expect(seat.castleContains(
            row: Int((orderedHorse?.targetRow ?? -1).rounded()),
            col: Int((orderedHorse?.targetCol ?? -1).rounded())
        ) == false)
    }

    @Test("workers and peasants may step from ground onto the castle roof")
    func workersAndPeasantsClimbBareCube() {
        let state = makeQuickMatch()
        guard let seat = state.playerSeat else {
            Issue.record("Nema igračeve frakcije")
            return
        }
        let edgeRow = seat.castleFootprint.row
        let groundRow = edgeRow - 1
        let col = Int(seat.castleCol.rounded())
        for role in [PersonRole.peasant, .worker, .specialist] {
            #expect(CastleWalk.canStep(
                state: state,
                role: role,
                layer: .surface,
                fromRow: groundRow,
                fromCol: col,
                toRow: edgeRow,
                toCol: col,
                mounted: false
            ))
        }
    }

    @Test("cavalry stand slots stay off the castle roof")
    func cavalryStandSlotLeavesRoof() {
        let state = makeQuickMatch()
        guard let seat = state.playerSeat else {
            Issue.record("Nema igračeve frakcije")
            return
        }
        let stand = state.cavalryStandSlot(row: seat.castleRow, col: seat.castleCol)
        #expect(seat.castleContains(row: Int(stand.row.rounded()), col: Int(stand.col.rounded())) == false)
        #expect(state.realmSeats.surfaceCastleContains(
            row: Int(stand.row.rounded()),
            col: Int(stand.col.rounded())
        ) == false)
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
