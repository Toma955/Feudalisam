import Foundation
import Testing
@testable import Feudalism

@Suite("AILordHumanActions")
struct AILordHumanActionsTests {

    @Test("vocabulary and matrix contain the human army commands")
    func vocabularyContainsHumanArmyActions() {
        let vocabulary = AILordVocabulary.current
        let required = [
            "action:mark_army",
            "action:send_army",
            "action:stance:sword",
            "action:stance:shield",
            "action:ranged_attack",
            "action:clear_mark",
            "action:declare_war",
            "action:make_peace",
            "action:make_alliance",
            "action:deposit_gold",
            "action:buy_hive"
        ]
        for id in required {
            #expect(vocabulary.actions.contains(id))
            #expect(vocabulary.tokens.contains(id))
        }
        let weights = AILordWeights.random(levelId: "test.human-actions", vocabulary: vocabulary)
        #expect(weights.fits(vocabulary))
        #expect(weights.actionCount == vocabulary.actions.count)
    }

    @Test("a saved matrix smaller than the vocabulary still expands")
    func smallerMatrixExpandsForNewActions() {
        let vocabulary = AILordVocabulary.current
        var smaller = AILordWeights.random(levelId: "test.expand-human-actions", vocabulary: vocabulary)
        let oldActions = max(1, vocabulary.actions.count - 8)
        let oldTokens = max(1, vocabulary.tokens.count - 8)
        smaller = trimmed(smaller, tokens: oldTokens, actions: oldActions)
        #expect(smaller.fits(vocabulary) == false)
        let expanded = smaller.expanded(to: vocabulary, zeroFill: false)
        #expect(expanded != nil)
        #expect(expanded?.fits(vocabulary) == true)
        #expect(expanded?.block("policy")?.cols == vocabulary.actions.count)
    }

    @Test("AI mark can take a subset and does not replace the player mark")
    func aiMarkSelectsSubsetWithoutTouchingPlayer() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 20, type: .swordsman))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 40, col: 40, type: .swordsman))
        state.people.add(soldier(id: "b-bow", faction: "beta", row: 48, col: 48, type: .archer))
        state.markClickedPerson(id: "a-sword")
        let playerMark = state.markedPeople.map(\.id)
        let subset = GroundMark(originRow: 47, originCol: 47, farRow: 49, farCol: 49)
        let result = state.executeAIMove(
            .markArmy(originRow: subset.originRow, originCol: subset.originCol, farRow: subset.farRow, farCol: subset.farCol),
            forRealmId: "beta"
        )
        #expect(result.ok)
        #expect(state.aiMarkedByFaction["beta"]?.map(\.id) == ["b-bow"])
        #expect(state.markedPeople.map(\.id) == playerMark)
        #expect(state.groundMark == nil)
    }

    @Test("AI send uses the marked group and a chosen cell")
    func aiSendUsesMarkedGroupAndChosenCell() {
        let state = makeMatch()
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 40, col: 40, type: .swordsman))
        state.people.add(soldier(id: "b-bow", faction: "beta", row: 41, col: 41, type: .archer))
        state.aiMarkedByFaction["beta"] = [
            MarkedPerson(id: "b-bow", name: "Strijelac", colorHex: "FFFFFF")
        ]
        let result = state.executeAIMove(.sendArmy(row: 60, col: 62), forRealmId: "beta")
        #expect(result.ok)
        #expect(state.people.person(id: "b-bow")?.activity == .soldierMoving)
        #expect(state.people.person(id: "b-sword")?.activity != .soldierMoving)
        #expect((state.aiMarkedByFaction["beta"] ?? []).isEmpty)
        #expect(state.markedPeople.isEmpty)
    }

    @Test("AI can set shield and order a ranged attack on its own enemies")
    func aiStanceAndRangedAttack() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 24, type: .swordsman))
        state.people.add(soldier(id: "b-bow", faction: "beta", row: 20, col: 20, type: .archer))
        state.aiMarkedByFaction["beta"] = [
            MarkedPerson(id: "b-bow", name: "Strijelac", colorHex: "FFFFFF")
        ]
        let stance = state.executeAIMove(.stance(.shield), forRealmId: "beta")
        #expect(stance.ok)
        #expect(SoldierCombatBehavior.stance(of: state.people.person(id: "b-bow")!) == .shield)
        #expect(state.markedPeople.isEmpty)
        let attack = state.executeAIMove(
            .rangedAttack(targetId: "a-sword", row: 20, col: 24),
            forRealmId: "beta"
        )
        #expect(attack.ok)
        #expect(state.lastCombatShots.contains { $0.shooterId == "b-bow" })
        #expect((state.aiMarkedByFaction["beta"] ?? []).isEmpty)
        #expect(state.isEnemyAttackTarget("a-sword", of: "beta"))
        #expect(state.isEnemyAttackTarget("a-sword") == false)
    }

    @Test("player ranged attack still uses the player mark")
    func playerRangedAttackStillWorks() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 20, type: .archer))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 24, type: .swordsman))
        state.markClickedPerson(id: "a-bow")
        #expect(state.orderMarkedBowAttack(targetId: "b-sword"))
        #expect(state.markedPeople.map(\.id) == ["a-bow"])
    }

    @Test("economic campaign lets the AI change relation and deposit gold")
    func aiDiplomacyAndTreasury() {
        let state = makeMatch()
        state.campaign = CampaignSettings(type: .economic, economicTarget: 10_000)
        state.resetRelations()
        state.addGood(.gold, 200, to: "beta")
        let peace = state.executeAIMove(
            .diplomacy("action:make_peace", targetFaction: "alpha", row: 4, col: 4),
            forRealmId: "beta"
        )
        #expect(peace.ok)
        #expect(state.relation(between: "beta", and: "alpha") == .neutral)
        let deposit = state.executeAIMove(.depositGold(), forRealmId: "beta")
        #expect(deposit.ok)
        #expect(state.treasuryPaid(by: "beta") > 0)
    }

    @Test("during a battle an unmarked army is marked before send or wait")
    func battleMarksArmyBeforeSend() {
        let state = makeMatch()
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 40, col: 40, type: .swordsman))
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 48, col: 48, type: .swordsman))
        #expect(state.aiLordHasBattleToFight(realmId: "beta"))
        guard let cache = state.makeAILordLegalMoveCache(realmId: "beta") else {
            Issue.record("Nema cachea za beta.")
            return
        }
        #expect(state.aiSendArmyMove(cache: cache) == nil)
        let ranked = ["action:send_army", "action:wait", "action:mark_army"]
        let first = state.aiPreferredBattleMove(
            realmId: "beta",
            rankedActionIds: ranked,
            cache: cache,
            nearRow: 10,
            nearCol: 11
        )
        #expect(first?.actionId == "action:mark_army")
        let marked = state.executeAIMove(first!, forRealmId: "beta")
        #expect(marked.ok)
        guard let markedCache = state.makeAILordLegalMoveCache(realmId: "beta") else {
            Issue.record("Nema cachea nakon oznake.")
            return
        }
        let second = state.aiPreferredBattleMove(
            realmId: "beta",
            rankedActionIds: ranked,
            cache: markedCache,
            nearRow: 10,
            nearCol: 11
        )
        #expect(second?.actionId == "action:send_army")
        let sent = state.executeAIMove(second!, forRealmId: "beta")
        #expect(sent.ok)
        #expect(state.people.person(id: "b-sword")?.activity == .soldierMoving)
    }

    @Test("send destinations include more than the single nearest enemy")
    func sendDestinationsAreNotOnlyNearestEnemy() {
        let state = makeMatch()
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 40, col: 40, type: .swordsman))
        state.people.add(soldier(id: "a-near", faction: "alpha", row: 42, col: 40, type: .swordsman))
        state.people.add(soldier(id: "a-far", faction: "alpha", row: 80, col: 80, type: .swordsman))
        state.aiMarkedByFaction["beta"] = [
            MarkedPerson(id: "b-sword", name: "Mačevalac", colorHex: "FFFFFF")
        ]
        var cells = Set<String>()
        for turn in 1...12 {
            state.currentTurn = turn
            if let move = state.aiSendArmyMove(realmId: "beta"), let row = move.row, let col = move.col {
                cells.insert("\(row),\(col)")
            }
        }
        #expect(cells.count > 1)
        #expect(cells.contains("42,40") || cells.contains("80,80") || cells.contains("4,4"))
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

    private func soldier(
        id: String,
        faction: String,
        row: Double,
        col: Double,
        type: SoldierType
    ) -> Person {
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

    private func trimmed(_ weights: AILordWeights, tokens: Int, actions: Int) -> AILordWeights {
        var blocks = weights.blocks
        if let i = blocks.firstIndex(where: { $0.name == "embedding" }) {
            let cols = blocks[i].cols
            blocks[i] = AILordParameterBlock(
                name: "embedding",
                rows: tokens,
                cols: cols,
                values: Array(blocks[i].values.prefix(tokens * cols))
            )
        }
        if let i = blocks.firstIndex(where: { $0.name == "policy" }) {
            let rows = blocks[i].rows
            let oldCols = blocks[i].cols
            var values: [Float] = []
            for row in 0..<rows {
                values.append(contentsOf: blocks[i].values[(row * oldCols)..<(row * oldCols + actions)])
            }
            blocks[i] = AILordParameterBlock(name: "policy", rows: rows, cols: actions, values: values)
        }
        if let i = blocks.firstIndex(where: { $0.name == "policy.bias" }) {
            blocks[i] = AILordParameterBlock(
                name: "policy.bias",
                rows: 1,
                cols: actions,
                values: Array(blocks[i].values.prefix(actions))
            )
        }
        return AILordWeights(
            levelId: weights.levelId,
            seed: weights.seed,
            vocabularySize: tokens,
            actionCount: actions,
            blocks: blocks
        )
    }
}
