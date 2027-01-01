//
//  InlandWater.swift
//  Feudalism
//
//  Rijeke / jezera (.voda) i močvare (.mocvara): plitko korito + Metal površina.
//  More ostaje u SeaBasin (tamnoplavo). Attach uz SeaBasin na teren.
//
//  Napomena: pad „Rijeka” i „Jezero” oboje boje .voda — vizualno ista površina.
//  Tok rijeke ide od izvora / uzvodnih krajeva prema moru (BFS udaljenost do ušća).
//

import SceneKit
import AppKit
import Foundation
import simd

enum InlandWater {
    /// Dubina korita rijeke / močvare (metri) — NE SMANJIVATI. Volumen ispunjava ovaj razmak.
    private static let basinDepth: CGFloat = 1.8
    /// Jezero: plitko uz pravu obalu, najdublje prema sredini. Rub mape nije obala.
    private static let lakeShoreDepth: CGFloat = 0.38
    private static let lakeMaxDepth: CGFloat = 2.8
    private static let lakeFullDepthCells: CGFloat = 10
    private static let lakeBedSubdiv = 4
    /// Gušće za glatke valove izbliza.
    private static let waterSubdiv = 10
    private static let fillTop: CGFloat = 0
    /// Močvara: površina ispod vrha „kocke” ćelije (kocka ostaje, voda niže).
    private static let swampSurfaceDrop: CGFloat = 0.70
    /// Rijeka / jezero malo ispod ruba kopna — vidi se mokra obala, ne lebdeća ploha.
    private static let riverSurfaceDrop: CGFloat = 0.16
    /// Dno korita (kamen/mulj — vidi se kroz vodu). Kasnije: zasebna tekstura dna močvare.
    private static let bedRiver = NSColor(calibratedRed: 0.34, green: 0.38, blue: 0.28, alpha: 1)
    private static let bedLake  = NSColor(calibratedRed: 0.28, green: 0.36, blue: 0.32, alpha: 1)
    private static let bedSwamp = NSColor(calibratedRed: 0.22, green: 0.30, blue: 0.18, alpha: 1)

    static func isRiverLake(_ gameMap: GameMap, row: Int, col: Int) -> Bool {
        gameMap.cell(row: row, col: col)?.povrsina == .voda
    }

    static func isSwamp(_ gameMap: GameMap, row: Int, col: Int) -> Bool {
        gameMap.cell(row: row, col: col)?.povrsina == .mocvara
    }

    static func isInland(_ gameMap: GameMap, row: Int, col: Int) -> Bool {
        guard let s = gameMap.cell(row: row, col: col)?.povrsina else { return false }
        return s == .voda || s == .mocvara
    }

    /// Klasifikacija .voda: izduženo = rijeka (+tok), kompaktno = jezero.
    struct WaterClass {
        var isLake: Bool
        var flow: SIMD2<Float>
    }

    static func classifyVodaCells(gameMap: GameMap) -> [Int: WaterClass] {
        let rows = gameMap.rows, cols = gameMap.cols
        var visited = Array(repeating: false, count: rows * cols)
        var result: [Int: WaterClass] = [:]

        func idx(_ r: Int, _ c: Int) -> Int { r * cols + c }
        // PCA ostaje samo za klasifikaciju jezero/rijeka (os, ne smjer toka).

        for r0 in 0..<rows {
            for c0 in 0..<cols {
                let i0 = idx(r0, c0)
                guard !visited[i0], isRiverLake(gameMap, row: r0, col: c0) else { continue }
                var stack = [(r0, c0)]
                visited[i0] = true
                var comp: [(Int, Int)] = []
                while let (r, c) = stack.popLast() {
                    comp.append((r, c))
                    for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                        let rr = r + dr, cc = c + dc
                        guard rr >= 0, cc >= 0, rr < rows, cc < cols else { continue }
                        let ii = idx(rr, cc)
                        guard !visited[ii], isRiverLake(gameMap, row: rr, col: cc) else { continue }
                        visited[ii] = true
                        stack.append((rr, cc))
                    }
                }
                let elong = channelElongation(comp)
                // Uski kanal / razgranata mreža = rijeka. Jezero samo kad ima široku unutrašnjost.
                // Sam PCA vara: duga razgranata rijeka može ispasti „kompaktna”.
                var shoreDists: [Int] = []
                shoreDists.reserveCapacity(comp.count)
                let wet = Set(comp.map { idx($0.0, $0.1) })
                for (r, c) in comp {
                    var dist = 8
                    outer: for rad in 1...8 {
                        for dr in -rad...rad {
                            for dc in -rad...rad {
                                guard max(abs(dr), abs(dc)) == rad else { continue }
                                let rr = r + dr, cc = c + dc
                                if rr < 0 || cc < 0 || rr >= rows || cc >= cols || !wet.contains(idx(rr, cc)) {
                                    dist = rad
                                    break outer
                                }
                            }
                        }
                    }
                    shoreDists.append(dist)
                }
                shoreDists.sort()
                let p90 = shoreDists[min(shoreDists.count - 1, Int(Double(shoreDists.count - 1) * 0.90))]
                let narrowFrac = Double(shoreDists.filter { $0 <= 2 }.count) / Double(max(shoreDists.count, 1))
                let isLake = p90 >= 5 && narrowFrac < 0.72 && elong < 6.5
                if isLake {
                    let cls = WaterClass(isLake: true, flow: .zero)
                    for (r, c) in comp { result[idx(r, c)] = cls }
                } else {
                    // Tok od izvora / uzvodnih krajeva prema moru, uključujući pritoke.
                    let flows = sourceToSeaFlow(gameMap: gameMap, comp: comp, wet: wet)
                    for (r, c) in comp {
                        let i = idx(r, c)
                        result[i] = WaterClass(isLake: false, flow: flows[i] ?? SIMD2(1, 0))
                    }
                }
            }
        }
        return result
    }

    /// Izduženost oblika (PCA). Samo za odluku jezero/rijeka — os nema smjer izvor→more.
    private static func channelElongation(_ cells: [(Int, Int)]) -> Double {
        guard cells.count >= 2 else { return 1 }
        var sumR = 0.0, sumC = 0.0
        for (r, c) in cells { sumR += Double(r); sumC += Double(c) }
        let n = Double(cells.count)
        let meanR = sumR / n, meanC = sumC / n
        var srr = 0.0, scc = 0.0, src = 0.0
        for (r, c) in cells {
            let dr = Double(r) - meanR, dc = Double(c) - meanC
            srr += dr * dr; scc += dc * dc; src += dr * dc
        }
        let trace = srr + scc
        let det = srr * scc - src * src
        let disc = max(0, trace * trace * 0.25 - det)
        let l1 = trace * 0.5 + sqrt(disc)
        let l2 = max(1e-6, trace - l1)
        return sqrt(max(l1, 1e-6) / l2)
    }

    private static func channelAxis(_ cells: [(Int, Int)]) -> SIMD2<Float> {
        guard cells.count >= 2 else { return SIMD2(1, 0) }
        var sumR = 0.0, sumC = 0.0
        for (r, c) in cells { sumR += Double(r); sumC += Double(c) }
        let n = Double(cells.count)
        let meanR = sumR / n, meanC = sumC / n
        var srr = 0.0, scc = 0.0, src = 0.0
        for (r, c) in cells {
            let dr = Double(r) - meanR, dc = Double(c) - meanC
            srr += dr * dr; scc += dc * dc; src += dr * dc
        }
        let trace = srr + scc
        let det = srr * scc - src * src
        let disc = max(0, trace * trace * 0.25 - det)
        let l1 = trace * 0.5 + sqrt(disc)
        var vr = src, vc = l1 - srr
        if abs(vr) + abs(vc) < 1e-9 { vr = l1 - scc; vc = src }
        let len = hypot(vr, vc)
        guard len > 1e-9 else { return SIMD2(1, 0) }
        return SIMD2(Float(vc / len), Float(vr / len)) // world x~col, z~row
    }

    /// Tok po ćeliji: manji potencijal = nizvodno. More je ušće; inače visina, najbliže more, rub mape, izvor, ili dijametar mreže.
    private static func sourceToSeaFlow(
        gameMap: GameMap,
        comp: [(Int, Int)],
        wet: Set<Int>
    ) -> [Int: SIMD2<Float>] {
        let rows = gameMap.rows, cols = gameMap.cols
        func idx(_ r: Int, _ c: Int) -> Int { r * cols + c }
        let potential = downstreamPotential(gameMap: gameMap, comp: comp, wet: wet)

        var raw: [Int: SIMD2<Float>] = [:]
        raw.reserveCapacity(comp.count)
        for (r, c) in comp {
            let i = idx(r, c)
            let p0 = potential[i] ?? 0
            var dx: Float = 0
            var dy: Float = 0
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = r + dr, cc = c + dc
                guard rr >= 0, cc >= 0, rr < rows, cc < cols else { continue }
                if reachesOpenSea(gameMap, row: rr, col: cc) {
                    dx += Float(dc)
                    dy += Float(dr)
                }
            }
            for dr in -1...1 {
                for dc in -1...1 {
                    if dr == 0 && dc == 0 { continue }
                    let rr = r + dr, cc = c + dc
                    guard rr >= 0, cc >= 0, rr < rows, cc < cols else { continue }
                    let ii = idx(rr, cc)
                    guard wet.contains(ii), let pn = potential[ii], pn < p0 else { continue }
                    let w = Float(p0 - pn)
                    dx += Float(dc) * w
                    dy += Float(dr) * w
                }
            }
            let len = hypot(dx, dy)
            if len > 1e-4 {
                raw[i] = SIMD2(dx / len, dy / len)
            }
        }

        var smoothed = raw
        for _ in 0..<2 {
            var next = smoothed
            for (r, c) in comp {
                let i = idx(r, c)
                var acc = (smoothed[i] ?? .zero) * 2
                var w: Float = smoothed[i] == nil ? 0 : 2
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    let rr = r + dr, cc = c + dc
                    guard rr >= 0, cc >= 0, rr < rows, cc < cols else { continue }
                    let ii = idx(rr, cc)
                    guard wet.contains(ii), let f = smoothed[ii] else { continue }
                    acc += f
                    w += 1
                }
                if w > 0 {
                    let v = acc / w
                    let len = simd_length(v)
                    if len > 1e-4 { next[i] = v / len }
                }
            }
            smoothed = next
        }

        var result: [Int: SIMD2<Float>] = [:]
        for (r, c) in comp {
            let i = idx(r, c)
            if let f = smoothed[i], simd_length(f) > 0.05 {
                result[i] = f
                continue
            }
            var local: [(Int, Int)] = []
            for dr in -5...5 {
                for dc in -5...5 {
                    let rr = r + dr, cc = c + dc
                    guard rr >= 0, cc >= 0, rr < rows, cc < cols else { continue }
                    if wet.contains(idx(rr, cc)) { local.append((rr, cc)) }
                }
            }
            var axis = channelAxis(local.count >= 3 ? local : comp)
            let p0 = potential[i] ?? 0
            func sample(_ sign: Float) -> Int {
                let rr = r + Int((axis.y * sign * 3).rounded())
                let cc = c + Int((axis.x * sign * 3).rounded())
                guard rr >= 0, cc >= 0, rr < rows, cc < cols else { return p0 }
                return potential[idx(rr, cc)] ?? p0
            }
            if sample(1) > sample(-1) { axis = -axis }
            result[i] = axis
        }
        return result
    }

    /// Niži broj = bliže ušću / nizvodnom kraju.
    private static func downstreamPotential(
        gameMap: GameMap,
        comp: [(Int, Int)],
        wet: Set<Int>
    ) -> [Int: Int] {
        let rows = gameMap.rows, cols = gameMap.cols
        func idx(_ r: Int, _ c: Int) -> Int { r * cols + c }

        let mouths = comp.filter { reachesSeaMouth(gameMap, row: $0.0, col: $0.1) }
        if !mouths.isEmpty {
            return bfsDistance(from: mouths, wet: wet, rows: rows, cols: cols)
        }

        var minH = Float.greatestFiniteMagnitude
        var maxH = -Float.greatestFiniteMagnitude
        var heights: [Int: Float] = [:]
        for (r, c) in comp {
            let h = cellSurfaceHeight(gameMap, row: r, col: c)
            heights[idx(r, c)] = h
            minH = min(minH, h)
            maxH = max(maxH, h)
        }
        if maxH - minH > 0.15 {
            // Visina pada nizvodno. Ravni džepovi idu prema najnižim ćelijama.
            let sinks = comp.filter { (heights[idx($0.0, $0.1)] ?? maxH) <= minH + 0.05 }
            let dist = bfsDistance(from: sinks, wet: wet, rows: rows, cols: cols)
            var pot: [Int: Int] = [:]
            for (r, c) in comp {
                let i = idx(r, c)
                let h = heights[i] ?? minH
                let scaled = Int(((h - minH) * 100).rounded())
                pot[i] = scaled * 1000 + (dist[i] ?? 0)
            }
            return pot
        }

        if gameMapHasSea(gameMap) {
            let seaDist = distanceToSea(gameMap)
            var best = Int.max
            for (r, c) in comp { best = min(best, seaDist[idx(r, c)]) }
            let sinks = comp.filter { seaDist[idx($0.0, $0.1)] == best }
            if !sinks.isEmpty {
                return bfsDistance(from: sinks, wet: wet, rows: rows, cols: cols)
            }
        }

        let edgeSinks = comp.filter { r, c in
            r == 0 || c == 0 || r == rows - 1 || c == cols - 1
        }
        if !edgeSinks.isEmpty {
            return bfsDistance(from: edgeSinks, wet: wet, rows: rows, cols: cols)
        }

        let springSeeds = springRiverCells(gameMap: gameMap, wet: wet, rows: rows, cols: cols)
        if !springSeeds.isEmpty {
            let fromSpring = bfsDistance(from: springSeeds, wet: wet, rows: rows, cols: cols)
            var far = 0
            for (r, c) in comp { far = max(far, fromSpring[idx(r, c)] ?? 0) }
            let sinks = comp.filter { (fromSpring[idx($0.0, $0.1)] ?? 0) == far }
            return bfsDistance(from: sinks, wet: wet, rows: rows, cols: cols)
        }

        // Zatvorena ravna rijeka: dijametar mreže; nizvodni kraj je bliži rubu mape.
        let start = comp[0]
        let distA = bfsDistance(from: [start], wet: wet, rows: rows, cols: cols)
        let endA = farthestCell(comp, dist: distA, cols: cols)
        let distB = bfsDistance(from: [endA], wet: wet, rows: rows, cols: cols)
        let endB = farthestCell(comp, dist: distB, cols: cols)
        let edgeA = distanceToMapEdge(endA, rows: rows, cols: cols)
        let edgeB = distanceToMapEdge(endB, rows: rows, cols: cols)
        let sink: (Int, Int)
        if edgeA != edgeB {
            sink = edgeA < edgeB ? endA : endB
        } else if endA.0 != endB.0 {
            sink = endA.0 < endB.0 ? endA : endB
        } else {
            sink = endA.1 <= endB.1 ? endA : endB
        }
        return bfsDistance(from: [sink], wet: wet, rows: rows, cols: cols)
    }

    private static func bfsDistance(
        from seeds: [(Int, Int)],
        wet: Set<Int>,
        rows: Int,
        cols: Int
    ) -> [Int: Int] {
        func idx(_ r: Int, _ c: Int) -> Int { r * cols + c }
        var dist: [Int: Int] = [:]
        var queue: [(Int, Int)] = []
        queue.reserveCapacity(wet.count)
        for (r, c) in seeds {
            let i = idx(r, c)
            guard wet.contains(i), dist[i] == nil else { continue }
            dist[i] = 0
            queue.append((r, c))
        }
        var head = 0
        while head < queue.count {
            let (r, c) = queue[head]
            head += 1
            let d = dist[idx(r, c)] ?? 0
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = r + dr, cc = c + dc
                guard rr >= 0, cc >= 0, rr < rows, cc < cols else { continue }
                let ii = idx(rr, cc)
                guard wet.contains(ii), dist[ii] == nil else { continue }
                dist[ii] = d + 1
                queue.append((rr, cc))
            }
        }
        return dist
    }

    private static func farthestCell(_ comp: [(Int, Int)], dist: [Int: Int], cols: Int) -> (Int, Int) {
        var best = comp[0]
        var bestD = -1
        for (r, c) in comp {
            let d = dist[r * cols + c] ?? -1
            if d > bestD || (d == bestD && (r < best.0 || (r == best.0 && c < best.1))) {
                bestD = d
                best = (r, c)
            }
        }
        return best
    }

    private static func distanceToMapEdge(_ cell: (Int, Int), rows: Int, cols: Int) -> Int {
        min(cell.0, cell.1, rows - 1 - cell.0, cols - 1 - cell.1)
    }

    private static func cellSurfaceHeight(_ gameMap: GameMap, row: Int, col: Int) -> Float {
        let h = (
            gameMap.vertexHeightAt(vertexRow: row, vertexCol: col)
            + gameMap.vertexHeightAt(vertexRow: row, vertexCol: col + 1)
            + gameMap.vertexHeightAt(vertexRow: row + 1, vertexCol: col)
            + gameMap.vertexHeightAt(vertexRow: row + 1, vertexCol: col + 1)
        ) * 0.25
        return Float(h)
    }

    /// Ćelija rijeke dira more, ili obalu koja sama dira more.
    private static func reachesSeaMouth(_ gameMap: GameMap, row: Int, col: Int) -> Bool {
        let rows = gameMap.rows, cols = gameMap.cols
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let rr = row + dr, cc = col + dc
            guard rr >= 0, cc >= 0, rr < rows, cc < cols else { continue }
            if reachesOpenSea(gameMap, row: rr, col: cc) { return true }
        }
        return false
    }

    private static func reachesOpenSea(_ gameMap: GameMap, row: Int, col: Int) -> Bool {
        guard let pov = gameMap.cell(row: row, col: col)?.povrsina else { return false }
        if pov == .more { return true }
        guard pov == .obala else { return false }
        let rows = gameMap.rows, cols = gameMap.cols
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let rr = row + dr, cc = col + dc
            guard rr >= 0, cc >= 0, rr < rows, cc < cols else { continue }
            if gameMap.cell(row: rr, col: cc)?.povrsina == .more { return true }
        }
        return false
    }

    private static func gameMapHasSea(_ gameMap: GameMap) -> Bool {
        for r in 0..<gameMap.rows {
            for c in 0..<gameMap.cols {
                if gameMap.cell(row: r, col: c)?.povrsina == .more { return true }
            }
        }
        return false
    }

    /// Udaljenost svake ćelije do najbližeg mora (preko cijele mape).
    private static func distanceToSea(_ gameMap: GameMap) -> [Int] {
        let rows = gameMap.rows, cols = gameMap.cols
        var dist = Array(repeating: Int.max / 4, count: rows * cols)
        var queue: [(Int, Int)] = []
        for r in 0..<rows {
            for c in 0..<cols {
                if gameMap.cell(row: r, col: c)?.povrsina == .more {
                    dist[r * cols + c] = 0
                    queue.append((r, c))
                }
            }
        }
        var head = 0
        while head < queue.count {
            let (r, c) = queue[head]
            head += 1
            let d = dist[r * cols + c]
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = r + dr, cc = c + dc
                guard rr >= 0, cc >= 0, rr < rows, cc < cols else { continue }
                let ii = rr * cols + cc
                guard dist[ii] > d + 1 else { continue }
                dist[ii] = d + 1
                queue.append((rr, cc))
            }
        }
        return dist
    }

    /// Postojeći izvor (`object_spring`) na rijeci ili uz nju — samo kad rijeka nema more, rub ni pad.
    private static func springRiverCells(
        gameMap: GameMap,
        wet: Set<Int>,
        rows: Int,
        cols: Int
    ) -> [(Int, Int)] {
        var seeds: [(Int, Int)] = []
        var seen = Set<Int>()
        for placement in gameMap.placements where placement.objectId == Spring.objectId {
            for coord in placement.coveredCoordinates() {
                var candidates = [coord]
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    candidates.append(MapCoordinate(row: coord.row + dr, col: coord.col + dc))
                }
                for cell in candidates {
                    guard cell.row >= 0, cell.col >= 0, cell.row < rows, cell.col < cols else { continue }
                    let i = cell.row * cols + cell.col
                    guard wet.contains(i), !seen.contains(i) else { continue }
                    seen.insert(i)
                    seeds.append((cell.row, cell.col))
                }
            }
        }
        return seeds
    }

    private static func smooth01(_ t: CGFloat) -> CGFloat {
        let x = min(1, max(0, t))
        return x * x * (3 - 2 * x)
    }

    /// Udaljenost jezerske ćelije do obale. Izlazak s mape nije obala — presjek ostaje dubok kao unutrašnjost.
    private static func lakeShoreDistanceCells(gameMap: GameMap, lakes: Set<Int>) -> [Int: Int] {
        let rows = gameMap.rows, cols = gameMap.cols
        func idx(_ r: Int, _ c: Int) -> Int { r * cols + c }
        var dist: [Int: Int] = [:]
        for i in lakes {
            let r = i / cols, c = i % cols
            var best = 24
            var found = false
            outer: for rad in 1...24 {
                for dr in -rad...rad {
                    for dc in -rad...rad {
                        guard max(abs(dr), abs(dc)) == rad else { continue }
                        let rr = r + dr, cc = c + dc
                        if rr < 0 || cc < 0 || rr >= rows || cc >= cols { continue }
                        if !lakes.contains(idx(rr, cc)) {
                            best = rad
                            found = true
                            break outer
                        }
                    }
                }
            }
            dist[i] = found ? best : 24
        }
        return dist
    }

    private static func lakeDepthMeters(shoreCells: Int) -> CGFloat {
        let t = smooth01(CGFloat(max(0, shoreCells - 1)) / max(lakeFullDepthCells, 1))
        return lakeShoreDepth + (lakeMaxDepth - lakeShoreDepth) * t
    }

    static func attach(to terrain: SCNNode, gameMap: GameMap) {
        terrain.childNode(withName: "inlandWater", recursively: false)?.removeFromParentNode()
        guard let node = makeNode(gameMap: gameMap) else { return }
        terrain.addChildNode(node)
    }

    static func makeNode(gameMap: GameMap) -> SCNNode? {
        let rows = gameMap.rows
        let cols = gameMap.cols
        guard rows > 0, cols > 0 else { return nil }

        let halfW = MapScale.worldWidth(cols: cols) / 2
        let halfH = MapScale.worldHeight(rows: rows) / 2
        let step = MapScale.worldUnitsPerMapCell
        let vodaClass = classifyVodaCells(gameMap: gameMap)

        var riverWaterVerts: [SCNVector3] = []
        var riverWaterUV: [CGPoint] = []
        var riverWaterIdx: [Int32] = []
        var lakeWaterVerts: [SCNVector3] = []
        var lakeWaterUV: [CGPoint] = []
        var lakeWaterIdx: [Int32] = []
        var swampWaterVerts: [SCNVector3] = []
        var swampWaterUV: [CGPoint] = []
        var swampWaterIdx: [Int32] = []
        var riverBedVerts: [SCNVector3] = []
        var riverBedUV: [CGPoint] = []
        var riverBedIdx: [Int32] = []
        var lakeBedVerts: [SCNVector3] = []
        var lakeBedUV: [CGPoint] = []
        var lakeBedIdx: [Int32] = []
        var swampBedVerts: [SCNVector3] = []
        var swampBedUV: [CGPoint] = []
        var swampBedIdx: [Int32] = []
        var riverWallVerts: [SCNVector3] = []
        var riverWallUV: [CGPoint] = []
        var riverWallIdx: [Int32] = []
        var lakeWallVerts: [SCNVector3] = []
        var lakeWallUV: [CGPoint] = []
        var lakeWallIdx: [Int32] = []
        var swampWallVerts: [SCNVector3] = []
        var swampWallUV: [CGPoint] = []
        var swampWallIdx: [Int32] = []
        /// Močvara na rubu mape: zelena ispuna vode u koritu, ne zemljani zid.
        var swampEdgeFillVerts: [SCNVector3] = []
        var swampEdgeFillUV: [CGPoint] = []
        var swampEdgeFillIdx: [Int32] = []
        /// Rub mape: zemlja od ruba vode do dna podzemlja, kao bokovi kopna.
        /// Močvara ostavlja korito otvoreno; zemlja ide samo ispod dna korita.
        var edgeWallVerts: [SCNVector3] = []
        var edgeWallNormals: [SCNVector3] = []
        var edgeWallUV: [CGPoint] = []
        var edgeWallIdx: [Int32] = []
        var riverFlow = SIMD2<Float>(1, 0)

        var lakeCells = Set<Int>()
        for r in 0..<rows {
            for c in 0..<cols where vodaClass[r * cols + c]?.isLake == true {
                lakeCells.insert(r * cols + c)
            }
        }
        let lakeShoreCells = lakeCells.isEmpty ? [:] : lakeShoreDistanceCells(gameMap: gameMap, lakes: lakeCells)

        func lakeDepthAtCell(row: Int, col: Int) -> CGFloat {
            guard row >= 0, col >= 0, row < rows, col < cols,
                  let d = lakeShoreCells[row * cols + col] else { return lakeShoreDepth }
            return lakeDepthMeters(shoreCells: d)
        }

        func lakeDepthWorld(x: CGFloat, z: CGFloat) -> CGFloat {
            let fx = (x + halfW) / max(step, 0.001) - 0.5
            let fz = (z + halfH) / max(step, 0.001) - 0.5
            let c0 = Int(floor(fx)), r0 = Int(floor(fz))
            let tx = fx - CGFloat(c0), tz = fz - CGFloat(r0)
            let d00 = lakeDepthAtCell(row: r0, col: c0)
            let d10 = lakeDepthAtCell(row: r0, col: c0 + 1)
            let d01 = lakeDepthAtCell(row: r0 + 1, col: c0)
            let d11 = lakeDepthAtCell(row: r0 + 1, col: c0 + 1)
            let a = d00 + (d10 - d00) * tx
            let b = d01 + (d11 - d01) * tx
            return a + (b - a) * tz
        }

        func lakeSurfaceWorld(x: CGFloat, z: CGFloat) -> CGFloat {
            let fx = (x + halfW) / max(step, 0.001)
            let fz = (z + halfH) / max(step, 0.001)
            let c0 = Int(floor(fx)), r0 = Int(floor(fz))
            let tx = fx - CGFloat(c0), tz = fz - CGFloat(r0)
            func vh(_ vr: Int, _ vc: Int) -> CGFloat {
                let rr = min(max(vr, 0), rows)
                let cc = min(max(vc, 0), cols)
                return gameMap.vertexHeightAt(vertexRow: rr, vertexCol: cc)
            }
            let h00 = vh(r0, c0), h01 = vh(r0, c0 + 1), h10 = vh(r0 + 1, c0), h11 = vh(r0 + 1, c0 + 1)
            let a = h00 + (h01 - h00) * tx
            let b = h10 + (h11 - h10) * tx
            return a + (b - a) * tz - riverSurfaceDrop
        }

        func lakeBedHeight(x: CGFloat, z: CGFloat) -> CGFloat {
            let n = sin(Double(x) * 1.7 + Double(z) * 0.9) * 0.035
                + sin(Double(x) * 0.55 - Double(z) * 1.3) * 0.025
            return lakeSurfaceWorld(x: x, z: z) - lakeDepthWorld(x: x, z: z) + CGFloat(n)
        }

        /// Vanjski bok korita na rubu mape, zemlja do dna kao kopno.
        func addEarthEdgeWall(
            x0: CGFloat, y0: CGFloat, x1: CGFloat, y1: CGFloat,
            topH: CGFloat, botH: CGFloat,
            outward: SCNVector3
        ) {
            guard topH > botH + 0.02 else { return }
            let v = [
                SCNVector3(x0, y0, botH),
                SCNVector3(x1, y1, botH),
                SCNVector3(x1, y1, topH),
                SCNVector3(x0, y0, topH)
            ]
            let b = Int32(edgeWallVerts.count)
            edgeWallVerts.append(contentsOf: v)
            for _ in 0..<4 {
                edgeWallNormals.append(outward)
                edgeWallUV.append(.zero)
            }
            let e1 = SCNVector3(v[1].x - v[0].x, v[1].y - v[0].y, v[1].z - v[0].z)
            let e2 = SCNVector3(v[2].x - v[0].x, v[2].y - v[0].y, v[2].z - v[0].z)
            let nx = e1.y * e2.z - e1.z * e2.y
            let ny = e1.z * e2.x - e1.x * e2.z
            let nz = e1.x * e2.y - e1.y * e2.x
            let aligned = nx * outward.x + ny * outward.y + nz * outward.z >= 0
            if aligned {
                edgeWallIdx.append(contentsOf: [b, b + 1, b + 2, b, b + 2, b + 3])
            } else {
                edgeWallIdx.append(contentsOf: [b, b + 2, b + 1, b, b + 3, b + 2])
            }
        }

        func addWaterCell(
            x0: CGFloat, x1: CGFloat, z0: CGFloat, z1: CGFloat,
            surfaceH: CGFloat,
            intoVerts: inout [SCNVector3],
            intoUV: inout [CGPoint],
            intoIdx: inout [Int32],
            lift: CGFloat = 0.04,
            surfaceAt: ((CGFloat, CGFloat) -> CGFloat)? = nil
        ) {
            let n = waterSubdiv
            let base = Int32(intoVerts.count)
            for i in 0...n {
                for j in 0...n {
                    let fx = CGFloat(i) / CGFloat(n)
                    let fz = CGFloat(j) / CGFloat(n)
                    let x = x0 + (x1 - x0) * fx
                    let z = z0 + (z1 - z0) * fz
                    let y = surfaceAt?(x, z) ?? (surfaceH + lift)
                    intoVerts.append(SCNVector3(x, -z, y))
                    intoUV.append(CGPoint(x: (x + halfW) / max(halfW * 2, 1), y: (z + halfH) / max(halfH * 2, 1)))
                }
            }
            let stride = n + 1
            for i in 0..<n {
                for j in 0..<n {
                    let a = base + Int32(i * stride + j)
                    let b = base + Int32(i * stride + j + 1)
                    let c = base + Int32((i + 1) * stride + j + 1)
                    let d = base + Int32((i + 1) * stride + j)
                    // +Z prema gore (isti smjer kao SeaBasin). Inače back-face cull sakrije površinu.
                    intoIdx.append(contentsOf: [a, b, c, a, c, d])
                }
            }
        }

        /// Močvara na rubu mape: zelena voda od površine do dna korita.
        func addSwampEdgeWaterFill(
            x0: CGFloat, y0: CGFloat, x1: CGFloat, y1: CGFloat,
            surfaceH: CGFloat, bedH: CGFloat
        ) {
            let topZ = surfaceH - 0.04
            let botZ = bedH + 0.05
            let len = hypot(x1 - x0, y1 - y0)
            guard len > 0.01, topZ > botZ else { return }
            let segs = max(1, Int(ceil(Double(len / max(step, 1)))))
            for iu in 0..<segs {
                let u0 = CGFloat(iu) / CGFloat(segs)
                let u1 = CGFloat(iu + 1) / CGFloat(segs)
                func corner(_ u: CGFloat, _ v: CGFloat) -> (SCNVector3, CGPoint) {
                    let x = x0 + (x1 - x0) * u
                    let y = y0 + (y1 - y0) * u
                    let h = botZ + (topZ - botZ) * v
                    return (SCNVector3(x, y, h), CGPoint(x: u * len / 4, y: v))
                }
                let (p00, uv00) = corner(u0, 0)
                let (p10, uv10) = corner(u1, 0)
                let (p11, uv11) = corner(u1, 1)
                let (p01, uv01) = corner(u0, 1)
                let b = Int32(swampEdgeFillVerts.count)
                swampEdgeFillVerts.append(contentsOf: [p00, p10, p11, p01])
                swampEdgeFillUV.append(contentsOf: [uv00, uv10, uv11, uv01])
                swampEdgeFillIdx.append(contentsOf: [b, b + 1, b + 2, b, b + 2, b + 3])
                swampEdgeFillIdx.append(contentsOf: [b, b + 3, b + 2, b, b + 2, b + 1])
            }
        }

        /// Okomiti zid korita. Vrh malo ISPOD površine — inače z-fight / treperenje izbliza.
        func addFillWall(
            x0: CGFloat, y0: CGFloat, x1: CGFloat, y1: CGFloat,
            topH: CGFloat,
            intoVerts: inout [SCNVector3],
            intoUV: inout [CGPoint],
            intoIdx: inout [Int32],
            bothSides: Bool = true,
            botH: CGFloat? = nil,
            botH1: CGFloat? = nil
        ) {
            let topZ = topH + fillTop - 0.06
            let botA = (botH ?? (topH - basinDepth)) + 0.03
            let botB = (botH1 ?? botH ?? (topH - basinDepth)) + 0.03
            let len = hypot(x1 - x0, y1 - y0)
            guard len > 0.01, topZ > min(botA, botB) else { return }
            let segs = max(1, Int(ceil(Double(len / max(step, 1)))))
            for iu in 0..<segs {
                let u0 = CGFloat(iu) / CGFloat(segs)
                let u1 = CGFloat(iu + 1) / CGFloat(segs)
                func corner(_ u: CGFloat, _ v: CGFloat) -> (SCNVector3, CGPoint) {
                    let x = x0 + (x1 - x0) * u
                    let y = y0 + (y1 - y0) * u
                    let botZ = botA + (botB - botA) * u
                    let h = botZ + (topZ - botZ) * v
                    return (SCNVector3(x, y, h), CGPoint(x: u * len / 4, y: v))
                }
                let (p00, uv00) = corner(u0, 0)
                let (p10, uv10) = corner(u1, 0)
                let (p11, uv11) = corner(u1, 1)
                let (p01, uv01) = corner(u0, 1)
                let b = Int32(intoVerts.count)
                intoVerts.append(contentsOf: [p00, p10, p11, p01])
                intoUV.append(contentsOf: [uv00, uv10, uv11, uv01])
                intoIdx.append(contentsOf: [b, b + 1, b + 2, b, b + 2, b + 3])
                if bothSides {
                    intoIdx.append(contentsOf: [b, b + 3, b + 2, b, b + 2, b + 1])
                }
            }
        }

        func neighborSameKind(row: Int, col: Int, swamp: Bool) -> Bool {
            guard gameMap.isValid(MapCoordinate(row: row, col: col)) else { return false }
            let s = gameMap.cell(row: row, col: col)?.povrsina
            if swamp { return s == .mocvara }
            // Rijeka/jezero i more su jedna voda na ušću — bez zida između ploha.
            return s == .voda || s == .more
        }

        /// 0 uzvodno, 1 na ušću. More je visina 0; rijeka se diže da nestane stepenica.
        let seaDistGrid: [Int]? = gameMapHasSea(gameMap) ? distanceToSea(gameMap) : nil
        func mouthInfluence(row: Int, col: Int) -> CGFloat {
            guard let seaDistGrid, row >= 0, col >= 0, row < rows, col < cols else { return 0 }
            let pov = gameMap.cell(row: row, col: col)?.povrsina
            // Proširena ploha u more mora ostati na visini mora.
            if pov == .more {
                for dr in -1...1 {
                    for dc in -1...1 {
                        let rr = row + dr, cc = col + dc
                        guard rr >= 0, cc >= 0, rr < rows, cc < cols else { continue }
                        if gameMap.cell(row: rr, col: cc)?.povrsina == .voda,
                           seaDistGrid[rr * cols + cc] <= 1 {
                            return 1
                        }
                    }
                }
                return 0
            }
            guard pov == .voda else { return 0 }
            let dist = seaDistGrid[row * cols + col]
            if dist <= 1 { return 1 }
            if dist >= 5 { return 0 }
            let t = CGFloat(5 - dist) / 4
            return t * t * (3 - 2 * t)
        }
        func sampleMouthInfluence(x: CGFloat, z: CGFloat) -> CGFloat {
            let fx = (x + halfW) / max(step, 0.001) - 0.5
            let fz = (z + halfH) / max(step, 0.001) - 0.5
            let c0 = Int(floor(fx)), r0 = Int(floor(fz))
            let tx = fx - CGFloat(c0), tz = fz - CGFloat(r0)
            let i00 = mouthInfluence(row: r0, col: c0)
            let i10 = mouthInfluence(row: r0, col: c0 + 1)
            let i01 = mouthInfluence(row: r0 + 1, col: c0)
            let i11 = mouthInfluence(row: r0 + 1, col: c0 + 1)
            let a = i00 + (i10 - i00) * tx
            let b = i01 + (i11 - i01) * tx
            return a + (b - a) * tz
        }
        let mouthExtend: CGFloat = 0.14
        func riverMouthSurface(baseH: CGFloat) -> (CGFloat, CGFloat) -> CGFloat {
            { x, z in
                let inf = sampleMouthInfluence(x: x, z: z)
                let inland = baseH + 0.02 * (1 - inf)
                return inland + (0 - inland) * inf
            }
        }

        enum InlandKind { case river, lake, swamp }

        func appendBed(
            kind: InlandKind,
            x0: CGFloat, x1: CGFloat, z0: CGFloat, z1: CGFloat, bot: CGFloat
        ) {
            func add(_ verts: inout [SCNVector3], _ uvs: inout [CGPoint], _ idxs: inout [Int32]) {
                let b = Int32(verts.count)
                verts.append(contentsOf: [
                    SCNVector3(x0, -z0, bot), SCNVector3(x1, -z0, bot),
                    SCNVector3(x1, -z1, bot), SCNVector3(x0, -z1, bot)
                ])
                // World UV — tileable swamp_bottom / mulj.
                let uw = max(halfW * 2, 1)
                let uh = max(halfH * 2, 1)
                uvs.append(contentsOf: [
                    CGPoint(x: (x0 + halfW) / uw, y: (z0 + halfH) / uh),
                    CGPoint(x: (x1 + halfW) / uw, y: (z0 + halfH) / uh),
                    CGPoint(x: (x1 + halfW) / uw, y: (z1 + halfH) / uh),
                    CGPoint(x: (x0 + halfW) / uw, y: (z1 + halfH) / uh)
                ])
                idxs.append(contentsOf: [b, b + 3, b + 2, b, b + 2, b + 1])
            }
            switch kind {
            case .river: add(&riverBedVerts, &riverBedUV, &riverBedIdx)
            case .lake:  add(&lakeBedVerts, &lakeBedUV, &lakeBedIdx)
            case .swamp: add(&swampBedVerts, &swampBedUV, &swampBedIdx)
            }
        }

        /// Jezero: dno prati nagib — pliće uz obalu, dublje prema sredini.
        func appendLakeBed(x0: CGFloat, x1: CGFloat, z0: CGFloat, z1: CGFloat) {
            let n = lakeBedSubdiv
            let base = Int32(lakeBedVerts.count)
            let uw = max(halfW * 2, 1)
            let uh = max(halfH * 2, 1)
            for i in 0...n {
                for j in 0...n {
                    let fx = CGFloat(i) / CGFloat(n)
                    let fz = CGFloat(j) / CGFloat(n)
                    let x = x0 + (x1 - x0) * fx
                    let z = z0 + (z1 - z0) * fz
                    let bot = lakeBedHeight(x: x, z: z)
                    lakeBedVerts.append(SCNVector3(x, -z, bot))
                    lakeBedUV.append(CGPoint(x: (x + halfW) / uw, y: (z + halfH) / uh))
                }
            }
            let stride = n + 1
            for i in 0..<n {
                for j in 0..<n {
                    let a = base + Int32(i * stride + j)
                    let b = base + Int32(i * stride + j + 1)
                    let c = base + Int32((i + 1) * stride + j + 1)
                    let d = base + Int32((i + 1) * stride + j)
                    lakeBedIdx.append(contentsOf: [a, b, c, a, c, d])
                }
            }
        }

        /// Rub prema kopnu / drugoj vrsti: zatvara korito. Unutarnji rubovi (voda|voda) se
        /// ne crtaju da nema rešetke ispod površine — ali rub oblika MORA imati zid.
        func appendWalls(
            kind: InlandKind, swampFlag: Bool,
            row: Int, col: Int,
            x0: CGFloat, x1: CGFloat, z0: CGFloat, z1: CGFloat,
            surfaceH: CGFloat,
            landH: CGFloat
        ) {
            var wallV: [SCNVector3]
            var wallU: [CGPoint]
            var wallI: [Int32]
            switch kind {
            case .river: wallV = riverWallVerts; wallU = riverWallUV; wallI = riverWallIdx
            case .lake:  wallV = lakeWallVerts;  wallU = lakeWallUV;  wallI = lakeWallIdx
            case .swamp: wallV = swampWallVerts; wallU = swampWallUV; wallI = swampWallIdx
            }
            let edgeBot = -UndergroundTerrain.filledHeight
            func lakeBot(_ x: CGFloat, _ z: CGFloat) -> CGFloat? {
                kind == .lake ? lakeBedHeight(x: x, z: z) : nil
            }
            func edgeOrBank(
                neighborRow: Int, neighborCol: Int,
                xA: CGFloat, yA: CGFloat, xB: CGFloat, yB: CGFloat,
                zA: CGFloat, zB: CGFloat,
                outward: SCNVector3
            ) {
                let offMap = !gameMap.isValid(MapCoordinate(row: neighborRow, col: neighborCol))
                if offMap {
                    // Močvara: presjek korita — muljeviti rub, zelena voda, dno. Zemlja tek ispod korita.
                    if kind == .swamp {
                        addFillWall(
                            x0: xA, y0: yA, x1: xB, y1: yB, topH: landH,
                            intoVerts: &wallV, intoUV: &wallU, intoIdx: &wallI, bothSides: true,
                            botH: surfaceH, botH1: surfaceH
                        )
                        addSwampEdgeWaterFill(
                            x0: xA, y0: yA, x1: xB, y1: yB,
                            surfaceH: surfaceH, bedH: surfaceH - basinDepth
                        )
                        addFillWall(
                            x0: xA, y0: yA, x1: xB, y1: yB, topH: surfaceH,
                            intoVerts: &wallV, intoUV: &wallU, intoIdx: &wallI, bothSides: true,
                            botH: surfaceH - basinDepth, botH1: surfaceH - basinDepth
                        )
                        addEarthEdgeWall(
                            x0: xA, y0: yA, x1: xB, y1: yB,
                            topH: surfaceH - basinDepth, botH: edgeBot, outward: outward
                        )
                        return
                    }
                    addEarthEdgeWall(
                        x0: xA, y0: yA, x1: xB, y1: yB,
                        topH: landH, botH: edgeBot, outward: outward
                    )
                    return
                }
                guard !neighborSameKind(row: neighborRow, col: neighborCol, swamp: swampFlag) else { return }
                addFillWall(
                    x0: xA, y0: yA, x1: xB, y1: yB, topH: surfaceH,
                    intoVerts: &wallV, intoUV: &wallU, intoIdx: &wallI, bothSides: true,
                    botH: lakeBot(xA, zA), botH1: lakeBot(xB, zB)
                )
            }
            // Lokalni Y = −map Z: sjever +Y, jug −Y, zapad −X, istok +X.
            edgeOrBank(neighborRow: row - 1, neighborCol: col,
                       xA: x0, yA: -z0, xB: x1, yB: -z0, zA: z0, zB: z0,
                       outward: SCNVector3(0, 1, 0))
            edgeOrBank(neighborRow: row + 1, neighborCol: col,
                       xA: x1, yA: -z1, xB: x0, yB: -z1, zA: z1, zB: z1,
                       outward: SCNVector3(0, -1, 0))
            edgeOrBank(neighborRow: row, neighborCol: col - 1,
                       xA: x0, yA: -z0, xB: x0, yB: -z1, zA: z0, zB: z1,
                       outward: SCNVector3(-1, 0, 0))
            edgeOrBank(neighborRow: row, neighborCol: col + 1,
                       xA: x1, yA: -z1, xB: x1, yB: -z0, zA: z1, zB: z0,
                       outward: SCNVector3(1, 0, 0))
            switch kind {
            case .river: riverWallVerts = wallV; riverWallUV = wallU; riverWallIdx = wallI
            case .lake:  lakeWallVerts = wallV;  lakeWallUV = wallU;  lakeWallIdx = wallI
            case .swamp: swampWallVerts = wallV; swampWallUV = wallU; swampWallIdx = wallI
            }
        }

        var any = false
        for r in 0..<rows {
            for c in 0..<cols {
                guard let pov = gameMap.cell(row: r, col: c)?.povrsina else { continue }
                let swamp = pov == .mocvara
                let voda = pov == .voda
                guard swamp || voda else { continue }
                any = true
                let x0 = -halfW + CGFloat(c) * step
                let x1 = -halfW + CGFloat(c + 1) * step
                let z0 = -halfH + CGFloat(r) * step
                let z1 = -halfH + CGFloat(r + 1) * step
                var wx0 = x0, wx1 = x1, wz0 = z0, wz1 = z1
                let h = (
                    gameMap.vertexHeightAt(vertexRow: r, vertexCol: c)
                    + gameMap.vertexHeightAt(vertexRow: r, vertexCol: c + 1)
                    + gameMap.vertexHeightAt(vertexRow: r + 1, vertexCol: c)
                    + gameMap.vertexHeightAt(vertexRow: r + 1, vertexCol: c + 1)
                ) * 0.25
                let kind: InlandKind
                // Močvara dublje ispod ruba; rijeka/jezero malo ispod kopna da se vidi obala.
                let waterTop = swamp ? (h - swampSurfaceDrop) : (h - riverSurfaceDrop)
                if swamp {
                    kind = .swamp
                    addWaterCell(x0: x0, x1: x1, z0: z0, z1: z1, surfaceH: waterTop,
                                 intoVerts: &swampWaterVerts, intoUV: &swampWaterUV, intoIdx: &swampWaterIdx,
                                 lift: 0.02)
                } else {
                    let cls = vodaClass[r * cols + c] ?? WaterClass(isLake: false, flow: SIMD2(1, 0))
                    // Na ušću preklopi plohu u more da valovi i visina nemaju šav.
                    if gameMap.cell(row: r - 1, col: c)?.povrsina == .more { wz0 -= mouthExtend }
                    if gameMap.cell(row: r + 1, col: c)?.povrsina == .more { wz1 += mouthExtend }
                    if gameMap.cell(row: r, col: c - 1)?.povrsina == .more { wx0 -= mouthExtend }
                    if gameMap.cell(row: r, col: c + 1)?.povrsina == .more { wx1 += mouthExtend }
                    let mouthSurface = riverMouthSurface(baseH: waterTop)
                    if cls.isLake {
                        kind = .lake
                        addWaterCell(x0: wx0, x1: wx1, z0: wz0, z1: wz1, surfaceH: waterTop,
                                     intoVerts: &lakeWaterVerts, intoUV: &lakeWaterUV, intoIdx: &lakeWaterIdx,
                                     lift: 0.02, surfaceAt: mouthSurface)
                    } else {
                        kind = .river
                        if simd_length(cls.flow) > 0.1 { riverFlow = cls.flow }
                        addWaterCell(x0: wx0, x1: wx1, z0: wz0, z1: wz1, surfaceH: waterTop,
                                     intoVerts: &riverWaterVerts, intoUV: &riverWaterUV, intoIdx: &riverWaterIdx,
                                     lift: 0.02, surfaceAt: mouthSurface)
                    }
                }
                // Dno + samo vanjski rubni zidovi (kontinuirana ispuna — bez kocki po ćeliji).
                if kind == .lake {
                    appendLakeBed(x0: x0, x1: x1, z0: z0, z1: z1)
                } else {
                    appendBed(kind: kind, x0: x0, x1: x1, z0: z0, z1: z1, bot: waterTop - basinDepth)
                }
                appendWalls(kind: kind, swampFlag: swamp, row: r, col: c,
                            x0: x0, x1: x1, z0: z0, z1: z1, surfaceH: waterTop, landH: h)
            }
        }
        guard any else { return nil }

        func makeNormals(vertices: [SCNVector3], indices: [Int32]) -> [SCNVector3] {
            var acc = Array(repeating: SCNVector3(0, 0, 0), count: vertices.count)
            for i in stride(from: 0, to: indices.count, by: 3) {
                let ia = Int(indices[i]), ib = Int(indices[i + 1]), ic = Int(indices[i + 2])
                let a = vertices[ia], b = vertices[ib], c = vertices[ic]
                let e1 = SCNVector3(b.x - a.x, b.y - a.y, b.z - a.z)
                let e2 = SCNVector3(c.x - a.x, c.y - a.y, c.z - a.z)
                let nx = e1.y * e2.z - e1.z * e2.y
                let ny = e1.z * e2.x - e1.x * e2.z
                let nz = e1.x * e2.y - e1.y * e2.x
                acc[ia].x += nx; acc[ia].y += ny; acc[ia].z += nz
                acc[ib].x += nx; acc[ib].y += ny; acc[ib].z += nz
                acc[ic].x += nx; acc[ic].y += ny; acc[ic].z += nz
            }
            return acc.map { n in
                let len = sqrt(n.x * n.x + n.y * n.y + n.z * n.z)
                guard len > 1e-6 else { return SCNVector3(0, 0, 1) }
                return SCNVector3(n.x / len, n.y / len, n.z / len)
            }
        }

        func makeGeo(vertices: [SCNVector3], uvs: [CGPoint], indices: [Int32], upward: Bool, normals explicitNormals: [SCNVector3]? = nil) -> SCNGeometry {
            let normals = explicitNormals
                ?? (upward
                    ? vertices.map { _ in SCNVector3(0, 0, 1) }
                    : makeNormals(vertices: vertices, indices: indices))
            let uvData = uvs.map { [Float($0.x), Float($0.y)] }.flatMap { $0 }
            let uvSource = SCNGeometrySource(
                data: Data(bytes: uvData, count: uvData.count * MemoryLayout<Float>.size),
                semantic: .texcoord,
                vectorCount: uvs.count,
                usesFloatComponents: true,
                componentsPerVector: 2,
                bytesPerComponent: MemoryLayout<Float>.size,
                dataOffset: 0,
                dataStride: MemoryLayout<Float>.size * 2
            )
            return SCNGeometry(
                sources: [
                    SCNGeometrySource(vertices: vertices),
                    SCNGeometrySource(normals: normals),
                    uvSource
                ],
                elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)]
            )
        }

        func solidMat(_ color: NSColor) -> SCNMaterial {
            let m = SCNMaterial()
            m.lightingModel = .lambert
            m.diffuse.contents = color
            m.isDoubleSided = true
            m.writesToDepthBuffer = true
            m.readsFromDepthBuffer = true
            return m
        }

        /// Rubni zidovi: neprozirni (vidljivi s boka / ruba mape).
        func wallMat(_ color: NSColor) -> SCNMaterial {
            let m = SCNMaterial()
            m.lightingModel = .constant
            var r: CGFloat = 0.25, g: CGFloat = 0.65, b: CGFloat = 0.85
            if let rgb = color.usingColorSpace(.deviceRGB) ?? color.usingColorSpace(.genericRGB) {
                r = rgb.redComponent; g = rgb.greenComponent; b = rgb.blueComponent
            }
            m.diffuse.contents = NSColor(calibratedRed: r, green: g, blue: b, alpha: 1)
            m.transparency = 0
            m.isDoubleSided = true
            m.writesToDepthBuffer = false
            m.readsFromDepthBuffer = true
            return m
        }

        let root = SCNNode()
        root.name = "inlandWater"

        func addBedNode(name: String, verts: [SCNVector3], uvs: [CGPoint], idxs: [Int32], color: NSColor, swamp: Bool = false, riverBed: Bool = false) {
            guard !idxs.isEmpty else { return }
            let geo = makeGeo(vertices: verts, uvs: uvs, indices: idxs, upward: false)
            if swamp {
                let mat = SCNMaterial()
                SwampTextures.applyBottom(to: mat)
                geo.materials = [mat]
            } else if riverBed {
                let mat = SCNMaterial()
                SwampTextures.applyRiverBottom(to: mat)
                geo.materials = [mat]
            } else {
                geo.materials = [solidMat(color)]
            }
            let n = SCNNode(geometry: geo)
            n.name = name
            n.renderingOrder = 35
            root.addChildNode(n)
        }
        func addWallNode(name: String, verts: [SCNVector3], uvs: [CGPoint], idxs: [Int32], color: NSColor) {
            guard !idxs.isEmpty else { return }
            let geo = makeGeo(vertices: verts, uvs: uvs, indices: idxs, upward: false)
            geo.materials = [wallMat(color)]
            let n = SCNNode(geometry: geo)
            n.name = name
            n.renderingOrder = 40
            n.castsShadow = false
            root.addChildNode(n)
        }
        addBedNode(name: "inlandRiverBed", verts: riverBedVerts, uvs: riverBedUV, idxs: riverBedIdx, color: bedRiver, riverBed: true)
        addBedNode(name: "inlandLakeBed", verts: lakeBedVerts, uvs: lakeBedUV, idxs: lakeBedIdx, color: bedLake, riverBed: true)
        addBedNode(name: "inlandSwampBed", verts: swampBedVerts, uvs: swampBedUV, idxs: swampBedIdx, color: bedSwamp, swamp: true)
        // Volumen = kontinuirani rubni zidovi (ne kocke po ćeliji). Mokri mulj, ne plastična plava ispuna.
        addWallNode(name: "inlandRiverWalls", verts: riverWallVerts, uvs: riverWallUV, idxs: riverWallIdx,
                    color: NSColor(calibratedRed: 0.28, green: 0.30, blue: 0.22, alpha: 1))
        addWallNode(name: "inlandLakeWalls", verts: lakeWallVerts, uvs: lakeWallUV, idxs: lakeWallIdx,
                    color: NSColor(calibratedRed: 0.26, green: 0.30, blue: 0.24, alpha: 1))
        addWallNode(name: "inlandSwampWalls", verts: swampWallVerts, uvs: swampWallUV, idxs: swampWallIdx,
                    color: NSColor(calibratedRed: 0.20, green: 0.24, blue: 0.14, alpha: 1))
        if !swampEdgeFillIdx.isEmpty {
            let geo = makeGeo(
                vertices: swampEdgeFillVerts, uvs: swampEdgeFillUV, indices: swampEdgeFillIdx,
                upward: false
            )
            let mat = SCNMaterial()
            mat.lightingModel = .constant
            // Ista zelena kao plitka močvarna voda u shaderu.
            mat.diffuse.contents = NSColor(calibratedRed: 0.18, green: 0.40, blue: 0.12, alpha: 1)
            mat.isDoubleSided = true
            mat.writesToDepthBuffer = false
            mat.readsFromDepthBuffer = true
            geo.materials = [mat]
            let n = SCNNode(geometry: geo)
            n.name = "inlandSwampMapEdgeFill"
            n.renderingOrder = 42
            n.castsShadow = false
            root.addChildNode(n)
        }
        if !edgeWallIdx.isEmpty {
            let geo = makeGeo(
                vertices: edgeWallVerts, uvs: edgeWallUV, indices: edgeWallIdx,
                upward: false, normals: edgeWallNormals
            )
            let mat = SCNMaterial()
            EarthGroundMaterial.applyTerrain(mat, map: gameMap)
            mat.isDoubleSided = true
            mat.writesToDepthBuffer = true
            mat.readsFromDepthBuffer = true
            geo.materials = [mat]
            let n = SCNNode(geometry: geo)
            n.name = "inlandMapEdgeWalls"
            n.renderingOrder = 20
            n.castsShadow = false
            root.addChildNode(n)
        }

        if !riverWaterIdx.isEmpty {
            let mat = SCNMaterial()
            RiverWaterShader.applyRiverSurface(to: mat, gameMap: gameMap, flowDir: riverFlow)
            let geo = makeGeo(vertices: riverWaterVerts, uvs: riverWaterUV, indices: riverWaterIdx, upward: true)
            geo.materials = [mat]
            let n = SCNNode(geometry: geo)
            n.name = "inlandRiverWater"
            n.renderingOrder = 45
            n.castsShadow = false
            root.addChildNode(n)
        }
        if !lakeWaterIdx.isEmpty {
            let mat = SCNMaterial()
            RiverWaterShader.applyLakeSurface(to: mat, gameMap: gameMap)
            let geo = makeGeo(vertices: lakeWaterVerts, uvs: lakeWaterUV, indices: lakeWaterIdx, upward: true)
            geo.materials = [mat]
            let n = SCNNode(geometry: geo)
            n.name = "inlandLakeWater"
            n.renderingOrder = 45
            n.castsShadow = false
            root.addChildNode(n)
        }
        if !swampWaterIdx.isEmpty {
            let mat = SCNMaterial()
            RiverWaterShader.applySwampSurface(to: mat, gameMap: gameMap)
            let geo = makeGeo(vertices: swampWaterVerts, uvs: swampWaterUV, indices: swampWaterIdx, upward: true)
            geo.materials = [mat]
            let n = SCNNode(geometry: geo)
            n.name = "inlandSwampWater"
            n.renderingOrder = 45
            n.castsShadow = false
            root.addChildNode(n)
        }

        root.categoryBitMask = 1
        root.renderingOrder = -98
        return root.childNodes.isEmpty ? nil : root
    }
}
