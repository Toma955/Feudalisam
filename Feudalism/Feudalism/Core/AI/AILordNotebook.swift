//
//  AILordNotebook.swift
//  Feudalism
//
//  Zajednička bilježnica i leveli AI lordova.
//  Bilježnica sadrži opća pravila igre (AILordRulebook); stranice za učenje su još prazne.
//  Svaki lord ima Temelj 1.0, Osnovni vojni 1.0 i Ratovanje koje trening diže od 0.
//

import Foundation

/// Jedna bilježnica. Svi zadani lordovi pokazuju na `sharedId`.
/// Stranice i dimenzije dolaze kasnije — za sada je popis prazan.
struct AILordNotebook: Codable, Equatable, Identifiable {
    static let sharedId = "notebook.shared"

    let id: String
    var pages: [AILordNotebookPage]
    /// Kuća dodaje toliko ljudi. Zapis je u bilježnici; igra čita ovu varijablu.
    var peoplePerHouse: Int

    var isEmpty: Bool { pages.isEmpty }

    /// Opća pravila igre; ne spremaju se nego se uvijek slažu iz kataloga.
    var rules: AILordRulebook { .current }

    /// Rječnik tokena (pojmovi i potezi), zajednički za sve lordove.
    var vocabulary: AILordVocabulary { .current }

    static var emptyShared: AILordNotebook {
        AILordNotebook(id: sharedId, pages: [], peoplePerHouse: GameState.peoplePerHouse)
    }

    init(id: String, pages: [AILordNotebookPage], peoplePerHouse: Int) {
        self.id = id
        self.pages = pages
        self.peoplePerHouse = peoplePerHouse
    }

    private enum CodingKeys: String, CodingKey { case id, pages, peoplePerHouse }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        pages = try c.decodeIfPresent([AILordNotebookPage].self, forKey: .pages) ?? []
        peoplePerHouse = try c.decodeIfPresent(Int.self, forKey: .peoplePerHouse) ?? GameState.peoplePerHouse
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(pages, forKey: .pages)
        try c.encode(peoplePerHouse, forKey: .peoplePerHouse)
    }
}

/// Jedna stranica bilježnice: što je lord primijetio u partiji i što je kod sebe popravio.
struct AILordNotebookPage: Codable, Equatable, Identifiable {
    let id: String
    var title: String
    var note: String
    var matchId: String

    init(id: String = UUID().uuidString, title: String, note: String, matchId: String) {
        self.id = id
        self.title = title
        self.note = note
        self.matchId = matchId
    }

    private enum CodingKeys: String, CodingKey { case id, title, note, matchId }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        matchId = try c.decodeIfPresent(String.self, forKey: .matchId) ?? ""
    }
}

/// Tri levela jednog lorda. Matrice parametara su u AILordWeights (datoteka po levelu).
/// Lordovi dijele zapis kad imaju isti `id`.
/// `value` prati ratovanje radi starijeg prikaza (radar).
struct AILordLevel: Codable, Equatable, Identifiable {
    static let starterFoundation = 1.0
    static let starterBasicMilitary = 1.0
    static let starterWarfare = 0.0
    static let displayCap = 10.0

    let id: String
    /// Stari jedan broj. Nakon migracije jednak je `warfare`.
    var value: Double
    /// Temelj. Trening i ratovanje ga ne mijenjaju.
    var foundation: Double
    /// Osnovni vojni pod. Trening ga ne treba ponovno graditi.
    var basicMilitary: Double
    /// Ratovanje. Kreće od 0; Učenje diže samo ovaj broj.
    var warfare: Double

    static func starter(id: String) -> AILordLevel {
        AILordLevel(
            id: id,
            value: starterWarfare,
            foundation: starterFoundation,
            basicMilitary: starterBasicMilitary,
            warfare: starterWarfare
        )
    }

    static func empty(id: String) -> AILordLevel {
        starter(id: id)
    }

    /// Stari save: temelj i osnovni vojni, ratovanje 0 ili stari `value` kao raniji trening.
    mutating func migrateAndEnsureFloors() {
        if foundation < Self.starterFoundation {
            foundation = Self.starterFoundation
        }
        if basicMilitary < Self.starterBasicMilitary {
            basicMilitary = Self.starterBasicMilitary
        }
        if warfare < 0 {
            warfare = 0
        }
        value = warfare
    }

    mutating func raiseWarfare(by amount: Double) {
        guard amount > 0 else { return }
        warfare = min(100, warfare + amount)
        value = warfare
    }

    mutating func resetWarfareKeepingFloors() {
        warfare = Self.starterWarfare
        value = warfare
        migrateAndEnsureFloors()
    }

    private enum CodingKeys: String, CodingKey {
        case id, value, foundation, basicMilitary, warfare
    }

    init(id: String, value: Double, foundation: Double, basicMilitary: Double, warfare: Double) {
        self.id = id
        self.value = value
        self.foundation = foundation
        self.basicMilitary = basicMilitary
        self.warfare = warfare
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        let legacy = try c.decodeIfPresent(Double.self, forKey: .value) ?? 0
        foundation = try c.decodeIfPresent(Double.self, forKey: .foundation) ?? Self.starterFoundation
        basicMilitary = try c.decodeIfPresent(Double.self, forKey: .basicMilitary) ?? Self.starterBasicMilitary
        if let savedWarfare = try c.decodeIfPresent(Double.self, forKey: .warfare) {
            warfare = savedWarfare
        } else {
            // Stari jedan level: ako je bio trening, to je ratovanje.
            warfare = max(0, legacy)
        }
        value = warfare
        migrateAndEnsureFloors()
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(warfare, forKey: .value)
        try c.encode(foundation, forKey: .foundation)
        try c.encode(basicMilitary, forKey: .basicMilitary)
        try c.encode(warfare, forKey: .warfare)
    }
}

/// Ratne odluke iz rječnika: vojska, pomak, napad, stav i slično.
enum AILordWarfareActions {
    static func isWarfareAction(_ id: String) -> Bool {
        if id.hasPrefix("action:select_group:") { return true }
        if id.hasPrefix("action:tower_weapon:") { return true }
        switch id {
        case "action:mark_army",
             "action:send_army",
             "action:stance:sword",
             "action:stance:shield",
             "action:ranged_attack",
             "action:clear_mark",
             "action:king_wander_on",
             "action:king_wander_off":
            return true
        default:
            return false
        }
    }

    /// Broj ratnih odluka u snimkama. Gradnja iz okvira se ne broji.
    static func decisionCount(in records: [MatchHistoryRecord]) -> Int {
        var n = 0
        for record in records {
            for decision in record.decisions ?? [] {
                guard let actionId = AIMatchPolicyTraining.resolvedActionId(decision) else { continue }
                if isWarfareAction(actionId) { n += 1 }
            }
        }
        return n
    }

    /// Lekcije koje smiju ući u Učenje. Gradnja, porez, čekanje i obuka nisu ratovanje.
    static func isWarfareLesson(_ lesson: AIMatchLesson) -> Bool {
        if isWarfareAction(lesson.id) { return true }
        switch lesson.id {
        case "no-weapons", "no-walls", "no-army":
            return true
        default:
            return false
        }
    }

    static func warfareLessons(in lessons: [AIMatchLesson]) -> [AIMatchLesson] {
        lessons.filter(isWarfareLesson)
    }
}

/// Osnovna postava: 16 lordova, jedna prazna bilježnica, 16 starter levela.
enum AILordRoster {
    static let count = 16

    struct Seed {
        let id: String
        let levelId: String
        let name: String
        let description: String
        let iconName: String
        let colorHex: String
        let fightingStyle: AIFightingStyle
        let strategyFocus: AIStrategyFocus
    }

    static let seeds: [Seed] = [
        Seed(id: "lord.vuk", levelId: "level.vuk", name: "Vuk", description: "Brzi napadi, malo obrane.", iconName: "flame.fill", colorHex: "E74C3C", fightingStyle: .aggressive, strategyFocus: .conquest),
        Seed(id: "lord.kamen", levelId: "level.kamen", name: "Kamen", description: "Utvrde i strpljenje.", iconName: "shield.fill", colorHex: "7F8C8D", fightingStyle: .defensive, strategyFocus: .survival),
        Seed(id: "lord.trgovac", levelId: "level.trgovac", name: "Trgovac", description: "Zlato i gradnja.", iconName: "dollarsign.circle.fill", colorHex: "F1C40F", fightingStyle: .economic, strategyFocus: .trade),
        Seed(id: "lord.ravnoteza", levelId: "level.ravnoteza", name: "Ravnoteža", description: "Sve po malo.", iconName: "scale.3d", colorHex: "3498DB", fightingStyle: .balanced, strategyFocus: .expansion),
        Seed(id: "lord.pljackas", levelId: "level.pljackas", name: "Pljačkaš", description: "Napad, uzmi, bježi.", iconName: "theatermasks.fill", colorHex: "D35400", fightingStyle: .raider, strategyFocus: .military),
        Seed(id: "lord.pleme", levelId: "level.pleme", name: "Pleme", description: "Savezi i pregovori.", iconName: "person.3.fill", colorHex: "27AE60", fightingStyle: .diplomat, strategyFocus: .trade),
        Seed(id: "lord.grom", levelId: "level.grom", name: "Grom", description: "Šok i strah.", iconName: "bolt.fill", colorHex: "F39C12", fightingStyle: .aggressive, strategyFocus: .military),
        Seed(id: "lord.pcela", levelId: "level.pcela", name: "Pčela", description: "Rad i blagostanje.", iconName: "ant.fill", colorHex: "B7950B", fightingStyle: .economic, strategyFocus: .expansion),
        Seed(id: "lord.sjenka", levelId: "level.sjenka", name: "Sjenka", description: "Iznenađenje i povlačenje.", iconName: "moon.fill", colorHex: "8E44AD", fightingStyle: .raider, strategyFocus: .survival),
        Seed(id: "lord.most", levelId: "level.most", name: "Most", description: "Savezi prije svega.", iconName: "link", colorHex: "1ABC9C", fightingStyle: .diplomat, strategyFocus: .trade),
        Seed(id: "lord.sokol", levelId: "level.sokol", name: "Sokol", description: "Visoko i brzo.", iconName: "bird.fill", colorHex: "5DADE2", fightingStyle: .aggressive, strategyFocus: .conquest),
        Seed(id: "lord.kula", levelId: "level.kula", name: "Kula", description: "Stoji i čeka.", iconName: "building.columns.fill", colorHex: "1A5276", fightingStyle: .defensive, strategyFocus: .survival),
        Seed(id: "lord.kovac", levelId: "level.kovac", name: "Kovač", description: "Željezo i oružje.", iconName: "hammer.fill", colorHex: "922B21", fightingStyle: .economic, strategyFocus: .military),
        Seed(id: "lord.lisica", levelId: "level.lisica", name: "Lisica", description: "Varka i kratki udar.", iconName: "hare.fill", colorHex: "E67E22", fightingStyle: .raider, strategyFocus: .military),
        Seed(id: "lord.opat", levelId: "level.opat", name: "Opat", description: "Mir i utjecaj.", iconName: "cross.fill", colorHex: "6C3483", fightingStyle: .diplomat, strategyFocus: .trade),
        Seed(id: "lord.medvjed", levelId: "level.medvjed", name: "Medvjed", description: "Snaga i zima.", iconName: "pawprint.fill", colorHex: "6E2C00", fightingStyle: .balanced, strategyFocus: .survival)
    ]

    static func makeNotebook() -> AILordNotebook {
        .emptyShared
    }

    static func makeLevels() -> [AILordLevel] {
        seeds.map { AILordLevel.starter(id: $0.levelId) }
    }

    static func makeProfiles() -> [AILordProfile] {
        seeds.map { seed in
            AILordProfile(
                id: seed.id,
                name: seed.name,
                description: seed.description,
                iconName: seed.iconName,
                colorHex: seed.colorHex,
                fightingStyle: seed.fightingStyle,
                strategyFocus: seed.strategyFocus,
                experienceLevel: 0,
                notebookId: AILordNotebook.sharedId,
                levelId: seed.levelId
            )
        }
    }
}
