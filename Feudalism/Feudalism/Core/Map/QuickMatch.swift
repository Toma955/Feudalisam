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
