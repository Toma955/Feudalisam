//
//  CandleShop.swift
//  Feudalism
//
//  Stroj za vosak: med → vosak. Svijeće se rade na farmi cvijeća od voska.
//

import Foundation
import SceneKit
import AppKit

enum CandleShop: PlaceableSceneKitObject {
    static let objectId = "object_candle_shop"
    static let displayCode = "V"

    static var gameObject: GameObject {
        let d = ObjectDimensions.candleShop
        return GameObject(id: objectId, name: "Stroj za vosak", category: .hrana, width: d.cellWidth, height: d.cellHeight, displayCode: displayCode, modelAssetName: nil)
    }

    static func loadSceneKitNode(from bundle: Bundle = .main) -> SCNNode? {
        BuildingShapes.candleShop()
    }

    static func reapplyTexture(to node: SCNNode, bundle: Bundle = .main) -> Bool { true }
}
