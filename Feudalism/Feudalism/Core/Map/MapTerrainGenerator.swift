//
//  MapTerrainGenerator.swift
//  Feudalism
//
//  Proceduralna generacija terena za Map Editor — slideri (rijeke, jezera, močvare,
//  more, plodno, željezo, kamen, pustinja, brda). Bez hardkodiranog „levela”.
//

import CoreGraphics
import Foundation

/// Parametri generacije (0…1). Veličina mape bira se zasebno (preset).
///
/// **Podjela mape:** `landMass + sea == 1` (cijela mapa).
/// **Od kopna:** rijeke / jezera / močvare / plodno / rude / pustinja / stabla
/// su udjeli **od ćelija kopna**, ne od cijele mape.
struct MapGenerationParams: Equatable {
    /// Udio kopna na mapi (0…1). More = 1 − landMass.
    var landMass: Double = 0.70
    /// Udio mora na mapi (0…1). Uvijek `1 - landMass` nakon sync-a.
    var sea: Double = 0.30
    /// Udio kopna → rijeke (voda na kopnu).
    var rivers: Double = 0.08
    /// Udio kopna → jezera.
    var lakes: Double = 0.06
    /// Udio kopna → močvare.
    var swamps: Double = 0.08
    /// Udio kopna → plodna zemlja.
    var fertile: Double = 0.22
    /// Udio kopna → željezna ruda.
    var iron: Double = 0.04
    /// Udio kopna → kamen.
    var stone: Double = 0.05
    /// Udio kopna → pustinja.
    var desert: Double = 0.08
    /// Jačina brda (visina), ne udio površine.
    var hills: Double = 0.35
    /// Broj početnih pozicija: 1 = solo builder, 2…8 = više lordova.
    var startPositions: Int = 1
    /// Gustoća stabala kao udio pogodnog kopna.
    var trees: Double = 0.28
    /// Koliki dio stabala ide u šume (grupe); ostatak je razbacan.
    var forest: Double = 0.55
    /// Sjeme (isti seed = ista mapa).
    var seed: UInt64 = UInt64.random(in: 1...UInt64.max)

    static let `default` = MapGenerationParams()

    /// Drži `landMass + sea == 1` (izvor istine = landMass).
    mutating func syncLandSeaFromLand() {
        landMass = min(1, max(0, landMass))
        sea = 1 - landMass
    }

    /// Drži `landMass + sea == 1` (izvor istine = sea).
    mutating func syncLandSeaFromSea() {
        sea = min(1, max(0, sea))
        landMass = 1 - sea
    }

    var clampedStartPositions: Int {
        min(GameMap.maxLordStarts, max(1, startPositions))
    }

    /// Slot kataloga prema broju startova.
    var catalogSlot: MapEditorSlot {
        MapEditorSlot.fromStartCount(clampedStartPositions)
    }

    /// Načini igre koje mapa podržava (1 dvorac vs više).
    var allowedGameModes: [GameModeKind] {
        GameModeKind.allowed(forLordStartCount: clampedStartPositions)
    }

    var preferredGameMode: GameModeKind {
        GameModeKind.preferred(forLordStartCount: clampedStartPositions)
    }

    mutating func randomizeSeed() {
        seed = UInt64.random(in: 1...UInt64.max)
    }
}

/// Generira ćelije + visine vrhova prema parametrima.
enum MapTerrainGenerator {

    static func generate(
        rows: Int,
        cols: Int,
        params: MapGenerationParams
    ) -> (cells: [String: MapCell], vertexHeights: [String: CGFloat]) {
        var cells = GameMap.makeGrid(rows: rows, cols: cols)
        var heights = GameMap.makeInitialVertexHeights(rows: rows, cols: cols)
        guard rows > 0, cols > 0 else { return (cells, heights) }

        let seed = params.seed
        let landNoise = NoiseField(seed: seed ^ 0xA11CE)
        let moistNoise = NoiseField(seed: seed ^ 0xB00B5)
        let heightNoise = NoiseField(seed: seed ^ 0xDECADE)

        // 1) Visine (brda)
        if params.hills > 0.02 {
            let amp = CGFloat(params.hills) * 8
            for key in heights.keys {
                let parts = key.split(separator: ",")
                guard parts.count == 2, let r = Int(parts[0]), let c = Int(parts[1]) else { continue }
                let n = heightNoise.fbm(x: Double(c) / 40, y: Double(r) / 40, octaves: 3)
                heights[key] = TerrainHeight.clamp(CGFloat(n - 0.45) * amp)
            }
        }

        // 2) Bazno kopno / more — točan udio ćelija (landMass + sea = 1).
        var synced = params
        synced.syncLandSeaFromLand()
        let landFrac = synced.landMass
        applyLandSeaQuota(
            cells: &cells,
            rows: rows,
            cols: cols,
            landFraction: landFrac,
            noise: landNoise
        )
        let landCellCount = cells.values.reduce(0) { $0 + ($1.povrsina == .more ? 0 : 1) }
        let landN = Double(max(1, landCellCount))

        // 3) Jezera — cilj ≈ lakes × kopno ćelija.
        if params.lakes > 0.005, landCellCount > 0 {
            var remaining = max(1, Int((landN * params.lakes).rounded()))
            var i = 0
            while remaining > 0, i < 80 {
                defer { i += 1 }
                var rng = SplitMix64(seed: seed &+ UInt64(i) &* 0x9E37)
                guard let (cr, cc) = randomLandCell(cells: cells, rows: rows, cols: cols, rng: &rng) else { break }
                let radius = max(2, min(14, Int(2 + sqrt(Double(remaining)) * 0.45)))
                let before = remaining
                remaining -= paintBlobCount(
                    cells: &cells,
                    rows: rows, cols: cols,
                    centerRow: cr, centerCol: cc,
                    radius: radius,
                    noise: moistNoise,
                    surface: .voda,
                    skipSea: true,
                    maxCells: remaining
                )
                if remaining == before { break }
            }
        }

        // 4) Rijeke — duljina / broj od udjela kopna.
        if params.rivers > 0.005, landCellCount > 0 {
            let targetCells = max(1, Int((landN * params.rivers).rounded()))
            let width = max(1, min(3, Int(1 + params.rivers * 8)))
            let cellsPerRiver = max(cols / 2, 40)
            let riverCount = max(1, min(12, (targetCells + cellsPerRiver - 1) / cellsPerRiver))
            for i in 0..<riverCount {
                carveRiver(
                    cells: &cells,
                    rows: rows, cols: cols,
                    seed: seed &+ UInt64(i) &* 91_827,
                    width: width,
                    noise: moistNoise
                )
            }
        }

        // 5) Močvare — ≈ swamps × preostalo tlo (uz vodu jače).
        if params.swamps > 0.005 {
            paintLandFraction(
                cells: &cells,
                rows: rows, cols: cols,
                fraction: params.swamps,
                noise: moistNoise,
                saltX: 0, saltY: 0,
                scale: 28,
                hosts: [.tlo, .trava, .plodna],
                preferNearWater: true,
                surface: .mocvara
            )
        }

        // 6) Plodno — ≈ fertile × preostalo tlo.
        if params.fertile > 0.005 {
            paintLandFraction(
                cells: &cells,
                rows: rows, cols: cols,
                fraction: params.fertile,
                noise: landNoise,
                saltX: 9, saltY: 3,
                scale: 32,
                hosts: [.tlo],
                preferNearWater: false,
                surface: .plodna
            )
        }

        // 7) Pustinja — ≈ desert × preostalo tlo.
        if params.desert > 0.005 {
            paintLandFraction(
                cells: &cells,
                rows: rows, cols: cols,
                fraction: params.desert,
                noise: landNoise,
                saltX: 2, saltY: 7,
                scale: 45,
                hosts: [.tlo],
                preferNearWater: false,
                surface: .pustinja
            )
        }

        // 8) Željezo / kamen — nakon startova, ravnomjerno po lordu (applyDecorations).

        // 9) Obala uz more
        for r in 0..<rows {
            for c in 0..<cols {
                let id = MapCoordinate(row: r, col: c).cellId
                guard var cell = cells[id],
                      cell.povrsina == .tlo || cell.povrsina == .trava || cell.povrsina == .plodna || cell.povrsina == .pustinja
                else { continue }
                if hasNeighborSea(cells: cells, row: r, col: c, rows: rows, cols: cols) {
                    cell.applySurface(.obala)
                    cells[id] = cell
                }
            }
        }

        return (cells, heights)
    }

    /// Početna mjesta, uravnotežena ruda po lordu, pa stabla / šume.
    static func applyDecorations(to map: GameMap, params: MapGenerationParams) {
        placeLordStarts(on: map, count: params.clampedStartPositions, seed: params.seed)
        placeBalancedOres(
            on: map,
            iron: params.iron,
            stone: params.stone,
            seed: params.seed &+ 0x0BEEF
        )
        placeTrees(on: map, treeDensity: params.trees, forestShare: params.forest, seed: params.seed &+ 0x7EEE)
    }

    /// Isti budžet željeza / kamena uz svaki start — udio od kopna, fer po lordu.
    static func placeBalancedOres(on map: GameMap, iron: Double, stone: Double, seed: UInt64) {
        let starts = map.orderedLordStarts
        guard !starts.isEmpty else { return }
        var landCells = 0
        for r in 0..<map.rows {
            for c in 0..<map.cols {
                guard let cell = map.cell(row: r, col: c), cell.povrsina != .more else { continue }
                landCells += 1
            }
        }
        let lords = Double(max(1, starts.count))
        let landN = Double(max(1, landCells))
        let ironPer = iron > 0.005 ? max(1, Int((landN * iron / lords).rounded())) : 0
        let stonePer = stone > 0.005 ? max(1, Int((landN * stone / lords).rounded())) : 0
        guard ironPer > 0 || stonePer > 0 else { return }
        var rng = SplitMix64(seed: seed)
        for (index, start) in starts.enumerated() {
            if ironPer > 0 {
                paintOreNearStart(
                    on: map,
                    start: start,
                    allStarts: starts,
                    deposit: .iron,
                    surface: .zeljezo,
                    cellBudget: ironPer,
                    rng: &rng,
                    salt: UInt64(index) &* 0x1111
                )
            }
            if stonePer > 0 {
                paintOreNearStart(
                    on: map,
                    start: start,
                    allStarts: starts,
                    deposit: .stone,
                    surface: .kamen,
                    cellBudget: stonePer,
                    rng: &rng,
                    salt: UInt64(index) &* 0x2222 &+ 17
                )
            }
        }
        map.objectWillChange.send()
    }

    private static func paintOreNearStart(
        on map: GameMap,
        start: MapCoordinate,
        allStarts: [MapCoordinate],
        deposit: ResourceType,
        surface: PovrsinaType,
        cellBudget: Int,
        rng: inout SplitMix64,
        salt: UInt64
    ) {
        _ = salt
        let minR = max(10.0, Double(min(map.rows, map.cols)) * 0.06)
        let maxR = max(minR + 6, Double(min(map.rows, map.cols)) * 0.18)
        var remaining = cellBudget
        let patches = max(1, min(3, cellBudget / 10))
        for _ in 0..<patches {
            guard remaining > 0 else { break }
            guard let center = orePatchCenter(
                map: map,
                start: start,
                allStarts: allStarts,
                minR: minR,
                maxR: maxR,
                rng: &rng
            ) else { break }
        let want = max(4, remaining / patches)
        let painted = paintOreBlob(on: map, center: center, deposit: deposit, surface: surface, maxCells: min(remaining, want + Int(rng.next() % 6)), rng: &rng)
            remaining -= painted
        }
        while remaining > 0 {
            guard let center = orePatchCenter(map: map, start: start, allStarts: allStarts, minR: minR, maxR: maxR, rng: &rng) else { break }
            let painted = paintOreBlob(on: map, center: center, deposit: deposit, surface: surface, maxCells: remaining, rng: &rng)
            if painted == 0 { break }
            remaining -= painted
        }
    }

    private static func orePatchCenter(
        map: GameMap,
        start: MapCoordinate,
        allStarts: [MapCoordinate],
        minR: Double,
        maxR: Double,
        rng: inout SplitMix64
    ) -> MapCoordinate? {
        for _ in 0..<40 {
            let angle = Double(rng.next() % 360) * (.pi / 180)
            let dist = minR + Double(rng.next() % UInt64(max(1, Int(maxR - minR))))
            let row = Int((Double(start.row) + sin(angle) * dist).rounded())
            let col = Int((Double(start.col) + cos(angle) * dist).rounded())
            guard map.isValid(MapCoordinate(row: row, col: col)) else { continue }
            guard let cell = map.cell(row: row, col: col), isOreHost(cell) else { continue }
            let farFromOthers = allStarts.allSatisfy { other in
                other.row == start.row && other.col == start.col
                    || hypot(Double(row - other.row), Double(col - other.col)) >= minR * 0.85
            }
            if farFromOthers { return MapCoordinate(row: row, col: col) }
        }
        return nil
    }

    private static func paintOreBlob(
        on map: GameMap,
        center: MapCoordinate,
        deposit: ResourceType,
        surface: PovrsinaType,
        maxCells: Int,
        rng: inout SplitMix64
    ) -> Int {
        let radius = max(2, Int(2 + sqrt(Double(maxCells)) * 0.7))
        var painted = 0
        var coords: [MapCoordinate] = []
        for r in max(0, center.row - radius)...min(map.rows - 1, center.row + radius) {
            for c in max(0, center.col - radius)...min(map.cols - 1, center.col + radius) {
                let dr = r - center.row, dc = c - center.col
                let dist = sqrt(Double(dr * dr + dc * dc))
                let wobble = Double(rng.next() % 100) / 100.0
                guard dist <= Double(radius) - 0.3 + wobble else { continue }
                guard let cell = map.cell(row: r, col: c), isOreHost(cell) else { continue }
                coords.append(MapCoordinate(row: r, col: c))
            }
        }
        coords.shuffle(using: &rng)
        for coord in coords.prefix(maxCells) {
            map.setSurface(at: coord, surface, publish: false)
            map.setDeposit(at: coord, deposit, publish: false)
            painted += 1
        }
        return painted
    }

    private static func isOreHost(_ cell: MapCell) -> Bool {
        switch cell.povrsina {
        case .tlo, .trava, .plodna, .pustinja, .obala: return cell.buildable && cell.resource == nil
        default: return false
        }
    }

    /// Razmaknuta startna mjesta na građevnom kopnu.
    static func placeLordStarts(on map: GameMap, count: Int, seed: UInt64) {
        let n = min(GameMap.maxLordStarts, max(1, count))
        let candidates = buildableLandCells(on: map)
        guard !candidates.isEmpty else { return }
        var rng = SplitMix64(seed: seed ^ 0x57A27)
        let minDist = max(12.0, Double(min(map.rows, map.cols)) * 0.12)
        var chosen: [MapCoordinate] = []
        var pool = candidates.shuffled(using: &rng)
        for _ in 0..<n {
            var picked: MapCoordinate?
            for coord in pool {
                let ok = chosen.allSatisfy {
                    hypot(Double(coord.row - $0.row), Double(coord.col - $0.col)) >= minDist
                }
                if ok {
                    picked = coord
                    break
                }
            }
            if picked == nil, let fallback = pool.first { picked = fallback }
            guard let coord = picked else { break }
            chosen.append(coord)
            pool.removeAll { $0.row == coord.row && $0.col == coord.col }
        }
        var starts: [Int: MapCoordinate] = [:]
        for (i, coord) in chosen.enumerated() {
            starts[i + 1] = coord
        }
        map.replaceLordStarts(starts)
    }

    /// Stabla: dio u šumskim grupama, ostatak razbacan. `forestShare` = udio u šumi.
    static func placeTrees(on map: GameMap, treeDensity: Double, forestShare: Double, seed: UInt64) {
        guard treeDensity > 0.02 else { return }
        let starts = map.orderedLordStarts
        let land = plantableLandCells(on: map).filter { cell in
            starts.allSatisfy { hypot(Double(cell.row - $0.row), Double(cell.col - $0.col)) >= 8 }
        }
        guard !land.isEmpty else { return }
        let area = Double(land.count)
        // treeDensity = udio pogodnog kopna (svaka “ćelija” ≈ jedno stablo uz dimenzije objekta).
        let total = max(1, Int((area * treeDensity * 0.12).rounded()))
        let forestCount = Int(Double(total) * min(1, max(0, forestShare)))
        let scatteredCount = max(0, total - forestCount)
        var rng = SplitMix64(seed: seed)

        if forestCount > 0 {
            let patchCount = max(1, forestCount / 14)
            var remaining = forestCount
            for p in 0..<patchCount {
                guard remaining > 0 else { break }
                let center = land[Int(rng.next() % UInt64(land.count))]
                let radius = 3 + Int(rng.next() % 5)
                let inPatch = min(remaining, 8 + Int(rng.next() % 12))
                placeTreeCluster(
                    on: map,
                    around: center,
                    count: inPatch,
                    radius: radius,
                    rng: &rng,
                    preferFir: p % 2 == 0
                )
                remaining -= inPatch
            }
            if remaining > 0, let center = land.randomElement(using: &rng) {
                placeTreeCluster(on: map, around: center, count: remaining, radius: 6, rng: &rng, preferFir: false)
            }
        }

        var placed = 0
        var attempts = 0
        while placed < scatteredCount, attempts < scatteredCount * 40 {
            attempts += 1
            let coord = land[Int(rng.next() % UInt64(land.count))]
            let kind = rng.next() % 5
            let (objectId, w, h): (String, Int, Int) = {
                switch kind {
                case 0: return (Fir.objectId, ObjectDimensions.fir.cellWidth, ObjectDimensions.fir.cellHeight)
                case 1: return (Oak.objectId, ObjectDimensions.oak.cellWidth, ObjectDimensions.oak.cellHeight)
                default: return (Tree.objectId, ObjectDimensions.tree.cellWidth, ObjectDimensions.tree.cellHeight)
                }
            }()
            if map.place(objectId: objectId, width: w, height: h, atRow: coord.row, col: coord.col, publish: false) != nil {
                placed += 1
            }
        }
        map.objectWillChange.send()
    }

    private static func placeTreeCluster(
        on map: GameMap,
        around center: MapCoordinate,
        count: Int,
        radius: Int,
        rng: inout SplitMix64,
        preferFir: Bool
    ) {
        var placed = 0
        var attempts = 0
        while placed < count, attempts < count * 25 {
            attempts += 1
            let dr = Int(rng.next() % UInt64(radius * 2 + 1)) - radius
            let dc = Int(rng.next() % UInt64(radius * 2 + 1)) - radius
            let row = center.row + dr
            let col = center.col + dc
            guard map.isValid(MapCoordinate(row: row, col: col)) else { continue }
            guard let cell = map.cell(row: row, col: col), isPlantable(cell) else { continue }
            let roll = rng.next() % 10
            let (objectId, w, h): (String, Int, Int)
            if preferFir, roll < 6 {
                objectId = Fir.objectId
                w = ObjectDimensions.fir.cellWidth
                h = ObjectDimensions.fir.cellHeight
            } else if roll < 2 {
                objectId = Oak.objectId
                w = ObjectDimensions.oak.cellWidth
                h = ObjectDimensions.oak.cellHeight
            } else {
                objectId = Tree.objectId
                w = ObjectDimensions.tree.cellWidth
                h = ObjectDimensions.tree.cellHeight
            }
            if map.place(objectId: objectId, width: w, height: h, atRow: row, col: col, publish: false) != nil {
                placed += 1
            }
        }
    }

    /// Stabla samo na zelenoj površini (obično tlo / plodna).
    private static func isPlantable(_ cell: MapCell) -> Bool {
        BuildRules.greenSurfaces.contains(cell.povrsina) && cell.buildable
    }

    private static func isBuildableStart(_ cell: MapCell) -> Bool {
        switch cell.povrsina {
        case .tlo, .trava, .plodna: return cell.buildable
        default: return false
        }
    }

    private static func plantableLandCells(on map: GameMap) -> [MapCoordinate] {
        var list: [MapCoordinate] = []
        for r in 0..<map.rows {
            for c in 0..<map.cols {
                guard let cell = map.cell(row: r, col: c), isPlantable(cell) else { continue }
                list.append(MapCoordinate(row: r, col: c))
            }
        }
        return list
    }

    private static func buildableLandCells(on map: GameMap) -> [MapCoordinate] {
        var list: [MapCoordinate] = []
        let margin = 4
        for r in margin..<(map.rows - margin) {
            for c in margin..<(map.cols - margin) {
                guard let cell = map.cell(row: r, col: c), isBuildableStart(cell) else { continue }
                // Malo ravnog prostora oko starta (3×3).
                var flat = true
                for dr in -1...1 where flat {
                    for dc in -1...1 {
                        guard let n = map.cell(row: r + dr, col: c + dc), isBuildableStart(n) else {
                            flat = false
                            break
                        }
                    }
                }
                if flat { list.append(MapCoordinate(row: r, col: c)) }
            }
        }
        return list.isEmpty ? plantableLandCells(on: map) : list
    }

    // MARK: - Helpers

    /// Točan broj kopno/more ćelija prema `landFraction` (0…1).
    private static func applyLandSeaQuota(
        cells: inout [String: MapCell],
        rows: Int,
        cols: Int,
        landFraction: Double,
        noise: NoiseField
    ) {
        let total = rows * cols
        let targetLand = min(total, max(0, Int((Double(total) * min(1, max(0, landFraction))).rounded())))
        if targetLand <= 0 {
            for r in 0..<rows {
                for c in 0..<cols {
                    let id = MapCoordinate(row: r, col: c).cellId
                    guard var cell = cells[id] else { continue }
                    cell.applySurface(.more)
                    cell.seaDepth = UndergroundTerrain.defaultSeaDepth
                    cell.resource = nil
                    cells[id] = cell
                }
            }
            return
        }
        if targetLand >= total {
            for r in 0..<rows {
                for c in 0..<cols {
                    let id = MapCoordinate(row: r, col: c).cellId
                    guard var cell = cells[id] else { continue }
                    cell.applySurface(.tlo)
                    cell.resource = nil
                    cells[id] = cell
                }
            }
            return
        }

        var ranked: [(id: String, score: Double)] = []
        ranked.reserveCapacity(total)
        for r in 0..<rows {
            for c in 0..<cols {
                let id = MapCoordinate(row: r, col: c).cellId
                let edge = edgeFactor(row: r, col: c, rows: rows, cols: cols)
                let n = noise.fbm(x: Double(c) / 55, y: Double(r) / 55, octaves: 4)
                // Viši score → vjerojatnije kopno (unutrašnjost + visoki noise).
                let landScore = n * 0.72 + (1.0 - edge) * 0.28
                ranked.append((id, landScore))
            }
        }
        ranked.sort { $0.score > $1.score }
        var landIds = Set<String>(minimumCapacity: targetLand)
        for i in 0..<targetLand {
            landIds.insert(ranked[i].id)
        }
        for r in 0..<rows {
            for c in 0..<cols {
                let id = MapCoordinate(row: r, col: c).cellId
                guard var cell = cells[id] else { continue }
                if landIds.contains(id) {
                    cell.applySurface(.tlo)
                    cell.resource = nil
                } else {
                    cell.applySurface(.more)
                    cell.seaDepth = UndergroundTerrain.defaultSeaDepth
                    cell.resource = nil
                }
                cells[id] = cell
            }
        }
    }

    /// Oboboji ≈ `fraction` ćelija među host površinama (udio od trenutnog skupa).
    private static func paintLandFraction(
        cells: inout [String: MapCell],
        rows: Int,
        cols: Int,
        fraction: Double,
        noise: NoiseField,
        saltX: Double,
        saltY: Double,
        scale: Double,
        hosts: Set<PovrsinaType>,
        preferNearWater: Bool,
        surface: PovrsinaType
    ) {
        let frac = min(1, max(0, fraction))
        guard frac > 0 else { return }
        var candidates: [(id: String, score: Double)] = []
        for r in 0..<rows {
            for c in 0..<cols {
                let id = MapCoordinate(row: r, col: c).cellId
                guard let cell = cells[id], hosts.contains(cell.povrsina) else { continue }
                var score = noise.fbm(x: Double(c) / scale + saltX, y: Double(r) / scale + saltY, octaves: 2)
                if preferNearWater, hasNeighborWater(cells: cells, row: r, col: c, rows: rows, cols: cols) {
                    score += 0.2
                }
                candidates.append((id, score))
            }
        }
        guard !candidates.isEmpty else { return }
        let want = max(1, Int((Double(candidates.count) * frac).rounded()))
        candidates.sort { $0.score > $1.score }
        for i in 0..<min(want, candidates.count) {
            let id = candidates[i].id
            guard var cell = cells[id] else { continue }
            cell.applySurface(surface)
            if surface == .mocvara || surface == .pustinja {
                cell.resource = nil
            }
            cells[id] = cell
        }
    }

    private static func randomLandCell(
        cells: [String: MapCell],
        rows: Int,
        cols: Int,
        rng: inout SplitMix64
    ) -> (Int, Int)? {
        for _ in 0..<40 {
            let r = Int(rng.next() % UInt64(max(1, rows)))
            let c = Int(rng.next() % UInt64(max(1, cols)))
            if cells[MapCoordinate(row: r, col: c).cellId]?.povrsina != .more {
                return (r, c)
            }
        }
        return nil
    }

    private static func edgeFactor(row: Int, col: Int, rows: Int, cols: Int) -> Double {
        let dr = Double(min(row, rows - 1 - row)) / Double(max(1, rows / 2))
        let dc = Double(min(col, cols - 1 - col)) / Double(max(1, cols / 2))
        return 1.0 - min(1.0, min(dr, dc) * 2.2)
    }

    private static func hasNeighborWater(cells: [String: MapCell], row: Int, col: Int, rows: Int, cols: Int) -> Bool {
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let rr = row + dr, cc = col + dc
            guard rr >= 0, cc >= 0, rr < rows, cc < cols else { continue }
            if let s = cells[MapCoordinate(row: rr, col: cc).cellId]?.povrsina, s == .voda || s == .mocvara {
                return true
            }
        }
        return false
    }

    private static func hasNeighborSea(cells: [String: MapCell], row: Int, col: Int, rows: Int, cols: Int) -> Bool {
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let rr = row + dr, cc = col + dc
            guard rr >= 0, cc >= 0, rr < rows, cc < cols else { continue }
            if cells[MapCoordinate(row: rr, col: cc).cellId]?.povrsina == .more { return true }
        }
        return false
    }

    private static func paintBlob(
        cells: inout [String: MapCell],
        rows: Int, cols: Int,
        centerRow: Int, centerCol: Int,
        radius: Int,
        noise: NoiseField,
        surface: PovrsinaType,
        skipSea: Bool
    ) {
        _ = paintBlobCount(
            cells: &cells,
            rows: rows, cols: cols,
            centerRow: centerRow, centerCol: centerCol,
            radius: radius,
            noise: noise,
            surface: surface,
            skipSea: skipSea,
            maxCells: Int.max
        )
    }

    @discardableResult
    private static func paintBlobCount(
        cells: inout [String: MapCell],
        rows: Int, cols: Int,
        centerRow: Int, centerCol: Int,
        radius: Int,
        noise: NoiseField,
        surface: PovrsinaType,
        skipSea: Bool,
        maxCells: Int
    ) -> Int {
        var painted = 0
        for r in max(0, centerRow - radius)...min(rows - 1, centerRow + radius) {
            for c in max(0, centerCol - radius)...min(cols - 1, centerCol + radius) {
                guard painted < maxCells else { return painted }
                let dr = r - centerRow, dc = c - centerCol
                let dist = sqrt(Double(dr * dr + dc * dc))
                let wobble = noise.value(x: Double(c) * 0.2, y: Double(r) * 0.2) * 1.5
                guard dist <= Double(radius) + wobble else { continue }
                let id = MapCoordinate(row: r, col: c).cellId
                guard var cell = cells[id] else { continue }
                if skipSea, cell.povrsina == .more { continue }
                if cell.povrsina == surface { continue }
                cell.applySurface(surface)
                cell.resource = nil
                if surface == .more {
                    cell.seaDepth = UndergroundTerrain.defaultSeaDepth
                }
                cells[id] = cell
                painted += 1
            }
        }
        return painted
    }

    private static func carveRiver(
        cells: inout [String: MapCell],
        rows: Int, cols: Int,
        seed: UInt64,
        width: Int,
        noise: NoiseField
    ) {
        var rng = SplitMix64(seed: seed)
        var r = Int(rng.next() % UInt64(max(1, rows)))
        var c = 0
        let steps = cols + rows
        var dr = 0
        var dc = 1
        for step in 0..<steps {
            for wr in -width...width {
                for wc in -width...width {
                    let rr = r + wr, cc = c + wc
                    guard rr >= 0, cc >= 0, rr < rows, cc < cols else { continue }
                    if abs(wr) + abs(wc) > width { continue }
                    let id = MapCoordinate(row: rr, col: cc).cellId
                    guard var cell = cells[id], cell.povrsina != PovrsinaType.more else { continue }
                    cell.applySurface(PovrsinaType.voda)
                    cell.resource = nil
                    cells[id] = cell
                }
            }
            let turn = noise.value(x: Double(step) * 0.15, y: Double(seed % 1000))
            if turn > 0.65 { dr = Int(rng.next() % 3) - 1 }
            if turn < 0.35 { dc = max(0, min(1, dc + (Int(rng.next() % 3) - 1))) }
            r = max(0, min(rows - 1, r + dr))
            c = max(0, min(cols - 1, c + max(1, dc)))
            if c >= cols - 1 { break }
        }
    }
}

// MARK: - Noise / RNG

private struct NoiseField {
    let seed: UInt64

    func value(x: Double, y: Double) -> Double {
        let x0 = Int(floor(x)), y0 = Int(floor(y))
        let fx = x - Double(x0), fy = y - Double(y0)
        let sx = fx * fx * (3 - 2 * fx), sy = fy * fy * (3 - 2 * fy)
        let a = lattice(x0, y0), b = lattice(x0 + 1, y0)
        let c = lattice(x0, y0 + 1), d = lattice(x0 + 1, y0 + 1)
        let top = a + (b - a) * sx
        let bottom = c + (d - c) * sx
        return top + (bottom - top) * sy
    }

    func fbm(x: Double, y: Double, octaves: Int) -> Double {
        var amp = 1.0, freq = 1.0, sum = 0.0, norm = 0.0
        for _ in 0..<max(1, octaves) {
            sum += value(x: x * freq, y: y * freq) * amp
            norm += amp
            amp *= 0.5
            freq *= 2.03
        }
        return norm > 0 ? sum / norm : 0
    }

    private func lattice(_ x: Int, _ y: Int) -> Double {
        var h = seed
        h ^= UInt64(bitPattern: Int64(x)) &* 0x9E37_79B9_7F4A_7C15
        h ^= UInt64(bitPattern: Int64(y)) &* 0xC2B2_AE3D_27D4_EB4F
        h ^= h >> 31
        h = h &* 0xBF58_476D_1CE4_E5B9
        h ^= h >> 29
        return Double(h & 0xFFFF) / Double(0xFFFF)
    }
}
