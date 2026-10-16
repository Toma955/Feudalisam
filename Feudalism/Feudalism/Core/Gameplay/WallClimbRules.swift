//
//  WallClimbRules.swift
//  Feudalism
//
//  Ljestve i stepenice: samo uz kameni zid (veliki ili mali).
//  Ljestve = 1 daska, na vanjskoj strani zida.
//  Stepenice = klik uz zid, vuči ravno dok zadnja skala ne dotakne tlo.
//

import Foundation
import CoreGraphics

enum WallClimbRules {
    /// Ortogonalno susjedni zid (veliki / mali).
    static func adjacentWall(row: Int, col: Int, map: GameMap) -> Placement? {
        let dirs = [(-1, 0), (1, 0), (0, -1), (0, 1)]
        for (dr, dc) in dirs {
            let coord = MapCoordinate(row: row + dr, col: col + dc)
            if let p = map.placement(at: coord),
               WallParent.isWall(objectId: p.objectId),
               !p.isDestroyed {
                return p
            }
        }
        return nil
    }

    /// Zid na samoj ćeliji (ljestve „na zidu”).
    static func wallOnCell(row: Int, col: Int, map: GameMap) -> Placement? {
        let coord = MapCoordinate(row: row, col: col)
        guard let p = map.placement(at: coord),
              WallParent.isWall(objectId: p.objectId),
              !p.isDestroyed else { return nil }
        return p
    }

    /// Zid za ljestve: prvo ćelija klika, inače susjed (klik često pogodi teren ispred zida).
    static func wallForLadder(row: Int, col: Int, map: GameMap) -> Placement? {
        wallOnCell(row: row, col: col, map: map) ?? adjacentWall(row: row, col: col, map: map)
    }

    /// Smjer od ćelije prema zidu (za rotaciju mreže). −Z modela gleda prema zidu.
    static func facingWallYaw(fromRow row: Int, col: Int, wall: Placement) -> CGFloat {
        let wr = wall.row
        let wc = wall.col
        let dr = wr - row
        let dc = wc - col
        if abs(dr) >= abs(dc) {
            // local −Z → world direction toward wall
            return dr > 0 ? .pi : 0
        }
        return dc > 0 ? -.pi / 2 : .pi / 2
    }

    /// Yaw tako da local −Z gleda prema van (slobodna strana zida) — za ljestve.
    static func outwardYaw(wallRow: Int, wallCol: Int, wallCells: Set<MapCoordinate>) -> CGFloat {
        let dirs: [(Int, Int, CGFloat)] = [
            (1, 0, .pi),
            (-1, 0, 0),
            (0, 1, -.pi / 2),
            (0, -1, .pi / 2)
        ]
        for (dr, dc, yaw) in dirs {
            if !wallCells.contains(MapCoordinate(row: wallRow + dr, col: wallCol + dc)) {
                return yaw
            }
        }
        return 0
    }

    /// Vanjski smjer (dr, dc) od zida prema praznoj strani / kliknutoj ćeliji.
    static func outwardDir(wallRow: Int, wallCol: Int, towardRow: Int, towardCol: Int) -> (Int, Int) {
        let dr = towardRow - wallRow
        let dc = towardCol - wallCol
        if abs(dr) >= abs(dc) {
            return (dr >= 0 ? 1 : -1, 0)
        }
        return (0, dc >= 0 ? 1 : -1)
    }

    static func outwardDir(wallRow: Int, wallCol: Int, wallCells: Set<MapCoordinate>) -> (Int, Int) {
        let dirs = [(1, 0), (-1, 0), (0, 1), (0, -1)]
        for (dr, dc) in dirs {
            if !wallCells.contains(MapCoordinate(row: wallRow + dr, col: wallCol + dc)) {
                return (dr, dc)
            }
        }
        return (1, 0)
    }

    static func adjacentSteps(row: Int, col: Int, map: GameMap) -> Bool {
        let dirs = [(-1, 0), (1, 0), (0, -1), (0, 1)]
        for (dr, dc) in dirs {
            if let p = map.placement(at: MapCoordinate(row: row + dr, col: col + dc)),
               p.objectId == Steps.objectId, !p.isDestroyed {
                return true
            }
        }
        return false
    }

    /// Broj skala = visina zida (6 mali / 10 veliki).
    static func stepCount(forWall objectId: String) -> Int {
        WallParent.wallHeightLevel(for: objectId) ?? ObjectDimensions.hugeWall.heightCells
    }

    static func climbHeight(forWall objectId: String) -> CGFloat {
        WallParent.wallHeightInUnits(for: objectId)
    }

    /// Cijena stepenica: 1 kamen po skali.
    static func stepsPrice(wallObjectId: String) -> Price {
        Price(stone: stepCount(forWall: wallObjectId))
    }

    /// Cijena ljestvi: 1 daska (drvo).
    static var ladderPrice: Price { Price(wood: 1) }

    static func isClimbAid(_ objectId: String) -> Bool {
        objectId == Steps.objectId || objectId == Ladder.objectId
    }

    /// Ćelije stepenica: od starta (uz zid) ravno van, točno `stepCount` polja.
    static func stairsRunCells(
        startRow: Int,
        startCol: Int,
        endRow: Int,
        endCol: Int,
        map: GameMap,
        rows: Int,
        cols: Int
    ) -> (cells: [(Int, Int)], wall: Placement, stepCount: Int)? {
        guard let wall = adjacentWall(row: startRow, col: startCol, map: map) else { return nil }
        let count = stepCount(forWall: wall.objectId)
        var (odr, odc) = outwardDir(wallRow: wall.row, wallCol: wall.col, towardRow: startRow, towardCol: startCol)
        // Ako je vučenje u smjeru osi, uskladi smjer s vučenjem.
        let dRow = endRow - startRow
        let dCol = endCol - startCol
        if abs(dRow) >= abs(dCol), dRow != 0 {
            odr = dRow > 0 ? 1 : -1
            odc = 0
        } else if dCol != 0 {
            odr = 0
            odc = dCol > 0 ? 1 : -1
        }
        // Start mora biti prva ćelija u tom smjeru od zida.
        let expectedStart = (wall.row + odr, wall.col + odc)
        let origin: (Int, Int)
        if startRow == expectedStart.0, startCol == expectedStart.1 {
            origin = (startRow, startCol)
        } else if abs(dRow) + abs(dCol) > 0 {
            origin = (startRow, startCol)
        } else {
            origin = expectedStart
        }
        var cells: [(Int, Int)] = []
        for i in 0..<count {
            let r = origin.0 + odr * i
            let c = origin.1 + odc * i
            guard r >= 0, c >= 0, r < rows, c < cols else { break }
            cells.append((r, c))
        }
        guard cells.count >= 2 else { return nil }
        return (cells, wall, count)
    }
}
