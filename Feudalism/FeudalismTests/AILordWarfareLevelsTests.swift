import Foundation
import Testing
@testable import Feudalism

@Suite("AILordWarfareLevels")
struct AILordWarfareLevelsTests {

    @Test("starter lord has foundation, basic military, and warfare at zero")
    func starterLevelsAreSeeded() {
        let level = AILordLevel.starter(id: "level.test")
        #expect(level.foundation == AILordLevel.starterFoundation)
        #expect(level.basicMilitary == AILordLevel.starterBasicMilitary)
        #expect(level.warfare == AILordLevel.starterWarfare)
        #expect(level.value == 0)
        #expect(AILordLevel.starterFoundation == 1.0)
        #expect(AILordLevel.starterBasicMilitary == 1.0)
    }

    @Test("old single-number save migrates foundation, military floor, and previous training")
    func oldSaveMigratesWithoutLosingLord() throws {
        let raw = Data(#"{"id":"level.vuk","value":4.5}"#.utf8)
        let decoded = try JSONDecoder().decode(AILordLevel.self, from: raw)
        #expect(decoded.id == "level.vuk")
        #expect(decoded.foundation == 1.0)
        #expect(decoded.basicMilitary == 1.0)
        #expect(decoded.warfare == 4.5)
        #expect(decoded.value == 4.5)
    }

    @Test("old save with zero generic level starts warfare at zero")
    func oldZeroSaveStartsWarfareAtZero() throws {
        let raw = Data(#"{"id":"level.kamen","value":0}"#.utf8)
        let decoded = try JSONDecoder().decode(AILordLevel.self, from: raw)
        #expect(decoded.foundation == 1.0)
        #expect(decoded.basicMilitary == 1.0)
        #expect(decoded.warfare == 0)
    }

    @Test("reset clears warfare and keeps foundation and basic military")
    func resetKeepsFloors() {
        var level = AILordLevel.starter(id: "level.reset")
        level.raiseWarfare(by: 2.4)
        #expect(level.warfare == 2.4)
        level.resetWarfareKeepingFloors()
        #expect(level.warfare == 0)
        #expect(level.foundation == 1.0)
        #expect(level.basicMilitary == 1.0)
    }

    @Test("raising warfare does not change foundation or basic military")
    func warfareRaiseLeavesFloors() {
        var level = AILordLevel.starter(id: "level.raise")
        level.raiseWarfare(by: 1.2)
        #expect(level.warfare == 1.2)
        #expect(level.foundation == 1.0)
        #expect(level.basicMilitary == 1.0)
        #expect(level.value == 1.2)
    }

    @Test("army move attack and stance are warfare; build and tax are not")
    func warfareVocabularySplit() {
        let warfare = [
            "action:mark_army",
            "action:send_army",
            "action:stance:sword",
            "action:stance:shield",
            "action:ranged_attack",
            "action:clear_mark",
            "action:select_group:swordsman",
            "action:king_wander_on",
            "action:tower_weapon:bow"
        ]
        for id in warfare {
            #expect(AILordWarfareActions.isWarfareAction(id))
        }
        #expect(AILordWarfareActions.isWarfareAction("action:build:house") == false)
        #expect(AILordWarfareActions.isWarfareAction("action:tax_up") == false)
        #expect(AILordWarfareActions.isWarfareAction("action:wait") == false)
        #expect(AILordWarfareActions.isWarfareAction("action:train:swordsman") == false)
    }

    @Test("Učenje keeps warfare lessons and drops build, tax, wait, and soldier training")
    func warfareLessonsDropNonCombat() {
        let lessons = [
            AIMatchLesson(id: "no-food", title: "Nema hrane", detail: "", trait: "food_reserve", delta: 0.1),
            AIMatchLesson(id: "no-army", title: "Nitko nije vojnik", detail: "", trait: "aggression", delta: 0.08),
            AIMatchLesson(id: "action:build:house", title: "Kuća", detail: "", trait: "economy", delta: 0.1),
            AIMatchLesson(id: "action:tax_up", title: "Porez", detail: "", trait: "economy", delta: 0.1),
            AIMatchLesson(id: "action:wait", title: "Čekaj", detail: "", trait: "patience", delta: 0.1),
            AIMatchLesson(id: "action:train:swordsman", title: "Obuka", detail: "", trait: "army_size", delta: 0.1),
            AIMatchLesson(id: "action:send_army", title: "Pošalji", detail: "", trait: "aggression", delta: 0.1)
        ]
        let kept = AILordWarfareActions.warfareLessons(in: lessons).map(\.id)
        #expect(kept == ["no-army", "action:send_army"])
    }

    @Test("a recorded match counts only warfare decisions")
    func matchCountsWarfareDecisionsOnly() {
        let record = MatchHistoryRecord(
            id: "warfare-count",
            startedAt: Date(),
            endedAt: nil,
            title: "Rat",
            kind: .military,
            mapLabel: "test",
            mapRows: 8,
            mapCols: 8,
            block: 1,
            visionRows: 8,
            visionCols: 8,
            players: [],
            result: nil,
            frames: [],
            decisions: [
                MatchDecision(id: "1", second: 1, actor: "AI", action: "poslao vojsku", row: 1, col: 1, actionId: "action:send_army"),
                MatchDecision(id: "2", second: 2, actor: "AI", action: "izgradio Kuća", row: 2, col: 2, actionId: "action:build:house"),
                MatchDecision(id: "3", second: 3, actor: "AI", action: "postavio mač", row: 1, col: 1, actionId: "action:stance:sword")
            ]
        )
        #expect(AILordWarfareActions.decisionCount(in: [record]) == 2)

        let economic = MatchHistoryRecord(
            id: "econ-count",
            startedAt: Date(),
            endedAt: nil,
            title: "Gradnja",
            kind: .economic,
            mapLabel: "test",
            mapRows: 8,
            mapCols: 8,
            block: 1,
            visionRows: 8,
            visionCols: 8,
            players: [],
            result: nil,
            frames: [],
            decisions: [
                MatchDecision(id: "b", second: 1, actor: "AI", action: "izgradio Kuća", row: 2, col: 2, actionId: "action:build:house")
            ]
        )
        #expect(AILordWarfareActions.decisionCount(in: [economic]) == 0)
    }

    @Test("roster seeds every default lord with the three levels")
    func rosterSeedsThreeLevels() {
        let levels = AILordRoster.makeLevels()
        #expect(levels.count == AILordRoster.count)
        for level in levels {
            #expect(level.foundation == 1.0)
            #expect(level.basicMilitary == 1.0)
            #expect(level.warfare == 0)
        }
    }
}
