//
//  MapTerrainGenerator.swift
//  Feudalism
//
//  Proceduralna generacija terena za Map Editor — slideri (rijeke, jezera, močvare,
//  more, plodno, željezo, kamen, pustinja, brda). Bez hardkodiranog „levela”.
//  Pravila: more na rubu, bez otoka osim načina Otok, rijeke se spajaju i vijugaju,
//  rijeka nije kratka i završava u moru, uz jezero (s razmakom kopna ili obale), drugoj rijeci ili na rubu mape,
//  rijeka i jezero se ne dodiruju ni rubom ni kutom,
//  rijeka ne ide kroz močvaru i ne izlazi iz nje, jezera i močvare odvojene od mora,
//  plodno u grupama uz vodu, pustinja je jedna cjelina, bez zelenog u pustinji, stabla uz zeleno,
//  dvorac (lord start) stoji samo na tlu — 8×8 podloga od obične zemlje.
//

import CoreGraphics
import Foundation

/// Oblik obale kad more postoji. Zadano je uvala: kopno, more na rubu, bez otoka.
enum CoastShape: String, CaseIterable, Identifiable, Equatable {
    case otok
    case uvala
    case poluotok

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .otok: return "Otok"
        case .uvala: return "Uvala"
        case .poluotok: return "Poluotok"
        }
    }
}

/// Parametri generacije. Veličina mape bira se zasebno (preset).
///
/// **Podjela mape:** `landMass + sea == 1` (cijela mapa).
/// **Od kopna:** zemlja je ostatak. Rijeke, jezera, močvare, oranice, pustinja,
/// kamen i željezo i dalje su kopno, ali smanjuju površinu obične zemlje.
/// Zbroj tih udjela ne smije prijeći kopno.
/// **Rijeke:** cijeli broj 0…12.
struct MapGenerationParams: Equatable {
    /// Udio kopna na mapi (0…1). More = 1 − landMass.
    var landMass: Double = 0.70
    /// Udio mora na mapi (0…1). Uvijek `1 - landMass` nakon sync-a.
    var sea: Double = 0.30
    /// Oblik obale. Koristi se samo kad je more > 0. Zadano: uvala, bez otoka.
    var coastShape: CoastShape = .uvala
    /// Broj rijeka (0…12).
    var rivers: Int = 3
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
    /// Gustoća stabala uz more, kad šuma postoji.
    var treesBySea: Double = 0.18
    /// Gustoća palmi na pijesku, kad šuma i pijesak postoje.
    var treesOnSand: Double = 0.16
    /// Gustoća stabala na oranicama, kad šuma i plodno postoje.
    var treesOnFarmland: Double = 0.28
    /// Gustoća vrba uz rijeku ili jezero, kad šuma i voda postoje.
    var treesByWater: Double = 0.22
    /// Gustoća trstike na rubu močvare, kad šuma i močvara postoje.
    var reedsInSwamp: Double = 0.42
    /// Sjeme (isti seed = ista mapa).
    var seed: UInt64 = UInt64.random(in: 1...UInt64.max)

    static let `default` = MapGenerationParams()
    static let maxRivers = 12
    /// Procijenjeni udio kopna koji jedna rijeka zauzme.
    static let riverLandSharePerRiver = 0.008
    static let landFeatureEpsilon = 0.005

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

    var clampedRivers: Int {
        min(Self.maxRivers, max(0, rivers))
    }

    var hasSea: Bool { sea > 0.000_5 }

    var hasSand: Bool { desert > Self.landFeatureEpsilon || hasSea }
    var hasSwamp: Bool { swamps > Self.landFeatureEpsilon }
    var hasFarmland: Bool { fertile > Self.landFeatureEpsilon }
    var hasRiverOrLake: Bool { clampedRivers > 0 || lakes > Self.landFeatureEpsilon }

    /// Šumska staništa se nude tek kad šuma postoji.
    var forestHabitatsVisible: Bool { forest > Self.landFeatureEpsilon }

    var showsTreesBySeaSlider: Bool { forestHabitatsVisible && hasSea }
    var showsPalmSlider: Bool { forestHabitatsVisible && hasSand }
    var showsFarmlandTreeSlider: Bool { forestHabitatsVisible && hasFarmland }
    var showsWillowSlider: Bool { forestHabitatsVisible && hasRiverOrLake }
    var showsReedSlider: Bool { forestHabitatsVisible && hasSwamp }

    /// Procijenjeni udio kopna pod rijekama.
    var riverLandShare: Double {
        Double(clampedRivers) * Self.riverLandSharePerRiver
    }

    /// Zbroj udjela kopna koji nisu obična zemlja.
    var claimedLandShare: Double {
        let shares = max(0, lakes) + max(0, swamps) + max(0, fertile)
            + max(0, desert) + max(0, iron) + max(0, stone) + riverLandShare
        return min(1, shares)
    }

    /// Ostatak kopna: obična zemlja. Počinje kao 100% kopna.
    var earthShare: Double {
        max(0, 1 - claimedLandShare)
    }

    /// Najveći udio koji jedan klizač kopna smije uzeti, uz ostale udjele.
    func remainingLandShare(excluding feature: LandCompositionFeature) -> Double {
        var claimed = riverLandShare
        if feature != .lakes { claimed += max(0, lakes) }
        if feature != .swamps { claimed += max(0, swamps) }
        if feature != .fertile { claimed += max(0, fertile) }
        if feature != .desert { claimed += max(0, desert) }
        if feature != .iron { claimed += max(0, iron) }
        if feature != .stone { claimed += max(0, stone) }
        if feature == .rivers {
            claimed = max(0, lakes) + max(0, swamps) + max(0, fertile)
                + max(0, desert) + max(0, iron) + max(0, stone)
        }
        return max(0, 1 - claimed)
    }

    var maxAllowedRivers: Int {
        let room = remainingLandShare(excluding: .rivers)
        let byLand = Int((room / Self.riverLandSharePerRiver).rounded(.down))
        return min(Self.maxRivers, max(0, byLand))
    }

    mutating func setLandShare(_ feature: LandCompositionFeature, _ value: Double) {
        let cap = remainingLandShare(excluding: feature)
        let next = min(cap, min(1, max(0, value)))
        switch feature {
        case .lakes: lakes = next
        case .swamps: swamps = next
        case .fertile: fertile = next
        case .desert: desert = next
        case .iron: iron = next
        case .stone: stone = next
        case .rivers: break
        }
    }

    mutating func setRiverCount(_ count: Int) {
        rivers = min(maxAllowedRivers, max(0, count))
    }

    /// Drži zbroj kopnenih udjela unutar kopna. Zemlja ostaje ostatak.
    mutating func clampLandComposition() {
        lakes = min(1, max(0, lakes))
        swamps = min(1, max(0, swamps))
        fertile = min(1, max(0, fertile))
        desert = min(1, max(0, desert))
        iron = min(1, max(0, iron))
        stone = min(1, max(0, stone))
        rivers = clampedRivers
        treesBySea = min(1, max(0, treesBySea))
        treesOnSand = min(1, max(0, treesOnSand))
        treesOnFarmland = min(1, max(0, treesOnFarmland))
        treesByWater = min(1, max(0, treesByWater))
        reedsInSwamp = min(1, max(0, reedsInSwamp))

        let fractional = lakes + swamps + fertile + desert + iron + stone
        let riverShare = riverLandShare
        if fractional + riverShare > 1 {
            let roomForFractions = max(0, 1 - riverShare)
            if fractional > 0, roomForFractions < fractional {
                let scale = roomForFractions / fractional
                lakes *= scale
                swamps *= scale
                fertile *= scale
                desert *= scale
                iron *= scale
                stone *= scale
            }
            while rivers > 0, riverLandShare + lakes + swamps + fertile + desert + iron + stone > 1 {
                rivers -= 1
            }
        }
        rivers = min(clampedRivers, maxAllowedRivers)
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

/// Kopneni udio koji smanjuje običnu zemlju, a ostaje kopno.
enum LandCompositionFeature {
    case rivers
    case lakes
    case swamps
    case fertile
    case desert
    case iron
    case stone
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

        var synced = params
        synced.syncLandSeaFromLand()
        synced.clampLandComposition()

        var grid = TerrainGrid(rows: rows, cols: cols, fill: .tlo)
        var rng = SplitMix64(seed: seed ^ 0xC0A57)

        // 2) Kopno / more na rubu + oblik obale.
        applyCoastalLandSea(
            grid: &grid,
            landFraction: synced.landMass,
            coastShape: synced.hasSea ? synced.coastShape : .uvala,
            noise: landNoise,
            rng: &rng
        )

        let landCellCount = grid.count { $0 != .more }
        let landN = Double(max(1, landCellCount))

        // 3) Jezera — zatvorene kotline, odvojene od mora.
        var lakeMask = [Bool](repeating: false, count: rows * cols)
        if synced.lakes > 0.005, landCellCount > 0 {
            placeLakes(
                grid: &grid,
                lakeMask: &lakeMask,
                targetCells: max(1, Int((landN * synced.lakes).rounded())),
                noise: moistNoise,
                rng: &rng
            )
        }

        // 4) Rijeke — zadani broj, tok prema moru uz blagi zavoj, spajanje bez križanja.
        if synced.clampedRivers > 0, landCellCount > 0 {
            carveRiverNetwork(
                grid: &grid,
                lakeMask: lakeMask,
                count: synced.clampedRivers,
                seed: seed,
                noise: moistNoise
            )
            separateLakesFromSea(grid: &grid, lakeMask: &lakeMask)
            separateLakesFromRivers(grid: &grid, lakeMask: lakeMask)
        }

        // 5) Močvare — uz vodu jače, bez dodira s morem.
        //    Rijeka ne ide kroz močvaru. Ako bi močvara skratila tok, koridor ostaje otvoren.
        if synced.swamps > 0.005 {
            paintLandFraction(
                grid: &grid,
                fraction: synced.swamps,
                noise: moistNoise,
                saltX: 0, saltY: 0,
                scale: 28,
                hosts: [.tlo, .trava, .plodna],
                preferNearWater: true,
                surface: .mocvara,
                minSeaDistance: 3
            )
            separateSwampsFromSea(grid: &grid)
            keepRiversClearOfSwamps(grid: &grid, lakeMask: lakeMask)
            separateSwampsFromSea(grid: &grid)
        }
        finishRiverNetwork(grid: &grid, lakeMask: lakeMask, noise: moistNoise)
        separateLakesFromRivers(grid: &grid, lakeMask: lakeMask)
        finishRiverNetwork(grid: &grid, lakeMask: lakeMask, noise: moistNoise)

        // 6) Plodno — grupe oko rijeka, jezera i močvara, dio i dalje od vode.
        if synced.fertile > 0.005 {
            paintFertile(
                grid: &grid,
                fraction: synced.fertile,
                noise: landNoise,
                rng: &rng
            )
        }

        // 7) Pustinja — jedna spojena cjelina, ≈ desert × preostalo tlo.
        if synced.desert > 0.005 {
            paintConnectedDesert(
                grid: &grid,
                fraction: synced.desert,
                noise: landNoise,
                rng: &rng
            )
        }
        purgeGreenSurroundedByDesert(grid: &grid)
        groupFertilePatches(grid: &grid)
        purgeGreenSurroundedByDesert(grid: &grid)

        // 8) Obala uz more
        paintShores(grid: &grid)

        // 9) Završna pravila: more na rubu, otoci samo u načinu Otok, jezero i močvara ≠ more.
        var optionalLakeMask: [Bool]? = lakeMask
        enforceCoastRules(
            grid: &grid,
            lakeMask: &optionalLakeMask,
            allowIsland: synced.hasSea && synced.coastShape == .otok
        )
        if let optionalLakeMask { lakeMask = optionalLakeMask }
        separateLakesFromSea(grid: &grid, lakeMask: &lakeMask)
        separateSwampsFromSea(grid: &grid)
        paintShores(grid: &grid)
        separateLakesFromSea(grid: &grid, lakeMask: &lakeMask)
        separateSwampsFromSea(grid: &grid)
        groupFertilePatches(grid: &grid)
        purgeGreenSurroundedByDesert(grid: &grid)
        paintShores(grid: &grid)
        separateSwampsFromSea(grid: &grid)
        keepRiversClearOfSwamps(grid: &grid, lakeMask: lakeMask)
        separateSwampsFromSea(grid: &grid)
        trimLakeSpurs(grid: &grid, lakeMask: &lakeMask)
        finishRiverNetwork(grid: &grid, lakeMask: lakeMask, noise: moistNoise)
        keepRiversClearOfSwamps(grid: &grid, lakeMask: lakeMask)
        purgeOrphanWater(grid: &grid, lakeMask: &lakeMask)
        finishRiverNetwork(grid: &grid, lakeMask: lakeMask, noise: moistNoise)
        trimLakeSpurs(grid: &grid, lakeMask: &lakeMask)
        purgeOrphanWater(grid: &grid, lakeMask: &lakeMask)
        enforceGeneratedWaterShapes(grid: &grid, lakeMask: &lakeMask)
        keepRiversClearOfSwamps(grid: &grid, lakeMask: lakeMask)
        enforceGeneratedWaterShapes(grid: &grid, lakeMask: &lakeMask)
        keepRiversClearOfSwamps(grid: &grid, lakeMask: lakeMask)
        enforceGeneratedWaterShapes(grid: &grid, lakeMask: &lakeMask)
        keepRiversClearOfSwamps(grid: &grid, lakeMask: lakeMask)
        separateLakesFromRivers(grid: &grid, lakeMask: lakeMask)
        finishRiverNetwork(grid: &grid, lakeMask: lakeMask, noise: moistNoise)
        keepRiversClearOfSwamps(grid: &grid, lakeMask: lakeMask)
        enforceGeneratedWaterShapes(grid: &grid, lakeMask: &lakeMask)
        separateLakesFromRivers(grid: &grid, lakeMask: lakeMask)
        finishRiverNetwork(grid: &grid, lakeMask: lakeMask, noise: moistNoise)
        enforceGeneratedWaterShapes(grid: &grid, lakeMask: &lakeMask)
        separateLakesFromRivers(grid: &grid, lakeMask: lakeMask)
        finishRiverNetwork(grid: &grid, lakeMask: lakeMask, noise: moistNoise)
        separateLakesFromRivers(grid: &grid, lakeMask: lakeMask)
        keepLargestDesert(grid: &grid)
        paintShores(grid: &grid)
        keepLargestDesert(grid: &grid)
        groupFertilePatches(grid: &grid)
        purgeGreenSurroundedByDesert(grid: &grid)
        if synced.desert > 0.005 {
            restoreConnectedDesert(
                grid: &grid,
                fraction: synced.desert,
                noise: landNoise,
                rng: &rng
            )
        } else {
            keepLargestDesert(grid: &grid)
        }

        grid.write(into: &cells)
        return (cells, heights)
    }

    /// Početna mjesta, uravnotežena ruda po lordu, pa stabla / šume.
    static func applyDecorations(to map: GameMap, params: MapGenerationParams) {
        var synced = params
        synced.syncLandSeaFromLand()
        synced.clampLandComposition()
        placeLordStarts(on: map, count: synced.clampedStartPositions, seed: synced.seed)
        placeBalancedOres(
            on: map,
            iron: synced.iron,
            stone: synced.stone,
            seed: synced.seed &+ 0x0BEEF
        )
        placeTrees(on: map, treeDensity: synced.trees, forestShare: synced.forest, seed: synced.seed &+ 0x7EEE)
        if synced.forestHabitatsVisible {
            if mapHasSea(map), synced.treesBySea > MapGenerationParams.landFeatureEpsilon {
                placeTreesBySea(on: map, density: synced.treesBySea, seed: synced.seed &+ 0x5EA)
            }
            if mapHasFarmland(map), synced.treesOnFarmland > MapGenerationParams.landFeatureEpsilon {
                placeFarmlandTrees(on: map, density: synced.treesOnFarmland, seed: synced.seed &+ 0xFA12)
            }
            if mapHasSand(map), synced.treesOnSand > MapGenerationParams.landFeatureEpsilon {
                placePalms(on: map, density: synced.treesOnSand, seed: synced.seed &+ 0x9A1D)
            }
            if mapHasRiverOrLake(map), synced.treesByWater > MapGenerationParams.landFeatureEpsilon {
                placeWillows(on: map, density: synced.treesByWater, seed: synced.seed &+ 0x71A0)
            }
            if mapHasSwamp(map), synced.reedsInSwamp > MapGenerationParams.landFeatureEpsilon {
                placeReeds(on: map, density: synced.reedsInSwamp, seed: synced.seed &+ 0x51ED)
            }
        }
        // Sigurnosno: makni biljke koje su ipak završile izvan staništa.
        _ = map.removePlantTreesFromWater(publish: false)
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
            if allStarts.contains(where: { $0.row == row && $0.col == col }) { continue }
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
        let reserved = castleReservedCells(on: map)
        for r in max(0, center.row - radius)...min(map.rows - 1, center.row + radius) {
            for c in max(0, center.col - radius)...min(map.cols - 1, center.col + radius) {
                let dr = r - center.row, dc = c - center.col
                let dist = sqrt(Double(dr * dr + dc * dc))
                let wobble = Double(rng.next() % 100) / 100.0
                guard dist <= Double(radius) - 0.3 + wobble else { continue }
                guard !reserved.contains(MapCoordinate(row: r, col: c)) else { continue }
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
        case .tlo, .trava: return cell.buildable && cell.resource == nil
        default: return false
        }
    }

    /// Razmaknuta startna mjesta. Dvorac 8×8 sjeda samo na obično tlo (.tlo / zemlja).
    static func placeLordStarts(on map: GameMap, count: Int, seed: UInt64) {
        let n = min(GameMap.maxLordStarts, max(1, count))
        let candidates = castleStartCells(on: map)
        guard !candidates.isEmpty else { return }
        var rng = SplitMix64(seed: seed ^ 0x57A27)
        let minDist = max(12.0, Double(min(map.rows, map.cols)) * 0.12)
        var chosen: [MapCoordinate] = []
        var pool = candidates.shuffled(using: &rng)
        for _ in 0..<n {
            var picked: MapCoordinate?
            for coord in pool {
                let farEnough = chosen.allSatisfy {
                    hypot(Double(coord.row - $0.row), Double(coord.col - $0.col)) >= minDist
                }
                let noOverlap = chosen.allSatisfy { !castleFootprintsOverlap(coord, $0) }
                if farEnough && noOverlap {
                    picked = coord
                    break
                }
            }
            if picked == nil {
                picked = pool.first { coord in
                    chosen.allSatisfy { !castleFootprintsOverlap(coord, $0) }
                }
            }
            if picked == nil, let fallback = pool.first { picked = fallback }
            guard let coord = picked else { break }
            chosen.append(coord)
            pool.removeAll { $0.row == coord.row && $0.col == coord.col }
        }
        var starts: [Int: MapCoordinate] = [:]
        for (i, coord) in chosen.enumerated() {
            paintCastleEarthPad(on: map, around: coord)
            starts[i + 1] = coord
        }
        map.replaceLordStarts(starts)
        map.objectWillChange.send()
    }

    /// Stabla: većina na ili uz plodnu zemlju; dio u šumskim grupama.
    static func placeTrees(on map: GameMap, treeDensity: Double, forestShare: Double, seed: UInt64) {
        guard treeDensity > 0.02 else { return }
        let starts = map.orderedLordStarts
        let land = plantableLandCells(on: map).filter { cell in
            starts.allSatisfy { hypot(Double(cell.row - $0.row), Double(cell.col - $0.col)) >= 8 }
        }
        guard !land.isEmpty else { return }
        let preferred = land.filter { isOnOrNextToFertile(map: map, coord: $0) }
        let area = Double(land.count)
        let total = max(1, Int((area * treeDensity * 0.12).rounded()))
        let forestCount = Int(Double(total) * min(1, max(0, forestShare)))
        let scatteredCount = max(0, total - forestCount)
        var rng = SplitMix64(seed: seed)
        let majorityTarget = max(1, Int((Double(total) * 0.75).rounded()))

        var placedNearFertile = 0

        if forestCount > 0 {
            let patchCount = max(1, forestCount / 14)
            var remaining = forestCount
            for p in 0..<patchCount {
                guard remaining > 0 else { break }
                let pool = (!preferred.isEmpty && placedNearFertile < majorityTarget) ? preferred : land
                let center = pool[Int(rng.next() % UInt64(pool.count))]
                let radius = 3 + Int(rng.next() % 5)
                let inPatch = min(remaining, 8 + Int(rng.next() % 12))
                let planted = placeTreeCluster(
                    on: map,
                    around: center,
                    count: inPatch,
                    radius: radius,
                    rng: &rng,
                    preferFir: p % 2 == 0
                )
                placedNearFertile += planted.nearFertile
                remaining -= inPatch
            }
            if remaining > 0 {
                let pool = (!preferred.isEmpty && placedNearFertile < majorityTarget) ? preferred : land
                if let center = pool.randomElement(using: &rng) {
                    let planted = placeTreeCluster(on: map, around: center, count: remaining, radius: 6, rng: &rng, preferFir: false)
                    placedNearFertile += planted.nearFertile
                }
            }
        }

        var placed = 0
        var attempts = 0
        while placed < scatteredCount, attempts < scatteredCount * 40 {
            attempts += 1
            let usePreferred = !preferred.isEmpty && (placedNearFertile < majorityTarget || rng.next() % 5 != 0)
            let pool = usePreferred ? preferred : land
            let coord = pool[Int(rng.next() % UInt64(pool.count))]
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
                if isOnOrNextToFertile(map: map, coord: coord) { placedNearFertile += 1 }
            }
        }
        map.objectWillChange.send()
    }

    @discardableResult
    private static func placeTreeCluster(
        on map: GameMap,
        around center: MapCoordinate,
        count: Int,
        radius: Int,
        rng: inout SplitMix64,
        preferFir: Bool
    ) -> (placed: Int, nearFertile: Int) {
        var placed = 0
        var nearFertile = 0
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
                if isOnOrNextToFertile(map: map, coord: MapCoordinate(row: row, col: col)) {
                    nearFertile += 1
                }
            }
        }
        return (placed, nearFertile)
    }

    /// Stabla samo na zelenoj površini — nikad more / rijeka / jezero / močvara.
    private static func isPlantable(_ cell: MapCell) -> Bool {
        !BuildRules.isWaterSurface(cell.povrsina)
            && BuildRules.greenSurfaces.contains(cell.povrsina)
            && cell.buildable
    }

    private static func isOnOrNextToFertile(map: GameMap, coord: MapCoordinate) -> Bool {
        if map.cell(row: coord.row, col: coord.col)?.povrsina == .plodna { return true }
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (-1, 1), (1, -1), (1, 1)] {
            if map.cell(row: coord.row + dr, col: coord.col + dc)?.povrsina == .plodna { return true }
        }
        return false
    }

    /// Dvorac je 8×8 i sjedi oko startne ćelije, kao `RealmSeat.castleFootprint`.
    private static func castleFootprint(around start: MapCoordinate) -> (row: Int, col: Int, width: Int, height: Int) {
        let w = ObjectDimensions.castle.cellWidth
        let h = ObjectDimensions.castle.cellHeight
        let row0 = Int(floor(Double(start.row) - Double(h) / 2.0 + 0.5))
        let col0 = Int(floor(Double(start.col) - Double(w) / 2.0 + 0.5))
        return (row0, col0, w, h)
    }

    private static func castleFootprintFits(map: GameMap, start: MapCoordinate) -> Bool {
        let fp = castleFootprint(around: start)
        return fp.row >= 0 && fp.col >= 0
            && fp.row + fp.height <= map.rows
            && fp.col + fp.width <= map.cols
    }

    private static func castleFootprintsOverlap(_ a: MapCoordinate, _ b: MapCoordinate) -> Bool {
        let fa = castleFootprint(around: a)
        let fb = castleFootprint(around: b)
        return fa.row < fb.row + fb.height && fa.row + fa.height > fb.row
            && fa.col < fb.col + fb.width && fa.col + fa.width > fb.col
    }

    private static func forEachCastleCell(
        map: GameMap,
        start: MapCoordinate,
        _ body: (Int, Int, MapCell) -> Bool
    ) -> Bool {
        let fp = castleFootprint(around: start)
        for r in fp.row..<(fp.row + fp.height) {
            for c in fp.col..<(fp.col + fp.width) {
                guard let cell = map.cell(row: r, col: c) else { return false }
                if !body(r, c, cell) { return false }
            }
        }
        return true
    }

    /// Voda, more i močvara ostaju netaknuti; dvorac ne smije stajati na njima.
    private static func isWaterLikeCastleSurface(_ surface: PovrsinaType) -> Bool {
        switch surface {
        case .voda, .more, .mocvara: return true
        default: return false
        }
    }

    private static func castlePadIsDryLand(map: GameMap, start: MapCoordinate) -> Bool {
        guard castleFootprintFits(map: map, start: start) else { return false }
        return forEachCastleCell(map: map, start: start) { _, _, cell in
            !isWaterLikeCastleSurface(cell.povrsina)
        }
    }

    private static func castlePadIsSeaFree(map: GameMap, start: MapCoordinate) -> Bool {
        guard castleFootprintFits(map: map, start: start) else { return false }
        return forEachCastleCell(map: map, start: start) { _, _, cell in
            cell.povrsina != .more
        }
    }

    /// Pretvori 8×8 dvorca u običnu zemlju i makni naslage. More se ne prepisuje.
    private static func paintCastleEarthPad(on map: GameMap, around start: MapCoordinate) {
        let fp = castleFootprint(around: start)
        for r in fp.row..<(fp.row + fp.height) {
            for c in fp.col..<(fp.col + fp.width) {
                let coord = MapCoordinate(row: r, col: c)
                guard let cell = map.cell(row: r, col: c), cell.povrsina != .more else { continue }
                map.setSurface(at: coord, .tlo, publish: false)
                map.setDeposit(at: coord, nil, publish: false)
            }
        }
    }

    private static func castleReservedCells(on map: GameMap) -> Set<MapCoordinate> {
        var reserved: Set<MapCoordinate> = []
        for start in map.orderedLordStarts {
            let fp = castleFootprint(around: start)
            for r in fp.row..<(fp.row + fp.height) {
                for c in fp.col..<(fp.col + fp.width) {
                    reserved.insert(MapCoordinate(row: r, col: c))
                }
            }
        }
        return reserved
    }

    /// Trstika samo na rubu močvare: močvarna ćelija čiji susjed nije močvara.
    static func placeReeds(on map: GameMap, density: Double, seed: UInt64) {
        guard density > MapGenerationParams.landFeatureEpsilon else { return }
        guard mapHasSwamp(map) else { return }
        let w = ObjectDimensions.reed.cellWidth
        let h = ObjectDimensions.reed.cellHeight
        var candidates: [MapCoordinate] = []
        for r in 0..<(map.rows - h + 1) {
            for c in 0..<(map.cols - w + 1) {
                if BuildRules.reedFootprintFits(row: r, col: c, width: w, height: h, map: map) {
                    candidates.append(MapCoordinate(row: r, col: c))
                }
            }
        }
        guard !candidates.isEmpty else { return }
        var rng = SplitMix64(seed: seed)
        candidates.shuffle(using: &rng)
        let want = max(1, Int((Double(candidates.count) * min(1, density)).rounded()))
        var placed = 0
        for coord in candidates {
            guard placed < want else { break }
            if map.place(objectId: Reed.objectId, width: w, height: h, atRow: coord.row, col: coord.col, publish: false) != nil {
                placed += 1
            }
        }
        map.objectWillChange.send()
    }

    /// Vrba na kopnu uz rijeku ili jezero, nikad u vodi i nikad na pustinji.
    static func placeWillows(on map: GameMap, density: Double, seed: UInt64) {
        guard density > MapGenerationParams.landFeatureEpsilon else { return }
        guard mapHasRiverOrLake(map) else { return }
        let w = ObjectDimensions.willow.cellWidth
        let h = ObjectDimensions.willow.cellHeight
        var candidates: [MapCoordinate] = []
        for r in 0..<(map.rows - h + 1) {
            for c in 0..<(map.cols - w + 1) {
                if BuildRules.willowFootprintFits(row: r, col: c, width: w, height: h, map: map) {
                    candidates.append(MapCoordinate(row: r, col: c))
                }
            }
        }
        guard !candidates.isEmpty else { return }
        var rng = SplitMix64(seed: seed)
        candidates.shuffle(using: &rng)
        let want = max(1, Int((Double(candidates.count) * min(1, density)).rounded()))
        var placed = 0
        for coord in candidates {
            guard placed < want else { break }
            if map.place(objectId: Willow.objectId, width: w, height: h, atRow: coord.row, col: coord.col, publish: false) != nil {
                placed += 1
            }
        }
        map.objectWillChange.send()
    }

    /// Palma na pijesku pustinje ili morske obale. Ne na travi ni tlu.
    static func placePalms(on map: GameMap, density: Double, seed: UInt64) {
        guard density > MapGenerationParams.landFeatureEpsilon else { return }
        guard mapHasSand(map) else { return }
        let w = ObjectDimensions.palm.cellWidth
        let h = ObjectDimensions.palm.cellHeight
        var coast: [MapCoordinate] = []
        var desert: [MapCoordinate] = []
        for r in 0..<(map.rows - h + 1) {
            for c in 0..<(map.cols - w + 1) {
                guard palmFootprintIsSand(map: map, row: r, col: c, width: w, height: h) else { continue }
                let coord = MapCoordinate(row: r, col: c)
                if palmFootprintTouchesCoast(map: map, row: r, col: c, width: w, height: h) {
                    coast.append(coord)
                } else {
                    desert.append(coord)
                }
            }
        }
        guard !coast.isEmpty || !desert.isEmpty else { return }
        var rng = SplitMix64(seed: seed)
        coast.shuffle(using: &rng)
        desert.shuffle(using: &rng)
        let coastWant = coast.isEmpty ? 0 : max(1, Int((Double(coast.count) * min(1, density)).rounded()))
        let desertWant = desert.isEmpty ? 0 : max(1, Int((Double(desert.count) * min(1, density) * 0.5).rounded()))
        var placedCoast = 0
        for coord in coast {
            guard placedCoast < coastWant else { break }
            if map.place(objectId: Palm.objectId, width: w, height: h, atRow: coord.row, col: coord.col, publish: false) != nil {
                placedCoast += 1
            }
        }
        var placedDesert = 0
        for coord in desert {
            guard placedDesert < desertWant else { break }
            if map.place(objectId: Palm.objectId, width: w, height: h, atRow: coord.row, col: coord.col, publish: false) != nil {
                placedDesert += 1
            }
        }
        map.objectWillChange.send()
    }

    private static func palmFootprintIsSand(map: GameMap, row: Int, col: Int, width: Int, height: Int) -> Bool {
        for r in row..<(row + height) {
            for c in col..<(col + width) {
                guard let cell = map.cell(row: r, col: c), BuildRules.isPalmSand(cell.povrsina), cell.buildable else {
                    return false
                }
            }
        }
        return true
    }

    private static func palmFootprintTouchesCoast(map: GameMap, row: Int, col: Int, width: Int, height: Int) -> Bool {
        for r in row..<(row + height) {
            for c in col..<(col + width) {
                if map.cell(row: r, col: c)?.povrsina == .obala { return true }
            }
        }
        return false
    }

    /// Stabla na zelenom kopnu uz more.
    static func placeTreesBySea(on map: GameMap, density: Double, seed: UInt64) {
        guard density > MapGenerationParams.landFeatureEpsilon else { return }
        guard mapHasSea(map) else { return }
        let starts = map.orderedLordStarts
        let land = plantableLandCells(on: map).filter { cell in
            starts.allSatisfy { hypot(Double(cell.row - $0.row), Double(cell.col - $0.col)) >= 8 }
                && cellNearSea(map: map, coord: cell, radius: 5)
        }
        guard !land.isEmpty else { return }
        let want = max(1, Int((Double(land.count) * min(1, density) * 0.18).rounded()))
        var rng = SplitMix64(seed: seed)
        var placed = 0
        var attempts = 0
        while placed < want, attempts < want * 40 {
            attempts += 1
            let coord = land[Int(rng.next() % UInt64(land.count))]
            let roll = rng.next() % 5
            let (objectId, w, h): (String, Int, Int) = {
                if roll == 0 {
                    return (Cypress.objectId, ObjectDimensions.cypress.cellWidth, ObjectDimensions.cypress.cellHeight)
                }
                if roll == 1 {
                    return (Oak.objectId, ObjectDimensions.oak.cellWidth, ObjectDimensions.oak.cellHeight)
                }
                return (Tree.objectId, ObjectDimensions.tree.cellWidth, ObjectDimensions.tree.cellHeight)
            }()
            if map.place(objectId: objectId, width: w, height: h, atRow: coord.row, col: coord.col, publish: false) != nil {
                placed += 1
            }
        }
        map.objectWillChange.send()
    }

    /// Stabla na ili uz oranice.
    static func placeFarmlandTrees(on map: GameMap, density: Double, seed: UInt64) {
        guard density > MapGenerationParams.landFeatureEpsilon else { return }
        guard mapHasFarmland(map) else { return }
        let starts = map.orderedLordStarts
        let land = plantableLandCells(on: map).filter { cell in
            starts.allSatisfy { hypot(Double(cell.row - $0.row), Double(cell.col - $0.col)) >= 8 }
                && isOnOrNextToFertile(map: map, coord: cell)
        }
        guard !land.isEmpty else { return }
        let want = max(1, Int((Double(land.count) * min(1, density) * 0.16).rounded()))
        var rng = SplitMix64(seed: seed)
        var placed = 0
        var attempts = 0
        while placed < want, attempts < want * 40 {
            attempts += 1
            let coord = land[Int(rng.next() % UInt64(land.count))]
            let roll = rng.next() % 4
            let (objectId, w, h): (String, Int, Int) = {
                if roll == 0 {
                    return (Oak.objectId, ObjectDimensions.oak.cellWidth, ObjectDimensions.oak.cellHeight)
                }
                return (Tree.objectId, ObjectDimensions.tree.cellWidth, ObjectDimensions.tree.cellHeight)
            }()
            if map.place(objectId: objectId, width: w, height: h, atRow: coord.row, col: coord.col, publish: false) != nil {
                placed += 1
            }
        }
        map.objectWillChange.send()
    }

    static func mapHasSea(_ map: GameMap) -> Bool {
        mapHasSurface(map, .more)
    }

    static func mapHasSand(_ map: GameMap) -> Bool {
        mapHasSurface(map, .pustinja) || mapHasSurface(map, .obala)
    }

    static func mapHasSwamp(_ map: GameMap) -> Bool {
        mapHasSurface(map, .mocvara)
    }

    static func mapHasFarmland(_ map: GameMap) -> Bool {
        mapHasSurface(map, .plodna)
    }

    static func mapHasRiverOrLake(_ map: GameMap) -> Bool {
        mapHasSurface(map, .voda)
    }

    private static func mapHasSurface(_ map: GameMap, _ surface: PovrsinaType) -> Bool {
        for r in 0..<map.rows {
            for c in 0..<map.cols {
                if map.cell(row: r, col: c)?.povrsina == surface { return true }
            }
        }
        return false
    }

    private static func cellNearSea(map: GameMap, coord: MapCoordinate, radius: Int) -> Bool {
        for dr in -radius...radius {
            for dc in -radius...radius {
                let surface = map.cell(row: coord.row + dr, col: coord.col + dc)?.povrsina
                if surface == .more || surface == .obala { return true }
            }
        }
        return false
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

    /// Kandidati čiji 8×8 dvorac stane na mapu. Prvo suho kopno, zatim bilo što osim mora.
    private static func castleStartCells(on map: GameMap) -> [MapCoordinate] {
        var dry: [MapCoordinate] = []
        var noSea: [MapCoordinate] = []
        for r in 0..<map.rows {
            for c in 0..<map.cols {
                let coord = MapCoordinate(row: r, col: c)
                if castlePadIsDryLand(map: map, start: coord) {
                    dry.append(coord)
                } else if castlePadIsSeaFree(map: map, start: coord) {
                    noSea.append(coord)
                }
            }
        }
        if !dry.isEmpty { return dry }
        return noSea
    }

    // MARK: - Coast / sea

    private static func applyCoastalLandSea(
        grid: inout TerrainGrid,
        landFraction: Double,
        coastShape: CoastShape,
        noise: NoiseField,
        rng: inout SplitMix64
    ) {
        let total = grid.rows * grid.cols
        let targetLand = min(total, max(0, Int((Double(total) * min(1, max(0, landFraction))).rounded())))
        if targetLand <= 0 {
            grid.fill(.more)
            return
        }
        if targetLand >= total {
            grid.fill(.tlo)
            return
        }

        let targetSea = total - targetLand
        var ranked: [(i: Int, score: Double)] = []
        ranked.reserveCapacity(total)
        let wobble = max(2.5, Double(min(grid.rows, grid.cols)) * 0.045)
        for r in 0..<grid.rows {
            for c in 0..<grid.cols {
                let dist = Double(grid.edgeDistance(row: r, col: c))
                let n = noise.fbm(x: Double(c) / 28, y: Double(r) / 28, octaves: 3)
                ranked.append((grid.idx(r, c), dist - n * wobble))
            }
        }
        ranked.sort { $0.score < $1.score }
        grid.fill(.tlo)
        for i in 0..<min(targetSea, ranked.count) {
            grid.surface[ranked[i].i] = .more
        }

        switch coastShape {
        case .uvala:
            carveBay(grid: &grid, noise: noise, rng: &rng)
        case .poluotok:
            raisePeninsula(grid: &grid, noise: noise, rng: &rng)
        case .otok:
            placeIsland(grid: &grid, noise: noise, rng: &rng)
        }

        var noLakes: [Bool]? = nil
        enforceCoastRules(grid: &grid, lakeMask: &noLakes, allowIsland: coastShape == .otok)
        rebalanceSeaCount(grid: &grid, targetSea: targetSea, allowIsland: coastShape == .otok, rng: &rng)
        enforceCoastRules(grid: &grid, lakeMask: &noLakes, allowIsland: coastShape == .otok)
        if coastShape == .otok {
            ensureIsland(grid: &grid, rng: &rng)
        }
        rebalanceSeaCount(grid: &grid, targetSea: targetSea, allowIsland: coastShape == .otok, rng: &rng)
        enforceCoastRules(grid: &grid, lakeMask: &noLakes, allowIsland: coastShape == .otok)
    }

    /// Uvala: zaljev urezan s ruba mape u kopno.
    private static func carveBay(grid: inout TerrainGrid, noise: NoiseField, rng: inout SplitMix64) {
        let side = Int(rng.next() % 4)
        let depth = max(6, min(grid.rows, grid.cols) / 5)
        let halfWidth = max(4, min(grid.rows, grid.cols) / 12)
        let along = side == 0 || side == 1
            ? Int(rng.next() % UInt64(max(1, grid.cols)))
            : Int(rng.next() % UInt64(max(1, grid.rows)))
        for d in 0..<depth {
            let pinch = 1.0 - Double(d) / Double(depth) * 0.35
            let width = max(2, Int(Double(halfWidth) * pinch))
            for w in -width...width {
                let (r, c): (Int, Int)
                switch side {
                case 0: (r, c) = (d, along + w)
                case 1: (r, c) = (grid.rows - 1 - d, along + w)
                case 2: (r, c) = (along + w, d)
                default: (r, c) = (along + w, grid.cols - 1 - d)
                }
                guard grid.contains(r, c) else { continue }
                let n = noise.value(x: Double(c) * 0.18, y: Double(r) * 0.18)
                if abs(w) == width, n < 0.35 { continue }
                grid[r, c] = .more
            }
        }
    }

    /// Poluotok: kopno izbočeno u more, i dalje spojeno s kopnom.
    private static func raisePeninsula(grid: inout TerrainGrid, noise: NoiseField, rng: inout SplitMix64) {
        let side = Int(rng.next() % 4)
        let length = max(8, min(grid.rows, grid.cols) / 4)
        let halfWidth = max(2, min(grid.rows, grid.cols) / 28)
        guard let root = peninsulaRoot(grid: grid, side: side, rng: &rng) else { return }
        for step in 0..<length {
            let (r, c): (Int, Int)
            switch side {
            case 0: (r, c) = (root.row - step, root.col)
            case 1: (r, c) = (root.row + step, root.col)
            case 2: (r, c) = (root.row, root.col - step)
            default: (r, c) = (root.row, root.col + step)
            }
            guard grid.contains(r, c) else { break }
            if grid.edgeDistance(row: r, col: c) == 0, step > 2 { break }
            for wr in -halfWidth...halfWidth {
                for wc in -halfWidth...halfWidth {
                    let rr = r + wr, cc = c + wc
                    guard grid.contains(rr, cc) else { continue }
                    if abs(wr) + abs(wc) > halfWidth { continue }
                    let n = noise.value(x: Double(cc) * 0.2, y: Double(rr) * 0.2)
                    if abs(wr) + abs(wc) == halfWidth, n < 0.4 { continue }
                    if grid.edgeDistance(row: rr, col: cc) == 0 { continue }
                    grid[rr, cc] = .tlo
                }
            }
        }
    }

    private static func peninsulaRoot(grid: TerrainGrid, side: Int, rng: inout SplitMix64) -> (row: Int, col: Int)? {
        var candidates: [(Int, Int)] = []
        for r in 1..<(grid.rows - 1) {
            for c in 1..<(grid.cols - 1) {
                guard grid[r, c] != .more else { continue }
                let nextSea: Bool
                switch side {
                case 0: nextSea = grid[r - 1, c] == .more
                case 1: nextSea = grid[r + 1, c] == .more
                case 2: nextSea = grid[r, c - 1] == .more
                default: nextSea = grid[r, c + 1] == .more
                }
                if nextSea { candidates.append((r, c)) }
            }
        }
        guard !candidates.isEmpty else { return nil }
        let pick = candidates[Int(rng.next() % UInt64(candidates.count))]
        return (pick.0, pick.1)
    }

    /// Jedan otok u moru, odvojen od kopna.
    private static func placeIsland(grid: inout TerrainGrid, noise: NoiseField, rng: inout SplitMix64) {
        ensureIsland(grid: &grid, rng: &rng, noise: noise)
    }

    private static func ensureIsland(grid: inout TerrainGrid, rng: inout SplitMix64, noise: NoiseField? = nil) {
        let comps = landComponents(grid: grid)
        if comps.count >= 2 { return }
        let landDist = distanceField(grid: grid, match: { $0 != .more })
        var best: [(i: Int, d: Int)] = []
        for r in 2..<(grid.rows - 2) {
            for c in 2..<(grid.cols - 2) {
                let i = grid.idx(r, c)
                guard grid.surface[i] == .more, landDist[i] >= 4 else { continue }
                best.append((i, landDist[i]))
            }
        }
        guard !best.isEmpty else { return }
        best.sort { $0.d > $1.d }
        let top = Array(best.prefix(max(1, best.count / 8)))
        let pick = top[Int(rng.next() % UInt64(top.count))].i
        let cr = pick / grid.cols
        let cc = pick % grid.cols
        let radius = max(3, min(grid.rows, grid.cols) / 22)
        for r in (cr - radius)...(cr + radius) {
            for c in (cc - radius)...(cc + radius) {
                guard grid.contains(r, c), grid.edgeDistance(row: r, col: c) > 0 else { continue }
                let dist = hypot(Double(r - cr), Double(c - cc))
                let wobble = noise?.value(x: Double(c) * 0.25, y: Double(r) * 0.25) ?? 0.5
                guard dist <= Double(radius) - 0.4 + wobble else { continue }
                if landDist[grid.idx(r, c)] < 3 { continue }
                grid[r, c] = .tlo
            }
        }
    }

    /// More mora biti spojeno s rubom. Kopno je jedno kopno, osim jednog otoka u načinu Otok.
    private static func enforceCoastRules(grid: inout TerrainGrid, lakeMask: inout [Bool]?, allowIsland: Bool) {
        drownInlandSea(grid: &grid)
        var comps = landComponents(grid: grid)
        guard !comps.isEmpty else { return }
        comps.sort { $0.count > $1.count }
        let mainland = Set(comps[0])
        var keepIsland: Set<Int> = []
        if allowIsland, comps.count >= 2 {
            keepIsland = Set(comps[1])
        }
        for comp in comps.dropFirst() {
            let set = Set(comp)
            if allowIsland, set == keepIsland { continue }
            for i in comp {
                grid.surface[i] = .more
                if lakeMask != nil { lakeMask![i] = false }
            }
        }
        _ = mainland
        drownInlandSea(grid: &grid)
        connectSeaToEdge(grid: &grid)
    }


    private static func drownInlandSea(grid: inout TerrainGrid) {
        let edgeSea = seaReachableFromEdge(grid: grid)
        for i in 0..<grid.surface.count where grid.surface[i] == .more && !edgeSea[i] {
            grid.surface[i] = .tlo
        }
    }

    private static func connectSeaToEdge(grid: inout TerrainGrid) {
        var edgeSea = seaReachableFromEdge(grid: grid)
        for i in 0..<grid.surface.count where grid.surface[i] == .more && !edgeSea[i] {
            grid.surface[i] = .tlo
        }
        edgeSea = seaReachableFromEdge(grid: grid)
        _ = edgeSea
    }

    private static func rebalanceSeaCount(
        grid: inout TerrainGrid,
        targetSea: Int,
        allowIsland: Bool,
        rng: inout SplitMix64
    ) {
        _ = rng
        var seaCount = grid.count { $0 == .more }
        var guardPasses = 0
        while seaCount != targetSea, guardPasses < 24 {
            guardPasses += 1
            if seaCount > targetSea {
                var inland: [(Int, Int, Int)] = []
                for r in 0..<grid.rows {
                    for c in 0..<grid.cols {
                        guard grid[r, c] == .more, grid.hasNeighborLand(row: r, col: c) else { continue }
                        inland.append((grid.edgeDistance(row: r, col: c), r, c))
                    }
                }
                inland.sort { $0.0 > $1.0 }
                let need = seaCount - targetSea
                var converted = 0
                for item in inland {
                    guard converted < need else { break }
                    grid[item.1, item.2] = .tlo
                    converted += 1
                }
                if converted == 0 { break }
                seaCount -= converted
            } else {
                var coast: [(Int, Int, Int)] = []
                for r in 0..<grid.rows {
                    for c in 0..<grid.cols {
                        guard grid[r, c] != .more else { continue }
                        guard grid.hasNeighborSea(row: r, col: c) || grid.edgeDistance(row: r, col: c) == 0 else { continue }
                        coast.append((grid.edgeDistance(row: r, col: c), r, c))
                    }
                }
                coast.sort { $0.0 < $1.0 }
                let need = targetSea - seaCount
                var converted = 0
                for item in coast {
                    guard converted < need else { break }
                    if allowIsland, grid.edgeDistance(row: item.1, col: item.2) > 2 {
                        let landNeighbors = neighborLandCount(grid: grid, row: item.1, col: item.2)
                        if landNeighbors <= 1 { continue }
                    }
                    grid[item.1, item.2] = .more
                    converted += 1
                }
                if converted == 0 { break }
                seaCount += converted
            }
            var noLakes: [Bool]? = nil
            enforceCoastRules(grid: &grid, lakeMask: &noLakes, allowIsland: allowIsland)
            seaCount = grid.count { $0 == .more }
        }
    }

    private static func neighborLandCount(grid: TerrainGrid, row: Int, col: Int) -> Int {
        var n = 0
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let rr = row + dr, cc = col + dc
            guard grid.contains(rr, cc) else { continue }
            if grid[rr, cc] != .more { n += 1 }
        }
        return n
    }

    // MARK: - Lakes

    private static func placeLakes(
        grid: inout TerrainGrid,
        lakeMask: inout [Bool],
        targetCells: Int,
        noise: NoiseField,
        rng: inout SplitMix64
    ) {
        let seaDist = distanceField(grid: grid, match: { $0 == .more })
        var remaining = targetCells
        var attempts = 0
        while remaining > 0, attempts < 90 {
            attempts += 1
            guard let center = randomSafeLakeCenter(grid: grid, seaDist: seaDist, rng: &rng) else { break }
            let radius = max(2, min(14, Int(2 + sqrt(Double(remaining)) * 0.45)))
            let painted = paintLakeBlob(
                grid: &grid,
                lakeMask: &lakeMask,
                centerRow: center.row,
                centerCol: center.col,
                radius: radius,
                noise: noise,
                seaDist: seaDist,
                maxCells: remaining
            )
            if painted == 0 { continue }
            remaining -= painted
        }
        separateLakesFromSea(grid: &grid, lakeMask: &lakeMask)
    }

    private static func randomSafeLakeCenter(
        grid: TerrainGrid,
        seaDist: [Int],
        rng: inout SplitMix64
    ) -> (row: Int, col: Int)? {
        for _ in 0..<60 {
            let r = Int(rng.next() % UInt64(max(1, grid.rows)))
            let c = Int(rng.next() % UInt64(max(1, grid.cols)))
            let i = grid.idx(r, c)
            guard grid.surface[i] == .tlo || grid.surface[i] == .trava else { continue }
            if seaDist[i] < 4 { continue }
            if grid.edgeDistance(row: r, col: c) < 3 { continue }
            return (r, c)
        }
        return nil
    }

    private static func paintLakeBlob(
        grid: inout TerrainGrid,
        lakeMask: inout [Bool],
        centerRow: Int,
        centerCol: Int,
        radius: Int,
        noise: NoiseField,
        seaDist: [Int],
        maxCells: Int
    ) -> Int {
        var painted = 0
        for r in max(0, centerRow - radius)...min(grid.rows - 1, centerRow + radius) {
            for c in max(0, centerCol - radius)...min(grid.cols - 1, centerCol + radius) {
                guard painted < maxCells else { return painted }
                let dist = hypot(Double(r - centerRow), Double(c - centerCol))
                let wobble = noise.value(x: Double(c) * 0.2, y: Double(r) * 0.2) * 1.5
                guard dist <= Double(radius) + wobble else { continue }
                let i = grid.idx(r, c)
                guard grid.surface[i] == .tlo || grid.surface[i] == .trava else { continue }
                if seaDist[i] < 3 { continue }
                grid.surface[i] = .voda
                lakeMask[i] = true
                painted += 1
            }
        }
        return painted
    }

    /// Jezero ne smije dirati more ni rijeku koja ide u more. Rijeka ne smije dirati jezero.
    private static func separateLakesFromSea(grid: inout TerrainGrid, lakeMask: inout [Bool]) {
        let riverToSea = riverCellsReachingSea(grid: grid, lakeMask: lakeMask)
        var changed = true
        var rounds = 0
        while changed, rounds < 8 {
            changed = false
            rounds += 1
            for r in 0..<grid.rows {
                for c in 0..<grid.cols {
                    let i = grid.idx(r, c)
                    guard lakeMask[i], grid.surface[i] == .voda else { continue }
                    if lakeTouchesForbiddenWater(grid: grid, lakeMask: lakeMask, riverToSea: riverToSea, row: r, col: c) {
                        grid.surface[i] = .tlo
                        lakeMask[i] = false
                        changed = true
                    }
                }
            }
        }
        cutLakeRiverLinks(grid: &grid, lakeMask: &lakeMask)
        separateLakesFromRivers(grid: &grid, lakeMask: lakeMask)
    }

    private static func lakeTouchesForbiddenWater(
        grid: TerrainGrid,
        lakeMask: [Bool],
        riverToSea: [Bool],
        row: Int,
        col: Int
    ) -> Bool {
        for dr in -1...1 {
            for dc in -1...1 {
                if dr == 0, dc == 0 { continue }
                let rr = row + dr, cc = col + dc
                guard grid.contains(rr, cc) else { continue }
                let s = grid[rr, cc]
                if s == .more { return true }
                let j = grid.idx(rr, cc)
                if s == .voda, !lakeMask[j], riverToSea[j] { return true }
            }
        }
        return false
    }

    /// Ako je rijeka ipak spojila jezero s morem, prekini spoj kopnom.
    private static func cutLakeRiverLinks(grid: inout TerrainGrid, lakeMask: inout [Bool]) {
        let riverToSea = riverCellsReachingSea(grid: grid, lakeMask: lakeMask)
        for r in 0..<grid.rows {
            for c in 0..<grid.cols {
                let i = grid.idx(r, c)
                guard lakeMask[i] else { continue }
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    let rr = r + dr, cc = c + dc
                    guard grid.contains(rr, cc) else { continue }
                    let j = grid.idx(rr, cc)
                    if riverToSea[j] {
                        grid.surface[j] = .tlo
                    }
                }
            }
        }
        let riverToSeaAfterCut = riverCellsReachingSea(grid: grid, lakeMask: lakeMask)
        for r in 0..<grid.rows {
            for c in 0..<grid.cols {
                let i = grid.idx(r, c)
                guard lakeMask[i], grid.surface[i] == .voda else { continue }
                if lakeTouchesForbiddenWater(grid: grid, lakeMask: lakeMask, riverToSea: riverToSeaAfterCut, row: r, col: c) {
                    grid.surface[i] = .tlo
                    lakeMask[i] = false
                }
            }
        }
    }

    // MARK: - Rivers

    private static func carveRiverNetwork(
        grid: inout TerrainGrid,
        lakeMask: [Bool],
        count: Int,
        seed: UInt64,
        noise: NoiseField
    ) {
        var riverMask = [Bool](repeating: false, count: grid.rows * grid.cols)
        let seaDist = distanceField(grid: grid, match: { $0 == .more })
        let hasSea = grid.surface.contains(.more)
        var sources: [(Int, Int)] = []
        let minLen = minimumRiverLength(grid: grid)

        for i in 0..<count {
            for attempt in 0..<8 {
                var rng = SplitMix64(seed: seed &+ UInt64(i) &* 91_827 &+ UInt64(attempt) &* 17_711)
                guard let source = pickRiverSource(
                    grid: grid,
                    lakeMask: lakeMask,
                    riverMask: riverMask,
                    seaDist: seaDist,
                    existing: sources,
                    rng: &rng
                ) else { break }
                let before = riverMask
                let beforeSurface = grid.surface
                carveOneRiver(
                    grid: &grid,
                    lakeMask: lakeMask,
                    riverMask: &riverMask,
                    start: source,
                    seaDist: seaDist,
                    hasSea: hasSea,
                    noise: noise,
                    rng: &rng
                )
                extendRiverIfNeeded(
                    grid: &grid,
                    lakeMask: lakeMask,
                    riverMask: &riverMask,
                    start: source,
                    seaDist: seaDist,
                    hasSea: hasSea
                )
                let length = riverLengthFrom(grid: grid, riverMask: riverMask, lakeMask: lakeMask, start: source)
                let reached = riverStartReachesMouth(grid: grid, riverMask: riverMask, lakeMask: lakeMask, start: source)
                if reached, length >= minLen {
                    sources.append(source)
                    break
                }
                riverMask = before
                grid.surface = beforeSurface
            }
        }
    }

    private static func pickRiverSource(
        grid: TerrainGrid,
        lakeMask: [Bool],
        riverMask: [Bool],
        seaDist: [Int],
        existing: [(Int, Int)],
        rng: inout SplitMix64
    ) -> (row: Int, col: Int)? {
        let minSea = grid.surface.contains(.more)
            ? max(16, min(grid.rows, grid.cols) / 4)
            : max(10, min(grid.rows, grid.cols) / 5)
        var best: (row: Int, col: Int, score: Int)?
        for _ in 0..<80 {
            let r = 2 + Int(rng.next() % UInt64(max(1, grid.rows - 4)))
            let c = 2 + Int(rng.next() % UInt64(max(1, grid.cols - 4)))
            let i = grid.idx(r, c)
            guard isRiverHost(grid.surface[i]), !lakeMask[i], !riverMask[i] else { continue }
            if riverCellBlockedByLake(grid: grid, lakeMask: lakeMask, row: r, col: c) { continue }
            if seaDist[i] < minSea { continue }
            let far = existing.allSatisfy { hypot(Double(r - $0.0), Double(c - $0.1)) >= 10 }
            if !far { continue }
            let score = seaDist[i]
            if best == nil || score > best!.score {
                best = (r, c, score)
            }
        }
        if let best { return (best.row, best.col) }
        return nil
    }

    private static func carveOneRiver(
        grid: inout TerrainGrid,
        lakeMask: [Bool],
        riverMask: inout [Bool],
        start: (row: Int, col: Int),
        seaDist: [Int],
        hasSea: Bool,
        noise: NoiseField,
        rng: inout SplitMix64
    ) {
        var r = start.row
        var c = start.col
        let maxSteps = (grid.rows + grid.cols) * 3
        var own = Set<Int>()
        var heading: (dr: Int, dc: Int)?
        var curveSign = (rng.next() % 2 == 0) ? 1 : -1
        var bendHold = 3 + Int(rng.next() % 2)
        var advancing = true
        var phaseLeft = 3 + Int(rng.next() % 2)
        var straightRun = 0
        for step in 0..<maxSteps {
            let i = grid.idx(r, c)
            if own.contains(i) { break }
            if lakeMask[i] { break }
            if riverMask[i] { break }
            if riverCellBlockedByLake(grid: grid, lakeMask: lakeMask, row: r, col: c) { break }

            paintRiverCell(grid: &grid, riverMask: &riverMask, row: r, col: c)
            own.insert(i)

            if riverReachedMouth(grid: grid, lakeMask: lakeMask, riverMask: riverMask, own: own, row: r, col: c, hasSea: hasSea) {
                break
            }

            guard let next = nextRiverStep(
                grid: grid,
                lakeMask: lakeMask,
                riverMask: riverMask,
                own: own,
                row: r,
                col: c,
                seaDist: seaDist,
                hasSea: hasSea,
                noise: noise,
                step: step,
                heading: heading,
                curveSign: curveSign,
                advancing: advancing,
                rng: &rng
            ) else { break }

            if riverMask[grid.idx(next.row, next.col)] {
                break
            }
            let nextHeading = (dr: next.row - r, dc: next.col - c)
            if let heading, heading.dr == nextHeading.dr, heading.dc == nextHeading.dc {
                straightRun += 1
            } else {
                straightRun = 1
            }
            heading = nextHeading
            r = next.row
            c = next.col

            phaseLeft -= 1
            if straightRun >= 5 {
                advancing = false
                phaseLeft = bendHold
            } else if phaseLeft <= 0 {
                if advancing {
                    advancing = false
                    phaseLeft = bendHold
                } else {
                    advancing = true
                    curveSign = -curveSign
                    bendHold = 3 + Int(rng.next() % 2)
                    phaseLeft = 3 + Int(rng.next() % 2)
                }
            }
        }
    }

    private static func nextRiverStep(
        grid: TerrainGrid,
        lakeMask: [Bool],
        riverMask: [Bool],
        own: Set<Int>,
        row: Int,
        col: Int,
        seaDist: [Int],
        hasSea: Bool,
        noise: NoiseField,
        step: Int,
        heading: (dr: Int, dc: Int)?,
        curveSign: Int,
        advancing: Bool,
        rng: inout SplitMix64
    ) -> (row: Int, col: Int)? {
        var best: (row: Int, col: Int, score: Double)?
        let hereDist = hasSea ? seaDist[grid.idx(row, col)] : grid.edgeDistance(row: row, col: col)
        let curveStep = heading.map { curveDirection(heading: $0, sign: curveSign) }
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let rr = row + dr, cc = col + dc
            guard grid.contains(rr, cc) else { continue }
            let i = grid.idx(rr, cc)
            if lakeMask[i] { continue }
            if riverCellBlockedByLake(grid: grid, lakeMask: lakeMask, row: rr, col: cc) { continue }
            if own.contains(i) { continue }
            if grid.surface[i] == .more { continue }
            if wouldCrossRiver(riverMask: riverMask, own: own, grid: grid, fromRow: row, fromCol: col, toRow: rr, toCol: cc) {
                continue
            }
            let nextDist = hasSea ? seaDist[i] : grid.edgeDistance(row: rr, col: cc)
            var score: Double
            if advancing {
                score = Double(nextDist) * 1.8
                if let heading, dr == heading.dr, dc == heading.dc {
                    score -= 0.35
                }
            } else {
                // Zavoj: nekoliko koraka u stranu, i dalje bez penjanja od mora.
                score = Double(nextDist) * 0.4
                if let curveStep, dr == curveStep.dr, dc == curveStep.dc {
                    score -= 4.2
                } else if let heading, dr == heading.dr, dc == heading.dc {
                    score -= 0.5
                }
                if nextDist > hereDist + 1 {
                    score += 3.6
                }
            }
            let wander = noise.value(x: Double(step) * 0.11, y: Double(rr + cc) * 0.07)
            score += (wander - 0.5) * 0.35
            score += Double(rng.next() % 5) * 0.02
            if riverMask[i] { score -= 8 }
            if best == nil || score < best!.score {
                best = (rr, cc, score)
            }
        }
        if let best { return (best.row, best.col) }
        return nil
    }

    /// Lijevi ili desni zavoj u odnosu na trenutni smjer toka.
    private static func curveDirection(heading: (dr: Int, dc: Int), sign: Int) -> (dr: Int, dc: Int) {
        if sign >= 0 {
            return (-heading.dc, heading.dr)
        }
        return (heading.dc, -heading.dr)
    }

    /// Ne ulazi u ćeliju ako bi put presjekao tuđu rijeku umjesto da se spoji.
    private static func wouldCrossRiver(
        riverMask: [Bool],
        own: Set<Int>,
        grid: TerrainGrid,
        fromRow: Int,
        fromCol: Int,
        toRow: Int,
        toCol: Int
    ) -> Bool {
        let dest = grid.idx(toRow, toCol)
        if riverMask[dest], !own.contains(dest) { return false }
        var foreign = 0
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let rr = toRow + dr, cc = toCol + dc
            guard grid.contains(rr, cc) else { continue }
            if rr == fromRow, cc == fromCol { continue }
            let j = grid.idx(rr, cc)
            if riverMask[j], !own.contains(j) { foreign += 1 }
        }
        return foreign >= 2
    }

    private static func paintRiverCell(grid: inout TerrainGrid, riverMask: inout [Bool], row: Int, col: Int) {
        guard grid.contains(row, col) else { return }
        let i = grid.idx(row, col)
        guard grid.surface[i] != .more else { return }
        grid.surface[i] = .voda
        riverMask[i] = true
    }

    private static func isAdjacentToSea(grid: TerrainGrid, row: Int, col: Int) -> Bool {
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let rr = row + dr, cc = col + dc
            guard grid.contains(rr, cc) else { continue }
            if grid[rr, cc] == .more { return true }
        }
        return false
    }

    private static func isAdjacentToForeignRiver(
        riverMask: [Bool],
        own: Set<Int>,
        grid: TerrainGrid,
        row: Int,
        col: Int
    ) -> Bool {
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let rr = row + dr, cc = col + dc
            guard grid.contains(rr, cc) else { continue }
            let j = grid.idx(rr, cc)
            if riverMask[j], !own.contains(j) { return true }
        }
        return false
    }

    private static func isRiverHost(_ surface: PovrsinaType) -> Bool {
        switch surface {
        case .tlo, .trava, .plodna, .pustinja, .obala, .mocvara: return true
        default: return false
        }
    }

    private static func riverCellsReachingSea(grid: TerrainGrid, lakeMask: [Bool]) -> [Bool] {
        var reach = [Bool](repeating: false, count: grid.surface.count)
        var queue: [Int] = []
        for r in 0..<grid.rows {
            for c in 0..<grid.cols {
                let i = grid.idx(r, c)
                guard grid.surface[i] == .voda, !lakeMask[i] else { continue }
                if isAdjacentToSea(grid: grid, row: r, col: c) {
                    reach[i] = true
                    queue.append(i)
                }
            }
        }
        var q = 0
        while q < queue.count {
            let i = queue[q]
            q += 1
            let r = i / grid.cols
            let c = i % grid.cols
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = r + dr, cc = c + dc
                guard grid.contains(rr, cc) else { continue }
                let j = grid.idx(rr, cc)
                guard !reach[j], grid.surface[j] == .voda, !lakeMask[j] else { continue }
                reach[j] = true
                queue.append(j)
            }
        }
        return reach
    }

    // MARK: - Fertile / paint

    private static func paintFertile(
        grid: inout TerrainGrid,
        fraction: Double,
        noise: NoiseField,
        rng: inout SplitMix64
    ) {
        let frac = min(1, max(0, fraction))
        guard frac > 0 else { return }
        var hosts: [Int] = []
        var landN = 0
        for i in 0..<grid.surface.count {
            if grid.surface[i] != .more { landN += 1 }
            if grid.surface[i] == .tlo { hosts.append(i) }
        }
        guard !hosts.isEmpty else { return }
        let want = min(hosts.count, max(1, Int((Double(max(1, landN)) * frac).rounded())))
        let nearWant = max(1, Int((Double(want) * 0.72).rounded()))
        let farWant = max(0, want - nearWant)
        let waterDist = distanceField(grid: grid, match: { $0 == .voda || $0 == .mocvara })

        var near: [(i: Int, score: Double)] = []
        var far: [(i: Int, score: Double)] = []
        for i in hosts {
            let r = i / grid.cols
            let c = i % grid.cols
            let n = noise.fbm(x: Double(c) / 32 + 9, y: Double(r) / 32 + 3, octaves: 2)
            if waterDist[i] <= 6 {
                near.append((i, Double(6 - waterDist[i]) + n))
            } else {
                far.append((i, n))
            }
        }
        near.sort { $0.score > $1.score }
        far.sort { $0.score > $1.score }

        var painted = 0
        painted += paintFertileBlobs(
            grid: &grid,
            seeds: near.map(\.i),
            budget: nearWant,
            noise: noise,
            rng: &rng
        )
        painted += paintFertileBlobs(
            grid: &grid,
            seeds: far.map(\.i),
            budget: farWant,
            noise: noise,
            rng: &rng
        )
        if painted < want {
            painted += paintFertileBlobs(
                grid: &grid,
                seeds: near.map(\.i) + far.map(\.i),
                budget: want - painted,
                noise: noise,
                rng: &rng
            )
        }
        groupFertilePatches(grid: &grid)
    }

    /// Plodno u spojenim mrljama, ne kao pojedinačne točke.
    private static func paintFertileBlobs(
        grid: inout TerrainGrid,
        seeds: [Int],
        budget: Int,
        noise: NoiseField,
        rng: inout SplitMix64
    ) -> Int {
        guard budget > 0 else { return 0 }
        var painted = 0
        for seed in seeds {
            guard painted < budget else { break }
            guard grid.surface[seed] == .tlo else { continue }
            let remaining = budget - painted
            let blob = min(remaining, 7 + Int(rng.next() % 10))
            if blob < 2, remaining >= 2 { continue }
            painted += growFertileBlob(
                grid: &grid,
                seed: seed,
                maxCells: max(2, blob),
                noise: noise,
                rng: &rng
            )
        }
        return painted
    }

    private static func growFertileBlob(
        grid: inout TerrainGrid,
        seed: Int,
        maxCells: Int,
        noise: NoiseField,
        rng: inout SplitMix64
    ) -> Int {
        guard grid.surface[seed] == .tlo else { return 0 }
        var frontier = [seed]
        var seen: Set<Int> = [seed]
        var painted = 0
        while painted < maxCells, !frontier.isEmpty {
            let pick = Int(rng.next() % UInt64(frontier.count))
            let i = frontier.remove(at: pick)
            guard grid.surface[i] == .tlo else { continue }
            let r = i / grid.cols
            let c = i % grid.cols
            let wobble = noise.value(x: Double(c) * 0.21, y: Double(r) * 0.21)
            if painted > 0, wobble < 0.12 { continue }
            grid.surface[i] = .plodna
            painted += 1
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = r + dr, cc = c + dc
                guard grid.contains(rr, cc) else { continue }
                let j = grid.idx(rr, cc)
                guard seen.insert(j).inserted else { continue }
                guard grid.surface[j] == .tlo else { continue }
                frontier.append(j)
            }
        }
        return painted
    }

    /// Ćelija bez plodnog 4-susjeda: proširi mrlju ili makni točku.
    private static func groupFertilePatches(grid: inout TerrainGrid) {
        var rounds = 0
        var changed = true
        while changed, rounds < 6 {
            changed = false
            rounds += 1
            var isolated: [Int] = []
            for r in 0..<grid.rows {
                for c in 0..<grid.cols {
                    guard grid[r, c] == .plodna else { continue }
                    if fertileNeighborCount(grid: grid, row: r, col: c) == 0 {
                        isolated.append(grid.idx(r, c))
                    }
                }
            }
            for i in isolated {
                let r = i / grid.cols
                let c = i % grid.cols
                guard grid[r, c] == .plodna else { continue }
                if fertileNeighborCount(grid: grid, row: r, col: c) > 0 { continue }
                if growIsolatedFertile(grid: &grid, row: r, col: c) {
                    changed = true
                } else {
                    grid[r, c] = .tlo
                    changed = true
                }
            }
        }
    }

    private static func growIsolatedFertile(grid: inout TerrainGrid, row: Int, col: Int) -> Bool {
        var joinPatch: (Int, Int)?
        var anySoil: (Int, Int)?
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let rr = row + dr, cc = col + dc
            guard grid.contains(rr, cc), grid[rr, cc] == .tlo else { continue }
            if grid.hasNeighborSea(row: rr, col: cc) { continue }
            if fertileNeighborCount(grid: grid, row: rr, col: cc) > 0 {
                joinPatch = (rr, cc)
                break
            }
            if anySoil == nil { anySoil = (rr, cc) }
        }
        if let joinPatch {
            grid[joinPatch.0, joinPatch.1] = .plodna
            return true
        }
        if let anySoil {
            grid[anySoil.0, anySoil.1] = .plodna
            return true
        }
        return false
    }

    private static func fertileNeighborCount(grid: TerrainGrid, row: Int, col: Int) -> Int {
        var n = 0
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let rr = row + dr, cc = col + dc
            guard grid.contains(rr, cc) else { continue }
            if grid[rr, cc] == .plodna { n += 1 }
        }
        return n
    }

    private static func minimumRiverLength(grid: TerrainGrid) -> Int {
        max(18, min(grid.rows, grid.cols) / 3)
    }

    private static func riverReachedMouth(
        grid: TerrainGrid,
        lakeMask: [Bool],
        riverMask: [Bool],
        own: Set<Int>,
        row: Int,
        col: Int,
        hasSea: Bool
    ) -> Bool {
        if hasSea, isAdjacentToSea(grid: grid, row: row, col: col) { return true }
        if grid.edgeDistance(row: row, col: col) == 0 { return true }
        if riverEndsAtLakeShore(grid: grid, lakeMask: lakeMask, row: row, col: col) { return true }
        if isAdjacentToForeignRiver(riverMask: riverMask, own: own, grid: grid, row: row, col: col) { return true }
        return false
    }

    /// Jezero i rijeka ne dijele rub ni kut. Ćelija uz jezero nije rijeka.
    private static func riverCellBlockedByLake(grid: TerrainGrid, lakeMask: [Bool], row: Int, col: Int) -> Bool {
        if grid.contains(row, col), lakeMask[grid.idx(row, col)] { return true }
        return cellTouchesLake(grid: grid, lakeMask: lakeMask, row: row, col: col)
    }

    private static func cellTouchesLake(grid: TerrainGrid, lakeMask: [Bool], row: Int, col: Int) -> Bool {
        for dr in -1...1 {
            for dc in -1...1 {
                if dr == 0, dc == 0 { continue }
                let rr = row + dr, cc = col + dc
                guard grid.contains(rr, cc) else { continue }
                let j = grid.idx(rr, cc)
                if lakeMask[j], grid[rr, cc] == .voda { return true }
            }
        }
        return false
    }

    /// Rijeka smije stati uz jezero samo ako između njih ostane jedna ćelija kopna ili obale.
    private static func riverEndsAtLakeShore(grid: TerrainGrid, lakeMask: [Bool], row: Int, col: Int) -> Bool {
        guard !cellTouchesLake(grid: grid, lakeMask: lakeMask, row: row, col: col) else { return false }
        for dr in -2...2 {
            for dc in -2...2 {
                if max(abs(dr), abs(dc)) != 2 { continue }
                let rr = row + dr, cc = col + dc
                guard grid.contains(rr, cc) else { continue }
                let j = grid.idx(rr, cc)
                if lakeMask[j], grid[rr, cc] == .voda { return true }
            }
        }
        return false
    }

    /// Makni riječne ćelije koje dijele rub ili kut s jezerom. Između ostaje kopno.
    private static func separateLakesFromRivers(grid: inout TerrainGrid, lakeMask: [Bool]) {
        var changed = true
        var rounds = 0
        while changed, rounds < 8 {
            changed = false
            rounds += 1
            for r in 0..<grid.rows {
                for c in 0..<grid.cols {
                    let i = grid.idx(r, c)
                    guard grid.surface[i] == .voda, i < lakeMask.count, !lakeMask[i] else { continue }
                    if cellTouchesLake(grid: grid, lakeMask: lakeMask, row: r, col: c) {
                        grid.surface[i] = .tlo
                        changed = true
                    }
                }
            }
        }
    }

    /// Ako tok stane prije ušća, produži ga do mora, obale jezera, druge rijeke ili ruba.
    private static func extendRiverIfNeeded(
        grid: inout TerrainGrid,
        lakeMask: [Bool],
        riverMask: inout [Bool],
        start: (row: Int, col: Int),
        seaDist: [Int],
        hasSea: Bool
    ) {
        let startIndex = grid.idx(start.row, start.col)
        guard riverMask[startIndex] else { return }
        if riverStartReachesMouth(grid: grid, riverMask: riverMask, lakeMask: lakeMask, start: start) {
            return
        }
        guard let path = pathFromRiverToMouth(
            grid: grid,
            lakeMask: lakeMask,
            riverMask: riverMask,
            start: startIndex,
            seaDist: seaDist,
            hasSea: hasSea
        ) else { return }
        var own = riverComponent(riverMask: riverMask, start: startIndex, cols: grid.cols, rows: grid.rows)
        for index in path {
            let r = index / grid.cols
            let c = index % grid.cols
            if lakeMask[index] { break }
            if riverCellBlockedByLake(grid: grid, lakeMask: lakeMask, row: r, col: c) { break }
            if riverMask[index] { continue }
            paintRiverCell(grid: &grid, riverMask: &riverMask, row: r, col: c)
            own.insert(index)
            if riverReachedMouth(grid: grid, lakeMask: lakeMask, riverMask: riverMask, own: own, row: r, col: c, hasSea: hasSea) {
                break
            }
        }
    }

    private static func riverStartReachesMouth(
        grid: TerrainGrid,
        riverMask: [Bool],
        lakeMask: [Bool],
        start: (row: Int, col: Int)
    ) -> Bool {
        let startIndex = grid.idx(start.row, start.col)
        guard riverMask[startIndex] else { return false }
        let component = riverComponent(riverMask: riverMask, start: startIndex, cols: grid.cols, rows: grid.rows)
        let hasSea = grid.surface.contains(.more)
        for index in component {
            let r = index / grid.cols
            let c = index % grid.cols
            if hasSea, isAdjacentToSea(grid: grid, row: r, col: c) { return true }
            if grid.edgeDistance(row: r, col: c) == 0 { return true }
            if riverEndsAtLakeShore(grid: grid, lakeMask: lakeMask, row: r, col: c) { return true }
        }
        return false
    }

    private static func riverLengthFrom(
        grid: TerrainGrid,
        riverMask: [Bool],
        lakeMask: [Bool],
        start: (row: Int, col: Int)
    ) -> Int {
        _ = lakeMask
        let startIndex = grid.idx(start.row, start.col)
        guard riverMask[startIndex] else { return 0 }
        return riverComponent(riverMask: riverMask, start: startIndex, cols: grid.cols, rows: grid.rows).count
    }

    private static func riverComponent(riverMask: [Bool], start: Int, cols: Int, rows: Int) -> Set<Int> {
        var seen: Set<Int> = [start]
        var stack = [start]
        while let i = stack.popLast() {
            let r = i / cols
            let c = i % cols
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = r + dr, cc = c + dc
                guard rr >= 0, cc >= 0, rr < rows, cc < cols else { continue }
                let j = rr * cols + cc
                guard riverMask[j], seen.insert(j).inserted else { continue }
                stack.append(j)
            }
        }
        return seen
    }

    private static func pathFromRiverToMouth(
        grid: TerrainGrid,
        lakeMask: [Bool],
        riverMask: [Bool],
        start: Int,
        seaDist: [Int],
        hasSea: Bool
    ) -> [Int]? {
        let component = riverComponent(riverMask: riverMask, start: start, cols: grid.cols, rows: grid.rows)
        var prev = [Int](repeating: -1, count: grid.surface.count)
        var seen = [Bool](repeating: false, count: grid.surface.count)
        var queue: [Int] = Array(component)
        for i in component { seen[i] = true }
        var q = 0
        var goal: Int?
        while q < queue.count {
            let i = queue[q]
            q += 1
            let r = i / grid.cols
            let c = i % grid.cols
            if !component.contains(i) {
                if hasSea, isAdjacentToSea(grid: grid, row: r, col: c) { goal = i; break }
                if grid.edgeDistance(row: r, col: c) == 0 { goal = i; break }
                if riverEndsAtLakeShore(grid: grid, lakeMask: lakeMask, row: r, col: c) { goal = i; break }
                if isAdjacentToForeignRiver(riverMask: riverMask, own: component, grid: grid, row: r, col: c) {
                    goal = i
                    break
                }
            }
            var neighbors: [(Int, Int)] = []
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = r + dr, cc = c + dc
                guard grid.contains(rr, cc) else { continue }
                let j = grid.idx(rr, cc)
                if seen[j] { continue }
                if lakeMask[j] { continue }
                if riverCellBlockedByLake(grid: grid, lakeMask: lakeMask, row: rr, col: cc) { continue }
                if grid.surface[j] == .more { continue }
                if grid.surface[j] == .mocvara { continue }
                if riverMask[j], !component.contains(j) {
                    // Spajanje s tuđom rijekom je ušće, ne križanje kroz nju.
                    seen[j] = true
                    prev[j] = i
                    goal = j
                    break
                }
                if wouldCrossRiver(riverMask: riverMask, own: component, grid: grid, fromRow: r, fromCol: c, toRow: rr, toCol: cc) {
                    continue
                }
                let rank = hasSea ? seaDist[j] : grid.edgeDistance(row: rr, col: cc)
                neighbors.append((j, rank))
            }
            if goal != nil { break }
            neighbors.sort { $0.1 < $1.1 }
            for (j, _) in neighbors {
                guard !seen[j] else { continue }
                seen[j] = true
                prev[j] = i
                queue.append(j)
            }
        }
        guard let goal else { return nil }
        var path: [Int] = []
        var cur = goal
        while cur >= 0, !component.contains(cur) {
            path.append(cur)
            cur = prev[cur]
        }
        return path.reversed()
    }

    /// Nakon močvara i obale: nijedna rijeka ne ostaje kratki patrljak.
    private static func finishRiverNetwork(grid: inout TerrainGrid, lakeMask: [Bool], noise: NoiseField) {
        _ = noise
        var riverMask = [Bool](repeating: false, count: grid.surface.count)
        for i in 0..<grid.surface.count {
            riverMask[i] = grid.surface[i] == .voda && !lakeMask[i]
        }
        let seaDist = distanceField(grid: grid, match: { $0 == .more })
        let hasSea = grid.surface.contains(.more)
        let minLen = minimumRiverLength(grid: grid)
        var seen = [Bool](repeating: false, count: grid.surface.count)
        var starts: [Int] = []
        for i in 0..<grid.surface.count where riverMask[i] && !seen[i] {
            let component = riverComponent(riverMask: riverMask, start: i, cols: grid.cols, rows: grid.rows)
            for j in component { seen[j] = true }
            starts.append(i)
            _ = component
        }
        for start in starts {
            let r = start / grid.cols
            let c = start % grid.cols
            extendRiverIfNeeded(
                grid: &grid,
                lakeMask: lakeMask,
                riverMask: &riverMask,
                start: (r, c),
                seaDist: seaDist,
                hasSea: hasSea
            )
        }
        // Kratki ostaci koji i dalje nemaju ušće ili su premali brišu se, da ne ostanu patrljci.
        seen = [Bool](repeating: false, count: grid.surface.count)
        for i in 0..<grid.surface.count where riverMask[i] && !seen[i] {
            let component = riverComponent(riverMask: riverMask, start: i, cols: grid.cols, rows: grid.rows)
            for j in component { seen[j] = true }
            let r = i / grid.cols
            let c = i % grid.cols
            let reached = riverStartReachesMouth(grid: grid, riverMask: riverMask, lakeMask: lakeMask, start: (r, c))
            if reached, component.count >= minLen { continue }
            if reached, component.count >= max(12, minLen / 2), componentTouchesForeignLongRiver(
                grid: grid,
                riverMask: riverMask,
                component: component,
                minLen: minLen
            ) {
                continue
            }
            for j in component {
                grid.surface[j] = .tlo
                riverMask[j] = false
            }
        }
    }

    private static func componentTouchesForeignLongRiver(
        grid: TerrainGrid,
        riverMask: [Bool],
        component: Set<Int>,
        minLen: Int
    ) -> Bool {
        for index in component {
            let r = index / grid.cols
            let c = index % grid.cols
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = r + dr, cc = c + dc
                guard grid.contains(rr, cc) else { continue }
                let j = grid.idx(rr, cc)
                guard riverMask[j], !component.contains(j) else { continue }
                let other = riverComponent(riverMask: riverMask, start: j, cols: grid.cols, rows: grid.rows)
                if other.count >= minLen { return true }
            }
        }
        return false
    }

    /// Močvara ne smije presjeći rijeku. Tok ostaje dug i ide do pravog ušća.
    private static func keepRiversClearOfSwamps(grid: inout TerrainGrid, lakeMask: [Bool]) {
        let count = grid.surface.count
        guard lakeMask.count == count else { return }
        var river = [Bool](repeating: false, count: count)
        for i in 0..<count {
            river[i] = grid.surface[i] == .voda && !lakeMask[i]
        }
        guard river.contains(true) else { return }
        // Maska se osvježava jer se jezera i tokovi mijenjaju tijekom čišćenja.
        func refreshRiver() {
            for i in 0..<count {
                river[i] = grid.surface[i] == .voda && (i >= lakeMask.count || !lakeMask[i])
            }
        }

        let flow = riverFlowDistance(grid: grid)
        let outletDist = riverOutletDistance(grid: grid, river: river, flow: flow)
        let sources = riverSources(grid: grid, river: river, outletDist: outletDist)
        for source in sources {
            releaseRiverSourceFromSwamp(grid: &grid, row: source / grid.cols, col: source % grid.cols)
        }
        for r in 0..<grid.rows {
            for c in 0..<grid.cols {
                guard river[grid.idx(r, c)] else { continue }
                var degree = 0
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    let rr = r + dr, cc = c + dc
                    guard grid.contains(rr, cc), river[grid.idx(rr, cc)] else { continue }
                    degree += 1
                }
                if degree <= 1 {
                    releaseRiverSourceFromSwamp(grid: &grid, row: r, col: c)
                }
            }
        }

        var rounds = 0
        var changed = true
        while changed, rounds < 12 {
            changed = false
            rounds += 1
            refreshRiver()
            for r in 0..<grid.rows {
                for c in 0..<grid.cols {
                    if grid[r, c] == .mocvara {
                        let riverN = r > 0 && grid[r - 1, c] == .voda
                        let riverS = r + 1 < grid.rows && grid[r + 1, c] == .voda
                        let riverW = c > 0 && grid[r, c - 1] == .voda
                        let riverE = c + 1 < grid.cols && grid[r, c + 1] == .voda
                        if (riverN && riverS) || (riverW && riverE) {
                            grid[r, c] = .tlo
                            changed = true
                        }
                    }
                    guard grid[r, c] == .voda else { continue }
                    let flanked = (swampAcrossRiver(grid: grid, row: r, col: c, dr: 0, dc: -1)
                        && swampAcrossRiver(grid: grid, row: r, col: c, dr: 0, dc: 1))
                        || (swampAcrossRiver(grid: grid, row: r, col: c, dr: -1, dc: 0)
                        && swampAcrossRiver(grid: grid, row: r, col: c, dr: 1, dc: 0))
                    if clearSwampOnRiverAxis(grid: &grid, row: r, col: c) {
                        changed = true
                    }
                    guard riverCellInsideSwamp(grid: grid, row: r, col: c) || flanked else { continue }
                    if clearSwampBesideRiver(grid: &grid, row: r, col: c) {
                        changed = true
                    }
                }
            }
        }
    }

    /// Močvara s obje strane toka, i kad je do nje više vodenih ćelija, prekida rijeku.
    @discardableResult
    private static func clearSwampOnRiverAxis(grid: inout TerrainGrid, row: Int, col: Int) -> Bool {
        var cleared = false
        for (dr, dc) in [(0, 1), (1, 0)] {
            let ahead = swampAcrossRiver(grid: grid, row: row, col: col, dr: dr, dc: dc)
            let behind = swampAcrossRiver(grid: grid, row: row, col: col, dr: -dr, dc: -dc)
            guard ahead, behind else { continue }
            for sign in [1, -1] {
                for step in 1...6 {
                    let rr = row + dr * sign * step
                    let cc = col + dc * sign * step
                    guard grid.contains(rr, cc) else { break }
                    if grid[rr, cc] == .mocvara {
                        grid[rr, cc] = .tlo
                        cleared = true
                        break
                    }
                    if grid[rr, cc] != .voda { break }
                }
            }
        }
        return cleared
    }

    @discardableResult
    private static func clearSwampBesideRiver(grid: inout TerrainGrid, row: Int, col: Int) -> Bool {
        var cleared = false
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let rr = row + dr, cc = col + dc
            guard grid.contains(rr, cc), grid[rr, cc] == .mocvara else { continue }
            grid[rr, cc] = .tlo
            cleared = true
            let stillFlanked = (swampAcrossRiver(grid: grid, row: row, col: col, dr: 0, dc: -1)
                && swampAcrossRiver(grid: grid, row: row, col: col, dr: 0, dc: 1))
                || (swampAcrossRiver(grid: grid, row: row, col: col, dr: -1, dc: 0)
                && swampAcrossRiver(grid: grid, row: row, col: col, dr: 1, dc: 0))
            if !riverCellInsideSwamp(grid: grid, row: row, col: col), !stillFlanked { break }
        }
        return cleared
    }

    /// Jezero ostaje široka voda. Uske izbočine ne ostaju kao kratke rijeke.
    private static func trimLakeSpurs(grid: inout TerrainGrid, lakeMask: inout [Bool]) {
        func waterDegree(_ r: Int, _ c: Int) -> Int {
            var n = 0
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = r + dr, cc = c + dc
                guard grid.contains(rr, cc), grid[rr, cc] == .voda else { continue }
                n += 1
            }
            return n
        }
        var changed = true
        var rounds = 0
        while changed, rounds < 16 {
            changed = false
            rounds += 1
            var componentHasCore = [Bool](repeating: false, count: grid.surface.count)
            var seen = [Bool](repeating: false, count: grid.surface.count)
            for start in 0..<grid.surface.count {
                guard !seen[start], lakeMask[start], grid.surface[start] == .voda else { continue }
                var stack = [start]
                seen[start] = true
                var cells: [Int] = []
                var hasCore = false
                while let i = stack.popLast() {
                    cells.append(i)
                    let r = i / grid.cols
                    let c = i % grid.cols
                    if waterDegree(r, c) >= 3 { hasCore = true }
                    for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                        let rr = r + dr, cc = c + dc
                        guard grid.contains(rr, cc) else { continue }
                        let j = grid.idx(rr, cc)
                        guard !seen[j], lakeMask[j], grid.surface[j] == .voda else { continue }
                        seen[j] = true
                        stack.append(j)
                    }
                }
                if hasCore {
                    for i in cells { componentHasCore[i] = true }
                }
            }
            for r in 0..<grid.rows {
                for c in 0..<grid.cols {
                    let i = grid.idx(r, c)
                    guard lakeMask[i], grid.surface[i] == .voda else { continue }
                    let degree = waterDegree(r, c)
                    if degree <= 1 {
                        grid.surface[i] = .tlo
                        lakeMask[i] = false
                        changed = true
                        continue
                    }
                    guard degree <= 2, componentHasCore[i] else { continue }
                    var rich = 0
                    for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                        let rr = r + dr, cc = c + dc
                        guard grid.contains(rr, cc) else { continue }
                        let j = grid.idx(rr, cc)
                        guard lakeMask[j], grid.surface[j] == .voda else { continue }
                        if waterDegree(rr, cc) >= 3 { rich += 1 }
                    }
                    if rich == 0 {
                        grid.surface[i] = .tlo
                        lakeMask[i] = false
                        changed = true
                    }
                }
            }
        }
    }

    /// Završni oblik vode: jezero je široko, rijeka je duga i ima ušće.
    private static func enforceGeneratedWaterShapes(grid: inout TerrainGrid, lakeMask: inout [Bool]) {
        for _ in 0..<4 {
            enforceGeneratedWaterShapesOnce(grid: &grid, lakeMask: &lakeMask)
        }
    }

    private static func enforceGeneratedWaterShapesOnce(grid: inout TerrainGrid, lakeMask: inout [Bool]) {
        func waterDegree(_ r: Int, _ c: Int) -> Int {
            var n = 0
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = r + dr, cc = c + dc
                guard grid.contains(rr, cc), grid[rr, cc] == .voda else { continue }
                n += 1
            }
            return n
        }
        func touchesSea8(row: Int, col: Int) -> Bool {
            for dr in -1...1 {
                for dc in -1...1 {
                    if dr == 0, dc == 0 { continue }
                    let rr = row + dr, cc = col + dc
                    guard grid.contains(rr, cc) else { continue }
                    if grid[rr, cc] == .more { return true }
                }
            }
            return false
        }
        var lake = [Bool](repeating: false, count: grid.surface.count)
        var seen = [Bool](repeating: false, count: grid.surface.count)
        for start in 0..<grid.surface.count {
            guard !seen[start], grid.surface[start] == .voda else { continue }
            var stack = [start]
            seen[start] = true
            var component: [Int] = []
            var touchesSea = false
            while let i = stack.popLast() {
                component.append(i)
                let r = i / grid.cols
                let c = i % grid.cols
                if touchesSea8(row: r, col: c) { touchesSea = true }
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    let rr = r + dr, cc = c + dc
                    guard grid.contains(rr, cc) else { continue }
                    let j = grid.idx(rr, cc)
                    guard !seen[j], grid.surface[j] == .voda else { continue }
                    seen[j] = true
                    stack.append(j)
                }
            }
            if touchesSea { continue }
            let core = component.filter { waterDegree($0 / grid.cols, $0 % grid.cols) >= 3 }
            guard core.count >= 4 else { continue }
            // Samo jedan prsten uz jezgru. Uski kanal se ne pretvara u jezero.
            let coreSet = Set(core)
            for i in core { lake[i] = true }
            for i in component where waterDegree(i / grid.cols, i % grid.cols) >= 2 {
                let r = i / grid.cols
                let c = i % grid.cols
                let nextToCore = [(-1, 0), (1, 0), (0, -1), (0, 1)].contains { step in
                    let rr = r + step.0, cc = c + step.1
                    guard grid.contains(rr, cc) else { return false }
                    return coreSet.contains(grid.idx(rr, cc))
                }
                if nextToCore { lake[i] = true }
            }
        }
        for i in 0..<grid.surface.count where grid.surface[i] == .voda {
            lakeMask[i] = lake[i]
        }

        let minLen = minimumRiverLength(grid: grid)
        let hasSea = grid.surface.contains(.more)
        seen = [Bool](repeating: false, count: grid.surface.count)
        for start in 0..<grid.surface.count {
            guard !seen[start], grid.surface[start] == .voda, !lake[start] else { continue }
            var stack = [start]
            seen[start] = true
            var component: [Int] = []
            var mouth = false
            while let i = stack.popLast() {
                component.append(i)
                let r = i / grid.cols
                let c = i % grid.cols
                if hasSea, touchesSea8(row: r, col: c) { mouth = true }
                if grid.edgeDistance(row: r, col: c) == 0 { mouth = true }
                if riverEndsAtLakeShore(grid: grid, lakeMask: lake, row: r, col: c) { mouth = true }
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    let rr = r + dr, cc = c + dc
                    guard grid.contains(rr, cc) else { continue }
                    let j = grid.idx(rr, cc)
                    guard !seen[j], grid.surface[j] == .voda, !lake[j] else { continue }
                    seen[j] = true
                    stack.append(j)
                }
            }
            if mouth, component.count >= minLen { continue }
            for i in component {
                grid.surface[i] = .tlo
                lakeMask[i] = false
            }
        }
    }

    /// Makni vodene mrlje koje nisu jezero ni duga rijeka.
    private static func purgeOrphanWater(grid: inout TerrainGrid, lakeMask: inout [Bool]) {
        var seen = [Bool](repeating: false, count: grid.surface.count)
        for start in 0..<grid.surface.count {
            guard !seen[start], grid.surface[start] == .voda else { continue }
            var stack = [start]
            seen[start] = true
            var component: [Int] = []
            var lakeCells = 0
            while let i = stack.popLast() {
                component.append(i)
                if lakeMask[i] { lakeCells += 1 }
                let r = i / grid.cols
                let c = i % grid.cols
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    let rr = r + dr, cc = c + dc
                    guard grid.contains(rr, cc) else { continue }
                    let j = grid.idx(rr, cc)
                    guard !seen[j], grid.surface[j] == .voda else { continue }
                    seen[j] = true
                    stack.append(j)
                }
            }
            if lakeCells > 0, lakeCells < 6 {
                for i in component where lakeMask[i] {
                    grid.surface[i] = .tlo
                    lakeMask[i] = false
                }
            }
        }
    }

    /// Skini močvaru s obala izvora da rijeka ne krene iz močvare i ne izađe iz nje.
    private static func releaseRiverSourceFromSwamp(grid: inout TerrainGrid, row: Int, col: Int) {
        var guardPasses = 0
        while guardPasses < 6, riverCellInsideSwamp(grid: grid, row: row, col: col) || swampBehindSource(grid: grid, row: row, col: col) {
            guardPasses += 1
            var cleared = false
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = row + dr, cc = col + dc
                guard grid.contains(rr, cc), grid[rr, cc] == .mocvara else { continue }
                grid[rr, cc] = .tlo
                cleared = true
            }
            if !cleared { break }
        }
    }

    private static func swampBehindSource(grid: TerrainGrid, row: Int, col: Int) -> Bool {
        var neighbor: (Int, Int)?
        var degree = 0
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let rr = row + dr, cc = col + dc
            guard grid.contains(rr, cc), grid[rr, cc] == .voda else { continue }
            degree += 1
            neighbor = (rr, cc)
        }
        guard degree == 1, let neighbor else { return false }
        let backR = row - (neighbor.0 - row)
        let backC = col - (neighbor.1 - col)
        return grid.contains(backR, backC) && grid[backR, backC] == .mocvara
    }

    private static func riverFlowDistance(grid: TerrainGrid) -> [Int] {
        if grid.surface.contains(.more) {
            return distanceField(grid: grid, match: { $0 == .more })
        }
        var dist = [Int](repeating: 0, count: grid.surface.count)
        for r in 0..<grid.rows {
            for c in 0..<grid.cols {
                dist[grid.idx(r, c)] = grid.edgeDistance(row: r, col: c)
            }
        }
        return dist
    }

    /// Udaljenost rijeke do ušća: more, ili najniži tok ako rijeka ne stiže do mora.
    private static func riverOutletDistance(grid: TerrainGrid, river: [Bool], flow: [Int]) -> [Int] {
        var dist = [Int](repeating: Int.max / 4, count: grid.surface.count)
        var queue: [Int] = []
        let hasSea = grid.surface.contains(.more)
        for r in 0..<grid.rows {
            for c in 0..<grid.cols {
                let i = grid.idx(r, c)
                guard river[i] else { continue }
                let mouth = hasSea
                    ? isAdjacentToSea(grid: grid, row: r, col: c)
                    : grid.edgeDistance(row: r, col: c) == 0
                guard mouth else { continue }
                dist[i] = 0
                queue.append(i)
            }
        }
        var q = 0
        while q < queue.count {
            let i = queue[q]
            q += 1
            let r = i / grid.cols
            let c = i % grid.cols
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = r + dr, cc = c + dc
                guard grid.contains(rr, cc) else { continue }
                let j = grid.idx(rr, cc)
                guard river[j], dist[j] > dist[i] + 1 else { continue }
                dist[j] = dist[i] + 1
                queue.append(j)
            }
        }

        var seen = [Bool](repeating: false, count: grid.surface.count)
        for start in 0..<grid.surface.count {
            guard river[start], dist[start] >= Int.max / 8, !seen[start] else { continue }
            var stack = [start]
            seen[start] = true
            var component: [Int] = []
            var best = flow[start]
            while let i = stack.popLast() {
                component.append(i)
                best = min(best, flow[i])
                let r = i / grid.cols
                let c = i % grid.cols
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    let rr = r + dr, cc = c + dc
                    guard grid.contains(rr, cc) else { continue }
                    let j = grid.idx(rr, cc)
                    guard river[j], !seen[j] else { continue }
                    seen[j] = true
                    stack.append(j)
                }
            }
            var localQueue: [Int] = []
            for i in component where flow[i] == best {
                dist[i] = 0
                localQueue.append(i)
            }
            var lq = 0
            while lq < localQueue.count {
                let i = localQueue[lq]
                lq += 1
                let r = i / grid.cols
                let c = i % grid.cols
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    let rr = r + dr, cc = c + dc
                    guard grid.contains(rr, cc) else { continue }
                    let j = grid.idx(rr, cc)
                    guard river[j], dist[j] > dist[i] + 1 else { continue }
                    dist[j] = dist[i] + 1
                    localQueue.append(j)
                }
            }
        }
        return dist
    }

    /// Izvor je uzvodni vrh rijeke. Ušće uz more ili močvaru nije izvor.
    private static func riverSources(grid: TerrainGrid, river: [Bool], outletDist: [Int]) -> [Int] {
        var sources: [Int] = []
        var seen = [Bool](repeating: false, count: river.count)
        for start in 0..<river.count {
            guard river[start], !seen[start] else { continue }
            var stack = [start]
            seen[start] = true
            var component: [Int] = []
            while let i = stack.popLast() {
                component.append(i)
                let r = i / grid.cols
                let c = i % grid.cols
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    let rr = r + dr, cc = c + dc
                    guard grid.contains(rr, cc) else { continue }
                    let j = grid.idx(rr, cc)
                    guard river[j], !seen[j] else { continue }
                    seen[j] = true
                    stack.append(j)
                }
            }
            var tips: [Int] = []
            for i in component {
                let r = i / grid.cols
                let c = i % grid.cols
                if isAdjacentToSea(grid: grid, row: r, col: c) { continue }
                var degree = 0
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    let rr = r + dr, cc = c + dc
                    guard grid.contains(rr, cc) else { continue }
                    if river[grid.idx(rr, cc)] { degree += 1 }
                }
                if degree <= 1 { tips.append(i) }
            }
            guard !tips.isEmpty else { continue }
            // Uzvodni vrh je najdalje od ušća uz more, ne nužno najdalje od najbližeg mora.
            let best = tips.map { outletDist[$0] }.max() ?? 0
            for tip in tips where outletDist[tip] == best {
                sources.append(tip)
            }
        }
        return sources
    }

    /// Ćelija rijeke unutar močvare: močvara s obje strane korita, i kad je tok širi od jedne ćelije.
    private static func riverCellInsideSwamp(grid: TerrainGrid, row: Int, col: Int) -> Bool {
        if swampAcrossRiver(grid: grid, row: row, col: col, dr: 0, dc: -1)
            && swampAcrossRiver(grid: grid, row: row, col: col, dr: 0, dc: 1) {
            return true
        }
        if swampAcrossRiver(grid: grid, row: row, col: col, dr: -1, dc: 0)
            && swampAcrossRiver(grid: grid, row: row, col: col, dr: 1, dc: 0) {
            return true
        }
        return swampNeighborCount(grid: grid, row: row, col: col) >= 3
    }

    /// U zadanom smjeru, preko riječnih ćelija, stoji močvara.
    private static func swampAcrossRiver(grid: TerrainGrid, row: Int, col: Int, dr: Int, dc: Int) -> Bool {
        for step in 1...6 {
            let rr = row + dr * step
            let cc = col + dc * step
            guard grid.contains(rr, cc) else { return false }
            let surface = grid[rr, cc]
            if surface == .mocvara { return true }
            if surface != .voda { return false }
        }
        return false
    }

    private static func swampNeighborCount(grid: TerrainGrid, row: Int, col: Int) -> Int {
        var n = 0
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let rr = row + dr, cc = col + dc
            guard grid.contains(rr, cc) else { continue }
            if grid[rr, cc] == .mocvara { n += 1 }
        }
        return n
    }

    /// Močvara ne smije dirati more ni rubom ni kutom. Između ostaje kopno.
    private static func separateSwampsFromSea(grid: inout TerrainGrid) {
        var changed = true
        var rounds = 0
        while changed, rounds < 8 {
            changed = false
            rounds += 1
            for r in 0..<grid.rows {
                for c in 0..<grid.cols {
                    guard grid[r, c] == .mocvara else { continue }
                    if swampTouchesSea(grid: grid, row: r, col: c) {
                        grid[r, c] = .tlo
                        changed = true
                    }
                }
            }
        }
    }

    private static func swampTouchesSea(grid: TerrainGrid, row: Int, col: Int) -> Bool {
        for dr in -1...1 {
            for dc in -1...1 {
                if dr == 0, dc == 0 { continue }
                let rr = row + dr, cc = col + dc
                guard grid.contains(rr, cc) else { continue }
                if grid[rr, cc] == .more { return true }
            }
        }
        return false
    }

    /// Jedna pustinja: sjeme na tlu, rast mrlje, ostatak rasutih zrnaca se briše.
    private static func paintConnectedDesert(
        grid: inout TerrainGrid,
        fraction: Double,
        noise: NoiseField,
        rng: inout SplitMix64
    ) {
        let frac = min(1, max(0, fraction))
        guard frac > 0 else { return }
        var hosts: [Int] = []
        for i in 0..<grid.surface.count where grid.surface[i] == .tlo {
            let r = i / grid.cols
            let c = i % grid.cols
            if grid.edgeDistance(row: r, col: c) < 2 { continue }
            if grid.hasNeighborSea(row: r, col: c) { continue }
            hosts.append(i)
        }
        guard !hosts.isEmpty else { return }
        let want = max(1, Int((Double(hosts.count) * frac).rounded()))
        var best = hosts[0]
        var bestScore = -1.0
        for _ in 0..<48 {
            let pick = hosts[Int(rng.next() % UInt64(hosts.count))]
            let r = pick / grid.cols
            let c = pick % grid.cols
            let score = noise.fbm(x: Double(c) / 45 + 2, y: Double(r) / 45 + 7, octaves: 2)
            if score > bestScore {
                bestScore = score
                best = pick
            }
        }
        var frontier = [best]
        var seen: Set<Int> = [best]
        var painted = 0
        while painted < want, !frontier.isEmpty {
            let pick = Int(rng.next() % UInt64(frontier.count))
            let i = frontier.remove(at: pick)
            guard grid.surface[i] == .tlo else { continue }
            let r = i / grid.cols
            let c = i % grid.cols
            let wobble = noise.value(x: Double(c) * 0.17, y: Double(r) * 0.17)
            if painted > 8, wobble < 0.08 { continue }
            grid.surface[i] = .pustinja
            painted += 1
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = r + dr, cc = c + dc
                guard grid.contains(rr, cc) else { continue }
                let j = grid.idx(rr, cc)
                guard seen.insert(j).inserted else { continue }
                guard grid.surface[j] == .tlo else { continue }
                frontier.append(j)
            }
        }
        keepLargestDesert(grid: &grid)
    }

    /// Rijeka smije prijeći pustinju. Nakon toga pustinja opet mora biti jedna cjelina, bez zrnaca.
    private static func restoreConnectedDesert(
        grid: inout TerrainGrid,
        fraction: Double,
        noise: NoiseField,
        rng: inout SplitMix64
    ) {
        keepLargestDesert(grid: &grid)
        var desertCells: [Int] = []
        var land = 0
        for i in 0..<grid.surface.count {
            if grid.surface[i] != .more { land += 1 }
            if grid.surface[i] == .pustinja { desertCells.append(i) }
        }
        let target = max(16, Int((Double(max(1, land)) * min(1, max(0, fraction))).rounded()))
        if desertCells.isEmpty {
            paintConnectedDesert(grid: &grid, fraction: fraction, noise: noise, rng: &rng)
            keepLargestDesert(grid: &grid)
            return
        }
        var frontier = desertCells
        var painted = desertCells.count
        var cursor = 0
        while painted < target, cursor < frontier.count {
            let i = frontier[cursor]
            cursor += 1
            let r = i / grid.cols
            let c = i % grid.cols
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = r + dr, cc = c + dc
                guard grid.contains(rr, cc) else { continue }
                let j = grid.idx(rr, cc)
                guard grid.surface[j] == .tlo else { continue }
                if grid.edgeDistance(row: rr, col: cc) < 1 { continue }
                if grid.hasNeighborSea(row: rr, col: cc) { continue }
                grid.surface[j] = .pustinja
                frontier.append(j)
                painted += 1
                if painted >= target { break }
            }
        }
        purgeGreenSurroundedByDesert(grid: &grid)
        keepLargestDesert(grid: &grid)
        var grown = 0
        for surface in grid.surface where surface == .pustinja { grown += 1 }
        if grown <= 4 {
            for i in 0..<grid.surface.count where grid.surface[i] == .pustinja {
                grid.surface[i] = .tlo
            }
            paintConnectedDesert(grid: &grid, fraction: fraction, noise: noise, rng: &rng)
            purgeGreenSurroundedByDesert(grid: &grid)
            keepLargestDesert(grid: &grid)
        }
    }

    /// Ostavi samo najveću spojenu pustinju.
    private static func keepLargestDesert(grid: inout TerrainGrid) {
        var seen = [Bool](repeating: false, count: grid.surface.count)
        var best: [Int] = []
        var extras: [[Int]] = []
        for start in 0..<grid.surface.count {
            guard !seen[start], grid.surface[start] == .pustinja else { continue }
            var stack = [start]
            seen[start] = true
            var cells: [Int] = []
            while let i = stack.popLast() {
                cells.append(i)
                let r = i / grid.cols
                let c = i % grid.cols
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    let rr = r + dr, cc = c + dc
                    guard grid.contains(rr, cc) else { continue }
                    let j = grid.idx(rr, cc)
                    guard !seen[j], grid.surface[j] == .pustinja else { continue }
                    seen[j] = true
                    stack.append(j)
                }
            }
            if cells.count > best.count {
                if !best.isEmpty { extras.append(best) }
                best = cells
            } else {
                extras.append(cells)
            }
        }
        for component in extras {
            for i in component {
                grid.surface[i] = .tlo
            }
        }
    }

    /// Zeleno okruženo pustinjom sa sve 4 strane postaje pijesak.
    private static func purgeGreenSurroundedByDesert(grid: inout TerrainGrid) {
        for r in 0..<grid.rows {
            for c in 0..<grid.cols {
                let s = grid[r, c]
                guard s == .plodna || s == .trava else { continue }
                if isSurroundedByDesert(grid: grid, row: r, col: c) {
                    grid[r, c] = .pustinja
                }
            }
        }
    }

    private static func isSurroundedByDesert(grid: TerrainGrid, row: Int, col: Int) -> Bool {
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let rr = row + dr, cc = col + dc
            guard grid.contains(rr, cc), grid[rr, cc] == .pustinja else { return false }
        }
        return true
    }

    private static func paintLandFraction(
        grid: inout TerrainGrid,
        fraction: Double,
        noise: NoiseField,
        saltX: Double,
        saltY: Double,
        scale: Double,
        hosts: Set<PovrsinaType>,
        preferNearWater: Bool,
        surface: PovrsinaType,
        minSeaDistance: Int = 0
    ) {
        let frac = min(1, max(0, fraction))
        guard frac > 0 else { return }
        let seaDist = minSeaDistance > 0 ? distanceField(grid: grid, match: { $0 == .more }) : []
        var candidates: [(i: Int, score: Double)] = []
        for r in 0..<grid.rows {
            for c in 0..<grid.cols {
                let i = grid.idx(r, c)
                guard hosts.contains(grid.surface[i]) else { continue }
                if minSeaDistance > 0, seaDist[i] < minSeaDistance { continue }
                var score = noise.fbm(x: Double(c) / scale + saltX, y: Double(r) / scale + saltY, octaves: 2)
                if preferNearWater, grid.hasNeighborWater(row: r, col: c) {
                    score += 0.2
                }
                candidates.append((i, score))
            }
        }
        guard !candidates.isEmpty else { return }
        let want = max(1, Int((Double(candidates.count) * frac).rounded()))
        candidates.sort { $0.score > $1.score }
        for i in 0..<min(want, candidates.count) {
            grid.surface[candidates[i].i] = surface
        }
    }

    private static func paintShores(grid: inout TerrainGrid) {
        for r in 0..<grid.rows {
            for c in 0..<grid.cols {
                let s = grid[r, c]
                guard s == .tlo || s == .trava || s == .plodna || s == .pustinja else { continue }
                if grid.hasNeighborSea(row: r, col: c) {
                    grid[r, c] = .obala
                }
            }
        }
    }

    // MARK: - Graph helpers

    private static func landComponents(grid: TerrainGrid) -> [[Int]] {
        var seen = [Bool](repeating: false, count: grid.surface.count)
        var comps: [[Int]] = []
        for start in 0..<grid.surface.count {
            if seen[start] || grid.surface[start] == .more { continue }
            var stack = [start]
            seen[start] = true
            var cells: [Int] = []
            while let i = stack.popLast() {
                cells.append(i)
                let r = i / grid.cols
                let c = i % grid.cols
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    let rr = r + dr, cc = c + dc
                    guard grid.contains(rr, cc) else { continue }
                    let j = grid.idx(rr, cc)
                    if seen[j] || grid.surface[j] == .more { continue }
                    seen[j] = true
                    stack.append(j)
                }
            }
            comps.append(cells)
        }
        return comps
    }

    private static func seaReachableFromEdge(grid: TerrainGrid) -> [Bool] {
        var seen = [Bool](repeating: false, count: grid.surface.count)
        var queue: [Int] = []
        for r in 0..<grid.rows {
            for c in 0..<grid.cols {
                guard grid.edgeDistance(row: r, col: c) == 0, grid[r, c] == .more else { continue }
                let i = grid.idx(r, c)
                seen[i] = true
                queue.append(i)
            }
        }
        var q = 0
        while q < queue.count {
            let i = queue[q]
            q += 1
            let r = i / grid.cols
            let c = i % grid.cols
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = r + dr, cc = c + dc
                guard grid.contains(rr, cc) else { continue }
                let j = grid.idx(rr, cc)
                if seen[j] || grid[rr, cc] != .more { continue }
                seen[j] = true
                queue.append(j)
            }
        }
        return seen
    }

    private static func distanceField(grid: TerrainGrid, match: (PovrsinaType) -> Bool) -> [Int] {
        var dist = [Int](repeating: Int.max / 4, count: grid.surface.count)
        var queue: [Int] = []
        for i in 0..<grid.surface.count where match(grid.surface[i]) {
            dist[i] = 0
            queue.append(i)
        }
        var q = 0
        while q < queue.count {
            let i = queue[q]
            q += 1
            let r = i / grid.cols
            let c = i % grid.cols
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = r + dr, cc = c + dc
                guard grid.contains(rr, cc) else { continue }
                let j = grid.idx(rr, cc)
                if dist[j] <= dist[i] + 1 { continue }
                dist[j] = dist[i] + 1
                queue.append(j)
            }
        }
        return dist
    }
}

// MARK: - Grid

private struct TerrainGrid {
    let rows: Int
    let cols: Int
    var surface: [PovrsinaType]

    init(rows: Int, cols: Int, fill: PovrsinaType) {
        self.rows = rows
        self.cols = cols
        self.surface = [PovrsinaType](repeating: fill, count: rows * cols)
    }

    func idx(_ r: Int, _ c: Int) -> Int { r * cols + c }

    func contains(_ r: Int, _ c: Int) -> Bool {
        r >= 0 && c >= 0 && r < rows && c < cols
    }

    subscript(r: Int, c: Int) -> PovrsinaType {
        get { surface[idx(r, c)] }
        set { surface[idx(r, c)] = newValue }
    }

    mutating func fill(_ surface: PovrsinaType) {
        for i in 0..<self.surface.count { self.surface[i] = surface }
    }

    func count(where pred: (PovrsinaType) -> Bool) -> Int {
        surface.reduce(0) { $0 + (pred($1) ? 1 : 0) }
    }

    func edgeDistance(row: Int, col: Int) -> Int {
        min(row, col, rows - 1 - row, cols - 1 - col)
    }

    func hasNeighborSea(row: Int, col: Int) -> Bool {
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let rr = row + dr, cc = col + dc
            guard contains(rr, cc) else { continue }
            if self[rr, cc] == .more { return true }
        }
        return false
    }

    func hasNeighborLand(row: Int, col: Int) -> Bool {
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let rr = row + dr, cc = col + dc
            guard contains(rr, cc) else { continue }
            if self[rr, cc] != .more { return true }
        }
        return false
    }

    func hasNeighborWater(row: Int, col: Int) -> Bool {
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let rr = row + dr, cc = col + dc
            guard contains(rr, cc) else { continue }
            let s = self[rr, cc]
            if s == .voda || s == .mocvara { return true }
        }
        return false
    }

    func write(into cells: inout [String: MapCell]) {
        for r in 0..<rows {
            for c in 0..<cols {
                let id = MapCoordinate(row: r, col: c).cellId
                guard var cell = cells[id] else { continue }
                let surface = self[r, c]
                cell.applySurface(surface)
                cell.resource = nil
                if surface == .more {
                    cell.seaDepth = UndergroundTerrain.defaultSeaDepth
                }
                cells[id] = cell
            }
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
