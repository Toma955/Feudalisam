//
//  MatchHistoryStore.swift
//  Feudalism
//
//  Snima okvire partije na disk i drži popis za History of matches.
//

import Foundation
import Combine

final class MatchHistoryStore: ObservableObject {
    static let shared = MatchHistoryStore()

    @Published private(set) var summaries: [MatchHistorySummary] = []
    /// true dok traje snimanje partije (draft na disku).
    @Published private(set) var isRecording = false

    /// Put koji igrač vidi: mapa snimki za Povijest i trening.
    static let playerFacingSaveFolderPath = "~/Library/Application Support/Feudalism/match-history"
    static let recordFileNamePattern = "<id>.json"
    static let indexFileName = "index.json"

    private var draft: MatchHistoryRecord?
    private var events: [MatchTimelineEvent] = []
    private let frameInterval = 5
    private let maxStoredMatches = 80
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted]
        return e
    }()
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private init() {
        summaries = loadIndexMergingDisk()
    }

    /// Ponovno učitaj popis s diska (Trening, ako je popis zastario).
    func reloadFromDisk() {
        summaries = loadIndexMergingDisk()
        writeIndex()
        objectWillChange.send()
    }

    func record(id: String) -> MatchHistoryRecord? {
        if let draft, draft.id == id { return draft }
        return loadRecord(id: id)
    }

    /// Ažuriraj snimku na disku (npr. ocjene odluka iz Analize).
    func updateRecord(_ record: MatchHistoryRecord) {
        if draft?.id == record.id {
            draft = record
        }
        upsertSummary(record.summary)
        saveFile(record)
        writeIndex()
        objectWillChange.send()
    }

    /// Trajno obriši snimku s diska i iz popisa.
    @discardableResult
    func deleteRecord(id: String) -> Bool {
        if draft?.id == id {
            draft = nil
            events = []
            isRecording = false
        }
        let hadSummary = summaries.contains { $0.id == id }
        try? FileManager.default.removeItem(at: recordURL(id: id))
        summaries.removeAll { $0.id == id }
        writeIndex()
        return hadSummary
    }

    /// Veličina datoteke snimke (bajtovi), ako postoji.
    func recordFileSize(id: String) -> Int64? {
        let url = recordURL(id: id)
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? NSNumber else { return nil }
        return size.int64Value
    }

    func beginRecording(from state: GameState, forced: Bool = false, kindOverride: MatchHistoryKind? = nil) {
        guard !state.isMapEditorMode, state.isLevelReady, !state.isShowingMainMenu else { return }
        guard state.recordThisMatch || forced || kindOverride != nil else { return }
        guard state.gameMap.rows > 0, state.gameMap.cols > 0 else { return }
        guard draft == nil else { return }

        let players = makePlayers(from: state)
        let kind = kindOverride ?? matchKind(from: state)
        let title = makeTitle(players: players, kind: kind, map: state.gameMap.displayDimensionString)
        let block = TextMapCapture.blockSize(rows: state.gameMap.rows, cols: state.gameMap.cols)
        let visionRows = max(1, (state.gameMap.rows + block - 1) / block)
        let visionCols = max(1, (state.gameMap.cols + block - 1) / block)
        let id = UUID().uuidString
        draft = MatchHistoryRecord(
            id: id,
            startedAt: Date(),
            endedAt: nil,
            title: title,
            kind: kind,
            mapLabel: state.gameMap.displayDimensionString,
            mapRows: state.gameMap.rows,
            mapCols: state.gameMap.cols,
            block: block,
            visionRows: visionRows,
            visionCols: visionCols,
            players: players,
            result: nil,
            frames: [],
            decisions: []
        )
        events = []
        seedFromLiveLog(resources: state)
        appendFrame(from: state)
        persistDraft()
        isRecording = true
    }

    /// Gumb Snimi partiju: uključi snimanje podataka (okviri i odluke) i nastavi partiju.
    func captureNow(from state: GameState) -> String {
        let alreadyRecording = draft != nil
        if draft == nil { beginRecording(from: state, forced: true) }
        guard draft != nil else { return "Snimanje još nije spremno." }
        if alreadyRecording {
            appendFrame(from: state, force: true)
            persistDraft()
            return "Snimanje traje. Okviri i odluke se spremaju za trening."
        }
        return "Snimanje je uključeno. Partija se snima za trening AI lordova."
    }

    /// Igrač poslao vojsku, naredio napad iz daljine ili stavio mač/štit.
    func noteArmy(
        from state: GameState,
        action: String,
        row: Int,
        col: Int,
        actionId: String = "action:send_army"
    ) {
        if draft == nil { beginRecording(from: state) }
        LivePartyLog.shared.noteArmy(from: state, action: action, row: row, col: col, actionId: actionId)
        guard draft != nil else { return }
        let who = recordedActor(from: state)
        let people = peopleNow(in: state, actor: who)
        let recorded = "\(action) · populacija \(people.population) · sreća \(people.happiness)%"
        let second = max(0, state.currentTurn - 1)
        guard recordDecision(
            actor: who,
            second: second,
            action: recorded,
            row: row,
            col: col,
            population: people.population,
            happiness: people.happiness,
            actionId: actionId
        ) else {
            appendFrame(from: state, force: true)
            persistDraft()
            return
        }
        events.append(MatchTimelineEvent(
            id: UUID().uuidString,
            second: second,
            turn: state.currentTurn,
            action: "\(who): \(recorded)",
            row: row,
            col: col,
            gold: state.resources.gold,
            wood: state.resources.wood,
            stone: state.resources.stone,
            iron: state.resources.iron,
            food: state.food,
            population: people.population,
            happiness: people.happiness
        ))
        appendFrame(from: state, force: true)
        persistDraft()
    }

    /// Građevina je pala na mapu: sekunda, koordinata, populacija i sreća u tom trenu.
    func noteBuild(from state: GameState, name: String, objectId: String, row: Int, col: Int, actor: String? = nil) {
        let actionId = "action:build:\(objectId)"
        // Prvo pokreni snimku (povuci starije poteze iz dnevnika), pa tek onda upiši ovaj potez.
        if draft == nil { beginRecording(from: state) }
        LivePartyLog.shared.noteBuild(from: state, name: name, row: row, col: col, actionId: actionId)
        guard draft != nil else { return }
        let who = actor ?? recordedActor(from: state)
        let people = peopleNow(in: state, actor: who)
        let action = "izgradio \(name) · populacija \(people.population) · sreća \(people.happiness)%"
        let second = max(0, state.currentTurn - 1)
        guard recordDecision(
            actor: who,
            second: second,
            action: action,
            row: row,
            col: col,
            population: people.population,
            happiness: people.happiness,
            actionId: actionId
        ) else {
            appendFrame(from: state, force: true)
            persistDraft()
            return
        }
        events.append(MatchTimelineEvent(
            id: UUID().uuidString,
            second: second,
            turn: state.currentTurn,
            action: "\(who): \(action)",
            row: row,
            col: col,
            gold: state.resources.gold,
            wood: state.resources.wood,
            stone: state.resources.stone,
            iron: state.resources.iron,
            food: state.food,
            population: people.population,
            happiness: people.happiness
        ))
        appendFrame(from: state, force: true)
        persistDraft()
    }

    /// Kako je AI lord razmišljao i što je iz toga napravio.
    func noteThought(from state: GameState, lord: String, text: String, row: Int, col: Int, actionId: String? = nil) {
        let resolved = actionId ?? AIMatchPolicyTraining.inferActionId(from: text)
        LivePartyLog.shared.noteAI(from: state, lord: lord, text: text, row: row, col: col, actionId: resolved)
        guard draft != nil else { return }
        let people = peopleNow(in: state, actor: lord)
        let action = "\(text) · populacija \(people.population) · sreća \(people.happiness)%"
        recordDecision(
            actor: lord,
            second: max(0, state.currentTurn - 1),
            action: action,
            row: row,
            col: col,
            population: people.population,
            happiness: people.happiness,
            actionId: resolved
        )
        events.append(MatchTimelineEvent(
            id: UUID().uuidString,
            second: max(0, state.currentTurn - 1),
            turn: state.currentTurn,
            action: "\(lord): \(action)",
            row: row,
            col: col,
            gold: state.resources.gold,
            wood: state.resources.wood,
            stone: state.resources.stone,
            iron: state.resources.iron,
            food: state.food,
            population: people.population,
            happiness: people.happiness
        ))
        appendFrame(from: state, force: true)
        persistDraft()
    }

    func recordTick(from state: GameState) {
        guard draft != nil else { return }
        let turn = state.currentTurn
        if turn == 1 || turn % frameInterval == 0 {
            appendFrame(from: state)
            persistDraft()
        }
    }

    /// Predloženo ime za dijalog spremanja (igrači · mapa).
    func suggestedRecordingTitle(from state: GameState) -> String {
        if let draft { return draft.title }
        let players = makePlayers(from: state)
        return makeTitle(players: players, kind: matchKind(from: state), map: state.gameMap.displayDimensionString)
    }

    /// Spremi snimku. Vraća id ako je spremljena.
    @discardableResult
    func finishRecording(from state: GameState, title: String? = nil) -> String? {
        guard var record = draft else { return nil }
        if record.frames.last?.turn != state.currentTurn {
            appendFrame(from: state)
        }
        record = draft ?? record
        record.endedAt = Date()
        record.result = resultText(from: state)
        record.players = makePlayers(from: state)
        let custom = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        record.title = custom.isEmpty
            ? makeTitle(players: record.players, kind: record.kind, map: record.mapLabel)
            : custom
        if record.kind == .experimental, custom.isEmpty {
            record.title = "Eksperiment · " + record.title
        }
        draft = nil
        events = []
        isRecording = false
        guard !record.frames.isEmpty else { return nil }
        save(record)
        return record.id
    }

    /// Pauza: zaustavi snimanje i trajno spremi snimku u Povijest (opcionalno vlastito ime).
    @discardableResult
    func stopAndSaveRecording(from state: GameState, title: String? = nil) -> String {
        guard draft != nil else { return "Nema aktivne snimke." }
        let name = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        finishRecording(from: state, title: name.isEmpty ? nil : name)
        if name.isEmpty {
            return "Snimka je zaustavljena i spremljena."
        }
        return "Snimka „\(name)“ je spremljena."
    }

    /// Preimenuj postojeću snimku u Povijesti.
    @discardableResult
    func renameRecord(id: String, title: String) -> Bool {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, var record = record(id: id) else { return false }
        record.title = name
        updateRecord(record)
        return true
    }

    // MARK: - Disk

    private func folder() -> URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = root.appendingPathComponent("Feudalism/match-history", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func indexURL() -> URL { folder().appendingPathComponent("index.json") }

    private func recordURL(id: String) -> URL { folder().appendingPathComponent("\(id).json") }

    private func loadIndex() -> [MatchHistorySummary] {
        guard let data = try? Data(contentsOf: indexURL()),
              let list = try? decoder.decode([MatchHistorySummary].self, from: data) else {
            return []
        }
        return list.sorted { $0.startedAt > $1.startedAt }
    }

    /// Index plus datoteke `<id>.json` koje nisu u popisu, da trening vidi snimke na disku.
    private func loadIndexMergingDisk() -> [MatchHistorySummary] {
        var list = loadIndex()
        var known = Set(list.map(\.id))
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder(),
            includingPropertiesForKeys: nil
        )) ?? []
        for url in files where url.pathExtension == "json" && url.lastPathComponent != Self.indexFileName {
            let id = url.deletingPathExtension().lastPathComponent
            guard !id.isEmpty, known.insert(id).inserted else { continue }
            guard let record = loadRecord(id: id) else { continue }
            list.append(record.summary)
        }
        return list.sorted { $0.startedAt > $1.startedAt }
    }

    private func loadRecord(id: String) -> MatchHistoryRecord? {
        guard let data = try? Data(contentsOf: recordURL(id: id)) else { return nil }
        return try? decoder.decode(MatchHistoryRecord.self, from: data)
    }

    private func persistDraft() {
        guard let draft else { return }
        upsertSummary(draft.summary)
        saveFile(draft)
        writeIndex()
    }

    private func save(_ record: MatchHistoryRecord) {
        upsertSummary(record.summary)
        saveFile(record)
        trimOldMatches()
        writeIndex()
    }

    private func saveFile(_ record: MatchHistoryRecord) {
        guard let data = try? encoder.encode(record) else { return }
        try? data.write(to: recordURL(id: record.id), options: .atomic)
    }

    private func upsertSummary(_ summary: MatchHistorySummary) {
        if let i = summaries.firstIndex(where: { $0.id == summary.id }) {
            summaries[i] = summary
        } else {
            summaries.insert(summary, at: 0)
        }
        summaries.sort { $0.startedAt > $1.startedAt }
    }

    private func writeIndex() {
        guard let data = try? encoder.encode(summaries) else { return }
        try? data.write(to: indexURL(), options: .atomic)
    }

    private func trimOldMatches() {
        guard summaries.count > maxStoredMatches else { return }
        let extra = summaries.suffix(from: maxStoredMatches)
        for item in extra {
            try? FileManager.default.removeItem(at: recordURL(id: item.id))
        }
        summaries = Array(summaries.prefix(maxStoredMatches))
    }

    @discardableResult
    private func recordDecision(
        actor: String,
        second: Int,
        action: String,
        row: Int,
        col: Int,
        population: Int,
        happiness: Int,
        actionId: String? = nil
    ) -> Bool {
        guard var record = draft else { return false }
        var list = record.decisions ?? []
        let decision = MatchDecision(
            id: UUID().uuidString,
            second: second,
            actor: actor,
            action: action,
            row: row,
            col: col,
            population: population,
            happiness: happiness,
            actionId: actionId
        )
        let key = decisionKey(decision)
        if list.contains(where: { decisionKey($0) == key }) { return false }
        list.append(decision)
        record.decisions = list
        draft = record
        return true
    }

    /// Ako snimanje krene usred partije, povuci zadnje poteze iz uživog dnevnika.
    private func seedFromLiveLog(resources state: GameState) {
        guard var record = draft else { return }
        var list = record.decisions ?? []
        var seen = Set(list.map { decisionKey($0) })
        for decision in LivePartyLog.shared.decisions {
            let key = decisionKey(decision)
            guard seen.insert(key).inserted else { continue }
            list.append(decision)
            events.append(MatchTimelineEvent(
                id: decision.id,
                second: decision.second,
                turn: decision.second + 1,
                action: "\(decision.actor): \(decision.action)",
                row: decision.row,
                col: decision.col,
                gold: state.resources.gold,
                wood: state.resources.wood,
                stone: state.resources.stone,
                iron: state.resources.iron,
                food: state.food,
                population: decision.population,
                happiness: decision.happiness
            ))
        }
        list.sort { $0.second < $1.second }
        events.sort { lhs, rhs in
            if lhs.second != rhs.second { return lhs.second < rhs.second }
            return lhs.id < rhs.id
        }
        record.decisions = list
        draft = record
    }

    private func decisionKey(_ decision: MatchDecision) -> String {
        "\(decision.second)|\(decision.actor)|\(decision.action)|\(decision.row)|\(decision.col)"
    }

    private func peopleNow(in state: GameState, actor: String) -> (population: Int, happiness: Int) {
        let faction = factionId(in: state, actor: actor)
        let pop = faction.map { state.population(of: $0) } ?? state.playerPopulation
        let happy = Int((faction.map { state.happinessPercent(of: $0) } ?? state.playerHappiness).rounded())
        return (pop, happy)
    }

    private func factionId(in state: GameState, actor: String) -> String? {
        if let realm = state.realms.first(where: { $0.name == actor }) {
            return state.realmSeats.seats.first { $0.realmIds.contains(realm.id) || $0.id == realm.id }?.id ?? realm.id
        }
        if let seat = state.realmSeats.seats.first(where: { $0.displayName == actor || $0.id == actor }) {
            return seat.id
        }
        return state.playerSeat?.id
    }

    /// Ime onoga tko je upravo nešto napravio, isto kao u popisu igrača snimke.
    private func recordedActor(from state: GameState) -> String {
        if !state.realms.isEmpty, let human = state.realms.first(where: \.isPlayerControlled) {
            return human.name
        }
        if let seat = state.playerSeat { return seat.displayName }
        return "Igrač"
    }

    private func appendFrame(from state: GameState, force: Bool = false) {
        guard var record = draft else { return }
        if !force, record.frames.last?.turn == state.currentTurn { return }
        record.frames.append(TextMapCapture.captureFrame(from: state, events: events))
        draft = record
    }

    private func makePlayers(from state: GameState) -> [MatchHistoryPlayer] {
        if !state.realms.isEmpty {
            return state.realms.map { MatchHistoryPlayer(name: $0.name, isHuman: $0.isPlayerControlled) }
        }
        return state.realmSeats.seats.map { MatchHistoryPlayer(name: $0.displayName, isHuman: $0.isPlayerFaction) }
    }

    private func matchKind(from state: GameState) -> MatchHistoryKind {
        if state.isExperimentMatchActive { return .experimental }
        if state.isSandboxPlay { return .sandbox }
        switch state.campaign.type {
        case .military: return .military
        case .economic: return .economic
        }
    }

    private func makeTitle(players: [MatchHistoryPlayer], kind: MatchHistoryKind, map: String) -> String {
        let names = players.map(\.name)
        let base: String
        if names.isEmpty { base = map }
        else if names.count == 1 { base = "\(names[0]) · \(map)" }
        else { base = names.joined(separator: " vs ") }
        if kind == .experimental { return "Eksperiment · \(base)" }
        return base
    }

    private func resultText(from state: GameState) -> String {
        if state.isExperimentMatchActive { return "Eksperimentalna partija" }
        if state.isSandboxPlay { return "Solo graditelj" }
        if let result = state.campaignResult {
            return result.title
        }
        if let id = state.winningRealmId {
            let name = state.realms.first { $0.id == id }?.name
                ?? state.realmSeats.seats.first { $0.id == id }?.displayName
            if let name { return name }
        }
        return "Prekinuto"
    }
}
