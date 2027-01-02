import Foundation
import Testing
@testable import Feudalism

@Suite("QuickMatchSetupAndTraining")
struct QuickMatchSetupAndTrainingTests {

    @Test("player-facing save folder names match-history files")
    func saveFolderPathIsHumanReadable() {
        #expect(MatchHistoryStore.playerFacingSaveFolderPath == "~/Library/Application Support/Feudalism/match-history")
        #expect(MatchHistoryStore.recordFileNamePattern == "<id>.json")
        #expect(MatchHistoryStore.indexFileName == "index.json")
    }

    @Test("chosen AI lord is used for a recorded quick match and the save appears for training")
    func chosenLordRecordingAppearsInSummaries() {
        let store = MatchHistoryStore.shared
        let lords = AILordProfileStore.shared.realmLordProfiles
        #expect(!lords.isEmpty)
        let chosen = lords.last ?? lords[0]
        let state = GameState(mapSize: .size200)
        state.recordThisMatch = true
        let human = "QuickLordPick"
        state.startQuickConflict(
            humanName: human,
            aiProfile: chosen,
            presentation: .simulator
        )
        defer {
            for summary in store.summaries where summary.title.contains(human) {
                _ = store.deleteRecord(id: summary.id)
            }
            state.recordThisMatch = false
        }

        let ai = state.realms.first { $0.lordType == .computer }
        #expect(ai?.aiProfileId == chosen.id)

        #expect(store.isRecording)
        let savedId = store.finishRecording(from: state)
        #expect(savedId != nil)
        #expect(store.summaries.contains { $0.id == savedId })

        store.reloadFromDisk()
        #expect(store.summaries.contains { $0.id == savedId })
        let reloaded = savedId.flatMap { store.record(id: $0) }
        #expect(reloaded != nil)
        if let savedId {
            _ = store.deleteRecord(id: savedId)
        }
    }

    @Test("showMainMenu saves a recorded quick match into the training list")
    func showMainMenuAddsRecordingToSummaries() {
        let store = MatchHistoryStore.shared
        let state = GameState(mapSize: .size200)
        state.recordThisMatch = true
        let human = "QuickMenuSave"
        state.startQuickConflict(
            humanName: human,
            aiProfile: AILordProfileStore.shared.realmLordProfiles.first,
            presentation: .simulator
        )
        defer {
            for summary in store.summaries where summary.title.contains(human) {
                _ = store.deleteRecord(id: summary.id)
            }
            state.recordThisMatch = false
        }

        #expect(store.isRecording)
        state.showMainMenu()
        #expect(!store.isRecording)
        let saved = store.summaries.first { $0.title.contains(human) }
        #expect(saved != nil)
        if let saved {
            _ = store.deleteRecord(id: saved.id)
        }
    }

    @Test("pause stop-and-save writes the match into summaries")
    func pauseStopAndSaveAddsRecordingToSummaries() {
        let store = MatchHistoryStore.shared
        let state = GameState(mapSize: .size200)
        state.recordThisMatch = true
        let human = "QuickPauseSave"
        state.startQuickConflict(
            humanName: human,
            aiProfile: AILordProfileStore.shared.realmLordProfiles.first,
            presentation: .simulator
        )
        defer {
            for summary in store.summaries where summary.title.contains(human) {
                _ = store.deleteRecord(id: summary.id)
            }
            state.recordThisMatch = false
        }

        let message = store.stopAndSaveRecording(from: state)
        #expect(message.contains("spremljena"))
        #expect(!store.isRecording)
        let saved = store.summaries.first { $0.title.contains(human) }
        #expect(saved != nil)
        if let saved {
            _ = store.deleteRecord(id: saved.id)
        }
    }

    @Test("quick-match setup strings exist in hr, en, de, es, fr, it")
    func setupStringsExistInAllLocales() throws {
        let keys = [
            "quick_match_setup_title",
            "quick_match_setup_hint",
            "quick_match_pick_lord",
            "quick_match_save_folder",
            "quick_match_save_files",
            "quick_match_not_saved",
            "training_save_folder",
            "training_find_match",
            "training_no_match",
            "conflict_record",
            "conflict_record_on",
            "menu_back",
            "solo_start"
        ]
        let localesRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Feudalism/Locales")
        for lang in ["hr", "en", "de", "es", "fr", "it"] {
            let url = localesRoot.appendingPathComponent("\(lang).json")
            let data = try Data(contentsOf: url)
            let dict = try JSONDecoder().decode([String: String].self, from: data)
            for key in keys {
                let value = dict[key] ?? ""
                #expect(!value.isEmpty, "\(lang) missing \(key)")
            }
        }
    }
}
