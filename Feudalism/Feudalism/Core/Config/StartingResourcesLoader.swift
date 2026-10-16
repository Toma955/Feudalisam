//
//  StartingResourcesLoader.swift
//  Feudalism
//
//  Odvojen mehanizam: čita koliko resursa tko dobiva pri kreiranju igre iz datoteke (starting_resources.json).
//  Solo ima fiksni basic paket; panel Resursi može ga samo za tu partiju povećati ili smanjiti.
//

import Foundation

/// Jedan set početnih resursa za profil (npr. solo).
struct StartingResources: Equatable {
    var gold: Int
    var wood: Int
    var iron: Int
    var stone: Int
    var food: Int
    var hop: Int
    var hay: Int
    var apple: Int

    static let zero = StartingResources(gold: 0, wood: 0, iron: 0, stone: 0, food: 0, hop: 0, hay: 0, apple: 0)

    /// Solo: uvijek na svakoj mapi, dok igrač u Resursima ne promijeni za tu partiju.
    static let soloBasic = StartingResources(
        gold: 100,
        wood: 100,
        iron: 0,
        stone: 50,
        food: 0,
        hop: 0,
        hay: 0,
        apple: 100
    )

    /// Solo: bogatiji paket.
    static let soloRich = StartingResources(
        gold: 500,
        wood: 400,
        iron: 200,
        stone: 300,
        food: 150,
        hop: 80,
        hay: 80,
        apple: 250
    )
}

/// Učitava starting_resources.json iz bundlea. Profili: "solo", kasnije npr. "realm_1", "default".
enum StartingResourcesLoader {
    private static let fileName = "starting_resources"
    private static let subdirs = ["Config", "Core/Config", "Feudalism/Core/Config"]

    private struct FileShape: Decodable {
        var solo: ResourceEntry?
        struct ResourceEntry: Decodable {
            var gold: Int?
            var wood: Int?
            var iron: Int?
            var stone: Int?
            var food: Int?
            var hop: Int?
            var hay: Int?
            var apple: Int?
        }
    }

    /// Vrati početne resurse za dani profil. Solo: basic paket (JSON može nadjačati, inače `soloBasic`).
    static func startingResources(for profile: String = "solo") -> StartingResources {
        switch profile {
        case "solo":
            guard let data = loadData(),
                  let file = try? JSONDecoder().decode(FileShape.self, from: data),
                  let s = file.solo else {
                return .soloBasic
            }
            return StartingResources(
                gold: max(0, s.gold ?? StartingResources.soloBasic.gold),
                wood: max(0, s.wood ?? StartingResources.soloBasic.wood),
                iron: max(0, s.iron ?? StartingResources.soloBasic.iron),
                stone: max(0, s.stone ?? StartingResources.soloBasic.stone),
                food: max(0, s.food ?? StartingResources.soloBasic.food),
                hop: max(0, s.hop ?? StartingResources.soloBasic.hop),
                hay: max(0, s.hay ?? StartingResources.soloBasic.hay),
                apple: max(0, s.apple ?? StartingResources.soloBasic.apple)
            )
        default:
            return .zero
        }
    }

    private static func loadData() -> Data? {
        let bundle = Bundle.main
        for sub in subdirs {
            if let url = bundle.url(forResource: fileName, withExtension: "json", subdirectory: sub),
               let data = try? Data(contentsOf: url) {
                return data
            }
        }
        if let url = bundle.url(forResource: fileName, withExtension: "json"), let data = try? Data(contentsOf: url) {
            return data
        }
        return nil
    }
}
