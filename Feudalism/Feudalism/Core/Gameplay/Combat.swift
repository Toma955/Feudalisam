//
//  Combat.swift
//  Feudalism
//
//  Borba u potezu partije. Zajedničke odluke su u SoldierCombatBehavior; svaka vrsta
//  i dalje gađa svojim dometom i napadom. Mač sam ulazi u borbu, štit samo uzvraća.
//  Šteta skida postotak zdravlja; kralj na 0 zove killKing. Saveznici se ne napadaju.
//  Luk, samostrijel i bačeno koplje lete; šteta pada kad stignu. Mač i konjanik s kopljem odmah.
//

import Foundation

/// Vidljivi projektil u borbenom potezu.
enum CombatProjectile: String, Equatable {
    /// Mač i konjanik s kopljem: bez leta.
    case none
    /// Strelica luka.
    case arrow
    /// Strelica samostrijela.
    case bolt
    /// Bačeno koplje.
    case spear
}

/// Jedan pogodak u borbenom potezu. Luk, samostrijel i bačeno koplje lete do cilja.
struct CombatShot: Equatable {
    let shooterId: String
    let fromRow: Double
    let fromCol: Double
    let toRow: Double
    let toCol: Double
    let isBow: Bool
    let projectile: CombatProjectile

    init(
        shooterId: String,
        fromRow: Double,
        fromCol: Double,
        toRow: Double,
        toCol: Double,
        isBow: Bool
    ) {
        self.init(
            shooterId: shooterId,
            fromRow: fromRow,
            fromCol: fromCol,
            toRow: toRow,
            toCol: toCol,
            projectile: isBow ? .arrow : .none
        )
    }

    init(
        shooterId: String,
        fromRow: Double,
        fromCol: Double,
        toRow: Double,
        toCol: Double,
        projectile: CombatProjectile
    ) {
        self.shooterId = shooterId
        self.fromRow = fromRow
        self.fromCol = fromCol
        self.toRow = toRow
        self.toCol = toCol
        self.projectile = projectile
        self.isBow = projectile == .arrow
    }
}

/// Jedan obrub dometa za trenutnu oznaku. Polumjer je najdalji dohvat označenih daljinskih vojnika.
struct RangeCircle: Equatable {
    let personId: String
    let row: Double
    let col: Double
    let range: Double
}

/// Šteta projektila koja čeka da vidljiva strelica, samostrijel ili koplje stigne do cilja.
struct PendingBowHit: Equatable {
    let shooterId: String
    let targetPersonId: String?
    let kingFactionId: String?
    let damage: Double
    var remaining: Double
}

enum CombatAttackKind {
    case bow
    case crossbow
    case spearThrow
    case melee
}

enum CombatRules {
    /// Kralj ima 100 zdravlja, isto kao `kingHealthPercent`.
    static let kingMaxHealth: Double = 100
    /// Mač i konjanik s kopljem.
    static let meleeRange: Double = 1.75
    /// Bačeno koplje pješaka: kraće od luka, jači pogodak.
    static let spearThrowRange: Double = 3
    /// Samostrijel: 20% dalje od dvostrukog dometa luka (14.4).
    static let crossbowRange: Double = 14.4
    /// Strijelci, strijelci u oklopu i konjanici strijelci. Dvostruki stariji domet luka.
    static let bowRange: Double = 12
    /// Pauza između hitaca samostrijela, u sekundama igre.
    static let crossbowReloadSeconds: Double = 3

    /// Najdalji dohvat daljinskog oružja. Mreža susjeda mora pokriti i dugi domet samostrijela.
    static var longestRangedReach: Double {
        max(bowRange, crossbowRange, spearThrowRange)
    }

    /// Samostrijel čeka punjenje; luk i ostali pucaju čim smiju.
    static func isReloading(_ soldier: Person) -> Bool {
        (soldier.rangedReloadRemaining ?? 0) > 0
    }

    static func attackKind(of soldier: Person) -> CombatAttackKind {
        switch soldier.resolvedSoldierType ?? .swordsman {
        case .archer, .armoredArcher, .mountedArcher:
            return .bow
        case .crossbowman:
            return .crossbow
        case .spearman, .shieldSpearman:
            return .spearThrow
        case .swordsman, .shieldSwordsman, .heavyInfantry, .lancer, .knight:
            return .melee
        }
    }

    static func range(of soldier: Person) -> Double {
        switch attackKind(of: soldier) {
        case .bow: return bowRange
        case .crossbow: return crossbowRange
        case .spearThrow: return spearThrowRange
        case .melee: return meleeRange
        }
    }

    static func usesBow(_ soldier: Person) -> Bool {
        attackKind(of: soldier) == .bow
    }

    /// Luk, samostrijel ili bačeno koplje: crveni znak i klik naređuju pucanj.
    static func usesRangedAttack(_ soldier: Person) -> Bool {
        attackKind(of: soldier) != .melee
    }

    static func projectile(of soldier: Person) -> CombatProjectile {
        switch attackKind(of: soldier) {
        case .bow: return .arrow
        case .crossbow: return .bolt
        case .spearThrow: return .spear
        case .melee: return .none
        }
    }

    static func maxHealth(of soldier: Person) -> Double {
        Double((soldier.resolvedSoldierType ?? .swordsman).health)
    }

    static func attackPower(of soldier: Person) -> Double {
        Double((soldier.resolvedSoldierType ?? .swordsman).attackPower)
    }

    /// Jedan pogodak skida `attack / maxHealth` cilja, u postocima.
    static func damagePercent(attack: Double, targetMaxHealth: Double) -> Double {
        guard targetMaxHealth > 0 else { return 100 }
        return attack / targetMaxHealth * 100
    }

    /// Trajanje leta projektila, isto kao animacija na mapi.
    static func bowFlightDuration(distance: Double) -> Double {
        min(0.55, max(0.22, 0.12 + distance * 0.04))
    }
}

extension GameState {
    /// Jedan borbeni potez. Poziva se iz `stepMatch` prije provjere pobjede.
    /// Radi u svakoj partiji, uključujući Solo i Infinity. Map editor ostaje bez borbe.
    func tickCombat() {
        guard !isMapEditorMode else { return }
        advanceArcherAttackOrders()
        removeFallenSoldiers()
        let seats = realmSeats.seats
        guard seats.contains(where: \.kingAlive) else { return }

        struct Fighter {
            let id: String
            let factionId: String
            let row: Double
            let col: Double
            let layer: MapLayer
            let range: Double
            let attack: Double
            let projectile: CombatProjectile
            let stance: CombatStance
            let groupKey: String?
            let lastAttackerId: String?
            let attackKind: CombatAttackKind
            let reloadRemaining: Double
        }
        struct Target {
            let id: String
            let factionId: String
            let row: Double
            let col: Double
            let layer: MapLayer
            let maxHealth: Double
            let isKing: Bool
        }
        struct FightFocus {
            let targetId: String
            let row: Double
            let col: Double
            let layer: MapLayer
        }

        let livingKingdoms = Set(seats.filter(\.kingAlive).map(\.id))
        let soldiers = people.people.filter {
            $0.role == .soldier && $0.healthPercent > 0 && $0.activity != .leaving
                && livingKingdoms.contains($0.factionId)
        }
        guard !soldiers.isEmpty else {
            publishCombatShots([])
            return
        }

        let fighters: [Fighter] = soldiers.map { soldier in
            Fighter(
                id: soldier.id,
                factionId: soldier.factionId,
                row: soldier.row,
                col: soldier.col,
                layer: soldier.layer,
                range: CombatRules.range(of: soldier),
                attack: CombatRules.attackPower(of: soldier),
                projectile: CombatRules.projectile(of: soldier),
                stance: SoldierCombatBehavior.stance(of: soldier),
                groupKey: SoldierCombatBehavior.savedGroupKey(of: soldier),
                lastAttackerId: soldier.lastAttackerId,
                attackKind: CombatRules.attackKind(of: soldier),
                reloadRemaining: soldier.rangedReloadRemaining ?? 0
            )
        }

        var targets: [Target] = soldiers.map { soldier in
            Target(
                id: soldier.id,
                factionId: soldier.factionId,
                row: soldier.row,
                col: soldier.col,
                layer: soldier.layer,
                maxHealth: CombatRules.maxHealth(of: soldier),
                isKing: false
            )
        }
        for seat in seats where seat.kingAlive {
            targets.append(Target(
                id: "king:\(seat.id)",
                factionId: seat.id,
                row: seat.kingRow,
                col: seat.kingCol,
                layer: .surface,
                maxHealth: CombatRules.kingMaxHealth,
                isKing: true
            ))
        }

        var soldierDamage: [String: Double] = [:]
        var kingDamage: [String: Double] = [:]
        var shots: [CombatShot] = []
        var bowHits: [PendingBowHit] = []
        var attackers: [String: String] = [:]
        var struckThisTick: Set<String> = []
        var reloadIds: [String] = []

        let cellSize = max(CombatRules.longestRangedReach, 1)
        var nearby: [Int: [Int]] = [:]
        nearby.reserveCapacity(targets.count)
        for (index, target) in targets.enumerated() {
            nearby[combatGridKey(row: target.row, col: target.col, cellSize: cellSize), default: []].append(index)
        }
        var nearbyFighters: [Int: [Int]] = [:]
        nearbyFighters.reserveCapacity(fighters.count)
        for (index, fighter) in fighters.enumerated() {
            nearbyFighters[combatGridKey(row: fighter.row, col: fighter.col, cellSize: cellSize), default: []].append(index)
        }
        let fighterIndex = Dictionary(uniqueKeysWithValues: fighters.enumerated().map { ($0.element.id, $0.offset) })
        let targetById = Dictionary(uniqueKeysWithValues: targets.map { ($0.id, $0) })

        var groupFocus: [String: FightFocus] = [:]
        var circleFocus: [String: FightFocus] = [:]

        func nearestEnemy(of fighter: Fighter, reach: Double) -> (target: Target, distance: Double)? {
            var best: (target: Target, distance: Double)?
            let minRow = Int(floor((fighter.row - reach) / cellSize))
            let maxRow = Int(floor((fighter.row + reach) / cellSize))
            let minCol = Int(floor((fighter.col - reach) / cellSize))
            let maxCol = Int(floor((fighter.col + reach) / cellSize))
            for gridRow in minRow...maxRow {
                for gridCol in minCol...maxCol {
                    guard let bucket = nearby[combatGridKey(gridRow: gridRow, gridCol: gridCol)] else { continue }
                    for index in bucket {
                        let target = targets[index]
                        guard target.factionId != fighter.factionId else { continue }
                        guard relation(between: fighter.factionId, and: target.factionId) == .enemy else { continue }
                        guard target.layer == fighter.layer else { continue }
                        let distance = hypot(target.row - fighter.row, target.col - fighter.col)
                        guard distance <= reach else { continue }
                        if let current = best {
                            if distance > current.distance { continue }
                            if distance == current.distance, target.id >= current.target.id { continue }
                        }
                        best = (target, distance)
                    }
                }
            }
            return best
        }

        func canFire(_ fighter: Fighter) -> Bool {
            fighter.attackKind != .crossbow || fighter.reloadRemaining <= 0
        }

        func recordHit(_ fighter: Fighter, _ hit: (target: Target, distance: Double)) {
            guard canFire(fighter) else { return }
            shots.append(CombatShot(
                shooterId: fighter.id,
                fromRow: fighter.row,
                fromCol: fighter.col,
                toRow: hit.target.row,
                toCol: hit.target.col,
                projectile: fighter.projectile
            ))
            let damage = CombatRules.damagePercent(attack: fighter.attack, targetMaxHealth: hit.target.maxHealth)
            if fighter.projectile != .none {
                bowHits.append(PendingBowHit(
                    shooterId: fighter.id,
                    targetPersonId: hit.target.isKing ? nil : hit.target.id,
                    kingFactionId: hit.target.isKing ? hit.target.factionId : nil,
                    damage: damage,
                    remaining: CombatRules.bowFlightDuration(distance: hit.distance)
                ))
            } else if hit.target.isKing {
                kingDamage[hit.target.factionId, default: 0] += damage
            } else {
                soldierDamage[hit.target.id, default: 0] += damage
                attackers[hit.target.id] = fighter.id
            }
            struckThisTick.insert(fighter.id)
            if fighter.attackKind == .crossbow {
                reloadIds.append(fighter.id)
            }
        }

        func markFight(_ fighter: Fighter, focus: FightFocus) {
            guard SoldierCombatBehavior.pullsGroup(fighter.stance) else { return }
            if let key = fighter.groupKey {
                if groupFocus[key] == nil { groupFocus[key] = focus }
                return
            }
            let radius = SoldierCombatBehavior.fightCircleRadius
            let minRow = Int(floor((fighter.row - radius) / cellSize))
            let maxRow = Int(floor((fighter.row + radius) / cellSize))
            let minCol = Int(floor((fighter.col - radius) / cellSize))
            let maxCol = Int(floor((fighter.col + radius) / cellSize))
            for gridRow in minRow...maxRow {
                for gridCol in minCol...maxCol {
                    guard let bucket = nearbyFighters[combatGridKey(gridRow: gridRow, gridCol: gridCol)] else { continue }
                    for index in bucket {
                        let ally = fighters[index]
                        guard ally.factionId == fighter.factionId, ally.layer == fighter.layer else { continue }
                        guard ally.groupKey == nil else { continue }
                        guard SoldierCombatBehavior.pullsGroup(ally.stance) else { continue }
                        let distance = hypot(ally.row - fighter.row, ally.col - fighter.col)
                        guard distance <= radius else { continue }
                        if circleFocus[ally.id] == nil {
                            circleFocus[ally.id] = focus
                        }
                    }
                }
            }
        }

        func focus(for fighter: Fighter) -> FightFocus? {
            if let key = fighter.groupKey, let focus = groupFocus[key] { return focus }
            return circleFocus[fighter.id]
        }

        // Mač: dosadašnja automatska borba. Neprijatelj u vlastitom dometu, grupa ili krug ulazi.
        for fighter in fighters.sorted(by: { $0.id < $1.id }) {
            guard SoldierCombatBehavior.startsFight(fighter.stance) else { continue }
            guard canFire(fighter) else { continue }
            guard let hit = nearestEnemy(of: fighter, reach: fighter.range) else { continue }
            recordHit(fighter, hit)
            markFight(fighter, focus: FightFocus(
                targetId: hit.target.id,
                row: hit.target.row,
                col: hit.target.col,
                layer: hit.target.layer
            ))
        }

        // Pogodak na mač skupinu ili krug uvlači ostale članove, i kad sami još nisu u dometu.
        for fighter in fighters {
            guard SoldierCombatBehavior.pullsGroup(fighter.stance) else { continue }
            guard let attackerId = attackers[fighter.id] ?? fighter.lastAttackerId,
                  let attacker = targetById[attackerId] ?? fighterIndex[attackerId].map({ index in
                      let other = fighters[index]
                      return Target(
                        id: other.id,
                        factionId: other.factionId,
                        row: other.row,
                        col: other.col,
                        layer: other.layer,
                        maxHealth: 1,
                        isKing: false
                      )
                  }) else { continue }
            markFight(fighter, focus: FightFocus(
                targetId: attacker.id,
                row: attacker.row,
                col: attacker.col,
                layer: attacker.layer
            ))
        }

        var chaseIds: [String] = []
        var haltChaseIds: [String] = []
        for fighter in fighters.sorted(by: { $0.id < $1.id }) {
            let chasing = fighter.attackKind == .melee && people.person(id: fighter.id)?.attackTargetId != nil
            if struckThisTick.contains(fighter.id) {
                if chasing { haltChaseIds.append(fighter.id) }
                continue
            }

            if SoldierCombatBehavior.holdsPosition(fighter.stance) {
                if chasing { haltChaseIds.append(fighter.id) }
                let attackerId = attackers[fighter.id] ?? fighter.lastAttackerId
                guard let attackerId, let attacker = targetById[attackerId] else { continue }
                let distance = hypot(attacker.row - fighter.row, attacker.col - fighter.col)
                let inOwnRange = attacker.layer == fighter.layer
                    && attacker.factionId != fighter.factionId
                    && relation(between: fighter.factionId, and: attacker.factionId) == .enemy
                    && distance <= fighter.range
                let wasHit = attackers[fighter.id] != nil || fighter.lastAttackerId == attackerId
                guard SoldierCombatBehavior.canStrikeBack(
                    stance: fighter.stance,
                    attackerInOwnRange: inOwnRange,
                    wasHit: wasHit
                ) else { continue }
                recordHit(fighter, (attacker, distance))
                continue
            }

            guard SoldierCombatBehavior.chases(fighter.stance), fighter.attackKind == .melee else { continue }
            guard let fight = focus(for: fighter) else {
                if chasing { haltChaseIds.append(fighter.id) }
                continue
            }
            guard fight.layer == fighter.layer else { continue }
            let distance = hypot(fight.row - fighter.row, fight.col - fighter.col)
            if distance <= fighter.range, let target = targetById[fight.targetId] {
                recordHit(fighter, (target, distance))
                if chasing { haltChaseIds.append(fighter.id) }
            } else {
                chaseIds.append(fighter.id)
            }
        }

        if !chaseIds.isEmpty || !haltChaseIds.isEmpty {
            let chaseSet = Set(chaseIds)
            people.beginSnapshotBatch()
            for id in haltChaseIds where !chaseSet.contains(id) {
                people.update(id: id) { person in
                    guard person.attackTargetId != nil, CombatRules.attackKind(of: person) == .melee else { return }
                    person.attackTargetId = nil
                    if person.activity == .soldierMoving {
                        person.activity = .soldierIdle
                        person.targetRow = person.row
                        person.targetCol = person.col
                        person.waypoints = nil
                        person.pathTarget = nil
                    }
                }
            }
            for fighter in fighters where chaseSet.contains(fighter.id) {
                guard let fight = focus(for: fighter) else { continue }
                people.update(id: fighter.id) { person in
                    person.attackTargetId = fight.targetId
                    person.activity = .soldierMoving
                    let stand = person.isMounted
                        ? cavalryStandSlot(row: fight.row, col: fight.col)
                        : (row: fight.row, col: fight.col)
                    person.targetRow = stand.row
                    person.targetCol = stand.col
                    person.targetLayer = fight.layer
                    person.pathTarget = nil
                    person.facing = atan2(fight.col - person.col, fight.row - person.row)
                }
            }
            people.endSnapshotBatch()
        }

        if !reloadIds.isEmpty {
            people.beginSnapshotBatch()
            for id in reloadIds {
                people.update(id: id) { person in
                    person.rangedReloadRemaining = CombatRules.crossbowReloadSeconds
                }
            }
            people.endSnapshotBatch()
        }

        publishCombatShots(shots)
        pendingBowHits.append(contentsOf: bowHits)
        applyCombatDamage(soldierDamage: soldierDamage, kingDamage: kingDamage, attackers: attackers)
    }

    /// Spusti preostalo vrijeme leta. Kad projektil stigne, cilj gubi zdravlje.
    func advancePendingBowHits(dt: Double) {
        guard dt > 0, !pendingBowHits.isEmpty else { return }
        var soldierDamage: [String: Double] = [:]
        var kingDamage: [String: Double] = [:]
        var attackers: [String: String] = [:]
        var stillFlying: [PendingBowHit] = []
        for var hit in pendingBowHits {
            hit.remaining -= dt
            if hit.remaining > 0 {
                stillFlying.append(hit)
                continue
            }
            if let factionId = hit.kingFactionId {
                kingDamage[factionId, default: 0] += hit.damage
            } else if let id = hit.targetPersonId {
                soldierDamage[id, default: 0] += hit.damage
                attackers[id] = hit.shooterId
            }
        }
        pendingBowHits = stillFlying
        applyCombatDamage(soldierDamage: soldierDamage, kingDamage: kingDamage, attackers: attackers)
    }

    /// Testovi i trenutni pogodak: svi projektili u letu odmah pogađaju.
    func landPendingBowHits() {
        advancePendingBowHits(dt: 10)
    }

    /// Spusti punjenje samostrijela za `dt` sekundi igre. Brzina partije ne preskače ovaj sat.
    func advanceCrossbowReload(dt: Double) {
        guard dt > 0 else { return }
        let ids = people.people.compactMap { person -> String? in
            guard (person.rangedReloadRemaining ?? 0) > 0 else { return nil }
            return person.id
        }
        guard !ids.isEmpty else { return }
        people.beginSnapshotBatch()
        for id in ids {
            people.update(id: id) { person in
                let next = (person.rangedReloadRemaining ?? 0) - dt
                person.rangedReloadRemaining = next > 0 ? next : nil
            }
        }
        people.endSnapshotBatch()
    }

    private func applyCombatDamage(
        soldierDamage: [String: Double],
        kingDamage: [String: Double],
        attackers: [String: String] = [:]
    ) {
        guard !soldierDamage.isEmpty || !kingDamage.isEmpty else { return }
        people.beginSnapshotBatch()
        for (id, damage) in soldierDamage {
            people.update(id: id) { person in
                person.healthPercent = max(0, person.healthPercent - damage)
                if let attackerId = attackers[id] {
                    person.lastAttackerId = attackerId
                }
            }
        }
        people.endSnapshotBatch()
        removeFallenSoldiers()
        for (factionId, damage) in kingDamage {
            guard let remaining = realmSeats.damageKing(factionId: factionId, amount: damage) else { continue }
            if remaining <= 0 {
                killKing(factionId: factionId)
            }
        }
        refreshPeopleCount()
        objectWillChange.send()
    }

    /// Vojnik na 0 zdravlja nestaje s mape i iz oznake.
    func removeFallenSoldiers() {
        let fallen = people.people.filter { $0.role == .soldier && $0.healthPercent <= 0 }.map(\.id)
        guard !fallen.isEmpty else { return }
        let fallenIds = Set(fallen)
        people.beginSnapshotBatch()
        for id in fallen {
            people.remove(id: id)
        }
        people.endSnapshotBatch()
        if markedPeople.contains(where: { fallenIds.contains($0.id) }) {
            markedPeople.removeAll { fallenIds.contains($0.id) }
        }
        if let hover = attackHoverTargetId, fallenIds.contains(hover) {
            attackHoverTargetId = nil
        }
    }

    /// Oznaka frakcije: igrač vidi `markedPeople`, AI lord drži svoju skupinu u `aiMarkedByFaction`.
    func markedPeople(of factionId: String) -> [MarkedPerson] {
        if hasHumanPlayer, factionId == playerSeat?.id {
            return markedPeople
        }
        return aiMarkedByFaction[factionId] ?? []
    }

    /// Označeni vojnici s lukom. Prazno kad nijedan strijelac nije označen.
    func markedBowSoldiers() -> [Person] {
        markedRangedSoldiers().filter { CombatRules.usesBow($0) }
    }

    /// Označeni vojnici koji pucaju ili bacaju koplje.
    func markedRangedSoldiers() -> [Person] {
        markedRangedSoldiers(of: playerSeat?.id)
    }

    func markedRangedSoldiers(of factionId: String?) -> [Person] {
        guard let factionId else { return [] }
        return markedPeople(of: factionId).compactMap { mark in
            guard let person = people.person(id: mark.id),
                  person.role == .soldier,
                  person.healthPercent > 0,
                  CombatRules.usesRangedAttack(person) else { return nil }
            return person
        }
    }

    func selectionHasBowSoldiers() -> Bool {
        selectionHasRangedSoldiers()
    }

    func selectionHasRangedSoldiers() -> Bool {
        !markedRangedSoldiers().isEmpty
    }

    /// Neprijateljski vojnik ili kralj. Saveznik i vlastita vojska nisu cilj.
    func isEnemyAttackTarget(_ id: String) -> Bool {
        guard let player = playerSeat else { return false }
        return isEnemyAttackTarget(id, of: player.id)
    }

    func isEnemyAttackTarget(_ id: String, of factionId: String) -> Bool {
        if id.hasPrefix("king:") {
            let targetFaction = String(id.dropFirst(5))
            guard let seat = seat(of: targetFaction), seat.kingAlive else { return false }
            return targetFaction != factionId && relation(between: factionId, and: targetFaction) == .enemy
        }
        guard let person = people.person(id: id),
              person.role == .soldier,
              person.healthPercent > 0,
              person.isVisible else { return false }
        return person.factionId != factionId
            && relation(between: factionId, and: person.factionId) == .enemy
    }

    /// Pokazivač nad neprijateljem: crveni znak samo dok je barem jedan daljinski vojnik označen.
    func hoverAttackTarget(_ id: String?) {
        if let id, selectionHasRangedSoldiers(), isEnemyAttackTarget(id) {
            if attackHoverTargetId != id {
                attackHoverTargetId = id
            }
            return
        }
        if attackHoverTargetId != nil {
            attackHoverTargetId = nil
        }
    }

    /// Klik na neprijatelja: označeni strijelci, samostrijelci i kopljanici pucaju,
    /// ostali iz grupe idu prema njemu.
    @discardableResult
    func orderMarkedBowAttack(targetId: String) -> Bool {
        guard let player = playerSeat else { return false }
        return orderMarkedBowAttack(targetId: targetId, factionId: player.id)
    }

    @discardableResult
    func orderMarkedBowAttack(targetId: String, factionId: String) -> Bool {
        guard !isMapEditorMode else { return false }
        let ranged = markedRangedSoldiers(of: factionId)
        guard !ranged.isEmpty else { return false }
        guard isEnemyAttackTarget(targetId, of: factionId), let target = combatAttackTarget(targetId) else { return false }

        let rangedIds = Set(ranged.map(\.id))
        let rest = markedPeople(of: factionId).filter { !rangedIds.contains($0.id) }
        var shots: [CombatShot] = []
        var bowHits: [PendingBowHit] = []
        people.beginSnapshotBatch()
        for shooter in ranged {
            let distance = hypot(target.row - shooter.row, target.col - shooter.col)
            let inRange = shooter.layer == target.layer && distance <= CombatRules.range(of: shooter)
            if inRange, !CombatRules.isReloading(shooter) {
                let shot = orderedRangedShot(from: shooter, target: target, distance: distance)
                shots.append(shot.shot)
                bowHits.append(shot.hit)
                people.update(id: shooter.id) { person in
                    person.attackTargetId = nil
                    if person.activity == .soldierMoving {
                        person.activity = .soldierIdle
                        person.targetRow = person.row
                        person.targetCol = person.col
                        person.waypoints = nil
                        person.pathTarget = nil
                    }
                    person.facing = atan2(target.col - person.col, target.row - person.row)
                    if CombatRules.attackKind(of: person) == .crossbow {
                        person.rangedReloadRemaining = CombatRules.crossbowReloadSeconds
                    }
                }
            } else if inRange {
                people.update(id: shooter.id) { person in
                    person.attackTargetId = targetId
                    if person.activity == .soldierMoving {
                        person.activity = .soldierIdle
                        person.targetRow = person.row
                        person.targetCol = person.col
                        person.waypoints = nil
                        person.pathTarget = nil
                    }
                    person.facing = atan2(target.col - person.col, target.row - person.row)
                }
            } else {
                people.update(id: shooter.id) { person in
                    person.attackTargetId = targetId
                    person.activity = .soldierMoving
                    let stand = person.isMounted
                        ? cavalryStandSlot(row: target.row, col: target.col)
                        : (row: target.row, col: target.col)
                    person.targetRow = stand.row
                    person.targetCol = stand.col
                    person.targetLayer = target.layer
                    person.pathTarget = nil
                    person.facing = atan2(target.col - person.col, target.row - person.row)
                }
            }
        }
        people.endSnapshotBatch()
        if !shots.isEmpty {
            publishCombatShots(shots)
            pendingBowHits.append(contentsOf: bowHits)
        }
        if !rest.isEmpty {
            sendArmy(
                rest,
                factionId: factionId,
                row: Int(target.row.rounded()),
                col: Int(target.col.rounded()),
                layer: target.layer
            )
        }
        if hasHumanPlayer, factionId == playerSeat?.id {
            if !isMapEditorMode {
                MatchHistoryStore.shared.noteArmy(
                    from: self,
                    action: "naredio napad iz daljine",
                    row: Int(target.row.rounded()),
                    col: Int(target.col.rounded()),
                    actionId: "action:ranged_attack"
                )
            }
        } else {
            aiMarkedByFaction[factionId] = nil
        }
        objectWillChange.send()
        return true
    }

    /// Daljinski vojnici s naredbom idu prema cilju i pucaju kad uđu u svoj domet.
    func advanceArcherAttackOrders() {
        guard !isMapEditorMode else { return }
        var shots: [CombatShot] = []
        var bowHits: [PendingBowHit] = []
        people.beginSnapshotBatch()
        for shooter in people.people {
            guard CombatRules.usesRangedAttack(shooter), shooter.healthPercent > 0, let targetId = shooter.attackTargetId else { continue }
            guard isEnemyAttackTarget(targetId, of: shooter.factionId), let target = combatAttackTarget(targetId) else {
                people.update(id: shooter.id) { person in
                    person.attackTargetId = nil
                    if person.activity == .soldierMoving {
                        person.activity = .soldierIdle
                        person.targetRow = person.row
                        person.targetCol = person.col
                        person.waypoints = nil
                        person.pathTarget = nil
                    }
                }
                continue
            }
            let distance = hypot(target.row - shooter.row, target.col - shooter.col)
            if shooter.layer == target.layer, distance <= CombatRules.range(of: shooter) {
                if CombatRules.isReloading(shooter) {
                    if shooter.activity == .soldierMoving {
                        people.update(id: shooter.id) { person in
                            person.activity = .soldierIdle
                            person.targetRow = person.row
                            person.targetCol = person.col
                            person.waypoints = nil
                            person.pathTarget = nil
                            person.facing = atan2(target.col - person.col, target.row - person.row)
                        }
                    }
                    continue
                }
                let shot = orderedRangedShot(from: shooter, target: target, distance: distance)
                shots.append(shot.shot)
                bowHits.append(shot.hit)
                people.update(id: shooter.id) { person in
                    person.attackTargetId = nil
                    person.activity = .soldierIdle
                    person.targetRow = person.row
                    person.targetCol = person.col
                    person.waypoints = nil
                    person.pathTarget = nil
                    person.facing = atan2(target.col - person.col, target.row - person.row)
                    if CombatRules.attackKind(of: person) == .crossbow {
                        person.rangedReloadRemaining = CombatRules.crossbowReloadSeconds
                    }
                }
            } else if shooter.activity != .soldierMoving
                        || hypot(shooter.targetRow - target.row, shooter.targetCol - target.col) > 0.2 {
                people.update(id: shooter.id) { person in
                    person.activity = .soldierMoving
                    let stand = person.isMounted
                        ? cavalryStandSlot(row: target.row, col: target.col)
                        : (row: target.row, col: target.col)
                    person.targetRow = stand.row
                    person.targetCol = stand.col
                    person.targetLayer = target.layer
                    person.pathTarget = nil
                }
            }
        }
        people.endSnapshotBatch()
        guard !shots.isEmpty else { return }
        publishCombatShots(shots)
        pendingBowHits.append(contentsOf: bowHits)
        objectWillChange.send()
    }

    /// Zadnji pogoci za pravila, plus red za crtanje. Prazan kasniji potez ne skida još nenacrtane projektile.
    func publishCombatShots(_ shots: [CombatShot]) {
        lastCombatShots = shots
        combatShotEpoch &+= 1
        let flying = shots.filter { $0.projectile != .none }
        guard !flying.isEmpty else { return }
        undrawnCombatShots.append(contentsOf: flying)
        if undrawnCombatShots.count > 4000 {
            undrawnCombatShots.removeFirst(undrawnCombatShots.count - 4000)
        }
    }

    /// Scena uzima projektile tek kad ih može nacrtati.
    func takeUndrawnCombatShots() -> [CombatShot] {
        let shots = undrawnCombatShots
        undrawnCombatShots.removeAll(keepingCapacity: true)
        return shots
    }

    /// Gumb dometa u traci oznake: vidi se kad je označen barem jedan daljinski vojnik.
    func selectionShowsBowRangeButton() -> Bool {
        !markedRangedSoldiers().isEmpty
    }

    /// Označeni živi vojnici. Specijalisti i kralj ne biraju mač ili štit.
    func markedCombatSoldiers() -> [Person] {
        markedCombatSoldiers(of: playerSeat?.id)
    }

    func markedCombatSoldiers(of factionId: String?) -> [Person] {
        guard let factionId else { return [] }
        return markedPeople(of: factionId).compactMap { mark in
            guard let person = people.person(id: mark.id),
                  person.role == .soldier,
                  person.healthPercent > 0 else { return nil }
            return person
        }
    }

    /// Gumb mač/štit: vidi se čim je označen barem jedan vojnik, i kad Domet nije vidljiv.
    func selectionShowsCombatStanceButton() -> Bool {
        !markedCombatSoldiers().isEmpty
    }

    /// Stav označene skupine. Ako nisu svi isti, vraća mač.
    func markedCombatStance() -> CombatStance {
        let soldiers = markedCombatSoldiers()
        guard let first = soldiers.first else { return SoldierCombatBehavior.defaultStance }
        let stance = SoldierCombatBehavior.stance(of: first)
        if soldiers.contains(where: { SoldierCombatBehavior.stance(of: $0) != stance }) {
            return .sword
        }
        return stance
    }

    /// Mač ili štit ostaje na označenim vojnicima i nakon brisanja oznake.
    func setMarkedCombatStance(_ stance: CombatStance) {
        guard let player = playerSeat else { return }
        setMarkedCombatStance(stance, factionId: player.id)
    }

    func setMarkedCombatStance(_ stance: CombatStance, factionId: String) {
        let soldiers = markedCombatSoldiers(of: factionId)
        guard !soldiers.isEmpty else { return }
        let groupId = UUID().uuidString
        people.beginSnapshotBatch()
        for soldier in soldiers {
            people.update(id: soldier.id) { person in
                person.combatStance = stance
                person.combatGroupId = groupId
                if stance == .shield,
                   person.attackTargetId != nil,
                   CombatRules.attackKind(of: person) == .melee {
                    person.attackTargetId = nil
                    if person.activity == .soldierMoving {
                        person.activity = .soldierIdle
                        person.targetRow = person.row
                        person.targetCol = person.col
                        person.waypoints = nil
                        person.pathTarget = nil
                    }
                }
            }
        }
        people.endSnapshotBatch()
        if hasHumanPlayer, factionId == playerSeat?.id, !isMapEditorMode, let first = soldiers.first {
            MatchHistoryStore.shared.noteArmy(
                from: self,
                action: stance == .sword ? "postavio mač" : "postavio štit",
                row: Int(first.row.rounded()),
                col: Int(first.col.rounded()),
                actionId: stance == .sword ? "action:stance:sword" : "action:stance:shield"
            )
        }
        objectWillChange.send()
    }

    func toggleMarkedCombatStance() {
        setMarkedCombatStance(markedCombatStance() == .sword ? .shield : .sword)
    }

    func toggleArcherRangeCircles() {
        guard selectionShowsBowRangeButton() else {
            showsArcherRangeCircles = false
            return
        }
        showsArcherRangeCircles.toggle()
    }

    func hideArcherRangeCirclesIfNeeded() {
        if markedPeople.isEmpty || !selectionShowsBowRangeButton() {
            if showsArcherRangeCircles {
                showsArcherRangeCircles = false
            }
        }
    }

    /// Jedan obrub: najdalji dohvat označenih daljinskih vojnika. Mačevanje nema obrub.
    func selectedRangeCircles() -> [RangeCircle] {
        guard showsArcherRangeCircles, selectionShowsBowRangeButton() else { return [] }
        let soldiers = markedRangedSoldiers()
        guard let first = soldiers.first else { return [] }
        if soldiers.count == 1 {
            return [RangeCircle(
                personId: first.id,
                row: first.row,
                col: first.col,
                range: CombatRules.range(of: first)
            )]
        }
        var rowSum = 0.0
        var colSum = 0.0
        var farthest = first
        var farthestRange = CombatRules.range(of: first)
        for soldier in soldiers {
            rowSum += soldier.row
            colSum += soldier.col
            let range = CombatRules.range(of: soldier)
            if range > farthestRange || (range == farthestRange && soldier.id < farthest.id) {
                farthest = soldier
                farthestRange = range
            }
        }
        let count = Double(soldiers.count)
        let row = rowSum / count
        let col = colSum / count
        var reach = farthestRange
        for soldier in soldiers {
            let distance = hypot(soldier.row - row, soldier.col - col)
            reach = max(reach, distance + CombatRules.range(of: soldier))
        }
        return [RangeCircle(
            personId: farthest.id,
            row: row,
            col: col,
            range: reach
        )]
    }

    private func combatGridKey(row: Double, col: Double, cellSize: Double) -> Int {
        combatGridKey(gridRow: Int(floor(row / cellSize)), gridCol: Int(floor(col / cellSize)))
    }

    private func combatGridKey(gridRow: Int, gridCol: Int) -> Int {
        gridRow &* 100_003 &+ gridCol
    }

    private struct CombatAttackTarget {
        let id: String
        let factionId: String
        let row: Double
        let col: Double
        let layer: MapLayer
        let maxHealth: Double
        let isKing: Bool
    }

    private func combatAttackTarget(_ id: String) -> CombatAttackTarget? {
        if id.hasPrefix("king:") {
            let factionId = String(id.dropFirst(5))
            guard let seat = seat(of: factionId), seat.kingAlive else { return nil }
            return CombatAttackTarget(
                id: id,
                factionId: factionId,
                row: seat.kingRow,
                col: seat.kingCol,
                layer: .surface,
                maxHealth: CombatRules.kingMaxHealth,
                isKing: true
            )
        }
        guard let person = people.person(id: id), person.healthPercent > 0 else { return nil }
        return CombatAttackTarget(
            id: person.id,
            factionId: person.factionId,
            row: person.row,
            col: person.col,
            layer: person.layer,
            maxHealth: CombatRules.maxHealth(of: person),
            isKing: false
        )
    }

    private func orderedRangedShot(
        from shooter: Person,
        target: CombatAttackTarget,
        distance: Double
    ) -> (shot: CombatShot, hit: PendingBowHit) {
        let shot = CombatShot(
            shooterId: shooter.id,
            fromRow: shooter.row,
            fromCol: shooter.col,
            toRow: target.row,
            toCol: target.col,
            projectile: CombatRules.projectile(of: shooter)
        )
        let hit = PendingBowHit(
            shooterId: shooter.id,
            targetPersonId: target.isKing ? nil : target.id,
            kingFactionId: target.isKing ? target.factionId : nil,
            damage: CombatRules.damagePercent(
                attack: CombatRules.attackPower(of: shooter),
                targetMaxHealth: target.maxHealth
            ),
            remaining: CombatRules.bowFlightDuration(distance: distance)
        )
        return (shot, hit)
    }
}
