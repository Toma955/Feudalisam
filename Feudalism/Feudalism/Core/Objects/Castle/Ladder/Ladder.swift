//
//  Ladder.swift
//  Feudalism
//
//  Ljestve: 1 ćelija, drvene, idu isključivo na zid. Vojnici se penju na vrh zida.
//

import Foundation
import AppKit
import SceneKit

enum Ladder: PlaceableSceneKitObject {
    static let objectId = "object_ladder"
    static let displayCode = "LJ"

    static var gameObject: GameObject {
        GameObject(
            id: objectId,
            name: "Ljestve",
            category: .dvorac,
            width: 1,
            height: 1,
            displayCode: displayCode,
            modelAssetName: nil
        )
    }

    private static var cellSize: CGFloat { MapScale.objectCubeWorldUnits }
    /// Zadana visina (veliki zid); pri postavljanju se skalira na zid.
    static var defaultHeight: CGFloat { MapScale.meters(ObjectDimensions.hugeWall.heightCells) }

    static func loadSceneKitNode(from bundle: Bundle = .main) -> SCNNode? {
        makeNode(height: defaultHeight)
    }

    static func makeNode(height: CGFloat) -> SCNNode {
        let root = SCNNode()
        root.name = "ladder"
        let h = max(1, height)
        let wood = NSColor(red: 0.52, green: 0.34, blue: 0.16, alpha: 1)
        let dark = NSColor(red: 0.32, green: 0.20, blue: 0.10, alpha: 1)
        let half = cellSize * 0.28
        let railW: CGFloat = 0.06
        let railD: CGFloat = 0.05
        // Dvije uspravne grede u sredini čvora; čvor se na zidu pomakne na vanjsku stranu.
        let zFace: CGFloat = 0
        for x in [-half, half] {
            let rail = SCNBox(width: railW, height: h, length: railD, chamferRadius: 0.008)
            rail.materials = [mat(wood)]
            let node = SCNNode(geometry: rail)
            node.position = SCNVector3(x, h * 0.5, zFace)
            root.addChildNode(node)
        }
        let rungCount = max(4, Int((h / 0.55).rounded()))
        for i in 0..<rungCount {
            let t = (CGFloat(i) + 0.5) / CGFloat(rungCount)
            let rung = SCNBox(width: half * 2 + 0.04, height: 0.045, length: 0.04, chamferRadius: 0.006)
            rung.materials = [mat(i.isMultiple(of: 2) ? wood : dark)]
            let node = SCNNode(geometry: rung)
            node.position = SCNVector3(0, t * h, zFace)
            root.addChildNode(node)
        }
        return root
    }

    static func reapplyTexture(to node: SCNNode, bundle: Bundle = .main) -> Bool {
        true
    }

    private static func mat(_ color: NSColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = color
        m.lightingModel = .blinn
        m.isDoubleSided = true
        return m
    }
}
