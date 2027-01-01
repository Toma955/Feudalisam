//
//  Reed.swift
//  Feudalism
//
//  Trstika: uski snop tankih stabljika, visina malo iznad trave. 1×1. Samo rub močvare.
//

import Foundation
import SceneKit
import AppKit

enum Reed: PlaceableSceneKitObject {
    static let objectId = "object_reed"
    static let displayCode = "TR"
    /// Malo više od 3D trave (0.18–0.36 m). Katalog heightCells ostaje cijeli metar.
    static let visualHeight: CGFloat = 0.50

    static var gameObject: GameObject {
        let d = ObjectDimensions.reed
        return GameObject(id: objectId, name: "Trstika", category: .ukrasi, width: d.cellWidth, height: d.cellHeight, displayCode: displayCode, modelAssetName: nil)
    }

    static func loadSceneKitNode(from bundle: Bundle = .main) -> SCNNode? {
        let container = SCNNode()
        container.name = "reed"
        let height = visualHeight
        let unit = height / 0.50

        let stemDark = HarvestTrees.material(NSColor(red: 0.28, green: 0.42, blue: 0.16, alpha: 1))
        let stemMid = HarvestTrees.material(NSColor(red: 0.38, green: 0.52, blue: 0.18, alpha: 1))
        let stemLight = HarvestTrees.material(NSColor(red: 0.48, green: 0.58, blue: 0.22, alpha: 1))
        let head = HarvestTrees.material(NSColor(red: 0.42, green: 0.28, blue: 0.12, alpha: 1))

        // Raspon ~0.9 m da scale na 1×1 ćeliju ne poveća visinu.
        let stems: [(x: CGFloat, z: CGFloat, h: CGFloat, r: CGFloat, lean: CGFloat, yaw: CGFloat, mat: SCNMaterial, head: Bool)] = [
            (0.00, 0.00, 0.48, 0.012, 0.03, 0.2, stemMid, true),
            (0.28, 0.14, 0.44, 0.011, 0.08, 1.1, stemDark, true),
            (-0.26, 0.16, 0.46, 0.011, 0.06, 2.4, stemLight, false),
            (0.18, -0.28, 0.42, 0.010, 0.09, 3.5, stemMid, true),
            (-0.22, -0.24, 0.45, 0.011, 0.05, 4.2, stemDark, false),
            (0.40, -0.06, 0.40, 0.010, 0.10, 5.0, stemLight, true),
            (-0.38, 0.04, 0.43, 0.010, 0.07, 0.7, stemMid, false),
        ]
        for stem in stems {
            let geo = SCNCylinder(radius: stem.r * unit, height: stem.h * unit)
            geo.radialSegmentCount = 5
            geo.materials = [stem.mat]
            let node = SCNNode(geometry: geo)
            node.position = SCNVector3(stem.x * unit, stem.h * unit / 2, stem.z * unit)
            node.eulerAngles.z = stem.lean
            node.eulerAngles.y = stem.yaw
            container.addChildNode(node)

            if stem.head {
                let spike = SCNCapsule(capRadius: 0.016 * unit, height: 0.07 * unit)
                spike.materials = [head]
                let spikeNode = SCNNode(geometry: spike)
                spikeNode.position = SCNVector3(stem.x * unit, stem.h * unit + 0.02 * unit, stem.z * unit)
                spikeNode.eulerAngles.z = stem.lean
                container.addChildNode(spikeNode)
            }
        }
        return container
    }

    static func reapplyTexture(to node: SCNNode, bundle: Bundle = .main) -> Bool { true }
}
