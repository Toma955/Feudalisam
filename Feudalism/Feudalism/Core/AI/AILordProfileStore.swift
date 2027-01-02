//
//  AILordProfileStore.swift
//  Feudalism
//
//  Spremište profila AI lordova – perzistentno; profili uče i postaju bolji kroz partije.
//

import Foundation

/// Jedan korak u dnevniku eksperimenta (što lord radi).
struct AIExperimentActivity: Identifiable, Equatable {
    var id: String
    var lordName: String
    var phase: String
    var detail: String
}

/// Jedan pokus u modu Eksperimentiranje.
struct AIExperimentTrial: Identifiable, Equatable {
    var id: String
    var label: String
    var epochs: Int
    var accuracy: Double
    var actionHits: Int
    var actionTotal: Int
    var kept: Bool
    /// Što je lord pogodio / promašio u ovom pokusu.
    var predictions: [AIPredictionTrial] = []
    var lordNote: String = ""
}

struct AIExperimentReport: Equatable {
    var trials: [AIExperimentTrial]
    var bestLabel: String?
    var bestAccuracy: Double
    var applied: Bool
    /// Kronologija: katalog → trening → predviđanja.
    var activityLog: [AIExperimentActivity] = []
    /// Predviđanja najbolje varijante (za pregled „što radi”).
    var bestPredictions: [AIPredictionTrial] = []
}

/// Spremište profila AI lordova. Kasnije: SwiftData / CloudKit za sync.
final class AILordProfileStore: ObservableObject {
    static let shared = AILordProfileStore()

    /// Zajednička bilježnica 16 lordova (legacy / default).
    @Published private(set) var notebook: AILordNotebook = .emptyShared
    /// Dodatne bilježnice (Akademija: zapovjednici dijele jednu, ostali svoju).
    @Published private(set) var notebooks: [String: AILordNotebook] = [:]
    @Published private(set) var levels: [AILordLevel] = []
    @Published private(set) var profiles: [AILordProfile] = []
    /// Matrice levela po levelId; svaki level ima svoju datoteku.
    private(set) var weights: [String: AILordWeights] = [:]

    private let storageKey = "Feudalism.AILordRoster"
    private let versionKey = "Feudalism.AILordRosterVersion"
    /// 1 = 16 lordova, jedna prazna bilježnica, leveli na 0.0.
    private let rosterVersion = 1

    private struct RosterSave: Codable {
        var notebook: AILordNotebook
        /// Akademija i ostale zasebne bilježnice. Stari save nema ovo.
        var notebooks: [AILordNotebook]?
        var levels: [AILordLevel]
        var profiles: [AILordProfile]
    }

    private init() {
        let savedVersion = UserDefaults.standard.integer(forKey: versionKey)
        if savedVersion >= rosterVersion {
            load()
        }
        if profiles.isEmpty {
            installDefaultRoster()
        }
        if notebook.peoplePerHouse <= 0 {
            notebook.peoplePerHouse = GameState.peoplePerHouse
        }
        ensureExtraAIRosters()
        ensureAllModelSlots()
        ensureAllLevelFloors()
        save()
        loadWeights()
    }

    private func loadWeights() {
        let vocabulary = notebook.vocabulary
        var levelIds = Set(profiles.map(\.levelId))
        for profile in profiles {
            for slot in profile.modelSlots where !slot.weightsLevelId.isEmpty {
                levelIds.insert(slot.weightsLevelId)
            }
        }
        for levelId in levelIds {
            let empty = SystemAIRoster.emptyMatrixLevelIds.contains(levelId)
            weights[levelId] = AILordWeightsStore.loadOrCreate(
                levelId: levelId,
                vocabulary: vocabulary,
                emptyIfMissing: empty
            )
        }
    }

    /// Stari saveovi → tri jezika (temelj 1.0 + 2 prazna).
    private func ensureAllModelSlots() {
        var changed = false
        for i in profiles.indices {
            var p = profiles[i]
            let before = p
            p.ensureModelSlots()
            if p != before {
                profiles[i] = p
                changed = true
            }
        }
        if changed { objectWillChange.send() }
    }

    /// Bilježnica profila (zajednička lordova ili akademska).
    func notebook(for profile: AILordProfile) -> AILordNotebook {
        notebook(id: profile.notebookId)
    }

    func notebook(id: String) -> AILordNotebook {
        if id.isEmpty || id == AILordNotebook.sharedId { return notebook }
        return notebooks[id] ?? AcademyAIRoster.emptyNotebook(id: id)
    }

    /// Akademski AI profili (5 modela).
    var academyProfiles: [AILordProfile] {
        let ids = Set(AcademyAIRoster.allProfileIds)
        return profiles.filter { ids.contains($0.id) }
    }

    /// Sustavni AI: map generator + razmišljanje (HR).
    var systemProfiles: [AILordProfile] {
        let ids = Set(SystemAIRoster.allProfileIds)
        return profiles.filter { ids.contains($0.id) }
    }

    /// Lordovi izvan Akademije i sustavnih modela.
    var realmLordProfiles: [AILordProfile] {
        let ids = Set(AcademyAIRoster.allProfileIds).union(SystemAIRoster.allProfileIds)
        return profiles.filter { !ids.contains($0.id) }
    }

    func weights(for profile: AILordProfile) -> AILordWeights? {
        let id = profile.activeWeightsLevelId
        if let w = weights[id] { return expandedWeightsIfNeeded(w, levelId: id) }
        if let w = weights[profile.levelId] { return expandedWeightsIfNeeded(w, levelId: profile.levelId) }
        return nil
    }

    /// Stari lordovi ostaju igrivi kad rječnik dobije nove poteze: `loadOrCreate` / ovo širenje.
    private func expandedWeightsIfNeeded(_ saved: AILordWeights, levelId: String) -> AILordWeights {
        let vocabulary = notebook.vocabulary
        if saved.fits(vocabulary) { return saved }
        let empty = SystemAIRoster.emptyMatrixLevelIds.contains(levelId)
        if let expanded = saved.expanded(to: vocabulary, zeroFill: empty) {
            weights[levelId] = expanded
            AILordWeightsStore.save(expanded)
            return expanded
        }
        return saved
    }

    /// Aktivni jezik (temelj / 1.5 / 2.0…).
    func selectModelSlot(profileId: String, index: Int) {
        guard var profile = profile(id: profileId),
              profile.modelSlots.indices.contains(index),
              profile.modelSlots[index].isSelectable else { return }
        profile.ensureModelSlots()
        profile.activeSlotIndex = index
        updateProfile(profile)
        objectWillChange.send()
    }

    /// Prije treninga: kopiraj aktivni jezik u slobodno mjesto (temelj se ne dira).
    @discardableResult
    func openTrainingSlot(profileId: String) -> String? {
        guard var profile = profile(id: profileId) else { return nil }
        profile.ensureModelSlots()
        let sourceLevelId = profile.activeWeightsLevelId
        guard let source = weights[sourceLevelId] ?? AILordWeightsStore.load(levelId: sourceLevelId) else {
            return nil
        }
        weights[sourceLevelId] = source

        let freeIndex: Int = {
            if let empty = profile.modelSlots.firstIndex(where: { $0.kind == .empty }) {
                return empty
            }
            // Oba jezika zauzeta — prepiši onaj koji nije aktivan (temelj nikad).
            return [1, 2].first { $0 != profile.activeSlotIndex } ?? 1
        }()
        guard freeIndex != 0 else { return nil }

        let version = AILordModelSlot.nextVersionLabel(in: profile.modelSlots)
        let newLevelId = "level.\(profile.id).v\(version.replacingOccurrences(of: ".", with: "_"))"
        let parentIdx = min(profile.modelSlots.count - 1, max(0, profile.activeSlotIndex))
        let parentSlotId = profile.modelSlots[parentIdx].id
        let copy = source.copied(to: newLevelId)
        weights[newLevelId] = copy
        AILordWeightsStore.save(copy)

        profile.modelSlots[freeIndex] = AILordModelSlot(
            id: "\(profile.id).jezik.\(freeIndex)",
            kind: .trained,
            versionLabel: version,
            weightsLevelId: newLevelId,
            parentSlotId: parentSlotId,
            trainedAt: Date()
        )
        profile.activeSlotIndex = freeIndex
        profile.modelVersion += 1
        updateProfile(profile)
        objectWillChange.send()
        return newLevelId
    }

    /// Učitaj sa diska (UserDefaults za sada; kasnije SwiftData).
    func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(RosterSave.self, from: data) else {
            return
        }
        notebook = decoded.notebook
        var map: [String: AILordNotebook] = [:]
        for nb in decoded.notebooks ?? [] {
            map[nb.id] = nb
        }
        notebooks = map
        levels = decoded.levels
        profiles = migrateIconsAndColorsIfNeeded(decoded.profiles)
    }

    func level(for profile: AILordProfile) -> AILordLevel {
        if let found = levels.first(where: { $0.id == profile.levelId }) {
            var copy = found
            copy.migrateAndEnsureFloors()
            return copy
        }
        return .starter(id: profile.levelId)
    }

    /// Stari saveovi: svaki lord dobije Temelj i Osnovni vojni; ratovanje ostaje ili krene od 0.
    @discardableResult
    func ensureAllLevelFloors() -> Bool {
        var changed = false
        for profile in profiles {
            if !levels.contains(where: { $0.id == profile.levelId }) {
                levels.append(.starter(id: profile.levelId))
                changed = true
            }
        }
        for i in levels.indices {
            let before = levels[i]
            levels[i].migrateAndEnsureFloors()
            if levels[i] != before { changed = true }
        }
        if changed { objectWillChange.send() }
        return changed
    }

    func warfareDecisionCount(matchIds: [String]) -> Int {
        let records = matchIds.compactMap { MatchHistoryStore.shared.record(id: $0) }
        return AILordWarfareActions.decisionCount(in: records)
    }

    /// Ako su stari profili bez ikone/boje, dodaj im zadane vrijednosti.
    private func migrateIconsAndColorsIfNeeded(_ list: [AILordProfile]) -> [AILordProfile] {
        let defaults: [(String, String)] = [
            ("flame.fill", "E74C3C"),
            ("shield.fill", "7F8C8D"),
            ("dollarsign.circle.fill", "F1C40F"),
            ("scale.3d", "3498DB"),
            ("theatermasks.fill", "D35400"),
            ("person.3.fill", "27AE60"),
            ("bolt.fill", "F39C12"),
            ("ant.fill", "B7950B"),
            ("moon.fill", "8E44AD"),
            ("link", "1ABC9C")
        ]
        return list.enumerated().map { index, p in
            guard p.iconName == nil || p.colorHex == nil else { return p }
            let (icon, color) = index < defaults.count ? defaults[index] : ("person.fill", "808080")
            var copy = p
            copy.iconName = copy.iconName ?? icon
            copy.colorHex = copy.colorHex ?? color
            return copy
        }
    }

    /// Spremi – profili, bilježnice i leveli ostaju kroz partije.
    func save() {
        let extra = notebooks.values.sorted { $0.id < $1.id }
        let payload = RosterSave(notebook: notebook, notebooks: extra, levels: levels, profiles: profiles)
        guard let data = try? JSONEncoder().encode(payload) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
        UserDefaults.standard.set(rosterVersion, forKey: versionKey)
    }

    /// Dohvati profil po id.
    func profile(id: String) -> AILordProfile? {
        profiles.first { $0.id == id }
    }

    /// Ažuriraj profil (npr. nakon partije – recordGame).
    func updateProfile(_ profile: AILordProfile) {
        guard let i = profiles.firstIndex(where: { $0.id == profile.id }) else { return }
        profiles[i] = profile
        save()
    }

    /// Zabilježi rezultat partije za profil – učenje, postaje bolji.
    func recordGameResult(profileId: String, won: Bool) {
        guard var p = profile(id: profileId) else { return }
        p.recordGame(won: won)
        updateProfile(p)
    }

    /// Katalozi u bilježnici (bez upisa u traits).
    private func ensureCatalogLaw() {
        var nb = notebook
        GameCatalogLaw.ensureInNotebook(&nb)
        notebook = nb
    }

    /// Osvježi katalog-zakon u bilježnici (About / otvaranje treninga).
    func syncCatalogLaw() {
        ensureCatalogLaw()
        save()
    }

    /// Faza 1: lord prouči kataloge (zakon igre) — bilježnica + traits na aktivnom jeziku.
    @discardableResult
    func studyCatalogLaw(profileIds: [String]) -> [AITrainingNote] {
        ensureCatalogLaw()
        let lessons = GameCatalogLaw.lawLessons()
        var notes: [AITrainingNote] = []
        for id in profileIds {
            guard var profile = profile(id: id) else { continue }
            let wid = profile.activeWeightsLevelId
            guard var levelWeights = weights[wid] else { continue }
            for lesson in lessons {
                let applied = lesson.delta * styleScale(profile, trait: lesson.trait)
                levelWeights.nudgeTrait(lesson.trait, by: applied)
                notes.append(AITrainingNote(lordId: profile.id, lordName: profile.name, lesson: lesson, applied: applied))
            }
            weights[wid] = levelWeights
            AILordWeightsStore.save(levelWeights)
            profile.modelVersion += 1
            updateProfile(profile)
        }
        save()
        return notes
    }

    /// Faza 2: lekcije s partije (nakon kataloga).
    @discardableResult
    func train(
        profileIds: [String],
        lessons: [AIMatchLesson],
        matchIds: [String],
        studyCatalog: Bool = true
    ) -> [AITrainingNote] {
        var notes: [AITrainingNote] = []
        if studyCatalog {
            notes.append(contentsOf: studyCatalogLaw(profileIds: profileIds))
        } else {
            ensureCatalogLaw()
        }
        var pages = notebook.pages
        for lesson in lessons {
            pages.append(AILordNotebookPage(
                title: lesson.title,
                note: lesson.detail,
                matchId: matchIds.joined(separator: ",")
            ))
        }
        notebook.pages = Array(pages.suffix(120))

        for id in profileIds {
            guard var profile = profile(id: id) else { continue }
            let wid = profile.activeWeightsLevelId
            guard var levelWeights = weights[wid] else { continue }
            for lesson in lessons {
                let applied = lesson.delta * styleScale(profile, trait: lesson.trait)
                levelWeights.nudgeTrait(lesson.trait, by: applied)
                notes.append(AITrainingNote(lordId: profile.id, lordName: profile.name, lesson: lesson, applied: applied))
            }
            weights[wid] = levelWeights
            AILordWeightsStore.save(levelWeights)
            profile.modelVersion += 1
            profile.experienceLevel = min(99, profile.experienceLevel + 1)
            updateProfile(profile)
        }
        save()
        return notes
    }

    /// Trening: 1) novi jezik (kopija), 2) samo ratne lekcije i uzorci. Temelj 1.0 se ne dira.
    /// Bez ratnih odluka ne dira težine, inačicu, iskustvo ni Ratovanje.
    @discardableResult
    func trainFromMatches(
        profileIds: [String],
        matchIds: [String],
        judgments: [JudgedDecision] = [],
        epochs: Int = 12,
        studyCatalog: Bool = true,
        onStep: ((Int, Double) -> Void)? = nil
    ) -> [AITrainingNote] {
        var notes: [AITrainingNote] = []
        let vocabulary = notebook.vocabulary
        let records = matchIds.compactMap { MatchHistoryStore.shared.record(id: $0) }
        let warfareCount = AILordWarfareActions.decisionCount(in: records)
        // Bez ratnih odluka: težine, inačica, iskustvo i Ratovanje ostaju.
        guard warfareCount > 0 else {
            onStep?(max(1, epochs), 0.25)
            return notes
        }

        if studyCatalog {
            for id in profileIds {
                _ = openTrainingSlot(profileId: id)
            }
            onStep?(0, 0.05)
        } else {
            ensureCatalogLaw()
        }

        let lessons = AILordWarfareActions.warfareLessons(in: AIMatchReview.lessons(in: records))
        let judged = judgments.isEmpty ? AIMatchDecisionAnalysis.judge(records: records) : judgments

        struct SignedSample {
            var sample: AIPolicySample
            var quality: DecisionQuality
        }
        var signed: [SignedSample] = []
        let byDecisionId = Dictionary(uniqueKeysWithValues: judged.map { ($0.id, $0) })
        for record in records {
            let base = AIMatchPolicyTraining.samples(from: record, vocabulary: vocabulary)
            for sample in base {
                // Nađi quality po actionId+second ili default good za imitaciju bez ocjene.
                let hit = judged.first {
                    $0.matchId == record.id
                        && ($0.actionId == sample.actionId || $0.decision.second == sample.second)
                }
                let q = hit?.quality
                    ?? record.decisions?.first(where: { AIMatchPolicyTraining.resolvedActionId($0) == sample.actionId })?.quality
                    ?? .good
                signed.append(SignedSample(sample: sample, quality: q))
                _ = byDecisionId
            }
        }

        if !lessons.isEmpty {
            notes.append(contentsOf: train(
                profileIds: profileIds,
                lessons: lessons,
                matchIds: matchIds,
                studyCatalog: false
            ))
        }

        signed.removeAll { !AILordWarfareActions.isWarfareAction($0.sample.actionId) }

        guard !signed.isEmpty else {
            onStep?(max(1, epochs), 0.25)
            return notes
        }

        let steps = max(1, epochs)
        for step in 1...steps {
            var lossSum: Float = 0
            var n = 0
            for id in profileIds {
                guard let levelId = profile(id: id)?.activeWeightsLevelId, var w = weights[levelId] else { continue }
                for item in signed {
                    switch item.quality {
                    case .good:
                        lossSum += w.imitate(
                            stateFeatures: item.sample.state,
                            actionIndex: item.sample.actionIndex,
                            learningRate: 0.05
                        )
                    case .bad:
                        lossSum += w.reject(
                            stateFeatures: item.sample.state,
                            actionIndex: item.sample.actionIndex
                        )
                    case .neutral:
                        lossSum += w.imitate(
                            stateFeatures: item.sample.state,
                            actionIndex: item.sample.actionIndex,
                            learningRate: 0.015
                        )
                    }
                    n += 1
                }
                weights[levelId] = w
                if step == steps {
                    AILordWeightsStore.save(w)
                }
            }
            let avg = n > 0 ? Double(lossSum / Float(n)) : 0
            onStep?(step, min(5, avg) / 5)
        }

        let goodN = judged.filter { $0.quality == .good }.count
        let badN = judged.filter { $0.quality == .bad }.count
        notes.append(AITrainingNote(
            lordId: profileIds.first ?? "",
            lordName: "politika",
            lesson: AIMatchLesson(
                id: "policy-signed",
                title: "Politika s ocjenama",
                detail: "Ratnih uzoraka \(signed.count): \(goodN) dobrih, \(badN) loših (ostatak neutralno).",
                trait: "patience",
                delta: 0
            ),
            applied: Float(signed.count)
        ))
        raiseWarfare(profileIds: profileIds, sampleCount: warfareCount)
        save()
        return notes
    }

    /// Diže samo ratovanje. Temelj i osnovni vojni ostaju.
    private func raiseWarfare(profileIds: [String], sampleCount: Int) {
        guard sampleCount > 0 else { return }
        let bump = min(8.0, max(0.4, Double(min(sampleCount, 20)) * 0.2))
        var seen = Set<String>()
        for id in profileIds {
            guard let profile = profile(id: id) else { continue }
            guard seen.insert(profile.levelId).inserted else { continue }
            if let index = levels.firstIndex(where: { $0.id == profile.levelId }) {
                levels[index].migrateAndEnsureFloors()
                levels[index].raiseWarfare(by: bump)
            } else {
                var created = AILordLevel.starter(id: profile.levelId)
                created.raiseWarfare(by: bump)
                levels.append(created)
            }
        }
        objectWillChange.send()
    }

    /// Predviđanje: prvo katalog, zatim „što slijedi“ uz ograničen vid.
    @discardableResult
    func trainPrediction(
        profileIds: [String],
        matchIds: [String],
        sightSeconds: Int,
        epochs: Int = 12,
        studyCatalog: Bool = true,
        onStep: ((Int, Double, AIPredictionReport) -> Void)? = nil
    ) -> AIPredictionReport {
        if studyCatalog {
            for id in profileIds {
                _ = openTrainingSlot(profileId: id)
            }
            _ = studyCatalogLaw(profileIds: profileIds)
        } else {
            ensureCatalogLaw()
        }
        let vocabulary = notebook.vocabulary
        let records = matchIds.compactMap { MatchHistoryStore.shared.record(id: $0) }
        var lastReport = AIPredictionReport(
            trials: [], actionHits: 0, actionTotal: 0, meanValueError: nil, sightSeconds: sightSeconds
        )
        guard !records.isEmpty, !profileIds.isEmpty else {
            onStep?(max(1, epochs), 1, lastReport)
            return lastReport
        }

        let steps = max(1, epochs)
        for step in 1...steps {
            var lossSum: Float = 0
            var n = 0
            for id in profileIds {
                guard let levelId = profile(id: id)?.activeWeightsLevelId, var w = weights[levelId] else { continue }
                let loss = AIMatchPrediction.trainStep(
                    weights: &w,
                    records: records,
                    vocabulary: vocabulary,
                    sightSeconds: sightSeconds
                )
                weights[levelId] = w
                lossSum += loss
                n += 1
                if step == steps {
                    AILordWeightsStore.save(w)
                    if var profile = profile(id: id) {
                        profile.modelVersion += 1
                        updateProfile(profile)
                    }
                }
                if let w = weights[levelId] {
                    lastReport = AIMatchPrediction.evaluate(
                        weights: w,
                        records: records,
                        vocabulary: vocabulary,
                        sightSeconds: sightSeconds
                    )
                }
            }
            let avg = n > 0 ? Double(lossSum / Float(n)) : 0
            onStep?(step, min(5, avg) / 5, lastReport)
        }
        save()
        return lastReport
    }

    /// Samo ocjena predviđanja (bez upisa težina), uz ograničen vid.
    func evaluatePrediction(profileId: String, matchIds: [String], sightSeconds: Int) -> AIPredictionReport {
        let vocabulary = notebook.vocabulary
        let records = matchIds.compactMap { MatchHistoryStore.shared.record(id: $0) }
        guard let levelId = profile(id: profileId)?.activeWeightsLevelId,
              let w = weights[levelId] else {
            return AIPredictionReport(
                trials: [], actionHits: 0, actionTotal: 0, meanValueError: nil, sightSeconds: sightSeconds
            )
        }
        return AIMatchPrediction.evaluate(
            weights: w,
            records: records,
            vocabulary: vocabulary,
            sightSeconds: sightSeconds
        )
    }

    /// Jedan korak treninga. Zadnji korak upiše inačicu, level i bilježnicu.
    func absorb(profileIds: [String], lessons: [AIMatchLesson], fraction: Float, commit: Bool) {
        if commit {
            // Katalog već proučen u studyCatalogLaw prije petlje partije.
            ensureCatalogLaw()
            var pages = notebook.pages
            for lesson in lessons {
                pages.append(AILordNotebookPage(title: lesson.title, note: lesson.detail, matchId: ""))
            }
            notebook.pages = Array(pages.suffix(120))
        }
        for id in profileIds {
            guard var profile = profile(id: id) else { continue }
            let wid = profile.activeWeightsLevelId
            guard var levelWeights = weights[wid] else { continue }
            for lesson in lessons {
                let step = lesson.delta * styleScale(profile, trait: lesson.trait) * fraction
                levelWeights.nudgeTrait(lesson.trait, by: step)
            }
            weights[wid] = levelWeights
            if commit {
                AILordWeightsStore.save(levelWeights)
                profile.modelVersion += 1
                profile.experienceLevel = min(99, profile.experienceLevel + 1)
                updateProfile(profile)
            }
        }
        if commit { save() }
    }

    /// Bez stilskog boosta — ponašanje dolazi iz partija / politike, ne iz hardkodiranog stila.
    private func styleScale(_ profile: AILordProfile, trait: String) -> Float {
        _ = profile
        _ = trait
        return 1
    }

    /// Obriši istrenirane jezike; temelj 1.0 ostaje. Bilježnica (katalog ostaje).
    @discardableResult
    func resetKnowledge(profileIds: [String]) -> Int {
        var cleared = 0
        for id in profileIds {
            guard var profile = profile(id: id) else { continue }
            profile.ensureModelSlots()
            for i in 1..<profile.modelSlots.count {
                let wid = profile.modelSlots[i].weightsLevelId
                if !wid.isEmpty {
                    weights.removeValue(forKey: wid)
                }
                profile.modelSlots[i] = .empty(profileId: profile.id, index: i)
            }
            profile.activeSlotIndex = 0
            profile.experienceLevel = 1
            profile.modelVersion = max(1, profile.modelVersion + 1)
            if let index = levels.firstIndex(where: { $0.id == profile.levelId }) {
                levels[index].resetWarfareKeepingFloors()
            } else {
                levels.append(.starter(id: profile.levelId))
            }
            if let i = profiles.firstIndex(where: { $0.id == id }) {
                profiles[i] = profile
            }
            cleared += 1
        }
        notebook.pages.removeAll { $0.matchId != GameCatalogLaw.pageMatchId }
        ensureCatalogLaw()
        if cleared > 0 { save() }
        objectWillChange.send()
        return cleared
    }

    /// Eksperimentiranje: isproba nekoliko kratkih treninga (epoch), mjeri točnost predviđanja, zadrži najbolji.
    @discardableResult
    func runExperiments(
        profileIds: [String],
        matchIds: [String],
        judgments: [JudgedDecision],
        sightSeconds: Int,
        onActivity: ((AIExperimentActivity) -> Void)? = nil,
        onTrial: ((AIExperimentTrial) -> Void)? = nil
    ) -> AIExperimentReport {
        var log: [AIExperimentActivity] = []
        func announce(_ phase: String, _ detail: String, lordId: String? = nil) {
            let name = lordId.flatMap { profile(id: $0)?.name } ?? profileIds.compactMap { profile(id: $0)?.name }.joined(separator: ", ")
            let entry = AIExperimentActivity(
                id: "act-\(log.count)-\(phase)",
                lordName: name.isEmpty ? "Lord" : name,
                phase: phase,
                detail: detail
            )
            log.append(entry)
            onActivity?(entry)
        }

        // Faza 1: novi jezik + katalog. Faza 2: varijante partije na tom jeziku.
        for id in profileIds {
            let ver = profile(id: id)?.activeVersionLabel ?? "?"
            announce("Jezik", "Otvara novi jezik (kopija aktivnog → trening). Prije: \(ver).", lordId: id)
            _ = openTrainingSlot(profileId: id)
            let after = profile(id: id)?.activeVersionLabel ?? "?"
            announce("Jezik", "Aktivan jezik sada \(after).", lordId: id)
        }
        announce("Katalog", "Proučava katalog-zakon (hrana, podloga, teren, limiti…).")
        _ = studyCatalogLaw(profileIds: profileIds)
        announce("Katalog", "Katalog upisan u težine / bilježnicu.")

        let sight = max(5, sightSeconds)
        let epochVariants = [4, 8, 12, 16]
        guard let firstId = profileIds.first,
              let firstName = profile(id: firstId)?.name,
              !matchIds.isEmpty else {
            return AIExperimentReport(trials: [], bestLabel: nil, bestAccuracy: 0, applied: false, activityLog: log)
        }

        // Snimka težina nakon kataloga, prije pokusa na partiji.
        var backup: [String: AILordWeights] = [:]
        for id in profileIds {
            guard let levelId = profile(id: id)?.activeWeightsLevelId, let w = weights[levelId] else { continue }
            backup[levelId] = w
        }

        func restore(_ bag: [String: AILordWeights]) {
            for (levelId, w) in bag {
                weights[levelId] = w
            }
        }

        func makeTrial(id: String, label: String, epochs: Int, report: AIPredictionReport) -> AIExperimentTrial {
            let hits = report.trials.filter(\.actionHit).prefix(3).map { shortPred($0) }.joined(separator: " · ")
            let misses = report.trials.filter { !$0.actionHit }.prefix(2).map { shortPred($0) }.joined(separator: " · ")
            var note = "\(firstName) gleda \(sight)s snimke, pogađa potez."
            if !hits.isEmpty { note += " Pogodak: \(hits)." }
            if !misses.isEmpty { note += " Promašaj: \(misses)." }
            return AIExperimentTrial(
                id: id,
                label: label,
                epochs: epochs,
                accuracy: report.actionAccuracy,
                actionHits: report.actionHits,
                actionTotal: report.actionTotal,
                kept: false,
                predictions: Array(report.trials.prefix(24)),
                lordNote: note
            )
        }

        func shortPred(_ t: AIPredictionTrial) -> String {
            let p = t.predictedActionId.replacingOccurrences(of: "action:build:", with: "gradi ")
                .replacingOccurrences(of: "action:", with: "")
            let a = t.actualActionId.replacingOccurrences(of: "action:build:", with: "gradi ")
                .replacingOccurrences(of: "action:", with: "")
            return t.actionHit ? p : "\(p)≠\(a)"
        }

        var trials: [AIExperimentTrial] = []

        // Baseline bez dodatnog treninga.
        restore(backup)
        announce("Mjerenje", "\(firstName): baseline — predviđa bez dodatnog treninga na partiji.")
        let base = evaluatePrediction(profileId: firstId, matchIds: matchIds, sightSeconds: sight)
        let baseTrial = makeTrial(id: "baseline", label: "Bez treninga", epochs: 0, report: base)
        trials.append(baseTrial)
        announce("Rezultat", baseTrial.lordNote, lordId: firstId)
        onTrial?(baseTrial)

        var bestAccuracy = base.actionAccuracy
        var bestWeights = backup
        var bestLabel = baseTrial.label
        var bestPredictions = baseTrial.predictions

        for epochs in epochVariants {
            restore(backup)
            announce("Trening", "\(firstName): uči na snimkama — \(epochs) epoha (imitacija / kazna).")
            _ = trainFromMatches(
                profileIds: profileIds,
                matchIds: matchIds,
                judgments: judgments,
                epochs: epochs,
                studyCatalog: false,
                onStep: nil
            )
            announce("Mjerenje", "\(firstName): nakon \(epochs) epoha ponovno predviđa (vid \(sight)s).")
            let report = evaluatePrediction(profileId: firstId, matchIds: matchIds, sightSeconds: sight)
            let trial = makeTrial(id: "epochs-\(epochs)", label: "\(epochs) epoha", epochs: epochs, report: report)
            trials.append(trial)
            announce("Rezultat", "\(trial.label): \(trial.actionHits)/\(trial.actionTotal) (\(Int((trial.accuracy * 100).rounded()))%). \(trial.lordNote)", lordId: firstId)
            onTrial?(trial)
            if report.actionAccuracy > bestAccuracy + 1e-6 {
                bestAccuracy = report.actionAccuracy
                bestLabel = trial.label
                bestPredictions = trial.predictions
                bestWeights = [:]
                for id in profileIds {
                    guard let levelId = profile(id: id)?.activeWeightsLevelId, let w = weights[levelId] else { continue }
                    bestWeights[levelId] = w
                }
            }
        }

        // Primijeni najbolje težine (ili vrati baseline).
        let applyBag = bestWeights.isEmpty ? backup : bestWeights
        restore(applyBag)
        for (_, w) in applyBag {
            AILordWeightsStore.save(w)
        }
        announce("Zadržano", "Najbolje: \(bestLabel) (\(Int((bestAccuracy * 100).rounded()))%). Težine upisane u aktivni jezik.")
        objectWillChange.send()

        var marked = trials
        if let i = marked.firstIndex(where: { $0.label == bestLabel }) {
            marked[i].kept = true
            bestPredictions = marked[i].predictions
        }
        return AIExperimentReport(
            trials: marked,
            bestLabel: bestLabel,
            bestAccuracy: bestAccuracy,
            applied: true,
            activityLog: log,
            bestPredictions: bestPredictions
        )
    }

    /// Jedna živa ocjena u solo treningu (aktivni jezik).
    @discardableResult
    func applyLiveJudgment(
        profileId: String,
        stateFeatures: [Float],
        actionId: String,
        quality: DecisionQuality
    ) -> Bool {
        guard let profile = profile(id: profileId),
              var w = weights[profile.activeWeightsLevelId],
              let actionIndex = notebook.vocabulary.actions.firstIndex(of: actionId)
        else { return false }
        switch quality {
        case .good:
            _ = w.imitate(stateFeatures: stateFeatures, actionIndex: actionIndex, learningRate: 0.06)
        case .bad:
            _ = w.reject(stateFeatures: stateFeatures, actionIndex: actionIndex, learningRate: 0.05)
        case .neutral:
            _ = w.imitate(stateFeatures: stateFeatures, actionIndex: actionIndex, learningRate: 0.02)
        }
        weights[profile.activeWeightsLevelId] = w
        AILordWeightsStore.save(w)
        objectWillChange.send()
        return true
    }

    /// Dodaj novi profil (npr. custom bot).
    func addProfile(_ profile: AILordProfile) {
        guard !profiles.contains(where: { $0.id == profile.id }) else { return }
        profiles.append(profile)
        if !levels.contains(where: { $0.id == profile.levelId }) {
            levels.append(.starter(id: profile.levelId))
        } else if let i = levels.firstIndex(where: { $0.id == profile.levelId }) {
            levels[i].migrateAndEnsureFloors()
        }
        if weights[profile.levelId] == nil {
            let empty = SystemAIRoster.emptyMatrixLevelIds.contains(profile.levelId)
            weights[profile.levelId] = AILordWeightsStore.loadOrCreate(
                levelId: profile.levelId,
                vocabulary: notebook.vocabulary,
                emptyIfMissing: empty
            )
        }
        save()
    }

    /// 16 lordova + Akademija + sustavni modeli.
    private func installDefaultRoster() {
        notebook = AILordRoster.makeNotebook()
        notebooks = [:]
        levels = AILordRoster.makeLevels()
        profiles = AILordRoster.makeProfiles()
        save()
    }

    /// Dopuni Akademiju i sustavne modele ako fale (stari save ili fresh install).
    private func ensureExtraAIRosters() {
        var changed = false
        changed = mergeRoster(
            notebooks: AcademyAIRoster.makeNotebooks() + SystemAIRoster.makeNotebooks(),
            levels: AcademyAIRoster.makeLevels() + SystemAIRoster.makeLevels(),
            profiles: AcademyAIRoster.makeProfiles() + SystemAIRoster.makeProfiles()
        ) || changed
        if changed { objectWillChange.send() }
    }

    @discardableResult
    private func mergeRoster(
        notebooks extraNotebooks: [AILordNotebook],
        levels extraLevels: [AILordLevel],
        profiles extraProfiles: [AILordProfile]
    ) -> Bool {
        var changed = false
        for nb in extraNotebooks {
            if notebooks[nb.id] == nil {
                notebooks[nb.id] = nb
                changed = true
            }
        }
        for level in extraLevels {
            if !levels.contains(where: { $0.id == level.id }) {
                var seeded = level
                seeded.migrateAndEnsureFloors()
                levels.append(seeded)
                changed = true
            }
        }
        for profile in extraProfiles {
            if !profiles.contains(where: { $0.id == profile.id }) {
                profiles.append(profile)
                changed = true
            } else if let i = profiles.firstIndex(where: { $0.id == profile.id }) {
                var existing = profiles[i]
                if existing.notebookId != profile.notebookId || existing.levelId != profile.levelId {
                    existing.notebookId = profile.notebookId
                    existing.levelId = profile.levelId
                    profiles[i] = existing
                    changed = true
                }
            }
        }
        return changed
    }
}
