//
//  CombatShotNodes.swift
//  Feudalism
//
//  Vidljivi projektil: strelica luka, strelica samostrijela ili bačeno koplje.
//  Mač i konjanik s kopljem ostaju bez projektila.
//  Čvor mora imati categoryBitMask različit od 0, inače ga kamera ne crta.
//

import SceneKit
import AppKit

/// Vidljivo kameri; nije teren pa hit-test mape ostaje na tlu.
private let combatShotCategoryBitMask = 1
private let combatShotRenderingOrder = 940

func launchBowShots(
    on root: SCNNode,
    shots: [CombatShot],
    rows: Int,
    cols: Int,
    gameMap: GameMap,
    walkElevation: ((Int, Int) -> CGFloat)? = nil
) {
    for shot in shots where shot.projectile != .none {
        guard let missile = clonedCombatShot(shot.projectile) else { continue }
        let start = shotWorldPosition(
            row: shot.fromRow,
            col: shot.fromCol,
            rows: rows,
            cols: cols,
            gameMap: gameMap,
            lift: 1.55 + (walkElevation?(Int(shot.fromRow.rounded()), Int(shot.fromCol.rounded())) ?? 0)
        )
        let end = shotWorldPosition(
            row: shot.toRow,
            col: shot.toCol,
            rows: rows,
            cols: cols,
            gameMap: gameMap,
            lift: 1.25 + (walkElevation?(Int(shot.toRow.rounded()), Int(shot.toCol.rounded())) ?? 0)
        )
        missile.position = start
        if hypot(shot.toRow - shot.fromRow, shot.toCol - shot.fromCol) > 0.001 {
            missile.look(at: end, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, 1))
        }
        root.addChildNode(missile)
        let distance = hypot(shot.toRow - shot.fromRow, shot.toCol - shot.fromCol)
        let duration = CombatRules.bowFlightDuration(distance: distance)
        missile.runAction(.sequence([
            .move(to: end, duration: duration),
            .fadeOut(duration: 0.14),
            .removeFromParentNode()
        ]))
    }
}

private func makeFlyingArrowNode() -> SCNNode {
    let root = SCNNode()
    root.name = "bowShot"
    prepareCombatShotNode(root)

    let shaft = SCNCylinder(radius: 0.11, height: 1.55)
    let shaftMat = constantMat(NSColor(red: 0.98, green: 0.84, blue: 0.22, alpha: 1), emit: NSColor(red: 0.95, green: 0.72, blue: 0.1, alpha: 1))
    shaft.materials = [shaftMat]
    let shaftNode = SCNNode(geometry: shaft)
    shaftNode.eulerAngles.x = .pi / 2
    prepareCombatShotNode(shaftNode)
    root.addChildNode(shaftNode)

    let head = SCNCone(topRadius: 0, bottomRadius: 0.2, height: 0.42)
    head.materials = [constantMat(NSColor(white: 0.98, alpha: 1), emit: NSColor(white: 0.85, alpha: 1))]
    let headNode = SCNNode(geometry: head)
    headNode.eulerAngles.x = .pi / 2
    headNode.position = SCNVector3(0, 0, 0.92)
    prepareCombatShotNode(headNode)
    root.addChildNode(headNode)

    let fletch = SCNBox(width: 0.42, height: 0.06, length: 0.3, chamferRadius: 0)
    fletch.materials = [constantMat(NSColor(red: 0.92, green: 0.16, blue: 0.12, alpha: 1), emit: NSColor(red: 0.85, green: 0.12, blue: 0.08, alpha: 1))]
    let fletchNode = SCNNode(geometry: fletch)
    fletchNode.position = SCNVector3(0, 0, -0.7)
    prepareCombatShotNode(fletchNode)
    root.addChildNode(fletchNode)
    return root
}

/// Kraća, tamnija strelica samostrijela, bez crvenog perja luka.
private func makeFlyingBoltNode() -> SCNNode {
    let root = SCNNode()
    root.name = "crossbowShot"
    prepareCombatShotNode(root)

    let shaft = SCNCylinder(radius: 0.09, height: 1.1)
    shaft.materials = [constantMat(NSColor(red: 0.52, green: 0.38, blue: 0.22, alpha: 1), emit: NSColor(red: 0.4, green: 0.26, blue: 0.12, alpha: 1))]
    let shaftNode = SCNNode(geometry: shaft)
    shaftNode.eulerAngles.x = .pi / 2
    prepareCombatShotNode(shaftNode)
    root.addChildNode(shaftNode)

    let head = SCNCone(topRadius: 0, bottomRadius: 0.16, height: 0.34)
    head.materials = [constantMat(NSColor(red: 0.78, green: 0.82, blue: 0.86, alpha: 1), emit: NSColor(red: 0.55, green: 0.6, blue: 0.66, alpha: 1))]
    let headNode = SCNNode(geometry: head)
    headNode.eulerAngles.x = .pi / 2
    headNode.position = SCNVector3(0, 0, 0.66)
    prepareCombatShotNode(headNode)
    root.addChildNode(headNode)

    let fletch = SCNBox(width: 0.24, height: 0.045, length: 0.18, chamferRadius: 0)
    fletch.materials = [constantMat(NSColor(red: 0.22, green: 0.48, blue: 0.78, alpha: 1), emit: NSColor(red: 0.14, green: 0.32, blue: 0.62, alpha: 1))]
    let fletchNode = SCNNode(geometry: fletch)
    fletchNode.position = SCNVector3(0, 0, -0.48)
    prepareCombatShotNode(fletchNode)
    root.addChildNode(fletchNode)
    return root
}

/// Dugačko bačeno koplje: drvena motka i željezni vrh, bez perja strelice.
private func makeFlyingSpearNode() -> SCNNode {
    let root = SCNNode()
    root.name = "spearShot"
    prepareCombatShotNode(root)

    let shaft = SCNCylinder(radius: 0.08, height: 1.95)
    shaft.materials = [constantMat(NSColor(red: 0.62, green: 0.38, blue: 0.16, alpha: 1), emit: NSColor(red: 0.42, green: 0.22, blue: 0.08, alpha: 1))]
    let shaftNode = SCNNode(geometry: shaft)
    shaftNode.eulerAngles.x = .pi / 2
    prepareCombatShotNode(shaftNode)
    root.addChildNode(shaftNode)

    let head = SCNCone(topRadius: 0, bottomRadius: 0.16, height: 0.46)
    head.materials = [constantMat(NSColor(white: 0.88, alpha: 1), emit: NSColor(white: 0.62, alpha: 1))]
    let headNode = SCNNode(geometry: head)
    headNode.eulerAngles.x = .pi / 2
    headNode.position = SCNVector3(0, 0, 1.16)
    prepareCombatShotNode(headNode)
    root.addChildNode(headNode)
    return root
}

private func prepareCombatShotNode(_ node: SCNNode) {
    node.categoryBitMask = combatShotCategoryBitMask
    node.renderingOrder = combatShotRenderingOrder
}

private func constantMat(_ color: NSColor, emit: NSColor) -> SCNMaterial {
    let mat = SCNMaterial()
    mat.diffuse.contents = color
    mat.emission.contents = emit
    mat.lightingModel = .constant
    mat.readsFromDepthBuffer = false
    mat.writesToDepthBuffer = false
    mat.isDoubleSided = true
    return mat
}

private var flyingArrowTemplate: SCNNode?
private var flyingBoltTemplate: SCNNode?
private var flyingSpearTemplate: SCNNode?

private func clonedCombatShot(_ projectile: CombatProjectile) -> SCNNode? {
    switch projectile {
    case .arrow:
        if flyingArrowTemplate == nil { flyingArrowTemplate = makeFlyingArrowNode() }
        return flyingArrowTemplate?.clone()
    case .bolt:
        if flyingBoltTemplate == nil { flyingBoltTemplate = makeFlyingBoltNode() }
        return flyingBoltTemplate?.clone()
    case .spear:
        if flyingSpearTemplate == nil { flyingSpearTemplate = makeFlyingSpearNode() }
        return flyingSpearTemplate?.clone()
    case .none:
        return nil
    }
}

private func shotWorldPosition(
    row: Double,
    col: Double,
    rows: Int,
    cols: Int,
    gameMap: GameMap,
    lift: CGFloat
) -> SCNVector3 {
    let cell = MapScale.worldUnitsPerMapCell
    let halfW = MapScale.worldWidth(cols: cols) / 2
    let halfH = MapScale.worldHeight(rows: rows) / 2
    let x = CGFloat(col) * cell - halfW + cell / 2
    let z = CGFloat(row) * cell - halfH + cell / 2
    let ground = gameMap.vertexHeightAt(vertexRow: Int(row.rounded()), vertexCol: Int(col.rounded()))
    return SCNVector3(x, ground + lift, z)
}

/// Lagani crveni prozirni obrub dometa na tlu. Polumjer je domet u metrima (ćelija = 1 m).
func makeRangeCircleNode(range: Double) -> SCNNode {
    let radius = CGFloat(max(0.4, range)) * MapScale.worldUnitsPerMapCell
    let node = SCNNode(geometry: makeRangeOutlineGeometry(radius: radius, heights: nil))
    node.name = "rangeCircle"
    node.categoryBitMask = combatShotCategoryBitMask
    node.renderingOrder = 935
    node.position = SCNVector3(0, 0.04, 0)
    return node
}

/// Polumjer obruba u world jedinicama. Nil ako čvor nije obrub dometa.
func rangeOutlineWorldRadius(of node: SCNNode) -> CGFloat? {
    guard let name = node.geometry?.name, name.hasPrefix("rangeOutline:") else { return nil }
    return Double(name.dropFirst("rangeOutline:".count)).map { CGFloat($0) }
}

/// Tanka linija po rubu kruga. Sredina ostaje prazna.
private func makeRangeOutlineGeometry(radius: CGFloat, heights: [CGFloat]?) -> SCNGeometry {
    let steps = 96
    let halfWidth: Float = 0.028
    let outer = Float(radius) + halfWidth
    let inner = max(0.05, Float(radius) - halfWidth)
    var vertices: [SCNVector3] = []
    var normals: [SCNVector3] = []
    vertices.reserveCapacity((steps + 1) * 2)
    normals.reserveCapacity((steps + 1) * 2)
    for i in 0...steps {
        let angle = Float(i) / Float(steps) * 2 * Float.pi
        let c = cos(angle)
        let s = sin(angle)
        let y = Float(heights.map { $0[min(i, $0.count - 1)] } ?? 0)
        vertices.append(SCNVector3(c * inner, y, s * inner))
        vertices.append(SCNVector3(c * outer, y, s * outer))
        normals.append(SCNVector3(0, 1, 0))
        normals.append(SCNVector3(0, 1, 0))
    }
    var indices: [Int32] = []
    indices.reserveCapacity(steps * 12)
    for i in 0..<steps {
        let a = Int32(i * 2)
        indices.append(contentsOf: [a, a + 1, a + 2, a + 1, a + 3, a + 2])
        indices.append(contentsOf: [a, a + 2, a + 1, a + 1, a + 2, a + 3])
    }
    let geometry = SCNGeometry(
        sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals)],
        elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)]
    )
    geometry.name = String(format: "rangeOutline:%.4f", radius)
    let mat = SCNMaterial()
    mat.diffuse.contents = NSColor(red: 0.96, green: 0.42, blue: 0.42, alpha: 0.42)
    mat.lightingModel = .constant
    mat.transparency = 1
    mat.blendMode = .alpha
    mat.isDoubleSided = true
    mat.readsFromDepthBuffer = false
    mat.writesToDepthBuffer = false
    geometry.materials = [mat]
    return geometry
}

private func rangeOutlineHeights(
    radius: CGFloat,
    centerX: CGFloat,
    centerZ: CGFloat,
    centerGround: CGFloat,
    rows: Int,
    cols: Int,
    gameMap: GameMap
) -> [CGFloat] {
    let steps = 96
    let cell = MapScale.worldUnitsPerMapCell
    let halfW = MapScale.worldWidth(cols: cols) / 2
    let halfH = MapScale.worldHeight(rows: rows) / 2
    var heights: [CGFloat] = []
    heights.reserveCapacity(steps + 1)
    for i in 0...steps {
        let angle = CGFloat(i) / CGFloat(steps) * 2 * .pi
        let x = centerX + cos(angle) * radius
        let z = centerZ + sin(angle) * radius
        let col = (x + halfW - cell / 2) / cell
        let row = (z + halfH - cell / 2) / cell
        let ground = gameMap.vertexHeightAt(vertexRow: Int(row.rounded()), vertexCol: Int(col.rounded()))
        heights.append(ground - centerGround)
    }
    return heights
}

func refreshRangeCircles(
    on root: SCNNode?,
    circles: [RangeCircle],
    rows: Int,
    cols: Int,
    gameMap: GameMap,
    viewUnderground: Bool,
    standElevation: ((Int, Int) -> CGFloat)? = nil
) {
    guard let root else { return }
    if viewUnderground || circles.isEmpty {
        root.childNodes.forEach { $0.removeFromParentNode() }
        root.isHidden = true
        return
    }
    root.isHidden = false
    let shown = Array(circles.prefix(1))
    let live = Set(shown.map { "range-\($0.personId)" })
    for child in root.childNodes {
        guard let name = child.name, name.hasPrefix("range-") else { continue }
        if !live.contains(name) {
            child.removeFromParentNode()
        }
    }
    let cell = MapScale.worldUnitsPerMapCell
    let halfW = MapScale.worldWidth(cols: cols) / 2
    let halfH = MapScale.worldHeight(rows: rows) / 2
    for circle in shown {
        let name = "range-\(circle.personId)"
        let wantedRadius = CGFloat(max(0.4, circle.range)) * MapScale.worldUnitsPerMapCell
        let terrain = gameMap.vertexHeightAt(
            vertexRow: Int(circle.row.rounded()),
            vertexCol: Int(circle.col.rounded())
        )
        let stand = standElevation?(Int(circle.row.rounded()), Int(circle.col.rounded())) ?? 0
        let ground = terrain + stand
        let x = CGFloat(circle.col) * cell - halfW + cell / 2
        let z = CGFloat(circle.row) * cell - halfH + cell / 2
        let node: SCNNode
        if let existing = root.childNode(withName: name, recursively: false),
           let outline = existing.childNode(withName: "rangeCircle", recursively: false),
           let current = rangeOutlineWorldRadius(of: outline),
           abs(current - wantedRadius) < 0.001,
           abs(existing.position.x - x) < 0.001,
           abs(existing.position.z - z) < 0.001,
           abs(existing.position.y - ground) < 0.001 {
            continue
        } else if let existing = root.childNode(withName: name, recursively: false) {
            node = existing
        } else {
            node = SCNNode()
            node.name = name
            node.categoryBitMask = combatShotCategoryBitMask
            root.addChildNode(node)
        }
        let outline: SCNNode
        if let existingOutline = node.childNode(withName: "rangeCircle", recursively: false) {
            outline = existingOutline
        } else {
            outline = SCNNode()
            outline.name = "rangeCircle"
            outline.categoryBitMask = combatShotCategoryBitMask
            outline.renderingOrder = 935
            node.addChildNode(outline)
        }
        let heights: [CGFloat]?
        if stand > 0.1 {
            heights = nil
        } else {
            heights = rangeOutlineHeights(
                radius: wantedRadius,
                centerX: x,
                centerZ: z,
                centerGround: terrain,
                rows: rows,
                cols: cols,
                gameMap: gameMap
            )
        }
        outline.geometry = makeRangeOutlineGeometry(radius: wantedRadius, heights: heights)
        outline.position = SCNVector3(0, 0.04, 0)
        node.position = SCNVector3(x, ground, z)
    }
}
