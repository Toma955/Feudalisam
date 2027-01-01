import Testing
@testable import Feudalism

@Suite("MapTopDownPreview")
struct MapTopDownPreviewTests {

    @Test("named surfaces use the requested preview colors")
    func namedSurfaceColors() {
        let desert = MapTopDownPreview.rgb(for: .pustinja)
        #expect(desert.r > 200 && desert.g > 160 && desert.b < 90)

        let swamp = MapTopDownPreview.rgb(for: .mocvara)
        #expect(swamp.g > swamp.r && swamp.g > swamp.b)
        #expect(swamp.r < 50 && swamp.g < 100 && swamp.b < 50)

        let farmland = MapTopDownPreview.rgb(for: .plodna)
        #expect(farmland.g > farmland.r && farmland.g > farmland.b)
        #expect(farmland.g > 180 && farmland.r > 100)

        let riverLake = MapTopDownPreview.rgb(for: .voda)
        #expect(riverLake.b > riverLake.r && riverLake.g > 160 && riverLake.b > 200)

        let sea = MapTopDownPreview.rgb(for: .more)
        #expect(sea.b > sea.r && sea.b > sea.g)
        #expect(sea.r < 40 && sea.b < 150 && sea.b > 80)

        let stone = MapTopDownPreview.rgb(for: .kamen)
        #expect(abs(Int(stone.r) - Int(stone.g)) <= 4)
        #expect(abs(Int(stone.g) - Int(stone.b)) <= 4)
        #expect(stone.r > 100 && stone.r < 180)

        let iron = MapTopDownPreview.rgb(for: .zeljezo)
        #expect(iron.r > 180 && iron.g > 50 && iron.g < 120 && iron.b < 70)

        let named: [PovrsinaType] = [.pustinja, .mocvara, .plodna, .voda, .more, .kamen, .zeljezo]
        let colors = named.map { MapTopDownPreview.rgb(for: $0) }
        #expect(Set(colors.map { "\($0.r),\($0.g),\($0.b)" }).count == named.count)
    }

    @Test("soil, grass, and coast stay distinct from named preview colors")
    func otherLandTones() {
        let named = Set(
            [PovrsinaType.pustinja, .mocvara, .plodna, .voda, .more, .kamen, .zeljezo]
                .map { MapTopDownPreview.rgb(for: $0) }
                .map { "\($0.r),\($0.g),\($0.b)" }
        )
        for surface in [PovrsinaType.tlo, .trava, .obala] {
            let color = MapTopDownPreview.rgb(for: surface)
            #expect(!named.contains("\(color.r),\(color.g),\(color.b)"))
        }
        let grass = MapTopDownPreview.rgb(for: .trava)
        let farmland = MapTopDownPreview.rgb(for: .plodna)
        #expect(grass.g < farmland.g)
    }

    @Test("200x200 grid downsamples under the preview cap")
    func downsampleLargeMap() {
        let rows = 200
        let cols = 200
        var surfaces = [PovrsinaType](repeating: .tlo, count: rows * cols)
        for c in 0..<cols {
            surfaces[40 * cols + c] = .voda
        }
        surfaces[10 * cols + 10] = .zeljezo
        let small = MapTopDownPreview.downsample(rows: rows, cols: cols, surfaces: surfaces)
        #expect(small.rows <= MapTopDownPreview.maxPreviewSide)
        #expect(small.cols <= MapTopDownPreview.maxPreviewSide)
        #expect(small.surfaces.count == small.rows * small.cols)
        #expect(small.surfaces.contains(.voda) || small.surfaces.contains(.tlo))
    }
}
