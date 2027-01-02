//
//  AILordActionExecutor.swift
//  Feudalism
//
//  Izvršava `AILordOrderedMove` za dani realm: stavi na (r,c), označi/pošalji, kupi/prodaj…
//

import Foundation

extension GameState {
    /// Izvrši potez za AI / computer lord. Koordinate moraju biti u potezu kad akcija traži ćeliju.
    @discardableResult
    func executeAIMove(_ move: AILordOrderedMove, forRealmId realmId: String) -> AILordActionResult {
        guard let seat = seatForAIRealm(realmId) else {
            return .fail("Nema sjedišta za realm.")
        }
        let factionId = seat.id
        let rules = AILordRulebook.current
        guard let rule = rules.actions.first(where: { $0.id == move.actionId }) else {
            return .fail("Nepoznata akcija \(move.actionId).")
        }
        if rule.needsRect, move.rect == nil {
            return .fail("Akcija traži pravokutnik (row/col + farRow/farCol).")
        }
        if rule.needsCell, move.cell == nil {
            return .fail("Akcija traži ćeliju (row/col).")
        }

        switch rule.kind {
        case "wait":
            return .success("Čeka.")
        case "build":
            return executeAIBuild(objectId: rule.target, owner: factionId, move: move)
        case "workplace":
            return executeAIWorkplace(rule: rule, factionId: factionId, move: move)
        case "army":
            return executeAIArmy(rule: rule, factionId: factionId, move: move)
        case "trade":
            return executeAITrade(rule: rule, factionId: factionId)
        case "economy":
            return executeAIEconomy(rule: rule, factionId: factionId)
        case "diplomacy":
            return executeAIDiplomacy(rule: rule, factionId: factionId, move: move)
        case "train":
            return executeAITrain(target: rule.target, factionId: factionId)
        case "building":
            return executeAIBuildingCommand(rule: rule, factionId: factionId, move: move)
        default:
            return .fail("Nepodržana vrsta \(rule.kind).")
        }
    }

    private func seatForAIRealm(_ realmId: String) -> RealmSeat? {
        realmSeats.seats.first { $0.id == realmId || $0.realmIds.contains(realmId) }
    }

    private func executeAIBuild(objectId: String, owner: String, move: AILordOrderedMove) -> AILordActionResult {
        guard let cell = move.cell else { return .fail("Nema ćelije.") }
        guard placeAIBuilding(objectId: objectId, owner: owner, row: cell.row, col: cell.col) else {
            return .fail("Ne može sagraditi \(objectId) na \(cell.row),\(cell.col).")
        }
        let name = ObjectCatalog.shared.object(id: objectId)?.name ?? objectId
        return .success("Sagradio \(name).", row: cell.row, col: cell.col)
    }

    /// Postavi građevinu točno na (row, col). Bez traženja alternativnog mjesta.
    @discardableResult
    func placeAIBuilding(objectId: String, owner: String, row: Int, col: Int) -> Bool {
        let obj = ObjectCatalog.shared.object(id: objectId)
        guard let size = BuildRules.placementSize(
            objectId: objectId,
            row: row,
            col: col,
            map: gameMap,
            catalogWidth: obj?.size.width ?? 1,
            catalogHeight: obj?.size.height ?? 1
        ) else { return false }
        let width = size.width
        let height = size.height
        guard row >= 1, col >= 1, row + height <= gameMap.rows, col + width <= gameMap.cols else { return false }
        guard mapLogic.isFree(.surface, row: row, col: col, width: width, height: height) else { return false }
        if buildRuleViolation(objectId: objectId, row: row, col: col, width: width, height: height) != nil { return false }
        let price = PriceList.price(for: objectId)
        guard canAfford(price, faction: owner) else { return false }
        guard let placed = gameMap.place(
            objectId: objectId,
            width: width,
            height: height,
            atRow: row,
            col: col,
            ownerId: owner
        ) else { return false }
        pay(price, faction: owner)
        noteBuildingBorn(placed.id)
        notePlacementsChanged()
        return true
    }

    private func executeAIWorkplace(
        rule: AILordRulebook.ActionRule,
        factionId: String,
        move: AILordOrderedMove
    ) -> AILordActionResult {
        guard let cell = move.cell else { return .fail("Nema ćelije.") }
        guard let placement = placementOwned(atRow: cell.row, col: cell.col, factionId: factionId) else {
            return .fail("Nema tvoje građevine na \(cell.row),\(cell.col).")
        }
        switch rule.id {
        case "action:sleep":
            setWorkplaceClosed(placementId: placement.id, closed: true)
            return .success("Uspavao građevinu.", row: cell.row, col: cell.col)
        case "action:wake":
            setWorkplaceClosed(placementId: placement.id, closed: false)
            return .success("Probudio građevinu.", row: cell.row, col: cell.col)
        case "action:demolish":
            demolishPlacement(id: placement.id)
            return .success("Srušio građevinu.", row: cell.row, col: cell.col)
        default:
            return .fail("Nepoznato radno mjesto: \(rule.id).")
        }
    }

    private func placementOwned(atRow row: Int, col: Int, factionId: String) -> Placement? {
        guard let p = gameMap.placement(at: MapCoordinate(row: row, col: col)) else { return nil }
        guard owner(of: p) == factionId, !p.isDestroyed else { return nil }
        return p
    }

    private func executeAIArmy(
        rule: AILordRulebook.ActionRule,
        factionId: String,
        move: AILordOrderedMove
    ) -> AILordActionResult {
        switch rule.id {
        case "action:mark_army":
            guard let mark = move.rect else { return .fail("Nema pravokutnika.") }
            let marked = people(inside: mark, factionId: factionId)
            guard !marked.isEmpty else { return .fail("Pravokutnik nije uhvatio vlastite ljude.") }
            aiMarkedByFaction[factionId] = marked
            return .success(
                "Označio \(marked.count) jedinica.",
                row: mark.originRow,
                col: mark.originCol
            )
        case "action:send_army":
            guard let cell = move.cell else { return .fail("Nema cilja.") }
            let marked = livingAIMarks(factionId: factionId)
            guard !marked.isEmpty else { return .fail("Nema označenih jedinica.") }
            sendArmy(marked, factionId: factionId, row: cell.row, col: cell.col)
            aiMarkedByFaction[factionId] = nil
            return .success("Poslao vojsku.", row: cell.row, col: cell.col)
        case "action:stance:sword":
            guard !markedCombatSoldiers(of: factionId).isEmpty else { return .fail("Nema označenih vojnika.") }
            setMarkedCombatStance(.sword, factionId: factionId)
            return .success("Postavio mač.")
        case "action:stance:shield":
            guard !markedCombatSoldiers(of: factionId).isEmpty else { return .fail("Nema označenih vojnika.") }
            setMarkedCombatStance(.shield, factionId: factionId)
            return .success("Postavio štit.")
        case "action:ranged_attack":
            let targetId = move.targetId ?? enemyAttackTargetId(atRow: move.row, col: move.col, factionId: factionId)
            guard let targetId else { return .fail("Nema cilja napada.") }
            guard orderMarkedBowAttack(targetId: targetId, factionId: factionId) else {
                return .fail("Napad iz daljine nije uspio.")
            }
            return .success("Naredio napad iz daljine.", row: move.row, col: move.col)
        case "action:clear_mark":
            guard !(aiMarkedByFaction[factionId] ?? []).isEmpty else { return .fail("Nema oznake.") }
            aiMarkedByFaction[factionId] = nil
            return .success("Poništio oznaku.")
        case "action:king_wander_on", "action:king_wander_off":
            let marked = livingAIMarks(factionId: factionId)
            guard marked.contains(where: { $0.kingFactionId == factionId }) else {
                return .fail("Kralj nije označen.")
            }
            guard let seat = seat(of: factionId), seat.kingAlive else { return .fail("Kralj nije živ.") }
            let wantOn = rule.id == "action:king_wander_on"
            guard seat.wandersRandomly != wantOn else { return .fail("Nasumični hod je već tako.") }
            realmSeats.setWandersRandomly(
                factionId: factionId,
                wantOn,
                rows: gameMap.rows,
                cols: gameMap.cols
            )
            objectWillChange.send()
            return .success(wantOn ? "Kralj šeta." : "Kralj stoji.")
        default:
            if rule.id.hasPrefix("action:select_group:") {
                return executeAISelectGroup(rule: rule, factionId: factionId)
            }
            return .fail("Nepoznata vojna akcija.")
        }
    }

    private func livingAIMarks(factionId: String) -> [MarkedPerson] {
        (aiMarkedByFaction[factionId] ?? []).filter { mark in
            mark.isKing || people.person(id: mark.id)?.canBeMarked == true
        }
    }

    private func executeAISelectGroup(rule: AILordRulebook.ActionRule, factionId: String) -> AILordActionResult {
        let marked = livingAIMarks(factionId: factionId)
        guard !marked.isEmpty else { return .fail("Nema označenih jedinica.") }
        let groupId = String(rule.id.dropFirst("action:select_group:".count))
        let keep: [MarkedPerson]
        if groupId == "king" {
            keep = marked.filter { $0.kingFactionId == factionId }
        } else if groupId.hasPrefix("specialist:") {
            let typeId = String(groupId.dropFirst("specialist:".count))
            keep = marked.filter { people.person(id: $0.id)?.specialistType?.id == typeId }
        } else {
            keep = marked.filter { people.person(id: $0.id)?.resolvedSoldierType?.id == groupId }
        }
        guard !keep.isEmpty else { return .fail("Ta grupa nije u oznaci.") }
        aiMarkedByFaction[factionId] = keep
        return .success("Ostavio samo \(keep.count) iz grupe.")
    }

    private func enemyAttackTargetId(atRow row: Int?, col: Int?, factionId: String) -> String? {
        guard let row, let col else { return nil }
        let enemies = people.people.filter {
            $0.role == .soldier && $0.healthPercent > 0 && isEnemyAttackTarget($0.id, of: factionId)
        }
        if let nearest = enemies.min(by: {
            hypot($0.row - Double(row), $0.col - Double(col)) < hypot($1.row - Double(row), $1.col - Double(col))
        }), hypot(nearest.row - Double(row), nearest.col - Double(col)) < 2.5 {
            return nearest.id
        }
        if let king = realmSeats.seats.first(where: {
            $0.kingAlive && isEnemyAttackTarget(MarkedPerson.kingId($0.id), of: factionId)
                && hypot($0.kingRow - Double(row), $0.kingCol - Double(col)) < 2.5
        }) {
            return MarkedPerson.kingId(king.id)
        }
        return nil
    }

    private func executeAITrade(rule: AILordRulebook.ActionRule, factionId: String) -> AILordActionResult {
        guard let good = Good(rawValue: rule.target) else {
            return .fail("Nepoznata roba \(rule.target).")
        }
        if rule.id.hasPrefix("action:buy:") {
            let before = goodAmount(good, of: factionId)
            marketBuy(good, faction: factionId)
            let after = goodAmount(good, of: factionId)
            guard after > before else { return .fail("Kupnja \(good.rawValue) nije uspjela.") }
            return .success("Kupio \(good.rawValue).")
        }
        if rule.id.hasPrefix("action:sell:") {
            let before = goodAmount(good, of: factionId)
            marketSell(good, faction: factionId)
            let after = goodAmount(good, of: factionId)
            guard after < before else { return .fail("Prodaja \(good.rawValue) nije uspjela.") }
            return .success("Prodao \(good.rawValue).")
        }
        return .fail("Nepoznata trgovina.")
    }

    private func executeAIEconomy(rule: AILordRulebook.ActionRule, factionId: String) -> AILordActionResult {
        switch rule.id {
        case "action:tax_up":
            setTaxLevel(taxLevel(of: factionId) + 1, faction: factionId)
            return .success("Porez \(taxLevel(of: factionId)).")
        case "action:tax_down":
            setTaxLevel(taxLevel(of: factionId) - 1, faction: factionId)
            return .success("Porez \(taxLevel(of: factionId)).")
        case "action:deposit_gold":
            let gold = goodAmount(.gold, of: factionId)
            let remaining = max(0, campaign.economicTarget - treasuryPaid(by: factionId))
            let amount = min(gold, max(remaining, gold > 0 ? min(gold, 10) : 0))
            if let err = depositToTreasury(amount, faction: factionId) { return .fail(err) }
            return .success("Uplatio zlato u riznicu.")
        default:
            return .fail("Nepoznata ekonomija.")
        }
    }

    private func executeAIDiplomacy(
        rule: AILordRulebook.ActionRule,
        factionId: String,
        move: AILordOrderedMove
    ) -> AILordActionResult {
        let relation: FactionRelation
        switch rule.id {
        case "action:declare_war": relation = .enemy
        case "action:make_peace": relation = .neutral
        case "action:make_alliance": relation = .ally
        default: return .fail("Nepoznata diplomacija.")
        }
        let targetId = move.targetId ?? diplomacyTargetId(atRow: move.row, col: move.col, factionId: factionId)
        guard let targetId else { return .fail("Nema dvorca za odnos.") }
        if let err = setRelation(relation, between: factionId, and: targetId) {
            return .fail(err)
        }
        return .success("Odnos: \(relation.displayName).", row: move.row, col: move.col)
    }

    private func diplomacyTargetId(atRow row: Int?, col: Int?, factionId: String) -> String? {
        guard let row, let col else { return nil }
        return realmSeats.seats.first(where: {
            $0.id != factionId
                && Int($0.castleRow.rounded()) == row
                && Int($0.castleCol.rounded()) == col
        })?.id
    }

    private func executeAIBuildingCommand(
        rule: AILordRulebook.ActionRule,
        factionId: String,
        move: AILordOrderedMove
    ) -> AILordActionResult {
        guard let cell = move.cell else { return .fail("Nema ćelije.") }
        guard let placement = placementOwned(atRow: cell.row, col: cell.col, factionId: factionId) else {
            return .fail("Nema tvoje građevine na \(cell.row),\(cell.col).")
        }
        switch rule.id {
        case "action:buy_hive":
            let state = buildingStates[placement.id] ?? BuildingState()
            let plot = (0..<FlowerFarmRules.plotCount).first { idx in
                idx >= state.flowerHives.count || !state.flowerHives[idx]
            }
            guard let plot else { return .fail("Sva polja već imaju košnicu.") }
            if let err = buyFlowerHive(placementId: placement.id, plot: plot, faction: factionId) {
                return .fail(err)
            }
            return .success("Kupio košnicu.", row: cell.row, col: cell.col)
        case "action:candles_on", "action:candles_off":
            guard placement.objectId == Flower.objectId else { return .fail("Nije farma cvijeća.") }
            setFlowerMakesCandles(placementId: placement.id, enabled: rule.id == "action:candles_on")
            return .success("Svijeće.", row: cell.row, col: cell.col)
        case "action:hire_keeper":
            hireWarehouseKeeper(storeId: placement.id)
            guard warehouseHasKeeper(placement.id) else { return .fail("Nema slobodnog seljaka za skladištara.") }
            return .success("Zaposlio skladištara.", row: cell.row, col: cell.col)
        case "action:fire_keeper":
            guard warehouseHasKeeper(placement.id) else { return .fail("Nema skladištara.") }
            fireWarehouseKeeper(storeId: placement.id)
            return .success("Otpustio skladištara.", row: cell.row, col: cell.col)
        default:
            if rule.id.hasPrefix("action:crop:"), let crop = FieldCropChoice(rawValue: rule.target) {
                let options = FieldCropChoice.options(forFarm: placement.objectId)
                guard options.contains(crop) else { return .fail("Taj usjev ne ide na ovu farmu.") }
                setFieldCrop(placementId: placement.id, crop: crop)
                return .success("Usjev \(crop.displayName).", row: cell.row, col: cell.col)
            }
            if rule.id.hasPrefix("action:mill:"), let grain = MillGrain(rawValue: rule.target) {
                guard placement.objectId == Windmill.objectId else { return .fail("Nije mlin.") }
                setMillGrain(placementId: placement.id, grain: grain)
                return .success("Mlin \(grain.displayName).", row: cell.row, col: cell.col)
            }
            if rule.id.hasPrefix("action:tower_passage:"), let mode = TowerPassageMode(rawValue: rule.target) {
                if let err = setTowerPassage(placementId: placement.id, mode: mode, faction: factionId) {
                    return .fail(err)
                }
                return .success("Kula \(mode.displayName).", row: cell.row, col: cell.col)
            }
            if rule.id.hasPrefix("action:tower_weapon:"), let weapon = TowerWeapon(rawValue: rule.target) {
                let err = selectTowerWeapon(placementId: placement.id, weapon: weapon, faction: factionId)
                let active = buildingStates[placement.id]?.activeTowerWeapon
                if active != weapon.rawValue, let err {
                    return .fail(err)
                }
                if active != weapon.rawValue, err == nil {
                    return .success("Skinuo posadu s kule.", row: cell.row, col: cell.col)
                }
                return .success("Kula \(weapon.displayName).", row: cell.row, col: cell.col)
            }
            if rule.id.hasPrefix("action:warehouse_slot:"), let good = Good(rawValue: rule.target) {
                guard warehouseHasKeeper(placement.id) else { return .fail("Nema skladištara.") }
                guard let slot = firstWarehouseSlot(for: placement) else { return .fail("Nema slobodnog polja tlocrta.") }
                setWarehouseSlot(storeId: placement.id, localRow: slot.row, localCol: slot.col, good: good)
                return .success("Tlocrt \(good.displayName).", row: cell.row, col: cell.col)
            }
            return .fail("Nepoznata naredba građevine.")
        }
    }

    private func firstWarehouseSlot(for placement: Placement) -> (row: Int, col: Int)? {
        for r in 0..<max(1, placement.height) {
            for c in 0..<max(1, placement.width) {
                if placement.objectId == Lager.objectId, LagerPlan.isPassage(localRow: r, localCol: c) { continue }
                return (r, c)
            }
        }
        return nil
    }

    private func executeAITrain(target: String, factionId: String) -> AILordActionResult {
        if let soldier = SoldierType.allCases.first(where: { $0.id == target }) {
            let err = trainSoldier(soldier, faction: factionId)
            if let err { return .fail(err) }
            return .success("Obučio \(soldier.displayName).")
        }
        if let specialist = SpecialistType.allCases.first(where: { $0.id == target }) {
            let err = trainSpecialist(specialist, faction: factionId)
            if let err { return .fail(err) }
            return .success("Obučio \(specialist.displayName).")
        }
        return .fail("Nepoznat tip \(target).")
    }
}
