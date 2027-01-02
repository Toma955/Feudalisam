//
//  MatchRenderFrame.swift
//  Feudalism
//
//  Kadar koji renderer čita s pozadinske niti. Glavna nit ga slaže iz živog stanja.
//

import Foundation
import CoreGraphics

struct MatchAttackMarkPose: Equatable {
    var row: Double
    var col: Double
    var y: CGFloat
}

/// Kopija stanja partije za jedan kadar. Ne drži živi niz `people`.
struct MatchRenderFrame {
    var isShowingMainMenu: Bool = true
    var isLevelReady: Bool = false
    var isQuickMatchPractice: Bool = false
    var camera: MapCameraSettings = MapCameraSettings()
    var pantryStockKey: String = ""
    var warehouseStockKey: String = ""
    var warehouseGoodsEpoch: Int = 0
    var markedKingFactionIds: Set<String> = []
    var seatSnapshots: [KingRenderSnapshot] = []
    var populationRings: [String: PopulationRingSnapshot] = [:]
    var peopleSnapshots: [PersonRenderSnapshot] = []
    var isUndergroundView: Bool = false
    var isMapEditorMode: Bool = false
    var gameMap: GameMap?
    var moveOrderMarker: MoveOrderMarker?
    var destinationSlots: [MoveDestinationSlot] = []
    var showClimb: Bool = false
    var climbCacheKey: String = ""
    var climbPoints: [ClimbAccessPoint] = []
    var attackPose: MatchAttackMarkPose?
    var rangeCircles: [RangeCircle] = []
    var combatShotEpoch: Int = 0
    var transportLines: [String: TransportLine] = [:]
    var oxenSnapshots: [OxRenderSnapshot] = []
    var editingTransportId: String?
    var warehouseLayouts: [String: WarehouseLayout] = [:]
    var warehouseStores: [Placement] = []
    var editingWarehouseRoute: WarehouseRouteEdit?
    var inspectedPlacementId: String?
    var buildingAlerts: [BuildingAlertSnapshot] = []
}

extension GameState {
    func copyMatchRenderFrame() -> MatchRenderFrame {
        matchRenderLock.lock()
        defer { matchRenderLock.unlock() }
        return matchRenderFrame
    }

    /// Složi kadar na glavnoj niti. Renderer ne čita žive nizove partije.
    func publishMatchRenderFrame() {
        let frame = buildMatchRenderFrame()
        matchRenderLock.lock()
        matchRenderFrame = frame
        matchRenderLock.unlock()
    }

    private func buildMatchRenderFrame() -> MatchRenderFrame {
        var frame = MatchRenderFrame()
        frame.isShowingMainMenu = isShowingMainMenu
        frame.isLevelReady = isLevelReady
        frame.isQuickMatchPractice = isQuickMatchPractice
        frame.camera = mapCameraSettings
        frame.pantryStockKey = AppleBasketShapes.stockKey(self)
        frame.warehouseStockKey = WarehouseStacks.stockKey(self)
        frame.warehouseGoodsEpoch = warehouseGoodsEpoch
        frame.markedKingFactionIds = Set(markedPeople.filter(\.isKing).compactMap { mark -> String? in
            let id = mark.id
            guard id.hasPrefix("king:") else { return nil }
            return String(id.dropFirst(5))
        })
        frame.seatSnapshots = realmSeats.copySnapshots()
        frame.populationRings = populationRing.copySnapshots()
        let markedIds = Set(markedPeople.map(\.id))
        frame.peopleSnapshots = people.copySnapshots().map { snap -> PersonRenderSnapshot in
            var copy = snap
            copy.marked = markedIds.contains(snap.id)
            if snap.layer == .surface {
                copy.walkElevation = Double(
                    CastleWalk.walkElevation(
                        state: self,
                        row: Int(snap.row.rounded()),
                        col: Int(snap.col.rounded())
                    )
                )
            }
            return copy
        }
        frame.isUndergroundView = isUndergroundView
        frame.isMapEditorMode = isMapEditorMode
        frame.gameMap = gameMap
        frame.moveOrderMarker = moveOrderMarker
        frame.destinationSlots = visibleMoveDestinationSlots()
        frame.showClimb = !isUndergroundView && markedPeople.contains { mark in
            if mark.isKing { return true }
            return people.person(id: mark.id)?.role == .soldier
        }
        frame.climbCacheKey = "\(mapLogic.surface.placements.count)_\(buildingStates.count)_\(placementsVersion)"
        if frame.showClimb {
            frame.climbPoints = CastleWalk.climbAccessPoints(state: self)
        }
        if let targetId = attackHoverTargetId, selectionHasBowSoldiers() {
            frame.attackPose = matchAttackMarkPose(targetId: targetId)
        }
        frame.rangeCircles = selectedRangeCircles()
        frame.combatShotEpoch = combatShotEpoch
        frame.transportLines = transportLines
        frame.oxenSnapshots = oxen.copySnapshots()
        frame.editingTransportId = editingTransportId
        frame.warehouseLayouts = warehouseLayouts
        frame.warehouseStores = mapLogic.allPlacements.map(\.placement).filter {
            StorageKind.of(buildingId: $0.objectId) != nil
        }
        frame.editingWarehouseRoute = editingWarehouseRoute
        frame.inspectedPlacementId = inspectedPlacementId
        frame.buildingAlerts = isMapEditorMode ? [] : buildingAlerts.copySnapshots()
        return frame
    }

    private func matchAttackMarkPose(targetId: String) -> MatchAttackMarkPose? {
        if targetId.hasPrefix("king:") {
            guard !isUndergroundView else { return nil }
            let factionId = String(targetId.dropFirst(5))
            guard let seat = seat(of: factionId), seat.kingAlive else { return nil }
            let ground = gameMap.vertexHeightAt(
                vertexRow: Int(seat.kingRow.rounded()),
                vertexCol: Int(seat.kingCol.rounded())
            )
            let elev = CastleWalk.walkElevation(
                state: self,
                row: Int(seat.kingRow.rounded()),
                col: Int(seat.kingCol.rounded())
            )
            return MatchAttackMarkPose(row: seat.kingRow, col: seat.kingCol, y: ground + elev)
        }
        guard let person = people.person(id: targetId),
              person.healthPercent > 0,
              person.isVisible,
              (person.layer == .underground) == isUndergroundView else { return nil }
        let y: CGFloat
        if person.layer == .underground {
            y = -Underground.depthMeters
        } else {
            let ground = gameMap.vertexHeightAt(
                vertexRow: Int(person.row.rounded()),
                vertexCol: Int(person.col.rounded())
            )
            let elev = CastleWalk.walkElevation(
                state: self,
                row: Int(person.row.rounded()),
                col: Int(person.col.rounded())
            )
            y = ground + elev
        }
        return MatchAttackMarkPose(row: person.row, col: person.col, y: y)
    }
}
