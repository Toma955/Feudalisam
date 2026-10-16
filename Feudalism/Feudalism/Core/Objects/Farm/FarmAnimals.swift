//
//  FarmAnimals.swift
//  Feudalism
//
//  Stoka: svinje, krave, ovce (i kokoš). Tor na zelenom ili štala 5×4 na tlu/pijesku.
//  Koza više nije u izborniku farme (stari saveovi i dalje mogu učitati object_goat).
//

import Foundation
import SceneKit
import AppKit

enum Pig: PlaceableSceneKitObject {
    static let objectId = "object_pig"
    static let displayCode = "SV"
    static var gameObject: GameObject {
        let d = ObjectDimensions.pig
        return GameObject(id: objectId, name: "Svinjac", category: .farme, width: d.cellWidth, height: d.cellHeight, displayCode: displayCode, modelAssetName: nil)
    }
    static func loadSceneKitNode(from bundle: Bundle = .main) -> SCNNode? {
        LivestockBarn.makeNode(objectId: objectId, asYard: true)
    }
    static func reapplyTexture(to node: SCNNode, bundle: Bundle = .main) -> Bool { true }
}

enum Cow: PlaceableSceneKitObject {
    static let objectId = "object_cow"
    static let displayCode = "KR"
    static var gameObject: GameObject {
        let d = ObjectDimensions.cow
        return GameObject(id: objectId, name: "Štala krava", category: .farme, width: d.cellWidth, height: d.cellHeight, displayCode: displayCode, modelAssetName: nil)
    }
    static func loadSceneKitNode(from bundle: Bundle = .main) -> SCNNode? {
        LivestockBarn.makeNode(objectId: objectId, asYard: true)
    }
    static func reapplyTexture(to node: SCNNode, bundle: Bundle = .main) -> Bool { true }
}

/// Zadržano za stare mape; nije u izborniku farme.
enum Goat: PlaceableSceneKitObject {
    static let objectId = "object_goat"
    static let displayCode = "KO"
    static var gameObject: GameObject {
        let d = ObjectDimensions.goat
        return GameObject(id: objectId, name: "Štala koza", category: .farme, width: d.cellWidth, height: d.cellHeight, displayCode: displayCode, modelAssetName: nil)
    }
    static func loadSceneKitNode(from bundle: Bundle = .main) -> SCNNode? {
        FarmYard.makeNode(name: "goat", field: NSColor(red: 0.72, green: 0.62, blue: 0.48, alpha: 1))
    }
    static func reapplyTexture(to node: SCNNode, bundle: Bundle = .main) -> Bool { true }
}

enum Sheep: PlaceableSceneKitObject {
    static let objectId = "object_sheep"
    static let displayCode = "OV"
    static var gameObject: GameObject {
        let d = ObjectDimensions.sheep
        return GameObject(id: objectId, name: "Tor", category: .farme, width: d.cellWidth, height: d.cellHeight, displayCode: displayCode, modelAssetName: nil)
    }
    static func loadSceneKitNode(from bundle: Bundle = .main) -> SCNNode? {
        LivestockBarn.makeNode(objectId: objectId, asYard: true)
    }
    static func reapplyTexture(to node: SCNNode, bundle: Bundle = .main) -> Bool { true }
}
