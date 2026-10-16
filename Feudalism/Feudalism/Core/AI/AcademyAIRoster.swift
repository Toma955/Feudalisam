//
//  AcademyAIRoster.swift
//  Feudalism
//
//  AI modeli za Akademiju: prazna matrica + prazna bilježnica.
//  Vojskovođe (napad / obrana) dijele bilježnicu i zajednički level;
//  Diplomat, Logističar i Špijun imaju svaki svoju bilježnicu i level.
//

import Foundation

enum AcademyAIRoster {
    static let commanderNotebookId = "notebook.academy.commander"
    static let diplomatNotebookId = "notebook.academy.diplomat"
    static let logisticianNotebookId = "notebook.academy.logistician"
    static let spyNotebookId = "notebook.academy.spy"

    /// Zajednički level vojskovođa (ista matrica).
    static let commanderSharedLevelId = "level.academy.commander"
    static let diplomatLevelId = "level.academy.diplomat"
    static let logisticianLevelId = "level.academy.logistician"
    static let spyLevelId = "level.academy.spy"

    static let attackCommanderId = "academy.attack_commander"
    static let defenseCommanderId = "academy.defense_commander"
    static let diplomatId = "academy.diplomat"
    static let logisticianId = "academy.logistician"
    static let spyId = "academy.spy"

    static var allProfileIds: [String] {
        [attackCommanderId, defenseCommanderId, diplomatId, logisticianId, spyId]
    }

    static var allLevelIds: Set<String> {
        [commanderSharedLevelId, diplomatLevelId, logisticianLevelId, spyLevelId]
    }

    static var allNotebookIds: Set<String> {
        [commanderNotebookId, diplomatNotebookId, logisticianNotebookId, spyNotebookId]
    }

    static func emptyNotebook(id: String) -> AILordNotebook {
        AILordNotebook(id: id, pages: [], peoplePerHouse: GameState.peoplePerHouse)
    }

    static func makeNotebooks() -> [AILordNotebook] {
        [
            emptyNotebook(id: commanderNotebookId),
            emptyNotebook(id: diplomatNotebookId),
            emptyNotebook(id: logisticianNotebookId),
            emptyNotebook(id: spyNotebookId)
        ]
    }

    static func makeLevels() -> [AILordLevel] {
        [
            .empty(id: commanderSharedLevelId),
            .empty(id: diplomatLevelId),
            .empty(id: logisticianLevelId),
            .empty(id: spyLevelId)
        ]
    }

    static func makeProfiles() -> [AILordProfile] {
        [
            AILordProfile(
                id: attackCommanderId,
                name: "Vojskovođa (napad)",
                description: "Akademija: napad. Dijeli bilježnicu i level s vojskovođom obrane.",
                iconName: "flag.fill",
                colorHex: "C0392B",
                fightingStyle: .aggressive,
                strategyFocus: .military,
                experienceLevel: 0,
                modelVersion: 0,
                notebookId: commanderNotebookId,
                levelId: commanderSharedLevelId
            ),
            AILordProfile(
                id: defenseCommanderId,
                name: "Vojskovođa (obrana)",
                description: "Akademija: obrana. Dijeli bilježnicu i level s vojskovođom napada.",
                iconName: "shield.lefthalf.filled",
                colorHex: "2980B9",
                fightingStyle: .defensive,
                strategyFocus: .survival,
                experienceLevel: 0,
                modelVersion: 0,
                notebookId: commanderNotebookId,
                levelId: commanderSharedLevelId
            ),
            AILordProfile(
                id: diplomatId,
                name: "Diplomat",
                description: "Akademija: pregovori i odnosi. Vlastita bilježnica i level.",
                iconName: "envelope.fill",
                colorHex: "8E44AD",
                fightingStyle: .diplomat,
                strategyFocus: .trade,
                experienceLevel: 0,
                modelVersion: 0,
                notebookId: diplomatNotebookId,
                levelId: diplomatLevelId
            ),
            AILordProfile(
                id: logisticianId,
                name: "Logističar",
                description: "Akademija: opskrba i transport. Vlastita bilježnica i level.",
                iconName: "shippingbox.fill",
                colorHex: "27AE60",
                fightingStyle: .economic,
                strategyFocus: .expansion,
                experienceLevel: 0,
                modelVersion: 0,
                notebookId: logisticianNotebookId,
                levelId: logisticianLevelId
            ),
            AILordProfile(
                id: spyId,
                name: "Špijun",
                description: "Akademija: obavještajni rad. Vlastita bilježnica i level.",
                iconName: "eye.fill",
                colorHex: "2C3E50",
                fightingStyle: .raider,
                strategyFocus: .survival,
                experienceLevel: 0,
                modelVersion: 0,
                notebookId: spyNotebookId,
                levelId: spyLevelId
            )
        ]
    }

    static func profileId(for specialist: SpecialistType) -> String? {
        switch specialist {
        case .attackCommander: return attackCommanderId
        case .defenseCommander: return defenseCommanderId
        case .diplomat: return diplomatId
        case .logistician: return logisticianId
        case .spy: return spyId
        case .miner, .engineer: return nil
        }
    }
}
