//
//  LivestockBarn.swift
//  Feudalism
//
//  Životinjske farme (svinja, krava, ovca, kokoš):
//  - na travi / plodnoj → tor 5×5 kao ostale farme (veći kapacitet),
//  - na običnom tlu / pijesku → štala 5×4 kao staja za konje.
//

import Foundation
import SceneKit
import AppKit

enum LivestockBarn {
    static let objectIds: Set<String> = [
        Pig.objectId, Cow.objectId, Sheep.objectId, Chicken.objectId
    ]

    static var yard: ObjectDimension { ObjectDimensions.farmYard }
    static var stable: ObjectDimension { ObjectDimensions.livestockStable }

    /// Tor: trava i plodna (zelena).
    static let yardSurfaces: Set<PovrsinaType> = [.trava, .plodna]
    /// Štala: obično tlo i pijesak.
    static let stableSurfaces: Set<PovrsinaType> = [.tlo, .pustinja]

    static func isLivestock(_ objectId: String) -> Bool {
        objectIds.contains(objectId)
    }

    /// Max stada u štali (manji oblik). Tor = 2×.
    static func maxHerd(objectId: String, asYard: Bool) -> Int {
        let stableMax: Int
        switch objectId {
        case Cow.objectId: stableMax = 4
        case Pig.objectId, Sheep.objectId: stableMax = 8
        case Chicken.objectId: stableMax = 20
        default: stableMax = 4
        }
        return asYard ? stableMax * 2 : stableMax
    }

    /// Konji u staji za konje.
    static let maxHorses = 4

    static func accent(for objectId: String) -> NSColor {
        switch objectId {
        case Pig.objectId: return NSColor(red: 0.78, green: 0.48, blue: 0.42, alpha: 1)
        case Cow.objectId: return NSColor(red: 0.55, green: 0.38, blue: 0.28, alpha: 1)
        case Sheep.objectId: return NSColor(red: 0.82, green: 0.80, blue: 0.72, alpha: 1)
        case Chicken.objectId: return NSColor(red: 0.90, green: 0.75, blue: 0.40, alpha: 1)
        default: return NSColor(red: 0.55, green: 0.38, blue: 0.24, alpha: 1)
        }
    }

    static func nodeName(for objectId: String) -> String {
        switch objectId {
        case Pig.objectId: return "pig"
        case Cow.objectId: return "cow"
        case Sheep.objectId: return "sheep"
        case Chicken.objectId: return "chicken"
        default: return "livestock"
        }
    }

    /// true = tlocrt je tor 5×5 (zelena podloga).
    static func isYardFootprint(width: Int, height: Int) -> Bool {
        width >= yard.cellWidth && height >= yard.cellHeight
    }

    static func makeNode(objectId: String, asYard: Bool) -> SCNNode {
        let name = nodeName(for: objectId)
        let color = accent(for: objectId)
        if asYard {
            return FarmYard.makeNode(name: name, field: color)
        }
        return makeStableNode(name: name, accent: color)
    }

    /// Kockasta štala u dimenzijama staja za konje (5×4).
    private static func makeStableNode(name: String, accent: NSColor) -> SCNNode {
        let root = BuildingShapes.stable()
        root.name = name
        let wall = accent.blended(withFraction: 0.35, of: NSColor(red: 0.45, green: 0.32, blue: 0.20, alpha: 1)) ?? accent
        tintWood(root, wall: wall, roof: NSColor(red: 0.42, green: 0.28, blue: 0.14, alpha: 1))
        return root
    }

    private static func tintWood(_ node: SCNNode, wall: NSColor, roof: NSColor) {
        if let geo = node.geometry {
            for mat in geo.materials {
                guard let current = mat.diffuse.contents as? NSColor else { continue }
                let brightness = (current.redComponent + current.greenComponent + current.blueComponent) / 3
                if brightness < 0.35 {
                    mat.diffuse.contents = roof
                } else if brightness < 0.72 {
                    mat.diffuse.contents = wall
                }
            }
        }
        node.childNodes.forEach { tintWood($0, wall: wall, roof: roof) }
    }
}
