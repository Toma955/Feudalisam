//
//  Happiness.swift
//  Feudalism
//
//  Sreća frakcije (0–100 %), ista pravila za igrača i AI lordove. Na početku je 100 %.
//  Katalog „Sreća”: dolazak osoba (10 s) samo uz sreću ≥ 50 %; ispod toga ljudi odlaze.
//  Smočnica, zaliha, raznolikost hrane i porez mijenjaju cilj i brzinu po ciklusu.
//  Ukrasi: rezervirano (dogovoriti).
//

import Foundation

enum HappinessRules {
    /// Fiksno: svaka partija počinje sa 100 % za sve dvorce.
    static let start: Double = 100
    /// Ispod ovoga ljudi odlaze, a novi ne dolaze (katalog Sreća).
    static let leaveBelow: Double = 50
    /// Kad smočnica postoji ali obrok falio / prazna: pad poena po godišnjem dobu (60 s).
    static let stepPerMeal: Double = 10
    /// Bez smočnice: poena / s. Duplo sporije nego prije (2 → 1): 100 → 0 za ~100 s.
    static let stepWithoutPantry: Double = 1
    /// Smočnica postoji ali je prazna: i dalje sporije od „bez smočnice” (proporcionalno usporeno).
    static let stepEmptyPantry: Double = 0.175
    /// Cilj sreće kad ima samo jednu vrstu hrane (raste minimalno).
    static let targetOneFoodKind: Double = 55
    /// Cilj kad ima dvije vrste hrane.
    static let targetTwoFoodKinds: Double = 75
    /// Cilj kad ima tri ili više vrsta (prije oduzimanja poreza).
    static let targetManyFoodKinds: Double = 100
    /// Stari iznos kazne; pravilnik AI-a ga i dalje čita.
    static let hungerPenalty: Double = 60
    /// Kazna po razini poreza (sreća −, zlato +).
    static let taxPenaltyPerLevel: Double = 10
    static let maxTaxLevel = 5
    /// Dok je sreća niska, svakih toliko poteza jedna osoba ode.
    static let leaveEveryTicks = 10
    /// Koliko ćelija od vatre osoba hoda prije nego nestane.
    static let leaveDistance: Double = 18
    /// Ukrasi: dogovoriti — za sada 0.
    static let decorBonusPerBuilding: Double = 0
}

extension GameState {
    func resetHappinessForNewMatch() {
        happiness = Dictionary(uniqueKeysWithValues: realmSeats.seats.map { ($0.id, HappinessRules.start) })
    }

    func happinessPercent(of faction: String) -> Double {
        happiness[faction] ?? HappinessRules.start
    }

    var playerHappiness: Double {
        playerSeat.map { happinessPercent(of: $0.id) } ?? HappinessRules.start
    }

    func taxLevel(of faction: String) -> Int {
        taxLevels[faction] ?? 0
    }

    func setTaxLevel(_ level: Int, faction: String) {
        taxLevels[faction] = min(max(0, level), HappinessRules.maxTaxLevel)
    }

    /// Koliko različitih jestivih vrsta ima u smočnici / zalihi.
    func pantryFoodVariety(of faction: String) -> Int {
        FoodRules.stockFood.reduce(0) { count, good in
            count + (goodAmount(good, of: faction) > 0 ? 1 : 0)
        }
    }

    /// Ima li živu smočnicu.
    func hasPantry(of faction: String) -> Bool {
        liveCount(Smocnica.objectId, of: faction) > 0
    }

    /// Glad / kriza: nema smočnice, nema hrane, ili obrok falio i još nema zalihe.
    func isHappinessFoodCrisis(of faction: String) -> Bool {
        guard hasPantry(of: faction) else { return true }
        let variety = pantryFoodVariety(of: faction)
        if variety == 0 { return true }
        let short = foodShortfall[faction] ?? 0
        if short > 0, edibleFood(of: faction) == 0 { return true }
        // Restokirano nakon gladi — kriza više ne vrijedi.
        if short > 0, edibleFood(of: faction) > 0 {
            foodShortfall[faction] = 0
        }
        return false
    }

    /// Strop do kojeg sreća *raste* kad je hranjena (raznolikost − porez).
    func happinessTarget(of faction: String) -> Double {
        if isHappinessFoodCrisis(of: faction) { return 0 }
        let variety = pantryFoodVariety(of: faction)
        let foodBase: Double
        switch variety {
        case 0: foodBase = 0
        case 1: foodBase = HappinessRules.targetOneFoodKind
        case 2: foodBase = HappinessRules.targetTwoFoodKinds
        default: foodBase = HappinessRules.targetManyFoodKinds
        }
        let tax = Double(taxLevel(of: faction)) * HappinessRules.taxPenaltyPerLevel
        let decor = HappinessRules.decorBonusPerBuilding // 0 dok ne dogovorimo
        return min(100, max(0, foodBase - tax + decor))
    }

    /// Brzina kretanja (poena / s).
    func happinessStep(of faction: String) -> Double {
        if !hasPantry(of: faction) {
            return HappinessRules.stepWithoutPantry
        }
        if isHappinessFoodCrisis(of: faction) {
            return HappinessRules.stepEmptyPantry
        }
        return HappinessRules.stepPerMeal / Double(FoodRules.ticksPerMeal)
    }

    func updateHappinessAfterMeal(faction: String) {
        var next = happiness
        _ = applyHappinessStep(faction: faction, current: next[faction] ?? HappinessRules.start, into: &next)
        happiness = next
    }

    /// Jedan korak: u krizi pada; hranjen samo *raste* do stropa (ne pada zbog jedne vrste hrane).
    /// Pad iznad stropa samo zbog poreza.
    @discardableResult
    private func applyHappinessStep(faction: String, current: Double, into next: inout [String: Double]) -> Double {
        let crisis = isHappinessFoodCrisis(of: faction)
        let target = happinessTarget(of: faction)
        let step = happinessStep(of: faction)
        let tax = taxLevel(of: faction)

        let desired: Double
        if crisis {
            desired = 0
        } else if current < target - 0.05 {
            desired = target
        } else if current > target + 0.05, tax > 0 {
            // Porez spušta strop — sreća smije pasti do njega.
            desired = target
        } else {
            // Hranjen i ≥ stropa: drži (jedna vrsta hrane ne kažnjava s 100 → 55).
            next[faction] = current
            return current
        }

        if abs(desired - current) <= 0.05 {
            next[faction] = current
            return current
        }
        let delta = min(step, abs(desired - current))
        let moved = current + (desired > current ? delta : -delta)
        let value = min(100, max(0, (moved * 10).rounded() / 10))
        next[faction] = value
        return value
    }

    /// Svake sekunde: kriza → pad; hranjen → rast do stropa; iznad stropa samo porez spušta.
    func tickHappiness() {
        var next = happiness
        var changed = false
        for seat in realmSeats.seats where seat.kingAlive {
            let before = next[seat.id] ?? HappinessRules.start
            let after = applyHappinessStep(faction: seat.id, current: before, into: &next)
            if abs(after - before) > 0.001 || next[seat.id] == nil {
                changed = true
            }
        }
        if changed { happiness = next }
    }

    /// Nesretna frakcija gubi jednu osobu (seljak prvi, pa radnik). Ritam vodi `tickPopulationFlow`.
    func sendAwayOne(from seat: RealmSeat) {
        let present = peopleOf(faction: seat.id)
        guard let person = present.first(where: { $0.role == .peasant })
                ?? present.first(where: { $0.role == .worker }) else { return }
        if let job = person.activity.jobPlacementId {
            releaseWorker(of: job)
            buildingStates[job]?.worker = .none
        }
        let hearth = hearthCell(of: seat)
        let angle = atan2(person.col - hearth.col, person.row - hearth.row)
        let row = min(max(1, hearth.row + cos(angle) * HappinessRules.leaveDistance), Double(gameMap.rows - 2))
        let col = min(max(1, hearth.col + sin(angle) * HappinessRules.leaveDistance), Double(gameMap.cols - 2))
        people.update(id: person.id) {
            $0.role = .peasant
            $0.activity = .leaving
            $0.targetRow = row
            $0.targetCol = col
            $0.targetLayer = .surface
        }
        refreshPeopleCount()
    }
}
