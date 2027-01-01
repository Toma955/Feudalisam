//
//  PeopleRuntime.swift
//  Feudalism
//
//  Kretanje osoba u vremenu igre (1 s = 1 potez). Grafika ih pomiče glatko 20× u sekundi,
//  simulator jednom po potezu – logika je ista, scena samo čita snapshot.
//

import Foundation

final class PeopleRuntime {
    private(set) var people: [Person] = []
    private var snapshots: [PersonRenderSnapshot] = []
    private var indexById: [String: Int] = [:]
    private let lock = NSLock()
    private var snapshotBatchDepth = 0
    private var snapshotDirty = false
    private var timer: Timer?
    /// Ćelija po sekundi igre.
    static let speedCellsPerSecond = 1.2
    /// Javlja kad osoba stigne na cilj (npr. radnik uđe u građevinu).
    var onArrive: ((Person) -> Void)?
    /// Svaki korak hoda (grafika 20×/s), i kad nitko ne hoda — npr. let strelice.
    var onAdvance: ((Double) -> Void)?
    /// Put od-do po mapi; nil = ravno (bez mape).
    var findPath: ((Person, PathPoint, PathPoint) -> [PathPoint]?)?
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
        people = []
        reindex()
        publish()
    }

    func restore(_ list: [Person]) {
        people = list
        reindex()
        publish()
    }

    func add(_ person: Person) {
        people.append(person)
        reindex()
        publish()
    }

    func update(id: String, _ change: (inout Person) -> Void) {
        guard let i = indexById[id], people.indices.contains(i), people[i].id == id else { return }
        change(&people[i])
        publish()
    }

    func remove(id: String) {
        people.removeAll { $0.id == id }
        reindex()
        publish()
    }

    func remove(where shouldRemove: (Person) -> Bool) {
        people.removeAll(where: shouldRemove)
        reindex()
        publish()
    }

    func person(id: String) -> Person? {
        guard let i = indexById[id], people.indices.contains(i) else { return nil }
        let person = people[i]
        return person.id == id ? person : people.first { $0.id == id }
    }

    /// Više izmjena zdravlja objavi jedan snapshot, ne jedan po vojniku.
    func beginSnapshotBatch() {
        snapshotBatchDepth += 1
    }

    func endSnapshotBatch() {
        snapshotBatchDepth = max(0, snapshotBatchDepth - 1)
        if snapshotBatchDepth == 0, snapshotDirty {
            snapshotDirty = false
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

    /// Koliko novih puteva smije složiti jedan korak. Cijela vojska odjednom drži glavnu nit.
    static let newPathsPerAdvance = 80

    /// Pomakni sve osobe za `dt` sekundi igre.
    func advance(dt: Double) {
        var arrived: [Person] = []
        var changed = false
        var newPaths = 0
        // Grafika ide 20× u sekundi; simulator jednom po potezu mora složiti sve puteve odjednom.
        let pathBudget = dt >= 0.25 ? Int.max : Self.newPathsPerAdvance
        for i in people.indices where people[i].activity.isMoving && people[i].healthPercent > 0 {
            let target = PathPoint(row: people[i].targetRow, col: people[i].targetCol, layer: people[i].targetLayer)
            if people[i].pathTarget != target || people[i].pathVersion != mapVersion {
                if newPaths >= pathBudget {
                    continue
                }
                newPaths += 1
                let start = PathPoint(row: people[i].row, col: people[i].col, layer: people[i].layer)
                let routed = findPath?(people[i], start, target)
                if let routed, !routed.isEmpty {
                    people[i].waypoints = routed
                    people[i].pathBlocked = false
                } else {
                    // Nema puta (npr. preko rijeke/mora) — ne idi ravno kroz vodu.
                    people[i].waypoints = nil
                    people[i].pathBlocked = true
                }
                people[i].pathTarget = target
                people[i].pathVersion = mapVersion
            }
            if people[i].pathBlocked == true { continue }
            let next = people[i].waypoints?.first ?? target
            let dRow = next.row - people[i].row
            let dCol = next.col - people[i].col
            let distance = hypot(dRow, dCol)
            let step = Self.speedCellsPerSecond * people[i].speedFactor * dt
            if people[i].layer != next.layer, distance <= 0.05 || distance <= step {
                people[i].layer = next.layer
                people[i].row = next.row
                people[i].col = next.col
                if (people[i].waypoints?.count ?? 0) > 1 {
                    people[i].waypoints?.removeFirst()
                    changed = true
                    continue
                }
            }
            if distance <= step, (people[i].waypoints?.count ?? 0) > 1 {
                people[i].row = next.row
                people[i].col = next.col
                people[i].layer = next.layer
                people[i].waypoints?.removeFirst()
                changed = true
                continue
            }
            if distance <= step {
                people[i].waypoints = nil
                people[i].row = people[i].targetRow
                people[i].col = people[i].targetCol
                people[i].layer = people[i].targetLayer
                switch people[i].activity {
                case .walkingToWork(let id): people[i].activity = .working(placementId: id)
                case .returningToFire: people[i].activity = .atFire
                case .returningToWork(let id): people[i].activity = .working(placementId: id)
                case .walkingToTree(let hut, let tree): people[i].activity = .chopping(hutId: hut, treeId: tree)
                case .haulingLog(let hut, _): people[i].activity = .working(placementId: hut)
                case .walkingToField(let id, let task): people[i].activity = .workingField(placementId: id, task: task)
                case .soldierMoving: people[i].activity = .soldierIdle
                default: break
                }
                arrived.append(people[i])
            } else {
                people[i].row += dRow / distance * step
                people[i].col += dCol / distance * step
                people[i].facing = atan2(dCol, dRow)
                people[i].walkPhase += dt * 7.5
            }
            changed = true
        }
        if changed { publish() }
        for person in arrived { onArrive?(person) }
        onAdvance?(dt)
    }

    private func reindex() {
        indexById.removeAll(keepingCapacity: true)
        indexById.reserveCapacity(people.count)
        for (i, person) in people.enumerated() where indexById[person.id] == nil {
            indexById[person.id] = i
        }
    }

    private func publish() {
        if snapshotBatchDepth > 0 {
            snapshotDirty = true
            return
        }
        publishNow()
    }

    private func publishNow() {
        let next = people.map { p in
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
        lock.lock()
        snapshots = next
        lock.unlock()
    }
}
