//
//  PeopleGameState.swift
//  Feudalism
//
//  Osobe u partiji: na početku seljaci stoje oko vatre ispred dvorca. Kuće dovode nove.
//  Radno mjesto uzima seljaka (postaje radnik), Trening ga s oružjem pretvara u vojnika.
//

import Foundation

extension GameState {
    /// Dvorac bez kuća prima toliko ljudi; na početku partije dolaze jedan po jedan.
    static let baseCapacity = 10
    static let peoplePerHouse = 10
    /// Najviše slobodnih seljaka uz vatru; ostali čekaju dok netko ne ode na posao.
    static let maxAtFire = 24
    /// Razmak između seljaka na krugu oko vatre (metri / ćelije).
    static let firePersonSpacing = 0.95
    /// Najmanji krug – da i prvih par ljudi ima mjesta.
    static let fireMinSlots = 8
    /// Jedan novi seljak svakih 10 poteza. 1 potez = 1 s.
    static let immigrationEveryTicks = 10

    var playerSeat: RealmSeat? {
        // Jedna kopija — dvostruki pristup `seats` usred mutacije ruši Array storage.
        let seats = realmSeats.seats
        return seats.first(where: { $0.isPlayerFaction }) ?? seats.first
    }

    /// Živi ljudi frakcije koji su još u dvorcu (bez onih koji odlaze).
    func peopleOf(faction: String) -> [Person] {
        people.people.filter { $0.factionId == faction && $0.healthPercent > 0 && $0.activity != .leaving }
    }

    // MARK: - Mjesta oko vatre i postroj

    func hearthCell(of seat: RealmSeat) -> (row: Double, col: Double) {
        let front = GatheringHearth.frontOffset(footprintMeters: MapScale.meters(ObjectDimensions.castle.cellHeight)) / MapScale.worldUnitsPerMapCell
        return (seat.castleRow - Double(front), seat.castleCol)
    }

    /// Koliko mjesta treba oko vatre: kapacitet, ali ne više od 24 i ne manje od 8.
    func gatheringSlots(of faction: String) -> Int {
        min(Self.maxAtFire, max(Self.fireMinSlots, populationCapacity(of: faction)))
    }

    func gatheringRadius(of faction: String) -> Double {
        let n = gatheringSlots(of: faction)
        let ideal = max(1.45, Double(n) * Self.firePersonSpacing / (2 * .pi))
        // Krug ostaje unutar dvorišta vatre (ne raste u dvorac).
        return min(ideal, GatheringHearth.yardRadius - 0.4)
    }

    /// Smije li seljak stati na ovoj točki oko vatre: unutar dvorišta, ne na vatri, ne na objektu/dvorcu.
    func isValidFireStand(row: Double, col: Double, seat: RealmSeat) -> Bool {
        let hearth = hearthCell(of: seat)
        let dist = hypot(row - hearth.row, col - hearth.col)
        guard dist >= GatheringHearth.fireClearRadius, dist <= GatheringHearth.yardRadius else { return false }
        let r = Int(row.rounded())
        let c = Int(col.rounded())
        if seat.castleContains(row: r, col: c) { return false }
        if realmSeats.seats.contains(where: { $0.id != seat.id && $0.castleContains(row: r, col: c) }) { return false }
        return isGatherCellFree(row: r, col: c)
    }

    /// Točke na krugu / prstenovima unutar dvorišta, samo na slobodnom tlu.
    private func fireStandPositions(seat: RealmSeat, count: Int) -> [(row: Double, col: Double)] {
        guard count > 0 else { return [] }
        let hearth = hearthCell(of: seat)
        let perRing = max(gatheringSlots(of: seat.id), count)
        let base = gatheringRadius(of: seat.id)
        var result: [(row: Double, col: Double)] = []
        var used = Set<MapCoordinate>()
        var ring = 0
        while result.count < count, ring < 5 {
            let radius = min(base + Double(ring) * 0.7, GatheringHearth.yardRadius - 0.2)
            guard radius >= GatheringHearth.fireClearRadius else {
                ring += 1
                continue
            }
            let slotsOnRing = perRing + ring * 3
            for index in 0..<slotsOnRing {
                guard result.count < count else { break }
                let angle = (Double(index) + (ring % 2 == 0 ? 0 : 0.5)) / Double(slotsOnRing) * 2 * .pi
                let row = hearth.row + sin(angle) * radius
                let col = hearth.col + cos(angle) * radius
                let cell = MapCoordinate(row: Int(row.rounded()), col: Int(col.rounded()))
                guard !used.contains(cell), isValidFireStand(row: row, col: col, seat: seat) else { continue }
                used.insert(cell)
                result.append((row, col))
            }
            ring += 1
        }
        // Fallback: otvorena strana od dvorca (−row), unutar dvorišta.
        let openRadius = min(max(base, GatheringHearth.fireClearRadius + 0.25), GatheringHearth.yardRadius - 0.25)
        var attempt = 0
        while result.count < count, attempt < count * 3 {
            let spread = Double(attempt) * 0.45 - Double(count) * 0.2
            let row = hearth.row - openRadius
            let col = hearth.col + spread
            let cell = MapCoordinate(row: Int(row.rounded()), col: Int(col.rounded()))
            attempt += 1
            if !used.contains(cell), isValidFireStand(row: row, col: col, seat: seat) {
                used.insert(cell)
                result.append((row, col))
            }
        }
        while result.count < count {
            let spread = Double(result.count) * 0.4 - Double(count) * 0.2
            result.append((hearth.row - openRadius, hearth.col + spread))
        }
        return result
    }

    private func fireSlotPosition(seat: RealmSeat, slot: Int) -> (row: Double, col: Double) {
        let positions = fireStandPositions(seat: seat, count: slot + 1)
        return positions[min(slot, positions.count - 1)]
    }

    /// Kad se kapacitet promijeni, seljaci se rasporede na novi krug (samo u dvorištu vatre).
    func refreshFireCircle(of seat: RealmSeat) {
        let peasants = peopleOf(faction: seat.id).filter { person in
            guard person.role == .peasant else { return false }
            switch person.activity {
            case .atFire, .returningToFire: return true
            default: return false
            }
        }
        let positions = fireStandPositions(seat: seat, count: max(1, peasants.count))
        for (index, person) in peasants.enumerated() {
            let pos = positions[min(index, positions.count - 1)]
            let here = hypot(person.row - pos.row, person.col - pos.col)
            let aim = hypot(person.targetRow - pos.row, person.targetCol - pos.col)
            if person.slot != index || here > 0.2 || aim > 0.2 {
                people.update(id: person.id) {
                    $0.slot = index
                    $0.targetRow = pos.row
                    $0.targetCol = pos.col
                    if $0.activity == .atFire {
                        $0.row = pos.row
                        $0.col = pos.col
                        $0.facing = facingHearth($0, seat: seat)
                    }
                }
            }
        }
    }

    /// Vojnici stoje u postroju sa strane dvorca suprotne od vatre.
    private func rallySlotPosition(seat: RealmSeat, slot: Int) -> (row: Double, col: Double) {
        let front = seat.castleRow - hearthCell(of: seat).row
        return (seat.castleRow + front + 1 + Double(slot / 6), seat.castleCol - 2.5 + Double(slot % 6))
    }

    private func freeSlot(faction: String, soldiers: Bool) -> Int {
        let used = Set(peopleOf(faction: faction).filter { soldiers ? $0.role == .soldier : $0.role == .peasant }.map(\.slot))
        return (0...).first { !used.contains($0) } ?? 0
    }

    private func facingHearth(_ person: Person, seat: RealmSeat) -> Double {
        let hearth = hearthCell(of: seat)
        return atan2(hearth.col - person.col, hearth.row - person.row)
    }

    // MARK: - Stvaranje

    /// Na početku partije nema ljudi; prsten iznad vatre dovodi ih do kapaciteta. Zalihe su iste za sve.
    func spawnStartingPeople() {
        people.reset()
        oxen.reset()
        seedFactionStocks()
        resetHappinessForNewMatch()
        resetRelations()
        populationProgress = [:]
        populationRing.reset()
        presentOpeningPopulationRing()
        bindMatchRuntimes()
        if showsGraphics, !isGamePaused {
            people.startTimer()
            oxen.startTimer()
        }
        refreshPeopleCount()
    }

    /// Poveži hod i volove s mapom. Mora se zvati i nakon učitavanja partije.
    func bindMatchRuntimes() {
        people.onArrive = { [weak self] person in self?.personArrived(person) }
        people.onAdvance = { [weak self] dt in
            self?.advanceCrossbowReload(dt: dt)
            self?.advanceArcherAttackOrders()
            self?.advancePendingBowHits(dt: dt)
            self?.publishMatchRenderFrame()
        }
        publishMatchRenderFrame()
        pathFinder.extraBlocks = { [weak self] layer, row, col in
            guard layer == .surface else { return false }
            return self?.realmSeats.surfaceCastleContains(row: row, col: col) ?? false
        }
        people.adjustMoveTarget = { [weak self] person in
            guard let self, person.isMounted, person.targetLayer == .surface else { return nil }
            let row = Int(person.targetRow.rounded())
            let col = Int(person.targetCol.rounded())
            guard self.realmSeats.surfaceCastleContains(row: row, col: col) else { return nil }
            let stand = self.cavalryStandSlot(row: person.targetRow, col: person.targetCol)
            return PathPoint(row: stand.row, col: stand.col, layer: .surface)
        }
        people.findPath = { [weak self] person, from, to in
            guard let self else { return [to] }
            if let job = person.activity.jobPlacementId,
               let haul = self.buildingStates[job]?.haulGood,
               let storeId = self.buildingStates[job]?.dropOffId,
               let routed = self.warehousePath(workplaceId: job, storeId: storeId, good: haul, from: from, to: to) {
                return routed
            }
            let role = person.role
            let mounted = person.isMounted
            // Jednom po putu: logika, dvorci i stanja zgrada. A* ih pita na svakoj ćeliji.
            let logic = self.mapLogic
            let seats = self.realmSeats.seats
            let buildings = self.buildingStates
            let map = self.gameMap
            let needsCastleWalk = logic.surface.placements.contains {
                !$0.isDestroyed && CastleWalk.isCastleWalkCell(objectId: $0.objectId)
            }
            let previousBlocks = self.pathFinder.extraBlocks
            self.pathFinder.extraBlocks = { layer, row, col in
                guard layer == .surface else { return false }
                // Krov je hodajući za sve osim konjanika. Konjanik ne ulazi u tlocrt.
                guard mounted else { return false }
                return seats.contains { $0.castleContains(row: row, col: col) }
            }
            if needsCastleWalk {
                self.pathFinder.castleWalkCost = { layer, row, col in
                    CastleWalk.pathCost(
                        logic: logic,
                        buildingStates: buildings,
                        role: role,
                        layer: layer,
                        row: row,
                        col: col
                    )
                }
            } else {
                self.pathFinder.castleWalkCost = nil
            }
            self.pathFinder.castleWalkCanStep = { layer, fr, fc, tr, tc in
                CastleWalk.canStep(
                    logic: logic,
                    gameMap: map,
                    buildingStates: buildings,
                    role: role,
                    layer: layer,
                    fromRow: fr,
                    fromCol: fc,
                    toRow: tr,
                    toCol: tc,
                    mounted: mounted,
                    seats: seats
                )
            }
            defer {
                self.pathFinder.extraBlocks = previousBlocks
                self.pathFinder.castleWalkCost = nil
                self.pathFinder.castleWalkCanStep = nil
            }
            return self.pathFinder.path(
                in: logic,
                from: from,
                to: to,
                useUnderground: CandleRules.hasCandles(self, person.factionId)
            )
        }
        syncPeoplePathVersion()
        oxen.routeOf = { [weak self] depotId in self?.transportLines[depotId]?.corners ?? [] }
        oxen.onUnload = { [weak self] cart in
            guard let self, let faction = self.locatePlacement(id: cart.depotId).flatMap({ self.owner(of: $0.placement) }) else { return true }
            var leftover: [Good: Int] = [:]
            for (good, amount) in cart.cargo {
                if let kind = StorageKind.of(good) {
                    let free = self.storageCapacity(kind, of: faction) - self.storageStored(kind, of: faction)
                    let take = min(amount, max(0, free))
                    if take > 0 { self.addGood(good, take, to: faction) }
                    if amount > take { leftover[good] = amount - take }
                } else {
                    self.addGood(good, amount, to: faction)
                }
            }
            cart.cargo = leftover
            return leftover.isEmpty
        }
    }

    /// Novi seljak dolazi izdaleka i staje uz vatru.
    func immigrate(seat: RealmSeat) {
        let slot = freeSlot(faction: seat.id, soldiers: false)
        let pos = fireSlotPosition(seat: seat, slot: slot)
        let outward = atan2(pos.row - hearthCell(of: seat).row, pos.col - hearthCell(of: seat).col)
        let startRow = min(max(1, pos.row + sin(outward) * 2), Double(gameMap.rows - 2))
        let startCol = min(max(1, pos.col + cos(outward) * 2), Double(gameMap.cols - 2))
        people.add(Person(id: UUID().uuidString, factionId: seat.id, colorHex: seat.colorHex, role: .peasant, activity: .returningToFire,
                          row: startRow, col: startCol, targetRow: pos.row, targetCol: pos.col, slot: slot))
        refreshPeopleCount()
    }

    /// Koliko ljudi jedna kuća dodaje. Broj piše u bilježnici AI lordova.
    var peopleAddedPerHouse: Int {
        let written = AILordProfileStore.shared.notebook.peoplePerHouse
        return written > 0 ? written : Self.peoplePerHouse
    }

    /// Koliko ljudi frakcija može imati: dvorac + zapis iz bilježnice po kući.
    func populationCapacity(of faction: String) -> Int {
        Self.baseCapacity + liveCount(House.objectId, of: faction) * peopleAddedPerHouse
    }

    func peasantsAtFire(of faction: String) -> Int {
        peopleOf(faction: faction).filter { $0.role == .peasant }.count
    }

    var populationCapacity: Int {
        playerSeat.map { populationCapacity(of: $0.id) } ?? Self.baseCapacity
    }

    // MARK: - Posao

    private func personArrived(_ person: Person) {
        switch person.activity {
        case .working(let placementId):
            buildingStates[placementId]?.worker = .inside
        case .delivering(let fromId, let toId):
            depositDelivery(from: fromId, to: toId, personId: person.id)
        case .fetching(let fromId, let storeId):
            finishFetch(from: fromId, storeId: storeId, personId: person.id)
        case .returningToWork(let placementId):
            people.update(id: person.id) { $0.activity = .working(placementId: placementId) }
            buildingStates[placementId]?.worker = .inside
        case .workingField(let placementId, _):
            buildingStates[placementId]?.worker = .walking(ticksLeft: 1)
        case .atFire:
            guard let seat = realmSeats.seats.first(where: { $0.id == person.factionId }) else { return }
            people.update(id: person.id) { $0.facing = facingHearth($0, seat: seat) }
        case .leaving:
            people.remove(id: person.id)
            refreshPeopleCount()
        default:
            break
        }
    }

    /// Ulaz u građevinu: rub tlocrta najbliži vatri.
    func entrance(of placement: Placement, from hearth: (row: Double, col: Double)) -> (row: Double, col: Double) {
        let row = min(max(hearth.row, Double(placement.row) - 1), Double(placement.row + placement.height))
        let col = min(max(hearth.col, Double(placement.col) - 0.5), Double(placement.col + placement.width) - 0.5)
        return (row, col)
    }

    /// Slobodni inženjeri frakcije (kod vatre / vraćaju se) — jedini smiju upravljati spravama na kuli.
    func idleEngineers(of faction: String) -> [Person] {
        peopleOf(faction: faction).filter {
            $0.role == .specialist
                && $0.specialistType == .engineer
                && ($0.activity == .atFire || $0.activity == .returningToFire)
        }
    }

    /// Pošalji do `count` slobodnih inženjera na kulu (ostaju specijalisti, ne radnici).
    @discardableResult
    func assignEngineersToTowerWeapon(placement: Placement, weapon _: TowerWeapon, count: Int) -> [Person] {
        guard count > 0, let faction = owner(of: placement), let seat = seat(of: faction) else { return [] }
        let target = entrance(of: placement, from: hearthCell(of: seat))
        let destLayer = locatePlacement(id: placement.id)?.layer ?? .surface
        var assigned: [Person] = []
        var idle = idleEngineers(of: faction)
            .sorted { hypot($0.row - target.row, $0.col - target.col) < hypot($1.row - target.row, $1.col - target.col) }
        for _ in 0..<count {
            guard let eng = idle.first else { break }
            idle.removeFirst()
            people.update(id: eng.id) {
                $0.activity = .walkingToWork(placementId: placement.id)
                $0.targetRow = target.row
                $0.targetCol = target.col
                $0.targetLayer = destLayer
            }
            if let updated = people.person(id: eng.id) {
                assigned.append(updated)
            }
        }
        return assigned
    }

    /// Inženjer napušta spravu i vraća se vatri (ostaje specijalist).
    func sendEngineerBackToFire(personId: String) {
        guard let person = people.person(id: personId),
              person.role == .specialist,
              person.specialistType == .engineer,
              let seat = realmSeats.seats.first(where: { $0.id == person.factionId }) else { return }
        let slot = person.slot >= 0 ? person.slot : freeSlot(faction: seat.id, soldiers: false)
        let pos = fireSlotPosition(seat: seat, slot: slot)
        people.update(id: personId) {
            $0.slot = slot
            $0.activity = .returningToFire
            $0.targetRow = pos.row
            $0.targetCol = pos.col
            $0.targetLayer = .surface
        }
    }

    /// Najbliži slobodni seljak vlasnika dobiva posao. Od tog trenutka je radnik i ne može se označiti.
    func assignWorker(to placement: Placement) -> Person? {
        guard let faction = owner(of: placement), let seat = seat(of: faction) else { return nil }
        let target = entrance(of: placement, from: hearthCell(of: seat))
        let idle = peopleOf(faction: seat.id).filter { $0.role == .peasant }
        guard let person = idle.min(by: { hypot($0.row - target.row, $0.col - target.col) < hypot($1.row - target.row, $1.col - target.col) }) else { return nil }
        let destLayer = locatePlacement(id: placement.id)?.layer ?? .surface
        people.update(id: person.id) {
            $0.role = .worker
            $0.activity = .walkingToWork(placementId: placement.id)
            $0.targetRow = target.row
            $0.targetCol = target.col
            $0.targetLayer = destLayer
        }
        return people.person(id: person.id)
    }

    /// Radnik napušta posao i vraća se vatri kao seljak.
    func releaseWorker(of placementId: String) {
        for person in people.people where person.activity.jobPlacementId == placementId {
            guard let seat = realmSeats.seats.first(where: { $0.id == person.factionId }) else { continue }
            let slot = freeSlot(faction: seat.id, soldiers: false)
            let pos = fireSlotPosition(seat: seat, slot: slot)
            people.update(id: person.id) {
                $0.role = .peasant
                $0.slot = slot
                $0.activity = .returningToFire
                $0.targetRow = pos.row
                $0.targetCol = pos.col
                $0.targetLayer = .surface
            }
        }
    }

    func worker(of placementId: String) -> Person? {
        workers(of: placementId).first
    }

    /// Svi radnici dodijeljeni toj građevini.
    func workers(of placementId: String) -> [Person] {
        people.people.filter { $0.activity.jobPlacementId == placementId }
    }

    /// Radnik koji je unutra (za dostavu / dohvat).
    func workerInside(of placementId: String) -> Person? {
        workersInside(of: placementId).first
    }

    func workersInside(of placementId: String) -> [Person] {
        workers(of: placementId).filter {
            if case .working = $0.activity { return true }
            return false
        }
    }

    /// Kurir za dohvat/dostavu — ostavlja barem `keepInside` proizvođača u zgradi.
    func pickCourier(of placementId: String, keepInside: Int) -> Person? {
        let inside = workersInside(of: placementId)
        guard inside.count > keepInside else { return nil }
        return inside.last
    }

    /// Koliko radnika treba ova građevina (bilježnica building_workers.json).
    func workersRequired(for objectId: String) -> Int {
        BuildingWorkersNotebook.required(for: objectId)
    }

    /// Koliko mora biti unutra da ciklus proizvodi (kurir ne broji).
    func producersRequired(for objectId: String) -> Int {
        BuildingWorkersNotebook.producersRequired(for: objectId)
    }

    /// Potezi do dolaska radnika.
    func ticksUntilArrival(_ person: Person) -> Int {
        max(1, Int((hypot(person.targetRow - person.row, person.targetCol - person.col) / PeopleRuntime.speedCellsPerSecond).rounded(.up)))
    }

    // MARK: - Vojska

    func hasTrainingGround(of faction: String) -> Bool {
        liveCount(Training.objectId, of: faction) > 0
    }

    var hasTrainingGround: Bool {
        playerSeat.map { hasTrainingGround(of: $0.id) } ?? false
    }

    /// Trening frakcije najbliži njezinoj vatri.
    func trainingGround(of faction: String) -> Placement? {
        guard let seat = seat(of: faction) else { return nil }
        let hearth = hearthCell(of: seat)
        return mapLogic.allPlacements
            .map(\.placement)
            .filter { $0.objectId == Training.objectId && !$0.isDestroyed && owner(of: $0) == faction }
            .min { hypot(Double($0.row) - hearth.row, Double($0.col) - hearth.col) < hypot(Double($1.row) - hearth.row, Double($1.col) - hearth.col) }
    }

    func freePeasants(of faction: String) -> Int {
        peopleOf(faction: faction).filter { $0.role == .peasant }.count
    }

    func soldierCount(of faction: String) -> Int {
        peopleOf(faction: faction).filter { $0.role == .soldier }.count
    }

    /// Što fali za obuku; nil = može se obučiti.
    func trainingProblem(_ type: SoldierType, faction: String) -> String? {
        if trainingGround(of: faction) == nil { return "Treba Trening." }
        if soldierCount(of: faction) >= GameLimits.maxSoldiers {
            return "Najviše \(GameLimits.maxSoldiers) vojnika."
        }
        let price = PriceList.soldierPrice(type)
        if let lack = missing(for: price, faction: faction) { return "Nedostaje \(lack)." }
        if freePeasants(of: faction) == 0 { return "Nema slobodnog seljaka." }
        return nil
    }

    /// Slobodni seljak + oprema iz oružarnice + zlato → vojnik. Pojavi se ispred Treninga
    /// i ode u postroj. Bez frakcije trenira igrač. Vraća poruku zašto ne, ili nil kad uspije.
    @discardableResult
    func trainSoldier(_ type: SoldierType, faction: String? = nil) -> String? {
        guard let seat = faction.flatMap({ seat(of: $0) }) ?? playerSeat else { return "Nema dvorca." }
        if let problem = trainingProblem(type, faction: seat.id) { return problem }
        guard let ground = trainingGround(of: seat.id),
              let peasant = peopleOf(faction: seat.id).first(where: { $0.role == .peasant && $0.activity == .atFire })
                ?? peopleOf(faction: seat.id).first(where: { $0.role == .peasant }) else {
            return "Nema slobodnog seljaka."
        }
        pay(PriceList.soldierPrice(type), faction: seat.id)
        let slot = freeSlot(faction: seat.id, soldiers: true)
        let pos = rallySlotPosition(seat: seat, slot: slot)
        let exitRow = Double(ground.row + ground.height) + 0.5
        let exitCol = Double(ground.col) + Double(ground.width) / 2 - 0.5 + Double(slot % 3) - 1
        people.update(id: peasant.id) {
            $0.role = .soldier
            $0.soldierType = type
            $0.weapon = type.mainWeapon
            $0.healthPercent = 100
            $0.row = exitRow
            $0.col = exitCol
            $0.slot = slot
            $0.activity = .soldierMoving
            $0.targetRow = pos.row
            $0.targetCol = pos.col
            $0.targetLayer = .surface
        }
        return nil
    }

    /// Rudari / Inženjering najbliži vatri frakcije.
    func specialistBuilding(_ type: SpecialistType, of faction: String) -> Placement? {
        guard let seat = seat(of: faction) else { return nil }
        let hearth = hearthCell(of: seat)
        return mapLogic.allPlacements
            .map(\.placement)
            .filter { $0.objectId == type.buildingObjectId && !$0.isDestroyed && owner(of: $0) == faction }
            .min { hypot(Double($0.row) - hearth.row, Double($0.col) - hearth.col) < hypot(Double($1.row) - hearth.row, Double($1.col) - hearth.col) }
    }

    /// Što fali za obuku specijalista; nil = može se obučiti.
    func specialistTrainingProblem(_ type: SpecialistType, faction: String) -> String? {
        if specialistBuilding(type, of: faction) == nil {
            return type.missingBuildingMessage
        }
        let price = PriceList.specialistPrice(type)
        if let lack = missing(for: price, faction: faction) { return "Nedostaje \(lack)." }
        if freePeasants(of: faction) == 0 { return "Nema slobodnog seljaka." }
        return nil
    }

    /// Slobodni seljak + zlato → rudar / inženjer. Pojavi se ispred građevine i vrati se vatri.
    @discardableResult
    func trainSpecialist(_ type: SpecialistType, faction: String? = nil) -> String? {
        guard let seat = faction.flatMap({ seat(of: $0) }) ?? playerSeat else { return "Nema dvorca." }
        if let problem = specialistTrainingProblem(type, faction: seat.id) { return problem }
        guard let ground = specialistBuilding(type, of: seat.id),
              let peasant = peopleOf(faction: seat.id).first(where: { $0.role == .peasant && $0.activity == .atFire })
                ?? peopleOf(faction: seat.id).first(where: { $0.role == .peasant }) else {
            return "Nema slobodnog seljaka."
        }
        pay(PriceList.specialistPrice(type), faction: seat.id)
        let slot = freeSlot(faction: seat.id, soldiers: false)
        let hearth = hearthCell(of: seat)
        let exitRow = Double(ground.row + ground.height) + 0.5
        let exitCol = Double(ground.col) + Double(ground.width) / 2 - 0.5
        people.update(id: peasant.id) {
            $0.role = .specialist
            $0.specialistType = type
            $0.soldierType = nil
            $0.weapon = nil
            $0.healthPercent = 100
            $0.row = exitRow
            $0.col = exitCol
            $0.slot = slot
            $0.activity = .returningToFire
            $0.targetRow = hearth.row
            $0.targetCol = hearth.col
            $0.targetLayer = .surface
        }
        return nil
    }

    /// Označeni vojnici unutar kvadrata. Seljak kod vatre i radnik se ne hvataju.
    func soldiers(inside mark: GroundMark) -> [MarkedPerson] {
        people(inside: mark, factionId: playerSeat?.id)
    }

    /// Ljudi (vojska / specijalisti / kralj) frakcije unutar oznake.
    func people(inside mark: GroundMark, factionId: String?) -> [MarkedPerson] {
        guard let factionId else { return [] }
        let minRow = Double(min(mark.originRow, mark.farRow)) - 0.5
        let maxRow = Double(max(mark.originRow, mark.farRow)) + 0.5
        let minCol = Double(min(mark.originCol, mark.farCol)) - 0.5
        let maxCol = Double(max(mark.originCol, mark.farCol)) + 0.5
        var marked: [MarkedPerson] = []
        if let seat = seat(of: factionId), seat.kingAlive, king(inside: mark, seat: seat) {
            marked.append(MarkedPerson(id: MarkedPerson.kingId(seat.id), name: "Kralj", colorHex: seat.colorHex))
        }
        let viewLayer: MapLayer = isUndergroundView ? .underground : .surface
        for p in people.people where p.canBeMarked && p.factionId == factionId && p.layer == viewLayer
            && p.row >= minRow && p.row <= maxRow && p.col >= minCol && p.col <= maxCol {
            marked.append(MarkedPerson(id: p.id, name: p.displayName, colorHex: p.colorHex))
        }
        return marked
    }

    // MARK: - Potez

    /// Klik na vojnika / specijalista / kralja: označi samo tu jedinicu.
    func markClickedPerson(id: String) {
        guard let seat = playerSeat else { return }
        if id == MarkedPerson.kingId(seat.id), seat.kingAlive {
            markedPeople = [MarkedPerson(id: id, name: "Kralj", colorHex: seat.colorHex)]
            return
        }
        guard let person = people.person(id: id),
              person.canBeMarked,
              person.factionId == seat.id,
              person.isVisible else { return }
        markedPeople = [MarkedPerson(id: person.id, name: person.displayName, colorHex: person.colorHex)]
    }

    /// Donja traka: kralj ostaje sam, vojnici i specijalisti po vrsti.
    func markedSelectionGroups() -> [MarkedSelectionGroup] {
        var kings: [MarkedPerson] = []
        var soldiers: [SoldierType: [MarkedPerson]] = [:]
        var specialists: [String: [MarkedPerson]] = [:]
        var other: [String: [MarkedPerson]] = [:]
        for mark in markedPeople {
            if mark.isKing {
                kings.append(mark)
                continue
            }
            guard let person = people.person(id: mark.id) else { continue }
            if person.role == .soldier {
                let type = person.resolvedSoldierType ?? .swordsman
                soldiers[type, default: []].append(mark)
            } else if person.role == .specialist {
                let key = person.specialistType?.rawValue ?? "specialist"
                specialists[key, default: []].append(mark)
            } else {
                other[mark.name, default: []].append(mark)
            }
        }
        var groups: [MarkedSelectionGroup] = []
        for king in kings {
            groups.append(MarkedSelectionGroup(
                id: king.id,
                name: king.name,
                colorHex: king.colorHex,
                memberIds: [king.id],
                isKing: true
            ))
        }
        for type in SoldierType.allCases {
            guard let members = soldiers[type], let first = members.first else { continue }
            groups.append(MarkedSelectionGroup(
                id: "soldier:\(type.rawValue)",
                name: type.displayName,
                colorHex: first.colorHex,
                memberIds: members.map(\.id),
                isKing: false,
                soldierType: type
            ))
        }
        for type in SpecialistType.allCases {
            guard let members = specialists[type.rawValue], let first = members.first else { continue }
            groups.append(MarkedSelectionGroup(
                id: "specialist:\(type.rawValue)",
                name: type.displayName,
                colorHex: first.colorHex,
                memberIds: members.map(\.id),
                isKing: false,
                specialistType: type
            ))
        }
        if let members = specialists["specialist"], let first = members.first {
            groups.append(MarkedSelectionGroup(
                id: "specialist:unknown",
                name: first.name,
                colorHex: first.colorHex,
                memberIds: members.map(\.id),
                isKing: false
            ))
        }
        for (name, members) in other.sorted(by: { $0.key < $1.key }) {
            guard let first = members.first else { continue }
            groups.append(MarkedSelectionGroup(
                id: "other:\(name)",
                name: name,
                colorHex: first.colorHex,
                memberIds: members.map(\.id),
                isKing: false
            ))
        }
        return groups
    }

    /// Klik na vrstu u traci: ostavi samo tu vrstu iz trenutne grupe.
    func selectOnlyMarkedGroup(_ group: MarkedSelectionGroup) {
        let keep = Set(group.memberIds)
        markedPeople = markedPeople.filter { keep.contains($0.id) }
    }

    /// Označeni (kralj / vojska / specijalisti) idu na cilj i stanu oko tog polja.
    /// Oznaka ostaje, pa se ista skupina može poslati ponovno.
    func sendMarkedSoldiers(row: Int, col: Int, layer: MapLayer? = nil) {
        let sendStarted = CFAbsoluteTimeGetCurrent()
        let group = markedPeople.filter { mark in
            mark.isKing || people.person(id: mark.id)?.canBeMarked == true
        }
        if group.count != markedPeople.count {
            markedPeople = group
        }
        let count = group.count
        let soldiers = group.filter { !$0.isKing }.count
        sendArmy(group, factionId: playerSeat?.id, row: row, col: col, layer: layer)
        let sendMs = (CFAbsoluteTimeGetCurrent() - sendStarted) * 1000
        QuickMatchStartLog.note(
            String(format: "move order send, soldiers=%d, marked=%d, click to send %.1f ms", soldiers, count, sendMs)
        )
        if !isMapEditorMode, count > 0 {
            MatchHistoryStore.shared.noteArmy(
                from: self,
                action: "poslao \(count) jedinica",
                row: row,
                col: col,
                actionId: "action:send_army"
            )
        }
    }

    /// Makni oznaku (zatvori traku označenih).
    func clearMarkedPeople() {
        markedPeople = []
        groundMark = nil
        attackHoverTargetId = nil
        showsArcherRangeCircles = false
    }

    /// X i desni klik bez vučenja: skini oznaku i ciljnu točku. Slanje i napad ovo ne zovu.
    func dismissArmySelection() {
        clearMarkedPeople()
        moveOrderMarker = nil
    }

    /// Početak ili prekid nacrta. Ako je u međuvremenu stigla nova oznaka, stari token je ne briše.
    func discardMarkDraft(ifEpoch token: Int) {
        guard token == markedPeopleEpoch else { return }
        if groundMark != nil { groundMark = nil }
        if !markedPeople.isEmpty { markedPeople = [] }
        if moveOrderMarker != nil { moveOrderMarker = nil }
    }

    /// Pošalji danu skupinu jedinica frakcije na (row, col).
    func sendArmy(
        _ marked: [MarkedPerson],
        factionId: String?,
        row: Int,
        col: Int,
        layer: MapLayer? = nil
    ) {
        let destLayer = layer ?? {
            if isUndergroundView { return .underground }
            if undergroundEntrance(row: row, col: col) != nil { return .underground }
            return .surface
        }()

        enum Mover {
            case king(String)
            case person(String)
        }
        var movers: [Mover] = []
        for person in marked {
            if person.isKing {
                movers.append(.king(factionId ?? playerSeat?.id ?? ""))
            } else if people.person(id: person.id)?.canBeMarked == true {
                movers.append(.person(person.id))
            }
        }
        guard !movers.isEmpty else { return }

        if destLayer == .underground, let faction = factionId ?? playerSeat?.id, !CandleRules.hasCandles(self, faction) {
            placementError = "Hodnici rade samo sa svijećom (košnica → vosak → svijeća)."
        }

        if factionId == nil || factionId == playerSeat?.id {
            moveOrderMarker = MoveOrderMarker(row: row, col: col, layer: destLayer)
        }

        let slots = gatherFormationSlots(count: movers.count, centerRow: row, centerCol: col)
        var recordedSlots: [MoveDestinationSlot] = []
        recordedSlots.reserveCapacity(movers.count)
        var usedSlots = Set<MapCoordinate>()
        // Jedan snapshot za cijelu skupinu. Objava po vojniku na 240 ljudi drži glavnu nit.
        let snapshotStarted = CFAbsoluteTimeGetCurrent()
        people.beginSnapshotBatch()
        for (index, mover) in movers.enumerated() {
            let slot = slots[min(index, slots.count - 1)]
            switch mover {
            case .king(let fid):
                let resolvedId = fid.isEmpty ? (playerSeat?.id ?? "") : fid
                let targetRow = Int(slot.row.rounded())
                let targetCol = Int(slot.col.rounded())
                if resolvedId.isEmpty || resolvedId == playerSeat?.id {
                    movePlayerKing(toRow: targetRow, col: targetCol)
                } else {
                    moveKing(factionId: resolvedId, toRow: targetRow, col: targetCol)
                }
                let kingSeat = realmSeats.seats.first { $0.id == resolvedId }
                recordedSlots.append(MoveDestinationSlot(
                    personId: MarkedPerson.kingId(resolvedId),
                    row: Double(kingSeat?.destinationRow ?? targetRow),
                    col: Double(kingSeat?.destinationCol ?? targetCol),
                    layer: destLayer
                ))
            case .person(let id):
                var stand = slot
                if people.person(id: id)?.isMounted == true {
                    stand = cavalryStandSlot(row: slot.row, col: slot.col, used: usedSlots)
                }
                usedSlots.insert(MapCoordinate(row: Int(stand.row.rounded()), col: Int(stand.col.rounded())))
                people.update(id: id) {
                    $0.activity = .soldierMoving
                    $0.targetRow = stand.row
                    $0.targetCol = stand.col
                    $0.targetLayer = destLayer
                    $0.pathTarget = nil
                    $0.attackTargetId = nil
                }
                recordedSlots.append(MoveDestinationSlot(
                    personId: id,
                    row: stand.row,
                    col: stand.col,
                    layer: destLayer
                ))
            }
        }
        people.endSnapshotBatch()
        if factionId == nil || factionId == playerSeat?.id {
            lastMoveDestinationSlots = recordedSlots
        }
        if factionId == nil || factionId == playerSeat?.id {
            let snapshotMs = (CFAbsoluteTimeGetCurrent() - snapshotStarted) * 1000
            QuickMatchStartLog.note(
                String(format: "move order snapshot, movers=%d, %.1f ms", movers.count, snapshotMs)
            )
        }
    }

    /// Makni ciljnu točku kad nitko više ne ide prema njoj.
    func clearMoveOrderMarkerIfSettled() {
        lastMoveDestinationSlots.removeAll { !destinationSlotStillPending($0) }
        guard moveOrderMarker != nil else { return }
        var someoneMoving = false
        if let seat = playerSeat {
            someoneMoving = abs(seat.kingRow - Double(seat.destinationRow)) > 0.15
                || abs(seat.kingCol - Double(seat.destinationCol)) > 0.15
        }
        if !someoneMoving {
            someoneMoving = people.people.contains {
                if case .soldierMoving = $0.activity { return true }
                return false
            }
        }
        if !someoneMoving {
            moveOrderMarker = nil
        }
    }

    /// Stajališta koja scena treba pokazati: nakon slanja sva preostala, a kad su vojnici opet označeni samo njihova.
    func visibleMoveDestinationSlots() -> [MoveDestinationSlot] {
        if !markedPeople.isEmpty {
            var slots: [MoveDestinationSlot] = []
            slots.reserveCapacity(markedPeople.count)
            for mark in markedPeople {
                if mark.isKing {
                    let factionId = String(mark.id.dropFirst(5))
                    guard let seat = realmSeats.seats.first(where: { $0.id == factionId }), seat.kingAlive else { continue }
                    let destRow = Double(seat.destinationRow)
                    let destCol = Double(seat.destinationCol)
                    guard hypot(seat.kingRow - destRow, seat.kingCol - destCol) > 0.15 else { continue }
                    slots.append(MoveDestinationSlot(
                        personId: mark.id,
                        row: destRow,
                        col: destCol,
                        layer: .surface
                    ))
                } else if let person = people.person(id: mark.id),
                          person.healthPercent > 0,
                          person.activity == .soldierMoving {
                    slots.append(MoveDestinationSlot(
                        personId: person.id,
                        row: person.targetRow,
                        col: person.targetCol,
                        layer: person.targetLayer
                    ))
                }
            }
            return slots
        }
        return lastMoveDestinationSlots.filter { destinationSlotStillPending($0) }
    }

    private func destinationSlotStillPending(_ slot: MoveDestinationSlot) -> Bool {
        if slot.personId.hasPrefix("king:") {
            let factionId = String(slot.personId.dropFirst(5))
            guard let seat = realmSeats.seats.first(where: { $0.id == factionId }), seat.kingAlive else { return false }
            return hypot(seat.kingRow - slot.row, seat.kingCol - slot.col) > 0.15
        }
        guard let person = people.person(id: slot.personId), person.healthPercent > 0 else { return false }
        guard person.activity == .soldierMoving else { return false }
        return hypot(person.targetRow - slot.row, person.targetCol - slot.col) < 0.35
            && person.targetLayer == slot.layer
    }

    /// Raspored oko ciljnog polja: prvo središte, zatim prstenovi (1 po ćeliji).
    /// Na kuli: najviše `soldierCapacity` vojnika na vrhu, ostali oko nje.
    private func gatherFormationSlots(count: Int, centerRow: Int, centerCol: Int) -> [(row: Double, col: Double)] {
        guard count > 0 else { return [] }
        if let placement = activeMap.placement(at: MapCoordinate(row: centerRow, col: centerCol)),
           let kind = TowerKind.kind(for: placement.objectId) {
            return gatherTowerFormationSlots(count: count, tower: placement, kind: kind)
        }
        return gatherRingFormationSlots(count: count, centerRow: centerRow, centerCol: centerCol)
    }

    private func gatherTowerFormationSlots(
        count: Int,
        tower: Placement,
        kind: TowerKind
    ) -> [(row: Double, col: Double)] {
        var slots: [(row: Double, col: Double)] = []
        let centerR = Double(tower.row) + Double(max(1, tower.height)) / 2.0 - 0.5
        let centerC = Double(tower.col) + Double(max(1, tower.width)) / 2.0 - 0.5
        let offsets = kind.topFormationOffsets
        let onTop = min(count, offsets.count)
        for i in 0..<onTop {
            let o = offsets[i]
            slots.append((centerR + o.row, centerC + o.col))
        }
        if slots.count < count {
            var skip = Set<MapCoordinate>()
            for r in tower.row..<(tower.row + max(1, tower.height)) {
                for c in tower.col..<(tower.col + max(1, tower.width)) {
                    skip.insert(MapCoordinate(row: r, col: c))
                }
            }
            let more = gatherRingFormationSlots(
                count: count - slots.count,
                centerRow: tower.row + tower.height / 2,
                centerCol: tower.col + tower.width / 2,
                skip: skip
            )
            slots.append(contentsOf: more)
        }
        return slots
    }

    private func gatherRingFormationSlots(
        count: Int,
        centerRow: Int,
        centerCol: Int,
        skip: Set<MapCoordinate> = []
    ) -> [(row: Double, col: Double)] {
        var slots: [(row: Double, col: Double)] = []
        var radius = 0
        while slots.count < count, radius <= 24 {
            if radius == 0 {
                let coord = MapCoordinate(row: centerRow, col: centerCol)
                if !skip.contains(coord), isGatherCellFree(row: centerRow, col: centerCol) {
                    slots.append((Double(centerRow), Double(centerCol)))
                }
            } else {
                for dr in -radius...radius {
                    for dc in -radius...radius {
                        guard max(abs(dr), abs(dc)) == radius else { continue }
                        let r = centerRow + dr
                        let c = centerCol + dc
                        let coord = MapCoordinate(row: r, col: c)
                        guard !skip.contains(coord), isGatherCellFree(row: r, col: c) else { continue }
                        slots.append((Double(r), Double(c)))
                        if slots.count >= count { break }
                    }
                    if slots.count >= count { break }
                }
            }
            radius += 1
        }
        while slots.count < count {
            slots.append((Double(centerRow), Double(centerCol)))
        }
        return slots
    }

    /// Konjanik na krovu ili cilj na dvorcu staje na najbliže slobodno tlo uz kocku.
    func cavalryStandSlot(row: Double, col: Double, used: Set<MapCoordinate> = []) -> (row: Double, col: Double) {
        let r = Int(row.rounded())
        let c = Int(col.rounded())
        let onCastle = realmSeats.surfaceCastleContains(row: r, col: c)
        let cell = MapCoordinate(row: r, col: c)
        if !onCastle, !used.contains(cell), isGatherCellFree(row: r, col: c) {
            return (row, col)
        }
        if let beside = nearestGroundBesideCastle(row: r, col: c, used: used) {
            return (Double(beside.row), Double(beside.col))
        }
        return (row, col)
    }

    func nearestGroundBesideCastle(row: Int, col: Int, used: Set<MapCoordinate> = []) -> (row: Int, col: Int)? {
        let seats = realmSeats.seats
        guard let castle = seats.first(where: { $0.castleContains(row: row, col: col) }) ?? seats.first(where: {
            hypot(Double(row) - $0.castleRow, Double(col) - $0.castleCol) < 8
        }) else { return nil }
        let fp = castle.castleFootprint
        for radius in 1...12 {
            var best: (row: Int, col: Int, dist: Int)?
            let minR = fp.row - radius
            let maxR = fp.row + fp.height - 1 + radius
            let minC = fp.col - radius
            let maxC = fp.col + fp.width - 1 + radius
            for r in minR...maxR {
                for c in minC...maxC {
                    let onRing = r == minR || r == maxR || c == minC || c == maxC
                    guard onRing else { continue }
                    guard !seats.contains(where: { $0.castleContains(row: r, col: c) }) else { continue }
                    let coord = MapCoordinate(row: r, col: c)
                    guard !used.contains(coord), isGatherCellFree(row: r, col: c) else { continue }
                    let dist = abs(r - row) + abs(c - col)
                    if best == nil || dist < best!.dist {
                        best = (r, c, dist)
                    }
                }
            }
            if let best { return (best.row, best.col) }
        }
        return nil
    }

    /// Učitana partija: kralj na krov, konjanik dolje s krova.
    func settleCastleRoofOccupants() {
        realmSeats.snapKingsOntoOwnRoofs()
        for person in people.people where person.isMounted && person.healthPercent > 0 {
            let r = Int(person.row.rounded())
            let c = Int(person.col.rounded())
            guard realmSeats.surfaceCastleContains(row: r, col: c) else { continue }
            let stand = cavalryStandSlot(row: person.row, col: person.col)
            people.update(id: person.id) {
                $0.row = stand.row
                $0.col = stand.col
                $0.targetRow = stand.row
                $0.targetCol = stand.col
                $0.waypoints = nil
                $0.pathTarget = nil
            }
        }
    }

    private func isGatherCellFree(row: Int, col: Int) -> Bool {
        guard gameMap.isValid(MapCoordinate(row: row, col: col)),
              let cell = gameMap.cell(row: row, col: col) else { return false }
        switch cell.povrsina {
        case .more, .voda, .mocvara: return false
        default: break
        }
        if let placement = activeMap.placement(at: MapCoordinate(row: row, col: col)) {
            if CastleWalk.allowsSoldierStand(objectId: placement.objectId) {
                return true
            }
            if Passage.blocks(objectId: placement.objectId) {
                return false
            }
        }
        return true
    }

    func tickPeople() {
        syncPeoplePathVersion()
        if !showsGraphics {
            people.advance(dt: 1)
            oxen.advance(dt: 1)
        }
        let live = Set(mapLogic.allPlacements.map(\.placement.id))
        for person in people.people {
            guard let job = person.activity.jobPlacementId else { continue }
            let state = buildingStates[job]
            if !live.contains(job) || state?.isClosed == true || state?.isOnFire == true {
                releaseWorker(of: job)
                buildingStates[job]?.worker = .none
            }
        }
        tickPopulationFlow()
        refreshCastleEnclosure()
        clearMoveOrderMarkerIfSettled()
        if !people.isTimerRunning {
            advanceArcherAttackOrders()
        }
    }
}
