//
//  PeopleRuntime.swift
//  Feudalism
//
//  Kretanje osoba u vremenu igre (1 s = 1 potez). Grafika ih pomiče glatko 20× u sekundi,
//  simulator jednom po potezu – logika je ista, scena samo čita snapshot.
//

import Foundation

final class PeopleRuntime {
    private var _people: [Person] = []
    /// Uvijek kopija — scena i AI ne dijele buffer s mutacijom u `advance`.
    var people: [Person] {
        lock.lock()
        defer { lock.unlock() }
        return _people
    }
    private var snapshots: [PersonRenderSnapshot] = []
    private var indexById: [String: Int] = [:]
    /// Štiti `_people`, `indexById` i `snapshots` — renderer / think čitaju dok timer piše.
    private let lock = NSRecursiveLock()
    private var snapshotBatchDepth = 0
    private var snapshotDirty = false
    private var timer: Timer?
    private var advancing = false
    /// Ćelija po sekundi igre.
    static let speedCellsPerSecond = 1.2
    /// Javlja kad osoba stigne na cilj (npr. radnik uđe u građevinu).
    var onArrive: ((Person) -> Void)?
    /// Svaki korak hoda (grafika 20×/s), i kad nitko ne hoda — npr. let strelice.
    var onAdvance: ((Double) -> Void)?
    /// Put od-do po mapi; nil = ravno (bez mape).
    var findPath: ((Person, PathPoint, PathPoint) -> [PathPoint]?)?
    /// Po potrebi pomakne cilj (konjanik ne smije stati na krov dvorca).
    var adjustMoveTarget: ((Person) -> PathPoint?)?
    /// Raste kad se mapa promijeni; tada se putevi ponovno slažu.
    var mapVersion = 0

    deinit {
        timer?.invalidate()
        timer = nil
    }

    func copySnapshots() -> [PersonRenderSnapshot] {
        lock.lock()
        defer { lock.unlock() }
        return snapshots
    }

    func reset() {
        stopTimer()
        lock.lock()
        _people = []
        reindexUnlocked()
        lock.unlock()
        publish()
    }

    func restore(_ list: [Person]) {
        lock.lock()
        _people = list
        reindexUnlocked()
        lock.unlock()
        publish()
    }

    func add(_ person: Person) {
        lock.lock()
        _people.append(person)
        reindexUnlocked()
        lock.unlock()
        publish()
    }

    func update(id: String, _ change: (inout Person) -> Void) {
        lock.lock()
        guard let i = indexUnlocked(of: id) else {
            lock.unlock()
            return
        }
        change(&_people[i])
        lock.unlock()
        publish()
    }

    func remove(id: String) {
        lock.lock()
        _people.removeAll { $0.id == id }
        reindexUnlocked()
        lock.unlock()
        publish()
    }

    func remove(where shouldRemove: (Person) -> Bool) {
        lock.lock()
        _people.removeAll(where: shouldRemove)
        reindexUnlocked()
        lock.unlock()
        publish()
    }

    func person(id: String) -> Person? {
        lock.lock()
        defer { lock.unlock() }
        guard let i = indexUnlocked(of: id) else { return nil }
        return _people[i]
    }

    /// Više izmjena zdravlja objavi jedan snapshot, ne jedan po vojniku.
    func beginSnapshotBatch() {
        lock.lock()
        snapshotBatchDepth += 1
        lock.unlock()
    }

    func endSnapshotBatch() {
        lock.lock()
        snapshotBatchDepth = max(0, snapshotBatchDepth - 1)
        let shouldPublish = snapshotBatchDepth == 0 && snapshotDirty
        if shouldPublish { snapshotDirty = false }
        lock.unlock()
        if shouldPublish {
            publishNow()
        }
    }

    // MARK: - Vrijeme

    /// Množi hod. 1 = normalno, 2 i 3 ubrzavaju s trokutima na satu.
    var timeScale: Double = 1

    func startTimer() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.advance(dt: 0.05 * self.timeScale)
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    var isTimerRunning: Bool { timer != nil }

    /// Gornja granica novih puteva u jednom grafičkom koraku.
    static let newPathsPerAdvance = 240
    /// Koliko smije trajati slaganje novih puteva u grafičkom koraku. A* iza prepreke i dalje staje glavnu nit.
    static let pathSearchBudgetSeconds = 0.008

    /// Pomakni sve osobe za `dt` sekundi igre.
    func advance(dt: Double) {
        guard !advancing else { return }
        advancing = true
        defer { advancing = false }

        var arrived: [Person] = []
        var changed = false
        var newPaths = 0
        // Grafika ide 20× u sekundi; simulator jednom po potezu mora složiti sve puteve odjednom.
        let graphicsTick = dt < 0.25
        let pathBudget = graphicsTick ? Self.newPathsPerAdvance : Int.max
        let pathDeadline = graphicsTick
            ? CFAbsoluteTimeGetCurrent() + Self.pathSearchBudgetSeconds
            : .infinity
        let pathStartsBegan = CFAbsoluteTimeGetCurrent()
        var soldierPathsStarted = 0
        var versionRebuilds = 0
        var versionRebuildOld: Int?

        lock.lock()
        let moverIds = _people.compactMap { person -> String? in
            person.activity.isMoving && person.healthPercent > 0 ? person.id : nil
        }
        lock.unlock()

        for id in moverIds {
            lock.lock()
            guard var person = personUnlocked(id: id) else {
                lock.unlock()
                continue
            }
            lock.unlock()

            if let adjusted = adjustMoveTarget?(person),
               adjusted.row != person.targetRow || adjusted.col != person.targetCol || adjusted.layer != person.targetLayer {
                person.targetRow = adjusted.row
                person.targetCol = adjusted.col
                person.targetLayer = adjusted.layer
                person.pathTarget = nil
                writeMovedPerson(person)
            }

            let target = PathPoint(row: person.targetRow, col: person.targetCol, layer: person.targetLayer)
            if person.pathTarget != target || person.pathVersion != mapVersion {
                if newPaths >= pathBudget {
                    continue
                }
                if graphicsTick, newPaths > 0, CFAbsoluteTimeGetCurrent() >= pathDeadline {
                    continue
                }
                newPaths += 1
                if person.activity == .soldierMoving {
                    soldierPathsStarted += 1
                    if person.pathVersion != mapVersion {
                        versionRebuilds += 1
                        if versionRebuildOld == nil {
                            versionRebuildOld = person.pathVersion
                        }
                    }
                }
                let start = PathPoint(row: person.row, col: person.col, layer: person.layer)
                let routed = findPath?(person, start, target)
                lock.lock()
                guard var current = personUnlocked(id: id) else {
                    lock.unlock()
                    continue
                }
                if let routed, !routed.isEmpty {
                    current.waypoints = routed
                    current.pathBlocked = false
                } else {
                    // Nema puta (npr. preko rijeke/mora) — ne idi ravno kroz vodu.
                    current.waypoints = nil
                    current.pathBlocked = true
                }
                current.pathTarget = target
                current.pathVersion = mapVersion
                replacePersonUnlocked(current)
                person = current
                lock.unlock()
            }
            if person.pathBlocked == true { continue }

            let next = person.waypoints?.first ?? target
            let dRow = next.row - person.row
            let dCol = next.col - person.col
            let distance = hypot(dRow, dCol)
            let step = Self.speedCellsPerSecond * person.speedFactor * dt
            if person.layer != next.layer, distance <= 0.05 || distance <= step {
                person.layer = next.layer
                person.row = next.row
                person.col = next.col
                if (person.waypoints?.count ?? 0) > 1 {
                    person.waypoints?.removeFirst()
                    writeMovedPerson(person)
                    changed = true
                    continue
                }
            }
            if distance <= step, (person.waypoints?.count ?? 0) > 1 {
                person.row = next.row
                person.col = next.col
                person.layer = next.layer
                person.waypoints?.removeFirst()
                writeMovedPerson(person)
                changed = true
                continue
            }
            if distance <= step {
                person.waypoints = nil
                person.row = person.targetRow
                person.col = person.targetCol
                person.layer = person.targetLayer
                switch person.activity {
                case .walkingToWork(let placementId): person.activity = .working(placementId: placementId)
                case .returningToFire: person.activity = .atFire
                case .returningToWork(let placementId): person.activity = .working(placementId: placementId)
                case .walkingToTree(let hut, let tree): person.activity = .chopping(hutId: hut, treeId: tree)
                case .haulingLog(let hut, _): person.activity = .working(placementId: hut)
                case .walkingToField(let placementId, let task): person.activity = .workingField(placementId: placementId, task: task)
                case .soldierMoving: person.activity = .soldierIdle
                default: break
                }
                if writeMovedPerson(person) {
                    arrived.append(person)
                }
            } else if distance > 0 {
                person.row += dRow / distance * step
                person.col += dCol / distance * step
                person.facing = atan2(dCol, dRow)
                person.walkPhase += dt * 7.5
                writeMovedPerson(person)
            } else {
                continue
            }
            changed = true
        }
        if soldierPathsStarted > 0 {
            var pending = 0
            lock.lock()
            for person in _people where person.activity == .soldierMoving && person.healthPercent > 0 {
                let target = PathPoint(row: person.targetRow, col: person.targetCol, layer: person.targetLayer)
                if person.pathTarget != target || person.pathVersion != mapVersion {
                    pending += 1
                }
            }
            lock.unlock()
            let pathMs = (CFAbsoluteTimeGetCurrent() - pathStartsBegan) * 1000
            QuickMatchStartLog.note(
                String(format: "move paths started=%d, pending=%d, %.1f ms", soldierPathsStarted, pending, pathMs)
            )
            if versionRebuilds > 0 {
                let oldText = versionRebuildOld.map(String.init) ?? "none"
                QuickMatchStartLog.note(
                    "move paths rebuilt for map version, old=\(oldText), new=\(mapVersion), soldiers=\(versionRebuilds)"
                )
            }
        }
        if changed { publish() }
        for person in arrived { onArrive?(person) }
        onAdvance?(dt)
    }

    @discardableResult
    private func writeMovedPerson(_ person: Person) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard indexUnlocked(of: person.id) != nil else { return false }
        replacePersonUnlocked(person)
        return true
    }

    private func personUnlocked(id: String) -> Person? {
        guard let i = indexUnlocked(of: id) else { return nil }
        return _people[i]
    }

    private func replacePersonUnlocked(_ person: Person) {
        guard let i = indexUnlocked(of: person.id) else { return }
        _people[i] = person
    }

    private func indexUnlocked(of id: String) -> Int? {
        guard let i = indexById[id], _people.indices.contains(i), _people[i].id == id else { return nil }
        return i
    }

    private func reindexUnlocked() {
        indexById.removeAll(keepingCapacity: true)
        indexById.reserveCapacity(_people.count)
        for (i, person) in _people.enumerated() where indexById[person.id] == nil {
            indexById[person.id] = i
        }
    }

    private func publish() {
        lock.lock()
        if snapshotBatchDepth > 0 {
            snapshotDirty = true
            lock.unlock()
            return
        }
        lock.unlock()
        publishNow()
    }

    private func publishNow() {
        lock.lock()
        let next = _people.map { p in
            PersonRenderSnapshot(
                id: p.id,
                colorHex: p.colorHex,
                role: p.role,
                soldierType: p.resolvedSoldierType,
                row: p.row,
                col: p.col,
                facing: p.facing,
                moving: p.activity.isMoving || p.isFieldWorking,
                walkPhase: p.walkPhase,
                visible: p.isVisible,
                layer: p.layer,
                healthPercent: p.healthPercent
            )
        }
        snapshots = next
        lock.unlock()
    }
}
