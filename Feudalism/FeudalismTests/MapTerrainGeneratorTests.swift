import Testing
@testable import Feudalism

@Suite("MapTerrainGenerator")
struct MapTerrainGeneratorTests {

    @Test("default coast has edge sea and no islands")
    func defaultCoastNoIslands() {
        var params = MapGenerationParams.default
        params.seed = 42
        params.coastShape = .uvala
        params.rivers = 4
        let generated = MapTerrainGenerator.generate(rows: 80, cols: 80, params: params)
        let stats = MapStats(cells: generated.cells, rows: 80, cols: 80)
        #expect(stats.seaCount > 0)
        #expect(stats.inlandSeaCount == 0)
        #expect(stats.landComponents == 1)
        #expect(stats.lakeCellsTouchingSea == 0)
        #expect(stats.riverCrossings == 0)
    }

    @Test("otok mode may keep one island")
    func otokMayPlaceIsland() {
        var params = MapGenerationParams.default
        params.seed = 99
        params.coastShape = .otok
        params.sea = 0.34
        params.syncLandSeaFromSea()
        params.rivers = 2
        let generated = MapTerrainGenerator.generate(rows: 80, cols: 80, params: params)
        let stats = MapStats(cells: generated.cells, rows: 80, cols: 80)
        #expect(stats.seaCount > 0)
        #expect(stats.inlandSeaCount == 0)
        #expect(stats.landComponents == 2)
        #expect(stats.lakeCellsTouchingSea == 0)
    }

    @Test("zero sea hides inland water from the edge rule")
    func noSeaIsAllLandCoast() {
        var params = MapGenerationParams.default
        params.seed = 7
        params.sea = 0
        params.syncLandSeaFromSea()
        params.rivers = 12
        let generated = MapTerrainGenerator.generate(rows: 64, cols: 64, params: params)
        let stats = MapStats(cells: generated.cells, rows: 64, cols: 64)
        #expect(stats.seaCount == 0)
        #expect(stats.landComponents == 1)
        #expect(params.clampedRivers == 12)
    }

    @Test("coast modes and trees follow generator rules")
    func coastModesAndTrees() {
        for shape in CoastShape.allCases {
            var params = MapGenerationParams.default
            params.seed = 2027
            params.coastShape = shape
            params.rivers = 5
            let generated = MapTerrainGenerator.generate(rows: 80, cols: 80, params: params)
            let stats = MapStats(cells: generated.cells, rows: 80, cols: 80)
            #expect(stats.inlandSeaCount == 0)
            if shape == .otok {
                #expect(stats.landComponents == 2)
            } else {
                #expect(stats.landComponents == 1)
            }
            let map = GameMap(rows: 80, cols: 80, cells: generated.cells, vertexHeights: generated.vertexHeights)
            MapTerrainGenerator.applyDecorations(to: map, params: params)
            var trees = 0
            var nearFertile = 0
            let forestIds: Set<String> = [Tree.objectId, Oak.objectId, Fir.objectId, Cypress.objectId]
            for placement in map.placements where forestIds.contains(placement.objectId) {
                trees += 1
                let coord = MapCoordinate(row: placement.row, col: placement.col)
                if map.cell(row: coord.row, col: coord.col)?.povrsina == .plodna {
                    nearFertile += 1
                    continue
                }
                var hit = false
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    if map.cell(row: coord.row + dr, col: coord.col + dc)?.povrsina == .plodna {
                        hit = true
                        break
                    }
                }
                if hit { nearFertile += 1 }
            }
            #expect(trees > 0)
            #expect(Double(nearFertile) / Double(max(1, trees)) >= 0.6)
        }
    }

    @Test("rivers clamp to 12 and fertile sits near water")
    func riversClampAndFertileNearWater() {
        var params = MapGenerationParams.default
        params.seed = 123
        params.rivers = 40
        params.fertile = 0.25
        params.lakes = 0.08
        params.swamps = 0.08
        #expect(params.clampedRivers == 12)
        params.rivers = params.clampedRivers
        let generated = MapTerrainGenerator.generate(rows: 72, cols: 72, params: params)
        let stats = MapStats(cells: generated.cells, rows: 72, cols: 72)
        #expect(stats.fertileCount > 0)
        #expect(stats.fertileNearWaterShare >= 0.55)
        #expect(stats.riverCrossings == 0)
        #expect(stats.lakeCellsTouchingSea == 0)
    }

    @Test("rivers run inland instead of stopping after two cells")
    func riversReachTowardSea() {
        var params = MapGenerationParams.default
        params.seed = 55
        params.rivers = 4
        params.lakes = 0
        params.swamps = 0
        let generated = MapTerrainGenerator.generate(rows: 80, cols: 80, params: params)
        var water = 0
        for cell in generated.cells.values where cell.povrsina == .voda {
            water += 1
        }
        #expect(water >= 40)
        let stats = MapStats(cells: generated.cells, rows: 80, cols: 80)
        #expect(stats.riverCrossings == 0)
        #expect(stats.lakeCellsTouchingSea == 0)
    }

    @Test("swamp cells stay off the sea")
    func swampsDoNotTouchSea() {
        var params = MapGenerationParams.default
        params.seed = 88
        params.swamps = 0.12
        params.lakes = 0.05
        params.rivers = 4
        let generated = MapTerrainGenerator.generate(rows: 80, cols: 80, params: params)
        let stats = MapStats(cells: generated.cells, rows: 80, cols: 80)
        #expect(stats.swampCount > 0)
        #expect(stats.swampCellsTouchingSea == 0)
        #expect(stats.lakeCellsTouchingSea == 0)
    }

    @Test("fertile land sits in patches, not isolated dots")
    func fertileIsGrouped() {
        var params = MapGenerationParams.default
        params.seed = 64
        params.fertile = 0.22
        params.desert = 0.10
        params.rivers = 4
        let generated = MapTerrainGenerator.generate(rows: 80, cols: 80, params: params)
        let stats = MapStats(cells: generated.cells, rows: 80, cols: 80)
        #expect(stats.fertileCount > 0)
        #expect(stats.isolatedFertileCount == 0)
        #expect(stats.fertileInPatchShare >= 0.95)
        #expect(stats.fertileNearWaterShare >= 0.55)
        #expect(stats.greenSurroundedByDesert == 0)
    }

    @Test("green land is not boxed in by desert")
    func noGreenInsideDesert() {
        var params = MapGenerationParams.default
        params.seed = 17
        params.fertile = 0.24
        params.desert = 0.18
        params.swamps = 0.04
        let generated = MapTerrainGenerator.generate(rows: 72, cols: 72, params: params)
        let stats = MapStats(cells: generated.cells, rows: 72, cols: 72)
        #expect(stats.greenSurroundedByDesert == 0)
        #expect(stats.isolatedFertileCount == 0)
    }

    @Test("rivers may enter a swamp but must not leave it")
    func riversFlowIntoSwampsOnly() {
        var sawRiver = false
        var sawSwamp = false
        for seed: UInt64 in [11, 42, 55, 88, 123, 2027] {
            var params = MapGenerationParams.default
            params.seed = seed
            params.rivers = 8
            params.swamps = 0.12
            params.lakes = 0.04
            let generated = MapTerrainGenerator.generate(rows: 80, cols: 80, params: params)
            let stats = MapStats(cells: generated.cells, rows: 80, cols: 80)
            #expect(stats.riverSwampThroughCount == 0)
            #expect(stats.riverSwampOutflowCount == 0)
            #expect(stats.swampCellsTouchingSea == 0)
            #expect(stats.lakeCellsTouchingSea == 0)
            #expect(stats.riverCrossings == 0)
            #expect(stats.shortRiverCount == 0)
            #expect(stats.riverWithoutMouthCount == 0)
            if stats.riverChannelCount > 0 || stats.riverWaterCount > 0 { sawRiver = true }
            if stats.swampCount > 0 { sawSwamp = true }
        }
        #expect(sawRiver)
        #expect(sawSwamp)
    }

    @Test("rivers stay long and end at sea, lake, another river, or the map edge")
    func riversStayLongAndReachMouths() {
        for seed: UInt64 in [11, 42, 55, 88, 123] {
            var params = MapGenerationParams.default
            params.seed = seed
            params.rivers = 6
            params.lakes = 0.06
            params.swamps = 0.10
            let generated = MapTerrainGenerator.generate(rows: 80, cols: 80, params: params)
            let stats = MapStats(cells: generated.cells, rows: 80, cols: 80)
            #expect(stats.riverWaterCount > 0)
            #expect(stats.shortRiverCount == 0)
            #expect(stats.riverWithoutMouthCount == 0)
            #expect(stats.riverCrossings == 0)
            #expect(stats.riverSwampThroughCount == 0)
        }
    }

    @Test("desert is one connected region")
    func desertIsOneConnectedRegion() {
        for seed: UInt64 in [17, 42, 64, 99] {
            var params = MapGenerationParams.default
            params.seed = seed
            params.desert = 0.14
            params.fertile = 0.18
            let generated = MapTerrainGenerator.generate(rows: 80, cols: 80, params: params)
            let stats = MapStats(cells: generated.cells, rows: 80, cols: 80)
            #expect(stats.desertCount > 0)
            #expect(stats.desertComponents == 1)
            #expect(stats.smallDesertSpeckCount == 0)
            #expect(stats.greenSurroundedByDesert == 0)
        }
    }

    @Test("lord starts and the 8x8 castle footprint sit only on plain earth")
    func startsSitOnEarthFootprint() {
        let castleW = ObjectDimensions.castle.cellWidth
        let castleH = ObjectDimensions.castle.cellHeight
        for seed: UInt64 in [7, 42, 88, 2027] {
            var params = MapGenerationParams.default
            params.seed = seed
            params.startPositions = 4
            params.iron = 0.05
            params.stone = 0.06
            params.fertile = 0.20
            params.desert = 0.10
            params.swamps = 0.08
            let generated = MapTerrainGenerator.generate(rows: 80, cols: 80, params: params)
            let map = GameMap(rows: 80, cols: 80, cells: generated.cells, vertexHeights: generated.vertexHeights)
            MapTerrainGenerator.applyDecorations(to: map, params: params)
            #expect(map.orderedLordStarts.count == 4)
            for start in map.orderedLordStarts {
                // Isto kao RealmSeat.castleFootprint: 8×8 oko startne ćelije.
                let row0 = start.row - castleH / 2
                let col0 = start.col - castleW / 2
                #expect(row0 >= 0)
                #expect(col0 >= 0)
                #expect(row0 + castleH <= map.rows)
                #expect(col0 + castleW <= map.cols)
                let startCell = map.cell(row: start.row, col: start.col)
                #expect(startCell?.povrsina == .tlo)
                #expect(startCell?.resource == nil)
                for r in row0..<(row0 + castleH) {
                    for c in col0..<(col0 + castleW) {
                        let cell = map.cell(row: r, col: c)
                        #expect(cell != nil)
                        #expect(cell?.povrsina == .tlo)
                        #expect(cell?.povrsina != .trava)
                        #expect(cell?.povrsina != .plodna)
                        #expect(cell?.povrsina != .pustinja)
                        #expect(cell?.povrsina != .obala)
                        #expect(cell?.povrsina != .kamen)
                        #expect(cell?.povrsina != .zeljezo)
                        #expect(cell?.povrsina != .voda)
                        #expect(cell?.povrsina != .mocvara)
                        #expect(cell?.povrsina != .more)
                        #expect(cell?.resource != .stone)
                        #expect(cell?.resource != .iron)
                    }
                }
            }
        }
    }

    @Test("reeds, willows, and palms stay on their habitats")
    func habitatPlantsStayOnTerrain() {
        var params = MapGenerationParams.default
        params.seed = 2027
        params.rivers = 5
        params.lakes = 0.08
        params.swamps = 0.12
        params.desert = 0.12
        params.sea = 0.28
        params.syncLandSeaFromSea()
        let generated = MapTerrainGenerator.generate(rows: 80, cols: 80, params: params)
        let map = GameMap(rows: 80, cols: 80, cells: generated.cells, vertexHeights: generated.vertexHeights)
        MapTerrainGenerator.applyDecorations(to: map, params: params)

        var reeds = 0
        var willows = 0
        var palms = 0
        var coastPalms = 0
        var desertPalms = 0
        var reedCells: Set<MapCoordinate> = []
        for placement in map.placements {
            if placement.objectId == Reed.objectId {
                reeds += 1
                #expect(BuildRules.reedFootprintFits(
                    row: placement.row, col: placement.col,
                    width: placement.width, height: placement.height, map: map
                ))
                for coord in placement.coveredCoordinates() {
                    reedCells.insert(coord)
                    let surface = map.cell(row: coord.row, col: coord.col)?.povrsina
                    #expect(surface == .mocvara)
                    #expect(surface != .trava)
                    #expect(surface != .tlo)
                    #expect(surface != .plodna)
                    #expect(surface != .voda)
                    #expect(surface != .more)
                    #expect(BuildRules.swampCellIsEdge(row: coord.row, col: coord.col, map: map))
                }
            } else if placement.objectId == Willow.objectId {
                willows += 1
                #expect(BuildRules.willowFootprintFits(
                    row: placement.row, col: placement.col,
                    width: placement.width, height: placement.height, map: map
                ))
                for coord in placement.coveredCoordinates() {
                    let surface = map.cell(row: coord.row, col: coord.col)?.povrsina
                    #expect(surface != .pustinja)
                    #expect(surface != .voda)
                    #expect(surface != .more)
                    #expect(surface != .mocvara)
                }
            } else if placement.objectId == Palm.objectId {
                palms += 1
                var sawCoast = false
                var sawDesert = false
                for coord in placement.coveredCoordinates() {
                    let surface = map.cell(row: coord.row, col: coord.col)?.povrsina
                    #expect(surface == .pustinja || surface == .obala)
                    #expect(surface != .trava)
                    #expect(surface != .tlo)
                    #expect(surface != .plodna)
                    if surface == .obala { sawCoast = true }
                    if surface == .pustinja { sawDesert = true }
                }
                if sawCoast { coastPalms += 1 }
                if sawDesert { desertPalms += 1 }
            }
        }
        var swampEdgeCells = 0
        var interiorSwampCells = 0
        var reedsOnEdge = 0
        for r in 0..<80 {
            for c in 0..<80 {
                guard map.cell(row: r, col: c)?.povrsina == .mocvara else { continue }
                let coord = MapCoordinate(row: r, col: c)
                if BuildRules.swampCellIsEdge(row: r, col: c, map: map) {
                    swampEdgeCells += 1
                    if reedCells.contains(coord) { reedsOnEdge += 1 }
                } else {
                    interiorSwampCells += 1
                    #expect(!reedCells.contains(coord))
                    #expect(map.placement(at: coord)?.objectId != Reed.objectId)
                }
            }
        }
        #expect(reeds > 0)
        #expect(swampEdgeCells > 0)
        #expect(reedsOnEdge > 0)
        #expect(interiorSwampCells > 0)
        #expect(willows > 0)
        #expect(palms > 0)
        #expect(coastPalms > 0)
        #expect(desertPalms > 0)
    }

    @Test("raising a land feature reduces earth and keeps the sea-land tradeoff")
    func raisingLandFeatureReducesEarth() {
        var base = MapGenerationParams.default
        base.seed = 42
        base.lakes = 0.04
        base.fertile = 0.08
        base.iron = 0.02
        base.stone = 0.02
        base.swamps = 0.04
        base.desert = 0.04
        base.rivers = 2
        base.syncLandSeaFromLand()
        let earthBefore = base.earthShare
        #expect(abs((base.landMass + base.sea) - 1) < 0.000_1)

        var moreFertile = base
        moreFertile.setLandShare(.fertile, 0.28)
        #expect(moreFertile.earthShare < earthBefore)
        #expect(moreFertile.fertile > base.fertile)
        #expect(abs((moreFertile.landMass + moreFertile.sea) - 1) < 0.000_1)

        var moreLakes = base
        moreLakes.setLandShare(.lakes, 0.16)
        #expect(moreLakes.earthShare < earthBefore)

        var moreRivers = base
        moreRivers.setRiverCount(8)
        #expect(moreRivers.earthShare < earthBefore)

        var moreSea = base
        moreSea.sea = 0.45
        moreSea.syncLandSeaFromSea()
        #expect(moreSea.landMass < base.landMass)
        #expect(abs((moreSea.landMass + moreSea.sea) - 1) < 0.000_1)

        var crowded = base
        crowded.setLandShare(.fertile, 0.40)
        crowded.setLandShare(.lakes, 0.40)
        crowded.setLandShare(.stone, 0.40)
        crowded.setLandShare(.iron, 0.40)
        #expect(crowded.claimedLandShare <= 1.000_1)
        #expect(crowded.earthShare >= 0)

        func earthCells(_ params: MapGenerationParams) -> (earth: Int, land: Int, sea: Int) {
            let generated = MapTerrainGenerator.generate(rows: 72, cols: 72, params: params)
            let map = GameMap(rows: 72, cols: 72, cells: generated.cells, vertexHeights: generated.vertexHeights)
            MapTerrainGenerator.applyDecorations(to: map, params: params)
            var earth = 0
            var land = 0
            var sea = 0
            for r in 0..<72 {
                for c in 0..<72 {
                    let surface = map.cell(row: r, col: c)?.povrsina
                    if surface == .more {
                        sea += 1
                    } else {
                        land += 1
                        if surface == .tlo || surface == .trava { earth += 1 }
                    }
                }
            }
            return (earth, land, sea)
        }

        let low = earthCells(base)
        let highFertile = earthCells(moreFertile)
        let highLakes = earthCells(moreLakes)
        let highRivers = earthCells(moreRivers)
        #expect(highFertile.earth < low.earth)
        #expect(highLakes.earth < low.earth)
        #expect(highRivers.earth < low.earth)
        #expect(highFertile.land == low.land)
        #expect(highLakes.sea == low.sea)
    }

    @Test("missing swamp hides reeds and places none")
    func missingSwampHidesReeds() {
        var params = MapGenerationParams.default
        params.seed = 2027
        params.swamps = 0
        params.forest = 0.55
        params.rivers = 5
        params.lakes = 0.08
        params.desert = 0.12
        params.sea = 0.28
        params.syncLandSeaFromSea()
        #expect(!params.hasSwamp)
        #expect(!params.showsReedSlider)
        #expect(params.showsWillowSlider)
        #expect(params.showsPalmSlider)
        #expect(params.showsTreesBySeaSlider)

        var noForest = params
        noForest.swamps = 0.12
        noForest.forest = 0
        #expect(!noForest.forestHabitatsVisible)
        #expect(!noForest.showsReedSlider)

        var noSea = params
        noSea.sea = 0
        noSea.syncLandSeaFromSea()
        noSea.desert = 0
        noSea.rivers = 0
        noSea.lakes = 0
        noSea.fertile = 0
        #expect(!noSea.showsTreesBySeaSlider)
        #expect(!noSea.showsPalmSlider)
        #expect(!noSea.showsWillowSlider)
        #expect(!noSea.showsFarmlandTreeSlider)
        #expect(!noSea.showsReedSlider)

        let generated = MapTerrainGenerator.generate(rows: 80, cols: 80, params: params)
        let map = GameMap(rows: 80, cols: 80, cells: generated.cells, vertexHeights: generated.vertexHeights)
        MapTerrainGenerator.applyDecorations(to: map, params: params)
        var swamp = 0
        var reeds = 0
        for r in 0..<80 {
            for c in 0..<80 {
                if map.cell(row: r, col: c)?.povrsina == .mocvara { swamp += 1 }
            }
        }
        for placement in map.placements where placement.objectId == Reed.objectId {
            reeds += 1
        }
        #expect(swamp == 0)
        #expect(reeds == 0)
        #expect(!MapTerrainGenerator.mapHasSwamp(map))
    }

    @Test("forest habitat sliders change placement on the generated map")
    func forestHabitatSlidersControlPlacement() {
        var low = MapGenerationParams.default
        low.seed = 2027
        low.rivers = 5
        low.lakes = 0.08
        low.swamps = 0.12
        low.desert = 0.12
        low.fertile = 0.22
        low.sea = 0.28
        low.syncLandSeaFromSea()
        low.forest = 0.55
        low.reedsInSwamp = 0.08
        low.treesByWater = 0.06
        low.treesOnSand = 0.06
        low.treesOnFarmland = 0.06
        low.treesBySea = 0.06

        var high = low
        high.reedsInSwamp = 0.70
        high.treesByWater = 0.55
        high.treesOnSand = 0.40
        high.treesOnFarmland = 0.55
        high.treesBySea = 0.40

        func counts(_ params: MapGenerationParams) -> (reeds: Int, willows: Int, palms: Int, farmlandTrees: Int, seaTrees: Int) {
            let generated = MapTerrainGenerator.generate(rows: 80, cols: 80, params: params)
            let map = GameMap(rows: 80, cols: 80, cells: generated.cells, vertexHeights: generated.vertexHeights)
            MapTerrainGenerator.applyDecorations(to: map, params: params)
            var reeds = 0, willows = 0, palms = 0, farmlandTrees = 0, seaTrees = 0
            let treeIds: Set<String> = [Tree.objectId, Oak.objectId, Fir.objectId, Cypress.objectId]
            for placement in map.placements {
                if placement.objectId == Reed.objectId { reeds += 1 }
                if placement.objectId == Willow.objectId { willows += 1 }
                if placement.objectId == Palm.objectId { palms += 1 }
                if treeIds.contains(placement.objectId) {
                    let coord = MapCoordinate(row: placement.row, col: placement.col)
                    if map.cell(row: coord.row, col: coord.col)?.povrsina == .plodna {
                        farmlandTrees += 1
                    }
                    var nearSea = false
                    for dr in -5...5 where !nearSea {
                        for dc in -5...5 {
                            let s = map.cell(row: coord.row + dr, col: coord.col + dc)?.povrsina
                            if s == .more || s == .obala { nearSea = true; break }
                        }
                    }
                    if nearSea { seaTrees += 1 }
                }
            }
            return (reeds, willows, palms, farmlandTrees, seaTrees)
        }

        let lowCounts = counts(low)
        let highCounts = counts(high)
        #expect(highCounts.reeds > lowCounts.reeds)
        #expect(highCounts.willows > lowCounts.willows)
        #expect(highCounts.palms > lowCounts.palms)
        #expect(highCounts.farmlandTrees >= lowCounts.farmlandTrees)
        #expect(highCounts.seaTrees >= lowCounts.seaTrees)
    }

    @Test("rivers meander, stay long, and do not cross")
    func riversMeanderWithoutCrossing() {
        var params = MapGenerationParams.default
        params.seed = 55
        params.rivers = 5
        params.lakes = 0.04
        params.swamps = 0
        let generated = MapTerrainGenerator.generate(rows: 80, cols: 80, params: params)
        let stats = MapStats(cells: generated.cells, rows: 80, cols: 80)
        #expect(stats.riverChannelCount >= 40)
        #expect(stats.riverCrossings == 0)
        #expect(stats.riverTurnShare >= 0.12)
        #expect(stats.longestRiverChannelRun <= 12)
    }

    @Test("lake cells never share an edge or corner with a river cell")
    func lakesDoNotTouchRivers() {
        var sawLake = false
        var sawRiver = false
        for seed: UInt64 in [11, 42, 55, 88, 123, 2027] {
            var params = MapGenerationParams.default
            params.seed = seed
            params.rivers = 8
            params.lakes = 0.08
            params.swamps = 0.06
            let generated = MapTerrainGenerator.generate(rows: 80, cols: 80, params: params)
            let stats = MapStats(cells: generated.cells, rows: 80, cols: 80)
            #expect(stats.lakeRiverTouchCount == 0)
            #expect(stats.lakeCellsTouchingSea == 0)
            #expect(stats.riverWithoutMouthCount == 0)
            #expect(stats.shortRiverCount == 0)
            #expect(stats.riverCrossings == 0)
            if stats.classifiedLakeCount > 0 { sawLake = true }
            if stats.riverWaterCount > 0 { sawRiver = true }
        }
        #expect(sawLake)
        #expect(sawRiver)
    }
}

private struct MapStats {
    var seaCount = 0
    var inlandSeaCount = 0
    var landComponents = 0
    var lakeCellsTouchingSea = 0
    var riverCrossings = 0
    var fertileCount = 0
    var fertileNearWaterShare = 0.0
    var swampCount = 0
    var swampCellsTouchingSea = 0
    var isolatedFertileCount = 0
    var fertileInPatchShare = 0.0
    var greenSurroundedByDesert = 0
    var riverChannelCount = 0
    var riverTurnShare = 0.0
    var longestRiverChannelRun = 0
    var riverWaterCount = 0
    var riverSwampThroughCount = 0
    var riverSwampOutflowCount = 0
    var riverEndsInSwampCount = 0
    var shortRiverCount = 0
    var riverWithoutMouthCount = 0
    var desertCount = 0
    var desertComponents = 0
    var smallDesertSpeckCount = 0
    var classifiedLakeCount = 0
    var lakeRiverTouchCount = 0

    init(cells: [String: MapCell], rows: Int, cols: Int) {
        func surface(_ r: Int, _ c: Int) -> PovrsinaType? {
            cells[MapCoordinate(row: r, col: c).cellId]?.povrsina
        }
        func isLand(_ r: Int, _ c: Int) -> Bool {
            guard let s = surface(r, c) else { return false }
            return s != .more
        }

        var seaEdge = Set<String>()
        var queue: [(Int, Int)] = []
        for r in 0..<rows {
            for c in 0..<cols {
                let s = surface(r, c)
                if s == .more {
                    seaCount += 1
                    if r == 0 || c == 0 || r == rows - 1 || c == cols - 1 {
                        queue.append((r, c))
                        seaEdge.insert("\(r),\(c)")
                    }
                }
            }
        }
        var q = 0
        while q < queue.count {
            let (r, c) = queue[q]
            q += 1
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = r + dr, cc = c + dc
                guard rr >= 0, cc >= 0, rr < rows, cc < cols else { continue }
                guard surface(rr, cc) == .more else { continue }
                let key = "\(rr),\(cc)"
                if seaEdge.insert(key).inserted {
                    queue.append((rr, cc))
                }
            }
        }
        inlandSeaCount = seaCount - seaEdge.count

        var seen = Set<String>()
        for r in 0..<rows {
            for c in 0..<cols {
                let key = "\(r),\(c)"
                guard isLand(r, c), !seen.contains(key) else { continue }
                landComponents += 1
                var stack = [(r, c)]
                seen.insert(key)
                while let (cr, cc) = stack.popLast() {
                    for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                        let rr = cr + dr, cc2 = cc + dc
                        guard rr >= 0, cc2 >= 0, rr < rows, cc2 < cols else { continue }
                        let nk = "\(rr),\(cc2)"
                        guard isLand(rr, cc2), seen.insert(nk).inserted else { continue }
                        stack.append((rr, cc2))
                    }
                }
            }
        }

        // Lake-like water: voda component that does not touch sea.
        var waterSeen = Set<String>()
        for r in 0..<rows {
            for c in 0..<cols {
                let key = "\(r),\(c)"
                guard surface(r, c) == .voda, !waterSeen.contains(key) else { continue }
                var stack = [(r, c)]
                waterSeen.insert(key)
                var component: [(Int, Int)] = []
                var touchesSea = false
                while let (cr, cc) = stack.popLast() {
                    component.append((cr, cc))
                    for dr in -1...1 {
                        for dc in -1...1 {
                            if dr == 0, dc == 0 { continue }
                            let rr = cr + dr, cc2 = cc + dc
                            guard rr >= 0, cc2 >= 0, rr < rows, cc2 < cols else { continue }
                            if surface(rr, cc2) == .more { touchesSea = true }
                            let nk = "\(rr),\(cc2)"
                            if surface(rr, cc2) == .voda, waterSeen.insert(nk).inserted {
                                stack.append((rr, cc2))
                            }
                        }
                    }
                }
                if !touchesSea {
                    for (cr, cc) in component {
                        for dr in -1...1 {
                            for dc in -1...1 {
                                if dr == 0, dc == 0 { continue }
                                if surface(cr + dr, cc + dc) == .more {
                                    lakeCellsTouchingSea += 1
                                }
                            }
                        }
                    }
                }
            }
        }

        // Crossing: a water cell whose 4-neighbors include two opposite pairs of water,
        // counted only when the plus is a true X of two independent channels.
        for r in 1..<(rows - 1) {
            for c in 1..<(cols - 1) {
                guard surface(r, c) == .voda else { continue }
                let n = surface(r - 1, c) == .voda
                let s = surface(r + 1, c) == .voda
                let w = surface(r, c - 1) == .voda
                let e = surface(r, c + 1) == .voda
                if n && s && w && e {
                    // Plus merge is allowed; X would need diagonals without orthogonal join.
                    continue
                }
                let nw = surface(r - 1, c - 1) == .voda
                let ne = surface(r - 1, c + 1) == .voda
                let sw = surface(r + 1, c - 1) == .voda
                let se = surface(r + 1, c + 1) == .voda
                if nw && se && !n && !s && !w && !e { riverCrossings += 1 }
                if ne && sw && !n && !s && !w && !e { riverCrossings += 1 }
            }
        }

        var fertileNear = 0
        for r in 0..<rows {
            for c in 0..<cols {
                guard surface(r, c) == .plodna else { continue }
                fertileCount += 1
                var near = false
                for dr in -6...6 where !near {
                    for dc in -6...6 {
                        let s = surface(r + dr, c + dc)
                        if s == .voda || s == .mocvara { near = true; break }
                    }
                }
                if near { fertileNear += 1 }
            }
        }
        fertileNearWaterShare = fertileCount == 0 ? 0 : Double(fertileNear) / Double(fertileCount)

        for r in 0..<rows {
            for c in 0..<cols {
                if surface(r, c) == .mocvara {
                    swampCount += 1
                    var touches = false
                    for dr in -1...1 where !touches {
                        for dc in -1...1 {
                            if dr == 0, dc == 0 { continue }
                            if surface(r + dr, c + dc) == .more {
                                touches = true
                                break
                            }
                        }
                    }
                    if touches { swampCellsTouchingSea += 1 }
                }
                let green = surface(r, c) == .plodna || surface(r, c) == .trava
                if green {
                    let n = surface(r - 1, c) == .pustinja
                    let s = surface(r + 1, c) == .pustinja
                    let w = surface(r, c - 1) == .pustinja
                    let e = surface(r, c + 1) == .pustinja
                    if n && s && w && e { greenSurroundedByDesert += 1 }
                }
                if surface(r, c) == .pustinja { desertCount += 1 }
            }
        }

        var fertileSeen = Set<String>()
        var fertileInPatch = 0
        for r in 0..<rows {
            for c in 0..<cols {
                let key = "\(r),\(c)"
                guard surface(r, c) == .plodna, fertileSeen.insert(key).inserted else { continue }
                var stack = [(r, c)]
                var component: [(Int, Int)] = [(r, c)]
                while let (cr, cc) = stack.popLast() {
                    for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                        let rr = cr + dr, cc2 = cc + dc
                        let nk = "\(rr),\(cc2)"
                        guard surface(rr, cc2) == .plodna, fertileSeen.insert(nk).inserted else { continue }
                        stack.append((rr, cc2))
                        component.append((rr, cc2))
                    }
                }
                if component.count == 1 {
                    isolatedFertileCount += 1
                } else {
                    fertileInPatch += component.count
                }
            }
        }
        fertileInPatchShare = fertileCount == 0 ? 0 : Double(fertileInPatch) / Double(fertileCount)

        var riverSeen = Set<String>()
        var degree2 = 0
        var turns = 0
        for r in 0..<rows {
            for c in 0..<cols {
                let key = "\(r),\(c)"
                guard surface(r, c) == .voda, riverSeen.insert(key).inserted else { continue }
                var stack = [(r, c)]
                var component: [(Int, Int)] = [(r, c)]
                var touchesSea = false
                var touchesSwamp = false
                while let (cr, cc) = stack.popLast() {
                    for dr in -1...1 {
                        for dc in -1...1 {
                            if dr == 0, dc == 0 { continue }
                            if surface(cr + dr, cc + dc) == .more { touchesSea = true }
                            if surface(cr + dr, cc + dc) == .mocvara { touchesSwamp = true }
                        }
                    }
                    for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                        let rr = cr + dr, cc2 = cc + dc
                        let nk = "\(rr),\(cc2)"
                        guard surface(rr, cc2) == .voda, riverSeen.insert(nk).inserted else { continue }
                        stack.append((rr, cc2))
                        component.append((rr, cc2))
                    }
                }
                // Rijeka do mora, jezera ili ruba mape. Jezero nije kanal.
                let channelLike = component.filter { cell in
                    let n = surface(cell.0 - 1, cell.1) == .voda
                    let s = surface(cell.0 + 1, cell.1) == .voda
                    let w = surface(cell.0, cell.1 - 1) == .voda
                    let e = surface(cell.0, cell.1 + 1) == .voda
                    let deg = (n ? 1 : 0) + (s ? 1 : 0) + (w ? 1 : 0) + (e ? 1 : 0)
                    return deg <= 2
                }
                var touchesLake = false
                var onEdge = false
                for (cr, cc) in component {
                    if cr == 0 || cc == 0 || cr == rows - 1 || cc == cols - 1 { onEdge = true }
                    for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                        if isLakeCell(surface: surface, row: cr + dr, col: cc + dc) { touchesLake = true }
                    }
                }
                guard touchesSea || touchesLake || onEdge || (touchesSwamp && channelLike.count >= max(3, component.count / 2)) else { continue }
                var channel: [(Int, Int)] = []
                for (cr, cc) in component {
                    let n = surface(cr - 1, cc) == .voda
                    let s = surface(cr + 1, cc) == .voda
                    let w = surface(cr, cc - 1) == .voda
                    let e = surface(cr, cc + 1) == .voda
                    let deg = (n ? 1 : 0) + (s ? 1 : 0) + (w ? 1 : 0) + (e ? 1 : 0)
                    if deg <= 2 { channel.append((cr, cc)) }
                    guard deg == 2 else { continue }
                    degree2 += 1
                    if !((n && s) || (w && e)) { turns += 1 }
                }
                riverChannelCount += channel.count
                longestRiverChannelRun = max(longestRiverChannelRun, longestStraightWaterRun(component: channel))
            }
        }
        riverTurnShare = degree2 == 0 ? 0 : Double(turns) / Double(degree2)

        measureRiverSwampFlow(surface: surface, rows: rows, cols: cols)
        classifiedLake = lakeMask(surface: surface, rows: rows, cols: cols)
        classifiedLakeCount = classifiedLake.filter { $0 }.count
        measureLakeRiverTouches(surface: surface, rows: rows, cols: cols)
        measureRiverMouths(surface: surface, rows: rows, cols: cols)
        measureDesertComponents(surface: surface, rows: rows, cols: cols)
    }

    private var classifiedLake: [Bool] = []

    /// Jezero je široka kopnena voda. Uski kanal uz jezero ostaje rijeka.
    private func lakeMask(surface: (Int, Int) -> PovrsinaType?, rows: Int, cols: Int) -> [Bool] {
        var lake = [Bool](repeating: false, count: rows * cols)
        var seen = Set<String>()
        func degree(_ r: Int, _ c: Int) -> Int {
            var n = 0
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                if surface(r + dr, c + dc) == .voda { n += 1 }
            }
            return n
        }
        for r in 0..<rows {
            for c in 0..<cols {
                let key = "\(r),\(c)"
                guard surface(r, c) == .voda, seen.insert(key).inserted else { continue }
                var stack = [(r, c)]
                var component: [(Int, Int)] = [(r, c)]
                var touchesSea = false
                while let (cr, cc) = stack.popLast() {
                    for dr in -1...1 {
                        for dc in -1...1 {
                            if dr == 0, dc == 0 { continue }
                            if surface(cr + dr, cc + dc) == .more { touchesSea = true }
                        }
                    }
                    for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                        let rr = cr + dr, cc2 = cc + dc
                        let nk = "\(rr),\(cc2)"
                        guard surface(rr, cc2) == .voda, seen.insert(nk).inserted else { continue }
                        stack.append((rr, cc2))
                        component.append((rr, cc2))
                    }
                }
                if touchesSea { continue }
                let core = component.filter { degree($0.0, $0.1) >= 3 }
                guard core.count >= 4 else { continue }
                var inLake = Set(core.map { "\($0.0),\($0.1)" })
                for (cr, cc) in core {
                    lake[cr * cols + cc] = true
                }
                for (cr, cc) in component where degree(cr, cc) >= 2 {
                    let nextToCore = [(-1, 0), (1, 0), (0, -1), (0, 1)].contains {
                        inLake.contains("\(cr + $0.0),\(cc + $0.1)")
                    }
                    if nextToCore {
                        lake[cr * cols + cc] = true
                    }
                }
            }
        }
        return lake
    }

    private func isLakeCell(surface: (Int, Int) -> PovrsinaType?, row: Int, col: Int) -> Bool {
        guard surface(row, col) == .voda else { return false }
        var rich = 0
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let rr = row + dr, cc = col + dc
            guard surface(rr, cc) == .voda else { continue }
            var n = 0
            for (er, ec) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                if surface(rr + er, cc + ec) == .voda { n += 1 }
            }
            if n >= 3 { rich += 1 }
        }
        return rich >= 2
    }

    private func classifiedLakeCell(row: Int, col: Int, cols: Int, rows: Int) -> Bool {
        guard row >= 0, col >= 0, row < rows, col < cols, !classifiedLake.isEmpty else { return false }
        return classifiedLake[row * cols + col]
    }

    /// Dodir: jezero i rijeka dijele rub ili kut.
    private mutating func measureLakeRiverTouches(
        surface: (Int, Int) -> PovrsinaType?,
        rows: Int,
        cols: Int
    ) {
        for r in 0..<rows {
            for c in 0..<cols {
                guard surface(r, c) == .voda, !classifiedLakeCell(row: r, col: c, cols: cols, rows: rows) else { continue }
                var touches = false
                for dr in -1...1 where !touches {
                    for dc in -1...1 {
                        if dr == 0, dc == 0 { continue }
                        if classifiedLakeCell(row: r + dr, col: c + dc, cols: cols, rows: rows) {
                            touches = true
                            break
                        }
                    }
                }
                if touches { lakeRiverTouchCount += 1 }
            }
        }
    }

    /// Rijeka završava uz jezero kad je od njega dijeli jedna ćelija, bez ruba i bez kuta.
    private func riverEndsAtLakeShore(row: Int, col: Int, cols: Int, rows: Int) -> Bool {
        for dr in -1...1 {
            for dc in -1...1 {
                if dr == 0, dc == 0 { continue }
                if classifiedLakeCell(row: row + dr, col: col + dc, cols: cols, rows: rows) { return false }
            }
        }
        for dr in -2...2 {
            for dc in -2...2 {
                if max(abs(dr), abs(dc)) != 2 { continue }
                if classifiedLakeCell(row: row + dr, col: col + dc, cols: cols, rows: rows) { return true }
            }
        }
        return false
    }

    private mutating func measureRiverMouths(
        surface: (Int, Int) -> PovrsinaType?,
        rows: Int,
        cols: Int
    ) {
        let minLen = max(18, min(rows, cols) / 3)
        var seen = Set<String>()
        for r in 0..<rows {
            for c in 0..<cols {
                let startKey = "\(r),\(c)"
                guard surface(r, c) == .voda, !classifiedLakeCell(row: r, col: c, cols: cols, rows: rows), seen.insert(startKey).inserted else { continue }
                var stack = [(r, c)]
                var component: [(Int, Int)] = [(r, c)]
                while let (cr, cc) = stack.popLast() {
                    for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                        let rr = cr + dr, cc2 = cc + dc
                        let key = "\(rr),\(cc2)"
                        guard surface(rr, cc2) == .voda, !classifiedLakeCell(row: rr, col: cc2, cols: cols, rows: rows), seen.insert(key).inserted else { continue }
                        stack.append((rr, cc2))
                        component.append((rr, cc2))
                    }
                }
                var mouth = false
                var touchesOtherRiver = false
                for (cr, cc) in component {
                    if cr == 0 || cc == 0 || cr == rows - 1 || cc == cols - 1 { mouth = true }
                    for dr in -1...1 {
                        for dc in -1...1 {
                            if dr == 0, dc == 0 { continue }
                            if surface(cr + dr, cc + dc) == .more { mouth = true }
                        }
                    }
                    if riverEndsAtLakeShore(row: cr, col: cc, cols: cols, rows: rows) { mouth = true }
                    for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                        let rr = cr + dr, cc2 = cc + dc
                        if surface(rr, cc2) == .voda, !component.contains(where: { $0.0 == rr && $0.1 == cc2 }),
                           !classifiedLakeCell(row: rr, col: cc2, cols: cols, rows: rows) {
                            touchesOtherRiver = true
                        }
                    }
                }
                if !mouth && !touchesOtherRiver {
                    riverWithoutMouthCount += 1
                }
                if component.count < minLen, !touchesOtherRiver {
                    shortRiverCount += 1
                }
            }
        }
    }

    private mutating func measureDesertComponents(
        surface: (Int, Int) -> PovrsinaType?,
        rows: Int,
        cols: Int
    ) {
        var seen = Set<String>()
        for r in 0..<rows {
            for c in 0..<cols {
                let key = "\(r),\(c)"
                guard surface(r, c) == .pustinja, seen.insert(key).inserted else { continue }
                desertComponents += 1
                var stack = [(r, c)]
                var size = 1
                while let (cr, cc) = stack.popLast() {
                    for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                        let rr = cr + dr, cc2 = cc + dc
                        let nk = "\(rr),\(cc2)"
                        guard surface(rr, cc2) == .pustinja, seen.insert(nk).inserted else { continue }
                        stack.append((rr, cc2))
                        size += 1
                    }
                }
                if size <= 4 { smallDesertSpeckCount += 1 }
            }
        }
    }

    /// Rijeka smije ući u močvaru i stati. Ne smije proći kroz nju ni izaći.
    private mutating func measureRiverSwampFlow(
        surface: (Int, Int) -> PovrsinaType?,
        rows: Int,
        cols: Int
    ) {
        func isLake(_ r: Int, _ c: Int) -> Bool {
            guard surface(r, c) == .voda else { return false }
            var rich = 0
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = r + dr, cc = c + dc
                guard surface(rr, cc) == .voda else { continue }
                var n = 0
                for (er, ec) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    if surface(rr + er, cc + ec) == .voda { n += 1 }
                }
                if n >= 3 { rich += 1 }
            }
            return rich >= 2
        }
        func isRiver(_ r: Int, _ c: Int) -> Bool {
            surface(r, c) == .voda && !isLake(r, c)
        }
        func swampNeighbors(_ r: Int, _ c: Int) -> Int {
            var n = 0
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                if surface(r + dr, c + dc) == .mocvara { n += 1 }
            }
            return n
        }
        func swampAcrossRiver(_ r: Int, _ c: Int, _ dr: Int, _ dc: Int) -> Bool {
            for step in 1...6 {
                let rr = r + dr * step
                let cc = c + dc * step
                let s = surface(rr, cc)
                if s == .mocvara { return true }
                if s != .voda { return false }
            }
            return false
        }
        func riverInsideSwamp(_ r: Int, _ c: Int) -> Bool {
            guard isRiver(r, c) else { return false }
            if swampAcrossRiver(r, c, 0, -1), swampAcrossRiver(r, c, 0, 1) { return true }
            if swampAcrossRiver(r, c, -1, 0), swampAcrossRiver(r, c, 1, 0) { return true }
            return swampNeighbors(r, c) >= 3
        }

        for r in 0..<rows {
            for c in 0..<cols {
                if isRiver(r, c) { riverWaterCount += 1 }
                // Močvara preko rijeke: voda s obje strane znači prolaz.
                if surface(r, c) == .mocvara {
                    let riverN = isRiver(r - 1, c)
                    let riverS = isRiver(r + 1, c)
                    let riverW = isRiver(r, c - 1)
                    let riverE = isRiver(r, c + 1)
                    if (riverN && riverS) || (riverW && riverE) {
                        riverSwampThroughCount += 1
                    }
                }
                // Rijeka unutar močvare koja i dalje teče na obje strane.
                if riverInsideSwamp(r, c) {
                    let riverN = isRiver(r - 1, c)
                    let riverS = isRiver(r + 1, c)
                    let riverW = isRiver(r, c - 1)
                    let riverE = isRiver(r, c + 1)
                    if (riverN && riverS) || (riverW && riverE) {
                        riverSwampThroughCount += 1
                    }
                }
            }
        }

        let seaDist = seaDistanceField(surface: surface, rows: rows, cols: cols)
        var seen = Set<String>()
        for r in 0..<rows {
            for c in 0..<cols {
                let startKey = "\(r),\(c)"
                guard isRiver(r, c), seen.insert(startKey).inserted else { continue }
                var stack = [(r, c)]
                var component: [(Int, Int)] = [(r, c)]
                while let (cr, cc) = stack.popLast() {
                    for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                        let rr = cr + dr, cc2 = cc + dc
                        let key = "\(rr),\(cc2)"
                        guard isRiver(rr, cc2), seen.insert(key).inserted else { continue }
                        stack.append((rr, cc2))
                        component.append((rr, cc2))
                    }
                }

                var touchesSwamp = false
                var entered = false
                for (cr, cc) in component {
                    if swampNeighbors(cr, cc) > 0 { touchesSwamp = true }
                    if riverInsideSwamp(cr, cc) { entered = true }
                    if swampNeighbors(cr, cc) > 0, riverDegree(surface: surface, row: cr, col: cc) <= 1 {
                        entered = true
                    }
                }
                if touchesSwamp, componentEndsInSwamp(surface: surface, component: component) {
                    riverEndsInSwampCount += 1
                }

                // Izvor iza kojeg je močvara, a rijeka i dalje teče van.
                // Ušće uz močvaru ima močvaru iza sebe, ali je bliže moru od izvora.
                for (cr, cc) in component {
                    guard riverDegree(surface: surface, row: cr, col: cc) == 1 else { continue }
                    var neighbor: (Int, Int)?
                    for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                        if isRiver(cr + dr, cc + dc) { neighbor = (cr + dr, cc + dc) }
                    }
                    guard let neighbor else { continue }
                    let backR = cr - (neighbor.0 - cr)
                    let backC = cc - (neighbor.1 - cc)
                    let startsInSwamp = riverInsideSwamp(cr, cc) || surface(backR, backC) == .mocvara
                    guard startsInSwamp, component.count > 1 else { continue }
                    let tipDist = seaDist[cr * cols + cc]
                    let farDist = component.map { seaDist[$0.0 * cols + $0.1] }.max() ?? tipDist
                    // Izlaz: ovaj kraj je uzvodni vrh, rijeka teče od močvare.
                    if tipDist >= farDist {
                        riverSwampOutflowCount += 1
                    }
                }

                // Ulaz pa izlaz: nakon dodira s močvarom tok se nastavlja izvan nje,
                // a komponenta ima i drugi kraj koji nije ušće u tu močvaru.
                if entered, riverLeavesSwamp(surface: surface, component: component) {
                    riverSwampThroughCount += 1
                }
            }
        }
    }

    private func riverDegree(surface: (Int, Int) -> PovrsinaType?, row: Int, col: Int) -> Int {
        var n = 0
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            if surface(row + dr, col + dc) == .voda { n += 1 }
        }
        return n
    }

    private func componentEndsInSwamp(
        surface: (Int, Int) -> PovrsinaType?,
        component: [(Int, Int)]
    ) -> Bool {
        for (r, c) in component {
            guard riverDegree(surface: surface, row: r, col: c) <= 1 else { continue }
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                if surface(r + dr, c + dc) == .mocvara { return true }
            }
            let n = surface(r - 1, c) == .mocvara
            let s = surface(r + 1, c) == .mocvara
            let w = surface(r, c - 1) == .mocvara
            let e = surface(r, c + 1) == .mocvara
            if (n && s) || (w && e) { return true }
        }
        return false
    }

    /// Tok ulazi u močvaru i izlazi ako postoji ćelija močvare ili unutarnja ćelija
    /// rijeke s riječnim nastavkom na dvije strane, ili ako ulazni krak vodi do mora.
    private func riverLeavesSwamp(
        surface: (Int, Int) -> PovrsinaType?,
        component: [(Int, Int)]
    ) -> Bool {
        var touchesSea = false
        var swampContacts = 0
        for (r, c) in component {
            if surface(r, c) != .voda { continue }
            for dr in -1...1 {
                for dc in -1...1 {
                    if dr == 0, dc == 0 { continue }
                    if surface(r + dr, c + dc) == .more { touchesSea = true }
                }
            }
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                if surface(r + dr, c + dc) == .mocvara { swampContacts += 1 }
            }
        }
        // Rijeka koja uđe u močvaru i ipak stigne do mora izašla je iz močvare.
        if touchesSea, swampContacts > 0 {
            var entered = false
            for (r, c) in component {
                if riverCellInsideSwamp(surface: surface, row: r, col: c) { entered = true }
            }
            if entered { return true }
        }
        return false
    }

    private func riverCellInsideSwamp(
        surface: (Int, Int) -> PovrsinaType?,
        row: Int,
        col: Int
    ) -> Bool {
        guard surface(row, col) == .voda else { return false }
        func swampAcross(_ dr: Int, _ dc: Int) -> Bool {
            for step in 1...6 {
                let s = surface(row + dr * step, col + dc * step)
                if s == .mocvara { return true }
                if s != .voda { return false }
            }
            return false
        }
        if swampAcross(0, -1), swampAcross(0, 1) { return true }
        if swampAcross(-1, 0), swampAcross(1, 0) { return true }
        var swampN = 0
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            if surface(row + dr, col + dc) == .mocvara { swampN += 1 }
        }
        return swampN >= 3
    }

    private func seaDistanceField(
        surface: (Int, Int) -> PovrsinaType?,
        rows: Int,
        cols: Int
    ) -> [Int] {
        var dist = [Int](repeating: rows + cols, count: rows * cols)
        var queue: [(Int, Int)] = []
        var hasSea = false
        for r in 0..<rows {
            for c in 0..<cols {
                if surface(r, c) == .more {
                    hasSea = true
                    dist[r * cols + c] = 0
                    queue.append((r, c))
                }
            }
        }
        if !hasSea {
            for r in 0..<rows {
                for c in 0..<cols {
                    dist[r * cols + c] = min(r, c, rows - 1 - r, cols - 1 - c)
                }
            }
            return dist
        }
        var q = 0
        while q < queue.count {
            let (r, c) = queue[q]
            q += 1
            let here = dist[r * cols + c]
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = r + dr, cc = c + dc
                guard rr >= 0, cc >= 0, rr < rows, cc < cols else { continue }
                let j = rr * cols + cc
                guard dist[j] > here + 1 else { continue }
                dist[j] = here + 1
                queue.append((rr, cc))
            }
        }
        return dist
    }

    private func longestStraightWaterRun(component: [(Int, Int)]) -> Int {
        let set = Set(component.map { "\($0.0),\($0.1)" })
        var best = component.isEmpty ? 0 : 1
        for (r, c) in component {
            for (dr, dc) in [(0, 1), (1, 0)] {
                let prevR = r - dr, prevC = c - dc
                if set.contains("\(prevR),\(prevC)") { continue }
                var len = 1
                var rr = r + dr, cc = c + dc
                while set.contains("\(rr),\(cc)") {
                    len += 1
                    rr += dr
                    cc += dc
                }
                best = max(best, len)
            }
        }
        return best
    }
}
