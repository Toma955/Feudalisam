//
//  HappinessCatalog.swift
//  Feudalism
//
//  Katalog Sreća (nekad „Vrijeme”): dolazak/odlazak i što utječe na sreću po ciklusu.
//

import Foundation

struct HappinessCatalogEntry: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
    let valueText: String
}

struct HappinessCatalogNumbers: Codable, Equatable {
    let immigrationEveryTicks: Int
    let leaveBelow: Double
    let leaveEveryTicks: Int
    let start: Double
    let stepWithoutPantry: Double
    let stepEmptyPantry: Double
    let stepPerMeal: Double
    let targetOneFoodKind: Double
    let targetTwoFoodKinds: Double
    let targetManyFoodKinds: Double
    let taxPenaltyPerLevel: Double
    let maxTaxLevel: Int
    let decorBonusPerBuilding: Double
}

enum HappinessCatalog {
    static func numbers() -> HappinessCatalogNumbers {
        HappinessCatalogNumbers(
            immigrationEveryTicks: GameState.immigrationEveryTicks,
            leaveBelow: HappinessRules.leaveBelow,
            leaveEveryTicks: HappinessRules.leaveEveryTicks,
            start: HappinessRules.start,
            stepWithoutPantry: HappinessRules.stepWithoutPantry,
            stepEmptyPantry: HappinessRules.stepEmptyPantry,
            stepPerMeal: HappinessRules.stepPerMeal,
            targetOneFoodKind: HappinessRules.targetOneFoodKind,
            targetTwoFoodKinds: HappinessRules.targetTwoFoodKinds,
            targetManyFoodKinds: HappinessRules.targetManyFoodKinds,
            taxPenaltyPerLevel: HappinessRules.taxPenaltyPerLevel,
            maxTaxLevel: HappinessRules.maxTaxLevel,
            decorBonusPerBuilding: HappinessRules.decorBonusPerBuilding
        )
    }

    static func allEntries() -> [HappinessCatalogEntry] {
        let n = numbers()
        return [
            HappinessCatalogEntry(
                id: "happy:arrive",
                title: "Dolazak osobe",
                detail: "Svakih \(n.immigrationEveryTicks) s jedna osoba (zeleni krug), samo ako je sreća ≥ \(Int(n.leaveBelow)) % i ima mjesta. Inače nema dolaska.",
                valueText: "\(n.immigrationEveryTicks) s · ≥\(Int(n.leaveBelow)) %"
            ),
            HappinessCatalogEntry(
                id: "happy:leave",
                title: "Odlazak",
                detail: "Kad je sreća ispod \(Int(n.leaveBelow)) %, svakih \(n.leaveEveryTicks) s jedna osoba ode (crveni krug). Vojnici ostaju.",
                valueText: "< \(Int(n.leaveBelow)) %"
            ),
            HappinessCatalogEntry(
                id: "happy:no_pantry",
                title: "Bez smočnice",
                detail: "Sreća pada (\(n.stepWithoutPantry) poena / s) prema 0 — od 100 do 0 za ~\(Int((100 / max(0.01, n.stepWithoutPantry)).rounded())) s.",
                valueText: "−\(n.stepWithoutPantry)/s"
            ),
            HappinessCatalogEntry(
                id: "happy:empty_pantry",
                title: "Smočnica prazna",
                detail: "Smočnica postoji, ali obrok falio / nema hrane: pada sporije nego bez smočnice (\(n.stepEmptyPantry) / s).",
                valueText: "−\(n.stepEmptyPantry)/s"
            ),
            HappinessCatalogEntry(
                id: "happy:one_food",
                title: "Jedna vrsta hrane",
                detail: "Smočnica s hranom: ako je sreća niska, raste do ~\(Int(n.targetOneFoodKind)) %. Ako je već viša, ne pada samo zbog jedne vrste (samo porez spušta).",
                valueText: "→ \(Int(n.targetOneFoodKind)) %"
            ),
            HappinessCatalogEntry(
                id: "happy:two_food",
                title: "Dvije vrste hrane",
                detail: "Raznolikost 2: cilj oko \(Int(n.targetTwoFoodKinds)) %.",
                valueText: "→ \(Int(n.targetTwoFoodKinds)) %"
            ),
            HappinessCatalogEntry(
                id: "happy:many_food",
                title: "Tri+ vrste hrane",
                detail: "Dobra raznolikost: cilj do \(Int(n.targetManyFoodKinds)) % (prije poreza).",
                valueText: "→ \(Int(n.targetManyFoodKinds)) %"
            ),
            HappinessCatalogEntry(
                id: "happy:tax",
                title: "Porez",
                detail: "Svaka razina poreza oduzima \(Int(n.taxPenaltyPerLevel)) % sreće, ali donosi novac. Max \(n.maxTaxLevel) razina.",
                valueText: "−\(Int(n.taxPenaltyPerLevel)) % / razina"
            ),
            HappinessCatalogEntry(
                id: "happy:decor",
                title: "Ukrasi",
                detail: "Ukrasi utječu na sreću — dogovoriti iznose. Za sada \(Int(n.decorBonusPerBuilding)).",
                valueText: "dogovoriti"
            )
        ]
    }
}
