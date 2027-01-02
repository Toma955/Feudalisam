//
//  GrassField.swift
//  Feudalism
//
//  Postavljanje 3D trave na ćelijama trava i plodna. Crtanje karata je u GrassRender.
//

import SceneKit

enum GrassField {
    static let nodeName = "grassBlades"
    /// Kamera vidi svaki bit. Maska 0 sakrije čvor. Bit 8 nije u hit-testovima 1, 2 i 4, pa klik i dalje pada na teren.
    static let categoryBitMask = 8

    /// Postavi ili zamijeni travu na terenu. Bokovi mora, rijeke, jezera i močvare ostaju vodi.
    static func attach(to terrain: SCNNode, gameMap: GameMap) {
        terrain.childNode(withName: nodeName, recursively: false)?.removeFromParentNode()
        guard let root = makeNode(gameMap: gameMap) else { return }
        terrain.addChildNode(root)
    }

    static func makeNode(gameMap: GameMap) -> SCNNode? {
        let rows = gameMap.rows
        let cols = gameMap.cols
        guard rows > 0, cols > 0 else { return nil }

        var anyGrass = false
        for cell in gameMap.cells.values where cell.povrsina == .trava || cell.povrsina == .plodna {
            anyGrass = true
            break
        }
        guard anyGrass else { return nil }

        let covered = coveredCells(gameMap)
        var grassCells: [(row: Int, col: Int)] = []
        grassCells.reserveCapacity(min(rows * cols, 4096))
        for row in 0..<rows {
            for col in 0..<cols {
                if isGrassCell(gameMap, row: row, col: col, covered: covered) {
                    grassCells.append((row, col))
                }
            }
        }
        guard !grassCells.isEmpty else { return nil }

        let spacing = tuftSpacing(grassCount: grassCells.count)
        let root = SCNNode()
        root.name = nodeName
        root.categoryBitMask = categoryBitMask
        root.renderingOrder = -90

        let chunk = 20
        var chunkRow = 0
        while chunkRow < rows {
            var chunkCol = 0
            while chunkCol < cols {
                var mesh = GrassRender.Mesh()
                mesh.reserveCapacity(8192)
                placeChunkTufts(
                    gameMap: gameMap,
                    row0: chunkRow,
                    col0: chunkCol,
                    row1: min(rows, chunkRow + chunk),
                    col1: min(cols, chunkCol + chunk),
                    spacing: spacing,
                    covered: covered,
                    mesh: &mesh
                )
                if let geo = GrassRender.makeGeometry(mesh) {
                    let node = SCNNode(geometry: geo)
                    node.name = "grassChunk"
                    node.categoryBitMask = categoryBitMask
                    node.renderingOrder = -90
                    root.addChildNode(node)
                }
                chunkCol += chunk
            }
            chunkRow += chunk
        }
        return root.childNodes.isEmpty ? nil : root
    }

    // MARK: - Ćelije

    private static func isGrassCell(_ gameMap: GameMap, row: Int, col: Int, covered: Set<MapCoordinate>) -> Bool {
        guard let cell = gameMap.cell(row: row, col: col) else { return false }
        if covered.contains(MapCoordinate(row: row, col: col)) { return false }
        if cell.resource == .stone || cell.resource == .iron { return false }
        return cell.povrsina == .trava || cell.povrsina == .plodna
    }

    private static func coveredCells(_ gameMap: GameMap) -> Set<MapCoordinate> {
        var covered = Set<MapCoordinate>()
        for placement in gameMap.placements {
            guard !BuildRules.decorationObjectIds.contains(placement.objectId) else { continue }
            guard !BuildRules.keepsPadTextureVisible(objectId: placement.objectId) else { continue }
            for coord in placement.coveredCoordinates() {
                covered.insert(coord)
            }
        }
        return covered
    }

    private static func tuftSpacing(grassCount: Int) -> Float {
        if grassCount > 22000 { return 0.30 }
        if grassCount > 14000 { return 0.24 }
        if grassCount > 8000 { return 0.20 }
        return 0.16
    }

    // MARK: - Postavljanje

    private static func placeChunkTufts(
        gameMap: GameMap,
        row0: Int,
        col0: Int,
        row1: Int,
        col1: Int,
        spacing: Float,
        covered: Set<MapCoordinate>,
        mesh: inout GrassRender.Mesh
    ) {
        let halfW = Float(gameMap.cols) * 0.5
        let halfH = Float(gameMap.rows) * 0.5

        for row in row0..<row1 {
            for col in col0..<col1 {
                guard isGrassCell(gameMap, row: row, col: col, covered: covered) else { continue }
                placeInteriorTufts(
                    gameMap: gameMap,
                    surface: gameMap.surface(row: row, col: col),
                    row: row,
                    col: col,
                    spacing: spacing,
                    covered: covered,
                    halfW: halfW,
                    halfH: halfH,
                    mesh: &mesh
                )
            }
        }
    }

    /// Sredina ostaje gusta. Uz rub trave — susjed nije trava, izvan mape, voda, močvara, more ili pad — ostaje manje busenova.
    private static func placeInteriorTufts(
        gameMap: GameMap,
        surface: CellSurface,
        row: Int,
        col: Int,
        spacing: Float,
        covered: Set<MapCoordinate>,
        halfW: Float,
        halfH: Float,
        mesh: inout GrassRender.Mesh
    ) {
        let edge = grassEdge(gameMap, row: row, col: col, covered: covered)
        let steps = max(3, Int((1.0 / spacing).rounded()))
        for iz in 0..<steps {
            for ix in 0..<steps {
                let salt = hash(row, col, ix, iz, 11)
                let ju = (Float(ix) + 0.18 + hash01(salt) * 0.64) / Float(steps)
                let jv = (Float(iz) + 0.18 + hash01(salt &+ 3) * 0.64) / Float(steps)
                let u = min(0.96, max(0.04, ju))
                let v = min(0.96, max(0.04, jv))
                let near = edgeProximity(u: u, v: v, edge: edge)
                if near > 0, hash01(salt &+ 21) > edgeKeepChance(near) { continue }
                let lean = edgeLean(u: u, v: v, edge: edge)
                GrassRender.addTuft(
                    surface: surface,
                    u: CGFloat(u),
                    v: CGFloat(v),
                    salt: salt,
                    halfW: halfW,
                    halfH: halfH,
                    tall: near > 0.35,
                    leanOutX: lean.x,
                    leanOutZ: lean.z,
                    mesh: &mesh
                )
            }
        }
    }

    private struct GrassEdge {
        var north = false
        var south = false
        var west = false
        var east = false
        var any: Bool { north || south || west || east }
    }

    private static func grassEdge(
        _ gameMap: GameMap,
        row: Int,
        col: Int,
        covered: Set<MapCoordinate>
    ) -> GrassEdge {
        GrassEdge(
            north: isGrassBoundary(gameMap, row: row, col: col, nr: row - 1, nc: col, covered: covered),
            south: isGrassBoundary(gameMap, row: row, col: col, nr: row + 1, nc: col, covered: covered),
            west: isGrassBoundary(gameMap, row: row, col: col, nr: row, nc: col - 1, covered: covered),
            east: isGrassBoundary(gameMap, row: row, col: col, nr: row, nc: col + 1, covered: covered)
        )
    }

    /// Rub trave: susjed nije trava, izvan mape, voda, močvara, more, ili teren pada.
    private static func isGrassBoundary(
        _ gameMap: GameMap,
        row: Int,
        col: Int,
        nr: Int,
        nc: Int,
        covered: Set<MapCoordinate>
    ) -> Bool {
        guard gameMap.isValid(MapCoordinate(row: nr, col: nc)) else { return true }
        guard let surface = gameMap.cell(row: nr, col: nc)?.povrsina else { return true }
        if surface == .more || surface == .voda || surface == .mocvara { return true }
        if !isGrassCell(gameMap, row: nr, col: nc, covered: covered) { return true }
        let cellH = averageHeight(gameMap.surface(row: row, col: col))
        let neighborH = averageHeight(gameMap.surface(row: nr, col: nc))
        return cellH - neighborH > 0.28
    }

    private static let edgeBand: Float = 0.36

    /// 0 u sredini, 1 na samom rubu trave.
    private static func edgeProximity(u: Float, v: Float, edge: GrassEdge) -> Float {
        guard edge.any else { return 0 }
        var dist: Float = 1
        if edge.north { dist = min(dist, v) }
        if edge.south { dist = min(dist, 1 - v) }
        if edge.west { dist = min(dist, u) }
        if edge.east { dist = min(dist, 1 - u) }
        if dist >= edgeBand { return 0 }
        return 1 - dist / edgeBand
    }

    /// Na rubu ostaje oko trećina busenova, prema sredini gustoća raste do pune.
    private static func edgeKeepChance(_ near: Float) -> Float {
        0.32 + (1 - near) * 0.68
    }

    private static func edgeLean(u: Float, v: Float, edge: GrassEdge) -> (x: Float, z: Float) {
        var x: Float = 0
        var z: Float = 0
        if edge.west, u < edgeBand { x -= 1 }
        if edge.east, u > 1 - edgeBand { x += 1 }
        if edge.north, v < edgeBand { z -= 1 }
        if edge.south, v > 1 - edgeBand { z += 1 }
        return (x, z)
    }

    private static func averageHeight(_ surface: CellSurface) -> Float {
        Float((surface.topLeft.height + surface.topRight.height + surface.bottomRight.height + surface.bottomLeft.height) * 0.25)
    }

    private static func hash(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ salt: Int) -> UInt32 {
        var n = UInt32(truncatingIfNeeded: a) &* 374761393
        n &+= UInt32(truncatingIfNeeded: b) &* 668265263
        n &+= UInt32(truncatingIfNeeded: c) &* 1440671
        n &+= UInt32(truncatingIfNeeded: d) &* 2246822519
        n &+= UInt32(truncatingIfNeeded: salt) &* 3266489917
        n = (n ^ (n >> 13)) &* 1274126177
        return n
    }

    private static func hash01(_ n: UInt32) -> Float {
        Float(n & 0xFFFFFF) / Float(0xFFFFFF)
    }
}
