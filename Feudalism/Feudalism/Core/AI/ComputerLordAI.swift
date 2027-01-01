//
//  ComputerLordAI.swift
//  Feudalism
//
//  Inferenca: samo politika (težine + rječnik akcija). Nema hardkodiranog reda gradnje.
//

import Foundation

enum ComputerLordComputeTarget {
    case neuralEngineAndCPU
    case gpuAndCPU
    case all
}

final class ComputerLordAI {
    let realmId: String
    var computeTarget: ComputerLordComputeTarget = .all
    var profileId: String?

    init(realmId: String, profileId: String? = nil) {
        self.realmId = realmId
        self.profileId = profileId
    }

    var profile: AILordProfile? {
        guard let id = profileId else { return nil }
        return AILordProfileStore.shared.profile(id: id)
    }

    func decideNextAction(gameState: GameState) async {
        _ = proposeMove(in: gameState)
    }

    /// Predloži potez isključivo iz AI politike (logits).
    /// Eksperiment: temperature + Gumbel — AI sam isprobava akcije (istraživanje), ne hardkod.
    /// Ako nema mjesta za gradnju, ide na sljedeći kandidat — fizika mape, ne strategija.
    func proposeMove(in gameState: GameState) -> (thought: String, move: AILordOrderedMove?) {
        _ = GameSituationSnapshot.from(gameState: gameState, actingRealmId: realmId, maps: .routine)

        guard let seat = gameState.realmSeats.seats.first(where: {
            $0.id == realmId || $0.realmIds.contains(realmId)
        }) else {
            return ("nema sjedišta.", nil)
        }
        guard let profile else {
            return ("nema AI profila.", .wait())
        }

        let nearRow = Int(seat.castleRow.rounded())
        let nearCol = Int(seat.castleCol.rounded())
        let store = AILordProfileStore.shared
        let vocabulary = store.notebook.vocabulary

        guard let weights = store.weights(for: profile) else {
            return ("AI: nema težina.", .wait())
        }

        let exploring = gameState.isExperimentMatchActive
        let stateFeatures = AILordStateEncoder.encode(from: gameState)
        let logits = weights.forward(stateFeatures: stateFeatures).logits
        var ranked = exploring
            ? exploreRankedActions(logits: logits, vocabulary: vocabulary, temperature: 1.25)
            : rankedActions(logits: logits, vocabulary: vocabulary)

        let goal = gameState.activeTrainingGoal
        let goalDone = goal.map { $0.isCompleted(in: gameState, faction: realmId) } ?? true
        if let goal, !goalDone {
            applyTrainingGoalBias(&ranked, goal: goal)
        }

        let tag: String = {
            if let goal, !goalDone { return "AI (cilj: \(goal.summary))" }
            if exploring { return "AI (istražuje)" }
            return "AI"
        }()

        for (actionId, score) in ranked {
            if actionId == "action:wait" {
                // S aktivnim ciljem — čekanje tek ako ništa drugo nije izvedivo.
                if let goal, !goalDone { continue }
                return ("\(tag): čeka.", .wait())
            }
            if actionId.hasPrefix("action:build:") {
                let objectId = String(actionId.dropFirst("action:build:".count))
                if let spot = gameState.findAIBuildSpot(objectId: objectId, nearRow: nearRow, nearCol: nearCol) {
                    let name = ObjectCatalog.shared.object(id: objectId)?.name ?? objectId
                    return ("\(tag): gradi \(name).", .build(objectId, row: spot.row, col: spot.col))
                }
                continue
            }
            if actionId == "action:mark_army" {
                if let move = gameState.aiMarkArmyMove(realmId: realmId) {
                    return ("\(tag): označava vojsku.", move)
                }
                continue
            }
            if actionId == "action:send_army" {
                if let move = gameState.aiSendArmyMove(realmId: realmId) {
                    return ("\(tag): šalje vojsku.", move)
                }
                continue
            }
            if actionId.hasPrefix("action:train:") {
                let target = String(actionId.dropFirst("action:train:".count))
                if gameState.aiCanTrain(target: target, realmId: realmId) {
                    let name = SoldierType.allCases.first(where: { $0.id == target })?.displayName
                        ?? SpecialistType.allCases.first(where: { $0.id == target })?.displayName
                        ?? target
                    return ("\(tag): obučava \(name).", .train(target))
                }
                continue
            }
            _ = score
        }

        return ("\(tag): nema izvedivog poteza.", .wait())
    }

    /// Podigni score akcija koje vode prema trening-cilju (inače neural ne “zna” zadatak).
    private func applyTrainingGoalBias(
        _ ranked: inout [(actionId: String, score: Float)],
        goal: TrainingGoal
    ) {
        let preferred = preferredActionIds(for: goal)
        guard !preferred.isEmpty else { return }
        let preferredSet = Set(preferred)
        for i in ranked.indices {
            if preferredSet.contains(ranked[i].actionId) {
                ranked[i].score += 12
            } else if ranked[i].actionId == "action:wait" {
                ranked[i].score -= 4
            }
        }
        ranked.sort { $0.score > $1.score }
    }

    private func preferredActionIds(for goal: TrainingGoal) -> [String] {
        switch goal.preset {
        case .buildAppleFarm:
            if let oid = goal.preset.objectId {
                return ["action:build:\(oid)"]
            }
            return []
        case .earnGold:
            return [
                "action:build:\(AppleOrchard.objectId)",
                "action:build:\(Farm.objectId)",
                "action:build:\(Market.objectId)",
                "action:build:\(Lager.objectId)",
                "action:build:\(Smocnica.objectId)"
            ]
        case .trainSoldiers:
            return [
                "action:build:\(Training.objectId)",
                "action:build:\(House.objectId)"
            ] + SoldierType.allCases.map { "action:train:\($0.id)" }
        }
    }

    /// Pohlepno: najviši logit prvi.
    private func rankedActions(
        logits: [Float],
        vocabulary: AILordVocabulary
    ) -> [(actionId: String, score: Float)] {
        var out: [(String, Float)] = []
        for (index, actionId) in vocabulary.actions.enumerated() {
            guard index < logits.count else { continue }
            out.append((actionId, logits[index]))
        }
        return out.sorted { $0.1 > $1.1 }
    }

    /// Istraživanje: Gumbel-max na logitima / temperature → redoslijed koji AI „baca kockice“,
    /// i dalje proporcionalno politici (jače akcije češće, slabije ponekad).
    private func exploreRankedActions(
        logits: [Float],
        vocabulary: AILordVocabulary,
        temperature: Float
    ) -> [(actionId: String, score: Float)] {
        let t = max(0.35, temperature)
        var out: [(String, Float)] = []
        for (index, actionId) in vocabulary.actions.enumerated() {
            guard index < logits.count else { continue }
            let u = Float.random(in: 1e-6..<1)
            let gumbel = -log(-log(u))
            let score = logits[index] / t + gumbel
            out.append((actionId, score))
        }
        return out.sorted { $0.1 > $1.1 }
    }
}

extension GameState {
    /// Lord razmišlja po svom ritmu; potez izvršava samo kad odluči da treba (ne na fiksni sat).
    func tickAILords() {
        guard aiEnabled else { return }
        if isSoloTrainingActive, soloTrainingPending != nil || isSoloTrainingShowingCorrect { return }
        let lords = computerLords.filter { !$0.isDefeated }
        guard !lords.isEmpty, currentTurn > 0 else { return }
        let gap = max(1, Int((aiThinkIntervalSeconds * Double(matchTicksPerSecond)).rounded()))
        for lord in lords {
            let due = aiNextThinkTurn[lord.id] ?? 1
            guard currentTurn >= due else { continue }
            aiNextThinkTurn[lord.id] = currentTurn + gap

            let stateFeatures = AILordStateEncoder.encode(from: self)
            let decision = ComputerLordAI(realmId: lord.id, profileId: lord.aiProfileId).proposeMove(in: self)
            var text = decision.thought
            var row = 0
            var col = 0
            if let seat = realmSeats.seats.first(where: { $0.id == lord.id || $0.realmIds.contains(lord.id) }) {
                row = Int(seat.castleRow.rounded())
                col = Int(seat.castleCol.rounded())
            }

            let move = decision.move
            let wantsAction = move.map { $0.actionId != "action:wait" } ?? false
            var actionId = move?.actionId ?? "action:wait"

            if wantsAction, let move {
                let checkpoint = isSoloTrainingActive ? captureTrainingCheckpoint() : nil
                let result = executeAIMove(move, forRealmId: lord.id)
                text += " \(result.message)"
                if let r = result.row { row = r }
                if let c = result.col { col = c }
                actionId = move.actionId

                if isSoloTrainingActive, let checkpoint, let profileId = lord.aiProfileId ?? sandboxPersonaLordId {
                    soloTrainingPending = SoloTrainingPending(
                        lordId: lord.id,
                        profileId: profileId,
                        lordName: lord.name,
                        thought: text,
                        actionId: actionId,
                        stateFeatures: stateFeatures,
                        checkpoint: checkpoint
                    )
                    pauseGame()
                    break
                }
            } else {
                text += " Napravio: čeka."
                actionId = "action:wait"
            }

            if recordThisMatch || MatchHistoryStore.shared.isRecording {
                MatchHistoryStore.shared.noteThought(
                    from: self,
                    lord: lord.name,
                    text: text,
                    row: row,
                    col: col,
                    actionId: actionId
                )
            }
        }
    }

    /// Pravokutnik oko vlastitih vojnika. Nil kad nema vojnika.
    func aiMarkArmyMove(realmId: String) -> AILordOrderedMove? {
        guard let seat = realmSeats.seats.first(where: { $0.id == realmId || $0.realmIds.contains(realmId) }) else {
            return nil
        }
        let soldiers = people.people.filter {
            $0.factionId == seat.id && $0.role == .soldier && $0.healthPercent > 0 && $0.activity != .leaving
        }
        guard !soldiers.isEmpty else { return nil }
        let minRow = soldiers.map(\.row).min() ?? 0
        let maxRow = soldiers.map(\.row).max() ?? 0
        let minCol = soldiers.map(\.col).min() ?? 0
        let maxCol = soldiers.map(\.col).max() ?? 0
        let originRow = min(max(0, Int(floor(minRow)) - 1), gameMap.rows - 1)
        let originCol = min(max(0, Int(floor(minCol)) - 1), gameMap.cols - 1)
        let farRow = min(max(0, Int(ceil(maxRow)) + 1), gameMap.rows - 1)
        let farCol = min(max(0, Int(ceil(maxCol)) + 1), gameMap.cols - 1)
        return .markArmy(originRow: originRow, originCol: originCol, farRow: farRow, farCol: farCol)
    }

    /// Ciljna ćelija za slanje: najbliži neprijateljski vojnik, inače kralj. Ako vojska nije označena, prvo je označi.
    func aiSendArmyMove(realmId: String) -> AILordOrderedMove? {
        guard let seat = realmSeats.seats.first(where: { $0.id == realmId || $0.realmIds.contains(realmId) }) else {
            return nil
        }
        var marked = (aiMarkedByFaction[seat.id] ?? []).filter { mark in
            mark.isKing || people.person(id: mark.id)?.canBeMarked == true
        }
        if marked.isEmpty {
            guard let markMove = aiMarkArmyMove(realmId: realmId) else { return nil }
            _ = executeAIMove(markMove, forRealmId: realmId)
            marked = aiMarkedByFaction[seat.id] ?? []
        }
        guard !marked.isEmpty, let dest = aiArmyDestination(factionId: seat.id) else { return nil }
        return .sendArmy(row: dest.row, col: dest.col)
    }

    func aiCanTrain(target: String, realmId: String) -> Bool {
        guard let seat = realmSeats.seats.first(where: { $0.id == realmId || $0.realmIds.contains(realmId) }) else {
            return false
        }
        if let soldier = SoldierType.allCases.first(where: { $0.id == target }) {
            return trainingProblem(soldier, faction: seat.id) == nil
        }
        if let specialist = SpecialistType.allCases.first(where: { $0.id == target }) {
            return specialistTrainingProblem(specialist, faction: seat.id) == nil
        }
        return false
    }

    private func aiArmyDestination(factionId: String) -> (row: Int, col: Int)? {
        let own = people.people.filter {
            $0.factionId == factionId && $0.role == .soldier && $0.healthPercent > 0
        }
        let originRow = own.map(\.row).reduce(0, +) / Double(max(1, own.count))
        let originCol = own.map(\.col).reduce(0, +) / Double(max(1, own.count))

        let enemies = people.people.filter { enemy in
            enemy.role == .soldier && enemy.healthPercent > 0 && enemy.factionId != factionId
                && relation(between: factionId, and: enemy.factionId) == .enemy
        }
        if let nearest = enemies.min(by: {
            hypot($0.row - originRow, $0.col - originCol) < hypot($1.row - originRow, $1.col - originCol)
        }) {
            return (
                min(max(0, Int(nearest.row.rounded())), gameMap.rows - 1),
                min(max(0, Int(nearest.col.rounded())), gameMap.cols - 1)
            )
        }
        if let king = realmSeats.seats.first(where: {
            $0.kingAlive && $0.id != factionId && relation(between: factionId, and: $0.id) == .enemy
        }) {
            return (
                min(max(0, Int(king.kingRow.rounded())), gameMap.rows - 1),
                min(max(0, Int(king.kingCol.rounded())), gameMap.cols - 1)
            )
        }
        return nil
    }

    func findAIBuildSpot(objectId: String, nearRow: Int, nearCol: Int) -> (row: Int, col: Int)? {
        let obj = ObjectCatalog.shared.object(id: objectId)
        let catalogW = max(1, obj?.size.width ?? 1)
        let catalogH = max(1, obj?.size.height ?? 1)
        for radius in 3...16 {
            for dr in -radius...radius {
                for dc in -radius...radius where max(abs(dr), abs(dc)) == radius {
                    let row = nearRow + dr
                    let col = nearCol + dc
                    guard let size = BuildRules.placementSize(
                        objectId: objectId,
                        row: row,
                        col: col,
                        map: gameMap,
                        catalogWidth: catalogW,
                        catalogHeight: catalogH
                    ) else { continue }
                    let width = size.width
                    let height = size.height
                    guard row >= 1, col >= 1, row + height < gameMap.rows, col + width < gameMap.cols else { continue }
                    guard mapLogic.isFree(.surface, row: row, col: col, width: width, height: height) else { continue }
                    if buildRuleViolation(objectId: objectId, row: row, col: col, width: width, height: height) != nil { continue }
                    return (row, col)
                }
            }
        }
        return nil
    }
}
