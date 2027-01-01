//
//  Willow.swift
//  Feudalism
//
//  Vrba: nagnuto deblo, spuštene grane i duge viseće rese lišća. Bez okrugle krošnje.
//  2×2, ~8 m. Obala rijeke i jezera.
//

import Foundation
import SceneKit
import AppKit

enum Willow: PlaceableSceneKitObject {
    static let objectId = "object_willow"
    static let displayCode = "VR"

    static var gameObject: GameObject {
        let d = ObjectDimensions.willow
        return GameObject(id: objectId, name: "Vrba", category: .ukrasi, width: d.cellWidth, height: d.cellHeight, displayCode: displayCode, modelAssetName: nil)
    }

    static func loadSceneKitNode(from bundle: Bundle = .main) -> SCNNode? {
        let container = SCNNode()
        container.name = "willow"
        let height = PlaceholderBox.heightCells(ObjectDimensions.willow.heightCells)
        let unit = height / 8

        let bark = HarvestTrees.material(NSColor(red: 0.38, green: 0.30, blue: 0.18, alpha: 1))
        let dark = HarvestTrees.material(NSColor(red: 0.36, green: 0.52, blue: 0.18, alpha: 1))
        let mid = HarvestTrees.material(NSColor(red: 0.48, green: 0.62, blue: 0.22, alpha: 1))
        let light = HarvestTrees.material(NSColor(red: 0.58, green: 0.70, blue: 0.28, alpha: 1))
        let mats = [dark, mid, light]

        let flare = SCNCone(topRadius: 0.22 * unit, bottomRadius: 0.40 * unit, height: 0.42 * unit)
        flare.radialSegmentCount = 10
        flare.materials = [bark]
        let flareNode = SCNNode(geometry: flare)
        flareNode.position = SCNVector3(0, 0.21 * unit, 0)
        container.addChildNode(flareNode)

        let trunkHeight = 3.6 * unit
        let trunk = SCNCone(topRadius: 0.12 * unit, bottomRadius: 0.24 * unit, height: trunkHeight)
        trunk.radialSegmentCount = 10
        trunk.materials = [bark]
        let trunkNode = SCNNode(geometry: trunk)
        trunkNode.position = SCNVector3(0.10 * unit, 0.36 * unit + trunkHeight / 2, 0)
        trunkNode.eulerAngles.z = 0.14
        container.addChildNode(trunkNode)

        let branches: [(y: CGFloat, yaw: CGFloat, tilt: CGFloat, length: CGFloat)] = [
            (2.8, 0.15, 1.22, 2.15),
            (3.1, 0.95, 1.12, 2.30),
            (3.4, 1.75, 1.28, 2.05),
            (3.6, 2.55, 1.08, 2.25),
            (3.8, 3.35, 1.20, 2.10),
            (3.9, 4.15, 1.05, 2.20),
            (4.0, 4.95, 1.18, 2.00),
            (4.1, 5.75, 1.10, 2.15),
        ]
        for (index, branch) in branches.enumerated() {
            let geo = SCNCylinder(radius: 0.045 * unit, height: branch.length * unit)
            geo.radialSegmentCount = 6
            geo.materials = [bark]
            let node = SCNNode(geometry: geo)
            node.pivot = SCNMatrix4MakeTranslation(0, -branch.length * unit / 2, 0)
            let pivot = SCNNode()
            pivot.position = SCNVector3(0.08 * unit, branch.y * unit, 0)
            pivot.eulerAngles.y = branch.yaw
            node.eulerAngles.z = branch.tilt
            pivot.addChildNode(node)
            container.addChildNode(pivot)

            let strandCount = 8
            for s in 0..<strandCount {
                let t = CGFloat(s) / CGFloat(max(1, strandCount - 1))
                let along = branch.length * (0.28 + t * 0.70)
                // Ista rotacija kao grana: tilt oko Z, zatim yaw oko Y.
                let localX = -along * sin(branch.tilt)
                let localY = along * cos(branch.tilt)
                let yaw = branch.yaw
                let spread = (t - 0.5) * 0.42
                let x = 0.08 + localX * cos(yaw) + spread * sin(yaw)
                let y = branch.y + localY
                let z = -localX * sin(yaw) + spread * cos(yaw)
                let hang = 2.6 + CGFloat((index * 3 + s) % 6) * 0.32
                addStrand(
                    to: container,
                    x: x * unit,
                    y: y * unit,
                    z: z * unit,
                    length: hang * unit,
                    unit: unit,
                    yaw: yaw + spread,
                    mat: mats[(index + s) % mats.count]
                )
            }
        }

        return container
    }

    /// Tanka viseća resa lišća, bez mase krošnje.
    private static func addStrand(
        to container: SCNNode,
        x: CGFloat,
        y: CGFloat,
        z: CGFloat,
        length: CGFloat,
        unit: CGFloat,
        yaw: CGFloat,
        mat: SCNMaterial
    ) {
        let strand = SCNBox(
            width: 0.055 * unit,
            height: length,
            length: 0.018 * unit,
            chamferRadius: 0.006 * unit
        )
        strand.materials = [mat]
        let node = SCNNode(geometry: strand)
        node.position = SCNVector3(x, y - length / 2, z)
        node.eulerAngles.y = yaw
        node.eulerAngles.z = 0.05
        container.addChildNode(node)
    }

    static func reapplyTexture(to node: SCNNode, bundle: Bundle = .main) -> Bool { true }
}
