import Foundation
import Testing
@testable import Feudalism

@Suite("MapCatalogFilter")
struct MapCatalogFilterTests {

    private let maps: [MapCatalogEntry] = [
        MapCatalogEntry(
            path: "200x200/solo.json",
            rows: 200, cols: 200,
            slot: "solo",
            displayName: "Solo mala",
            sizeCategory: "small",
            suggestedPlayers: "1-2",
            tags: ["solo", "1v1"]
        ),
        MapCatalogEntry(
            path: "600x600/mid.json",
            rows: 600, cols: 600,
            slot: "dual",
            displayName: "Duel srednja",
            sizeCategory: "medium",
            suggestedPlayers: "2",
            tags: ["dual", "1v1"]
        ),
        MapCatalogEntry(
            path: "1000x1000/big.json",
            rows: 1000, cols: 1000,
            slot: "six",
            displayName: "Šest velika",
            sizeCategory: "large",
            suggestedPlayers: "6",
            tags: ["1v6"]
        )
    ]

    private let counts: [String: Int] = [
        "200x200/solo.json": 1,
        "600x600/mid.json": 2,
        "1000x1000/big.json": 6
    ]

    @Test("default toggles 1 through 8 are all on and keep every map")
    func defaultShowsAll() {
        #expect(GameMap.maxLordStarts == 8)
        #expect(MapParticipantCount.allCounts == [1, 2, 3, 4, 5, 6, 7, 8])
        #expect(MapParticipantFilter.showAll.isDefault)
        #expect(MapParticipantFilter.showAll.enabled == Set(1...8))

        let sections = MapCatalog.participantSections(
            from: maps,
            counts: counts,
            filter: .showAll
        )
        #expect(sections.map(\.title) == ["Solo", "Sukob"])
        #expect(sections[0].entries.map(\.displayName) == ["Solo mala"])
        #expect(Set(sections[1].entries.map(\.displayName)) == ["Duel srednja", "Šest velika"])
        #expect(MapParticipantFilter.showAll.caption == "Svi sudionici")
    }

    @Test("a map is shown only when its participant number is on")
    func togglesFilterGrid() {
        var filter = MapParticipantFilter.showAll
        filter.toggle(1)
        #expect(!filter.isOn(1))
        #expect(filter.isOn(2))

        let withoutSolo = MapCatalog.participantSections(from: maps, counts: counts, filter: filter)
        #expect(withoutSolo.map(\.title) == ["Sukob"])
        #expect(Set(withoutSolo[0].entries.map(\.displayName)) == ["Duel srednja", "Šest velika"])

        filter = MapParticipantFilter(enabled: [2])
        let onlyTwo = MapCatalog.participantSections(from: maps, counts: counts, filter: filter)
        #expect(onlyTwo.count == 1)
        #expect(onlyTwo[0].title == "Sukob")
        #expect(onlyTwo[0].entries.map(\.displayName) == ["Duel srednja"])
        #expect(filter.caption == "Sudionici: 2")
    }

    @Test("all numbers off leaves the grid empty")
    func allOffIsEmpty() {
        let sections = MapCatalog.participantSections(
            from: maps,
            counts: counts,
            filter: .showNone
        )
        #expect(sections.isEmpty)
        #expect(MapParticipantFilter.showNone.caption == "Nijedan broj sudionika")
    }

    @Test("catalog slot solo with suggestedPlayers 1-2 is one participant, not two")
    func suggestedPlayersRangeIsNotParticipantCount() {
        let solo = maps[0]
        #expect(solo.suggestedPlayers == "1-2")
        #expect(solo.conflictSuggestedPlayerCount == 2)
        #expect(MapParticipantCount.fromCatalogSlot(solo.slot) == 1)
        #expect(MapParticipantCount.resolved(lordStartCount: nil, catalogSlot: solo.slot) == 1)
        #expect(MapParticipantCount.resolved(lordStartCount: 1, catalogSlot: solo.slot) == 1)

        let onlyTwo = MapCatalog.participantSections(
            from: [solo],
            counts: [:],
            filter: MapParticipantFilter(enabled: [2])
        )
        #expect(onlyTwo.isEmpty)

        let onlyOne = MapCatalog.participantSections(
            from: [solo],
            counts: [:],
            filter: MapParticipantFilter(enabled: [1])
        )
        #expect(onlyOne[0].entries.map(\.displayName) == ["Solo mala"])
    }

    @Test("lord start count wins over catalog slot")
    func lordStartsBeatSlot() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("feudalism-participant-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }

        let eightStarts = """
        {"rows":200,"cols":200,"lordStarts":{"1":{},"2":{},"3":{},"4":{},"5":{},"6":{},"7":{},"8":{}}}
        """
        try eightStarts.write(to: url, atomically: true, encoding: .utf8)
        let eight = MapParticipantCount.lordStartCount(fileURL: url)
        #expect(eight == 8)
        #expect(MapParticipantCount.resolved(lordStartCount: eight, catalogSlot: "six") == 8)
        #expect(MapParticipantCount.fromCatalogSlot("six") == 6)

        let noStarts = """
        {"rows":200,"cols":200}
        """
        try noStarts.write(to: url, atomically: true, encoding: .utf8)
        #expect(MapParticipantCount.lordStartCount(fileURL: url) == nil)
        #expect(MapParticipantCount.resolved(lordStartCount: nil, catalogSlot: "dual") == 2)

        let emptyStarts = """
        {"rows":200,"cols":200,"lordStarts":{}}
        """
        try emptyStarts.write(to: url, atomically: true, encoding: .utf8)
        #expect(MapParticipantCount.lordStartCount(fileURL: url) == nil)
        #expect(MapParticipantCount.resolved(lordStartCount: nil, catalogSlot: "solo") == 1)
    }
}
