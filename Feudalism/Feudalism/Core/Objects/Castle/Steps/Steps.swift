//
//  Steps.swift
//  Feudalism
//
//  Kamene stepenice: klik uz zid, vuči ravno — skale se spuštaju dok zadnja
//  ne dotakne tlo. 1 kamen po skali.
//

import Foundation
import AppKit
import SceneKit

enum Steps: PlaceableSceneKitObject {
    static let objectId = "object_steps"
    static let displayCode = "S"

    static let defaultStepCount = ObjectDimensions.hugeWall.heightCells
    static var defaultClimbHeight: CGFloat { MapScale.meters(defaultStepCount) }

    static var gameObject: GameObject {
        GameObject(
            id: objectId,
            name: "Stepenice",
            category: .dvorac,
            width: 1,
            height: 1,
            displayCode: displayCode,
            modelAssetName: nil
        )
    }

    private static var cellSize: CGFloat { MapScale.objectCubeWorldUnits }

    static func loadSceneKitNode(from bundle: Bundle = .main) -> SCNNode? {
        makeNode(stepCount: defaultStepCount, climbHeight: defaultClimbHeight)
    }

    /// Cijeli niz u jednoj ćeliji (ghost / katalog). −Z = vrh (zid), +Z = dno.
    static func makeNode(stepCount: Int, climbHeight: CGFloat) -> SCNNode {
        let container = SCNNode()
        container.name = "steps"
        let n = max(2, stepCount)
        let totalH = max(1, climbHeight)
        let full = cellSize * 0.94
        let treadDepth = full / CGFloat(n)

        for i in 0..<n {
            let topY = totalH * CGFloat(n - i) / CGFloat(n)
            let bottomY: CGFloat = 0
            let height = max(0.08, topY - bottomY)
            let zCenter = -full * 0.5 + (CGFloat(i) + 0.5) * treadDepth
            let box = SCNBox(width: full, height: height, length: treadDepth * 0.96, chamferRadius: 0.02)
            let node = SCNNode(geometry: box)
            node.name = "step_\(i)"
            node.position = SCNVector3(0, height * 0.5, zCenter)
            container.addChildNode(node)
        }
        _ = reapplyTexture(to: container)
        return container
    }

    /// Jedna skala u nizu: `index` 0 = uz zid (najviša), `total-1` = na tlu.
    /// Model: −Z prema zidu. Vrh ploče = visina hoda na toj skali.
    static func makeSingleStepNode(index: Int, total: Int, climbHeight: CGFloat) -> SCNNode {
        let root = SCNNode()
        root.name = "step_cell"
        let n = max(1, total)
        let i = min(max(0, index), n - 1)
        let totalH = max(1, climbHeight)
        let topY = totalH * CGFloat(n - i) / CGFloat(n)
        let height = max(0.1, topY)
        let full = cellSize * 0.92
        let tread = SCNBox(width: full, height: height, length: full * 0.88, chamferRadius: 0.02)
        let node = SCNNode(geometry: tread)
        node.name = "step_block"
        node.position = SCNVector3(0, height * 0.5, 0)
        root.addChildNode(node)
        // Rub ploče (gazište) — malo svjetliji osjećaj „prave” skale.
        let nosing = SCNBox(width: full * 1.02, height: 0.06, length: full * 0.12, chamferRadius: 0.01)
        let nose = SCNNode(geometry: nosing)
        nose.name = "step_nose"
        nose.position = SCNVector3(0, height - 0.02, full * 0.38)
        root.addChildNode(nose)
        _ = reapplyTexture(to: root)
        return root
    }

    /// Visina hoda na skali `index` (0 = vrh uz zid).
    static func walkHeight(index: Int, total: Int, climbHeight: CGFloat) -> CGFloat {
        let n = max(1, total)
        let i = min(max(0, index), n - 1)
        return max(0, climbHeight) * CGFloat(n - i) / CGFloat(n)
    }

    static func reapplyTexture(to node: SCNNode, bundle: Bundle = .main) -> Bool {
        HugeWall.reapplyTexture(to: node, bundle: bundle)
    }

    static func oceanFloorOffset(seaDepth: CGFloat) -> CGFloat {
        -max(0, seaDepth)
    }

    /// Trokutasti spoj za dijagonalne kutove zida.
    static func makeDiagonalPrismNode() -> SCNNode {
        let container = SCNNode()
        container.name = "steps_diag"
        let baseSize = cellSize
        let shapeHeight: CGFloat = 1
        let h = baseSize / 2
        let a = SCNVector3(-h, 0, -h)
        let b = SCNVector3(h, 0, -h)
        let c = SCNVector3(-h, 0, h)
        let at = SCNVector3(a.x, shapeHeight, a.z)
        let bt = SCNVector3(b.x, shapeHeight, b.z)
        let ct = SCNVector3(c.x, shapeHeight, c.z)

        var vertices: [SCNVector3] = []
        var texcoords: [CGPoint] = []
        var topBottomIndices: [UInt32] = []
        var sideIndices: [UInt32] = []

        let mapTopBottom: (SCNVector3) -> CGPoint = { v in
            CGPoint(x: (CGFloat(v.x) + h) / baseSize, y: (CGFloat(v.z) + h) / baseSize)
        }
        let mapSideX: (SCNVector3) -> CGPoint = { v in
            CGPoint(x: (CGFloat(v.x) + h) / baseSize, y: CGFloat(v.y) / shapeHeight)
        }
        let mapSideZ: (SCNVector3) -> CGPoint = { v in
            CGPoint(x: (CGFloat(v.z) + h) / baseSize, y: CGFloat(v.y) / shapeHeight)
        }
        let mapSideDiag: (SCNVector3) -> CGPoint = { v in
            let bx = CGFloat(b.x), bz = CGFloat(b.z)
            let cx = CGFloat(c.x), cz = CGFloat(c.z)
            let px = CGFloat(v.x), pz = CGFloat(v.z)
            let dx = cx - bx, dz = cz - bz
            let denom = max(0.0001, dx * dx + dz * dz)
            let t = ((px - bx) * dx + (pz - bz) * dz) / denom
            return CGPoint(x: min(1, max(0, t)), y: CGFloat(v.y) / shapeHeight)
        }
        func addTri(_ v0: SCNVector3, _ uv0: CGPoint, _ v1: SCNVector3, _ uv1: CGPoint, _ v2: SCNVector3, _ uv2: CGPoint, topBottom: Bool) {
            let base = UInt32(vertices.count)
            vertices.append(contentsOf: [v0, v1, v2])
            texcoords.append(contentsOf: [uv0, uv1, uv2])
            if topBottom {
                topBottomIndices.append(contentsOf: [base, base + 1, base + 2])
            } else {
                sideIndices.append(contentsOf: [base, base + 1, base + 2])
            }
        }

        addTri(a, mapTopBottom(a), c, mapTopBottom(c), b, mapTopBottom(b), topBottom: true)
        addTri(at, mapTopBottom(at), bt, mapTopBottom(bt), ct, mapTopBottom(ct), topBottom: true)
        addTri(a, mapSideX(a), b, mapSideX(b), bt, mapSideX(bt), topBottom: false)
        addTri(a, mapSideX(a), bt, mapSideX(bt), at, mapSideX(at), topBottom: false)
        addTri(b, mapSideDiag(b), c, mapSideDiag(c), ct, mapSideDiag(ct), topBottom: false)
        addTri(b, mapSideDiag(b), ct, mapSideDiag(ct), bt, mapSideDiag(bt), topBottom: false)
        addTri(c, mapSideZ(c), a, mapSideZ(a), at, mapSideZ(at), topBottom: false)
        addTri(c, mapSideZ(c), at, mapSideZ(at), ct, mapSideZ(ct), topBottom: false)

        let pos = SCNGeometrySource(vertices: vertices)
        let uv = SCNGeometrySource(textureCoordinates: texcoords)
        let topElem = SCNGeometryElement(indices: topBottomIndices, primitiveType: .triangles)
        let sideElem = SCNGeometryElement(indices: sideIndices, primitiveType: .triangles)
        let prism = SCNGeometry(sources: [pos, uv], elements: [topElem, sideElem])
        let prismNode = SCNNode(geometry: prism)
        prismNode.name = "steps_prism"
        container.addChildNode(prismNode)
        _ = reapplyTexture(to: container)
        return container
    }
}
