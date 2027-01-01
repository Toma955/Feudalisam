//
//  GameCatalogLaw.swift
//  Feudalism
//
//  Katalozi = zakon igre. Lord prvo prouči kataloge (bilježnica + traits),
//  pa tek onda trenira na snimci partije.
//

import Foundation

enum GameCatalogLaw {
    /// matchId stranica kataloga — lako ih zamijeniti svježim zakonom.
    static let pageMatchId = "catalog.law"

    /// Lekcije iz kataloga. Isti brojevi kao u About → Katalozi / AILordRulebook.
    static func lawLessons() -> [AIMatchLesson] {
        let people = FoodRules.peoplePerMealPortion
        let portion = FoodRules.portionPerPerson
        let padPercent = Int(BuildRules.minPadCoverage * 100)
        let exampleBig = FoodRules.mealPortions(forPopulation: 100)
        let armyN = ArmyCatalog.allEntries().count
        let priceSample = PriceList.tradeGoods
            .prefix(6)
            .map { "\($0.displayName)=\(PriceList.shopUnitPrice($0))" }
            .joined(separator: ", ")
        let modes = GameModeCatalog.allEntries().map(\.title).joined(separator: ", ")
        return [
            AIMatchLesson(
                id: "law:limit:soldiers",
                title: "Zakon · Vojnici",
                detail: "Najviše \(GameLimits.maxSoldiers) vojnika.",
                trait: "army_size",
                delta: 0.03
            ),
            AIMatchLesson(
                id: "law:limit:gold",
                title: "Zakon · Novac",
                detail: "Najviše \(GameLimits.maxGold) zlata.",
                trait: "economy",
                delta: 0.03
            ),
            AIMatchLesson(
                id: "law:army:roster",
                title: "Zakon · Katalog vojske",
                detail: "\(armyN) tipova vojnika: brzina, HP, napad, jaše, štit, oklop, oružje, cijena u zlatu.",
                trait: "army_size",
                delta: 0.03
            ),
            AIMatchLesson(
                id: "law:price:goods",
                title: "Zakon · Cijene robe",
                detail: "Fiksne cijene (zlato/kom): \(priceSample).",
                trait: "economy",
                delta: 0.03
            ),
            AIMatchLesson(
                id: "law:ratio:food_population",
                title: "Zakon · Hrana po stanovnicima",
                detail: "Svakih \(people) stanovnika zatraži \(portion) mjeru hrane po obroku. Npr. \(people) → \(portion), 100 → \(exampleBig). Obrok svakih \(FoodRules.ticksPerMeal) s.",
                trait: "food_reserve",
                delta: 0.04
            ),
            AIMatchLesson(
                id: "law:ratio:pad",
                title: "Zakon · Podloga za gradnju",
                detail: "Najmanje \(padPercent) % tlocrta mora biti na traženoj podlozi.",
                trait: "economy",
                delta: 0.03
            ),
            AIMatchLesson(
                id: "law:time:meal",
                title: "Zakon · Obrok",
                detail: "Svakih \(FoodRules.ticksPerMeal) s: \(portion) mjera hrane po \(people) stanovnika (ako ima smočnicu).",
                trait: "food_reserve",
                delta: 0.03
            ),
            AIMatchLesson(
                id: "law:happy:immigration",
                title: "Zakon · Dolazak osobe",
                detail: "\(GameState.immigrationEveryTicks) s po osobi samo uz sreću ≥ \(Int(HappinessRules.leaveBelow)) %. Ispod toga ljudi odlaze.",
                trait: "expansion",
                delta: 0.03
            ),
            AIMatchLesson(
                id: "law:happy:pantry",
                title: "Zakon · Sreća i smočnica",
                detail: "Bez smočnice sreća pada \(HappinessRules.stepWithoutPantry)/s (~\(Int((100 / max(0.01, HappinessRules.stepWithoutPantry)).rounded())) s do 0); prazna smočnica \(HappinessRules.stepEmptyPantry)/s; jedna vrsta hrane raste minimalno; porez oduzima sreću.",
                trait: "food_reserve",
                delta: 0.04
            ),
            AIMatchLesson(
                id: "law:terrain:movement",
                title: "Zakon · Teren i kretanje",
                detail: "Obično tlo brzina 1; pijesak/obala sporije; kamen/željezo sporije; močvara prolazna ×\(String(format: "%.2f", TerrainRules.swampIfPassableSpeedFactor)); rijeka/jezero/more neprohodni. Cesta ×\(String(format: "%.2f", TerrainRules.roadSpeedFactor)).",
                trait: "expansion",
                delta: 0.03
            ),
            AIMatchLesson(
                id: "law:terrain:pads",
                title: "Zakon · Podloga i lanac",
                detail: "Trava/plodna → usjevi i tor; tlo/pijesak → štala stoke; kamena ruda → \(Stone.gameObject.name); željezna ruda → \(Iron.gameObject.name). Najmanje \(padPercent) % tlocrta.",
                trait: "economy",
                delta: 0.04
            ),
            AIMatchLesson(
                id: "law:terrain:sea",
                title: "Zakon · Dubina mora",
                detail: "More \(Int(TerrainRules.seaDepthMin))…\(Int(TerrainRules.seaDepthMax)) m, zadano \(Int(TerrainRules.seaDepthDefault)) m. Na moru se ne gradi.",
                trait: "expansion",
                delta: 0.02
            ),
            AIMatchLesson(
                id: "law:modes",
                title: "Zakon · Načini igre",
                detail: modes,
                trait: "patience",
                delta: 0.02
            ),
            AIMatchLesson(
                id: "law:catalog:source",
                title: "Zakon · Red učenja",
                detail: "Prvo katalog (zakon igre), zatim partija. Max \(GameLimits.maxSoldiers) vojnika, max \(GameLimits.maxGold) zlata, \(people) ljudi = \(portion) hrana.",
                trait: "patience",
                delta: 0.02
            )
        ]
    }

    /// Upiši / osvježi katalog-zakon u zajedničkoj bilježnici.
    static func ensureInNotebook(_ notebook: inout AILordNotebook) {
        let lessons = lawLessons()
        var pages = notebook.pages.filter { $0.matchId != pageMatchId }
        for lesson in lessons {
            pages.append(AILordNotebookPage(
                title: lesson.title,
                note: lesson.detail,
                matchId: pageMatchId
            ))
        }
        notebook.pages = Array(pages.suffix(120))
    }
}
