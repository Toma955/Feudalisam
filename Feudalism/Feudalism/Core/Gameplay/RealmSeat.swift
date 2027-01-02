//
//  RealmSeat.swift
//  Feudalism
//
//  Jedna frakcija (grupa, ili sam realm) ima dvorac-kocku i kralja koji hoda.
//  Kad kralj umre, ta grupa je gotova.
//

import Foundation

/// Stanje jedne frakcije na karti: kocka dvorca i kralj.
struct RealmSeat: Equatable, Codable {
    let id: String
    let realmIds: [String]
    let displayName: String
    let colorHex: String
    /// Sredina mape u koordinatama ćelija. Može biti .5 da kocka sjedne točno u centar.
    let castleRow: Double
    let castleCol: Double
    var kingRow: Double
    var kingCol: Double
    var destinationRow: Int
    var destinationCol: Int
    var patrolIndex: Int
    /// Sekunde stajanja prije sljedećeg nasumičnog cilja.
    var pauseRemaining: Double
    /// Faza hoda u radijanima. Scena iz nje njiše ruke i noge.
    var walkPhase: Double
    var facing: Double
    /// 100 = puno zdravlje.
    var kingHealthPercent: Double
    var kingAlive: Bool
    /// Igrač može poslati ovog kralja klikom na kartu.
    var isPlayerFaction: Bool
    /// Kad je true, kralj sam bira nove točke oko dvorca. Isključeno = stoji (osim naredbe).
    var wandersRandomly: Bool

    /// Tlocrt kocke dvorca na karti (ćelije). Unutra se ne gradi. Krov je hodajući.
    var castleFootprint: (row: Int, col: Int, width: Int, height: Int) {
        Self.castleFootprint(castleRow: castleRow, castleCol: castleCol)
    }

    static func castleFootprint(castleRow: Double, castleCol: Double) -> (row: Int, col: Int, width: Int, height: Int) {
        let w = ObjectDimensions.castle.cellWidth
        let h = ObjectDimensions.castle.cellHeight
        let row0 = Int(floor(castleRow - Double(h) / 2.0 + 0.5))
        let col0 = Int(floor(castleCol - Double(w) / 2.0 + 0.5))
        return (row0, col0, w, h)
    }

    func castleContains(row: Int, col: Int) -> Bool {
        let fp = castleFootprint
        return row >= fp.row && row < fp.row + fp.height
            && col >= fp.col && col < fp.col + fp.width
    }

    func castleContains(row: Double, col: Double) -> Bool {
        castleContains(row: Int(row.rounded()), col: Int(col.rounded()))
    }

    static func castleContains(castleRow: Double, castleCol: Double, row: Int, col: Int) -> Bool {
        let fp = castleFootprint(castleRow: castleRow, castleCol: castleCol)
        return row >= fp.row && row < fp.row + fp.height
            && col >= fp.col && col < fp.col + fp.width
    }

    /// Najbliža ćelija krova vlastitog dvorca.
    func nearestRoofCell(toRow row: Int, toCol col: Int) -> (row: Int, col: Int) {
        let fp = castleFootprint
        let r = min(max(row, fp.row), fp.row + fp.height - 1)
        let c = min(max(col, fp.col), fp.col + fp.width - 1)
        return (r, c)
    }

    func roofCells() -> [(row: Int, col: Int)] {
        let fp = castleFootprint
        var cells: [(row: Int, col: Int)] = []
        cells.reserveCapacity(fp.width * fp.height)
        for r in fp.row..<(fp.row + fp.height) {
            for c in fp.col..<(fp.col + fp.width) {
                cells.append((r, c))
            }
        }
        return cells
    }

    func castleOverlaps(row: Int, col: Int, width: Int, height: Int) -> Bool {
        let fp = castleFootprint
        let r1 = row + max(1, height)
        let c1 = col + max(1, width)
        return row < fp.row + fp.height && r1 > fp.row
            && col < fp.col + fp.width && c1 > fp.col
    }

    enum CodingKeys: String, CodingKey {
        case id, realmIds, displayName, colorHex, castleRow, castleCol
        case kingRow, kingCol, destinationRow, destinationCol, patrolIndex
        case pauseRemaining, walkPhase, facing, kingHealthPercent, kingAlive
        case isPlayerFaction, wandersRandomly
    }

    init(
        id: String, realmIds: [String], displayName: String, colorHex: String,
        castleRow: Double, castleCol: Double, kingRow: Double, kingCol: Double,
        destinationRow: Int, destinationCol: Int, patrolIndex: Int, pauseRemaining: Double,
        walkPhase: Double, facing: Double, kingHealthPercent: Double, kingAlive: Bool,
        isPlayerFaction: Bool, wandersRandomly: Bool = true
    ) {
        self.id = id
        self.realmIds = realmIds
        self.displayName = displayName
        self.colorHex = colorHex
        self.castleRow = castleRow
        self.castleCol = castleCol
        self.kingRow = kingRow
        self.kingCol = kingCol
        self.destinationRow = destinationRow
        self.destinationCol = destinationCol
        self.patrolIndex = patrolIndex
        self.pauseRemaining = pauseRemaining
        self.walkPhase = walkPhase
        self.facing = facing
        self.kingHealthPercent = kingHealthPercent
        self.kingAlive = kingAlive
        self.isPlayerFaction = isPlayerFaction
        self.wandersRandomly = wandersRandomly
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        realmIds = try c.decode([String].self, forKey: .realmIds)
        displayName = try c.decode(String.self, forKey: .displayName)
        colorHex = try c.decode(String.self, forKey: .colorHex)
        castleRow = try c.decode(Double.self, forKey: .castleRow)
        castleCol = try c.decode(Double.self, forKey: .castleCol)
        kingRow = try c.decode(Double.self, forKey: .kingRow)
        kingCol = try c.decode(Double.self, forKey: .kingCol)
        destinationRow = try c.decode(Int.self, forKey: .destinationRow)
        destinationCol = try c.decode(Int.self, forKey: .destinationCol)
        patrolIndex = try c.decode(Int.self, forKey: .patrolIndex)
        pauseRemaining = try c.decode(Double.self, forKey: .pauseRemaining)
        walkPhase = try c.decode(Double.self, forKey: .walkPhase)
        facing = try c.decode(Double.self, forKey: .facing)
        kingHealthPercent = try c.decode(Double.self, forKey: .kingHealthPercent)
        kingAlive = try c.decode(Bool.self, forKey: .kingAlive)
        isPlayerFaction = try c.decode(Bool.self, forKey: .isPlayerFaction)
        wandersRandomly = try c.decodeIfPresent(Bool.self, forKey: .wandersRandomly) ?? true
    }
}

/// Što scena crta, bez SwiftUI osvježavanja svaki kadar.
struct KingRenderSnapshot: Equatable {
    let factionId: String
    let colorHex: String
    let castleRow: Double
    let castleCol: Double
    let kingRow: Double
    let kingCol: Double
    let facing: Double
    let alive: Bool
    let healthPercent: Double
    let moving: Bool
    let walkPhase: Double
}

/// Hod kraljeva. Scena čita snapshot; mutacije idu s glavne niti.
final class RealmSeatRuntime {
    private var _seats: [RealmSeat] = []
    private var snapshots: [KingRenderSnapshot] = []
    /// Štiti `_seats` i `snapshots` — scena / pathfind čitaju dok timer piše.
    /// Recursive: `blocksCell` može ponovno ući u `seats` dok se mutira.
    private let lock = NSRecursiveLock()
    private var timer: Timer?
    private var advancing = false
    private let speedCellsPerSecond = 1.35
    /// Ćelija je zatvorena postavljenim objektom. Vrata vraćaju false.
    var blocksCell: ((Int, Int) -> Bool)?

    /// Uvijek kopija — ne dijeli buffer s mutacijom u `advance`.
    var seats: [RealmSeat] {
        lock.lock()
        defer { lock.unlock() }
        return _seats
    }

    /// Dvorac na površini. Bez kopije niza — A* pita ovo na svakoj ćeliji.
    func surfaceCastleContains(row: Int, col: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return _seats.contains { $0.castleContains(row: row, col: col) }
    }

    private func replaceSeats(_ next: [RealmSeat]) {
        lock.lock()
        _seats = next
        lock.unlock()
    }

    private func mutateSeat(where match: (RealmSeat) -> Bool, _ body: (inout RealmSeat) -> Void) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let i = _seats.firstIndex(where: match) else { return false }
        body(&_seats[i])
        return true
    }

    func copySnapshots() -> [KingRenderSnapshot] {
        lock.lock()
        defer { lock.unlock() }
        return snapshots
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        advancing = false
        replaceSeats([])
        publish()
    }

    /// Solo: jedna kocka u geometrijskoj sredini, kralj hoda oko nje, zdravlje 100%.
    func spawnSolo(realm: Realm, rows: Int, cols: Int, animate: Bool) {
        stop()
        guard rows >= 1, cols >= 1 else { return }
        let centerRow = (Double(rows) - 1) / 2
        let centerCol = (Double(cols) - 1) / 2
        var seat = RealmSeat(
            id: realm.groupId ?? realm.id,
            realmIds: [realm.id],
            displayName: realm.name,
            colorHex: realm.colorHex,
            castleRow: centerRow,
            castleCol: centerCol,
            kingRow: centerRow,
            kingCol: centerCol,
            destinationRow: 0,
            destinationCol: 0,
            patrolIndex: 0,
            pauseRemaining: 0,
            walkPhase: 0,
            facing: 0,
            kingHealthPercent: 100,
            kingAlive: true,
            isPlayerFaction: true
        )
        let roof = seat.nearestRoofCell(toRow: Int(centerRow.rounded()), toCol: Int(centerCol.rounded()))
        seat.kingRow = Double(roof.row)
        seat.kingCol = Double(roof.col)
        let next = randomWanderTarget(for: seat, rows: rows, cols: cols)
        seat.destinationRow = next.row
        seat.destinationCol = next.col
        replaceSeats([seat])
        publish()
        startWalk(rows: rows, cols: cols, animate: animate)
    }

    /// `startPositions` = početna mjesta iz map editora; frakcije ih zauzimaju redom, ostale idu u krug.
    func spawn(from realms: [Realm], groups: [RealmGroup], rows: Int, cols: Int, playerRealmId: String?, startPositions: [MapCoordinate] = [], animate: Bool) {
        stop()
        let active = realms.filter { !$0.isDefeated }
        guard rows > 4, cols > 4, !active.isEmpty else { return }
        let grouped = Dictionary(grouping: active) { $0.groupId ?? $0.id }
        let keys = grouped.keys.sorted()
        let centerRow = rows / 2
        let centerCol = cols / 2
        let radius = max(6, min(rows, cols) / 5)
        var spawned = keys.enumerated().map { index, key in
            let members = grouped[key] ?? []
            let point: (row: Int, col: Int) = index < startPositions.count
                ? (min(max(2, startPositions[index].row), rows - 3), min(max(2, startPositions[index].col), cols - 3))
                : spawnPoint(index: index, count: keys.count, centerRow: centerRow, centerCol: centerCol, radius: radius, rows: rows, cols: cols)
            let name = factionName(id: key, members: members, groups: groups)
            let color = members.first?.colorHex ?? "8B4513"
            let player = members.contains { $0.id == playerRealmId }
            return RealmSeat(
                id: key,
                realmIds: members.map(\.id),
                displayName: name,
                colorHex: color,
                castleRow: Double(point.row),
                castleCol: Double(point.col),
                kingRow: Double(point.row),
                kingCol: Double(point.col),
                destinationRow: point.row,
                destinationCol: point.col,
                patrolIndex: 0,
                pauseRemaining: 0,
                walkPhase: Double(index),
                facing: 0,
                kingHealthPercent: 100,
                kingAlive: true,
                isPlayerFaction: player
            )
        }
        for i in spawned.indices {
            let next = randomWanderTarget(for: spawned[i], rows: rows, cols: cols)
            spawned[i].destinationRow = next.row
            spawned[i].destinationCol = next.col
        }
        replaceSeats(spawned)
        publish()
        startWalk(rows: rows, cols: cols, animate: animate)
    }

    func pauseWalking() {
        timer?.invalidate()
        timer = nil
    }

    func resumeWalking(rows: Int, cols: Int) {
        guard timer == nil, !seats.isEmpty else { return }
        startWalk(rows: rows, cols: cols, animate: true)
    }

    func restorePlayerKing(row: Double, col: Double, health: Double, alive: Bool) {
        let ok = mutateSeat(where: { $0.isPlayerFaction }) { seat in
            seat.kingRow = row
            seat.kingCol = col
            seat.kingHealthPercent = health
            seat.kingAlive = alive
            seat.destinationRow = min(max(0, Int(row.rounded())), Int(row.rounded()))
            seat.destinationCol = min(max(0, Int(col.rounded())), Int(col.rounded()))
            seat.pauseRemaining = 0
        }
        guard ok else { return }
        publish()
    }

    func restoreSeats(_ list: [RealmSeat]) {
        replaceSeats(list)
        publish()
    }

    /// Spremljeni kralj koji nije na krovu vlastitog dvorca vraća se na krov.
    func snapKingsOntoOwnRoofs() {
        lock.lock()
        var next = _seats
        lock.unlock()
        var changed = false
        for i in next.indices {
            guard next[i].kingAlive else { continue }
            if next[i].castleContains(row: next[i].kingRow, col: next[i].kingCol) { continue }
            let roof = next[i].nearestRoofCell(
                toRow: Int(next[i].kingRow.rounded()),
                toCol: Int(next[i].kingCol.rounded())
            )
            next[i].kingRow = Double(roof.row)
            next[i].kingCol = Double(roof.col)
            next[i].destinationRow = roof.row
            next[i].destinationCol = roof.col
            changed = true
        }
        guard changed else { return }
        replaceSeats(next)
        publish()
    }

    /// Stavi živog kralja na ćeliju krova i zaustavi nasumični hod.
    func placeKing(factionId: String, row: Double, col: Double, wander: Bool) {
        let ok = mutateSeat(where: { $0.id == factionId && $0.kingAlive }) { seat in
            let roof = seat.nearestRoofCell(toRow: Int(row.rounded()), toCol: Int(col.rounded()))
            seat.kingRow = Double(roof.row)
            seat.kingCol = Double(roof.col)
            seat.destinationRow = roof.row
            seat.destinationCol = roof.col
            seat.pauseRemaining = 0
            seat.wandersRandomly = wander
        }
        guard ok else { return }
        publish()
    }

    var timeScale: Double = 1

    private func startWalk(rows: Int, cols: Int, animate: Bool) {
        timer?.invalidate()
        timer = nil
        guard animate else { return }
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            self?.advance(dt: 0.05 * (self?.timeScale ?? 1), rows: rows, cols: cols)
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Klik na praznu kartu šalje kralja igrača na tu ćeliju.
    func movePlayerKing(toRow row: Int, col: Int, rows: Int, cols: Int) {
        guard let seat = seats.first(where: { $0.isPlayerFaction && $0.kingAlive }) else { return }
        moveKing(factionId: seat.id, toRow: row, col: col, rows: rows, cols: cols)
    }

    /// Pošalji kralja bilo koje frakcije na ćeliju. Kralj ostaje na krovu svog dvorca.
    func moveKing(factionId: String, toRow row: Int, col: Int, rows: Int, cols: Int) {
        let targetRow = min(max(1, row), rows - 2)
        let targetCol = min(max(1, col), cols - 2)
        guard let seat = seats.first(where: { $0.id == factionId && $0.kingAlive }) else { return }
        let roof = seat.nearestRoofCell(toRow: targetRow, toCol: targetCol)
        guard !kingCellBlocked(seat, row: roof.row, col: roof.col) else { return }
        _ = mutateSeat(where: { $0.id == factionId && $0.kingAlive }) { seat in
            seat.pauseRemaining = 0
            seat.destinationRow = roof.row
            seat.destinationCol = roof.col
        }
    }

    /// Uključi / isključi nasumični hod kralja. Isključeno → stane na mjestu.
    func setWandersRandomly(factionId: String, _ on: Bool, rows: Int, cols: Int) {
        lock.lock()
        guard let i = _seats.firstIndex(where: { $0.id == factionId && $0.kingAlive }) else {
            lock.unlock()
            return
        }
        _seats[i].wandersRandomly = on
        if on {
            let wander = randomWanderTarget(for: _seats[i], rows: rows, cols: cols)
            _seats[i].destinationRow = wander.row
            _seats[i].destinationCol = wander.col
        } else {
            let roof = _seats[i].nearestRoofCell(
                toRow: Int(_seats[i].kingRow.rounded()),
                toCol: Int(_seats[i].kingCol.rounded())
            )
            _seats[i].destinationRow = roof.row
            _seats[i].destinationCol = roof.col
        }
        lock.unlock()
        publish()
    }

    /// Skida zdravlje živom kralju. Vraća preostali postotak, ili nil ako kralj nije živ.
    @discardableResult
    func damageKing(factionId: String, amount: Double) -> Double? {
        lock.lock()
        guard let i = _seats.firstIndex(where: { $0.id == factionId && $0.kingAlive }) else {
            lock.unlock()
            return nil
        }
        let next = max(0, _seats[i].kingHealthPercent - max(0, amount))
        _seats[i].kingHealthPercent = next
        lock.unlock()
        publish()
        return next
    }

    /// Kralj je mrtav. Vraća sjedište koje treba izbaciti, jednom.
    func killKing(factionId: String) -> RealmSeat? {
        lock.lock()
        guard let i = _seats.firstIndex(where: { $0.id == factionId && $0.kingAlive }) else {
            lock.unlock()
            return nil
        }
        _seats[i].kingHealthPercent = 0
        _seats[i].kingAlive = false
        let dead = _seats[i]
        lock.unlock()
        publish()
        return dead
    }

    private func advance(dt: Double, rows: Int, cols: Int) {
        // Lokalna kopija: mutacija `seats[i]` usred petlje ruši COW buffer
        // (_ContiguousArrayStorage deallocated with non-zero retain count).
        guard !advancing else { return }
        advancing = true
        defer { advancing = false }

        lock.lock()
        var next = _seats
        lock.unlock()
        var changed = false
        for i in next.indices {
            guard next[i].kingAlive else { continue }
            var seat = next[i]
            if !seat.castleContains(row: seat.kingRow, col: seat.kingCol) {
                let roof = seat.nearestRoofCell(
                    toRow: Int(seat.kingRow.rounded()),
                    toCol: Int(seat.kingCol.rounded())
                )
                seat.kingRow = Double(roof.row)
                seat.kingCol = Double(roof.col)
            }
            if !seat.castleContains(row: seat.destinationRow, col: seat.destinationCol) {
                let roof = seat.nearestRoofCell(toRow: seat.destinationRow, toCol: seat.destinationCol)
                seat.destinationRow = roof.row
                seat.destinationCol = roof.col
            }
            let targetRow = Double(seat.destinationRow)
            let targetCol = Double(seat.destinationCol)
            let dRow = targetRow - seat.kingRow
            let dCol = targetCol - seat.kingCol
            if hypot(dRow, dCol) < 0.12 {
                if seat.wandersRandomly {
                    let wander = randomWanderTarget(for: seat, rows: rows, cols: cols)
                    seat.destinationRow = wander.row
                    seat.destinationCol = wander.col
                    seat.patrolIndex += 1
                } else {
                    next[i] = seat
                    continue
                }
            }
            let aimRow = Double(seat.destinationRow) - seat.kingRow
            let aimCol = Double(seat.destinationCol) - seat.kingCol
            let aim = hypot(aimRow, aimCol)
            guard aim > 0.001 else {
                next[i] = seat
                continue
            }
            seat.pauseRemaining = 0
            seat.walkPhase += dt * 7.5
            seat.facing = atan2(aimCol, aimRow)
            let step = min(aim, speedCellsPerSecond * dt)
            let nextRow = seat.kingRow + aimRow / aim * step
            let nextCol = seat.kingCol + aimCol / aim * step
            if let slid = slideAroundObjects(seat: seat, fromRow: seat.kingRow, fromCol: seat.kingCol, toRow: nextRow, toCol: nextCol) {
                seat.kingRow = slid.row
                seat.kingCol = slid.col
            } else if seat.wandersRandomly {
                let wander = randomWanderTarget(for: seat, rows: rows, cols: cols)
                seat.destinationRow = wander.row
                seat.destinationCol = wander.col
            } else {
                let roof = seat.nearestRoofCell(
                    toRow: Int(seat.kingRow.rounded()),
                    toCol: Int(seat.kingCol.rounded())
                )
                seat.destinationRow = roof.row
                seat.destinationCol = roof.col
            }
            next[i] = seat
            changed = true
        }
        replaceSeats(next)
        if changed { publish() }
    }

    /// Nova točka na krovu vlastitog dvorca, dovoljno daleko od trenutnog mjesta.
    private func randomWanderTarget(for seat: RealmSeat, rows: Int, cols: Int) -> (row: Int, col: Int) {
        let roof = seat.roofCells().filter { cell in
            cell.row >= 1 && cell.col >= 1 && cell.row <= rows - 2 && cell.col <= cols - 2
                && !kingCellBlocked(seat, row: cell.row, col: cell.col)
        }
        guard !roof.isEmpty else {
            return seat.nearestRoofCell(
                toRow: Int(seat.castleRow.rounded()),
                toCol: Int(seat.castleCol.rounded())
            )
        }
        for _ in 0..<8 {
            let pick = roof.randomElement() ?? roof[0]
            let fromKing = hypot(Double(pick.row) - seat.kingRow, Double(pick.col) - seat.kingCol)
            if fromKing >= 1.5 { return pick }
        }
        return roof.randomElement() ?? roof[0]
    }

    private func cellBlocksPassage(_ row: Int, _ col: Int) -> Bool {
        blocksCell?(row, col) ?? false
    }

    /// Kralj hoda samo po krovu svog dvorca. Zgrada i teren i dalje zatvaraju ćeliju.
    private func kingCellBlocked(_ seat: RealmSeat, row: Int, col: Int) -> Bool {
        if !seat.castleContains(row: row, col: col) { return true }
        return cellBlocksPassage(row, col)
    }

    /// Korak koji ulazi u objekt ili silazi s krova se reže. Nil znači da nema slobodnog smjera.
    private func slideAroundObjects(seat: RealmSeat, fromRow: Double, fromCol: Double, toRow: Double, toCol: Double) -> (row: Double, col: Double)? {
        let nowR = Int(fromRow.rounded())
        let nowC = Int(fromCol.rounded())
        let nextR = Int(toRow.rounded())
        let nextC = Int(toCol.rounded())
        let entering = (nextR != nowR || nextC != nowC) && kingCellBlocked(seat, row: nextR, col: nextC)
        guard entering else { return (toRow, toCol) }

        let rowOpen = nextR == nowR || !kingCellBlocked(seat, row: nextR, col: nowC)
        let colOpen = nextC == nowC || !kingCellBlocked(seat, row: nowR, col: nextC)
        if rowOpen && !colOpen { return (toRow, fromCol) }
        if colOpen && !rowOpen { return (fromRow, toCol) }
        if rowOpen && colOpen {
            if abs(toRow - fromRow) >= abs(toCol - fromCol) { return (toRow, fromCol) }
            return (fromRow, toCol)
        }
        return nil
    }

    private func spawnPoint(index: Int, count: Int, centerRow: Int, centerCol: Int, radius: Int, rows: Int, cols: Int) -> (row: Int, col: Int) {
        let row: Int
        let col: Int
        if count <= 1 {
            row = centerRow
            col = centerCol
        } else {
            let angle = Double(index) / Double(count) * 2 * Double.pi
            row = centerRow + Int((sin(angle) * Double(radius)).rounded())
            col = centerCol + Int((cos(angle) * Double(radius)).rounded())
        }
        return (min(max(2, row), rows - 3), min(max(2, col), cols - 3))
    }

    private func factionName(id: String, members: [Realm], groups: [RealmGroup]) -> String {
        if let group = groups.first(where: { $0.id == id }) {
            return group.name
        }
        return members.first?.name ?? id
    }

    private func publish() {
        lock.lock()
        let seatsCopy = _seats
        lock.unlock()
        let next = seatsCopy.map { seat in
            KingRenderSnapshot(
                factionId: seat.id,
                colorHex: seat.colorHex,
                castleRow: seat.castleRow,
                castleCol: seat.castleCol,
                kingRow: seat.kingRow,
                kingCol: seat.kingCol,
                facing: seat.facing,
                alive: seat.kingAlive,
                healthPercent: seat.kingHealthPercent,
                moving: seat.kingAlive,
                walkPhase: seat.walkPhase
            )
        }
        lock.lock()
        snapshots = next
        lock.unlock()
    }
}

extension GameState {
    /// Postavi kocku dvorca i kralja za svaku živu frakciju. Jednom po partiji.
    func spawnRealmSeatsIfNeeded(animated: Bool = true) {
        guard !isMapEditorMode, isLevelReady, !isShowingMainMenu, realmSeats.seats.isEmpty else { return }
        realmSeats.blocksCell = { [weak self] row, col in
            guard let self else { return true }
            // Krov dvorca je hodajući. Kralj se drži krova u `kingCellBlocked`.
            // Zgrade + neprohodan teren (rijeka, jezero, more, močvara).
            return self.mapLogic.movementCost(.surface, row: row, col: col) == nil
        }
        if isSoloMode {
            let realm = realms.first { $0.id == playerRealmId } ?? realms.first ?? Realm(name: "Igrač", colorHex: "2E86AB", lordType: .human)
            realmSeats.spawnSolo(
                realm: realm,
                rows: gameMap.rows,
                cols: gameMap.cols,
                animate: animated && showsGraphics
            )
        } else {
            realmSeats.spawn(
                from: realms,
                groups: realmGroups,
                rows: gameMap.rows,
                cols: gameMap.cols,
                playerRealmId: playerRealmId,
                startPositions: gameMap.orderedLordStarts,
                animate: animated && showsGraphics
            )
        }
        spawnStartingPeople()
        if isQuickMatchPractice {
            QuickMatchStartLog.log("seats spawned, count=\(realmSeats.seats.count), kings=\(realmSeats.seats.filter(\.kingAlive).count)")
            placeQuickMatchPracticeArmies()
        }
        if !isGamePaused, isLevelReady, !isShowingMainMenu {
            beginMatchClock()
        }
    }

    /// Velika mješovita vojska razmaknuta od dvorca. Kralj ostaje na krovu.
    func placeQuickMatchPracticeArmies() {
        let armiesStartedAt = QuickMatchStartLog.now()
        let seats = realmSeats.seats
        guard seats.count >= 2 else {
            if isQuickMatchPractice {
                QuickMatchStartLog.log("practice armies skipped, seats=\(seats.count)", stepStartedAt: armiesStartedAt)
            }
            return
        }
        let midRow = Double(gameMap.rows) / 2
        let midCol = Double(gameMap.cols) / 2
        let army = QuickMatch.practiceArmy
        let columns = max(1, QuickMatch.formationColumns)
        let maxRow = Double(max(0, gameMap.rows - 1))
        let maxCol = Double(max(0, gameMap.cols - 1))
        for seat in seats {
            let towardRow = seat.castleRow < midRow ? 1.0 : -1.0
            let towardCol = seat.castleCol < midCol ? 1.0 : -1.0
            let originRow = seat.castleRow + towardRow * 12
            let originCol = seat.castleCol + towardCol * 12
            for (i, type) in army.enumerated() {
                let row = min(max(0, originRow + towardRow * Double(i / columns)), maxRow)
                let col = min(max(0, originCol + towardCol * Double(i % columns)), maxCol)
                people.add(Person(
                    id: "quick-\(seat.id)-\(i)",
                    factionId: seat.id,
                    colorHex: seat.colorHex,
                    role: .soldier,
                    activity: .soldierIdle,
                    row: row,
                    col: col,
                    targetRow: row,
                    targetCol: col,
                    healthPercent: 100,
                    weapon: type.mainWeapon,
                    soldierType: type
                ))
            }
        }
        refreshPeopleCount()
        var perSide: [String] = []
        for seat in seats {
            let soldiers = people.people.filter {
                $0.factionId == seat.id && $0.role == .soldier && $0.healthPercent > 0
            }.count
            perSide.append("\(seat.displayName)=\(soldiers)")
        }
        let kings = seats.filter(\.kingAlive).count
        QuickMatchStartLog.log(
            "practice armies placed, soldiers \(perSide.joined(separator: ", ")), total people=\(people.people.count), kings=\(kings)",
            stepStartedAt: armiesStartedAt
        )
        QuickMatchStartLog.log("whole start finished, isLevelReady=\(isLevelReady), seats=\(seats.count)")
    }

    func clearRealmSeats() {
        realmSeats.stop()
        people.reset()
        buildingAlerts.reset()
        reachability.reset()
        populationRing.reset()
        enclosure.reset()
        campaignResult = nil
        factionDefeatNotice = nil
        lastCombatShots = []
        combatShotEpoch = 0
        undrawnCombatShots = []
        pendingBowHits = []
        showsArcherRangeCircles = false
        attackHoverTargetId = nil
        peopleCount = 0
        aiNextThinkTurn = [:]
        AudioManager.shared.stopFireLoop()
    }

    func movePlayerKing(toRow row: Int, col: Int) {
        guard !isGamePaused, !isMapEditorMode, isLevelReady, !isSandboxAIPlaying else { return }
        realmSeats.movePlayerKing(toRow: row, col: col, rows: gameMap.rows, cols: gameMap.cols)
    }

    /// Je li igračev kralj u nasumičnom hodu.
    var playerKingWandersRandomly: Bool {
        let seats = realmSeats.seats
        return seats.first(where: { $0.isPlayerFaction })?.wandersRandomly ?? true
    }

    /// Rand: uključi / isključi nasumično šetanje igračevog kralja.
    func togglePlayerKingRandomWalk() {
        guard !isGamePaused, !isMapEditorMode, isLevelReady, !isSandboxAIPlaying,
              let seat = realmSeats.seats.first(where: { $0.isPlayerFaction && $0.kingAlive }) else { return }
        toggleKingRandomWalk(factionId: seat.id)
    }

    func toggleKingRandomWalk(factionId: String) {
        guard !isGamePaused, !isMapEditorMode, isLevelReady,
              let seat = realmSeats.seats.first(where: { $0.id == factionId && $0.kingAlive }) else { return }
        realmSeats.setWandersRandomly(
            factionId: seat.id,
            !seat.wandersRandomly,
            rows: gameMap.rows,
            cols: gameMap.cols
        )
        objectWillChange.send()
    }

    func moveKing(factionId: String, toRow row: Int, col: Int) {
        guard !isGamePaused, !isMapEditorMode, isLevelReady else { return }
        realmSeats.moveKing(
            factionId: factionId,
            toRow: row,
            col: col,
            rows: gameMap.rows,
            cols: gameMap.cols
        )
    }

    /// Kralj je mrtav: njegova grupa (ili sam realm) ispada iz igre.
    /// Preostali ljudi tog kraljevstva nestaju i više se ne bore.
    func killKing(factionId: String) {
        guard let seat = realmSeats.killKing(factionId: factionId) else { return }
        dismissKingdomPeople(factionId: seat.id)
        for realmId in seat.realmIds {
            defeatRealm(id: realmId)
        }
        let dead = LocalizedStrings.string(for: "faction_king_dead", language: appLanguage)
        factionDefeatNotice = "\(seat.displayName). \(dead)"
        refreshPeopleCount()
        objectWillChange.send()
    }

    /// Vojnici, seljaci i ostali ljudi palog kraljevstva izlaze s mape i iz oznake.
    func dismissKingdomPeople(factionId: String) {
        let gone = Set(people.people.filter { $0.factionId == factionId }.map(\.id))
        people.remove { $0.factionId == factionId }
        markedPeople.removeAll { mark in
            if mark.isKing { return mark.kingFactionId == factionId }
            return gone.contains(mark.id)
        }
        aiMarkedByFaction[factionId] = nil
    }

    /// Seljaci, radnici i vojnici. Kralj se ne broji. Na početku je 0.
    func refreshPeopleCount() {
        peopleCount = people.people.filter { $0.healthPercent > 0 && $0.activity != .leaving }.count
    }
}
