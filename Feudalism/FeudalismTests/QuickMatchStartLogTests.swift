import Foundation
import Testing
@testable import Feudalism

@Suite("QuickMatchStartLog")
struct QuickMatchStartLogTests {

    @Test("Brza partija start makes empty earth, two realms, practice armies, and kings")
    func quickMatchStartPlacesArmiesAndLogsSteps() {
        FeudalismLog.clearRecentMessages()
        QuickMatchStartLog.beginClick()

        let state = GameState(mapSize: .size200)
        state.startQuickConflict(
            humanName: "Igrač",
            aiProfile: AILordProfileStore.shared.realmLordProfiles.first
        )

        #expect(state.isQuickMatchPractice)
        #expect(state.gameMap.rows == QuickMatch.mapSide)
        #expect(state.gameMap.cols == QuickMatch.mapSide)
        #expect(state.gameMap.placements.isEmpty)
        #expect(state.gameMap.lordStarts.count == 2)
        for cell in state.gameMap.cells.values {
            #expect(cell.povrsina == .tlo)
            #expect(cell.resource == nil)
            #expect(cell.objectIds.isEmpty)
        }
        #expect(state.realms.count == 2)
        #expect(state.realms.filter { $0.lordType == .human }.count == 1)
        #expect(state.realms.filter { $0.lordType == .computer }.count == 1)
        #expect(state.matchPresentation == .graphics)
        #expect(state.isLevelReady == false)
        #expect(state.realmSeats.seats.isEmpty)

        // Ista dovršetka kao ContentView kad SceneKit javi da je scena spremna.
        QuickMatchStartLog.log("graphics scene ready")
        state.isLevelReady = true
        QuickMatchStartLog.log("level ready, spawning seats")
        state.spawnRealmSeatsIfNeeded(animated: false)

        let seats = state.realmSeats.seats
        #expect(seats.count == 2)
        #expect(seats.allSatisfy { $0.kingAlive })
        #expect(seats.allSatisfy { $0.kingHealthPercent == 100 })
        #expect(seats.contains { $0.isPlayerFaction })
        #expect(seats.contains { !$0.isPlayerFaction })
        for seat in seats {
            let soldiers = state.people.people.filter {
                $0.factionId == seat.id && $0.role == .soldier && $0.healthPercent > 0
            }
            #expect(soldiers.count == QuickMatch.soldiersPerSide)
        }
        #expect(state.people.people.count == QuickMatch.soldiersPerSide * seats.count)

        let lines = FeudalismLog.recentMessages.filter { $0.contains(QuickMatchStartLog.prefix) }
        #expect(lines.contains { $0.contains("click received") })
        #expect(lines.contains { $0.contains("empty map created, size=\(QuickMatch.mapSide)×\(QuickMatch.mapSide)") })
        #expect(lines.contains { $0.contains("conflict start entered") })
        #expect(lines.contains { $0.contains("conflict start finished") })
        #expect(lines.contains { $0.contains("seats spawned") })
        #expect(lines.contains { $0.contains("practice armies placed") })
        #expect(lines.contains { $0.contains("soldiers") && $0.contains("total people=") })
        #expect(lines.contains { $0.contains("level ready") })
        #expect(lines.contains { $0.contains("graphics scene ready") })
        #expect(lines.contains { $0.contains("whole start finished") })
        #expect(lines.contains { $0.contains("step ") && $0.contains("total ") })

        let ordered = [
            "click received",
            "empty map created",
            "conflict start entered",
            "conflict start finished",
            "seats spawned",
            "practice armies placed",
            "whole start finished"
        ]
        var searchFrom = lines.startIndex
        for token in ordered {
            guard let found = lines[searchFrom...].firstIndex(where: { $0.contains(token) }) else {
                Issue.record("Nedostaje log korak: \(token)")
                return
            }
            searchFrom = lines.index(after: found)
        }

        if let url = FeudalismLog.logFileURL, FileManager.default.fileExists(atPath: url.path),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            #expect(text.contains("Brza partija:"))
            #expect(text.contains("click received"))
            #expect(text.contains("practice armies placed"))
        }
    }

    @Test("empty earth skips the 200x200 cover and mineral blur")
    func emptyEarthSkipsCoverAndMineralBlur() {
        FeudalismLog.clearRecentMessages()
        QuickMatchStartLog.beginClick()
        QuickMatchStartLog.beginSceneWait()
        let map = QuickMatch.makeEmptyEarthMap()
        let started = CFAbsoluteTimeGetCurrent()
        let cover = TerrainCover.blendImage(gameMap: map)
        let mineral = TerrainCover.mineralImage(gameMap: map)
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - started) * 1000
        #expect(cover?.size.width == 1)
        #expect(mineral?.size.width == 1)
        #expect(elapsedMs < 150)
        let lines = FeudalismLog.recentMessages.filter { $0.contains(QuickMatchStartLog.prefix) }
        #expect(lines.contains { $0.contains("terrain cover image skipped, empty earth") })
        #expect(lines.contains { $0.contains("terrain mineral image skipped, empty earth") })
        QuickMatchStartLog.endSceneWait()
    }
}
