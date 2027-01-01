import Foundation
import Testing
@testable import Feudalism

@Suite("AIVocabularyQuickMatch")
struct AIVocabularyQuickMatchTests {

    @Test("starting vocabulary contains mark, send, and train actions")
    func vocabularyContainsSoldierActions() {
        let vocabulary = AILordVocabulary.current
        #expect(vocabulary.actions.contains("action:mark_army"))
        #expect(vocabulary.actions.contains("action:send_army"))
        #expect(vocabulary.tokens.contains("action:mark_army"))
        #expect(vocabulary.tokens.contains("action:send_army"))
        for type in SoldierType.allCases {
            let id = "action:train:\(type.id)"
            #expect(vocabulary.actions.contains(id))
            #expect(vocabulary.tokens.contains(id))
        }
        let weights = AILordWeights.random(levelId: "test.soldier-vocab", vocabulary: vocabulary)
        #expect(weights.fits(vocabulary))
        #expect(weights.actionCount == vocabulary.actions.count)
        #expect(weights.block("policy")?.cols == vocabulary.actions.count)
        #expect(weights.block("policy.bias")?.cols == vocabulary.actions.count)
    }

    @Test("a saved matrix smaller than the vocabulary expands so new actions have weights")
    func smallerMatrixExpandsToVocabulary() {
        let vocabulary = AILordVocabulary.current
        var smaller = AILordWeights.random(levelId: "test.expand-vocab", vocabulary: vocabulary)
        let oldActions = max(1, vocabulary.actions.count - 3)
        let oldTokens = max(1, vocabulary.tokens.count - 3)
        smaller = trimmed(smaller, tokens: oldTokens, actions: oldActions)
        #expect(smaller.fits(vocabulary) == false)
        let expanded = smaller.expanded(to: vocabulary, zeroFill: false)
        #expect(expanded != nil)
        #expect(expanded?.fits(vocabulary) == true)
        #expect(expanded?.block("policy")?.cols == vocabulary.actions.count)
        #expect(expanded?.block("embedding")?.rows == vocabulary.tokens.count)
    }

    @Test("a quick match map is empty earth with kings and every soldier type for both sides")
    func quickMatchIsEmptyEarthWithArmies() {
        let map = QuickMatch.makeEmptyEarthMap()
        #expect(map.rows == 200)
        #expect(map.cols == 200)
        #expect(map.placements.isEmpty)
        #expect(map.lordStarts.count == 2)
        for cell in map.cells.values {
            #expect(cell.povrsina == .tlo)
            #expect(cell.resource == nil)
            #expect(cell.objectIds.isEmpty)
        }

        let state = GameState(mapSize: .size200)
        state.startQuickConflict(
            humanName: "Igrač",
            aiProfile: AILordProfileStore.shared.realmLordProfiles.first,
            presentation: .simulator
        )
        #expect(state.realms.count == 2)
        #expect(state.realms.filter { $0.lordType == .human }.count == 1)
        #expect(state.realms.filter { $0.lordType == .computer }.count == 1)
        #expect(state.gameMap.placements.isEmpty)
        for cell in state.gameMap.cells.values {
            #expect(cell.povrsina == .tlo)
            #expect(cell.resource == nil)
            #expect(cell.objectIds.isEmpty)
        }
        let seats = state.realmSeats.seats
        #expect(seats.count == 2)
        #expect(seats.allSatisfy { $0.kingAlive })
        #expect(seats.allSatisfy { $0.kingHealthPercent == 100 })
        for seat in seats {
            let soldiers = state.people.people.filter {
                $0.factionId == seat.id && $0.role == .soldier && $0.healthPercent > 0
            }
            #expect(soldiers.count == QuickMatch.soldiersPerSide)
            #expect(soldiers.filter { $0.resolvedSoldierType == .archer }.count >= 40)
            let types = Set(soldiers.compactMap(\.resolvedSoldierType))
            #expect(types == Set(SoldierType.allCases))
            #expect(soldiers.contains { $0.resolvedSoldierType?.mainWeapon == .bow })
            #expect(soldiers.contains { $0.resolvedSoldierType == .crossbowman })
            #expect(soldiers.contains { $0.resolvedSoldierType == .spearman })
            let cells = Set(soldiers.map { "\(Int($0.row.rounded())),\(Int($0.col.rounded()))" })
            #expect(cells.count == soldiers.count)
            let nearest = soldiers.map { hypot($0.row - seat.kingRow, $0.col - seat.kingCol) }.min() ?? .infinity
            #expect(nearest < 6)
        }
        #expect(state.isMapEditorMode == false)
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
