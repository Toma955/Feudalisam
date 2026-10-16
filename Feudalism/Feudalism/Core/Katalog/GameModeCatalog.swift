//
//  GameModeCatalog.swift
//  Feudalism
//
//  Katalog Načini igre: solo građenje, infinity, rat, ekonomija, diplomacija.
//  Vizualno za igrača, brojčano / kodovi za AI lordove.
//

import Foundation

enum GameModeKind: String, CaseIterable, Identifiable, Codable {
    case soloBuild
    case infinity
    case war
    case economic
    case diplomatic

    var id: String { rawValue }

    /// Redoslijed u katalogu.
    var order: Int {
        switch self {
        case .soloBuild: return 1
        case .infinity: return 2
        case .war: return 3
        case .economic: return 4
        case .diplomatic: return 5
        }
    }

    var title: String {
        switch self {
        case .soloBuild: return "Solo građenje"
        case .infinity: return "Infinity"
        case .war: return "Ratni dio"
        case .economic: return "Ekonomski dio"
        case .diplomatic: return "Diplomatski dio"
        }
    }

    var detail: String {
        switch self {
        case .soloBuild:
            return "Sam gradiš: bez neprijatelja, bez napada, bez kampanje. Slobodna gradnja i gospodarstvo."
        case .infinity:
            return "Opet solo gradiš, ali neprijatelji dolaze u valovima i s vremenom se povećavaju. Cilj je izdržati što dulje."
        case .war:
            return "Ratna kampanja: uništi neprijateljske kraljeve / dvorce. Odnosi su neprijateljski; vojska i obrana odlučuju."
        case .economic:
            return "Ekonomska kampanja: skupi i uplati dogovorenu riznicu. Odnosi se mogu mijenjati; trgovina i proizvodnja su ključ."
        case .diplomatic:
            return "Diplomatski dio: savezi, mir i pregovori. Cilj je urediti odnose i pobijediti bez (ili uz ograničen) rat."
        }
    }

    /// 1 = ima neprijatelje koji dolaze / postoje.
    var hasEnemies: Int {
        switch self {
        case .soloBuild: return 0
        case .infinity, .war, .economic, .diplomatic: return 1
        }
    }

    /// 1 = valovi rastu (infinity).
    var escalatingWaves: Int {
        self == .infinity ? 1 : 0
    }

    /// 0 = solo, 1 = rat, 2 = ekonomija, 3 = diplomacija, 4 = infinity
    var code: Int {
        switch self {
        case .soloBuild: return 0
        case .war: return 1
        case .economic: return 2
        case .diplomatic: return 3
        case .infinity: return 4
        }
    }

    /// Tag u katalogu mapa.
    var catalogTag: String { rawValue }

    /// 1 start (jedan dvorac) → solo građenje / infinity; 2+ → rat / ekonomija / diplomacija.
    static func allowed(forLordStartCount count: Int) -> [GameModeKind] {
        if count <= 1 { return [.soloBuild, .infinity] }
        return [.war, .economic, .diplomatic]
    }

    /// Zadani način za broj startova / dvoraca na mapi.
    static func preferred(forLordStartCount count: Int) -> GameModeKind {
        count <= 1 ? .soloBuild : .war
    }

    static func summary(forLordStartCount count: Int) -> String {
        if count <= 1 {
            return "1 dvorac → Solo građenje ili Infinity"
        }
        return "\(count) dvorca → Rat / Ekonomija / Diplomacija"
    }
}

struct GameModeCatalogEntry: Identifiable, Equatable {
    let id: String
    let order: Int
    let title: String
    let detail: String
    let hasEnemies: Int
    let escalatingWaves: Int
    let code: Int

    var numbers: GameModeCatalogNumbers {
        GameModeCatalogNumbers(
            id: id,
            order: order,
            title: title,
            detail: detail,
            hasEnemies: hasEnemies,
            escalatingWaves: escalatingWaves,
            code: code
        )
    }
}

struct GameModeCatalogNumbers: Codable, Equatable, Identifiable {
    let id: String
    let order: Int
    let title: String
    let detail: String
    let hasEnemies: Int
    let escalatingWaves: Int
    let code: Int
}

enum GameModeCatalog {
    static func allEntries() -> [GameModeCatalogEntry] {
        GameModeKind.allCases
            .sorted { $0.order < $1.order }
            .map {
                GameModeCatalogEntry(
                    id: $0.id,
                    order: $0.order,
                    title: $0.title,
                    detail: $0.detail,
                    hasEnemies: $0.hasEnemies,
                    escalatingWaves: $0.escalatingWaves,
                    code: $0.code
                )
            }
    }

    static func allNumbers() -> [GameModeCatalogNumbers] {
        allEntries().map(\.numbers)
    }
}
