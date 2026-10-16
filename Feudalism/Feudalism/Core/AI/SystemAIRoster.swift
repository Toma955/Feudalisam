//
//  SystemAIRoster.swift
//  Feudalism
//
//  Pomoćni AI modeli (za sada prazni): generator mapa i model razmišljanja
//  (hrvatski jezik — tekstualizacija kako AI razmišlja).
//

import Foundation

enum SystemAIRoster {
    static let mapGeneratorNotebookId = "notebook.system.map_generator"
    static let thinkingNotebookId = "notebook.system.thinking"

    static let mapGeneratorLevelId = "level.system.map_generator"
    static let thinkingLevelId = "level.system.thinking"

    static let mapGeneratorId = "system.map_generator"
    static let thinkingId = "system.thinking"

    static var allProfileIds: [String] {
        [mapGeneratorId, thinkingId]
    }

    static var allLevelIds: Set<String> {
        [mapGeneratorLevelId, thinkingLevelId]
    }

    static var allNotebookIds: Set<String> {
        [mapGeneratorNotebookId, thinkingNotebookId]
    }

    /// Svi leveli s praznom matricom (Akademija + sistemski).
    static var emptyMatrixLevelIds: Set<String> {
        AcademyAIRoster.allLevelIds.union(allLevelIds)
    }

    static func makeNotebooks() -> [AILordNotebook] {
        [
            AcademyAIRoster.emptyNotebook(id: mapGeneratorNotebookId),
            AcademyAIRoster.emptyNotebook(id: thinkingNotebookId)
        ]
    }

    static func makeLevels() -> [AILordLevel] {
        [
            .empty(id: mapGeneratorLevelId),
            .empty(id: thinkingLevelId)
        ]
    }

    static func makeProfiles() -> [AILordProfile] {
        [
            AILordProfile(
                id: mapGeneratorId,
                name: "Map generator",
                description: "Sustav: generiranje mapa. Za sada prazna bilježnica i level.",
                iconName: "map.fill",
                colorHex: "16A085",
                fightingStyle: .balanced,
                strategyFocus: .expansion,
                experienceLevel: 0,
                modelVersion: 0,
                notebookId: mapGeneratorNotebookId,
                levelId: mapGeneratorLevelId
            ),
            AILordProfile(
                id: thinkingId,
                name: "Razmišljanje",
                description: "Sustav: hrvatski jezik — tekstualizacija kako AI razmišlja. Za sada prazna bilježnica i level.",
                iconName: "text.bubble.fill",
                colorHex: "F39C12",
                fightingStyle: .balanced,
                strategyFocus: .survival,
                experienceLevel: 0,
                modelVersion: 0,
                notebookId: thinkingNotebookId,
                levelId: thinkingLevelId
            )
        ]
    }
}
