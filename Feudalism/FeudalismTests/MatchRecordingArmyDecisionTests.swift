import Foundation
import Testing
@testable import Feudalism

@Suite("MatchRecordingArmyDecision")
struct MatchRecordingArmyDecisionTests {

    @Test("a recorded send writes action:send_army into the saved match")
    func recordedSendSavesArmyDecision() {
        let store = MatchHistoryStore.shared
        let state = GameState(mapSize: .size200)
        state.recordThisMatch = true
        state.startQuickConflict(
            humanName: "Igrač",
            aiProfile: AILordProfileStore.shared.realmLordProfiles.first,
            presentation: .simulator
        )
        defer {
            if let id = store.summaries.first(where: { $0.title.contains("Igrač") })?.id {
                _ = store.deleteRecord(id: id)
            }
            state.recordThisMatch = false
        }

        #expect(store.isRecording)
        let soldier = state.people.people.first {
            $0.factionId == state.playerSeat?.id && $0.role == .soldier
        }
        #expect(soldier != nil)
        guard let soldier else { return }
        state.markClickedPerson(id: soldier.id)
        state.sendMarkedSoldiers(row: Int(soldier.row.rounded()) + 2, col: Int(soldier.col.rounded()))

        let liveId = store.summaries.first?.id
        #expect(liveId != nil)
        let draft = liveId.flatMap { store.record(id: $0) }
        #expect(draft?.decisions?.contains { $0.actionId == "action:send_army" } == true)
        #expect(draft?.decisions?.contains { $0.action.contains("poslao") } == true)

        let savedId = store.finishRecording(from: state)
        #expect(savedId != nil)
        #expect(store.summaries.contains { $0.id == savedId })
        let saved = savedId.flatMap { store.record(id: $0) }
        #expect(saved?.decisions?.contains { $0.actionId == "action:send_army" } == true)
        if let savedId {
            _ = store.deleteRecord(id: savedId)
        }
    }

    @Test("pause Snimi starts recording so later army decisions keep saving")
    func pauseRecordKeepsSavingArmyDecisions() {
        let store = MatchHistoryStore.shared
        let state = GameState(mapSize: .size200)
        state.recordThisMatch = false
        state.startQuickConflict(
            humanName: "PauzaSnimka",
            aiProfile: AILordProfileStore.shared.realmLordProfiles.first,
            presentation: .simulator
        )
        #expect(!store.isRecording)

        let message = state.captureMatchRecording()
        #expect(state.recordThisMatch)
        #expect(store.isRecording)
        #expect(message.contains("Snimanje"))

        let soldier = state.people.people.first {
            $0.factionId == state.playerSeat?.id && $0.role == .soldier
        }
        #expect(soldier != nil)
        guard let soldier else { return }
        state.markClickedPerson(id: soldier.id)
        state.setMarkedCombatStance(.shield)
        state.sendMarkedSoldiers(row: Int(soldier.row.rounded()) + 1, col: Int(soldier.col.rounded()))

        let savedId = store.finishRecording(from: state)
        let saved = savedId.flatMap { store.record(id: $0) }
        #expect(saved?.decisions?.contains { $0.actionId == "action:stance:shield" } == true)
        #expect(saved?.decisions?.contains { $0.actionId == "action:send_army" } == true)
        #expect(store.summaries.contains { $0.id == savedId })
        if let savedId {
            _ = store.deleteRecord(id: savedId)
        }
    }
}
