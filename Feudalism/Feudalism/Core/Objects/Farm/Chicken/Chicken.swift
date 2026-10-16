//
//  Chicken.swift
//  Feudalism
//
//  Privremeni placeholder: kokošinjac 1×1, visina 1. Kasnije zamijeniti stvarnim modelom.
//

import Foundation
import SceneKit
import AppKit

enum Chicken: PlaceableSceneKitObject {
    static let objectId = "object_chicken"
    static let displayCode = "C"

    static var gameObject: GameObject {
        let d = ObjectDimensions.chicken
        return GameObject(id: objectId, name: "Kokošinjac", category: .farme, width: d.cellWidth, height: d.cellHeight, displayCode: displayCode, modelAssetName: nil)
    }

    static func loadSceneKitNode(from bundle: Bundle = .main) -> SCNNode? {
        LivestockBarn.makeNode(objectId: objectId, asYard: true)
    }

    static func reapplyTexture(to node: SCNNode, bundle: Bundle = .main) -> Bool { true }
}
