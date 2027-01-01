//
//  Combat.swift
//  Feudalism
//
//  Borba u potezu partije. Živi vojnici gađaju najbližeg neprijateljskog vojnika ili kralja
//  u dometu. Šteta skida postotak zdravlja; kralj na 0 zove killKing. Saveznici se ne napadaju.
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
    /// Samostrijel: kraće od luka, dalje od bačenog koplja.
    static let crossbowRange: Double = 4.5
    /// Strijelci i konjanici strijelci.
    static let bowRange: Double = 6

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
                projectile: CombatRules.projectile(of: soldier)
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

        let cellSize = max(CombatRules.bowRange, 1)
        var nearby: [Int: [Int]] = [:]
        nearby.reserveCapacity(targets.count)
        for (index, target) in targets.enumerated() {
            nearby[combatGridKey(row: target.row, col: target.col, cellSize: cellSize), default: []].append(index)
        }

        for fighter in fighters.sorted(by: { $0.id < $1.id }) {
            var best: (target: Target, distance: Double)?
            let reach = fighter.range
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
                        guard distance <= fighter.range else { continue }
                        if let current = best {
                            if distance > current.distance { continue }
                            if distance == current.distance, target.id >= current.target.id { continue }
                        }
                        best = (target, distance)
                    }
                }
            }
            guard let hit = best else { continue }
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
            }
        }

        publishCombatShots(shots)
        pendingBowHits.append(contentsOf: bowHits)
        applyCombatDamage(soldierDamage: soldierDamage, kingDamage: kingDamage)
    }

    /// Spusti preostalo vrijeme leta. Kad projektil stigne, cilj gubi zdravlje.
    func advancePendingBowHits(dt: Double) {
        guard dt > 0, !pendingBowHits.isEmpty else { return }
        var soldierDamage: [String: Double] = [:]
        var kingDamage: [String: Double] = [:]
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
            }
        }
        pendingBowHits = stillFlying
        applyCombatDamage(soldierDamage: soldierDamage, kingDamage: kingDamage)
    }

    /// Testovi i trenutni pogodak: svi projektili u letu odmah pogađaju.
    func landPendingBowHits() {
        advancePendingBowHits(dt: 10)
    }

    private func applyCombatDamage(soldierDamage: [String: Double], kingDamage: [String: Double]) {
        guard !soldierDamage.isEmpty || !kingDamage.isEmpty else { return }
        people.beginSnapshotBatch()
        for (id, damage) in soldierDamage {
            people.update(id: id) { person in
                person.healthPercent = max(0, person.healthPercent - damage)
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

    /// Označeni vojnici s lukom. Prazno kad nijedan strijelac nije označen.
    func markedBowSoldiers() -> [Person] {
        markedRangedSoldiers().filter { CombatRules.usesBow($0) }
    }

    /// Označeni vojnici koji pucaju ili bacaju koplje.
    func markedRangedSoldiers() -> [Person] {
        markedPeople.compactMap { mark in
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
        if id.hasPrefix("king:") {
            let factionId = String(id.dropFirst(5))
            guard let seat = seat(of: factionId), seat.kingAlive else { return false }
            return factionId != player.id && relation(between: player.id, and: factionId) == .enemy
        }
        guard let person = people.person(id: id),
              person.role == .soldier,
              person.healthPercent > 0,
              person.isVisible else { return false }
        return person.factionId != player.id
            && relation(between: player.id, and: person.factionId) == .enemy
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
        guard !isMapEditorMode else { return false }
        let ranged = markedRangedSoldiers()
        guard !ranged.isEmpty else { return false }
        guard isEnemyAttackTarget(targetId), let target = combatAttackTarget(targetId) else { return false }

        let rangedIds = Set(ranged.map(\.id))
        let rest = markedPeople.filter { !rangedIds.contains($0.id) }
        var shots: [CombatShot] = []
        var bowHits: [PendingBowHit] = []
        for shooter in ranged {
            let distance = hypot(target.row - shooter.row, target.col - shooter.col)
            let inRange = shooter.layer == target.layer && distance <= CombatRules.range(of: shooter)
            if inRange {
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
                }
            } else {
                people.update(id: shooter.id) { person in
                    person.attackTargetId = targetId
                    person.activity = .soldierMoving
                    person.targetRow = target.row
                    person.targetCol = target.col
                    person.targetLayer = target.layer
                    person.pathTarget = nil
                    person.facing = atan2(target.col - person.col, target.row - person.row)
                }
            }
        }
        if !shots.isEmpty {
            publishCombatShots(shots)
            pendingBowHits.append(contentsOf: bowHits)
        }
        if !rest.isEmpty {
            sendArmy(
                rest,
                factionId: playerSeat?.id,
                row: Int(target.row.rounded()),
                col: Int(target.col.rounded()),
                layer: target.layer
            )
        }
        clearMarkedPeople()
        if !isMapEditorMode {
            LivePartyLog.shared.noteArmy(
                from: self,
                action: "naredio napad iz daljine",
                row: Int(target.row.rounded()),
                col: Int(target.col.rounded())
            )
        }
        objectWillChange.send()
        return true
    }

    /// Daljinski vojnici s naredbom idu prema cilju i pucaju kad uđu u svoj domet.
    func advanceArcherAttackOrders() {
        guard !isMapEditorMode else { return }
        var shots: [CombatShot] = []
        var bowHits: [PendingBowHit] = []
        for shooter in people.people {
            guard CombatRules.usesRangedAttack(shooter), shooter.healthPercent > 0, let targetId = shooter.attackTargetId else { continue }
            guard isEnemyAttackTarget(targetId), let target = combatAttackTarget(targetId) else {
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
                }
            } else if shooter.activity != .soldierMoving
                        || hypot(shooter.targetRow - target.row, shooter.targetCol - target.col) > 0.2 {
                people.update(id: shooter.id) { person in
                    person.activity = .soldierMoving
                    person.targetRow = target.row
                    person.targetCol = target.col
                    person.targetLayer = target.layer
                    person.pathTarget = nil
                }
            }
        }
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

    /// Gumb dometa u traci oznake: vidi se kad je označen barem jedan strijelac s lukom.
    func selectionShowsBowRangeButton() -> Bool {
        !markedBowSoldiers().isEmpty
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
