//
//  CastleWalk.swift
//  Feudalism
//
//  Hodanje po dvoru: kule (ulaz / prolaz), vrh zida (preko ljestvi / stepenica / kule / vrata).
//

import Foundation
import CoreGraphics

/// Način prolaza kroz kulu.
enum TowerPassageMode: String, Codable, Equatable, CaseIterable {
    case ulaz
    case prolaz

    var displayName: String {
        switch self {
        case .ulaz: return "Vrata"
        case .prolaz: return "Prolaz"
        }
    }

    /// Cijena prelaska na ovaj način (kamen).
    static let upgradePrice = Price(stone: 5)
}

/// Točka penjanja na zid (prikaz strelice kad su vojnici označeni).
struct ClimbAccessPoint: Equatable, Hashable {
    var row: Int
    var col: Int
    /// Visina strelice iznad tla (vrh zida / kule).
    var elevation: CGFloat
}

enum CastleWalk {
    static var hugeWallWalkHeight: CGFloat { WallParent.wallHeightInUnits(for: HugeWall.objectId) }

    /// Visina krova dvorca iznad tla (8 m). Kocka nije Placement, pa je ovo poseban slučaj.
    static var castleRoofWalkHeight: CGFloat { MapScale.meters(ObjectDimensions.castle.heightCells) }

    static func isCastleRoof(state: GameState, row: Int, col: Int) -> Bool {
        state.realmSeats.surfaceCastleContains(row: row, col: col)
    }

    static func isCastleWalkCell(objectId: String) -> Bool {
        WallParent.isWall(objectId: objectId)
            || WallClimbRules.isClimbAid(objectId)
            || TowerKind.isTower(objectId)
            || objectId == Gates.objectId
    }

    /// Ćelija na kojoj vojnik stoji „gore” (zid / kula).
    static func isElevated(objectId: String) -> Bool {
        WallParent.isWall(objectId: objectId) || TowerKind.isTower(objectId)
    }

    static func allowsSoldierStand(objectId: String) -> Bool {
        isCastleWalkCell(objectId: objectId)
    }

    static func pathCost(
        state: GameState,
        role: PersonRole,
        layer: MapLayer,
        row: Int,
        col: Int
    ) -> PathCellCost {
        pathCost(
            logic: state.mapLogic,
            buildingStates: state.buildingStates,
            role: role,
            layer: layer,
            row: row,
            col: col
        )
    }

    static func pathCost(
        logic: MapLogic,
        buildingStates: [String: BuildingState],
        role: PersonRole,
        layer: MapLayer,
        row: Int,
        col: Int
    ) -> PathCellCost {
        guard layer == .surface else { return .default }
        guard let placement = logic.surface.placement(row: row, col: col) else {
            return .default
        }
        let id = placement.objectId

        if WallParent.isWall(objectId: id) {
            // Vrh zida: vojnici hodaju cijelom krunom; ulaz s tla samo preko penjanja (vidi canStep).
            return role == .soldier ? .walkable(1.0) : .blocked
        }
        if id == Steps.objectId || id == Ladder.objectId {
            return role == .soldier ? .walkable(1.15) : .blocked
        }
        if TowerKind.isTower(id) {
            let mode = buildingStates[placement.id]?.towerPassage ?? .ulaz
            switch mode {
            case .prolaz: return .walkable(1.0)
            case .ulaz: return role == .soldier ? .walkable(1.05) : .blocked
            }
        }
        if id == Gates.objectId {
            return .default
        }
        return .default
    }

    /// Smije li osoba preći s (from) na (to). Sprječava penjanje na zid bez ljestvi/stepenica/kule/vrata.
    static func canStep(
        state: GameState,
        role: PersonRole,
        layer: MapLayer,
        fromRow: Int,
        fromCol: Int,
        toRow: Int,
        toCol: Int,
        mounted: Bool = false
    ) -> Bool {
        canStep(
            logic: state.mapLogic,
            gameMap: state.gameMap,
            buildingStates: state.buildingStates,
            role: role,
            layer: layer,
            fromRow: fromRow,
            fromCol: fromCol,
            toRow: toRow,
            toCol: toCol,
            mounted: mounted,
            seats: state.realmSeats.seats
        )
    }

    static func canStep(
        logic: MapLogic,
        gameMap: GameMap,
        buildingStates: [String: BuildingState],
        role: PersonRole,
        layer: MapLayer,
        fromRow: Int,
        fromCol: Int,
        toRow: Int,
        toCol: Int,
        mounted: Bool = false,
        seats: [RealmSeat] = []
    ) -> Bool {
        guard layer == .surface else { return true }
        let fromRoof = seats.contains { $0.castleContains(row: fromRow, col: fromCol) }
        let toRoof = seats.contains { $0.castleContains(row: toRow, col: toCol) }
        if mounted, toRoof { return false }
        // Gola kocka: pješak, radnik, seljak i kralj stanu s tla na rub i krov bez stepenica.
        if fromRoof != toRoof { return !mounted }
        guard role == .soldier else { return true }
        let fromElev = isElevatedAt(logic: logic, row: fromRow, col: fromCol)
        let toElev = isElevatedAt(logic: logic, row: toRow, col: toCol)
        if fromElev == toElev { return true }
        // Prijelaz tlo ↔ vrh samo na točki penjanja.
        return isClimbAccess(logic: logic, gameMap: gameMap, buildingStates: buildingStates, row: fromRow, col: fromCol)
            || isClimbAccess(logic: logic, gameMap: gameMap, buildingStates: buildingStates, row: toRow, col: toCol)
    }

    static func isElevatedAt(state: GameState, row: Int, col: Int) -> Bool {
        isElevatedAt(logic: state.mapLogic, row: row, col: col)
    }

    static func isElevatedAt(logic: MapLogic, row: Int, col: Int) -> Bool {
        guard let p = logic.surface.placement(row: row, col: col) else { return false }
        return isElevated(objectId: p.objectId)
    }

    /// Ljestve na zidu, stepenice, kula (ulaz/prolaz), ili vrata uz zid.
    static func isClimbAccess(state: GameState, row: Int, col: Int) -> Bool {
        isClimbAccess(
            logic: state.mapLogic,
            gameMap: state.gameMap,
            buildingStates: state.buildingStates,
            row: row,
            col: col
        )
    }

    static func isClimbAccess(
        logic: MapLogic,
        gameMap: GameMap,
        buildingStates: [String: BuildingState],
        row: Int,
        col: Int
    ) -> Bool {
        guard let placement = logic.surface.placement(row: row, col: col) else { return false }
        let id = placement.objectId

        if WallParent.isWall(objectId: id) {
            // Ljestve na zidu ili stepenice uz zid — ulaz na krunu.
            if buildingStates[placement.id]?.hasLadder == true { return true }
            if WallClimbRules.adjacentSteps(row: row, col: col, map: gameMap) { return true }
            return false
        }
        if id == Steps.objectId || id == Ladder.objectId {
            return true
        }
        if TowerKind.isTower(id) {
            // Ulaz i prolaz: vojnici se penju na vrh / zid kroz kulu.
            return true
        }
        if id == Gates.objectId {
            return WallClimbRules.adjacentWall(row: row, col: col, map: gameMap) != nil
        }
        return false
    }

    /// Sve točke penjanja za prikaz strelica (kad su vojnici označeni).
    /// Brzo: samo kandidati (ljestve / stepenice / kule / vrata), ne svi zidovi.
    static func climbAccessPoints(state: GameState) -> [ClimbAccessPoint] {
        var points: [ClimbAccessPoint] = []
        var seen = Set<MapCoordinate>()
        let map = state.gameMap
        for placement in state.mapLogic.surface.placements where !placement.isDestroyed {
            let id = placement.objectId
            let cells: [(Int, Int)]
            if WallParent.isWall(objectId: id) {
                // Samo zidovi s ljestvama — susjedne stepenice pokrivaju Steps placement.
                guard state.buildingStates[placement.id]?.hasLadder == true else { continue }
                cells = [(placement.row, placement.col)]
            } else if id == Steps.objectId || TowerKind.isTower(id) {
                cells = footprintCells(placement)
            } else if id == Gates.objectId {
                guard WallClimbRules.adjacentWall(row: placement.row, col: placement.col, map: map) != nil
                        || WallClimbRules.adjacentWall(row: placement.row + max(0, placement.height - 1), col: placement.col + max(0, placement.width - 1), map: map) != nil
                else { continue }
                cells = footprintCells(placement)
            } else {
                continue
            }
            for (r, c) in cells {
                guard isClimbAccess(state: state, row: r, col: c) else { continue }
                let coord = MapCoordinate(row: r, col: c)
                guard seen.insert(coord).inserted else { continue }
                let elev = walkElevation(state: state, row: r, col: c)
                let arrowY = elev > 0.1 ? elev : max(arrowHintElevation(state: state, row: r, col: c), 1.2)
                points.append(ClimbAccessPoint(row: r, col: c, elevation: arrowY))
            }
        }
        return points
    }

    private static func arrowHintElevation(state: GameState, row: Int, col: Int) -> CGFloat {
        if let wall = adjacentWall(state: state, row: row, col: col) {
            return WallParent.wallHeightInUnits(for: wall.objectId)
        }
        return hugeWallWalkHeight
    }

    private static func footprintCells(_ p: Placement) -> [(Int, Int)] {
        var cells: [(Int, Int)] = []
        for r in p.row..<(p.row + max(1, p.height)) {
            for c in p.col..<(p.col + max(1, p.width)) {
                cells.append((r, c))
            }
        }
        return cells
    }

    private static func adjacentWall(state: GameState, row: Int, col: Int) -> Placement? {
        WallClimbRules.adjacentWall(row: row, col: col, map: state.gameMap)
    }

    static func walkElevation(state: GameState, row: Int, col: Int) -> CGFloat {
        if isCastleRoof(state: state, row: row, col: col) {
            return castleRoofWalkHeight
        }
        guard let placement = state.mapLogic.surface.placement(row: row, col: col) else {
            return 0
        }
        return walkElevation(state: state, placement: placement, row: row, col: col)
    }

    static func walkElevation(state: GameState, placement: Placement, row: Int, col: Int) -> CGFloat {
        let id = placement.objectId
        if WallParent.isWall(objectId: id) {
            return WallParent.wallHeightInUnits(for: id)
        }
        if let kind = TowerKind.kind(for: id) {
            return kind.walkTopHeight
        }
        if id == Steps.objectId {
            let st = state.buildingStates[placement.id]
            let total = st?.climbStepCount ?? Steps.defaultStepCount
            let index = st?.climbStepIndex ?? 0
            let wallH = MapScale.meters(total)
            return Steps.walkHeight(index: index, total: total, climbHeight: wallH)
        }
        if id == Ladder.objectId {
            return nearestWallHeight(state: state, row: row, col: col) ?? hugeWallWalkHeight
        }
        if id == Gates.objectId, adjacentWall(state: state, row: row, col: col) != nil {
            // Na vratima uz zid: tlo; penjanje je prijelaz na zid.
            return 0
        }
        return 0
    }

    private static func climbProgress(state: GameState, row: Int, col: Int) -> CGFloat {
        var best: CGFloat = 0.35
        for dr in -2...2 {
            for dc in -2...2 where !(dr == 0 && dc == 0) {
                guard let p = state.mapLogic.surface.placement(row: row + dr, col: col + dc),
                      WallParent.isWall(objectId: p.objectId) else { continue }
                let dist = hypot(CGFloat(dr), CGFloat(dc))
                let progress = max(0, min(1, 1 - (dist - 1) / 2))
                best = max(best, progress)
            }
        }
        return best
    }

    private static func nearestWallHeight(state: GameState, row: Int, col: Int) -> CGFloat? {
        var best: (dist: Int, h: CGFloat)?
        for dr in -3...3 {
            for dc in -3...3 {
                guard let p = state.mapLogic.surface.placement(row: row + dr, col: col + dc),
                      WallParent.isWall(objectId: p.objectId) else { continue }
                let dist = max(abs(dr), abs(dc))
                let h = WallParent.wallHeightInUnits(for: p.objectId)
                if best == nil || dist < best!.dist {
                    best = (dist, h)
                }
            }
        }
        return best?.h
    }
}

enum PathCellCost {
    case `default`
    case blocked
    case walkable(Double)
}
