import Foundation
import Testing
@testable import Feudalism

@Suite("PeopleRuntimeAdvanceSafety")
struct PeopleRuntimeAdvanceSafetyTests {

    @Test("advance looks up each mover by id after path search")
    func advanceSurvivesRemovalDuringPathSearch() {
        let runtime = PeopleRuntime()
        runtime.add(mover(id: "keep", row: 10, col: 10, targetRow: 20, targetCol: 10))
        runtime.add(mover(id: "gone", row: 12, col: 12, targetRow: 22, targetCol: 12))
        runtime.findPath = { person, _, to in
            if person.id == "keep" {
                runtime.remove(id: "gone")
            }
            return [to]
        }
        runtime.advance(dt: 0.05)
        #expect(runtime.person(id: "gone") == nil)
        let kept = runtime.person(id: "keep")
        #expect(kept != nil)
        #expect((kept?.row ?? 10) > 10)
        #expect(runtime.copySnapshots().contains(where: { $0.id == "gone" }) == false)
    }

    @Test("a nested advance does not move the same soldier twice")
    func reentrantAdvanceIsIgnored() {
        let runtime = PeopleRuntime()
        runtime.add(mover(id: "walker", row: 10, col: 10, targetRow: 40, targetCol: 10))
        runtime.findPath = { _, _, to in [to] }
        var nested = 0
        runtime.onAdvance = { _ in
            nested += 1
            runtime.advance(dt: 0.05)
        }
        runtime.advance(dt: 0.05)
        #expect(nested == 1)
        let walker = runtime.person(id: "walker")
        let expected = 10 + PeopleRuntime.speedCellsPerSecond * 0.05
        #expect(abs((walker?.row ?? 0) - expected) < 0.0001)
    }

    @Test("render snapshots stay a copy after the live people move")
    func snapshotsAreIndependentOfLaterMoves() {
        let runtime = PeopleRuntime()
        runtime.add(mover(id: "walker", row: 8, col: 8, targetRow: 30, targetCol: 8))
        runtime.findPath = { _, _, to in [to] }
        let before = runtime.copySnapshots()
        runtime.advance(dt: 0.05)
        #expect(before.first?.row == 8)
        #expect((runtime.copySnapshots().first?.row ?? 8) > 8)
    }

    private func mover(
        id: String,
        row: Double,
        col: Double,
        targetRow: Double,
        targetCol: Double
    ) -> Person {
        Person(
            id: id,
            factionId: "alpha",
            colorHex: "FFFFFF",
            role: .soldier,
            activity: .soldierMoving,
            row: row,
            col: col,
            targetRow: targetRow,
            targetCol: targetCol,
            soldierType: .swordsman
        )
    }
}
