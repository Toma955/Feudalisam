//
//  AILordHumanMoves.swift
//  Feudalism
//
//  Sastavlja konkretan AI potez za naredbe koje čovjek izdaje u partiji:
//  pravokutnik oznake, ciljna ćelija, neprijatelj, dvorac, građevina.
//

import Foundation

/// Ulazi za legalne AI poteze. Vojska i oznaka se skeniraju jednom po razmišljanju.
final class AILordLegalMoveCache {
    let realmId: String
    let factionId: String
    let people: [Person]
    let peopleById: [String: Person]
    let markRects: [GroundMark]
    let marked: [MarkedPerson]
    let sendDestinations: [(row: Int, col: Int)]
    let enemyTargets: [(id: String, row: Int, col: Int)]
    let markedCombat: [Person]
    let markedRanged: [Person]
    var buildSpots: [String: (row: Int, col: Int)?] = [:]

    init(gameState: GameState, realmId: String, factionId: String) {
        self.realmId = realmId
        self.factionId = factionId
        let folks = gameState.people.people
        self.people = folks
        var byId: [String: Person] = [:]
        byId.reserveCapacity(folks.count)
        for person in folks where byId[person.id] == nil {
            byId[person.id] = person
        }
        self.peopleById = byId
        self.markRects = gameState.aiMarkRectCandidates(factionId: factionId, people: folks)
        let rawMarked = gameState.aiMarkedByFaction[factionId] ?? []
        self.marked = rawMarked.filter { mark in
            mark.isKing || byId[mark.id]?.canBeMarked == true
        }
        self.markedCombat = marked.compactMap { mark in
            guard let person = byId[mark.id], person.role == .soldier, person.healthPercent > 0 else { return nil }
            return person
        }
        self.markedRanged = markedCombat.filter { CombatRules.usesRangedAttack($0) }
        self.enemyTargets = folks.compactMap { enemy in
            guard enemy.role == .soldier, enemy.healthPercent > 0,
                  gameState.isEnemyAttackTarget(enemy.id, of: factionId) else { return nil }
            return (enemy.id, Int(enemy.row.rounded()), Int(enemy.col.rounded()))
        }
        self.sendDestinations = gameState.aiSendDestinations(
            factionId: factionId,
            marked: marked,
            peopleById: byId,
            enemies: enemyTargets
        )
    }

    func buildSpot(
        objectId: String,
        gameState: GameState,
        nearRow: Int,
        nearCol: Int
    ) -> (row: Int, col: Int)? {
        if let cached = buildSpots[objectId] { return cached }
        let spot = gameState.findAIBuildSpot(objectId: objectId, nearRow: nearRow, nearCol: nearCol)
        buildSpots[objectId] = spot
        return spot
    }
}

extension GameState {
    func makeAILordLegalMoveCache(realmId: String) -> AILordLegalMoveCache? {
        guard let seat = realmSeats.seats.first(where: { $0.id == realmId || $0.realmIds.contains(realmId) }) else {
            return nil
        }
        return AILordLegalMoveCache(gameState: self, realmId: realmId, factionId: seat.id)
    }

    /// Lord ima živu vojsku, a neprijatelj još ima vojnika ili kralja.
    func aiLordHasBattleToFight(realmId: String) -> Bool {
        guard let cache = makeAILordLegalMoveCache(realmId: realmId) else { return false }
        return aiLordHasBattleToFight(cache: cache)
    }

    func aiLordHasBattleToFight(cache: AILordLegalMoveCache) -> Bool {
        let ownSoldiers = cache.people.contains {
            $0.factionId == cache.factionId && $0.role == .soldier && $0.healthPercent > 0
        }
        guard ownSoldiers else { return false }
        if !cache.enemyTargets.isEmpty { return true }
        return realmSeats.seats.contains {
            $0.kingAlive && $0.id != cache.factionId && relation(between: cache.factionId, and: $0.id) == .enemy
        }
    }

    /// Izvediva vojna naredba po redu politike. Slanje bez oznake prvo označi vojsku.
    func aiPreferredBattleMove(
        realmId: String,
        rankedActionIds: [String],
        cache: AILordLegalMoveCache,
        nearRow: Int,
        nearCol: Int
    ) -> AILordOrderedMove? {
        _ = realmId
        for actionId in rankedActionIds where Self.aiArmyCommand(actionId) {
            if let move = aiLegalMove(
                actionId: actionId,
                cache: cache,
                nearRow: nearRow,
                nearCol: nearCol
            ) {
                return move
            }
            if actionId == "action:send_army", cache.marked.isEmpty,
               let mark = aiMarkArmyMove(cache: cache) {
                return mark
            }
        }
        if cache.marked.isEmpty {
            return aiMarkArmyMove(cache: cache)
        }
        return aiSendArmyMove(cache: cache)
    }

    static func aiArmyCommand(_ actionId: String) -> Bool {
        switch actionId {
        case "action:mark_army", "action:send_army", "action:stance:sword", "action:stance:shield",
             "action:ranged_attack", "action:clear_mark", "action:king_wander_on", "action:king_wander_off":
            return true
        default:
            return actionId.hasPrefix("action:select_group:")
        }
    }

    /// Legalni potez za akciju politike, ili nil kad naredba sada nije izvediva.
    func aiLegalMove(
        actionId: String,
        realmId: String,
        nearRow: Int,
        nearCol: Int
    ) -> AILordOrderedMove? {
        guard let cache = makeAILordLegalMoveCache(realmId: realmId) else { return nil }
        return aiLegalMove(actionId: actionId, cache: cache, nearRow: nearRow, nearCol: nearCol)
    }

    func aiLegalMove(
        actionId: String,
        cache: AILordLegalMoveCache,
        nearRow: Int,
        nearCol: Int
    ) -> AILordOrderedMove? {
        let factionId = cache.factionId
        let realmId = cache.realmId
        _ = realmId

        if actionId.hasPrefix("action:build:") {
            let objectId = String(actionId.dropFirst("action:build:".count))
            let price = PriceList.price(for: objectId)
            guard canAfford(price, faction: factionId) else { return nil }
            guard let spot = cache.buildSpot(objectId: objectId, gameState: self, nearRow: nearRow, nearCol: nearCol) else { return nil }
            return .build(objectId, row: spot.row, col: spot.col)
        }
        if actionId.hasPrefix("action:train:") {
            let target = String(actionId.dropFirst("action:train:".count))
            guard aiCanTrain(target: target, realmId: realmId) else { return nil }
            return .train(target)
        }
        if actionId.hasPrefix("action:buy:") {
            let goodId = String(actionId.dropFirst("action:buy:".count))
            guard let good = Good(rawValue: goodId), aiCanBuy(good, factionId: factionId) else { return nil }
            return .buy(goodId)
        }
        if actionId.hasPrefix("action:sell:") {
            let goodId = String(actionId.dropFirst("action:sell:".count))
            guard let good = Good(rawValue: goodId), aiCanSell(good, factionId: factionId) else { return nil }
            return .sell(goodId)
        }

        switch actionId {
        case "action:wait":
            return .wait()
        case "action:mark_army":
            return aiMarkArmyMove(cache: cache)
        case "action:send_army":
            return aiSendArmyMove(cache: cache)
        case "action:stance:sword":
            guard !cache.markedCombat.isEmpty else { return nil }
            return .stance(.sword)
        case "action:stance:shield":
            guard !cache.markedCombat.isEmpty else { return nil }
            return .stance(.shield)
        case "action:ranged_attack":
            return aiRangedAttackMove(cache: cache)
        case "action:clear_mark":
            guard !(aiMarkedByFaction[factionId] ?? []).isEmpty else { return nil }
            return .clearMark()
        case "action:select_group:king":
            return aiSelectGroupMove(groupId: "king", cache: cache)
        case "action:king_wander_on":
            return aiKingWanderMove(factionId: factionId, on: true)
        case "action:king_wander_off":
            return aiKingWanderMove(factionId: factionId, on: false)
        case "action:sleep":
            return aiWorkplaceMove(actionId: actionId, factionId: factionId, wantClosed: false, demolish: false)
        case "action:wake":
            return aiWorkplaceMove(actionId: actionId, factionId: factionId, wantClosed: true, demolish: false)
        case "action:demolish":
            return aiWorkplaceMove(actionId: actionId, factionId: factionId, wantClosed: nil, demolish: true)
        case "action:deposit_gold":
            guard campaign.type == .economic, goodAmount(.gold, of: factionId) > 0 else { return nil }
            return .depositGold()
        case "action:declare_war":
            return aiDiplomacyMove(actionId: actionId, factionId: factionId, relation: .enemy)
        case "action:make_peace":
            return aiDiplomacyMove(actionId: actionId, factionId: factionId, relation: .neutral)
        case "action:make_alliance":
            return aiDiplomacyMove(actionId: actionId, factionId: factionId, relation: .ally)
        case "action:buy_hive":
            return aiFlowerHiveMove(factionId: factionId)
        case "action:candles_on":
            return aiFlowerCandlesMove(factionId: factionId, enabled: true)
        case "action:candles_off":
            return aiFlowerCandlesMove(factionId: factionId, enabled: false)
        case "action:hire_keeper":
            return aiKeeperMove(factionId: factionId, hire: true)
        case "action:fire_keeper":
            return aiKeeperMove(factionId: factionId, hire: false)
        default:
            if actionId.hasPrefix("action:select_group:") {
                let groupId = String(actionId.dropFirst("action:select_group:".count))
                return aiSelectGroupMove(groupId: groupId, cache: cache)
            }
            if actionId.hasPrefix("action:crop:"),
               let crop = FieldCropChoice(rawValue: String(actionId.dropFirst("action:crop:".count))) {
                return aiCropMove(crop: crop, factionId: factionId)
            }
            if actionId.hasPrefix("action:mill:"),
               let grain = MillGrain(rawValue: String(actionId.dropFirst("action:mill:".count))) {
                return aiMillMove(grain: grain, factionId: factionId)
            }
            if actionId.hasPrefix("action:tower_passage:"),
               let mode = TowerPassageMode(rawValue: String(actionId.dropFirst("action:tower_passage:".count))) {
                return aiTowerPassageMove(mode: mode, factionId: factionId)
            }
            if actionId.hasPrefix("action:tower_weapon:"),
               let weapon = TowerWeapon(rawValue: String(actionId.dropFirst("action:tower_weapon:".count))) {
                return aiTowerWeaponMove(weapon: weapon, factionId: factionId)
            }
            if actionId.hasPrefix("action:warehouse_slot:"),
               let good = Good(rawValue: String(actionId.dropFirst("action:warehouse_slot:".count))) {
                return aiWarehouseSlotMove(good: good, factionId: factionId)
            }
            return nil
        }
    }

    func aiThought(for move: AILordOrderedMove, tag: String) -> String {
        let id = move.actionId
        if id.hasPrefix("action:build:") {
            let objectId = String(id.dropFirst("action:build:".count))
            let name = ObjectCatalog.shared.object(id: objectId)?.name ?? objectId
            return "\(tag): gradi \(name)."
        }
        if id.hasPrefix("action:train:") {
            let target = String(id.dropFirst("action:train:".count))
            let name = SoldierType.allCases.first(where: { $0.id == target })?.displayName
                ?? SpecialistType.allCases.first(where: { $0.id == target })?.displayName
                ?? target
            return "\(tag): obučava \(name)."
        }
        if id.hasPrefix("action:buy:") { return "\(tag): kupuje na tržnici." }
        if id.hasPrefix("action:sell:") { return "\(tag): prodaje na tržnici." }
        switch id {
        case "action:wait": return "\(tag): čeka."
        case "action:mark_army": return "\(tag): označava vojsku."
        case "action:send_army": return "\(tag): šalje vojsku."
        case "action:stance:sword": return "\(tag): postavio mač."
        case "action:stance:shield": return "\(tag): postavio štit."
        case "action:ranged_attack": return "\(tag): naredio napad iz daljine."
        case "action:clear_mark": return "\(tag): poništava oznaku."
        case "action:king_wander_on", "action:king_wander_off": return "\(tag): kraljev hod."
        case "action:sleep": return "\(tag): uspavljuje građevinu."
        case "action:wake": return "\(tag): budi građevinu."
        case "action:demolish": return "\(tag): ruši građevinu."
        case "action:deposit_gold": return "\(tag): uplaćuje u riznicu."
        case "action:declare_war": return "\(tag): objavljuje rat."
        case "action:make_peace": return "\(tag): sklapa mir."
        case "action:make_alliance": return "\(tag): sklapa savez."
        case "action:buy_hive": return "\(tag): kupuje košnicu."
        default:
            if id.hasPrefix("action:select_group:") { return "\(tag): bira skupinu." }
            return "\(tag): izdaje naredbu."
        }
    }

    /// Pravokutnik oko podskupa vlastitih ljudi: jedna vrsta, jedan vojnik, kralj, ili cijela vojska.
    func aiMarkArmyMove(realmId: String) -> AILordOrderedMove? {
        guard let cache = makeAILordLegalMoveCache(realmId: realmId) else { return nil }
        return aiMarkArmyMove(cache: cache)
    }

    func aiMarkArmyMove(cache: AILordLegalMoveCache) -> AILordOrderedMove? {
        let rects = cache.markRects
        guard !rects.isEmpty else { return nil }
        let pick = rects[abs(currentTurn) % rects.count]
        return .markArmy(originRow: pick.originRow, originCol: pick.originCol, farRow: pick.farRow, farCol: pick.farCol)
    }

    /// Šalje trenutno označenu AI skupinu. Cilj nije samo najbliži neprijatelj kad ima više legalnih ćelija.
    func aiSendArmyMove(realmId: String) -> AILordOrderedMove? {
        guard let cache = makeAILordLegalMoveCache(realmId: realmId) else { return nil }
        return aiSendArmyMove(cache: cache)
    }

    func aiSendArmyMove(cache: AILordLegalMoveCache) -> AILordOrderedMove? {
        guard !cache.marked.isEmpty else { return nil }
        let dests = cache.sendDestinations
        guard !dests.isEmpty else { return nil }
        let pick = dests[abs(currentTurn) % dests.count]
        return .sendArmy(row: pick.row, col: pick.col)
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

    fileprivate func aiMarkRectCandidates(factionId: String, people folks: [Person]? = nil) -> [GroundMark] {
        var groups: [[(row: Double, col: Double)]] = []
        let roster = folks ?? people.people
        let soldiers = roster.filter {
            $0.factionId == factionId && $0.role == .soldier && $0.healthPercent > 0 && $0.activity != .leaving
        }
        let specialists = roster.filter {
            $0.factionId == factionId && $0.role == .specialist && $0.healthPercent > 0 && $0.canBeMarked
        }
        if !soldiers.isEmpty {
            groups.append(soldiers.map { ($0.row, $0.col) })
        }
        var byType: [String: [(row: Double, col: Double)]] = [:]
        for soldier in soldiers {
            let key = soldier.resolvedSoldierType?.id ?? "soldier"
            byType[key, default: []].append((soldier.row, soldier.col))
        }
        for members in byType.values where members.count < soldiers.count {
            groups.append(members)
        }
        for soldier in soldiers where soldiers.count > 1 {
            groups.append([(soldier.row, soldier.col)])
        }
        if !specialists.isEmpty {
            groups.append(specialists.map { ($0.row, $0.col) })
        }
        if let seat = seat(of: factionId), seat.kingAlive {
            groups.append([(seat.kingRow, seat.kingCol)])
        }
        var rects: [GroundMark] = []
        var seen = Set<String>()
        for group in groups {
            guard let rect = boundingMark(of: group) else { continue }
            let key = "\(rect.originRow),\(rect.originCol),\(rect.farRow),\(rect.farCol)"
            if seen.insert(key).inserted {
                rects.append(rect)
            }
        }
        return rects
    }

    private func boundingMark(of points: [(row: Double, col: Double)]) -> GroundMark? {
        guard !points.isEmpty else { return nil }
        let minRow = points.map(\.row).min() ?? 0
        let maxRow = points.map(\.row).max() ?? 0
        let minCol = points.map(\.col).min() ?? 0
        let maxCol = points.map(\.col).max() ?? 0
        return GroundMark(
            originRow: min(max(0, Int(floor(minRow)) - 1), gameMap.rows - 1),
            originCol: min(max(0, Int(floor(minCol)) - 1), gameMap.cols - 1),
            farRow: min(max(0, Int(ceil(maxRow)) + 1), gameMap.rows - 1),
            farCol: min(max(0, Int(ceil(maxCol)) + 1), gameMap.cols - 1)
        )
    }

    fileprivate func aiSendDestinations(
        factionId: String,
        marked: [MarkedPerson],
        peopleById: [String: Person]? = nil,
        enemies: [(id: String, row: Int, col: Int)]? = nil
    ) -> [(row: Int, col: Int)] {
        var dests: [(row: Int, col: Int)] = []
        var seen = Set<String>()
        func add(_ row: Int, _ col: Int) {
            let r = min(max(0, row), gameMap.rows - 1)
            let c = min(max(0, col), gameMap.cols - 1)
            let key = "\(r),\(c)"
            if seen.insert(key).inserted {
                dests.append((r, c))
            }
        }

        let enemyCells = enemies ?? people.people.compactMap { enemy -> (id: String, row: Int, col: Int)? in
            guard enemy.role == .soldier, enemy.healthPercent > 0,
                  isEnemyAttackTarget(enemy.id, of: factionId) else { return nil }
            return (enemy.id, Int(enemy.row.rounded()), Int(enemy.col.rounded()))
        }
        for enemy in enemyCells {
            add(enemy.row, enemy.col)
        }
        for king in realmSeats.seats where king.kingAlive && king.id != factionId
            && relation(between: factionId, and: king.id) == .enemy {
            add(Int(king.kingRow.rounded()), Int(king.kingCol.rounded()))
        }
        if let seat = seat(of: factionId) {
            add(Int(seat.castleRow.rounded()), Int(seat.castleCol.rounded()))
        }
        let lookup = peopleById
        let rows = marked.compactMap { mark -> Double? in
            if mark.isKing { return seat(of: factionId)?.kingRow }
            return lookup?[mark.id]?.row ?? people.person(id: mark.id)?.row
        }
        let cols = marked.compactMap { mark -> Double? in
            if mark.isKing { return seat(of: factionId)?.kingCol }
            return lookup?[mark.id]?.col ?? people.person(id: mark.id)?.col
        }
        if !rows.isEmpty {
            let row = Int((rows.reduce(0, +) / Double(rows.count)).rounded())
            let col = Int((cols.reduce(0, +) / Double(cols.count)).rounded())
            add(row + 4, col)
            add(row, col + 4)
        }
        return dests
    }

    private func aiRangedAttackMove(cache: AILordLegalMoveCache) -> AILordOrderedMove? {
        guard !cache.markedRanged.isEmpty else { return nil }
        var targets = cache.enemyTargets
        for king in realmSeats.seats where king.kingAlive
            && isEnemyAttackTarget(MarkedPerson.kingId(king.id), of: cache.factionId) {
            targets.append((MarkedPerson.kingId(king.id), Int(king.kingRow.rounded()), Int(king.kingCol.rounded())))
        }
        guard !targets.isEmpty else { return nil }
        let pick = targets[abs(currentTurn) % targets.count]
        return .rangedAttack(targetId: pick.id, row: pick.row, col: pick.col)
    }

    private func aiSelectGroupMove(groupId: String, cache: AILordLegalMoveCache) -> AILordOrderedMove? {
        let marked = cache.marked
        guard marked.count > 1 else { return nil }
        let keep: [MarkedPerson]
        if groupId == "king" {
            keep = marked.filter { $0.kingFactionId == cache.factionId }
        } else if groupId.hasPrefix("specialist:") {
            let typeId = String(groupId.dropFirst("specialist:".count))
            keep = marked.filter { cache.peopleById[$0.id]?.specialistType?.id == typeId }
        } else {
            keep = marked.filter { cache.peopleById[$0.id]?.resolvedSoldierType?.id == groupId }
        }
        guard !keep.isEmpty, keep.count < marked.count else { return nil }
        return .selectGroup(groupId)
    }

    private func aiKingWanderMove(factionId: String, on: Bool) -> AILordOrderedMove? {
        let marked = aiMarkedByFaction[factionId] ?? []
        guard marked.contains(where: { $0.kingFactionId == factionId }) else { return nil }
        guard let seat = seat(of: factionId), seat.kingAlive, seat.wandersRandomly != on else { return nil }
        return .kingWander(on: on)
    }

    private func ownedPlacements(factionId: String) -> [Placement] {
        mapLogic.allPlacements.map(\.placement).filter { !$0.isDestroyed && owner(of: $0) == factionId }
    }

    private func aiWorkplaceMove(
        actionId: String,
        factionId: String,
        wantClosed: Bool?,
        demolish: Bool
    ) -> AILordOrderedMove? {
        let owned = ownedPlacements(factionId: factionId)
        if demolish {
            guard let placement = owned.first(where: {
                $0.objectId != Castle.objectId && $0.objectId != Spring.objectId
            }) else { return nil }
            return .cellAction(actionId, row: placement.row, col: placement.col)
        }
        guard let wantClosed else { return nil }
        guard let placement = owned.first(where: { placement in
            guard hasSleepButton(for: placement) else { return false }
            let closed = buildingStates[placement.id]?.isClosed == true
            return closed == wantClosed
        }) else { return nil }
        return .cellAction(actionId, row: placement.row, col: placement.col)
    }

    private func aiDiplomacyMove(actionId: String, factionId: String, relation: FactionRelation) -> AILordOrderedMove? {
        guard !campaign.relationsFixed else { return nil }
        let others = realmSeats.seats.filter { $0.id != factionId && $0.kingAlive }
        guard !others.isEmpty else { return nil }
        let candidates = others.filter { self.relation(between: factionId, and: $0.id) != relation }
        guard !candidates.isEmpty else { return nil }
        let pick = candidates[abs(currentTurn) % candidates.count]
        return .diplomacy(
            actionId,
            targetFaction: pick.id,
            row: Int(pick.castleRow.rounded()),
            col: Int(pick.castleCol.rounded())
        )
    }

    private func aiCanBuy(_ good: Good, factionId: String) -> Bool {
        guard marketIsWorking(of: factionId), let quote = tradeQuote(good) else { return false }
        guard goodAmount(.gold, of: factionId) >= quote.buy else { return false }
        return unitsThatFit(good, adding: 1, faction: factionId) >= 1
    }

    private func aiCanSell(_ good: Good, factionId: String) -> Bool {
        marketIsWorking(of: factionId) && tradeQuote(good) != nil && goodAmount(good, of: factionId) >= 1
    }

    private func aiFlowerHiveMove(factionId: String) -> AILordOrderedMove? {
        guard canAfford(FlowerFarmRules.hivePrice, faction: factionId) else { return nil }
        guard let farm = ownedPlacements(factionId: factionId).first(where: { placement in
            guard placement.objectId == Flower.objectId else { return false }
            let hives = buildingStates[placement.id]?.flowerHives ?? []
            return (0..<FlowerFarmRules.plotCount).contains { idx in
                idx >= hives.count || !hives[idx]
            }
        }) else { return nil }
        return .cellAction("action:buy_hive", row: farm.row, col: farm.col)
    }

    private func aiFlowerCandlesMove(factionId: String, enabled: Bool) -> AILordOrderedMove? {
        guard let farm = ownedPlacements(factionId: factionId).first(where: { placement in
            placement.objectId == Flower.objectId
                && (buildingStates[placement.id]?.flowerMakesCandles ?? true) != enabled
        }) else { return nil }
        return .cellAction(enabled ? "action:candles_on" : "action:candles_off", row: farm.row, col: farm.col)
    }

    private func aiKeeperMove(factionId: String, hire: Bool) -> AILordOrderedMove? {
        guard let store = ownedPlacements(factionId: factionId).first(where: { placement in
            StorageKind.of(buildingId: placement.objectId) != nil
                && warehouseHasKeeper(placement.id) != hire
        }) else { return nil }
        if hire, peopleOf(faction: factionId).allSatisfy({ $0.role != .peasant }) { return nil }
        return .cellAction(hire ? "action:hire_keeper" : "action:fire_keeper", row: store.row, col: store.col)
    }

    private func aiCropMove(crop: FieldCropChoice, factionId: String) -> AILordOrderedMove? {
        guard let farm = ownedPlacements(factionId: factionId).first(where: { placement in
            FieldCropChoice.options(forFarm: placement.objectId).contains(crop)
                && resolvedFieldCrop(for: placement) != crop
        }) else { return nil }
        return .cellAction("action:crop:\(crop.rawValue)", row: farm.row, col: farm.col)
    }

    private func aiMillMove(grain: MillGrain, factionId: String) -> AILordOrderedMove? {
        guard let mill = ownedPlacements(factionId: factionId).first(where: { placement in
            placement.objectId == Windmill.objectId
                && (buildingStates[placement.id]?.millGrain ?? .wheat) != grain
        }) else { return nil }
        return .cellAction("action:mill:\(grain.rawValue)", row: mill.row, col: mill.col)
    }

    private func aiTowerPassageMove(mode: TowerPassageMode, factionId: String) -> AILordOrderedMove? {
        guard canAfford(TowerPassageMode.upgradePrice, faction: factionId) else { return nil }
        guard let tower = ownedPlacements(factionId: factionId).first(where: { placement in
            TowerKind.isTower(placement.objectId)
                && (buildingStates[placement.id]?.towerPassage ?? .ulaz) != mode
        }) else { return nil }
        return .cellAction("action:tower_passage:\(mode.rawValue)", row: tower.row, col: tower.col)
    }

    private func aiTowerWeaponMove(weapon: TowerWeapon, factionId: String) -> AILordOrderedMove? {
        guard let tower = ownedPlacements(factionId: factionId).first(where: { placement in
            guard let kind = TowerKind.kind(for: placement.objectId) else { return false }
            if weapon.requiresLargeTower, !kind.allowsHeavyWeapons { return false }
            let state = buildingStates[placement.id] ?? BuildingState()
            if state.activeTowerWeapon == weapon.rawValue { return true }
            if state.ownsTowerWeapon(weapon) { return true }
            return canAfford(weapon.price, faction: factionId)
        }) else { return nil }
        return .cellAction("action:tower_weapon:\(weapon.rawValue)", row: tower.row, col: tower.col)
    }

    private func aiWarehouseSlotMove(good: Good, factionId: String) -> AILordOrderedMove? {
        guard let store = ownedPlacements(factionId: factionId).first(where: { placement in
            guard let kind = StorageKind.of(buildingId: placement.objectId) else { return false }
            return kind.goods.contains(good) && warehouseHasKeeper(placement.id)
        }) else { return nil }
        return .cellAction("action:warehouse_slot:\(good.rawValue)", row: store.row, col: store.col)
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
