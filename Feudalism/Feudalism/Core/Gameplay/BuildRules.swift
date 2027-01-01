//
//  BuildRules.swift
//  Feudalism
//
//  Zakon gradnje — isti u map editoru i u igri, ne može se isključiti:
//  - usjevne farme: najmanje 80 % tlocrta na zelenoj površini (tlo / plodna),
//  - životinjske (svinja/krava/ovca/kokoš): na zelenoj → tor 5×5; inače štala 5×4,
//  - rudnik željeza / kamenolom: najmanje 80 % na željeznoj / kamenoj rudi,
//  - ostale građevine: najmanje 80 % na ravnoj podlozi,
//  - more: ništa; voda/rijeka: samo objekti iz waterObjectIds,
//  - izvor: samo na podzemnoj vodi.
//

import Foundation

enum BuildRules {
    /// Najmanji dio tlocrta koji mora sjediti na traženoj podlozi.
    static let minPadCoverage = 0.80

    /// Objekti koji se smiju graditi na vodi/rijeci.
    static let waterObjectIds: Set<String> = [Windmill.objectId, Steps.objectId, Bridge.objectId]

    /// Zelena površina za usjeve / tor / stabla: trava i plodna („Zelena zemlja”).
    static let greenSurfaces: Set<PovrsinaType> = LivestockBarn.yardSurfaces

    /// Usjevne farme na zelenoj površini (≥ 80 % tlocrta).
    static let farmSurfaces: Set<PovrsinaType> = greenSurfaces

    /// Stabla i kamenčići nisu građevine — ne traže podlogu.
    static let decorationObjectIds: Set<String> = [
        Tree.objectId, Oak.objectId, Fir.objectId, Cypress.objectId, Palm.objectId,
        Reed.objectId, Willow.objectId,
        SmallRock.objectId, MediumRock.objectId, LargeRock.objectId
    ]

    /// Stabla samo na zelenoj površini — nikad more / rijeka / jezero / močvara.
    static let plantTreeObjectIds: Set<String> = [
        Tree.objectId, Oak.objectId, Fir.objectId, Cypress.objectId,
        OrnamentalTree.objectId
    ]

    /// Biljke s vlastitim staništem: trstika, vrba, palma i obična stabla.
    static let habitatPlantObjectIds: Set<String> = plantTreeObjectIds.union([
        Palm.objectId, Reed.objectId, Willow.objectId
    ])

    /// Kopno na kojem vrba smije stajati (ne pustinja, ne pijesak obale).
    static let willowLandSurfaces: Set<PovrsinaType> = [.trava, .tlo, .plodna]

    /// Pijesak za palmu: pustinja ili morska obala.
    static let palmSandSurfaces: Set<PovrsinaType> = [.pustinja, .obala]

    /// Površine na kojima obična stabla ne smiju (niti se smiju ostaviti).
    static func isWaterSurface(_ surface: PovrsinaType) -> Bool {
        surface == .more || surface == .voda || surface == .mocvara
    }

    static func isPlantTree(_ objectId: String) -> Bool {
        plantTreeObjectIds.contains(objectId)
    }

    static func isHabitatPlant(_ objectId: String) -> Bool {
        habitatPlantObjectIds.contains(objectId)
    }

    static func isPalmSand(_ surface: PovrsinaType) -> Bool {
        palmSandSurfaces.contains(surface)
    }

    /// Trstika: svaka ćelija tlocrta je močvara uz rub (susjed nije močvara).
    static func reedFootprintFits(row: Int, col: Int, width: Int, height: Int, map: GameMap) -> Bool {
        for r in row..<(row + max(1, height)) {
            for c in col..<(col + max(1, width)) {
                guard swampCellIsEdge(row: r, col: c, map: map) else { return false }
            }
        }
        return true
    }

    /// Močvarna ćelija čiji susjed (ili rub mape) nije močvara.
    static func swampCellIsEdge(row: Int, col: Int, map: GameMap) -> Bool {
        guard map.cell(row: row, col: col)?.povrsina == .mocvara else { return false }
        for dr in -1...1 {
            for dc in -1...1 {
                if dr == 0, dc == 0 { continue }
                guard let neighbor = map.cell(row: row + dr, col: col + dc) else { return true }
                if neighbor.povrsina != .mocvara { return true }
            }
        }
        return false
    }

    /// Vrba: kopno uz rijeku ili jezero, ne u vodi i ne na pustinji.
    static func willowFootprintFits(row: Int, col: Int, width: Int, height: Int, map: GameMap) -> Bool {
        var touchesWater = false
        for r in row..<(row + max(1, height)) {
            for c in col..<(col + max(1, width)) {
                guard let cell = map.cell(row: r, col: c) else { return false }
                guard willowLandSurfaces.contains(cell.povrsina), cell.buildable else { return false }
                if cellTouchesRiverOrLake(row: r, col: c, map: map) { touchesWater = true }
            }
        }
        return touchesWater
    }

    static func cellTouchesRiverOrLake(row: Int, col: Int, map: GameMap) -> Bool {
        for dr in -1...1 {
            for dc in -1...1 {
                if dr == 0, dc == 0 { continue }
                if map.cell(row: row + dr, col: col + dc)?.povrsina == .voda { return true }
            }
        }
        return false
    }

    static func habitatPlantFits(objectId: String, row: Int, col: Int, width: Int, height: Int, map: GameMap) -> Bool {
        violation(objectId: objectId, row: row, col: col, width: width, height: height, map: map, groundwater: nil) == nil
    }

    /// Ceste, ploče i ukras dvorca idu na bilo koju građevnu ćeliju.
    static let infrastructureObjectIds: Set<String> = [
        Road.objectId, StoneSlab.objectId, Bridge.objectId, Tunnel.objectId,
        Canal.objectId, River.objectId,
        Flag.objectId, Torch.objectId, Monument.objectId, Candle.objectId,
        OrnamentalTree.objectId, Fountain.objectId, Roof.objectId,
        Well.objectId, Spring.objectId
    ]

    /// Što se smije graditi u podzemlju. Kasnije se lista širi.
    static let undergroundObjectIds: Set<String> = [
        UndergroundEntrance.objectId,
        UndergroundCorridor.objectId,
        UndergroundLightOpening.objectId,
        Smocnica.objectId,
        Lager.objectId
    ]

    enum PadKind {
        case iron
        case stone
        case fertile
        case flat
        case none
    }

    /// Naslaga koju objekt traži (željezo / kamen).
    static func requiredDeposit(for objectId: String) -> ResourceType? {
        switch objectId {
        case Iron.objectId: return .iron
        case Stone.objectId: return .stone
        default: return nil
        }
    }

    static func isFarm(_ objectId: String) -> Bool {
        ObjectCatalog.shared.object(id: objectId)?.category == .farme
    }

    /// Svinja / krava / ovca / kokoš — štala ili tor, ne samo plodno.
    static func isLivestock(_ objectId: String) -> Bool {
        LivestockBarn.isLivestock(objectId)
    }

    /// Usjevne farme (pšenica, povrće…) — samo plodno. Životinje nisu ovdje.
    static func isCropFarm(_ objectId: String) -> Bool {
        isFarm(objectId) && !isLivestock(objectId)
    }

    /// Tlocrt: tor na travi/plodnoj; štala na običnom tlu ili pijesku.
    static func livestockFootprint(objectId: String, row: Int, col: Int, map: GameMap) -> (width: Int, height: Int, asYard: Bool)? {
        guard isLivestock(objectId) else { return nil }
        let yard = LivestockBarn.yard
        if footprintMatchesLivestockPad(
            objectId: objectId, row: row, col: col,
            width: yard.cellWidth, height: yard.cellHeight,
            surfaces: LivestockBarn.yardSurfaces, requireFlat: false, map: map
        ) {
            return (yard.cellWidth, yard.cellHeight, true)
        }
        let barn = LivestockBarn.stable
        if footprintMatchesLivestockPad(
            objectId: objectId, row: row, col: col,
            width: barn.cellWidth, height: barn.cellHeight,
            surfaces: LivestockBarn.stableSurfaces, requireFlat: true, map: map
        ) {
            return (barn.cellWidth, barn.cellHeight, false)
        }
        return nil
    }

    /// Veličina za ghost / place / AI. Životinje biraju tor ili štalu.
    static func placementSize(objectId: String, row: Int, col: Int, map: GameMap, catalogWidth: Int, catalogHeight: Int) -> (width: Int, height: Int)? {
        if isLivestock(objectId) {
            guard let fp = livestockFootprint(objectId: objectId, row: row, col: col, map: map) else { return nil }
            return (fp.width, fp.height)
        }
        return (max(1, catalogWidth), max(1, catalogHeight))
    }

    /// Koju podlogu građevina mora imati. Zakon je isti svugdje.
    static func requiredPad(for objectId: String) -> PadKind {
        if decorationObjectIds.contains(objectId) || waterObjectIds.contains(objectId) || infrastructureObjectIds.contains(objectId) {
            return .none
        }
        if objectId == UndergroundCorridor.objectId || objectId == UndergroundLightOpening.objectId {
            return .none
        }
        if isLivestock(objectId) {
            // Poseban zakon u violation / livestockFootprint (tor ili štala).
            return .none
        }
        switch requiredDeposit(for: objectId) {
        case .iron: return .iron
        case .stone: return .stone
        default:
            return isCropFarm(objectId) ? .fertile : .flat
        }
    }

    /// Smije li se objekt na jednoj ćeliji (samo teren i oznaka ćelije).
    static func cellAllows(_ cell: MapCell, objectId: String) -> Bool {
        if objectId == Reed.objectId {
            return cell.povrsina == .mocvara
        }
        if objectId == Palm.objectId {
            return isPalmSand(cell.povrsina) && cell.buildable
        }
        if objectId == Willow.objectId {
            return willowLandSurfaces.contains(cell.povrsina) && cell.buildable
        }
        // Stabla: nikad u vodi (more / rijeka / jezero / močvara).
        if isPlantTree(objectId), isWaterSurface(cell.povrsina) {
            return false
        }
        switch cell.povrsina {
        case .more:
            // Stepenice smiju na more (dno mora = zadnja skala).
            return objectId == Steps.objectId
        case .voda:
            return waterObjectIds.contains(objectId)
        case .mocvara:
            // Močvara: nije građevna; stabla već odbijena gore.
            return false
        default:
            if isPlantTree(objectId) {
                return greenSurfaces.contains(cell.povrsina) && cell.buildable
            }
            return cell.buildable
        }
    }

    static func cellMatchesPad(_ cell: MapCell, row: Int, col: Int, pad: PadKind, map: GameMap) -> Bool {
        switch pad {
        case .iron:
            // Naslaga ili površina željeza (editor / generator).
            return cell.resource == .iron || cell.povrsina == .zeljezo
        case .stone:
            // Naslaga ili kamena površina — ista pravila kao za željezo.
            return cell.resource == .stone || cell.povrsina == .kamen
        case .fertile:
            // Usjevi i tor: zelena površina (tlo / plodna).
            return farmSurfaces.contains(cell.povrsina)
        case .flat:
            return map.isFlat(row: row, col: col) && cell.buildable && cell.povrsina.isBuildable
        case .none:
            return true
        }
    }

    /// Zelena podloga za životinjski tor (trava / plodna).
    static func cellMatchesLivestockYard(_ cell: MapCell) -> Bool {
        LivestockBarn.yardSurfaces.contains(cell.povrsina)
    }

    /// Obično tlo ili pijesak za štalu.
    static func cellMatchesLivestockStable(_ cell: MapCell, row: Int, col: Int, map: GameMap) -> Bool {
        LivestockBarn.stableSurfaces.contains(cell.povrsina)
            && cell.buildable
            && map.isFlat(row: row, col: col)
    }

    /// Rudnici / kamenolom / farme: podloga (ruda, plodno) ostaje vidljiva ispod zgrade.
    static func keepsPadTextureVisible(objectId: String) -> Bool {
        if isLivestock(objectId) { return true }
        switch requiredPad(for: objectId) {
        case .iron, .stone, .fertile: return true
        case .flat, .none: return false
        }
    }

    /// nil = smije se graditi, inače poruka zašto ne.
    static func violation(objectId: String, row: Int, col: Int, width: Int, height: Int, map: GameMap, groundwater: GroundwaterMap?) -> String? {
        if isLivestock(objectId) {
            return livestockViolation(objectId: objectId, row: row, col: col, width: width, height: height, map: map)
        }
        let pad = requiredPad(for: objectId)
        let footprintW = max(1, width)
        let footprintH = max(1, height)
        var total = 0
        var matching = 0
        for r in row..<(row + footprintH) {
            for c in col..<(col + footprintW) {
                guard let cell = map.cell(row: r, col: c) else {
                    return "Građevina mora stati unutar mape."
                }
                if cell.povrsina == .more {
                    if isHabitatPlant(objectId) { return "Biljka ne smije u more." }
                    return "Na moru se ne može graditi."
                }
                if !cellAllows(cell, objectId: objectId) {
                    if objectId == Reed.objectId {
                        return "Trstika ide samo na močvaru, uz rub."
                    }
                    if objectId == Palm.objectId {
                        return "Palma ide samo na pijesak pustinje ili morske obale."
                    }
                    if objectId == Willow.objectId {
                        if cell.povrsina == .pustinja {
                            return "Vrba ne ide na pustinju."
                        }
                        if isWaterSurface(cell.povrsina) {
                            return "Vrba ne smije u vodu (more / rijeka / jezero / močvara)."
                        }
                        return "Vrba ide na kopno uz rijeku ili jezero (trava / tlo / plodna)."
                    }
                    if isPlantTree(objectId) {
                        if isWaterSurface(cell.povrsina) {
                            return "Stablo ne smije u vodu (more / rijeka / jezero / močvara)."
                        }
                        return "Stablo ide samo na zelenu površinu (trava / plodna)."
                    }
                    if cell.povrsina == .voda {
                        return "Na vodi se mogu graditi samo neki objekti."
                    }
                    if cell.povrsina == .mocvara {
                        return "Na močvari se ne može graditi."
                    }
                    return "Na ovom području se ne može graditi."
                }
                total += 1
                if cellMatchesPad(cell, row: r, col: c, pad: pad, map: map) {
                    matching += 1
                }
            }
        }
        if pad != .none, total > 0, Double(matching) / Double(total) < minPadCoverage {
            let percent = Int(minPadCoverage * 100)
            switch pad {
            case .iron:
                return "Rudnik željeza treba barem \(percent) % tlocrta na željeznoj rudi."
            case .stone:
                return "Kamenolom treba barem \(percent) % tlocrta na kamenoj rudi."
            case .fertile:
                return "Farma treba barem \(percent) % tlocrta na zelenoj površini (trava / zelena zemlja)."
            case .flat:
                return "Građevina treba barem \(percent) % tlocrta na ravnoj podlozi."
            case .none:
                break
            }
        }
        if objectId == Reed.objectId,
           !reedFootprintFits(row: row, col: col, width: width, height: height, map: map) {
            return "Trstika ide samo na rub močvare."
        }
        if objectId == Willow.objectId,
           !willowFootprintFits(row: row, col: col, width: width, height: height, map: map) {
            return "Vrba ide na kopno uz rijeku ili jezero, ne na pustinju."
        }
        if objectId == Spring.objectId,
           groundwater?.coversWater(row: row, col: col, width: width, height: height) != true {
            return "Izvor se može postaviti samo na podzemnu vodu."
        }
        if objectId == UndergroundCorridor.objectId {
            return "Hodnik se gradi samo u podzemlju."
        }
        if objectId == Steps.objectId {
            let touchesWall = WallClimbRules.adjacentWall(row: row, col: col, map: map) != nil
            let touchesSteps = WallClimbRules.adjacentSteps(row: row, col: col, map: map)
            if !touchesWall && !touchesSteps {
                return "Stepenice počinju od zida i vuku se ravno do tla."
            }
        }
        if objectId == Ladder.objectId {
            if WallClimbRules.wallForLadder(row: row, col: col, map: map) == nil {
                return "Ljestve idu isključivo na zid."
            }
        }
        return nil
    }

    private static func livestockViolation(objectId: String, row: Int, col: Int, width: Int, height: Int, map: GameMap) -> String? {
        let yard = LivestockBarn.yard
        let barn = LivestockBarn.stable
        let asYard = width == yard.cellWidth && height == yard.cellHeight
        let asStable = width == barn.cellWidth && height == barn.cellHeight
        guard asYard || asStable else {
            return "Životinjska farma: tor \(yard.cellWidth)×\(yard.cellHeight) na travi/plodnoj ili štala \(barn.cellWidth)×\(barn.cellHeight) na tlu/pijesku."
        }
        if let basic = footprintBasicFailure(objectId: objectId, row: row, col: col, width: width, height: height, map: map) {
            return basic
        }
        let percent = Int(minPadCoverage * 100)
        if asYard {
            if !footprintMatchesLivestockPad(
                objectId: objectId, row: row, col: col, width: width, height: height,
                surfaces: LivestockBarn.yardSurfaces, requireFlat: false, map: map
            ) {
                return "Tor treba barem \(percent) % tlocrta na travi ili plodnoj zemlji."
            }
            return nil
        }
        if !footprintMatchesLivestockPad(
            objectId: objectId, row: row, col: col, width: width, height: height,
            surfaces: LivestockBarn.stableSurfaces, requireFlat: true, map: map
        ) {
            return "Štala treba barem \(percent) % tlocrta na običnom tlu ili pijesku (ravno)."
        }
        return nil
    }

    private static func footprintBasicFailure(objectId: String, row: Int, col: Int, width: Int, height: Int, map: GameMap) -> String? {
        for r in row..<(row + height) {
            for c in col..<(col + width) {
                guard let cell = map.cell(row: r, col: c) else {
                    return "Građevina mora stati unutar mape."
                }
                if cell.povrsina == .more { return "Na moru se ne može graditi." }
                if !cellAllows(cell, objectId: objectId) {
                    return cell.povrsina == .voda
                        ? "Na vodi se mogu graditi samo neki objekti."
                        : "Na ovom području se ne može graditi."
                }
            }
        }
        return nil
    }

    private static func footprintMatchesLivestockPad(
        objectId: String,
        row: Int,
        col: Int,
        width: Int,
        height: Int,
        surfaces: Set<PovrsinaType>,
        requireFlat: Bool,
        map: GameMap
    ) -> Bool {
        if footprintBasicFailure(objectId: objectId, row: row, col: col, width: width, height: height, map: map) != nil {
            return false
        }
        var total = 0
        var matching = 0
        for r in row..<(row + height) {
            for c in col..<(col + width) {
                guard let cell = map.cell(row: r, col: c) else { return false }
                total += 1
                let surfaceOk = surfaces.contains(cell.povrsina) && cell.buildable
                let flatOk = !requireFlat || map.isFlat(row: r, col: c)
                if surfaceOk && flatOk { matching += 1 }
            }
        }
        return total > 0 && Double(matching) / Double(total) >= minPadCoverage
    }

    private static func footprintAllows(objectId: String, row: Int, col: Int, width: Int, height: Int, pad: PadKind, map: GameMap) -> Bool {
        if footprintBasicFailure(objectId: objectId, row: row, col: col, width: width, height: height, map: map) != nil {
            return false
        }
        if pad == .fertile {
            return footprintMatchesLivestockPad(
                objectId: objectId, row: row, col: col, width: width, height: height,
                surfaces: farmSurfaces, requireFlat: false, map: map
            )
        }
        var total = 0
        var matching = 0
        for r in row..<(row + height) {
            for c in col..<(col + width) {
                guard let cell = map.cell(row: r, col: c) else { return false }
                total += 1
                if cellMatchesPad(cell, row: r, col: c, pad: pad, map: map) { matching += 1 }
            }
        }
        return total > 0 && Double(matching) / Double(total) >= minPadCoverage
    }

    /// nil = smije se graditi u podzemlju.
    static func undergroundViolation(objectId: String) -> String? {
        undergroundObjectIds.contains(objectId) ? nil : "Ova građevina se u podzemlju još ne gradi."
    }
}
