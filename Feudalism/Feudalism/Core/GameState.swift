//
//  GameState.swift
//  Feudallinteligence
//
//  Globalno stanje igre – krajevi (realmi), resursi, potezi. Jedan kralj = solo; više = dok zadnji ne ostane.
//

extension Notification.Name {
    /// Mapa mora stati s crtanjem prije nego se vrati glavni izbornik.
    static let feudalismStopMapScene = Notification.Name("Feudalism.stopMapScene")
}
import SwiftUI
import AppKit
import Combine

/// Jedna narudžba koja stiže u gornji desni kut: ikona u krugu i iznos.
struct SupplyDrop: Identifiable, Equatable {
    let id = UUID()
    var icon: String
    var fallback: String
    var amount: Int
    var good: Good
}

/// Označeni kvadrat na karti. Jedan kut je početak, suprotni kut je kraj.
struct GroundMark: Equatable {
    var originRow: Int
    var originCol: Int
    var farRow: Int
    var farCol: Int
}

/// Osoba uhvaćena oznakom. Ostaje u donjem baru dok oznaka ima fokus.
struct MarkedPerson: Identifiable, Equatable {
    let id: String
    let name: String
    let colorHex: String

    /// Poseban id za kralja frakcije (`king:<factionId>`).
    static func kingId(_ factionId: String) -> String { "king:\(factionId)" }

    var isKing: Bool { id.hasPrefix("king:") }

    var kingFactionId: String? {
        guard isKing else { return nil }
        return String(id.dropFirst(5))
    }
}

/// Jedan unos u traci označenih: kralj sam, vojnici i specijalisti po vrsti.
struct MarkedSelectionGroup: Identifiable, Equatable {
    let id: String
    let name: String
    let colorHex: String
    let memberIds: [String]
    let isKing: Bool
    /// Vrsta vojnika za ovaj unos; kralj i specijalisti nemaju.
    var soldierType: SoldierType? = nil
    /// Vrsta specijalista za ovaj unos; kralj i vojnici nemaju.
    var specialistType: SpecialistType? = nil

    var count: Int { memberIds.count }
}

/// Ciljna točka poteza označenih jedinica.
struct MoveOrderMarker: Equatable {
    var row: Int
    var col: Int
    var layer: MapLayer
}

/// Buduće stajalište jedne poslane jedinice.
struct MoveDestinationSlot: Equatable {
    var personId: String
    var row: Double
    var col: Double
    var layer: MapLayer
}

/// Ulazni uređaj za upravljanje – u General postavkama; kasnije posebne funkcije za trackpad i miš.

enum InputDevice: String, CaseIterable {
    case trackpad = "trackpad"
    case mouse = "mouse"
    var displayName: String {
        switch self {
        case .trackpad: return "Trackpad"
        case .mouse: return "Miš"
        }
    }
}

/// Jezik sučelja – lokalizacija preko Locales mape (hr, en, de, fr, it, es).
enum AppLanguage: String, CaseIterable, Identifiable {
    case croatian = "hr"
    case english = "en"
    case german = "de"
    case french = "fr"
    case italian = "it"
    case spanish = "es"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .croatian: return "Hrvatski"
        case .english: return "English"
        case .german: return "Deutsch"
        case .french: return "Français"
        case .italian: return "Italiano"
        case .spanish: return "Español"
        }
    }

    /// Lokalni identifikator za učitavanje iz Locales/{rawValue}/.
    var localeIdentifier: String { rawValue }
}

/// Amblem igrača – Postavke → Profil. Kasnije se može proširiti s vlastitim slikama.
enum PlayerEmblem: String, CaseIterable, Identifiable {
    case shield = "shield"
    case crown = "crown"
    case star = "star"
    case flag = "flag"
    case castle = "castle"
    case lion = "lion"

    var id: String { rawValue }

    var sfSymbolName: String {
        switch self {
        case .shield: return "shield.fill"
        case .crown: return "crown.fill"
        case .star: return "star.fill"
        case .flag: return "flag.fill"
        case .castle: return "building.2.fill"
        case .lion: return "pawprint.fill"
        }
    }

    var displayName: String {
        switch self {
        case .shield: return "Štit"
        case .crown: return "Kruna"
        case .star: return "Zvijezda"
        case .flag: return "Zastava"
        case .castle: return "Dvorac"
        case .lion: return "Lav"
        }
    }
}

enum GraphicsQuality: String, CaseIterable, Identifiable {
    case low
    case medium
    case high
    case ultra
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .low: return "Nisko"
        case .medium: return "Srednje"
        case .high: return "Visoko"
        case .ultra: return "Ultra"
        }
    }
}

enum GameDifficulty: String, CaseIterable, Identifiable {
    case easy
    case normal
    case hard
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .easy: return "Lako"
        case .normal: return "Normalno"
        case .hard: return "Teško"
        }
    }
}

enum SubtitleSize: String, CaseIterable, Identifiable {
    case small
    case medium
    case large
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .small: return "Malo"
        case .medium: return "Srednje"
        case .large: return "Veliko"
        }
    }
}

/// Island: eco štedi, normalno je trenutni plamen, crveno diže postavke na maksimum.
enum IslandPowerMode: String, CaseIterable {
    case eco
    case normal
    case red

    var next: IslandPowerMode {
        switch self {
        case .eco: return .normal
        case .normal: return .red
        case .red: return .eco
        }
    }

    var title: String {
        switch self {
        case .eco: return "Eco"
        case .normal: return "Normalno"
        case .red: return "Max"
        }
    }

    var accent: Color {
        switch self {
        case .eco: return Color(red: 0.22, green: 0.82, blue: 0.34)
        case .normal: return .orange
        case .red: return Color(red: 0.92, green: 0.16, blue: 0.14)
        }
    }

    /// Pomak nijanse narančastog plamena.
    var hueDegrees: Double {
        switch self {
        case .eco: return 108
        case .normal: return 0
        case .red: return -32
        }
    }
}

/// Kako se partija prikazuje. Simulacija teče u oba slučaja; grafika je samo sloj iznad.
enum MatchPresentation: String {
    /// Mapa, animacije, kralj koji hoda.
    case graphics
    /// Bez mape i UI-ja: AI protiv AI, samo tekst.
    case simulator
}

/// Način igre: jedan kraj = solo; više = natjecateljski (pobijedi onaj koji zadnji ostane).
enum GameMode {
    /// Jedan realm na mapi – solo igra.
    case solo
    /// Više realmova – igra dok ne ostane samo jedan (ili jedna grupa).
    case lastStanding
}

/// Globalno stanje srednjovjekovne strateške igre.
final class GameState: ObservableObject {
    /// true = glavni izbornik (Nova igra / Postavke / Izlaz), false = igra (karta).
    @Published var isShowingMainMenu: Bool = true
    /// Uključeno gumbom Snimi prije solo, Brze igre, Sukoba, kampanje ili međusobne partije.
    @Published var recordThisMatch: Bool = false
    /// true = Map Editor (uređivanje mape), ne igra.
    @Published var isMapEditorMode: Bool = false
    /// Solo graditelj: nema vojne/ekonomske pobjede. Građevine ostaju.
    @Published var isSandboxPlay: Bool = false
    /// Brza partija: nakon sjedišta stavi vježbovnu vojsku na praznu zemlju.
    var isQuickMatchPractice: Bool = false
    /// Pogoci zadnjeg borbenog poteza. Luk, samostrijel i bačeno koplje lete; mač ne.
    var lastCombatShots: [CombatShot] = []
    /// Raste svaki borbeni potez, da scena zna da ima nove projektile.
    var combatShotEpoch: Int = 0
    /// Projektili koji još nisu nacrtani. Kasniji prazan potez ih ne briše.
    var undrawnCombatShots: [CombatShot] = []
    /// Šteta projektila čeka da strelica, samostrijel ili koplje stigne do cilja.
    var pendingBowHits: [PendingBowHit] = []
    /// Krugovi dometa oko označenih strijelaca. Gumb u traci oznake ih pali i gasi.
    @Published var showsArcherRangeCircles: Bool = false
    /// Način iz kataloga (solo građenje / infinity / rat…), prepoznat s mape (broj dvoraca / startova).
    @Published var selectedGameModeKind: GameModeKind = .soloBuild
    /// Solo: nil = igraš ti; inače id AI lorda koji sam igra partiju.
    @Published var sandboxPersonaLordId: String? = nil
    /// Solo trening: AI igra, pauza na potezu, ti ocjenjuješ.
    @Published var isSoloTrainingActive: Bool = false
    /// Cilj aktivnog treninga / eksperimenta (nil = nema zadanog cilja).
    @Published var activeTrainingGoal: TrainingGoal? = nil
    /// Potez koji čeka Dobro / Loše / Pokaži.
    @Published var soloTrainingPending: SoloTrainingPending? = nil
    /// Pokaži: obični bar — ti klikneš građevinu, AI je stavlja gdje želi.
    @Published var isSoloTrainingShowingCorrect: Bool = false
    /// Eksperimentalna partija: lord igra bez pauze po potezu; na kraju Da/Ne pregled.
    @Published var isExperimentMatchActive: Bool = false
    /// false dok se level (mapa, teren) ne učita; tek onda se prikaže igra (bez overlay-a).
    @Published var isLevelReady: Bool = false

    /// Poruka tijekom učitavanja mape (npr. "Učitavanje mape (200×200)…", "Generiranje mape (200×200)…"). Nil kad je level spreman.
    @Published var levelLoadingMessage: String?

    /// Krajevi (kraljevstva) na mapi – jedan ili više. Jedan = solo, više = last standing.
    @Published var realms: [Realm] = []
    /// Poruka kad kralj padne i grupa ispadne. Nil dok se to ne dogodi.
    @Published var factionDefeatNotice: String?
    /// Grafika = čovjek u partiji. Simulator/tekst = samo AI lordovi.
    @Published var matchPresentation: MatchPresentation = .graphics
    @Published var isGamePaused = false
    private var matchClock: Timer?
    private var lastAutoSaveTurn = 0
    /// Dvorac (kocka) i kralj koji hoda, po jedan na frakciju.
    let realmSeats = RealmSeatRuntime()
    /// Osobe (seljaci, radnici, vojnici) svih frakcija.
    let people = PeopleRuntime()
    /// Kadar za SceneKit. Renderer čita samo ovu kopiju, ne živi niz ljudi.
    let matchRenderLock = NSLock()
    var matchRenderFrame = MatchRenderFrame()
    /// Do kojih ćelija se može doći pješice od vatre igrača.
    let reachability = ReachabilityCache()
    /// Oznake iznad građevina (nema radnika, nema puta, spava) za 3D prikaz.
    let buildingAlerts = BuildingAlertsRuntime()
    /// Po frakciji (RealmSeat.id): koliko porcija falilo za zadnji obrok (0 = sve pojedeno).
    @Published var foodShortfall: [String: Int] = [:]
    /// Redoslijed ulaska hrane po frakciji. Prva stavka je prva koja izlazi.
    var foodArrival: [String: [Good]] = [:]
    /// Naručeni resursi koji još nisu stigli. Prvi u redu je sljedeći.
    @Published var supplyQueue: [SupplyDrop] = []
    /// Krug koji upravo ulazi s desne strane.
    @Published var activeSupplyDrop: SupplyDrop?
    private var supplyClock: Timer?
    /// Roba naručena prije partije. Ulazi tek kad postoji skladište i slobodno polje. Zlato ne čeka.
    private var pendingStartGoods: [Good: Int] = [:]
    /// Brojač za 3D hrpe na skladištu. Raste pri svakoj kupnji/prodaji/trošenju.
    @Published var warehouseGoodsEpoch: Int = 0
    /// Redoslijed nastanka građevine. Manji broj = starija. Radnik ide prvo u najstariju.
    private var buildingBirth: [String: Int] = [:]
    private var nextBuildingBirth = 0
    /// Po frakciji: sreća 0–100 %. Nema zapisa = 100 %.
    @Published var happiness: [String: Double] = [:]
    /// Brojač prstena iznad vatre: + dolazak, − odlazak; ±1 = jedna osoba.
    var populationProgress: [String: Double] = [:]
    let populationRing = PopulationRingRuntime()
    let pathFinder = PathFinder()
    let oxen = TransportRuntime()
    /// Prijevozne linije (kola): mini-skladište, dozvole i ruta.
    @Published var transportLines: [String: TransportLine] = [:]
    @Published var editingTransportId: String?
    @Published var transportRouteVersion: Int = 0
    @Published var warehouseLayouts: [String: WarehouseLayout] = [:]
    @Published var editingWarehouseRoute: WarehouseRouteEdit?
    @Published var warehouseRouteVersion: Int = 0
    let enclosure = EnclosureCache()
    /// Je li dvorac frakcije opasan (zidovi/voda/vrata) – nitko ne može ući ni izaći osim kroz vrata.
    @Published var castleEnclosed: [String: Bool] = [:]
    /// Odabire se prije partije (postavke); ne briše se novom partijom.
    @Published var campaign = CampaignSettings.standard
    /// Odnos svakog para dvoraca ("a|b"); nema zapisa = neprijatelji.
    @Published var relations: [String: FactionRelation] = [:]
    /// Tajna riznica: koliko je zlata koja frakcija uplatila (ekonomska kampanja).
    @Published var treasury: [String: Int] = [:]
    @Published var campaignResult: CampaignResult?
    /// Tekstualni zapis partije (cijeli prikaz kad igraju samo AI lordovi).
    @Published var matchLog: [MatchLogLine] = []
    /// Frakcije koje su na početku imale neprijatelja (bez toga nema vojne pobjede, npr. solo).
    var hadEnemiesAtStart: [String: Bool] = [:]
    /// Po frakciji: razina poreza (0 = bez poreza). Svaka razina spušta sreću.
    @Published var taxLevels: [String: Int] = [:]
    /// Zalihe AI frakcija. Igračeve su u `resources`, `food` i `goods` (njih čita HUD).
    @Published var factionStocks: [String: [Good: Int]] = [:]
    /// Živi ljudi na karti. Za sada kraljevi; kasnije i oni koji se okupe kod vatre.
    @Published var peopleCount: Int = 0
    /// Učvršćeni kvadrat oznake. Nil dok Olovka ne potvrdi drugi klik.
    @Published var groundMark: GroundMark?
    /// Osobe unutar oznake. Ostaju označene dok X ili desni klik bez vučenja ne skine oznaku.
    @Published var markedPeople: [MarkedPerson] = [] {
        didSet {
            hideArcherRangeCirclesIfNeeded()
            markedPeopleEpoch &+= 1
            publishMatchRenderFrame()
        }
    }
    /// Raste kad se oznaka promijeni. Zakašnjelo brisanje nacrta smije dirati samo istu generaciju.
    private(set) var markedPeopleEpoch: Int = 0

    /// Pregled ili potvrda okvira. Ista lista se ne objavljuje ponovno, ali epoch raste da zakašnjelo brisanje nacrta ne skine oznaku.
    func applyUnitBoxMark(_ next: [MarkedPerson]) {
        if markedPeople == next {
            markedPeopleEpoch &+= 1
            return
        }
        markedPeople = next
    }
    /// Točka na karti – cilj poteza označenih (kralj / vojska / specijalisti).
    @Published var moveOrderMarker: MoveOrderMarker?
    /// Stajališta zadnje igračeve naredbe. Nestaju kad jedinica stigne ili naredba padne.
    var lastMoveDestinationSlots: [MoveDestinationSlot] = []
    /// Neprijatelj ispod pokazivača dok su strijelci označeni. Crveni znak napada na mapi.
    @Published var attackHoverTargetId: String?
    /// Kad smije sljedeći put razmisliti svaki AI lord (potez 1 = 1 s).
    var aiNextThinkTurn: [String: Int] = [:]
    /// Podzemni pogled: ista mapa, `Underground.depthMeters` ispod tla.
    @Published private(set) var isUndergroundView = false
    /// Ime objekta kroz koji se ušlo u podzemlje.
    @Published private(set) var undergroundEntryName: String?

    /// Podzemna mapa istih dimenzija kao površina. Ima svoje građevine.
    private(set) var undergroundMap = GameMap(rows: 0, cols: 0, cells: [:], vertexHeights: [:])

    /// Mapa na kojoj se trenutno gradi: površina ili podzemlje.
    var activeMap: GameMap { isUndergroundView ? undergroundMap : gameMap }

    private var mapLogicCache: (key: String, logic: MapLogic)?
    /// Renderer čita `mapLogic` s druge niti dok glavna nit hoda vojsku.
    private let mapLogicLock = NSRecursiveLock()
    /// Stabilna verzija za puteve. Ne veže se uz identitet `MapLogic` objekta.
    private var peoplePathEpoch = 0
    private var peoplePathSignature = ""

    /// Logička mapa: nadzemna + podzemna kao goli podaci. Simulator i AI lordovi koriste samo nju.
    var mapLogic: MapLogic {
        mapLogicLock.lock()
        defer { mapLogicLock.unlock() }
        ensureUndergroundMapUnlocked()
        let terrainKey = mapLogicTerrainKeyUnlocked()
        let key = mapLogicCacheKeyUnlocked(terrainKey: terrainKey)
        if let cache = mapLogicCache, cache.key == key { return cache.logic }
        let logic = MapLogic(surface: gameMap, underground: undergroundMap, terrainKey: terrainKey, previous: mapLogicCache?.logic)
        mapLogicCache = (key, logic)
        return logic
    }

    /// Ključ sadržaja mape i svijeća. Isti ključ znači da se putevi ne slažu ponovno.
    private func peoplePathSignatureNow() -> String {
        mapLogicLock.lock()
        defer { mapLogicLock.unlock() }
        ensureUndergroundMapUnlocked()
        var candleKey = 0
        for seat in realmSeats.seats {
            candleKey = candleKey &* 31 &+ (CandleRules.hasCandles(self, seat.id) ? 1 : 0)
        }
        return "\(mapLogicCacheKeyUnlocked(terrainKey: mapLogicTerrainKeyUnlocked()))_\(candleKey)"
    }

    /// Postavi verziju puta samo kad se mapa ili svijeće stvarno promijene.
    func syncPeoplePathVersion() {
        let signature = peoplePathSignatureNow()
        if signature != peoplePathSignature {
            peoplePathSignature = signature
            peoplePathEpoch += 1
        }
        if people.mapVersion != peoplePathEpoch {
            people.mapVersion = peoplePathEpoch
        }
    }

    /// Prolaz ili slična izmjena koja ne mijenja ključ mape, a put ipak mora ponovno.
    func bumpPeoplePathVersion() {
        peoplePathEpoch += 1
        people.mapVersion = peoplePathEpoch
    }

    private func mapLogicTerrainKeyUnlocked() -> String {
        "\(ObjectIdentifier(gameMap))_\(editorCellsVersion)"
    }

    private func mapLogicCacheKeyUnlocked(terrainKey: String) -> String {
        "\(terrainKey)_\(ObjectIdentifier(undergroundMap))_\(placementsVersion)_\(gameMap.placements.count)_\(undergroundMap.placements.count)"
    }

    /// Građevine podzemne mape za spremanje (nil kad ih nema).
    private var savedUndergroundPlacements: [Placement]? {
        guard undergroundMap.rows == gameMap.rows, undergroundMap.cols == gameMap.cols, !undergroundMap.placements.isEmpty else { return nil }
        return undergroundMap.placements
    }

    /// Visine podzemlja za spremanje (10 = 100 % popunjeno).
    private var savedUndergroundVertexHeights: [String: Double]? {
        guard undergroundMap.rows == gameMap.rows, undergroundMap.cols == gameMap.cols else { return nil }
        return MapEditorSaveData.encodeHeights(undergroundMap.vertexHeights)
    }

    private func ensureUndergroundMap() {
        mapLogicLock.lock()
        defer { mapLogicLock.unlock() }
        ensureUndergroundMapUnlocked()
    }

    private func ensureUndergroundMapUnlocked() {
        guard undergroundMap.rows != gameMap.rows || undergroundMap.cols != gameMap.cols else { return }
        undergroundMap = GameMap.makeFilledUnderground(rows: gameMap.rows, cols: gameMap.cols)
    }

    /// Primijeni podzemni sloj iz savea; bez spremljenih visina → 100 % popunjeno (visina 10).
    private func applyUndergroundLayer(from data: MapEditorSaveData) {
        ensureUndergroundMap()
        if let vh = data.undergroundVertexHeights, !vh.isEmpty {
            undergroundMap.replaceVertexHeights(Dictionary(uniqueKeysWithValues: vh.map { ($0.key, CGFloat($0.value)) }))
        }
        undergroundMap.replacePlacements(data.undergroundPlacements ?? [])
        syncUndergroundWaterOccupation()
    }

    /// More / rijeka / izvor → podzemlje visine 10, ispunjeno morem ili rijekom.
    func syncUndergroundWaterOccupation(at coordinates: [MapCoordinate]? = nil) {
        ensureUndergroundMap()
        let springCells: Set<MapCoordinate> = Set(
            gameMap.placements
                .filter { $0.objectId == Spring.objectId }
                .flatMap { $0.coveredCoordinates() }
        )
        let targets: [MapCoordinate]
        if let coordinates {
            targets = coordinates
        } else {
            // Samo voda / more / izvor — ne svih 40k ćelija na test mapi.
            var list: [MapCoordinate] = []
            list.reserveCapacity(max(64, springCells.count * 2))
            for coord in gameMap.allCoordinates() {
                let surface = gameMap.cell(at: coord)?.povrsina
                if surface == .more || surface == .voda || springCells.contains(coord) {
                    list.append(coord)
                }
            }
            targets = list
        }
        // Bez publish po ćeliji — inače stotine tisuća SwiftUI updatea zaključaju Pokreni.
        undergroundMap.mutateCells { cells in
            undergroundMap.mutateVertexHeights { heights in
                for coord in targets {
                    guard gameMap.isValid(coord), undergroundMap.isValid(coord) else { continue }
                    let surface = gameMap.cell(at: coord)?.povrsina ?? .tlo
                    let underSpring = springCells.contains(coord)
                    let fillSurface: PovrsinaType?
                    let fillHeight: CGFloat
                    if let water = UndergroundTerrain.waterOccupation(surface: surface, underSpring: underSpring) {
                        // More: šuplje korito (visina 0 + vizualni dno/bokovi). Rijeka/izvor: i dalje puno na 10.
                        fillSurface = water
                        fillHeight = (water == .more) ? 0 : UndergroundTerrain.filledHeight
                    } else if let current = cells[coord.cellId]?.povrsina, current == .more || current == .voda {
                        fillSurface = .tlo
                        fillHeight = UndergroundTerrain.filledHeight
                    } else {
                        continue
                    }
                    guard var cell = cells[coord.cellId], let fillSurface else { continue }
                    let h = TerrainHeight.clamp(fillHeight)
                    cell.applySurface(fillSurface)
                    cell.height = h
                    cells[coord.cellId] = cell
                    for dr in 0...1 {
                        for dc in 0...1 {
                            let vr = coord.row + dr
                            let vc = coord.col + dc
                            guard undergroundMap.isValidVertex(vertexRow: vr, vertexCol: vc) else { continue }
                            heights["\(vr)_\(vc)"] = h
                        }
                    }
                }
            }
        }
        // Verziju diže pozivatelj (paintPad / bumpEditorCellsVersion) — ne ovdje.
    }

    /// Namjesti protok izvora (izvor se ne briše / ne miče).
    func setSpringFlow(placementId: String, flow: Double) {
        guard let p = gameMap.placements.first(where: { $0.id == placementId }),
              p.objectId == Spring.objectId else { return }
        var state = buildingStates[placementId] ?? BuildingState()
        state.springFlow = max(0, flow)
        buildingStates[placementId] = state
        objectWillChange.send()
    }

    /// Raste kad editor promijeni teren, naslage, podloge ili kretanje ćelija (za osvježavanje prikaza).
    /// Nije @Published — sync publish usred paint/drag → NSHostingView reentrancy.
    private(set) var editorCellsVersion = 0
    /// Debounce za auto-spremanje mape u Map Editoru (ne treba ručno Spremi nakon svake izmjene).
    private var editorMapAutoSaveWorkItem: DispatchWorkItem?

    /// Povećaj verziju terena; objectWillChange tek u sljedećem turnu (sigurno za SwiftUI).
    func bumpEditorCellsVersion() {
        editorCellsVersion += 1
        scheduleEditorMapAutoSave()
        DispatchQueue.main.async { [weak self] in
            self?.objectWillChange.send()
        }
    }

    private var groundwaterCache: (map: ObjectIdentifier, water: GroundwaterMap)?

    /// Podzemne vode površinske mape (ne podzemnog sloja).
    var groundwater: GroundwaterMap {
        let id = ObjectIdentifier(gameMap)
        if let cache = groundwaterCache, cache.map == id, cache.water.rows == gameMap.rows, cache.water.cols == gameMap.cols {
            return cache.water
        }
        let water = GroundwaterMap(gameMap: gameMap)
        groundwaterCache = (id, water)
        return water
    }

    /// Bunar i izvor prikazuju podzemne vode na mapi.
    var showsGroundwater: Bool {
        guard !isUndergroundView, let id = selectedPlacementObjectId else { return false }
        return id == Well.objectId || id == Spring.objectId
    }

    /// Zakon podloga: isti u map editoru i u igri. Ne može se isključiti.
    func buildRuleViolation(objectId: String, row: Int, col: Int, width: Int, height: Int) -> String? {
        if isUndergroundView {
            return BuildRules.undergroundViolation(objectId: objectId)
        }
        if let reason = BuildRules.violation(
            objectId: objectId,
            row: row,
            col: col,
            width: width,
            height: height,
            map: gameMap,
            groundwater: groundwater
        ) {
            return reason
        }
        if !isMapEditorMode,
           realmSeats.seats.contains(where: { $0.castleOverlaps(row: row, col: col, width: width, height: height) }) {
            return "Unutar dvorca se ne može graditi."
        }
        if !isMapEditorMode,
           realmSeats.seats.contains(where: { hearthGatheringOverlaps(seat: $0, row: row, col: col, width: width, height: height) }) {
            return "Oko vatre (okupljanje) se ne može graditi."
        }
        return nil
    }

    /// Vatra + fiksno dvorište okupljanja — sveto / zauzeto, bez gradnje.
    func hearthGatheringOverlaps(seat: RealmSeat, row: Int, col: Int, width: Int, height: Int) -> Bool {
        let hearth = hearthCell(of: seat)
        let radius = GatheringHearth.buildClearRadius
        let rMax = row + max(1, height)
        let cMax = col + max(1, width)
        for r in row..<rMax {
            for c in col..<cMax {
                let d = hypot(Double(r) + 0.5 - hearth.row, Double(c) + 0.5 - hearth.col)
                if d < radius { return true }
            }
        }
        return false
    }

    /// Ima li bunar vodu (barem dio tlocrta iznad podzemne vode).
    func wellHasWater(_ placement: Placement) -> Bool {
        groundwater.touchesWater(row: placement.row, col: placement.col, width: placement.width, height: placement.height)
    }

    func undergroundEntrance(row: Int, col: Int) -> Placement? {
        guard let p = gameMap.placement(at: MapCoordinate(row: row, col: col)),
              Underground.entranceObjectIds.contains(p.objectId) else { return nil }
        return p
    }

    func enterUnderground(through placement: Placement) {
        enterUnderground(entryName: Underground.entranceName(objectId: placement.objectId))
    }

    func enterUnderground(entryName: String? = nil) {
        guard !isMapEditorMode, !isGamePaused, !isUndergroundView else { return }
        ensureUndergroundMap()
        selectedPlacementObjectId = nil
        inspectedBuildingTitle = nil
        undergroundEntryName = entryName
        isUndergroundView = true
        if let faction = playerSeat?.id, !CandleRules.hasCandles(self, faction) {
            placementError = "Podzemlje treba svijeću (košnica → vosak → svijeća)."
        }
        placementsVersion += 1
    }

    func leaveUnderground() {
        guard isUndergroundView else { return }
        selectedPlacementObjectId = nil
        isUndergroundView = false
        undergroundEntryName = nil
        placementsVersion += 1
    }

    func toggleUnderground() {
        if isUndergroundView {
            leaveUnderground()
        } else {
            enterUnderground()
        }
    }

    /// Kvadrat hvata kralja, vojsku, rudare i inženjere. Seljak kod vatre i radnik se ne označavaju.
    func people(inside mark: GroundMark) -> [MarkedPerson] {
        people(inside: mark, factionId: playerSeat?.id)
    }

    func king(inside mark: GroundMark, seat: RealmSeat) -> Bool {
        let minRow = Double(min(mark.originRow, mark.farRow)) - 0.5
        let maxRow = Double(max(mark.originRow, mark.farRow)) + 0.5
        let minCol = Double(min(mark.originCol, mark.farCol)) - 0.5
        let maxCol = Double(max(mark.originCol, mark.farCol)) + 0.5
        return seat.kingRow >= minRow && seat.kingRow <= maxRow
            && seat.kingCol >= minCol && seat.kingCol <= maxCol
    }

    /// Privremeno označeni vojnici AI lordova (između mark_army i send_army).
    var aiMarkedByFaction: [String: [MarkedPerson]] = [:]
    /// Grupe (savezi) – realmi s istim groupId dijele pobjedu.
    @Published var realmGroups: [RealmGroup] = []
    /// Realm kojim igrač upravlja (nil u solo ako nema „protivnika”).
    @Published var playerRealmId: String?

    @Published var food: Int = 80
    /// Jedini izvor istine za kamen, drvo, željezo – sve davanja/trošenja/prodaja idu preko ovoga.
    let resources: GameResources
    private var resourcesCancellable: AnyCancellable?
    private var mapEditorStateCancellable: AnyCancellable?
    @Published var hay: Int = 0
    @Published var hop: Int = 0

    @Published var selectedRegionId: String?
    @Published var selectedMapCoordinate: MapCoordinate?
    @Published var currentTurn: Int = 1

    /// Postavke kamere na mapi. SceneKit pan/zoom koristi `setMapCameraSettingsSilent` (bez SwiftUI publish svaki frame).
    private var _mapCameraSettings = MapCameraSettings()
    private let mapCameraLock = NSLock()
    private var mapCameraUIPublishWorkItem: DispatchWorkItem?
    var mapCameraSettings: MapCameraSettings {
        get {
            mapCameraLock.lock()
            defer { mapCameraLock.unlock() }
            return _mapCameraSettings
        }
        set {
            mapCameraLock.lock()
            _mapCameraSettings = newValue
            mapCameraLock.unlock()
            objectWillChange.send()
        }
    }

    /// Pan/zoom/tilt iz SceneKita — bez objectWillChange (inače NSHostingView reentrancy).
    func setMapCameraSettingsSilent(_ newValue: MapCameraSettings) {
        mapCameraLock.lock()
        _mapCameraSettings = newValue
        mapCameraLock.unlock()
        mapCameraUIPublishWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.objectWillChange.send()
        }
        mapCameraUIPublishWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
    }

    /// Odabrani objekt za postavljanje (npr. HugeWall.objectId); nil = ništa odabrano.
    @Published var selectedPlacementObjectId: String? {
        didSet {
            if selectedPlacementObjectId != oldValue {
                placementRotationQuarters = 0
            }
        }
    }
    /// Orjentacija duha pri postavljanju (0…3). Trackpad rotacija / tipka R.
    @Published private(set) var placementRotationQuarters: Int = 0

    /// Rotiraj duh za ±90° (samo dok je odabran rotabilan objekt).
    func stepPlacementRotation(clockwise: Bool = true) {
        guard let id = selectedPlacementObjectId, PlacementRotation.isAllowed(objectId: id) else { return }
        let step = clockwise ? 1 : 3
        placementRotationQuarters = (placementRotationQuarters + step) % 4
    }
    /// Natpis zgrade u donjem baru. Nil = obična traka alata. Za sada samo dvorac.
    @Published var inspectedBuildingTitle: String? {
        didSet {
            if inspectedBuildingTitle == nil {
                inspectedPlacementId = nil
                editingTransportId = nil
                editingWarehouseRoute = nil
            }
        }
    }
    /// Građevina čije se stanje prikazuje u donjem baru (radnik, ciklus, zdravlje, vatra).
    @Published var inspectedPlacementId: String?

    func inspectPlacement(_ placement: Placement) {
        inspectedPlacementId = placement.id
        inspectedBuildingTitle = ObjectCatalog.shared.object(id: placement.objectId)?.name ?? placement.objectId
        editingTransportId = placement.objectId == Carriage.objectId ? placement.id : nil
        editingWarehouseRoute = nil
        if placement.objectId == Carriage.objectId { ensureTransportLine(for: placement) }
        if StorageKind.of(buildingId: placement.objectId) != nil {
            ensureWarehouseLayout(for: placement)
            // Stara smočnica bez skladištara — zaposli kad je igrač otvori.
            if !isMapEditorMode, placement.objectId != Lager.objectId, !warehouseHasKeeper(placement.id) {
                hireWarehouseKeeper(storeId: placement.id)
            }
        }
    }

    /// Odabrani alat u panelu Alati: "sword", "mace", "report", "shovel", "pen", "map_*". Nil = mač (zadano).
    @Published var selectedToolsPanelItem: String?
    /// Otvoreni tekstualni prozori mapa — svaki zasebno: surface / underground / buildings / army / decisions.
    @Published var openTextMapWindows: Set<String> = []

    /// Uključi/isključi jedan map prozor (ne otvara sve odjednom).
    func toggleTextMapWindow(_ id: String) {
        if openTextMapWindows.contains(id) {
            openTextMapWindows.remove(id)
            if selectedToolsPanelItem == "map_\(id)" {
                selectedToolsPanelItem = nil
            }
        } else {
            openTextMapWindows.insert(id)
            selectedToolsPanelItem = "map_\(id)"
        }
    }

    /// Nadzemna mapa – grid u 1×1 jedinicama (100×100, 200×200 ili 1000×1000).
    /// Nova nadzemna mapa dobiva podzemlje istih dimenzija, 100 % popunjeno (visina 10).
    @Published var gameMap: GameMap {
        didSet {
            guard gameMap !== oldValue else { return }
            undergroundMap = GameMap.makeFilledUnderground(rows: gameMap.rows, cols: gameMap.cols)
        }
    }

    /// Ime levela za učitavanje iz .scn (bez ekstenzije). Npr. "Level" ili "Maps/Level". Nil = proceduralni teren.
    @Published var currentLevelName: String?
    /// true kad je solo pokrenut s mapom učitanoj iz datoteke (Maps/…); scena gradi teren iz gameMap umjesto Level.scn/SoloLevel.scn.
    @Published var soloMapLoadedFromFile: Bool = false
    /// Snapshot objekata na početku partije — „Ponovno pokreni” vraća ovo, ne praznu mapu.
    private var matchStartSurfacePlacements: [Placement] = []
    private var matchStartUndergroundPlacements: [Placement] = []
    /// Povećava se kad se mapa učita, da se teren iznova izgradi.
    @Published var mapSceneEpoch: Int = 0

    /// Povećava se pri svakom place/remove da SwiftUI sigurno ažurira prikaz mape.
    @Published private(set) var placementsVersion: Int = 0 {
        didSet {
            if isMapEditorMode { scheduleEditorMapAutoSave() }
        }
    }

    /// Stanje građevina u partiji (radnik, ciklus, vatra) po placement id.
    @Published var buildingStates: [String: BuildingState] = [:]
    /// Roba koja nije u GameResources ni u `food` (brašno, jaja, oružje…).
    @Published var goods: [Good: Int] = [:]

    func bumpPlacementsVersion() {
        placementsVersion += 1
    }

    /// >0 = place ne šalje SwiftUI update (zidna linija / batch).
    private var placementBatchDepth: Int = 0

    /// Više place poziva, jedan refresh scene na kraju (sprječava crash / freeze kod malog zida).
    func withPlacementBatch(_ body: () -> Void) {
        placementBatchDepth += 1
        body()
        placementBatchDepth -= 1
        if placementBatchDepth == 0 {
            placementsVersion += 1
            objectWillChange.send()
        }
    }

    private var publishesPlacementLive: Bool { placementBatchDepth == 0 }

    /// Broj tickova akumuliranih po placementu za transformere (pivovara: nakon N tickova uzme hmelj, stvori pivo).
    private var transformerTicksAccumulated: [String: Int] = [:]

    /// Ako postavljanje objekta ne uspije, poruka ide u gornji island (HUD).
    @Published var placementError: String? {
        didSet {
            guard let text = placementError, !text.isEmpty, text != oldValue else { return }
            postHUD(HUDMessageKind.inferred(from: text), text)
        }
    }
    /// Poruke i upozorenja u gornjem islandu (podloga, resursi, neprijatelj, igra, multiplayer).
    @Published private(set) var hudMessages: [HUDMessage] = []
    /// Građevina se ne može postaviti jer fali roba. Island tada pokazuje samo tu poruku.
    @Published var buildShortage: BuildShortage?

    func presentBuildShortage(objectId: String, price: Price) {
        var lacks: [Good: Int] = [:]
        for item in price.sortedItems {
            let lack = item.amount - goodAmount(item.good)
            if lack > 0 { lacks[item.good] = lack }
        }
        guard !lacks.isEmpty else {
            buildShortage = nil
            return
        }
        let name = ObjectCatalog.shared.object(id: objectId)?.name ?? objectId
        buildShortage = BuildShortage(objectId: objectId, name: name, lacks: lacks)
        placementDebugLog("FAIL insufficient resources object=\(objectId) missing=\(buildShortage?.lackText ?? "")")
    }

    /// Kupi zlatom samo resurse koji fale za trenutnu građevinu. Radi samo dok tržnica radi.
    func buyShortageMaterials() {
        guard marketIsWorking(), let offer = buildShortage, offer.buyCost > 0, goodAmount(.gold) >= offer.buyCost else { return }
        addGood(.gold, -offer.buyCost)
        for item in offer.materials { addGood(item.good, item.amount) }
        buildShortage = nil
    }

    func clearBuildShortage() {
        buildShortage = nil
    }

    func postHUD(_ kind: HUDMessageKind, _ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if hudMessages.first?.text == trimmed { return }
        hudMessages.insert(HUDMessage(kind: kind, text: trimmed), at: 0)
        if hudMessages.count > 6 { hudMessages = Array(hudMessages.prefix(6)) }
    }

    func dismissHUD(_ id: UUID) {
        hudMessages.removeAll { $0.id == id }
    }

    /// Status učitavanja teksture zida (prikazuje se u Map Editoru). nil = još nije provjereno.
    @Published var wallTextureStatus: String?

    /// Trenutni slot u Map Editoru (postavlja se pri učitavanju; nil kad je Create map).
    @Published var mapEditorCurrentSlot: MapEditorSlot?
    /// Ime trenutne mape (obavezno za spremanje); postavlja se pri učitavanju ili kad korisnik upiše.
    @Published var mapEditorMapName: String = ""
    /// Datum izgradnje mape (postavlja se pri kreiranju; pri učitavanju iz datoteke).
    @Published var mapEditorCreatedDate: Date?
    /// Editor-only stanje (selected, hovered, brushPreview, undo/redo) – generira se pri uključivanju editora, ne spremaju se u datoteku.
    @Published var mapEditorState: MapEditorState?
    /// Povećava se kad se kreira ili učitava mapa – forsira ponovnu izgradnju scene u Map Editoru da se prikaže trenutna mapa.
    @Published private(set) var mapEditorSceneVersion: Int = 0

    /// Trackpad ili miš – u Postavkama → General; kasnije posebne funkcije po uređaju.
    @Published var inputDevice: InputDevice {
        didSet { UserDefaults.standard.set(inputDevice.rawValue, forKey: Self.inputDeviceKey) }
    }

    /// Glasnoća muzike mape (0...1). Postavke → Audio.
    @Published var audioMusicVolume: Double {
        didSet {
            UserDefaults.standard.set(audioMusicVolume, forKey: Self.audioMusicVolumeKey)
            AudioManager.shared.updateMapMusicVolume(volume: effectiveMusicVolume)
        }
    }
    /// Glasnoća zvukova (0...1). Postavke → Audio.
    @Published var audioSoundsVolume: Double {
        didSet {
            UserDefaults.standard.set(audioSoundsVolume, forKey: Self.audioSoundsVolumeKey)
            AudioManager.shared.updateFireLoopVolume(volume: effectiveSoundsVolume)
        }
    }
    /// Glasnoća govora (0...1). Postavke → Audio.
    @Published var audioSpeechVolume: Double {
        didSet { UserDefaults.standard.set(audioSpeechVolume, forKey: Self.audioSpeechVolumeKey) }
    }

    /// Jezik sučelja (hr, en, de, fr). Postavke → General; priprema za lokalizaciju.
    @Published var appLanguage: AppLanguage {
        didSet { UserDefaults.standard.set(appLanguage.rawValue, forKey: Self.appLanguageKey) }
    }

    /// Naziv profila igrača. Postavke → Profil.
    @Published var playerProfileName: String {
        didSet { UserDefaults.standard.set(playerProfileName, forKey: Self.playerProfileNameKey) }
    }

    /// Amblem profila (shield, crown, …). Postavke → Profil.
    @Published var playerEmblemId: String {
        didSet { UserDefaults.standard.set(playerEmblemId, forKey: Self.playerEmblemIdKey) }
    }
    /// Putanja slike korisnika (krug na početnom zaslonu).
    @Published var playerAvatarPath: String {
        didSet { UserDefaults.standard.set(playerAvatarPath, forKey: Self.playerAvatarPathKey) }
    }
    /// Sekunde provedene u partijama. Postavke → Profil.
    @Published var profilePlaySeconds: Int {
        didSet { UserDefaults.standard.set(profilePlaySeconds, forKey: Self.profilePlaySecondsKey) }
    }
    /// Koliko je partija završeno povratkom u izbornik.
    @Published var profileMatchesPlayed: Int {
        didSet { UserDefaults.standard.set(profileMatchesPlayed, forKey: Self.profileMatchesPlayedKey) }
    }
    /// Koliko je građevina igrač postavio.
    @Published var profileBuildingsPlaced: Int {
        didSet { UserDefaults.standard.set(profileBuildingsPlaced, forKey: Self.profileBuildingsPlacedKey) }
    }
    private var profileStatsNoted = false

    var profilePlayTimeLabel: String {
        let hours = profilePlaySeconds / 3600
        let minutes = (profilePlaySeconds % 3600) / 60
        return "\(hours) h \(minutes) min"
    }

    var playerDisplayName: String {
        let trimmed = playerProfileName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Igrač" : trimmed
    }

    var playerGivenName: String {
        playerDisplayName.split(separator: " ").first.map(String.init) ?? playerDisplayName
    }

    var playerFamilyName: String {
        let parts = playerDisplayName.split(separator: " ").map(String.init)
        return parts.count > 1 ? parts.dropFirst().joined(separator: " ") : ""
    }

    /// true = prikaži početnu animaciju pri pokretanju igre. Postavke → General.
    @Published var showStartupAnimation: Bool {
        didSet { UserDefaults.standard.set(showStartupAnimation, forKey: Self.showStartupAnimationKey) }
    }

    /// true = prikaži nazive ispod ikona u donjem izborniku (solo). Postavke → General.
    @Published var showBottomBarLabels: Bool {
        didSet { UserDefaults.standard.set(showBottomBarLabels, forKey: Self.showBottomBarLabelsKey) }
    }

    /// true = pri reprodukciji zvuka pri postavljanju objekta (place.wav). Postavke → Audio.
    @Published var playPlacementSound: Bool {
        didSet { UserDefaults.standard.set(playPlacementSound, forKey: Self.playPlacementSoundKey) }
    }

    /// true = reproduciraj transition.wav kad se u donjem baru mijenja kategorija (npr. Dvor → Farma). Postavke → Audio.
    @Published var playBarTransitionSound: Bool {
        didSet { UserDefaults.standard.set(playBarTransitionSound, forKey: Self.playBarTransitionSoundKey) }
    }

    @Published var bleEnabled: Bool {
        didSet { UserDefaults.standard.set(bleEnabled, forKey: Self.bleEnabledKey) }
    }
    @Published var powerMode: Bool {
        didSet { UserDefaults.standard.set(powerMode, forKey: Self.powerModeKey) }
    }
    /// Eco (zeleno), normalno (narančasto) ili crveno (sve postavke na maksimum).
    @Published var islandPowerMode: IslandPowerMode {
        didSet { UserDefaults.standard.set(islandPowerMode.rawValue, forKey: Self.islandPowerModeKey) }
    }
    @Published var fastGame: Bool {
        didSet { UserDefaults.standard.set(fastGame, forKey: Self.fastGameKey) }
    }
    @Published var showLogPanel: Bool {
        didSet { UserDefaults.standard.set(showLogPanel, forKey: Self.showLogPanelKey) }
    }

    @Published var graphicsQuality: GraphicsQuality {
        didSet { UserDefaults.standard.set(graphicsQuality.rawValue, forKey: Self.graphicsQualityKey) }
    }
    @Published var fullscreenEnabled: Bool {
        didSet {
            UserDefaults.standard.set(fullscreenEnabled, forKey: Self.fullscreenEnabledKey)
            applyFullscreenPreference()
        }
    }
    @Published var vsyncEnabled: Bool {
        didSet { UserDefaults.standard.set(vsyncEnabled, forKey: Self.vsyncEnabledKey) }
    }
    @Published var showFPS: Bool {
        didSet { UserDefaults.standard.set(showFPS, forKey: Self.showFPSKey) }
    }
    @Published var gameDifficulty: GameDifficulty {
        didSet { UserDefaults.standard.set(gameDifficulty.rawValue, forKey: Self.gameDifficultyKey) }
    }
    @Published var autoSaveEnabled: Bool {
        didSet { UserDefaults.standard.set(autoSaveEnabled, forKey: Self.autoSaveEnabledKey) }
    }
    @Published var autoSaveIntervalMinutes: Int {
        didSet { UserDefaults.standard.set(autoSaveIntervalMinutes, forKey: Self.autoSaveIntervalMinutesKey) }
    }
    @Published var showTutorialHints: Bool {
        didSet { UserDefaults.standard.set(showTutorialHints, forKey: Self.showTutorialHintsKey) }
    }
    /// Personalizacija: kratice — hover natpis ispod islanda / info nakon 10 s.
    @Published var showContextualShortcuts: Bool {
        didSet {
            UserDefaults.standard.set(showContextualShortcuts, forKey: Self.showContextualShortcutsKey)
            if !showContextualShortcuts {
                Task { @MainActor in ContextualHelpController.shared.clear() }
            }
        }
    }
    @Published var cameraSensitivity: Double {
        didSet { UserDefaults.standard.set(cameraSensitivity, forKey: Self.cameraSensitivityKey) }
    }
    @Published var invertYAxis: Bool {
        didSet { UserDefaults.standard.set(invertYAxis, forKey: Self.invertYAxisKey) }
    }
    @Published var reduceMotion: Bool {
        didSet { UserDefaults.standard.set(reduceMotion, forKey: Self.reduceMotionKey) }
    }
    @Published var subtitlesEnabled: Bool {
        didSet { UserDefaults.standard.set(subtitlesEnabled, forKey: Self.subtitlesEnabledKey) }
    }
    @Published var subtitleSize: SubtitleSize {
        didSet { UserDefaults.standard.set(subtitleSize.rawValue, forKey: Self.subtitleSizeKey) }
    }
    @Published var highContrastUI: Bool {
        didSet { UserDefaults.standard.set(highContrastUI, forKey: Self.highContrastUIKey) }
    }
    @Published var audioMuted: Bool {
        didSet {
            UserDefaults.standard.set(audioMuted, forKey: Self.audioMutedKey)
            AudioManager.shared.updateMapMusicVolume(volume: effectiveMusicVolume)
            AudioManager.shared.updateFireLoopVolume(volume: effectiveSoundsVolume)
            if audioMuted { AudioManager.shared.stopFireLoop() }
            else { syncFireAmbience() }
        }
    }
    @Published var invertScrollZoom: Bool {
        didSet { UserDefaults.standard.set(invertScrollZoom, forKey: Self.invertScrollZoomKey) }
    }
    /// AI lordovi smiju odlučivati. Isključeno = grade i rade po istim pravilima, ali ne biraju poteze.
    @Published var aiEnabled: Bool {
        didSet { UserDefaults.standard.set(aiEnabled, forKey: Self.aiEnabledKey) }
    }
    /// Sekunde između razmišljanja jednog lorda.
    @Published var aiThinkIntervalSeconds: Double {
        didSet { UserDefaults.standard.set(aiThinkIntervalSeconds, forKey: Self.aiThinkIntervalKey) }
    }
    /// 0 = oprezan, 1 = agresivan. Množi se s osobinama lorda.
    @Published var aiAggression: Double {
        didSet { UserDefaults.standard.set(aiAggression, forKey: Self.aiAggressionKey) }
    }
    /// 0 = vojska, 1 = gospodarstvo.
    @Published var aiEconomyFocus: Double {
        didSet { UserDefaults.standard.set(aiEconomyFocus, forKey: Self.aiEconomyFocusKey) }
    }
    /// Veličina ikona donjeg bara (0.75…1.5).
    @Published var bottomBarIconScale: Double {
        didSet { UserDefaults.standard.set(bottomBarIconScale, forKey: Self.bottomBarIconScaleKey) }
    }
    /// Područje / širina donjeg islanda (0.8…1.35).
    @Published var bottomBarAreaScale: Double {
        didSet { UserDefaults.standard.set(bottomBarAreaScale, forKey: Self.bottomBarAreaScaleKey) }
    }
    /// Prozirnost donjeg bara (0.35…1).
    @Published var bottomBarOpacity: Double {
        didSet { UserDefaults.standard.set(bottomBarOpacity, forKey: Self.bottomBarOpacityKey) }
    }

    var effectiveMusicVolume: Double { audioMuted ? 0 : audioMusicVolume }
    var effectiveSoundsVolume: Double { audioMuted ? 0 : audioSoundsVolume }
    var effectiveSpeechVolume: Double { audioMuted ? 0 : audioSpeechVolume }

    func applyFullscreenPreference() {
        guard let window = NSApplication.shared.windows.first(where: { $0.isVisible })
                ?? NSApplication.shared.keyWindow else { return }
        let isFull = window.styleMask.contains(.fullScreen)
        if fullscreenEnabled != isFull {
            window.toggleFullScreen(nil)
        }
    }

    /// Eco štedi, normalno ostavlja sredinu, crveno diže glasnoću, grafiku i donji bar na vrh.
    func cycleIslandPowerMode() {
        let next = islandPowerMode.next
        islandPowerMode = next
        switch next {
        case .eco:
            powerMode = true
            graphicsQuality = .low
            showFPS = false
        case .normal:
            powerMode = false
            graphicsQuality = .medium
            showFPS = false
        case .red:
            powerMode = false
            graphicsQuality = .ultra
            audioMuted = false
            audioMusicVolume = 1
            audioSoundsVolume = 1
            audioSpeechVolume = 1
            vsyncEnabled = false
            showFPS = true
        }
    }

    func resetUserSettings() {
        appLanguage = .croatian
        showStartupAnimation = true
        showBottomBarLabels = true
        inputDevice = .trackpad
        cameraSensitivity = 1
        invertYAxis = false
        invertScrollZoom = false
        audioMuted = false
        audioMusicVolume = 0.6
        audioSoundsVolume = 0.8
        audioSpeechVolume = 0.8
        playPlacementSound = true
        playBarTransitionSound = true
        graphicsQuality = .medium
        fullscreenEnabled = false
        vsyncEnabled = true
        showFPS = false
        powerMode = true
        islandPowerMode = .eco
        gameDifficulty = .normal
        autoSaveEnabled = true
        autoSaveIntervalMinutes = 10
        showTutorialHints = true
        showContextualShortcuts = true
        fastGame = false
        showLogPanel = false
        reduceMotion = false
        subtitlesEnabled = false
        subtitleSize = .medium
        highContrastUI = false
        aiEnabled = true
        aiThinkIntervalSeconds = 2
        aiAggression = 0.5
        aiEconomyFocus = 0.5
        bleEnabled = false
        bottomBarIconScale = 1
        bottomBarAreaScale = 1
        bottomBarOpacity = 0.88
    }

    init(mapSize: MapSizePreset = .size200) {
        self.gameMap = mapSize.makeGameMap()
        let res = GameResources()
        self.resources = res
        let raw = UserDefaults.standard.string(forKey: Self.inputDeviceKey) ?? InputDevice.trackpad.rawValue
        self.inputDevice = InputDevice(rawValue: raw) ?? .trackpad
        let langRaw = UserDefaults.standard.string(forKey: Self.appLanguageKey) ?? AppLanguage.croatian.rawValue
        self.appLanguage = AppLanguage(rawValue: langRaw) ?? .croatian
        self.playerProfileName = UserDefaults.standard.string(forKey: Self.playerProfileNameKey) ?? ""
        let emblemRaw = UserDefaults.standard.string(forKey: Self.playerEmblemIdKey) ?? PlayerEmblem.shield.rawValue
        self.playerEmblemId = PlayerEmblem(rawValue: emblemRaw)?.rawValue ?? PlayerEmblem.shield.rawValue
        self.playerAvatarPath = UserDefaults.standard.string(forKey: Self.playerAvatarPathKey) ?? ""
        self.profilePlaySeconds = UserDefaults.standard.object(forKey: Self.profilePlaySecondsKey) as? Int ?? 0
        self.profileMatchesPlayed = UserDefaults.standard.object(forKey: Self.profileMatchesPlayedKey) as? Int ?? 0
        self.profileBuildingsPlaced = UserDefaults.standard.object(forKey: Self.profileBuildingsPlacedKey) as? Int ?? 0
        self.showStartupAnimation = UserDefaults.standard.object(forKey: Self.showStartupAnimationKey) as? Bool ?? true
        self.showBottomBarLabels = UserDefaults.standard.object(forKey: Self.showBottomBarLabelsKey) as? Bool ?? true
        self.playPlacementSound = UserDefaults.standard.object(forKey: Self.playPlacementSoundKey) as? Bool ?? true
        self.playBarTransitionSound = UserDefaults.standard.object(forKey: Self.playBarTransitionSoundKey) as? Bool ?? true
        self.bleEnabled = UserDefaults.standard.object(forKey: Self.bleEnabledKey) as? Bool ?? false
        self.powerMode = UserDefaults.standard.object(forKey: Self.powerModeKey) as? Bool ?? true
        let powerRaw = UserDefaults.standard.string(forKey: Self.islandPowerModeKey) ?? IslandPowerMode.eco.rawValue
        self.islandPowerMode = IslandPowerMode(rawValue: powerRaw) ?? .eco
        self.fastGame = UserDefaults.standard.object(forKey: Self.fastGameKey) as? Bool ?? false
        self.showLogPanel = UserDefaults.standard.object(forKey: Self.showLogPanelKey) as? Bool ?? false
        let gqRaw = UserDefaults.standard.string(forKey: Self.graphicsQualityKey) ?? GraphicsQuality.medium.rawValue
        self.graphicsQuality = GraphicsQuality(rawValue: gqRaw) ?? .medium
        self.fullscreenEnabled = UserDefaults.standard.object(forKey: Self.fullscreenEnabledKey) as? Bool ?? false
        self.vsyncEnabled = UserDefaults.standard.object(forKey: Self.vsyncEnabledKey) as? Bool ?? true
        self.showFPS = UserDefaults.standard.object(forKey: Self.showFPSKey) as? Bool ?? false
        let diffRaw = UserDefaults.standard.string(forKey: Self.gameDifficultyKey) ?? GameDifficulty.normal.rawValue
        self.gameDifficulty = GameDifficulty(rawValue: diffRaw) ?? .normal
        self.autoSaveEnabled = UserDefaults.standard.object(forKey: Self.autoSaveEnabledKey) as? Bool ?? true
        var interval = UserDefaults.standard.integer(forKey: Self.autoSaveIntervalMinutesKey)
        if interval <= 0 { interval = 10 }
        self.autoSaveIntervalMinutes = interval
        self.showTutorialHints = UserDefaults.standard.object(forKey: Self.showTutorialHintsKey) as? Bool ?? true
        self.showContextualShortcuts = UserDefaults.standard.object(forKey: Self.showContextualShortcutsKey) as? Bool ?? true
        var sensitivity = UserDefaults.standard.object(forKey: Self.cameraSensitivityKey) as? Double ?? 1.0
        if sensitivity <= 0 { sensitivity = 1.0 }
        self.cameraSensitivity = sensitivity
        self.invertYAxis = UserDefaults.standard.object(forKey: Self.invertYAxisKey) as? Bool ?? false
        self.reduceMotion = UserDefaults.standard.object(forKey: Self.reduceMotionKey) as? Bool ?? false
        self.subtitlesEnabled = UserDefaults.standard.object(forKey: Self.subtitlesEnabledKey) as? Bool ?? false
        let ssRaw = UserDefaults.standard.string(forKey: Self.subtitleSizeKey) ?? SubtitleSize.medium.rawValue
        self.subtitleSize = SubtitleSize(rawValue: ssRaw) ?? .medium
        self.highContrastUI = UserDefaults.standard.object(forKey: Self.highContrastUIKey) as? Bool ?? false
        self.audioMusicVolume = UserDefaults.standard.object(forKey: Self.audioMusicVolumeKey) as? Double ?? 0.6
        self.audioSoundsVolume = UserDefaults.standard.object(forKey: Self.audioSoundsVolumeKey) as? Double ?? 0.8
        self.audioSpeechVolume = UserDefaults.standard.object(forKey: Self.audioSpeechVolumeKey) as? Double ?? 0.8
        self.audioMuted = UserDefaults.standard.object(forKey: Self.audioMutedKey) as? Bool ?? false
        self.invertScrollZoom = UserDefaults.standard.object(forKey: Self.invertScrollZoomKey) as? Bool ?? false
        self.aiEnabled = UserDefaults.standard.object(forKey: Self.aiEnabledKey) as? Bool ?? true
        var think = UserDefaults.standard.object(forKey: Self.aiThinkIntervalKey) as? Double ?? 2
        if think < 0.5 { think = 2 }
        self.aiThinkIntervalSeconds = min(10, max(0.5, think))
        var aggression = UserDefaults.standard.object(forKey: Self.aiAggressionKey) as? Double ?? 0.5
        self.aiAggression = min(1, max(0, aggression))
        var economy = UserDefaults.standard.object(forKey: Self.aiEconomyFocusKey) as? Double ?? 0.5
        self.aiEconomyFocus = min(1, max(0, economy))
        var iconScale = UserDefaults.standard.object(forKey: Self.bottomBarIconScaleKey) as? Double ?? 1
        var areaScale = UserDefaults.standard.object(forKey: Self.bottomBarAreaScaleKey) as? Double ?? 1
        var barOpacity = UserDefaults.standard.object(forKey: Self.bottomBarOpacityKey) as? Double ?? 0.88
        if iconScale == 1.5, areaScale == 1.35, barOpacity == 1 {
            iconScale = 1
            areaScale = 1
            barOpacity = 0.88
        }
        self.bottomBarIconScale = min(1.5, max(0.75, iconScale))
        self.bottomBarAreaScale = min(1.35, max(0.8, areaScale))
        self.bottomBarOpacity = min(1, max(0.35, barOpacity))
        self.currentLevelName = "Level"  // učitaj Level.scn ako postoji; inače proceduralni teren
        self.resourcesCancellable = res.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
    }

    /// Proslijedi promjene iz mapEditorState (npr. selectedCells) da se SwiftUI i overlay odabira osvježe.
    private func bindMapEditorStateChanges() {
        mapEditorStateCancellable?.cancel()
        mapEditorStateCancellable = mapEditorState?.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
    }

    // MARK: - Način igre

    /// Jedan kralj na mapi = solo; više = last standing.
    var gameMode: GameMode {
        realms.isEmpty ? .solo : (realms.count == 1 ? .solo : .lastStanding)
    }

    var isSoloMode: Bool { gameMode == .solo }

    /// Broj startova / dvoraca na trenutnoj mapi.
    var mapLordStartCount: Int {
        max(1, gameMap.orderedLordStarts.count)
    }

    /// Dopušteni načini za trenutnu mapu (1 dvorac → solo/infinity; 2+ → rat/ekonomija/diplomacija).
    var allowedGameModesForMap: [GameModeKind] {
        GameModeKind.allowed(forLordStartCount: mapLordStartCount)
    }

    /// Uskladi `selectedGameModeKind` s brojem startova na mapi.
    func syncGameModeKindFromMap() {
        let allowed = allowedGameModesForMap
        if !allowed.contains(selectedGameModeKind) {
            selectedGameModeKind = GameModeKind.preferred(forLordStartCount: mapLordStartCount)
        }
        isSandboxPlay = (selectedGameModeKind == .soloBuild || selectedGameModeKind == .infinity)
    }

    var showsGraphics: Bool { matchPresentation == .graphics }

    /// Solo: pogled na geometrijsku sredinu mape, gdje stoje dvorac i kralj.
    func focusSoloCameraOnCenter() {
        guard isSoloMode else { return }
        var camera = mapCameraSettings
        camera.panOffset = .zero
        camera.setZoomPhase(1)
        mapCameraSettings = camera
    }

    /// Grafika: 1, 2 ili 3 koraka u sekundi. Simulator: 10 koraka u sekundi, bez crtanja.
    var matchTicksPerSecond: Double { showsGraphics ? Double(min(3, max(1, gameSpeed))) : 10 }

    /// 1 = normalno, 2 = dvostruko, 3 = trostruko. Mijenja se trokutima na satu.
    @Published var gameSpeed: Int = 1

    func setGameSpeed(_ speed: Int) {
        let next = min(3, max(1, speed))
        gameSpeed = next
        let scale = Double(next)
        people.timeScale = scale
        oxen.timeScale = scale
        realmSeats.timeScale = scale
        guard matchClock != nil else { return }
        startMatchTimer()
    }

    func beginMatchClock() {
        startMatchTimer()
        if isExperimentMatchActive {
            MatchHistoryStore.shared.beginRecording(from: self, forced: true, kindOverride: .experimental)
        } else {
            MatchHistoryStore.shared.beginRecording(from: self)
        }
    }

    private func startMatchTimer() {
        matchClock?.invalidate()
        let interval = 1.0 / max(0.25, matchTicksPerSecond)
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            self?.stepMatch()
        }
        RunLoop.main.add(timer, forMode: .common)
        matchClock = timer
    }

    func endMatchClock() {
        matchClock?.invalidate()
        matchClock = nil
    }

    /// Jedan korak pravila. Ne ovisi o mapi ni o animaciji.
    /// ContentView prati ovo da otvori/zatvori pause izbornik (npr. tipka P iz SceneKit-a).
    @Published var pauseMenuToggleTick: Int = 0

    func requestPauseMenuToggle() {
        guard !isShowingMainMenu, !isMapEditorMode, isLevelReady else { return }
        pauseMenuToggleTick &+= 1
    }

    func pauseGame() {
        guard !isGamePaused, !isShowingMainMenu else { return }
        isGamePaused = true
        endMatchClock()
        realmSeats.pauseWalking()
        people.stopTimer()
        oxen.stopTimer()
        publishMatchRenderFrame()
        AudioManager.shared.stopMapMusic()
        AudioManager.shared.stopFireLoop()
    }

    func resumeGame() {
        guard isGamePaused else { return }
        isGamePaused = false
        guard isLevelReady, !isShowingMainMenu else { return }
        beginMatchClock()
        if showsGraphics {
            realmSeats.resumeWalking(rows: gameMap.rows, cols: gameMap.cols)
            people.startTimer()
            oxen.startTimer()
        }
        AudioManager.shared.playMapMusicIfAvailable(volume: effectiveMusicVolume)
        syncFireAmbience()
    }

    func stepMatch() {
        guard !isGamePaused, !isMapEditorMode, isLevelReady, !isShowingMainMenu else { return }
        tickProduction()
        tickCombat()
        if !showsGraphics || !people.isTimerRunning {
            let dt = 1.0 / max(0.25, matchTicksPerSecond)
            advancePendingBowHits(dt: dt)
            advanceCrossbowReload(dt: dt)
        }
        currentTurn += 1
        tickMatchLog()
        checkCampaignVictory()
        maybeAutoSave()
        MatchHistoryStore.shared.recordTick(from: self)
        if activeRealms.isEmpty || (!isSoloMode && !isSandboxPlay && hasWinner) {
            endMatchClock()
            MatchHistoryStore.shared.finishRecording(from: self)
        }
    }

    /// Vrijednost resursa za HUD (id iz HUDResourceCatalog). Koristi za prikaz trake iz kataloga.
    func resourceValue(for resourceId: String) -> Int {
        switch resourceId {
        case "gold": return resources.gold
        case "wood": return resources.wood
        case "stone": return resources.stone
        case "iron": return resources.iron
        case "hop": return resources.hop
        case "beer": return resources.beer
        case "food": return food
        case "hay": return hay
        default: return Good(rawValue: resourceId).map { goodAmount($0) } ?? 0
        }
    }

    /// Prilagodi resurs za delta (+/-); za HUD gumbe +1, +5, … -500. Vrijednost ne ide ispod 0.
    func adjustResource(id resourceId: String, delta: Int) {
        let current = resourceValue(for: resourceId)
        let newValue = max(0, current + delta)
        let diff = newValue - current
        if diff == 0 { return }
        switch resourceId {
        case "gold":
            if diff > 0 { resources.add(gold: diff) } else { resources.subtract(gold: -diff) }
        case "wood", "stone", "iron", "hop", "beer", "hay":
            if let good = Good(rawValue: resourceId) { addGood(good, diff) }
        case "food":
            addGood(.food, diff)
        default:
            if let good = Good(rawValue: resourceId) { addGood(good, diff) }
        }
    }

    /// Aktivni krajevi (nisu poraženi).
    var activeRealms: [Realm] {
        realms.filter { !$0.isDefeated }
    }

    /// Human lords – igrač kontrolira igru (ovi krajevi).
    var humanLords: [Realm] { realms.filter { $0.lordType == .human } }

    /// Computer lords – AI kontrolira ove krajeve.
    var computerLords: [Realm] { realms.filter { $0.lordType == .computer } }

    /// Frakcija = jedan realm (ako nema grupe) ili grupa. Preostale frakcije = različiti groupId ili nil.
    private var remainingFactionIds: Set<String> {
        let active = activeRealms
        return Set(active.map { $0.groupId ?? $0.id })
    }

    /// Ima li samo jedna frakcija preostala (jedan realm ili jedna grupa)?
    var hasSingleRemainingFaction: Bool {
        remainingFactionIds.count == 1
    }

    /// Pobjednik: jedan preostali realm ili jedna preostala grupa. Nil = igra nije gotova.
    var winningRealmId: String? {
        let active = activeRealms
        guard !active.isEmpty, hasSingleRemainingFaction else { return nil }
        return active.first?.id
    }

    /// Pobjednička grupa (ako je pobjeda saveza). Nil ako je pobjednik pojedinačni realm (nema grupe).
    var winningGroupId: String? {
        let active = activeRealms
        guard active.count > 1, hasSingleRemainingFaction,
              let gid = active.first?.groupId, !gid.isEmpty else { return nil }
        return gid
    }

    /// Je li igra gotova (ima pobjednika)?
    var hasWinner: Bool { winningRealmId != nil }

    /// Označi kraj kao poražen (nema teritorija / kralj pao).
    func defeatRealm(id: String) {
        guard let i = realms.firstIndex(where: { $0.id == id }) else { return }
        realms[i].isDefeated = true
    }

    /// Dodaj kraj na mapu.
    func addRealm(_ realm: Realm) {
        guard !realms.contains(where: { $0.id == realm.id }) else { return }
        realms.append(realm)
        if realm.isPlayerControlled { playerRealmId = realm.id }
    }

    /// Postavi listu kraljevstava (nova igra).
    func setRealms(_ newRealms: [Realm]) {
        realms = newRealms
        playerRealmId = newRealms.first { $0.isPlayerControlled }?.id
            ?? ((isSoloMode || isSandboxPlay) ? newRealms.first?.id : nil)
    }

    /// Solo: odabran je AI lord — on igra, ti gledaš.
    var isSandboxAIPlaying: Bool {
        isSandboxPlay && realms.contains { !$0.isPlayerControlled && $0.aiProfileId != nil }
    }

    /// Prikaži glavni izbornik (nazad iz igre).
    func showMainMenu() {
        noteProfileMatch()
        NotificationCenter.default.post(name: .feudalismStopMapScene, object: nil)
        let wasExperiment = isExperimentMatchActive
        let savedId = MatchHistoryStore.shared.finishRecording(from: self)
        isGamePaused = false
        leaveUnderground()
        endMatchClock()
        clearRealmSeats()
        isShowingMainMenu = true
        isSandboxPlay = false
        isQuickMatchPractice = false
        isSoloTrainingActive = false
        soloTrainingPending = nil
        isSoloTrainingShowingCorrect = false
        isExperimentMatchActive = false
        activeTrainingGoal = nil
        cancelOpeningSupplies()
        // Nakon remounta MainMenija (App prebaci view) — async da onAppear / tick uhvati pregled.
        if wasExperiment {
            let matchId = savedId
            DispatchQueue.main.async {
                if let matchId {
                    TrainingSession.shared.openExperimentReview(matchId: matchId)
                } else {
                    TrainingSession.shared.openExperimentReviewEmpty()
                }
            }
        }
    }

    /// Jednom po partiji zapiše sate i broj partija na profil.
    private func noteProfileMatch() {
        guard !isMapEditorMode, !isShowingMainMenu, !profileStatsNoted, currentTurn > 1 else { return }
        profilePlaySeconds += max(0, currentTurn - 1)
        profileMatchesPlayed += 1
        profileStatsNoted = true
    }

    /// Ista partija ispočetka: objekti s početka partije, resursi na početak, kralj opet u sredini.
    func restartCurrentMatch() {
        MatchHistoryStore.shared.finishRecording(from: self)
        isGamePaused = false
        soloTrainingPending = nil
        isSoloTrainingShowingCorrect = false
        leaveUnderground()
        endMatchClock()
        clearRealmSeats()
        gameMap.replacePlacements(matchStartSurfacePlacements)
        undergroundMap.replacePlacements(matchStartUndergroundPlacements)
        seedBuildingBirth()
        placementsVersion += 1
        currentTurn = 1
        food = 80
        hay = 0
        hop = 0
        transformerTicksAccumulated = [:]
        buildingStates = [:]
        goods = [:]
        foodArrival = [:]
        foodShortfall = [:]
        happiness = [:]
        populationProgress = [:]
        castleEnclosed = [:]
        taxLevels = [:]
        factionStocks = [:]
        transportLines = [:]
        editingTransportId = nil
        warehouseLayouts = [:]
        editingWarehouseRoute = nil
        oxen.reset()
        matchLog = []
        lastAutoSaveTurn = 0
        gameSpeed = 1
        people.timeScale = 1
        oxen.timeScale = 1
        realmSeats.timeScale = 1
        if isSoloMode {
            resources.resetForNewSoloGame()
        }
        spawnRealmSeatsIfNeeded(animated: showsGraphics)
        beginMatchClock()
        AudioManager.shared.playMapMusicIfAvailable(volume: effectiveMusicVolume)
    }

    /// Spremi trenutne objekte kao početno stanje mape (za „Ponovno pokreni”).
    private func captureMatchStartMapState() {
        matchStartSurfacePlacements = gameMap.placements
        matchStartUndergroundPlacements = undergroundMap.placements
    }

    /// Pauza: uključi snimanje podataka partije (okviri i odluke), ne samo jedan kadar.
    func captureMatchRecording() -> String {
        recordThisMatch = true
        return MatchHistoryStore.shared.captureNow(from: self)
    }

    /// Pauza / postavke: zaustavi snimanje i spremi snimku; gasi zastavicu Snimi.
    func stopAndSaveMatchRecording(title: String? = nil) -> String {
        let message = MatchHistoryStore.shared.stopAndSaveRecording(from: self, title: title)
        recordThisMatch = false
        return message
    }

    /// Zadnje auto-spremanje (Application Support/Feudalism/saves/auto.json).
    func saveMatch(elapsedSeconds: Int) -> String {
        do {
            return try writeMatch(makeMatchSave(elapsedSeconds: elapsedSeconds), to: Self.matchSaveURL())
        } catch {
            return "Spremanje nije uspjelo."
        }
    }

    func saveMatch(to fileURL: URL, elapsedSeconds: Int) -> String {
        var url = fileURL
        if url.pathExtension.lowercased() != "json" {
            url = url.appendingPathExtension("json")
        }
        do {
            return try writeMatch(makeMatchSave(elapsedSeconds: elapsedSeconds), to: url)
        } catch {
            return "Spremanje nije uspjelo."
        }
    }

    func loadMatch() -> (message: String, elapsedSeconds: Int?) {
        do {
            return applyMatchFile(at: try Self.matchSaveURL())
        } catch CocoaError.fileReadNoSuchFile {
            if let legacy = Self.legacyMatchSaveURL(), FileManager.default.fileExists(atPath: legacy.path) {
                return applyMatchFile(at: legacy)
            }
            return ("Nema spremljene igre.", nil)
        } catch {
            return ("Učitavanje nije uspjelo.", nil)
        }
    }

    func loadMatch(from fileURL: URL) -> (message: String, elapsedSeconds: Int?) {
        applyMatchFile(at: fileURL)
    }

    static func matchSavesDirectory() -> URL? {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let folder = base.appendingPathComponent("Feudalism/saves", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    func savedMatchEntries() -> [SavedMatchEntry] {
        guard let folder = Self.matchSavesDirectory() else { return [] }
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files
            .filter { $0.pathExtension.lowercased() == "json" }
            .sorted {
                let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return a > b
            }
            .compactMap { url -> SavedMatchEntry? in
                guard let data = try? Data(contentsOf: url),
                      let save = try? JSONDecoder().decode(SoloMatchSave.self, from: data) else { return nil }
                let fileName = url.deletingPathExtension().lastPathComponent
                let name = (save.mapName?.isEmpty == false ? save.mapName! : (fileName == "auto" ? "Automatska" : fileName))
                let marks = save.placements.map { placement in
                    CGPoint(
                        x: Double(placement.col) / Double(max(1, save.cols)),
                        y: Double(placement.row) / Double(max(1, save.rows))
                    )
                }
                return SavedMatchEntry(url: url, name: name, rows: save.rows, cols: save.cols, marks: marks)
            }
    }

    func continueSavedMatch(at url: URL) {
        let result = loadMatch(from: url)
        guard result.message == "Partija je učitana." else { return }
        isMapEditorMode = false
        isLevelReady = false
        isShowingMainMenu = false
    }

    private func makeMatchSave(elapsedSeconds: Int) -> SoloMatchSave {
        let king = realmSeats.seats.first(where: { $0.isPlayerFaction }) ?? realmSeats.seats.first
        let vertexHeights = gameMap.vertexHeights.isEmpty
            ? nil
            : Dictionary(uniqueKeysWithValues: gameMap.vertexHeights.map { ($0.key, Double($0.value)) })
        return SoloMatchSave(
            rows: gameMap.rows,
            cols: gameMap.cols,
            placements: gameMap.placements,
            undergroundPlacements: savedUndergroundPlacements,
            undergroundVertexHeights: savedUndergroundVertexHeights,
            buildingStates: buildingStates,
            transportLines: transportLines,
            warehouseLayouts: warehouseLayouts,
            goods: Dictionary(uniqueKeysWithValues: goods.map { ($0.key.rawValue, $0.value) }),
            people: people.people,
            happiness: happiness,
            taxLevels: taxLevels,
            factionStocks: factionStocks.mapValues { stock in Dictionary(uniqueKeysWithValues: stock.map { ($0.key.rawValue, $0.value) }) },
            campaign: campaign,
            relations: relations,
            treasury: treasury,
            stone: resources.stone,
            wood: resources.wood,
            iron: resources.iron,
            hop: resources.hop,
            beer: resources.beer,
            gold: resources.gold,
            food: food,
            hay: hay,
            playerHop: hop,
            currentTurn: currentTurn,
            elapsedSeconds: max(0, elapsedSeconds),
            kingRow: king?.kingRow ?? 0,
            kingCol: king?.kingCol ?? 0,
            kingHealth: king?.kingHealthPercent ?? 100,
            kingAlive: king?.kingAlive ?? true,
            oxen: oxen.oxen,
            seats: realmSeats.seats,
            transformerTicks: transformerTicksAccumulated,
            populationProgress: populationProgress,
            foodShortfall: foodShortfall,
            hadEnemiesAtStart: hadEnemiesAtStart,
            mapName: mapEditorMapName.isEmpty ? currentLevelName : mapEditorMapName,
            cells: gameMap.cells,
            vertexHeights: vertexHeights,
            vertexOffsets: MapEditorSaveData.encodeOffsets(gameMap.vertexOffsets),
            lordStarts: MapEditorSaveData.encodeLordStarts(gameMap.lordStarts),
            originOffsetX: Double(gameMap.originOffsetX),
            originOffsetZ: Double(gameMap.originOffsetZ),
            currentLevelName: currentLevelName,
            soloMapLoadedFromFile: soloMapLoadedFromFile,
            isUndergroundView: isUndergroundView,
            isSandboxPlay: isSandboxPlay
        )
    }

    private func writeMatch(_ save: SoloMatchSave, to url: URL) throws -> String {
        let parent = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(save)
        try data.write(to: url, options: .atomic)
        lastAutoSaveTurn = currentTurn
        return "Partija je spremljena."
    }

    private func applyMatchFile(at url: URL) -> (message: String, elapsedSeconds: Int?) {
        do {
            let data = try Data(contentsOf: url)
            let save = try JSONDecoder().decode(SoloMatchSave.self, from: data)
            if let error = applyMatchSave(save) {
                return (error, nil)
            }
            return ("Partija je učitana.", save.elapsedSeconds)
        } catch CocoaError.fileReadNoSuchFile {
            return ("Nema spremljene igre.", nil)
        } catch {
            return ("Učitavanje nije uspjelo.", nil)
        }
    }

    private func applyMatchSave(_ save: SoloMatchSave) -> String? {
        let hasTerrain = save.cells != nil
        if !hasTerrain, (save.rows != gameMap.rows || save.cols != gameMap.cols) {
            return "Spremljena igra je za drugu veličinu mape."
        }
        if hasTerrain {
            applyLoadedMapDataForSolo(MapEditorSaveData(
                mapName: save.mapName ?? mapEditorMapName,
                rows: save.rows,
                cols: save.cols,
                placements: save.placements,
                cells: save.cells,
                originOffsetX: save.originOffsetX,
                originOffsetZ: save.originOffsetZ,
                vertexHeights: save.vertexHeights,
                vertexOffsets: save.vertexOffsets,
                lordStarts: save.lordStarts,
                undergroundPlacements: save.undergroundPlacements,
                undergroundVertexHeights: save.undergroundVertexHeights
            ))
            if let name = save.mapName, !name.isEmpty { mapEditorMapName = name }
            if let level = save.currentLevelName { currentLevelName = level }
            if let fromFile = save.soloMapLoadedFromFile { soloMapLoadedFromFile = fromFile }
            mapSceneEpoch += 1
        } else {
            gameMap.replacePlacements(save.placements)
            applyUndergroundLayer(from: MapEditorSaveData(
                mapName: save.mapName ?? mapEditorMapName,
                rows: save.rows,
                cols: save.cols,
                placements: save.placements,
                undergroundPlacements: save.undergroundPlacements,
                undergroundVertexHeights: save.undergroundVertexHeights
            ))
        }
        isSandboxPlay = save.isSandboxPlay ?? false
        buildingStates = save.buildingStates ?? [:]
        transportLines = save.transportLines ?? [:]
        warehouseLayouts = save.warehouseLayouts ?? [:]
        transformerTicksAccumulated = save.transformerTicks ?? [:]
        populationProgress = save.populationProgress ?? [:]
        foodShortfall = save.foodShortfall ?? [:]
        hadEnemiesAtStart = save.hadEnemiesAtStart ?? [:]
        if let saved = save.people { people.restore(saved) }
        oxen.restore(save.oxen ?? [])
        happiness = save.happiness ?? [:]
        taxLevels = save.taxLevels ?? [:]
        if let saved = save.campaign { campaign = saved }
        if let saved = save.relations { relations = saved }
        treasury = save.treasury ?? [:]
        campaignResult = nil
        factionStocks = (save.factionStocks ?? [:]).mapValues { stock in
            Dictionary(uniqueKeysWithValues: stock.compactMap { key, value in Good(rawValue: key).map { ($0, value) } })
        }
        goods = Dictionary(uniqueKeysWithValues: (save.goods ?? [:]).compactMap { key, value in Good(rawValue: key).map { ($0, value) } })
        foodArrival = [:]
        resources.setStock(stone: save.stone, wood: save.wood, iron: save.iron, hop: save.hop, beer: save.beer, gold: save.gold)
        food = save.food
        hay = save.hay
        hop = save.playerHop
        currentTurn = save.currentTurn
        lastAutoSaveTurn = currentTurn
        if let seats = save.seats, !seats.isEmpty {
            realmSeats.restoreSeats(seats)
        } else {
            realmSeats.restorePlayerKing(row: save.kingRow, col: save.kingCol, health: save.kingHealth, alive: save.kingAlive)
        }
        settleCastleRoofOccupants()
        if let underground = save.isUndergroundView, underground != isUndergroundView {
            isUndergroundView = underground
            if !underground { undergroundEntryName = nil }
        }
        bindMatchRuntimes()
        bumpPeoplePathVersion()
        reachability.reset()
        refreshPeopleCount()
        refreshBuildingAlerts()
        placementsVersion += 1
        captureMatchStartMapState()
        objectWillChange.send()
        return nil
    }

    private func maybeAutoSave() {
        guard autoSaveEnabled, !isMapEditorMode, isLevelReady, !isShowingMainMenu else { return }
        let intervalTurns = max(1, autoSaveIntervalMinutes) * 60 * max(1, Int(matchTicksPerSecond.rounded()))
        guard currentTurn - lastAutoSaveTurn >= intervalTurns else { return }
        _ = saveMatch(elapsedSeconds: max(0, currentTurn - 1))
    }

    private static func matchSaveURL() throws -> URL {
        guard let folder = matchSavesDirectory() else {
            throw CocoaError(.fileNoSuchFile)
        }
        return folder.appendingPathComponent("auto.json")
    }

    private static func legacyMatchSaveURL() -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Feudalism/solo-match.json")
    }

    /// Pokreni novu igru – skriva izbornik, prikazuje karticu. Resursi se u solo modu animiraju 0→100 kad se level učita.
    func startNewGame() {
        endMatchClock()
        LivePartyLog.shared.clear()
        clearRealmSeats()
        isLevelReady = false
        isShowingMainMenu = false
        profileStatsNoted = false
        if showsGraphics {
            levelLoadingMessage = "Učitavanje mape (\(gameMap.displayDimensionString))…"
            if isSoloMode { focusSoloCameraOnCenter() }
        } else {
            levelLoadingMessage = nil
            isLevelReady = true
            spawnRealmSeatsIfNeeded(animated: false)
            beginMatchClock()
        }
        buildingStates = [:]
        goods = [:]
        foodShortfall = [:]
        happiness = [:]
        populationProgress = [:]
        castleEnclosed = [:]
        taxLevels = [:]
        factionStocks = [:]
        transportLines = [:]
        editingTransportId = nil
        warehouseLayouts = [:]
        editingWarehouseRoute = nil
        oxen.reset()
        matchLog = []
        foodArrival = [:]
        cancelOpeningSupplies()
        pendingStartGoods = [:]
        food = 0
        hay = 0
        hop = 0
        seedBuildingBirth()
        if isSoloMode {
            resources.resetForNewSoloGame()
            transformerTicksAccumulated = [:]
        }
        captureMatchStartMapState()
    }

    /// Dodaj sebe (human lord) i odabrane AI lordove, pa pokreni igru. Solo = samo ti; mapSize određuje veličinu mape.
    /// Početni resursi: mogu doći iz datoteke (StartingResourcesLoader / starting_resources.json) ili iz UI overridea u SoloSetupView.
    /// initialGold/Wood/Iron/Stone: vrijednosti koje igrač dobiva na početku (pročitane iz filea ili odabrane strelicama).
    /// soloLevelName: ime levela iz bundlea (npr. "Level") ili nil za proceduralnu mapu.
    func startNewGameWithSetup(
        humanName: String,
        humanColorHex: String = "2E86AB",
        selectedAIProfileIds: [String],
        mapSize: MapSizePreset = .size200,
        initialGold: Int = 0,
        initialWood: Int = 0,
        initialIron: Int = 0,
        initialStone: Int = 0,
        initialFood: Int = 0,
        initialHop: Int = 0,
        initialHay: Int = 0,
        soloLevelName: String? = "Level",
        includeHuman: Bool = true,
        presentation: MatchPresentation? = nil,
        sandboxPlay: Bool = false
    ) {
        isSandboxPlay = sandboxPlay
        isQuickMatchPractice = false
        let store = AILordProfileStore.shared
        var newRealms: [Realm] = []
        if includeHuman {
            newRealms.append(Realm(
                name: humanName.isEmpty ? "Igrač" : humanName,
                colorHex: humanColorHex,
                lordType: .human
            ))
        }
        for profileId in selectedAIProfileIds {
            guard let p = store.profile(id: profileId) else { continue }
            let computer = Realm(
                name: p.name,
                colorHex: p.displayColorHex,
                lordType: .computer,
                aiProfileId: p.id
            )
            newRealms.append(computer)
        }
        setRealms(newRealms)
        if selectedAIProfileIds.count >= 2 {
            recordThisMatch = true
        }
        matchPresentation = presentation ?? (includeHuman ? .graphics : .simulator)
        setMapSize(mapSize)
        currentLevelName = soloLevelName
        soloMapLoadedFromFile = false
        if isSoloMode, soloLevelName == nil {
            SceneKitLevelLoader.deleteSoloLevelFiles()
        }
        startNewGame()
        if isSoloMode {
            resources.setStock(stone: 0, wood: 0, iron: 0, gold: max(0, initialGold))
            queueStartGoods([
                (.stone, initialStone), (.wood, initialWood), (.iron, initialIron),
                (.food, initialFood), (.hop, initialHop), (.hay, initialHay)
            ])
            grantSandboxOpening()
        }
    }

    /// Solo: pokreni igru s mapom učitanoj iz kataloškog unosa (datoteka iz Maps/200x200/, …). Teren i placements dolaze iz te datoteke.
    func startSoloWithMapEntry(
        entry: MapCatalogEntry,
        initialGold: Int = 0,
        initialWood: Int = 0,
        initialIron: Int = 0,
        initialStone: Int = 0,
        initialFood: Int = 0,
        initialHop: Int = 0,
        initialHay: Int = 0,
        sandboxPlay: Bool = false
    ) {
        isSandboxPlay = sandboxPlay
        matchPresentation = .graphics
        setRealms(makeSandboxRealms())
        guard let root = MapStorage.mapsRoot() else { return }
        let fileURL = root.appendingPathComponent(entry.path)
        guard let data = MapFileManager.load(from: fileURL) else { return }
        applyLoadedMapDataForSolo(data)
        currentLevelName = nil
        soloMapLoadedFromFile = true
        startNewGame()
        resources.setStock(stone: 0, wood: 0, iron: 0, gold: max(0, initialGold))
        queueStartGoods([
            (.stone, initialStone), (.wood, initialWood), (.iron, initialIron),
            (.food, initialFood), (.hop, initialHop), (.hay, initialHay)
        ])
        grantSandboxOpening()
    }

    /// Snimka stanja za undo u solo treningu.
    func captureTrainingCheckpoint() -> Data? {
        try? JSONEncoder().encode(makeMatchSave(elapsedSeconds: max(0, currentTurn - 1)))
    }

    /// Vrati partiju na snimku (loša ocjena → vrijeme unatrag).
    @discardableResult
    func restoreTrainingCheckpoint(_ data: Data) -> Bool {
        guard let save = try? JSONDecoder().decode(SoloMatchSave.self, from: data) else { return false }
        return applyMatchSave(save) == nil
    }

    /// Trening: pokreni Solo s jednim AI lordom; on igra, ti ocjenjuješ.
    /// Bez mape — prazni Level (legacy). Preferiraj `startSoloTrainingWithPreparedMap`.
    func startSoloTrainingSession(profileId: String, goal: TrainingGoal? = nil) {
        guard prepareSoloTrainingSession(profileId: profileId, goal: goal) else { return }
        setRealms(makeSandboxRealms())
        currentLevelName = "Level"
        soloMapLoadedFromFile = false
        SceneKitLevelLoader.deleteSoloLevelFiles()
        startNewGame()
        resources.resetForNewSoloGame()
        food = 0
        hay = 0
        hop = 0
    }

    /// Solo trening s mapom i resursima iz setupa (kao eksperiment).
    func startSoloTrainingWithPreparedMap(
        profileId: String,
        map: GameMap,
        loadedFromFile: Bool,
        undergroundPlacements: [Placement] = [],
        goal: TrainingGoal? = nil
    ) {
        guard prepareSoloTrainingSession(profileId: profileId, goal: goal) else { return }
        setRealms(makeSandboxRealms())
        gameMap = map.duplicated()
        ensureUndergroundMap()
        undergroundMap.replacePlacements(undergroundPlacements)
        syncUndergroundWaterOccupation()
        currentLevelName = nil
        soloMapLoadedFromFile = loadedFromFile
        if !loadedFromFile {
            SceneKitLevelLoader.deleteSoloLevelFiles()
        }
        startNewGame()
        food = 0
        hay = 0
        hop = 0
    }

    @discardableResult
    private func prepareSoloTrainingSession(profileId: String, goal: TrainingGoal?) -> Bool {
        guard AILordProfileStore.shared.profile(id: profileId) != nil else { return false }
        AILordProfileStore.shared.syncCatalogLaw()
        sandboxPersonaLordId = profileId
        isSoloTrainingActive = true
        isExperimentMatchActive = false
        soloTrainingPending = nil
        isSoloTrainingShowingCorrect = false
        activeTrainingGoal = goal ?? TrainingSession.shared.trainingGoal
        isSandboxPlay = true
        matchPresentation = .graphics
        return true
    }

    /// Eksperiment: lord igra kontinuirano (snima se). Na izlazu → popis poteza Da/Ne.
    /// Bez pripremljene mape — prazni Level (legacy). Preferiraj `startExperimentWithPreparedMap`.
    func startExperimentMatchSession(profileId: String) {
        guard AILordProfileStore.shared.profile(id: profileId) != nil else { return }
        prepareExperimentSession(profileId: profileId)
        setRealms(makeSandboxRealms())
        currentLevelName = "Level"
        soloMapLoadedFromFile = false
        SceneKitLevelLoader.deleteSoloLevelFiles()
        startNewGame()
        resources.resetForNewSoloGame()
        food = 0
        hay = 0
        hop = 0
        // Snimanje (.experimental) kreće u beginMatchClock kad je level spreman.
    }

    /// Eksperiment s mapom i resursima izabranim u setupu (kao Solo).
    func startExperimentWithPreparedMap(
        profileId: String,
        map: GameMap,
        loadedFromFile: Bool,
        undergroundPlacements: [Placement] = []
    ) {
        guard AILordProfileStore.shared.profile(id: profileId) != nil else { return }
        prepareExperimentSession(profileId: profileId)
        setRealms(makeSandboxRealms())
        gameMap = map.duplicated()
        ensureUndergroundMap()
        undergroundMap.replacePlacements(undergroundPlacements)
        syncUndergroundWaterOccupation()
        currentLevelName = nil
        soloMapLoadedFromFile = loadedFromFile
        if !loadedFromFile {
            SceneKitLevelLoader.deleteSoloLevelFiles()
        }
        startNewGame()
        food = 0
        hay = 0
        hop = 0
    }

    private func prepareExperimentSession(profileId: String) {
        AILordProfileStore.shared.syncCatalogLaw()
        sandboxPersonaLordId = profileId
        isSoloTrainingActive = false
        isExperimentMatchActive = true
        soloTrainingPending = nil
        isSoloTrainingShowingCorrect = false
        activeTrainingGoal = TrainingSession.shared.trainingGoal
        isSandboxPlay = true
        recordThisMatch = true
        matchPresentation = .graphics
    }

    /// Dobro / loše u solo treningu.
    func judgeSoloTraining(_ quality: DecisionQuality) {
        guard let pending = soloTrainingPending, !isSoloTrainingShowingCorrect else { return }
        _ = AILordProfileStore.shared.applyLiveJudgment(
            profileId: pending.profileId,
            stateFeatures: pending.stateFeatures,
            actionId: pending.actionId,
            quality: quality
        )
        if quality == .bad {
            _ = restoreTrainingCheckpoint(pending.checkpoint)
        }
        soloTrainingPending = nil
        selectedPlacementObjectId = nil
        if isGamePaused {
            resumeGame()
        }
    }

    /// Pokaži: vrati krivi potez, otvori bar da izabereš ispravnu građevinu.
    func beginSoloTrainingShow() {
        guard let pending = soloTrainingPending else { return }
        _ = restoreTrainingCheckpoint(pending.checkpoint)
        isSoloTrainingShowingCorrect = true
        selectedPlacementObjectId = nil
        inspectedBuildingTitle = nil
        inspectedPlacementId = nil
    }

    /// Poništi prikaz — bez učenja, nastavi.
    func cancelSoloTrainingShow() {
        guard isSoloTrainingShowingCorrect else { return }
        isSoloTrainingShowingCorrect = false
        soloTrainingPending = nil
        selectedPlacementObjectId = nil
        if isGamePaused {
            resumeGame()
        }
    }

    /// Ti si kliknuo građevinu: kazni stari potez, AI stavlja ovu gdje želi, nagradi ispravno.
    func completeSoloTrainingShow(objectId: String) {
        guard isSoloTrainingShowingCorrect, let pending = soloTrainingPending else { return }
        _ = AILordProfileStore.shared.applyLiveJudgment(
            profileId: pending.profileId,
            stateFeatures: pending.stateFeatures,
            actionId: pending.actionId,
            quality: .bad
        )
        let owner = playerSeat?.id ?? pending.lordId
        var placed = false
        if let seat = realmSeats.seats.first(where: { $0.id == owner || $0.realmIds.contains(pending.lordId) })
            ?? playerSeat
            ?? realmSeats.seats.first,
           let spot = findAIBuildSpot(
            objectId: objectId,
            nearRow: Int(seat.castleRow.rounded()),
            nearCol: Int(seat.castleCol.rounded())
           ) {
            placed = placeAIBuilding(objectId: objectId, owner: seat.id, row: spot.row, col: spot.col)
        }
        let correctId = "action:build:\(objectId)"
        if placed {
            _ = AILordProfileStore.shared.applyLiveJudgment(
                profileId: pending.profileId,
                stateFeatures: pending.stateFeatures,
                actionId: correctId,
                quality: .good
            )
        }
        isSoloTrainingShowingCorrect = false
        soloTrainingPending = nil
        selectedPlacementObjectId = nil
        if isGamePaused {
            resumeGame()
        }
    }

    /// Solo: jedna osoba — ti (human) ili jedan AI lord.
    func makeSandboxRealms() -> [Realm] {
        if let id = sandboxPersonaLordId,
           let profile = AILordProfileStore.shared.profile(id: id) {
            return [
                Realm(
                    name: profile.localizedName(language: appLanguage),
                    colorHex: profile.displayColorHex,
                    lordType: .computer,
                    aiProfileId: profile.id
                )
            ]
        }
        let name = playerProfileName.trimmingCharacters(in: .whitespacesAndNewlines)
        return [
            Realm(
                name: name.isEmpty ? "Igrač" : name,
                colorHex: "2E86AB",
                lordType: .human
            )
        ]
    }

    /// Sukob: mapa s 2+ startova; `realms` već poredani po startovima (Ja / AI s mape).
    func startConflictWithPreparedMap(
        map: GameMap,
        loadedFromFile: Bool,
        undergroundPlacements: [Placement] = [],
        realms: [Realm],
        initialGold: Int = 0,
        initialWood: Int = 0,
        initialIron: Int = 0,
        initialStone: Int = 0,
        initialFood: Int = 0,
        initialHop: Int = 0,
        initialHay: Int = 0
    ) {
        guard realms.count >= 2 else { return }
        isSandboxPlay = false
        isQuickMatchPractice = false
        selectedGameModeKind = .war
        if realms.contains(where: { $0.lordType == .computer }) {
            aiEnabled = true
        }
        campaign = .standard
        campaignResult = nil
        matchPresentation = .graphics
        setRealms(realms)
        gameMap = map.duplicated()
        undergroundMap = GameMap.makeFilledUnderground(rows: map.rows, cols: map.cols)
        undergroundMap.replacePlacements(undergroundPlacements)
        syncUndergroundWaterOccupation()
        currentLevelName = nil
        soloMapLoadedFromFile = loadedFromFile
        if !loadedFromFile {
            SceneKitLevelLoader.deleteSoloLevelFiles()
        }
        startNewGame()
        resources.setStock(stone: 0, wood: 0, iron: 0, gold: max(0, initialGold))
        queueStartGoods([
            (.stone, initialStone), (.wood, initialWood), (.iron, initialIron),
            (.food, initialFood), (.hop, initialHop), (.hay, initialHay)
        ])
        food = 0
        hay = 0
        hop = 0
    }

    /// Brza partija: jedan human, jedan AI, prazna zemlja i vojska za vježbu kretanja i borbe.
    func startQuickConflict(
        humanName: String,
        humanColorHex: String = "2E86AB",
        aiProfile: AILordProfile?,
        language: AppLanguage? = nil,
        presentation: MatchPresentation = .graphics
    ) {
        QuickMatchStartLog.beginIfNeeded()
        let startEnteredAt = QuickMatchStartLog.now()
        QuickMatchStartLog.log("startQuickConflict entered, presentation=\(presentation.rawValue)")
        let mapStartedAt = QuickMatchStartLog.now()
        let map = QuickMatch.makeEmptyEarthMap()
        QuickMatchStartLog.log(
            "empty map created, size=\(map.rows)×\(map.cols), starts=\(map.lordStarts.count), placements=\(map.placements.count)",
            stepStartedAt: mapStartedAt
        )
        let lang = language ?? appLanguage
        let aiName: String
        let aiColor: String
        if let aiProfile {
            aiName = aiProfile.localizedName(language: lang)
            aiColor = aiProfile.displayColorHex
        } else {
            aiName = "AI"
            aiColor = "E74C3C"
        }
        let realms = [
            Realm(
                name: humanName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Igrač" : humanName,
                colorHex: humanColorHex,
                groupId: "000",
                lordType: .human
            ),
            Realm(
                name: aiName,
                colorHex: aiColor,
                groupId: "001",
                lordType: .computer,
                aiProfileId: aiProfile?.id
            )
        ]
        let pack = StartingResources.soloBasic
        let conflictStartedAt = QuickMatchStartLog.now()
        QuickMatchStartLog.log("conflict start entered")
        startConflictWithPreparedMap(
            map: map,
            loadedFromFile: true,
            realms: realms,
            initialGold: pack.gold,
            initialWood: pack.wood,
            initialIron: pack.iron,
            initialStone: pack.stone,
            initialFood: pack.food,
            initialHop: pack.hop,
            initialHay: pack.hay
        )
        QuickMatchStartLog.log(
            "conflict start finished, realms=\(self.realms.count), isLevelReady=\(isLevelReady), showsGraphics=\(showsGraphics)",
            stepStartedAt: conflictStartedAt
        )
        isQuickMatchPractice = true
        if presentation != .graphics {
            matchPresentation = presentation
            isLevelReady = true
            isShowingMainMenu = false
            let readyAt = QuickMatchStartLog.now()
            QuickMatchStartLog.log("level ready (presentation=\(presentation.rawValue))", stepStartedAt: readyAt)
            spawnRealmSeatsIfNeeded(animated: false)
            QuickMatchStartLog.log("whole start finished (simulator path)", stepStartedAt: startEnteredAt)
        } else {
            QuickMatchStartLog.beginSceneWait()
            QuickMatchStartLog.log(
                "graphics scene not ready yet, waiting for isLevelReady, seats=\(realmSeats.seats.count)",
                stepStartedAt: startEnteredAt
            )
        }
    }

    /// Solo graditelj: kreni s već pripremljenom mapom (učitanom u izborniku).
    func startSandboxWithPreparedMap(
        map: GameMap,
        loadedFromFile: Bool,
        undergroundPlacements: [Placement] = [],
        initialGold: Int = 0,
        initialWood: Int = 0,
        initialIron: Int = 0,
        initialStone: Int = 0,
        initialFood: Int = 0,
        initialHop: Int = 0,
        initialHay: Int = 0
    ) {
        isSandboxPlay = true
        isQuickMatchPractice = false
        matchPresentation = .graphics
        setRealms(makeSandboxRealms())
        // Kopija — inače SoloSetup.preparedMap i gameMap dijele istu instancu i igra/restart briše katalog.
        gameMap = map.duplicated()
        // Uvijek svježe podzemlje — inače ostane stara 200×200 mapa i sync mora čišćati sve ćelije.
        undergroundMap = GameMap.makeFilledUnderground(rows: map.rows, cols: map.cols)
        undergroundMap.replacePlacements(undergroundPlacements)
        syncUndergroundWaterOccupation()
        currentLevelName = nil
        soloMapLoadedFromFile = loadedFromFile
        if !loadedFromFile {
            SceneKitLevelLoader.deleteSoloLevelFiles()
        }
        startNewGame()
        food = 0
        hay = 0
        hop = 0
    }

    /// Naručene zalihe: što može u skladište ide odmah; što nema mjesta ide na kraj i ne koči ostalo.
    func enqueueOpeningSupplies(_ items: [SupplyDrop]) {
        supplyQueue.append(contentsOf: items.filter { $0.amount > 0 })
        presentNextSupplyIfNeeded()
    }

    func presentNextSupplyIfNeeded() {
        guard isLevelReady, !isShowingMainMenu, !supplyQueue.isEmpty else {
            supplyClock?.invalidate()
            supplyClock = nil
            return
        }
        // Odmah propušti sve što trenutno može (zlato, lager, …) — bez čekanja zbog jabuke bez smočnice.
        tryDeliverFrontSupply()
        guard !supplyQueue.isEmpty else { return }
        guard supplyClock == nil else { return }
        let timer = Timer(timeInterval: 1.15, repeats: true) { [weak self] _ in
            self?.tryDeliverFrontSupply()
        }
        RunLoop.main.add(timer, forMode: .common)
        supplyClock = timer
    }

    /// Može li se barem jedna jedinica odmah prebaciti.
    private func canDeliverSupply(_ drop: SupplyDrop, faction: String) -> Bool {
        if drop.good == .gold { return drop.amount > 0 }
        return unitsThatFit(drop.good, adding: 1, faction: faction) > 0
    }

    /// Dostavljivo naprijed (zlato prvo), blokirano na kraj — jabuka bez smočnice ne koči novce/drvo.
    private func prioritizeDeliverableSupplies(faction: String) {
        let deliverable = supplyQueue.filter { canDeliverSupply($0, faction: faction) }
        let blocked = supplyQueue.filter { !canDeliverSupply($0, faction: faction) }
        let gold = deliverable.filter { $0.good == .gold }
        let rest = deliverable.filter { $0.good != .gold }
        supplyQueue = gold + rest + blocked
    }

    /// Dostavi sve što trenutno ima mjesta. Blokirano ostaje na kraju reda dok se ne sagradi skladište.
    private func tryDeliverFrontSupply() {
        guard isLevelReady, !isShowingMainMenu, !supplyQueue.isEmpty else {
            supplyClock?.invalidate()
            supplyClock = nil
            return
        }
        guard let faction = playerSeat?.id else { return }
        prioritizeDeliverableSupplies(faction: faction)

        var guardSteps = supplyQueue.count + 4
        while !supplyQueue.isEmpty, guardSteps > 0 {
            guardSteps -= 1
            prioritizeDeliverableSupplies(faction: faction)
            guard canDeliverSupply(supplyQueue[0], faction: faction) else { break }
            var drop = supplyQueue[0]
            let fit = drop.good == .gold
                ? drop.amount
                : unitsThatFit(drop.good, adding: drop.amount, faction: faction)
            guard fit > 0 else { break }
            addGood(drop.good, fit)
            if fit >= drop.amount {
                supplyQueue.remove(at: 0)
            } else {
                drop.amount -= fit
                supplyQueue[0] = drop
                // Dio je ušao; ostatak čeka novo mjesto — na kraj da ne koči sljedeće.
                let leftover = supplyQueue.remove(at: 0)
                supplyQueue.append(leftover)
            }
        }

        if supplyQueue.isEmpty {
            supplyClock?.invalidate()
            supplyClock = nil
        }
    }

    func queueStartGoods(_ items: [(Good, Int)]) {
        for (good, amount) in items where good != .gold && amount > 0 {
            pendingStartGoods[good, default: 0] += amount
        }
    }

    /// Upiše naručenu robu u vidljivi red. Što može — odmah; što nema skladišta — na kraj reda.
    func applyPendingStartGoods() {
        let waiting = pendingStartGoods.sorted { $0.key.rawValue < $1.key.rawValue }
        pendingStartGoods = [:]
        let drops = waiting.map { good, amount in
            SupplyDrop(icon: supplyIconName(good), fallback: "shippingbox.fill", amount: amount, good: good)
        }
        enqueueOpeningSupplies(drops)
    }

    private func supplyIconName(_ good: Good) -> String {
        switch good {
        case .wood: return "wood_resource"
        case .stone: return "stone_resource"
        case .iron: return "iron_resource"
        case .hop: return "hop_resource"
        case .beer: return "beer_resource"
        case .food, .wheat, .flour: return "food"
        case .bread: return "bread_resource"
        case .hay: return "hay_resource"
        case .apple: return "apple_resource"
        case .honey: return "honey_resource"
        case .cheese: return "cheese_resource"
        case .meat: return "meat_resouce"
        case .sausages: return "sosages_resouce"
        case .vegetables: return "vegetables_resource"
        case .wine: return "vine_resources"
        case .candle: return "candle_resource"
        case .corn: return "corn_resource"
        case .eggs: return "eggs_resouce"
        case .grapes: return "grapes_resource"
        case .flowers: return "flowers_resoiurce"
        case .spices: return "spices_resources"
        case .leather: return "leather_resources"
        case .shield: return "shield_resource"
        case .spear: return "spear_resource"
        case .sword: return "sword_resource"
        case .bow: return "bow_and_sparrow_resouce"
        case .crossbow: return "crosbow_resource"
        case .gold: return "gold"
        default: return good.rawValue
        }
    }

    func cancelOpeningSupplies() {
        supplyClock?.invalidate()
        supplyClock = nil
        supplyQueue = []
        activeSupplyDrop = nil
        pendingStartGoods = [:]
    }

    /// Postojeće građevine dobivaju redoslijed kakav imaju na mapi. Nove dobivaju sljedeći broj.
    func seedBuildingBirth() {
        buildingBirth = [:]
        nextBuildingBirth = 0
        for (_, placement) in mapLogic.allPlacements {
            noteBuildingBorn(placement.id)
        }
    }

    func ensureBuildingBirth(for ids: [String]) {
        for id in ids where buildingBirth[id] == nil {
            noteBuildingBorn(id)
        }
    }

    func noteBuildingBorn(_ id: String) {
        guard buildingBirth[id] == nil else { return }
        buildingBirth[id] = nextBuildingBirth
        nextBuildingBirth += 1
    }

    func buildingBirthRank(_ id: String) -> Int {
        if let known = buildingBirth[id] { return known }
        noteBuildingBorn(id)
        return buildingBirth[id] ?? 0
    }

    /// Više se ne dodaju besplatni resursi — Solo dobiva samo ono iz panela Resursi.
    private func grantSandboxOpening() {
        // Namjerno prazno.
    }

    /// Spremi trenutnu mapu (teren, visine, građevine) u odabranu datoteku.
    func savePlayMap(to fileURL: URL) -> String {
        var url = fileURL
        if url.pathExtension.lowercased() != "json" {
            url = url.appendingPathExtension("json")
        }
        let name = url.deletingPathExtension().lastPathComponent
        guard !name.isEmpty else { return "Unesite naziv mape." }
        let vertexHeightsDouble = gameMap.vertexHeights.isEmpty
            ? nil
            : Dictionary(uniqueKeysWithValues: gameMap.vertexHeights.map { ($0.key, Double($0.value)) })
        let data = MapEditorSaveData(
            mapName: name,
            rows: gameMap.rows,
            cols: gameMap.cols,
            placements: gameMap.placements,
            cells: gameMap.cells,
            createdDate: Date(),
            originOffsetX: Double(gameMap.originOffsetX),
            originOffsetZ: Double(gameMap.originOffsetZ),
            vertexHeights: vertexHeightsDouble,
            vertexOffsets: MapEditorSaveData.encodeOffsets(gameMap.vertexOffsets),
            lordStarts: MapEditorSaveData.encodeLordStarts(gameMap.lordStarts),
            undergroundPlacements: savedUndergroundPlacements,
            undergroundVertexHeights: savedUndergroundVertexHeights,
            seaPolygons: gameMap.seaPolygons.isEmpty ? nil : gameMap.seaPolygons
        )
        let (saved, saveError) = MapFileManager.save(data: data, to: url)
        guard saved else { return saveError ?? "Spremanje mape nije uspjelo." }
        registerPlayMapInCatalog(fileURL: url, data: data)
        mapEditorMapName = name
        return "Mapa „\(name)“ je spremljena."
    }

    /// Učitaj mapu iz datoteke i prikaži je. Igra ostaje u pauzi ako je pauza bila uključena.
    func loadPlayMap(from fileURL: URL) -> String {
        guard let data = MapFileManager.load(from: fileURL) else {
            return "Učitavanje mape nije uspjelo."
        }
        let wasPaused = isGamePaused
        applyLoadedMapDataForSolo(data)
        placementsVersion += 1
        soloMapLoadedFromFile = true
        currentLevelName = nil
        mapEditorMapName = data.mapName
        focusSoloCameraOnCenter()
        clearRealmSeats()
        mapSceneEpoch += 1
        spawnRealmSeatsIfNeeded(animated: showsGraphics && !wasPaused)
        if wasPaused {
            realmSeats.pauseWalking()
            people.stopTimer()
            oxen.stopTimer()
            endMatchClock()
        }
        let title = data.mapName.isEmpty ? fileURL.deletingPathExtension().lastPathComponent : data.mapName
        return "Mapa „\(title)“ je učitana."
    }

    private func registerPlayMapInCatalog(fileURL: URL, data: MapEditorSaveData) {
        guard let root = MapStorage.mapsRoot() else { return }
        let rootPath = root.standardizedFileURL.path
        let filePath = fileURL.standardizedFileURL.path
        guard filePath.hasPrefix(rootPath + "/") else { return }
        let rel = String(filePath.dropFirst(rootPath.count + 1))
        let startCount = max(1, data.lordStartSlots.count)
        let slot = MapEditorSlot.fromStartCount(startCount)
        let modeTags = GameModeKind.allowed(forLordStartCount: startCount).map(\.catalogTag)
        let entry = MapCatalogEntry(
            path: rel,
            rows: data.rows,
            cols: data.cols,
            slot: slot.rawValue,
            displayName: data.mapName,
            sizeCategory: MapSizeCategory.from(rows: data.rows, cols: data.cols).rawValue,
            suggestedPlayers: slot.defaultSuggestedPlayers,
            tags: Array(Set(slot.defaultTags + modeTags)).sorted()
        )
        MapCatalog.addOrUpdate(entry: entry)
    }

    /// Primijeni učitane podatke na gameMap (solo – bez editor state).
    private func applyLoadedMapDataForSolo(_ data: MapEditorSaveData) {
        let newMap = GameMap(rows: data.rows, cols: data.cols)
        newMap.replacePlacements(data.placements)
        if let cells = data.cells { newMap.replaceCells(cells) }
        if let vh = data.vertexHeights { newMap.replaceVertexHeights(Dictionary(uniqueKeysWithValues: vh.map { ($0.key, CGFloat($0.value)) })) }
        newMap.replaceVertexOffsets(data.vertexOffsetPoints)
        newMap.replaceLordStarts(data.lordStartSlots)
        newMap.originOffsetX = CGFloat(data.originOffsetX ?? 0)
        newMap.originOffsetZ = CGFloat(data.originOffsetZ ?? 0)
        if let polys = data.seaPolygons { newMap.setSeaPolygons(polys) }
        gameMap = newMap
        applyUndergroundLayer(from: data)
        syncGameModeKindFromMap()
    }

    /// Promijeni veličinu mape (nova igra).
    func setMapSize(_ preset: MapSizePreset) {
        gameMap = preset.makeGameMap()
    }
}

// MARK: - Placement
extension GameState {
    /// Postavi trenutno odabrani objekt na (row, col). Vraća true ako je uspjelo. U igri (ne Map Editor) troši resurse prema BuildCosts.
    func placeSelectedObjectAt(row: Int, col: Int, playSound: Bool = true) -> Bool {
        guard !isGamePaused else { return false }
        placementError = nil
        buildShortage = nil
        if isSandboxAIPlaying {
            placementError = "AI lord igra ovu partiju."
            return false
        }
        placementDebugLog("GameState.placeSelectedObjectAt row=\(row) col=\(col) selected=\(selectedPlacementObjectId ?? "nil")")
        guard let objectId = selectedPlacementObjectId else {
            let msg = "Nije odabran objekt za postavljanje. Prvo odaberi Zid (Dvor → Zid)."
            placementError = msg
            placementDebugLog("FAIL no selected object")
            return false
        }
        if !isMapEditorMode, WallParent.isWall(objectId: objectId), !WallBuildConditions.wallBuildConditionsMet(gameState: self, objectId: objectId, cells: [(row, col)]) {
            placementDebugLog("FAIL wall build conditions not met row=\(row) col=\(col)")
            return false
        }
        // Ljestve: 1 daska, isključivo na zid (ne zauzimaju novu ćeliju).
        if objectId == Ladder.objectId {
            return placeLadderOnWall(row: row, col: col, playSound: playSound)
        }
        let price: Price
        if objectId == Steps.objectId {
            guard let wall = WallClimbRules.adjacentWall(row: row, col: col, map: activeMap) else {
                placementError = "Stepenice počinju samo od zida (veliki ili mali)."
                return false
            }
            price = WallClimbRules.stepsPrice(wallObjectId: wall.objectId)
        } else {
            price = PriceList.price(for: objectId)
        }
        if !isMapEditorMode, !canAfford(price) {
            presentBuildShortage(objectId: objectId, price: price)
            return false
        }
        let obj = ObjectCatalog.shared.object(id: objectId)
        guard let baseSize = BuildRules.placementSize(
            objectId: objectId,
            row: row,
            col: col,
            map: activeMap,
            catalogWidth: obj?.size.width ?? 1,
            catalogHeight: obj?.size.height ?? 1
        ) else {
            let msg = BuildRules.isLivestock(objectId)
                ? "Životinjska farma: tor na zelenom (tlo / plodna) ili štala na ravnoj podlozi."
                : "Ne može se staviti ovdje."
            placementError = msg
            placementDebugLog("FAIL no footprint object=\(objectId) row=\(row) col=\(col)")
            return false
        }
        let rotQ = PlacementRotation.isAllowed(objectId: objectId) ? placementRotationQuarters : 0
        let size = PlacementRotation.size(width: baseSize.width, height: baseSize.height, quarters: rotQ)
        let width = size.width
        let height = size.height
        placementDebugLog("object=\(objectId) size=\(width)x\(height) rot=\(rotQ)")
        if let reason = buildRuleViolation(objectId: objectId, row: row, col: col, width: width, height: height) {
            placementError = reason
            placementDebugLog("FAIL build rule object=\(objectId) row=\(row) col=\(col): \(reason)")
            return false
        }
        let owner = isMapEditorMode ? nil : playerSeat?.id
        guard let placed = activeMap.place(
            objectId: objectId,
            width: width,
            height: height,
            atRow: row,
            col: col,
            ownerId: owner,
            rotationQuarters: rotQ,
            publish: publishesPlacementLive
        ) else {
            let msg = "Ne može se staviti na (\(row), \(col)) – ćelija zauzeta ili izvan mape \(activeMap.displayDimensionString)."
            placementError = msg
            placementDebugLog("FAIL map.place returned nil object=\(objectId) row=\(row) col=\(col)")
            return false
        }
        if !isMapEditorMode {
            pay(price)
            if objectId == Carriage.objectId { ensureTransportLine(for: placed) }
        }
        noteBuildingBorn(placed.id)
        if objectId == Steps.objectId,
           let wall = WallClimbRules.adjacentWall(row: row, col: col, map: activeMap) {
            var state = buildingStates[placed.id] ?? BuildingState()
            state.climbStepCount = WallClimbRules.stepCount(forWall: wall.objectId)
            state.climbStepIndex = 0
            buildingStates[placed.id] = state
        }
        if objectId == Spring.objectId {
            var state = buildingStates[placed.id] ?? BuildingState()
            state.springFlow = UndergroundTerrain.defaultSpringFlow
            buildingStates[placed.id] = state
            syncUndergroundWaterOccupation(at: placed.coveredCoordinates())
        }
        if publishesPlacementLive {
            placementsVersion += 1
            objectWillChange.send()
        }
        if playSound && playPlacementSound {
            AudioManager.shared.playSound(named: "place", volume: effectiveSoundsVolume)
        }
        placementDebugLog("SUCCESS object=\(objectId) row=\(row) col=\(col)")
        if !isMapEditorMode, StorageKind.of(buildingId: objectId) != nil {
            ensureWarehouseLayout(for: placed)
            // Smočnica / oružarnica / štala: skladištar da se hrana odmah može slagati.
            // Lager skladištara igrač zapošljava ručno (tlocrt polja).
            if objectId != Lager.objectId {
                hireWarehouseKeeper(storeId: placed.id)
            }
            tryDeliverFrontSupply()
            presentNextSupplyIfNeeded()
        }
        if !isMapEditorMode {
            let name = ObjectCatalog.shared.object(id: objectId)?.name ?? objectId
            MatchHistoryStore.shared.noteBuild(from: self, name: name, objectId: objectId, row: row, col: col)
            profileBuildingsPlaced += 1
        }
        return true
    }

    /// Ljestve: 1 drvo, na zidu (klik na zid ili ćeliju uz zid).
    @discardableResult
    func placeLadderOnWall(row: Int, col: Int, playSound: Bool = true) -> Bool {
        guard let wall = WallClimbRules.wallForLadder(row: row, col: col, map: activeMap) else {
            placementError = "Ljestve idu isključivo na zid (klikni na zid)."
            return false
        }
        var state = buildingStates[wall.id] ?? BuildingState()
        if state.hasLadder {
            placementError = "Na tom zidu već stoje ljestve."
            return false
        }
        let price = WallClimbRules.ladderPrice
        if !isMapEditorMode, !canAfford(price) {
            presentBuildShortage(objectId: Ladder.objectId, price: price)
            return false
        }
        if !isMapEditorMode { pay(price) }
        state.hasLadder = true
        buildingStates[wall.id] = state
        if publishesPlacementLive {
            placementsVersion += 1
            objectWillChange.send()
        }
        if playSound && playPlacementSound {
            AudioManager.shared.playSound(named: "place", volume: effectiveSoundsVolume)
        }
        bumpPeoplePathVersion()
        placementDebugLog("SUCCESS ladder on wall id=\(wall.id) row=\(wall.row) col=\(wall.col)")
        return true
    }

    /// Niz stepenica od zida do tla (jedna skala po ćeliji).
    @discardableResult
    func placeStairsRun(cells: [(Int, Int)], playSound: Bool = true) -> Bool {
        guard let first = cells.first,
              let wall = WallClimbRules.adjacentWall(row: first.0, col: first.1, map: activeMap) else {
            placementError = "Stepenice počinju samo od zida (veliki ili mali)."
            return false
        }
        let total = cells.count
        let price = Price(stone: total)
        if !isMapEditorMode, !canAfford(price) {
            presentBuildShortage(objectId: Steps.objectId, price: price)
            return false
        }
        var placed = 0
        withPlacementBatch {
            for (index, cell) in cells.enumerated() {
                let (row, col) = cell
                if let reason = buildRuleViolation(objectId: Steps.objectId, row: row, col: col, width: 1, height: 1) {
                    if placed == 0 { placementError = reason }
                    break
                }
                let owner = isMapEditorMode ? nil : playerSeat?.id
                guard let p = activeMap.place(
                    objectId: Steps.objectId,
                    width: 1,
                    height: 1,
                    atRow: row,
                    col: col,
                    ownerId: owner,
                    publish: false
                ) else {
                    if placed == 0 {
                        placementError = "Ne može se staviti stepenice na (\(row), \(col))."
                    }
                    break
                }
                noteBuildingBorn(p.id)
                var state = BuildingState()
                state.climbStepCount = total
                state.climbStepIndex = index
                buildingStates[p.id] = state
                placed += 1
            }
        }
        guard placed > 0 else { return false }
        if !isMapEditorMode {
            pay(Price(stone: placed))
        }
        bumpPeoplePathVersion()
        if playSound && playPlacementSound {
            AudioManager.shared.playSound(named: "place", volume: effectiveSoundsVolume)
        }
        placementDebugLog("SUCCESS stairs run count=\(placed) from wall=\(wall.objectId)")
        return true
    }

    /// Vlasnik ruši građevinu: radnik se oslobađa i vraća vatri, stanje građevine nestaje.
    func demolishPlacement(id: String) {
        guard let (layer, placement) = locatePlacement(id: id) else { return }
        guard placement.objectId != Spring.objectId else {
            placementError = "Izvor se ne može ukloniti; možeš samo namjestiti protok."
            objectWillChange.send()
            return
        }
        if !isMapEditorMode {
            let name = ObjectCatalog.shared.object(id: placement.objectId)?.name ?? placement.objectId
            LivePartyLog.shared.noteDemolish(from: self, name: name, row: placement.row, col: placement.col)
        }
        releaseWorker(of: id)
        (layer == .surface ? gameMap : undergroundMap).removePlacement(id: id)
        buildingStates[id] = nil
        transformerTicksAccumulated[id] = nil
        if placement.objectId == Carriage.objectId || transportLines[id] != nil { removeTransportLine(depotId: id) }
        warehouseLayouts[id] = nil
        if editingWarehouseRoute?.storeId == id { editingWarehouseRoute = nil }
        if inspectedPlacementId == id {
            inspectedPlacementId = nil
            inspectedBuildingTitle = nil
        }
        placementsVersion += 1
        refreshBuildingAlerts()
        objectWillChange.send()
    }

    /// Ukloni placement koji pokriva danu koordinatu (Map Editor – alat za brisanje).
    func removePlacement(at coordinate: MapCoordinate) {
        guard let p = activeMap.placement(at: coordinate) else { return }
        guard p.objectId != Spring.objectId else {
            placementError = "Izvor se ne može ukloniti; možeš samo namjestiti protok."
            objectWillChange.send()
            return
        }
        activeMap.removePlacement(id: p.id)
        placementsVersion += 1
        objectWillChange.send()
    }

    /// Makni biljke koje više ne stoje na svom staništu nakon bojanja terena.
    private func clearPlantTrees(at coordinate: MapCoordinate) {
        let ids = gameMap.removePlantTrees(at: coordinate, publish: false)
        guard !ids.isEmpty else { return }
        for id in ids { buildingStates[id] = nil }
        placementsVersion += 1
    }

    func notePlacementsChanged() {
        placementsVersion += 1
        objectWillChange.send()
    }

    /// Jedan production tick: proizvođači dodaju na stockpile; transformeri (pivovara, krčma, hotel) nakon vremena uzimaju input i dodaju output.
    func tickProduction() {
        guard !isGamePaused, !isMapEditorMode, isLevelReady, !isShowingMainMenu else { return }
        tickPeople()
        tickAILords()
        tickFood()
        tickHappiness()
        tickBuildings()
        tickTransport()
        for (_, placement) in mapLogic.allPlacements where !WorkCycleCatalog.isWorkplace(placement.objectId) {
            guard !placement.isDestroyed, let faction = owner(of: placement) else { continue }
            let behavior = ObjectBehaviorRegistry.behavior(for: placement.objectId)
            let inputs = behavior.consumptionPerTick.goods
            let outputs = behavior.productionPerTick.goods

            if behavior.isCraftTransformer {
                let acc = (transformerTicksAccumulated[placement.id] ?? 0) + 1
                transformerTicksAccumulated[placement.id] = acc
                if acc >= behavior.craftDurationTicks, inputs.allSatisfy({ goodAmount($0.key, of: faction) >= $0.value }) {
                    for (good, amount) in inputs { addGood(good, -amount, to: faction) }
                    for (good, amount) in outputs { addGood(good, amount, to: faction) }
                    transformerTicksAccumulated[placement.id] = 0
                }
            } else {
                for (good, amount) in outputs { addGood(good, amount, to: faction) }
            }
        }
    }
}

// MARK: - Map Editor
/// Slot za spremanje/učitavanje mape u Map Editoru (solo, dual, …).
enum MapEditorSlot: String, CaseIterable, Identifiable {
    case solo
    case dual
    case trio
    case quatro
    case five
    case six

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .solo: return "Solo"
        case .dual: return "Dual"
        case .trio: return "Trio"
        case .quatro: return "Quatro"
        case .five: return "5"
        case .six: return "6"
        }
    }

    var fileName: String { "map_editor_\(rawValue).json" }

    /// Slot kataloga prema broju početnih pozicija (dvoraca).
    static func fromStartCount(_ count: Int) -> MapEditorSlot {
        switch min(GameMap.maxLordStarts, max(1, count)) {
        case 1: return .solo
        case 2: return .dual
        case 3: return .trio
        case 4: return .quatro
        case 5: return .five
        default: return .six
        }
    }
}

extension GameState {
    /// Kreira mapu na pozadinskom threadu (igra ne zastaje), sprema je u Maps/side×side/ i otvori Map Editor. Na main thread pozove completion(success).
    /// `generation == nil` → prazna mapa od nule; inače proceduralni teren po sliderima.
    func createMapAndOpenEditor(
        name: String,
        side: Int,
        generation: MapGenerationParams? = nil,
        completion: @escaping (Bool) -> Void
    ) {
        let label = generation == nil ? "Kreiranje prazne mape" : "Generiranje mape"
        levelLoadingMessage = "\(label)…"
        let slot = generation?.catalogSlot ?? .solo
        MapGenerator.createAndSaveMapAsync(name: name, side: side, slot: slot, generation: generation) { [weak self] newMap in
            guard let self = self, let newMap = newMap else { completion(false); return }
            self.gameMap = newMap
            self.mapEditorCurrentSlot = slot
            self.mapEditorMapName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            self.mapEditorCreatedDate = Date()
            self.mapEditorState = MapEditorState()
            self.bindMapEditorStateChanges()
            self.mapEditorSceneVersion += 1
            self.selectedPlacementObjectId = nil
            self.syncGameModeKindFromMap()
            self.isShowingMainMenu = false
            self.isMapEditorMode = true
            self.isLevelReady = false
            self.levelLoadingMessage = "Učitavanje mape (\(newMap.displayDimensionString))…"
            self.objectWillChange.send()
            completion(true)
        }
    }

    /// Otvori Map Editor s postojećom mapom zadane veličine (npr. nakon učitavanja). Ne kreira novu datoteku.
    func openMapEditor(withPreset preset: MapSizePreset) {
        setMapSize(preset)
        mapEditorCurrentSlot = .solo
        mapEditorState = MapEditorState()
        bindMapEditorStateChanges()
        selectedPlacementObjectId = nil
        isShowingMainMenu = false
        isMapEditorMode = true
        isLevelReady = false
        levelLoadingMessage = "Učitavanje mape (\(gameMap.displayDimensionString))…"
        _ = saveEditorMap(toSlot: .solo)
    }

    /// Otvori Map Editor nakon učitavanja mape (mapa je već postavljena). Generira editor-only stanje i veže na mapu.
    func openMapEditorAfterLoad() {
        mapEditorState = MapEditorState()
        bindMapEditorStateChanges()
        selectedPlacementObjectId = nil
        isShowingMainMenu = false
        isMapEditorMode = true
        isLevelReady = false
        levelLoadingMessage = "Učitavanje mape (\(gameMap.displayDimensionString))…"
    }

    /// Zatvori Map Editor i vrati se na izbornik. Auto-spremi pa očisti editor-only stanje.
    func closeMapEditor() {
        editorMapAutoSaveWorkItem?.cancel()
        editorMapAutoSaveWorkItem = nil
        if isMapEditorMode {
            _ = saveEditorMap()
        }
        mapEditorStateCancellable?.cancel()
        mapEditorStateCancellable = nil
        mapEditorState?.clear()
        mapEditorState = nil
        isMapEditorMode = false
        isShowingMainMenu = true
    }

    /// Tiho spremi mapu ~2 s nakon zadnje izmjene (Map Editor). Ne dira SwiftUI.
    private func scheduleEditorMapAutoSave() {
        guard isMapEditorMode else { return }
        let name = mapEditorMapName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        editorMapAutoSaveWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isMapEditorMode else { return }
            _ = self.saveEditorMap()
        }
        editorMapAutoSaveWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: work)
    }

    /// Postoji li već datoteka mape s tim imenom za trenutnu veličinu / slot.
    func editorMapFileExists(named name: String, slot: MapEditorSlot? = nil) -> Bool {
        let targetSlot = slot ?? mapEditorCurrentSlot ?? .solo
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let fileName = MapStorage.fileName(forMapName: trimmed, slotFallback: targetSlot)
        guard let url = MapStorage.fileURL(rows: gameMap.rows, cols: gameMap.cols, fileName: fileName) else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    /// Ručno spremi mapu pod danim imenom (postavlja `mapEditorMapName`).
    func saveEditorMap(named name: String, toSlot slot: MapEditorSlot? = nil) -> (success: Bool, errorMessage: String?) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return (false, "Unesite naziv mape.") }
        mapEditorMapName = trimmed
        return saveEditorMap(toSlot: slot)
    }

    /// Spremi trenutnu mapu u slot (Maps/200x200/, …) preko MapFileManager. Sprema samo unutar projekta. Vraća (uspjeh, poruka greške za prikaz).
    func saveEditorMap(toSlot slot: MapEditorSlot? = nil) -> (success: Bool, errorMessage: String?) {
        syncGameModeKindFromMap()
        let inferredSlot = MapEditorSlot.fromStartCount(gameMap.orderedLordStarts.count)
        let targetSlot = slot ?? mapEditorCurrentSlot ?? inferredSlot
        mapEditorCurrentSlot = targetSlot
        let name = mapEditorMapName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return (false, "Unesite naziv mape.") }
        MapStorage.createSizeFoldersIfNeeded()
        guard MapStorage.isMapsRootInProject() else {
            FeudalismLog.log("Save map: ODBIJENO – mape se moraju spremati u projekt. Trenutni Maps root=\(MapStorage.mapsRootPath()). Postavite Working Directory = $(PROJECT_DIR).")
            return (false, "Mape se moraju spremati unutar projekta. Postavite Xcode → Edit Scheme → Run → Options → Working Directory = $(PROJECT_DIR).")
        }
        let fileName = MapStorage.fileName(forMapName: name, slotFallback: targetSlot)
        let vertexHeightsDouble = gameMap.vertexHeights.isEmpty ? nil : Dictionary(uniqueKeysWithValues: gameMap.vertexHeights.map { ($0.key, Double($0.value)) })
        let data = MapEditorSaveData(
            mapName: name,
            rows: gameMap.rows,
            cols: gameMap.cols,
            placements: gameMap.placements,
            cells: gameMap.cells,
            createdDate: mapEditorCreatedDate ?? Date(),
            originOffsetX: Double(gameMap.originOffsetX),
            originOffsetZ: Double(gameMap.originOffsetZ),
            vertexHeights: vertexHeightsDouble,
            vertexOffsets: MapEditorSaveData.encodeOffsets(gameMap.vertexOffsets),
            lordStarts: MapEditorSaveData.encodeLordStarts(gameMap.lordStarts),
            undergroundPlacements: savedUndergroundPlacements,
            undergroundVertexHeights: savedUndergroundVertexHeights,
            seaPolygons: gameMap.seaPolygons.isEmpty ? nil : gameMap.seaPolygons
        )
        guard let fileURL = MapStorage.fileURL(rows: gameMap.rows, cols: gameMap.cols, fileName: fileName) else {
            let side = gameMap.rows * MapScale.smallCellsPerObjectCubeSide
            return (false, "Nije moguće odrediti putanju za spremanje. Veličina mape \(gameMap.displayDimensionString) možda nije dopuštena (200, 400, 600, 800, 1000). Putanja: \(MapStorage.mapsRootPath())")
        }
        let (saved, saveError) = MapFileManager.save(data: data, to: fileURL)
        FeudalismLog.log("Save map: success=\(saved), error=\(saveError ?? "—"), path=\(fileURL.path), mapsInProject=\(MapStorage.isMapsRootInProject())")
        guard saved else { return (false, saveError ?? "Spremanje nije uspjelo.") }
        if let rel = MapStorage.relativePath(rows: gameMap.rows, cols: gameMap.cols, fileName: fileName) {
            let category = MapSizeCategory.from(rows: gameMap.rows, cols: gameMap.cols)
            let modeTags = GameModeKind.allowed(forLordStartCount: max(1, gameMap.orderedLordStarts.count)).map(\.catalogTag)
            let entry = MapCatalogEntry(
                path: rel,
                rows: gameMap.rows,
                cols: gameMap.cols,
                slot: targetSlot.rawValue,
                displayName: name,
                sizeCategory: category.rawValue,
                suggestedPlayers: targetSlot.defaultSuggestedPlayers,
                tags: Array(Set(targetSlot.defaultTags + modeTags)).sorted()
            )
            MapCatalog.addOrUpdate(entry: entry)
        }
        return (true, nil)
    }

    /// Učitaj mapu iz kataloškog unosa preko MapFileManager. Vraća true ako je uspjelo.
    func loadEditorMap(entry: MapCatalogEntry) -> Bool {
        guard let root = MapStorage.mapsRoot() else { return false }
        let fileURL = root.appendingPathComponent(entry.path)
        guard let data = MapFileManager.load(from: fileURL) else { return false }
        applyLoadedMapData(data)
        mapEditorCurrentSlot = MapEditorSlot(rawValue: entry.slot) ?? MapEditorSlot.fromStartCount(gameMap.orderedLordStarts.count)
        mapEditorMapName = data.mapName
        mapEditorCreatedDate = data.createdDate
        mapEditorSceneVersion += 1
        syncGameModeKindFromMap()
        objectWillChange.send()
        return true
    }

    /// Učitaj mapu iz danog slota i veličine: prvo iz kataloga (prvi unos za slot i dimenzije), inače legacy datoteka slot.fileName.
    func loadEditorMap(fromSlot slot: MapEditorSlot, rows: Int, cols: Int) -> Bool {
        let fromCatalog = MapCatalog.entries(forSlot: slot).first { $0.rows == rows && $0.cols == cols }
        if let entry = fromCatalog { return loadEditorMap(entry: entry) }
        guard let fileURL = MapStorage.fileURL(rows: rows, cols: cols, fileName: slot.fileName) else { return false }
        guard let data = MapFileManager.load(from: fileURL) else { return false }
        applyLoadedMapData(data)
        mapEditorCurrentSlot = slot
        mapEditorMapName = data.mapName
        mapEditorCreatedDate = data.createdDate
        mapEditorSceneVersion += 1
        objectWillChange.send()
        return true
    }

    /// Primijeni učitane podatke na gameMap (koristi Map Editor nakon load).
    private func applyLoadedMapData(_ data: MapEditorSaveData) {
        let newMap = GameMap(rows: data.rows, cols: data.cols)
        newMap.replacePlacements(data.placements)
        if let cells = data.cells { newMap.replaceCells(cells) }
        if let vh = data.vertexHeights { newMap.replaceVertexHeights(Dictionary(uniqueKeysWithValues: vh.map { ($0.key, CGFloat($0.value)) })) }
        newMap.replaceVertexOffsets(data.vertexOffsetPoints)
        newMap.replaceLordStarts(data.lordStartSlots)
        newMap.originOffsetX = CGFloat(data.originOffsetX ?? 0)
        newMap.originOffsetZ = CGFloat(data.originOffsetZ ?? 0)
        if let polys = data.seaPolygons { newMap.setSeaPolygons(polys) }
        gameMap = newMap
        applyUndergroundLayer(from: data)
    }

    /// Učitaj prvu dostupnu mapu za dani slot (bilo koja veličina iz kataloga). Vraća true ako je uspjelo.
    func loadEditorMap(fromSlot slot: MapEditorSlot) -> Bool {
        guard let first = MapCatalog.entries(forSlot: slot).first else { return false }
        return loadEditorMap(entry: first)
    }

    /// Postoji li barem jedna spremljena mapa za dani slot (bilo koja veličina)?
    func hasEditorMap(inSlot slot: MapEditorSlot) -> Bool {
        MapCatalog.hasAnyMap(forSlot: slot)
    }

    /// Map Editor: obriši datoteku mape i unos iz kataloga. Vraća true ako je unos uklonjen iz kataloga.
    func deleteEditorMap(entry: MapCatalogEntry) -> Bool {
        if let root = MapStorage.mapsRoot() {
            let fileURL = root.appendingPathComponent(entry.path)
            try? FileManager.default.removeItem(at: fileURL)
        }
        MapCatalog.remove(path: entry.path)
        objectWillChange.send()
        return true
    }

    /// Map Editor: preimenuj mapu (nova datoteka, brisanje stare, ažuriranje kataloga). Vraća (uspjeh, poruka greške).
    func renameEditorMap(entry: MapCatalogEntry, newName: String) -> (success: Bool, errorMessage: String?) {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return (false, "Unesite naziv mape.") }
        guard let root = MapStorage.mapsRoot() else { return (false, "Mape nisu dostupne.") }
        let fileURL = root.appendingPathComponent(entry.path)
        guard let data = MapFileManager.load(from: fileURL) else { return (false, "Učitavanje mape nije uspjelo.") }
        let slot = MapEditorSlot(rawValue: entry.slot) ?? .solo
        let fileName = MapStorage.fileName(forMapName: name, slotFallback: slot)
        guard let newURL = MapStorage.fileURL(rows: data.rows, cols: data.cols, fileName: fileName) else {
            return (false, "Neispravna veličina mape.")
        }
        let newData = MapEditorSaveData(
            mapName: name,
            rows: data.rows,
            cols: data.cols,
            placements: data.placements,
            cells: data.cells,
            createdDate: data.createdDate,
            originOffsetX: data.originOffsetX,
            originOffsetZ: data.originOffsetZ,
            vertexHeights: data.vertexHeights,
            vertexOffsets: data.vertexOffsets,
            lordStarts: data.lordStarts,
            undergroundPlacements: data.undergroundPlacements,
            undergroundVertexHeights: data.undergroundVertexHeights
        )
        let (saved, saveError) = MapFileManager.save(data: newData, to: newURL)
        guard saved else { return (false, saveError ?? "Spremanje nije uspjelo.") }
        if let rel = MapStorage.relativePath(rows: data.rows, cols: data.cols, fileName: fileName) {
            let category = MapSizeCategory.from(rows: data.rows, cols: data.cols)
            let newEntry = MapCatalogEntry(path: rel, rows: data.rows, cols: data.cols, slot: entry.slot, displayName: name, sizeCategory: category.rawValue, suggestedPlayers: entry.suggestedPlayers, tags: entry.tags)
            MapCatalog.addOrUpdate(entry: newEntry)
        }
        try? FileManager.default.removeItem(at: fileURL)
        MapCatalog.remove(path: entry.path)
        objectWillChange.send()
        return (true, nil)
    }

    /// Map Editor: obriši sve objekte s mape (izvori ostaju – nepromjenjivi).
    func clearEditorMap() {
        let springs = gameMap.placements.filter { $0.objectId == Spring.objectId }
        gameMap.replacePlacements(springs)
        undergroundMap.replacePlacements(undergroundMap.placements.filter { $0.objectId == Spring.objectId })
        syncUndergroundWaterOccupation()
        placementsVersion += 1
        objectWillChange.send()
    }
}

// MARK: - Terrain elevation (Map Editor – alat Teren)
enum TerrainToolOption: String, CaseIterable {
    case raise1 = "Podigni za 1"
    case raise5 = "Podigni za 5"
    case raise10 = "Podigni za 10"
    case lower1 = "Spusti za 1"
    case lower5 = "Spusti za 5"
    case lower10 = "Spusti za 10"
    case flatten = "Izravnaj"

    var systemImage: String {
        switch self {
        case .raise1, .raise5, .raise10: return "arrow.up.circle.fill"
        case .lower1, .lower5, .lower10: return "arrow.down.circle.fill"
        case .flatten: return "rectangle.compress.vertical"
        }
    }

    /// Broj na ikoni (metri); nil za izravnaj.
    var badge: String? {
        switch self {
        case .raise1, .lower1: return "1"
        case .raise5, .lower5: return "5"
        case .raise10, .lower10: return "10"
        case .flatten: return nil
        }
    }

    /// Promjena visine u metrima; nil = izravnaj.
    var heightDelta: CGFloat? {
        let step = MapScale.worldUnitsPerElevationStep
        switch self {
        case .raise1: return step
        case .raise5: return 5 * step
        case .raise10: return 10 * step
        case .lower1: return -step
        case .lower5: return -5 * step
        case .lower10: return -10 * step
        case .flatten: return nil
        }
    }
}

/// Što četkica u map editoru (kategorija Teren) radi na kliknutim ćelijama.
enum MapEditorPaintMode: String, CaseIterable, Identifiable {
    case visina = "Visina"
    case teren = "Teren"
    case podloge = "Podloge"
    case naslage = "Naslage"
    case gradnja = "Gradnja"
    case kretanje = "Kretanje"
    case precizno = "Precizno"

    var id: String { rawValue }
}

/// Podloga tla: zelena zemlja za farme, kamena ruda, željezna ruda; vode su u kategoriji Vode.
enum PadBrush: String, CaseIterable, Identifiable {
    case trava = "Trava"
    case plodna = "Zelena zemlja"
    case kamen = "Kamena ruda"
    case zeljezo = "Željezna ruda"
    case rijeka = "Rijeka"
    case more = "More"
    case pijesak = "Pijesak"
    case obicno = "Obično tlo"
    case mocvara = "Močvara"
    case jezero = "Jezero"
    case obrisi = "Obriši"

    var id: String { rawValue }

    /// Podloge u panelu Teren (bez voda).
    static var landPads: [PadBrush] {
        [.trava, .plodna, .kamen, .zeljezo, .pijesak, .obicno, .obrisi]
    }

    /// Podloge u panelu Vode.
    static var waterPads: [PadBrush] {
        [.rijeka, .more, .mocvara, .jezero]
    }

    var isWater: Bool { Self.waterPads.contains(self) }

    /// Linijski nacrt (točke, mid-split, krivulja, širina) — sve osim mora.
    var usesWaterPathDraft: Bool {
        self == .rijeka || self == .jezero || self == .mocvara
    }

    /// SF Symbol za kategoriju Vode.
    var waterSystemImage: String? {
        switch self {
        case .rijeka: return "water.waves"
        case .more: return "drop.fill"
        case .mocvara: return "leaf.fill"
        case .jezero: return "circle.bottomhalf.filled"
        default: return nil
        }
    }
}

/// Naslaga koju četkica postavlja (ili briše).
enum DepositBrush: String, CaseIterable, Identifiable {
    case nema = "Bez naslage"
    case kamen = "Kamen"
    case zeljezo = "Željezo"

    var id: String { rawValue }

    var resource: ResourceType? {
        switch self {
        case .nema: return nil
        case .kamen: return .stone
        case .zeljezo: return .iron
        }
    }
}

/// Četkica terena: kvadrat 1×1, 3×3, 5×5, 7×7. Stranica = 2*radius+1.
enum TerrainBrushOption: String, CaseIterable {
    case size1
    case size3
    case size5
    case size7

    var radius: Int {
        switch self {
        case .size1: return 0
        case .size3: return 1
        case .size5: return 2
        case .size7: return 3
        }
    }

    var isSquare: Bool { true }

    var displayLabel: String {
        switch self {
        case .size1: return "1×1"
        case .size3: return "3×3"
        case .size5: return "5×5"
        case .size7: return "7×7"
        }
    }
}

extension GameState {
    /// Ćelije pod četkicom oko (centerRow, centerCol), samo unutar mape.
    func brushCoordinates(centerRow: Int, centerCol: Int, brushOption: TerrainBrushOption) -> [MapCoordinate] {
        let r = brushOption.radius
        var result: [MapCoordinate] = []
        for dr in -r...r {
            for dc in -r...r {
                if !brushOption.isSquare, dr * dr + dc * dc > r * r { continue }
                let coord = MapCoordinate(row: centerRow + dr, col: centerCol + dc)
                if gameMap.isValid(coord) { result.append(coord) }
            }
        }
        return result
    }

    /// Visina terena (četke) zasad se mijenja samo na nadzemlju; podzemlje počinje 100 % popunjeno (visina 10).
    private var canEditSurfaceTerrain: Bool { isMapEditorMode && !isUndergroundView }

    /// Podigni / spusti / izravnaj ćelije: mijenjaju se kutovi ploča (teren se crta iz njih) i visina ćelija.
    private func applyElevation(to coords: [MapCoordinate], tool: TerrainToolOption, flattenTo: CGFloat) {
        guard canEditSurfaceTerrain, !coords.isEmpty else { return }
        var vertices: Set<MapCoordinate> = []
        for coord in coords {
            for dr in 0...1 {
                for dc in 0...1 {
                    vertices.insert(MapCoordinate(row: coord.row + dr, col: coord.col + dc))
                }
            }
        }
        for v in vertices {
            let current = gameMap.vertexHeightAt(vertexRow: v.row, vertexCol: v.col)
            let value = tool.heightDelta.map { current + $0 } ?? flattenTo
            gameMap.setVertexHeight(vertexRow: v.row, vertexCol: v.col, value)
        }
        for coord in coords {
            if tool == .flatten {
                gameMap.setCenterPoint(row: coord.row, col: coord.col, nil)
            } else if let center = gameMap.cell(at: coord)?.center, let delta = tool.heightDelta {
                gameMap.setCenterPoint(row: coord.row, col: coord.col, CellCenterPoint(dx: center.dx, dz: center.dz, height: center.height + delta))
            }
            let corners = gameMap.surface(row: coord.row, col: coord.col).corners
            gameMap.setHeight(at: coord, corners.map(\.height).reduce(0, +) / 4)
        }
        objectWillChange.send()
    }

    /// Primijeni alat za teren na ćelije oko (centerRow, centerCol).
    func applyTerrainElevation(centerRow: Int, centerCol: Int, tool: TerrainToolOption, brushOption: TerrainBrushOption) {
        let coords = brushCoordinates(centerRow: centerRow, centerCol: centerCol, brushOption: brushOption)
        let target = gameMap.surface(row: centerRow, col: centerCol).center.height
        applyElevation(to: coords, tool: tool, flattenTo: target)
    }

    /// Primijeni alat za teren samo na označene ćelije (Map Editor – mod „Odabir ćelija”).
    func applyTerrainElevationToSelectedCells(tool: TerrainToolOption) {
        guard let editorState = mapEditorState, let first = editorState.selectedCells.first else { return }
        let target = gameMap.surface(row: first.row, col: first.col).center.height
        applyElevation(to: Array(editorState.selectedCells), tool: tool, flattenTo: target)
    }

    /// Primijeni elevaciju na zadani skup ćelija (npr. click-drag pravokutnik).
    func applyTerrainElevation(to coords: [MapCoordinate], tool: TerrainToolOption) {
        guard let first = coords.first else { return }
        let target = gameMap.surface(row: first.row, col: first.col).center.height
        applyElevation(to: coords, tool: tool, flattenTo: target)
    }

    /// Oboji teren (pustinja, plodna, put, …) pod četkicom.
    func paintSurface(centerRow: Int, centerCol: Int, brushOption: TerrainBrushOption, surface: PovrsinaType) {
        guard canEditSurfaceTerrain else { return }
        let coords = brushCoordinates(centerRow: centerRow, centerCol: centerCol, brushOption: brushOption)
        for coord in coords {
            gameMap.setSurface(at: coord, surface)
            clearPlantTrees(at: coord)
        }
        syncUndergroundWaterOccupation(at: coords)
        bumpEditorCellsVersion()
    }

    /// Podloga: plodno tlo, kamena ruda ili željezna ruda.
    func paintPad(centerRow: Int, centerCol: Int, brushOption: TerrainBrushOption, pad: PadBrush) {
        guard canEditSurfaceTerrain else { return }
        let coords = brushCoordinates(centerRow: centerRow, centerCol: centerCol, brushOption: brushOption)
        for coord in coords {
            paintPad(at: coord, pad: pad)
        }
        syncUndergroundWaterOccupation(at: coords)
        bumpEditorCellsVersion()
    }

    /// Postavi ili obriši naslagu (kamen, željezo) pod četkicom.
    func paintDeposit(centerRow: Int, centerCol: Int, brushOption: TerrainBrushOption, deposit: DepositBrush) {
        guard canEditSurfaceTerrain else { return }
        for coord in brushCoordinates(centerRow: centerRow, centerCol: centerCol, brushOption: brushOption) {
            gameMap.setDeposit(at: coord, deposit.resource)
        }
        bumpEditorCellsVersion()
    }

    /// Dozvoli ili zabrani gradnju na ćelijama pod četkicom.
    func paintBuildable(centerRow: Int, centerCol: Int, brushOption: TerrainBrushOption, buildable: Bool) {
        guard canEditSurfaceTerrain else { return }
        for coord in brushCoordinates(centerRow: centerRow, centerCol: centerCol, brushOption: brushOption) {
            gameMap.setBuildable(at: coord, buildable)
        }
        bumpEditorCellsVersion()
    }

    /// Postavi indeks kretanja pod četkicom.
    func paintMovementIndex(centerRow: Int, centerCol: Int, brushOption: TerrainBrushOption, index: Double) {
        guard canEditSurfaceTerrain else { return }
        for coord in brushCoordinates(centerRow: centerRow, centerCol: centerCol, brushOption: brushOption) {
            gameMap.setMovementIndex(at: coord, index)
        }
        bumpEditorCellsVersion()
    }

    /// Precizno: točka ploče (0–3 kutovi: gornji lijevi, gornji desni, donji desni, donji lijevi; 4 = sredina).
    func nudgeSurfacePoint(row: Int, col: Int, point: Int, dx: CGFloat = 0, dz: CGFloat = 0, dHeight: CGFloat = 0) {
        guard canEditSurfaceTerrain, gameMap.isValid(MapCoordinate(row: row, col: col)) else { return }
        if point == 4 {
            let current = gameMap.surface(row: row, col: col).center
            gameMap.setCenterPoint(row: row, col: col, CellCenterPoint(
                dx: current.x - CGFloat(col) - 0.5 + dx,
                dz: current.z - CGFloat(row) - 0.5 + dz,
                height: current.height + dHeight
            ))
        } else {
            let corners = [(row, col), (row, col + 1), (row + 1, col + 1), (row + 1, col)]
            guard corners.indices.contains(point) else { return }
            let (vr, vc) = corners[point]
            if dHeight != 0 {
                let h = gameMap.vertexHeightAt(vertexRow: vr, vertexCol: vc)
                gameMap.setVertexHeight(vertexRow: vr, vertexCol: vc, h + dHeight)
            }
            if dx != 0 || dz != 0 {
                let o = gameMap.vertexOffset(vertexRow: vr, vertexCol: vc)
                gameMap.setVertexOffset(vertexRow: vr, vertexCol: vc, CGPoint(x: o.x + dx, y: o.y + dz))
            }
        }
        objectWillChange.send()
    }

    /// Vrati sredinu ploče na automatsku i makni pomake kutova te ćelije.
    func resetSurfacePoints(row: Int, col: Int) {
        guard canEditSurfaceTerrain else { return }
        gameMap.setCenterPoint(row: row, col: col, nil)
        for (vr, vc) in [(row, col), (row, col + 1), (row + 1, col + 1), (row + 1, col)] {
            gameMap.setVertexOffset(vertexRow: vr, vertexCol: vc, .zero)
        }
        objectWillChange.send()
    }

    /// Postavi visinu svih označenih ćelija na zadanu vrijednost.
    func setHeightForSelectedCells(_ height: CGFloat) {
        guard let editorState = mapEditorState else { return }
        for coord in editorState.selectedCells {
            guard gameMap.isValid(coord) else { continue }
            gameMap.setHeight(at: coord, height)
        }
        objectWillChange.send()
    }

    /// Primijeni alat za teren samo na jedan vrh (točku sjecišta). Map Editor – odabrana kugla.
    func applyVertexElevation(vertexRow: Int, vertexCol: Int, tool: TerrainToolOption) {
        guard canEditSurfaceTerrain, gameMap.isValidVertex(vertexRow: vertexRow, vertexCol: vertexCol) else { return }
        let current = gameMap.vertexHeightAt(vertexRow: vertexRow, vertexCol: vertexCol)
        gameMap.setVertexHeight(vertexRow: vertexRow, vertexCol: vertexCol, current + (tool.heightDelta ?? 0))
        objectWillChange.send()
    }

    /// Dodaj u odabir sve ćelije u obliku četkice (1×1, 3×3, 5×5 ili 7×7).
    func addBrushRegionToSelection(centerRow: Int, centerCol: Int, brushOption: TerrainBrushOption) {
        guard let editorState = mapEditorState else { return }
        let r = brushOption.radius
        for dr in -r...r {
            for dc in -r...r {
                let row = centerRow + dr
                let col = centerCol + dc
                guard gameMap.isValid(MapCoordinate(row: row, col: col)) else { continue }
                if !brushOption.isSquare, dr * dr + dc * dc > r * r { continue }
                editorState.selectedCells.insert(MapCoordinate(row: row, col: col))
            }
        }
        editorState.objectWillChange.send()
        objectWillChange.send()
    }

    /// Pravokutnik ćelija između dva kuta (uključivo) – za click-drag u editoru.
    func cellsInRectangle(row0: Int, col0: Int, row1: Int, col1: Int) -> [MapCoordinate] {
        let rMin = min(row0, row1), rMax = max(row0, row1)
        let cMin = min(col0, col1), cMax = max(col0, col1)
        var out: [MapCoordinate] = []
        out.reserveCapacity((rMax - rMin + 1) * (cMax - cMin + 1))
        for r in rMin...rMax {
            for c in cMin...cMax {
                let coord = MapCoordinate(row: r, col: c)
                if gameMap.isValid(coord) { out.append(coord) }
            }
        }
        return out
    }

    /// Pregled označenog područja — samo lokalni Set, bez objectWillChange (overlay crta SceneKit).
    func previewTerrainPaintRegion(row0: Int, col0: Int, row1: Int, col1: Int) {
        guard let editorState = mapEditorState else { return }
        editorState.selectedCells = Set(cellsInRectangle(row0: row0, col0: col0, row1: row1, col1: col1))
        // Bez objectWillChange: publish usred drag/updateNSView → SwiftUI reentrancy / crni glitch.
    }

    func clearTerrainPaintPreview() {
        mapEditorState?.clearCellSelection()
        // Ne šalji objectWillChange ovdje — pozivatelj (paintPadRegion) već šalje jednom.
    }

    /// Spojene ćelije mora (4-susjedi) iz jedne početne ćelije.
    func connectedSeaCells(from seed: MapCoordinate) -> Set<MapCoordinate> {
        guard gameMap.isValid(seed), gameMap.cell(row: seed.row, col: seed.col)?.povrsina == .more else {
            return []
        }
        var seen: Set<MapCoordinate> = []
        var stack = [seed]
        while let cur = stack.popLast() {
            guard seen.insert(cur).inserted else { continue }
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let n = MapCoordinate(row: cur.row + dr, col: cur.col + dc)
                guard gameMap.isValid(n),
                      gameMap.cell(row: n.row, col: n.col)?.povrsina == .more,
                      !seen.contains(n) else { continue }
                stack.append(n)
            }
        }
        return seen
    }

    /// Klik na more → ulazak u editor te spojene površine.
    @discardableResult
    func enterSeaEditor(at row: Int, col: Int) -> Bool {
        guard isMapEditorMode, let editor = mapEditorState else { return false }
        let seed = MapCoordinate(row: row, col: col)
        let cells = connectedSeaCells(from: seed)
        guard !cells.isEmpty else { return false }
        editor.editingSeaSeed = seed
        editor.editingSeaCells = cells
        editor.seaEditorTool = nil
        editor.selectedCells = cells
        objectWillChange.send()
        return true
    }

    func exitSeaEditor() {
        guard let editor = mapEditorState, editor.isSeaEditorActive else { return }
        editor.exitSeaEditor()
        editor.clearCellSelection()
        objectWillChange.send()
    }

    func selectSeaEditorTool(_ tool: SeaEditorTool?) {
        guard let editor = mapEditorState, editor.isSeaEditorActive else { return }
        editor.seaEditorTool = tool
        objectWillChange.send()
    }

    /// Primijeni podlogu / površinu na cijeli označeni pravokutnik (npr. more).
    func paintPadRegion(row0: Int, col0: Int, row1: Int, col1: Int, pad: PadBrush) {
        guard canEditSurfaceTerrain else { return }
        if pad == .more {
            paintSeaSurfaceRegion(row0: row0, col0: col0, row1: row1, col1: col1)
            return
        }
        if pad.usesWaterPathDraft {
            beginRiverPathDraft(pad: pad, row0: row0, col0: col0, row1: row1, col1: col1)
            return
        }
        let coords = cellsInRectangle(row0: row0, col0: col0, row1: row1, col1: col1)
        guard !coords.isEmpty else { return }
        for coord in coords {
            paintPad(at: coord, pad: pad, publish: false)
        }
        syncUndergroundWaterOccupation(at: coords)
        clearTerrainPaintPreview()
        bumpEditorCellsVersion()
    }

    /// Nova linija vode (rijeka / jezero / močvara) od (row0,col0) do (row1,col1).
    func beginRiverPathDraft(pad: PadBrush, row0: Int, col0: Int, row1: Int, col1: Int) {
        guard canEditSurfaceTerrain, pad.usesWaterPathDraft else { return }
        let draft = RiverPathDraft.fromDrag(pad: pad, row0: row0, col0: col0, row1: row1, col1: col1)
        mapEditorState?.riverPathDraft = draft
        applyRiverPathDraft(publish: true)
        clearTerrainPaintPreview()
    }

    func applyRiverPathDraft(publish: Bool = true) {
        guard canEditSurfaceTerrain, var draft = mapEditorState?.riverPathDraft, let editor = mapEditorState else { return }
        draft.clamp()
        editor.riverPathDraft = draft
        let surface = draft.paintedSurface
        let previous = editor.riverPathPaintedCells
        let painted = draft.paintedCells(rows: gameMap.rows, cols: gameMap.cols)
        var touched: [MapCoordinate] = []
        touched.reserveCapacity(previous.count + painted.count)

        // Jedan upis ćelija: na 200×200 svaki `cells[id] =` kopira cijeli rječnik i šalje @Published.
        gameMap.mutateCells { cells in
            for coord in previous where !painted.contains(coord) {
                guard var cell = cells[coord.cellId], cell.povrsina == surface else { continue }
                if cell.povrsina == .more { continue }
                cell.applySurface(.tlo)
                cells[coord.cellId] = cell
                touched.append(coord)
            }
            let movement = draft.paintedMovementIndex
            for coord in painted {
                guard var cell = cells[coord.cellId] else { continue }
                if cell.povrsina == .more, surface != .more { continue }
                cell.applySurface(surface)
                cell.resource = nil
                cell.movementIndex = max(0, movement)
                cell.walkable = cell.movementIndex > 0
                cells[coord.cellId] = cell
                touched.append(coord)
            }
        }
        let removedTrees = gameMap.removePlantTrees(at: painted, publish: false)
        if !removedTrees.isEmpty {
            for id in removedTrees { buildingStates[id] = nil }
            placementsVersion += 1
        }
        editor.riverPathPaintedCells = painted
        syncUndergroundWaterOccupation(at: touched)
        // Dok traje nacrt, teren i InlandWater se ne dižu — overlay crta liniju.
        // Cijeli mesh 200×200 + voda ide tek na Gotovo.
        if publish, editor.riverPathDraft == nil {
            bumpEditorCellsVersion()
        }
    }

    func setRiverPathCurve(_ curve: CGFloat) {
        guard var draft = mapEditorState?.riverPathDraft else { return }
        let next = min(1, max(0, curve))
        guard abs(draft.curve - next) > 0.0005 else { return }
        draft.curve = next
        draft.clamp()
        mapEditorState?.riverPathDraft = draft
        applyRiverPathDraft()
    }

    func setRiverPathWidth(_ halfWidth: CGFloat) {
        guard var draft = mapEditorState?.riverPathDraft else { return }
        let next = min(6, max(0.35, halfWidth))
        guard abs(draft.halfWidth - next) > 0.0005 else { return }
        draft.halfWidth = next
        draft.clamp()
        mapEditorState?.riverPathDraft = draft
        applyRiverPathDraft()
    }

    func commitRiverPathDraft(_ draft: RiverPathDraft) {
        guard canEditSurfaceTerrain else { return }
        var d = draft
        d.clamp()
        mapEditorState?.riverPathDraft = d
        applyRiverPathDraft(publish: true)
    }

    func finishRiverPathDraft() {
        if mapEditorState?.riverPathDraft != nil {
            applyRiverPathDraft(publish: false)
        }
        mapEditorState?.clearRiverPathDraft()
        bumpEditorCellsVersion()
        objectWillChange.send()
    }

    /// Površina mora: otvori nacrt (vanjski fiksni) i primijeni more / obalu.
    func paintSeaSurfaceRegion(row0: Int, col0: Int, row1: Int, col1: Int) {
        guard canEditSurfaceTerrain else { return }
        let coords = cellsInRectangle(row0: row0, col0: col0, row1: row1, col1: col1)
        guard !coords.isEmpty else { return }
        let minR = coords.map(\.row).min()!
        let maxR = coords.map(\.row).max()!
        let minC = coords.map(\.col).min()!
        let maxC = coords.map(\.col).max()!
        var draft = SeaSurfaceDraft.fromOuterBounds(minRow: minR, maxRow: maxR, minCol: minC, maxCol: maxC)
        draft.clampInnerInsideOuter()
        mapEditorState?.seaSurfaceDraft = draft
        applySeaSurfaceDraft(publish: true)
        clearTerrainPaintPreview()
    }

    /// Rasporedi more prema nacrtu. Kopno uz more NE prima obalu/teksturu — ostaje kakvo je.
    func applySeaSurfaceDraft(publish: Bool = true) {
        guard canEditSurfaceTerrain, var draft = mapEditorState?.seaSurfaceDraft else { return }
        draft.clampInnerInsideOuter()
        mapEditorState?.seaSurfaceDraft = draft
        var coords: [MapCoordinate] = []
        for r in draft.outerMinRow...draft.outerMaxRow {
            for c in draft.outerMinCol...draft.outerMaxCol {
                let coord = MapCoordinate(row: r, col: c)
                guard gameMap.isValid(coord) else { continue }
                coords.append(coord)
                if draft.containsSeaCell(row: r, col: c) {
                    overwriteSurfaceAllowingSeaChange(at: coord, .more)
                    gameMap.setDeposit(at: coord, nil)
                    clearPlantTrees(at: coord)
                } else if let surface = gameMap.cell(row: r, col: c)?.povrsina,
                          surface == .more || surface == .obala {
                    // Izvan plavog oblika: makni more/staru obalu, ne forsiraj plažu.
                    overwriteSurfaceAllowingSeaChange(at: coord, .tlo)
                    gameMap.setDeposit(at: coord, nil)
                    clearPlantTrees(at: coord)
                }
            }
        }
        syncUndergroundWaterOccupation(at: coords)
        if publish { bumpEditorCellsVersion() }
    }

    /// Nacrt iz postojećeg spojenog mora: vanjski = bbox mora + 1 ćelija obale.
    func beginSeaSurfaceDraftFromEditingSea() {
        guard canEditSurfaceTerrain, let editor = mapEditorState else { return }
        let cells = editor.editingSeaCells
        guard !cells.isEmpty else { return }
        let minR = cells.map(\.row).min()!
        let maxR = cells.map(\.row).max()!
        let minC = cells.map(\.col).min()!
        let maxC = cells.map(\.col).max()!
        let oMinR = max(0, minR - 1)
        let oMaxR = min(gameMap.rows - 1, maxR + 1)
        let oMinC = max(0, minC - 1)
        let oMaxC = min(gameMap.cols - 1, maxC + 1)
        var draft = SeaSurfaceDraft.fromOuterBounds(
            minRow: oMinR, maxRow: oMaxR, minCol: oMinC, maxCol: oMaxC
        )
        // Unutarnji kvadrat = rubovi bboxa mora (grid linije — ne središta ćelija).
        draft.vertices = SeaSurfaceDraft.rectangleVertices(
            iMinR: minR, iMaxR: maxR, iMinC: minC, iMaxC: maxC
        )
        draft.clampInnerInsideOuter()
        editor.seaSurfaceDraft = draft
        editor.exitSeaEditor()
        applySeaSurfaceDraft(publish: true)
    }

    /// Commit live nacrta (iz SceneKit handle drag) u stanje + ćelije.
    func commitSeaSurfaceDraft(_ draft: SeaSurfaceDraft) {
        guard canEditSurfaceTerrain else { return }
        var d = draft
        d.clampInnerInsideOuter()
        mapEditorState?.seaSurfaceDraft = d
        applySeaSurfaceDraft(publish: true)
    }

    /// Gotovo: zaključaj more po linijama polygona + ćelije, rebuild → SeaBasin prati oblik.
    func finishSeaSurfaceDraft() {
        if let draft = mapEditorState?.seaSurfaceDraft {
            applySeaSurfaceDraft(publish: true)
            gameMap.upsertSeaPolygon(SeaPolygonShape(from: draft))
        }
        mapEditorState?.clearSeaSurfaceDraft()
        // Još jedan bump da SceneKit skine nacrt-overlay i attach-a SeaBasin.
        bumpEditorCellsVersion()
        objectWillChange.send()
    }

    /// Dopusti zamjenu `.more` → druga površina (samo za uređivanje nacrta obale).
    private func overwriteSurfaceAllowingSeaChange(at coordinate: MapCoordinate, _ surface: PovrsinaType) {
        gameMap.setSurfaceAllowingSeaChange(at: coordinate, surface, publish: false)
    }

    func paintSurfaceRegion(row0: Int, col0: Int, row1: Int, col1: Int, surface: PovrsinaType) {
        guard canEditSurfaceTerrain else { return }
        let coords = cellsInRectangle(row0: row0, col0: col0, row1: row1, col1: col1)
        for coord in coords {
            gameMap.setSurface(at: coord, surface, publish: false)
            clearPlantTrees(at: coord)
        }
        syncUndergroundWaterOccupation(at: coords)
        clearTerrainPaintPreview()
        bumpEditorCellsVersion()
    }

    /// Jedna ćelija – ista logika kao u paintPad petlji.
    private func paintPad(at coord: MapCoordinate, pad: PadBrush, publish: Bool = true) {
        switch pad {
        case .trava:
            gameMap.setSurface(at: coord, .trava, publish: publish)
            gameMap.setDeposit(at: coord, nil)
        case .plodna:
            gameMap.setSurface(at: coord, .plodna, publish: publish)
        case .kamen:
            gameMap.setSurface(at: coord, .kamen, publish: publish)
            gameMap.setDeposit(at: coord, .stone)
        case .zeljezo:
            gameMap.setSurface(at: coord, .zeljezo, publish: publish)
            gameMap.setDeposit(at: coord, .iron)
        case .rijeka:
            gameMap.setSurface(at: coord, .voda, publish: false)
            gameMap.setDeposit(at: coord, nil)
            gameMap.setMovementIndex(at: coord, 0, publish: publish)
        case .jezero:
            // Isto kao voda vizualno; neprohodno kao rijeka i more.
            gameMap.setSurface(at: coord, .voda, publish: false)
            gameMap.setDeposit(at: coord, nil)
            gameMap.setMovementIndex(at: coord, 0, publish: publish)
        case .more:
            gameMap.setSurface(at: coord, .more, publish: publish)
            gameMap.setDeposit(at: coord, nil)
        case .pijesak:
            gameMap.setSurface(at: coord, .pustinja, publish: publish)
            gameMap.setDeposit(at: coord, nil)
        case .obicno:
            gameMap.setSurface(at: coord, .tlo, publish: publish)
            gameMap.setDeposit(at: coord, nil)
        case .mocvara:
            gameMap.setSurface(at: coord, .mocvara, publish: false)
            gameMap.setDeposit(at: coord, nil)
            // Prolazna, ali spora (duckweed / mutna voda).
            gameMap.setMovementIndex(at: coord, TerrainRules.swampIfPassableSpeedFactor, publish: publish)
        case .obrisi:
            gameMap.setDeposit(at: coord, nil)
            if let surface = gameMap.cell(row: coord.row, col: coord.col)?.povrsina,
               surface == .plodna || surface == .trava || surface == .zeljezo || surface == .voda || surface == .pustinja || surface == .mocvara || surface == .more {
                gameMap.setSurface(at: coord, .tlo, publish: publish)
            }
        }
        clearPlantTrees(at: coord)
    }

    /// Četkica dubine mora na jednoj ćeliji / području.
    func paintSeaDepth(centerRow: Int, centerCol: Int, brushOption: TerrainBrushOption, depth: CGFloat) {
        guard canEditSurfaceTerrain else { return }
        let r = brushOption.radius
        var coords: [MapCoordinate] = []
        for dr in -r...r {
            for dc in -r...r {
                let coord = MapCoordinate(row: centerRow + dr, col: centerCol + dc)
                guard gameMap.isValid(coord) else { continue }
                if !brushOption.isSquare, dr * dr + dc * dc > r * r { continue }
                gameMap.setSeaDepth(at: coord, depth, publish: false)
                coords.append(coord)
            }
        }
        syncUndergroundWaterOccupation(at: coords)
        bumpEditorCellsVersion()
    }

    func paintSeaDepthRegion(row0: Int, col0: Int, row1: Int, col1: Int, depth: CGFloat) {
        guard canEditSurfaceTerrain else { return }
        let coords = cellsInRectangle(row0: row0, col0: col0, row1: row1, col1: col1)
        guard !coords.isEmpty else { return }
        for coord in coords {
            gameMap.setSeaDepth(at: coord, depth, publish: false)
        }
        syncUndergroundWaterOccupation(at: coords)
        clearTerrainPaintPreview()
        bumpEditorCellsVersion()
    }
}

struct SavedMatchEntry: Identifiable, Equatable {
    var id: String { url.path }
    var url: URL
    var name: String
    var rows: Int
    var cols: Int
    /// Točke građevina, 0…1 po širini i visini.
    var marks: [CGPoint]
}

private struct SoloMatchSave: Codable {
    var rows: Int
    var cols: Int
    var placements: [Placement]
    var undergroundPlacements: [Placement]?
    var undergroundVertexHeights: [String: Double]?
    var buildingStates: [String: BuildingState]?
    var transportLines: [String: TransportLine]?
    var warehouseLayouts: [String: WarehouseLayout]?
    var goods: [String: Int]?
    var people: [Person]?
    var happiness: [String: Double]?
    var taxLevels: [String: Int]?
    var factionStocks: [String: [String: Int]]?
    var campaign: CampaignSettings?
    var relations: [String: FactionRelation]?
    var treasury: [String: Int]?
    var stone: Int
    var wood: Int
    var iron: Int
    var hop: Int
    var beer: Int
    var gold: Int
    var food: Int
    var hay: Int
    var playerHop: Int
    var currentTurn: Int
    var elapsedSeconds: Int
    var kingRow: Double
    var kingCol: Double
    var kingHealth: Double
    var kingAlive: Bool
    var oxen: [OxCart]?
    var seats: [RealmSeat]?
    var transformerTicks: [String: Int]?
    var populationProgress: [String: Double]?
    var foodShortfall: [String: Int]?
    var hadEnemiesAtStart: [String: Bool]?
    var mapName: String?
    var cells: [String: MapCell]?
    var vertexHeights: [String: Double]?
    var vertexOffsets: [String: [Double]]?
    var lordStarts: [String: MapCoordinate]?
    var originOffsetX: Double?
    var originOffsetZ: Double?
    var currentLevelName: String?
    var soloMapLoadedFromFile: Bool?
    var isUndergroundView: Bool?
    var isSandboxPlay: Bool?
}

// MARK: - Settings (UserDefaults keys)
private extension GameState {
    static let inputDeviceKey = "Feudalism.inputDevice"
    static let appLanguageKey = "Feudalism.appLanguage"
    static let playerProfileNameKey = "Feudalism.playerProfileName"
    static let playerEmblemIdKey = "Feudalism.playerEmblemId"
    static let playerAvatarPathKey = "Feudalism.playerAvatarPath"
    static let profilePlaySecondsKey = "Feudalism.profilePlaySeconds"
    static let profileMatchesPlayedKey = "Feudalism.profileMatchesPlayed"
    static let profileBuildingsPlacedKey = "Feudalism.profileBuildingsPlaced"
    static let showStartupAnimationKey = "Feudalism.showStartupAnimation"
    static let showBottomBarLabelsKey = "Feudalism.showBottomBarLabels"
    static let playPlacementSoundKey = "Feudalism.playPlacementSound"
    static let playBarTransitionSoundKey = "Feudalism.playBarTransitionSound"
    static let audioMusicVolumeKey = "Feudalism.audioMusicVolume"
    static let audioSoundsVolumeKey = "Feudalism.audioSoundsVolume"
    static let audioSpeechVolumeKey = "Feudalism.audioSpeechVolume"
    static let bleEnabledKey = "Feudalism.bleEnabled"
    static let powerModeKey = "Feudalism.powerMode"
    static let islandPowerModeKey = "Feudalism.islandPowerMode"
    static let fastGameKey = "Feudalism.fastGame"
    static let showLogPanelKey = "Feudalism.showLogPanel"
    static let graphicsQualityKey = "Feudalism.graphicsQuality"
    static let fullscreenEnabledKey = "Feudalism.fullscreenEnabled"
    static let vsyncEnabledKey = "Feudalism.vsyncEnabled"
    static let showFPSKey = "Feudalism.showFPS"
    static let gameDifficultyKey = "Feudalism.gameDifficulty"
    static let autoSaveEnabledKey = "Feudalism.autoSaveEnabled"
    static let autoSaveIntervalMinutesKey = "Feudalism.autoSaveIntervalMinutes"
    static let showTutorialHintsKey = "Feudalism.showTutorialHints"
    static let showContextualShortcutsKey = "Feudalism.showContextualShortcuts"
    static let cameraSensitivityKey = "Feudalism.cameraSensitivity"
    static let invertYAxisKey = "Feudalism.invertYAxis"
    static let reduceMotionKey = "Feudalism.reduceMotion"
    static let subtitlesEnabledKey = "Feudalism.subtitlesEnabled"
    static let subtitleSizeKey = "Feudalism.subtitleSize"
    static let highContrastUIKey = "Feudalism.highContrastUI"
    static let audioMutedKey = "Feudalism.audioMuted"
    static let invertScrollZoomKey = "Feudalism.invertScrollZoom"
    static let aiEnabledKey = "Feudalism.aiEnabled"
    static let aiThinkIntervalKey = "Feudalism.aiThinkInterval"
    static let aiAggressionKey = "Feudalism.aiAggression"
    static let aiEconomyFocusKey = "Feudalism.aiEconomyFocus"
    static let bottomBarIconScaleKey = "Feudalism.bottomBarIconScale"
    static let bottomBarAreaScaleKey = "Feudalism.bottomBarAreaScale"
    static let bottomBarOpacityKey = "Feudalism.bottomBarOpacity"
}
