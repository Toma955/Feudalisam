//
//  QuickMatch.swift
//  Feudalism
//
//  Brza partija za vježbu kretanja i borbe: prazna zemlja, dva starta, sve vrste vojnika za obje strane.
//

import Foundation

enum QuickMatch {
    static let mapSide = 200
    /// Obični strijelci po strani — puno ih je da se vidi pucanje u skupini.
    static let archersPerSide = 40
    /// Ostale vrste po strani, uključujući samostrijelce i kopljanike.
    static let soldiersPerOtherType = 20
    /// Širina postroja: svaki vojnik na svojoj ćeliji, kralj iza.
    static let formationColumns = 20

    /// 40 strijelaca i 20 vojnika svake ostale vrste iz kataloga `SoldierType`.
    static var practiceArmy: [SoldierType] {
        var army: [SoldierType] = []
        army.append(contentsOf: repeatElement(.archer, count: archersPerSide))
        for type in SoldierType.allCases where type != .archer {
            army.append(contentsOf: repeatElement(type, count: soldiersPerOtherType))
        }
        return army
    }

    static var soldiersPerSide: Int { practiceArmy.count }
    static let humanStart = MapCoordinate(row: 48, col: 48)
    static let aiStart = MapCoordinate(row: 152, col: 152)

    /// Doslovno prazna mapa: samo obična zemlja, bez vode, šume, kamena i građevina.
    static func makeEmptyEarthMap() -> GameMap {
        let map = GameMap(rows: mapSide, cols: mapSide)
        map.replaceLordStarts([
            1: humanStart,
            2: aiStart
        ])
        return map
    }
}

/// Koraci Brze partije: redoslijed i trajanje u `feudalism_log.txt`.
enum QuickMatchStartLog {
    static let prefix = "Brza partija:"
    private static let lock = NSLock()
    private static var beganAt: CFAbsoluteTime?
    private static var lastStepAt: CFAbsoluteTime?

    /// Dok scena čeka isLevelReady, podkoraci smiju pisati u isti start sat.
    private static var sceneWaitLogging = false

    static func beginClick() {
        let now = CFAbsoluteTimeGetCurrent()
        lock.lock()
        beganAt = now
        lastStepAt = now
        sceneWaitLogging = true
        lock.unlock()
        emit("click received (step 0.0 ms, total 0.0 ms)")
    }

    /// Test ili drugi ulaz bez gumba: sat krene ovdje, bez poruke o kliku.
    static func beginIfNeeded() {
        lock.lock()
        let missing = beganAt == nil
        let now = CFAbsoluteTimeGetCurrent()
        if missing {
            beganAt = now
            lastStepAt = now
        }
        lock.unlock()
    }

    static func log(_ message: String, stepStartedAt: CFAbsoluteTime? = nil) {
        beginIfNeeded()
        let now = CFAbsoluteTimeGetCurrent()
        lock.lock()
        let start = beganAt ?? now
        let previous = lastStepAt ?? start
        lastStepAt = now
        lock.unlock()
        let stepMs = (now - (stepStartedAt ?? previous)) * 1000
        let totalMs = (now - start) * 1000
        emit("\(message) (step \(format(stepMs)) ms, total \(format(totalMs)) ms)")
    }

    static func beginSceneWait() {
        lock.lock()
        sceneWaitLogging = true
        lock.unlock()
    }

    /// Podkorak scene. Piše samo dok traje čekanje grafike nakon klika.
    static func logSceneWait(_ message: String, stepStartedAt: CFAbsoluteTime? = nil) {
        lock.lock()
        let active = sceneWaitLogging
        lock.unlock()
        guard active else { return }
        log(message, stepStartedAt: stepStartedAt)
    }

    static func endSceneWait() {
        lock.lock()
        sceneWaitLogging = false
        lock.unlock()
    }

    /// Kratki zapis izvan start sata, i dalje s prefiksom Brza partija.
    static func note(_ message: String) {
        emit(message)
    }

    static func now() -> CFAbsoluteTime {
        CFAbsoluteTimeGetCurrent()
    }

    private static func emit(_ message: String) {
        FeudalismLog.log("\(prefix) \(message)")
    }

    private static func format(_ ms: Double) -> String {
        String(format: "%.1f", ms)
    }
}
