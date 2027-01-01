//
//  TerrainCatalog.swift
//  Feudalism
//
//  Katalog Teren: površina, voda (rijeka/more/jezero/močvara), dubina,
//  prohodnost i brzina (cesta brža), lanac podloga → građevina.
//  Vizualno za igrača, brojčano za AI lordove.
//

import CoreGraphics
import Foundation

/// Overlay i zajednički brojevi kretanja / vode (isti zakon u map editoru i igri).
enum TerrainRules {
    /// Cesta na prohodnoj ćeliji ubrzava hod.
    static let roadSpeedFactor = 1.5
    /// Padina sama ≈ cestovna brzina.
    static let slopeSpeedFactor = 1.5
    /// Cesta + padina.
    static let roadAndSlopeSpeedFactor = 2.0
    /// Ako bi močvara bila prohodna — sporije od običnog tla (katalog / budući zakon).
    static let swampIfPassableSpeedFactor = 0.35
    static let seaDepthMin = UndergroundTerrain.seaDepthMin
    static let seaDepthMax = UndergroundTerrain.seaDepthMax
    static let seaDepthDefault = UndergroundTerrain.defaultSeaDepth
    static let minPadCoverage = BuildRules.minPadCoverage
}

enum TerrainWaterKind: String, Codable, CaseIterable {
    case none
    case river
    case sea
    case lake
    case swamp

    var displayName: String {
        switch self {
        case .none: return "—"
        case .river: return "Rijeka"
        case .sea: return "More"
        case .lake: return "Jezero"
        case .swamp: return "Močvara"
        }
    }
}

struct TerrainCatalogEntry: Identifiable, Equatable {
    let id: String
    let name: String
    /// kopno / voda / overlay
    let group: String
    let waterKind: TerrainWaterKind
    /// npr. "5 m (1…10)" ili "—"
    let depthText: String
    let passable: Bool
    let speedFactor: Double
    let speedLabel: String
    /// Podloga → građevina / lanac.
    let buildChain: String
    let note: String

    var passableText: String { passable ? "da" : "ne" }
    var speedNumberText: String { String(format: "%.2f", speedFactor) }

    var numbers: TerrainCatalogNumbers {
        TerrainCatalogNumbers(
            id: id,
            name: name,
            group: group,
            waterKind: waterKind.rawValue,
            depthMin: depthMinValue,
            depthMax: depthMaxValue,
            depthDefault: depthDefaultValue,
            passable: passable ? 1 : 0,
            speedFactor: speedFactor,
            buildChain: buildChain
        )
    }

    private var depthMinValue: Double {
        waterKind == .sea ? Double(TerrainRules.seaDepthMin) : 0
    }
    private var depthMaxValue: Double {
        waterKind == .sea ? Double(TerrainRules.seaDepthMax) : 0
    }
    private var depthDefaultValue: Double {
        waterKind == .sea ? Double(TerrainRules.seaDepthDefault) : 0
    }
}

struct TerrainCatalogNumbers: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let group: String
    let waterKind: String
    let depthMin: Double
    let depthMax: Double
    let depthDefault: Double
    /// 1 = prohodno, 0 = ne.
    let passable: Int
    let speedFactor: Double
    let buildChain: String
}

enum TerrainCatalog {
    static let tableColumns: [(id: String, title: String, width: CGFloat)] = [
        ("name", "Površina", 130),
        ("group", "Skupina", 64),
        ("water", "Voda", 72),
        ("depth", "Dubina", 88),
        ("pass", "Prohodno", 72),
        ("speed", "Brzina", 100),
        ("chain", "Lanac / podloga", 200),
        ("note", "Napomena", 180)
    ]

    static func allEntries() -> [TerrainCatalogEntry] {
        let padPct = Int(TerrainRules.minPadCoverage * 100)
        let farmChain = "trava/plodna → usjevi i tor; tlo/pijesak → štala stoke 5×4 (≥\(padPct) %)"
        let stoneChain = "kamena ruda → \(Stone.gameObject.name) (≥\(padPct) %)"
        let ironChain = "željezna ruda → \(Iron.gameObject.name) (≥\(padPct) %)"

        let rows: [TerrainCatalogEntry] = [
            entry(
                id: "terrain:tlo",
                name: PovrsinaType.tlo.displayName,
                group: "kopno",
                water: .none,
                depth: "—",
                surface: .tlo,
                chain: "tlo → štala stoke / ostale građevine",
                note: "Obično smeđe tlo"
            ),
            entry(
                id: "terrain:trava",
                name: PovrsinaType.trava.displayName,
                group: "kopno",
                water: .none,
                depth: "—",
                surface: .trava,
                chain: farmChain,
                note: "Zelena trava za usjeve i tor"
            ),
            entry(
                id: "terrain:plodna",
                name: PovrsinaType.plodna.displayName,
                group: "kopno",
                water: .none,
                depth: "—",
                surface: .plodna,
                chain: farmChain,
                note: "Zelena / plodna zemlja za farme"
            ),
            entry(
                id: "terrain:pustinja",
                name: "Pijesak",
                group: "kopno",
                water: .none,
                depth: "—",
                surface: .pustinja,
                chain: "pijesak → štala stoke",
                note: "Četkica Pijesak → površina pustinja"
            ),
            entry(
                id: "terrain:obala",
                name: PovrsinaType.obala.displayName,
                group: "kopno",
                water: .none,
                depth: "—",
                surface: .obala,
                chain: "—",
                note: "Prsten uz more"
            ),
            entry(
                id: "terrain:kamen",
                name: PovrsinaType.kamen.displayName,
                group: "kopno",
                water: .none,
                depth: "—",
                surface: .kamen,
                chain: stoneChain,
                note: "Kamena površina / naslaga za kamenolom"
            ),
            entry(
                id: "terrain:zeljezo",
                name: PovrsinaType.zeljezo.displayName,
                group: "kopno",
                water: .none,
                depth: "—",
                surface: .zeljezo,
                chain: ironChain,
                note: "Željezna ruda → rudnik željeza"
            ),
            entry(
                id: "terrain:rijeka",
                name: "Rijeka",
                group: "voda",
                water: .river,
                depth: "podzemlje \(Int(UndergroundTerrain.filledHeight)) m",
                surface: .voda,
                chain: waterBuildChain(),
                note: "Četkica Rijeka → površina voda"
            ),
            entry(
                id: "terrain:jezero",
                name: "Jezero",
                group: "voda",
                water: .lake,
                depth: "podzemlje \(Int(UndergroundTerrain.filledHeight)) m",
                surface: .voda,
                chain: waterBuildChain(),
                note: "Četkica Jezero → površina voda"
            ),
            entry(
                id: "terrain:more",
                name: PovrsinaType.more.displayName,
                group: "voda",
                water: .sea,
                depth: "\(Int(TerrainRules.seaDepthDefault)) m (\(Int(TerrainRules.seaDepthMin))…\(Int(TerrainRules.seaDepthMax)))",
                surface: .more,
                chain: "ne gradi se",
                note: "Dubina četkicom Dubina"
            ),
            entry(
                id: "terrain:mocvara",
                name: PovrsinaType.mocvara.displayName,
                group: "voda",
                water: .swamp,
                depth: "—",
                surface: .mocvara,
                chain: "ne gradi se",
                note: "Prolazna, sporije ×\(String(format: "%.2f", TerrainRules.swampIfPassableSpeedFactor)); mutnozelena duckweed"
            ),
            TerrainCatalogEntry(
                id: "terrain:road",
                name: "Cesta",
                group: "overlay",
                waterKind: .none,
                depthText: "—",
                passable: true,
                speedFactor: TerrainRules.roadSpeedFactor,
                speedLabel: "brže",
                buildChain: "\(Road.gameObject.name) na prohodnoj ćeliji",
                note: "Nije površina — objekt infrastrukture; ×\(String(format: "%.2f", TerrainRules.roadSpeedFactor))"
            ),
            TerrainCatalogEntry(
                id: "terrain:pad:stone",
                name: "Kamena ruda (naslaga)",
                group: "naslaga",
                waterKind: .none,
                depthText: "—",
                passable: true,
                speedFactor: PovrsinaType.tlo.defaultMovementIndex,
                speedLabel: "po podlozi",
                buildChain: stoneChain,
                note: "Četkica Kamena ruda → deposit stone"
            ),
            TerrainCatalogEntry(
                id: "terrain:pad:iron",
                name: "Željezna ruda (naslaga)",
                group: "naslaga",
                waterKind: .none,
                depthText: "—",
                passable: true,
                speedFactor: PovrsinaType.zeljezo.defaultMovementIndex,
                speedLabel: speedLabel(for: PovrsinaType.zeljezo.defaultMovementIndex),
                buildChain: ironChain,
                note: "Četkica Željezna ruda → surface + deposit iron"
            )
        ]
        return rows
    }

    static func allNumbers() -> [TerrainCatalogNumbers] {
        allEntries().map(\.numbers)
    }

    // MARK: - Helpers

    private static func entry(
        id: String,
        name: String,
        group: String,
        water: TerrainWaterKind,
        depth: String,
        surface: PovrsinaType,
        chain: String,
        note: String
    ) -> TerrainCatalogEntry {
        let speed = surface.defaultMovementIndex
        return TerrainCatalogEntry(
            id: id,
            name: name,
            group: group,
            waterKind: water,
            depthText: depth,
            passable: speed > 0 && !surface.blocksWalking,
            speedFactor: speed,
            speedLabel: speedLabel(for: speed),
            buildChain: chain,
            note: note
        )
    }

    private static func speedLabel(for factor: Double) -> String {
        if factor <= 0 { return "neprohodno" }
        if factor >= 1.4 { return "brže" }
        if abs(factor - 1) < 0.01 { return "normalno" }
        if factor < 1 { return "sporije" }
        return "normalno"
    }

    private static func waterBuildChain() -> String {
        let names = BuildRules.waterObjectIds.compactMap { ObjectCatalog.shared.object(id: $0)?.name }
        if names.isEmpty { return "samo vodeni objekti" }
        return "samo: " + names.sorted().joined(separator: ", ")
    }
}
