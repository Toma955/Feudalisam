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
    func proposeMove(in gameState: GameState, stateFeatures encoded: [Float]? = nil) -> (thought: String, move: AILordOrderedMove?) {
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
        let stateFeatures = encoded ?? AILordStateEncoder.encode(from: gameState)
        let logits = weights.forward(stateFeatures: stateFeatures).logits
        guard let cache = gameState.makeAILordLegalMoveCache(realmId: realmId) else {
            return ("nema sjedišta.", nil)
        }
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

        // U ratu politika često stavi slanje ispred oznake, a čekanje ispred oznake.
        // Dok neprijatelj ima vojsku ili kralja, lord prvo izda izvedivu vojnu naredbu.
        if gameState.aiLordHasBattleToFight(realmId: realmId),
           let move = gameState.aiPreferredBattleMove(
            realmId: realmId,
            rankedActionIds: ranked.map(\.actionId),
            cache: cache,
            nearRow: nearRow,
            nearCol: nearCol
           ) {
            return (gameState.aiThought(for: move, tag: tag), move)
        }

        for (actionId, score) in ranked {
            if actionId == "action:wait" {
                // S aktivnim ciljem — čekanje tek ako ništa drugo nije izvedivo.
                if let goal, !goalDone { continue }
                return ("\(tag): čeka.", .wait())
            }
            // Porez čovjek u partiji ne mijenja — AI ga zato ne bira kao naredbu.
            if actionId == "action:tax_up" || actionId == "action:tax_down" {
                continue
            }
            if let move = gameState.aiLegalMove(
                actionId: actionId,
                cache: cache,
                nearRow: nearRow,
                nearCol: nearCol
            ) {
                return (gameState.aiThought(for: move, tag: tag), move)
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
        // Brza partija i rat protiv AI lorda moraju ići i kad je u postavkama isključeno
        // "AI lordovi odlučuju". Inače protivnik stoji i ne izda nijednu naredbu.
        let duelNeedsOrders = isQuickMatchPractice || (!isSoloMode && !isSandboxPlay && computerLords.contains { !$0.isDefeated })
        guard aiEnabled || duelNeedsOrders else { return }
        if isSoloTrainingActive, soloTrainingPending != nil || isSoloTrainingShowingCorrect { return }
        let lords = computerLords.filter { !$0.isDefeated }
        guard !lords.isEmpty, currentTurn > 0 else { return }
        let gap = max(1, Int((aiThinkIntervalSeconds * Double(matchTicksPerSecond)).rounded()))
        for lord in lords {
            let due = aiNextThinkTurn[lord.id] ?? 1
            guard currentTurn >= due else { continue }
            aiNextThinkTurn[lord.id] = currentTurn + gap

            let stateFeatures = AILordStateEncoder.encode(from: self)
            let decision = ComputerLordAI(realmId: lord.id, profileId: lord.aiProfileId)
                .proposeMove(in: self, stateFeatures: stateFeatures)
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
            if isQuickMatchPractice {
                QuickMatchStartLog.log("\(lord.name): \(text)")
            }
        }
        publishMatchRenderFrame()
    }

}
