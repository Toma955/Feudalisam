//
//  AITrainingView.swift
//  Feudalism
//
//  1. Odaberi lordove. 2. Mod: analiza, učenje, predviđanje, odlučivanje, eksperimentiranje, solo.
//

import SwiftUI

enum TrainingMode: String, CaseIterable, Identifiable {
    case analysis
    case learning
    case prediction
    case decision
    case experiment
    case soloLive

    var id: String { rawValue }

    var title: String {
        switch self {
        case .analysis: return "Analiza"
        case .learning: return "Učenje"
        case .prediction: return "Predviđanje"
        case .decision: return "Odlučivanje"
        case .experiment: return "Eksperimentiranje"
        case .soloLive: return "Solo trening"
        }
    }

    var icon: String {
        switch self {
        case .analysis: return "magnifyingglass"
        case .learning: return "graduationcap"
        case .prediction: return "eye"
        case .decision: return "arrow.triangle.branch"
        case .experiment: return "flask.fill"
        case .soloLive: return "person.fill.checkmark"
        }
    }
}

private struct TrainSample: Identifiable {
    let step: Int
    let loss: Double
    let strength: Double
    var id: Int { step }
}

final class TrainingSession: ObservableObject {
    static let shared = TrainingSession()
    @Published var phase = 0
    @Published var mode: TrainingMode = .analysis
    @Published var selectedLords: Set<String> = []
    /// Snimke partija za trening (MatchHistoryRecord.id).
    @Published var selectedMatchIds: Set<String> = []
    @Published var training = false
    /// 0…1 po modu. Nil = još nije kliknut / nije počeo — island ne piše %.
    @Published var progress: [TrainingMode: Double] = [:]

    func hasProgress(for mode: TrainingMode) -> Bool {
        progress[mode] != nil
    }

    func percent(for mode: TrainingMode) -> Int {
        Int(((progress[mode] ?? 0) * 100).rounded())
    }

    func setProgress(_ mode: TrainingMode, _ value: Double) {
        var next = progress
        next[mode] = min(1, max(0, value))
        progress = next
    }

    /// Pri kliku na modus: prvi put pokaži 0%.
    func beginMode(_ mode: TrainingMode) {
        if progress[mode] == nil {
            setProgress(mode, 0)
        }
        self.mode = mode
    }

    func clearAllProgress() {
        progress = [:]
    }

    func selectMatchForTraining(id: String) {
        selectedMatchIds = [id]
        mode = .analysis
        requestJumpToTraining()
    }

    /// MainMenu otvara island Trening kad je true.
    @Published var jumpToTraining = false
    /// Brojač — pouzdano otvara Trening nakon remounta izbornika (npr. Završi i ocijeni).
    @Published var jumpToTrainingTick: Int = 0
    /// Rezultat Analize: dobre / loše odluke (Učenje ih koristi).
    @Published var judgments: [JudgedDecision] = []
    /// Rezultat Predviđanja: pogodci / promašaji.
    @Published var predictionReport: AIPredictionReport?
    /// Koliko sekundi snimke lord smije vidjeti (ostatak mu je skriven).
    @Published var predictionSightSeconds: Int = 30
    /// Rezultat Eksperimentiranja: usporedba varijanti treninga.
    @Published var experimentReport: AIExperimentReport?
    /// Živi dnevnik: što lord radi tijekom eksperimenta.
    @Published var experimentActivity: [AIExperimentActivity] = []
    /// Koji pokus je otvoren za detalj poteza.
    @Published var experimentExpandedTrialId: String?
    /// Nakon eksperimentalne partije: snimka za Da/Ne pregled.
    @Published var experimentReviewMatchId: String? = nil
    @Published var experimentReviewJudgments: [JudgedDecision] = []
    /// Lord za eksperimentalni setup (mapa + resursi). MainMenu otvara SoloSetup mapa.
    @Published var pendingExperimentLordId: String? = nil
    /// Brojač — svaki klik pouzdano otvara izbor mape (ne snimke).
    @Published var experimentSetupTick: Int = 0
    /// Lord za solo trening setup (mapa + resursi).
    @Published var pendingSoloTrainingLordId: String? = nil
    /// Brojač — otvara SoloSetup za solo trening.
    @Published var soloTrainingSetupTick: Int = 0
    /// Cilj partije u treningu (ekonomski / vojni).
    @Published var trainingGoal: TrainingGoal = .standard
    @Published var goalKindFilter: TrainingGoalKind = .economic

    /// Otvori izbor mape i resursa prije eksperimentalne partije.
    func requestExperimentMatchSetup() {
        guard let id = selectedLords.first, selectedLords.count == 1 else { return }
        pendingSoloTrainingLordId = nil
        pendingExperimentLordId = id
        experimentSetupTick += 1
    }

    /// Otvori izbor mape i resursa prije solo treninga.
    func requestSoloTrainingSetup() {
        guard let id = selectedLords.first, selectedLords.count == 1 else { return }
        pendingExperimentLordId = nil
        pendingSoloTrainingLordId = id
        soloTrainingSetupTick += 1
    }

    /// Partija gotova → otvori trening na Eksperimentiranje s pregledom poteza.
    func openExperimentReview(matchId: String) {
        mode = .experiment
        experimentReviewMatchId = matchId
        if let record = MatchHistoryStore.shared.record(id: matchId) {
            experimentReviewJudgments = AIMatchDecisionAnalysis.judge(record: record).map {
                var j = $0
                // Počni bez fiksne ocjene — korisnik bira Da/Ne.
                if $0.decision.quality == nil {
                    j.quality = .neutral
                    j.reason = "Ocijeni: Da ili Ne."
                }
                return j
            }
        } else {
            experimentReviewJudgments = []
        }
        requestJumpToTraining()
    }

    /// Eksperiment završen, ali snimka nije spremljena — i dalje otvori panel.
    func openExperimentReviewEmpty() {
        mode = .experiment
        experimentReviewMatchId = "experiment.pending"
        experimentReviewJudgments = []
        requestJumpToTraining()
    }

    func requestJumpToTraining() {
        jumpToTraining = true
        jumpToTrainingTick += 1
    }

    func setExperimentReviewQuality(id: String, quality: DecisionQuality) {
        guard let i = experimentReviewJudgments.firstIndex(where: { $0.id == id }) else { return }
        experimentReviewJudgments[i].quality = quality
        experimentReviewJudgments[i].reason = quality == .good ? "Da — dobar potez." : quality == .bad ? "Ne — loš potez." : "Bez ocjene."
    }

    /// Spremi ocjene u snimku i označi je za učenje.
    @discardableResult
    func commitExperimentReview() -> Bool {
        guard let matchId = experimentReviewMatchId else { return false }
        AIMatchDecisionAnalysis.persistJudgments(experimentReviewJudgments, into: MatchHistoryStore.shared)
        selectedMatchIds.insert(matchId)
        judgments = experimentReviewJudgments
        experimentReviewMatchId = nil
        setProgress(.experiment, 1)
        return true
    }
}

struct AITrainingView: View {
    @EnvironmentObject private var gameState: GameState
    @ObservedObject private var lords = AILordProfileStore.shared
    @ObservedObject private var history = MatchHistoryStore.shared
    @ObservedObject private var session = TrainingSession.shared

    @State private var samples: [TrainSample] = []
    @State private var trained = false
    @State private var statusLine = ""
    @State private var resetLine = ""
    @State private var analyzed = false
    @State private var matchQuery = ""

    private var training: Bool {
        get { session.training }
        nonmutating set { session.training = newValue }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            lordPhase
            matchPhase
            if !session.selectedLords.isEmpty || session.experimentReviewMatchId != nil {
                trainPhase
            }
        }
        // Katalozi su UI u Aboutu; ovdje samo upisujemo zakon u bilježnicu lordova.
        .onAppear {
            lords.syncCatalogLaw()
            history.reloadFromDisk()
        }
        .onChange(of: session.mode) { _ in lords.syncCatalogLaw() }
    }

    private var lordPhase: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("1. Označi AI lordove koje želiš trenirati.")
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.8))
            HStack(spacing: 8) {
                actionButton(
                    "Označi sve",
                    enabled: !session.training && !lords.profiles.isEmpty
                ) { selectAllLords() }
                actionButton(
                    "Odznači",
                    enabled: !session.training && !session.selectedLords.isEmpty
                ) { clearSelectedLords() }
                Spacer(minLength: 0)
                Text("\(session.selectedLords.count)/\(lords.profiles.count)")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.55))
            }
            Text("Učenje trenira samo označene. Temelj i osnovni vojni ostaju; Učenje diže ratovanje.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 8)], spacing: 8) {
                    ForEach(lords.profiles) { profile in
                        lordToggleRow(profile)
                    }
                }
            }
            .frame(maxHeight: 280)
            if !session.selectedLords.isEmpty {
                actionButton(
                    "Resetiraj znanje označenih",
                    enabled: !session.training
                ) { resetSelectedKnowledge() }
                Text("Briše istrenirane težine, ratovanje i bilježnicu (osim katalog-zakona). Temelj i osnovni vojni ostaju. Lord ostaje; ratovanje uči ispočetka.")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                if !resetLine.isEmpty {
                    Text(resetLine)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color(red: 0.55, green: 0.85, blue: 0.55))
                }
            }
        }
    }

    private var matchPhase: some View {
        Group {
            if session.mode == .soloLive {
                EmptyView()
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("2. Označi snimljene partije.")
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.8))
                    Text(matchModeHint)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.55))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L("training_save_folder"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.7))
                        Text(MatchHistoryStore.playerFacingSaveFolderPath)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.yellow.opacity(0.9))
                            .textSelection(.enabled)
                        Text(L("quick_match_save_files"))
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    if history.summaries.isEmpty {
                        Text("Nema snimki. Uključi Snimi u partiji, odigraj, pa se vrati ovdje.")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.55))
                    } else {
                        TextField(L("training_find_match"), text: $matchQuery)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                        if filteredTrainingSummaries.isEmpty {
                            Text(L("training_no_match"))
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.55))
                        } else {
                            ScrollView {
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 8)], spacing: 8) {
                                    ForEach(filteredTrainingSummaries) { summary in
                                        toggleRow(
                                            title: summary.title,
                                            detail: "\(summary.mapLabel) · \(summary.frameCount) okvira · \(summary.partyLabel)",
                                            on: session.selectedMatchIds.contains(summary.id)
                                        ) {
                                            toggleMatch(summary.id)
                                        }
                                    }
                                }
                            }
                            .frame(maxHeight: 180)
                        }
                    }
                }
            }
        }
    }

    private var trainPhase: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch session.mode {
            case .analysis:
                analysisMode
            case .learning:
                learningMode
            case .prediction:
                predictionMode
            case .decision:
                modePanel("Odlučivanje", "Lord iz predviđanja bira potez.")
            case .experiment:
                experimentMode
            case .soloLive:
                soloLiveMode
            }
        }
    }

    private var filteredTrainingSummaries: [MatchHistorySummary] {
        let query = matchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return history.summaries }
        return history.summaries.filter { summary in
            summary.title.localizedCaseInsensitiveContains(query)
                || summary.mapLabel.localizedCaseInsensitiveContains(query)
                || summary.partyLabel.localizedCaseInsensitiveContains(query)
                || summary.id.localizedCaseInsensitiveContains(query)
        }
    }

    private func L(_ key: String) -> String {
        LocalizedStrings.string(for: key, language: gameState.appLanguage)
    }

    private var matchModeHint: String {
        switch session.mode {
        case .analysis:
            return "Analiza: ocjenjuje je li svaka odluka bila dobra ili loša."
        case .learning:
            return "Učenje: lord trenira na označenim partijama (koristi ocjene iz Analize)."
        case .prediction:
            return "Predviđanje: lord gleda situaciju i pogađa što slijedi (potez + ishod)."
        case .decision:
            return "Odlučivanje: lord iz predviđanja bira potez."
        case .experiment:
            return "Eksperimentiranje: isproba više varijanti treninga i zadrži najbolju."
        case .soloLive:
            return "Solo trening: lord igra uživo; na svaki potez pauza pa kažeš Dobro ili Loše."
        }
    }

    private var soloLiveMode: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Označi točno jednog lorda, postavi cilj, pa izaberi mapu. On igra; kad nešto napravi, vrijeme stane — Dobro nagrađuje, Loše kažnjava i vraća potez.")
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.7))
            trainingGoalPicker
            actionButton(
                "Izaberi mapu i pokreni",
                enabled: session.selectedLords.count == 1 && !session.training
            ) { startSoloLive() }
            if session.selectedLords.count != 1 {
                Text("Označi točno jednog AI lorda (korak 1).")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
            }
            if !statusLine.isEmpty {
                Text(statusLine)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.65))
            }
        }
    }

    private var experimentMode: some View {
        VStack(alignment: .leading, spacing: 10) {
            if session.experimentReviewMatchId != nil {
                experimentReviewPanel
            } else {
                Text("Otvori se izbor mape (ne snimke) i resursa. Zatim gledaj lorda — kamera slobodna. Kad završiš, Da / Ne za učenje.")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.7))
                trainingGoalPicker
                actionButton(
                    "Izaberi mapu i pokreni eksperiment",
                    enabled: session.selectedLords.count == 1 && !session.training
                ) { startExperimentMatch() }
                if session.selectedLords.count != 1 {
                    Text("Označi točno jednog AI lorda (korak 1).")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.55))
                }
                Text("Ili: offline pokusi na snimkama (epohe / točnost).")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.top, 6)
                sightSlider
                actionButton(
                    "Pokreni offline eksperimente",
                    enabled: canTrain
                ) { startExperiments() }
                if session.selectedLords.isEmpty {
                    Text("Označi lordove (korak 1).")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.65))
                } else if session.selectedMatchIds.isEmpty {
                    Text("Za offline: označi snimljene partije (korak 2).")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.65))
                }
                if !statusLine.isEmpty {
                    Text(statusLine)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.65))
                }
                if !session.experimentActivity.isEmpty {
                    experimentActivityLog
                }
                if let report = session.experimentReport {
                    experimentSummary(report)
                    experimentList(report)
                    if !report.bestPredictions.isEmpty {
                        experimentLordMoves(report.bestPredictions, title: "Što je lord radio (najbolja varijanta)")
                    }
                }
            }
        }
    }

    private var experimentReviewPanel: some View {
        let title = session.experimentReviewMatchId.flatMap { history.record(id: $0)?.title } ?? "Eksperiment"
        let good = session.experimentReviewJudgments.filter { $0.quality == .good }.count
        let bad = session.experimentReviewJudgments.filter { $0.quality == .bad }.count
        return VStack(alignment: .leading, spacing: 10) {
            Text("Pregled poteza · \(title)")
                .font(.custom("Georgia", size: 18))
                .foregroundStyle(.white.opacity(0.95))
            Text("Za svaki potez: Da (dobar) ili Ne (loš). Spremi → eksperimentalna partija ide u učenje.")
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.7))
            HStack(spacing: 12) {
                Text("Da \(good)")
                    .foregroundStyle(Color(red: 0.45, green: 0.82, blue: 0.45))
                Text("Ne \(bad)")
                    .foregroundStyle(Color(red: 0.95, green: 0.4, blue: 0.35))
                Spacer()
            }
            .font(.system(size: 14, weight: .semibold, design: .monospaced))
            if session.experimentReviewJudgments.isEmpty {
                Text("Nema snimljenih poteza u ovoj partiji.")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(session.experimentReviewJudgments) { item in
                            experimentReviewRow(item)
                        }
                    }
                }
                .frame(maxHeight: 320)
            }
            HStack(spacing: 10) {
                actionButton("Odustani", enabled: true) {
                    session.experimentReviewMatchId = nil
                    session.experimentReviewJudgments = []
                    statusLine = "Pregled odbačen — snimka ostaje u Povijesti."
                }
                actionButton(
                    "Spremi za učenje",
                    enabled: !session.experimentReviewJudgments.isEmpty
                ) {
                    if session.commitExperimentReview() {
                        statusLine = "Eksperimentalna partija spremljena i označena za učenje."
                        analyzed = true
                    }
                }
            }
            if !statusLine.isEmpty {
                Text(statusLine)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.65))
            }
        }
    }

    private func experimentReviewRow(_ item: JudgedDecision) -> some View {
        let color: Color = {
            switch item.quality {
            case .good: return Color(red: 0.45, green: 0.82, blue: 0.45)
            case .bad: return Color(red: 0.95, green: 0.4, blue: 0.35)
            case .neutral: return .white.opacity(0.45)
            }
        }()
        return HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(item.decision.second)s · \(item.decision.actor)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.5))
                Text(item.decision.action)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button {
                session.setExperimentReviewQuality(id: item.id, quality: .good)
            } label: {
                Text("Da")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(item.quality == .good ? .black : .white.opacity(0.85))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(item.quality == .good ? Color.yellow : Color.white.opacity(0.1), in: Capsule())
            }
            .buttonStyle(.plain)
            Button {
                session.setExperimentReviewQuality(id: item.id, quality: .bad)
            } label: {
                Text("Ne")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(item.quality == .bad ? .black : .white.opacity(0.85))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(item.quality == .bad ? Color(red: 0.95, green: 0.55, blue: 0.4) : Color.white.opacity(0.1), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }

    private func startExperimentMatch() {
        guard session.selectedLords.count == 1 else { return }
        statusLine = "Izaberi mapu i resurse…"
        session.setProgress(.experiment, 0.05)
        session.requestExperimentMatchSetup()
    }

    private var experimentActivityLog: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Dnevnik lorda")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(session.experimentActivity.suffix(40)) { entry in
                        HStack(alignment: .top, spacing: 8) {
                            Text(entry.phase)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.yellow.opacity(0.9))
                                .frame(width: 72, alignment: .leading)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(entry.lordName)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.8))
                                Text(entry.detail)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.6))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .frame(maxHeight: 160)
        }
        .padding(10)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }

    private func experimentSummary(_ report: AIExperimentReport) -> some View {
        let pct = Int((report.bestAccuracy * 100).rounded())
        return HStack(spacing: 12) {
            Text("Najbolje: \(report.bestLabel ?? "—")")
                .foregroundStyle(.white.opacity(0.9))
            Text("\(pct)%")
                .foregroundStyle(Color(red: 0.45, green: 0.82, blue: 0.45))
            if report.applied {
                Text("primijenjeno")
                    .foregroundStyle(.yellow.opacity(0.9))
            }
            Spacer()
        }
        .font(.system(size: 14, weight: .semibold, design: .monospaced))
    }

    private func experimentList(_ report: AIExperimentReport) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(report.trials) { trial in
                    experimentRow(trial)
                }
            }
        }
        .frame(maxHeight: 280)
    }

    private func experimentRow(_ trial: AIExperimentTrial) -> some View {
        let pct = Int((trial.accuracy * 100).rounded())
        let color: Color = trial.kept
            ? Color(red: 0.45, green: 0.82, blue: 0.45)
            : .white.opacity(0.55)
        let open = session.experimentExpandedTrialId == trial.id
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                session.experimentExpandedTrialId = open ? nil : trial.id
            } label: {
                HStack {
                    Text(trial.kept ? "★" : "·")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(color)
                    Text(trial.label)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                    Spacer()
                    Text("\(trial.actionHits)/\(trial.actionTotal)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.5))
                    Text("\(pct)%")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(color)
                    Image(systemName: open ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
            .buttonStyle(.plain)
            if !trial.lordNote.isEmpty {
                Text(trial.lordNote)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if open, !trial.predictions.isEmpty {
                experimentLordMoves(trial.predictions, title: nil)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(trial.kept ? 0.14 : 0.06), in: RoundedRectangle(cornerRadius: 10))
    }

    private func experimentLordMoves(_ trials: [AIPredictionTrial], title: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
            }
            ForEach(trials.prefix(16)) { trial in
                predictionRow(trial)
            }
        }
    }

    private var analysisMode: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Analiza nije trening — lord uči koje su odluke bile dobre, a koje loše.")
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.7))
            actionButton(
                "Ocijeni odluke",
                enabled: !session.training && !session.selectedMatchIds.isEmpty
            ) { analyze() }
            if session.selectedMatchIds.isEmpty {
                Text("Odaberi barem jednu snimljenu partiju.")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
            }
            if analyzed {
                judgmentSummary
                judgmentList
            }
            if !statusLine.isEmpty {
                Text(statusLine)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.65))
            }
        }
    }

    private var learningMode: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Učenje trenira ratovanje označenih lordova: dobre ratne odluke se jačaju, loše se kažnjavaju. Temelj i osnovni vojni ostaju.")
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.7))
            actionButton(
                "Treniraj lordove",
                enabled: canTrain
            ) { startTraining() }
            if session.selectedLords.isEmpty {
                Text("Označi lordove (korak 1).")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.65))
            } else if session.selectedMatchIds.isEmpty {
                Text("Označi snimljene partije (korak 2).")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.65))
            } else if !analyzed && session.judgments.isEmpty {
                Text("Preporuka: prvo Analiza → Ocijeni odluke, pa Učenje.")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.65))
            } else if trained {
                Text("Trening je upisan. Ratovanje označenih lordova vidiš u koraku 1.")
                    .font(.custom("Georgia", size: 16))
                    .foregroundStyle(.white.opacity(0.92))
            }
            if !statusLine.isEmpty {
                Text(statusLine)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.65))
            }
            if !samples.isEmpty {
                trainingGraph
            }
        }
    }

    private var predictionMode: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Lord ne vidi cijelu partiju — samo onoliko sekundi koliko mu daš. Iz toga pogađa što slijedi.")
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.7))
            sightSlider
            HStack(spacing: 10) {
                actionButton(
                    "Pokreni predviđanje",
                    enabled: canPredict
                ) { runPrediction() }
                actionButton(
                    "Treniraj predviđanje",
                    enabled: canTrain
                ) { startPredictionTraining() }
            }
            if session.selectedLords.isEmpty {
                Text("Označi lordove (korak 1).")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.65))
            } else if session.selectedMatchIds.isEmpty {
                Text("Označi snimljene partije (korak 2).")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.65))
            }
            if let report = session.predictionReport {
                predictionSummary(report)
                predictionList(report)
            }
            if !statusLine.isEmpty {
                Text(statusLine)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.65))
            }
            if !samples.isEmpty {
                trainingGraph
            }
        }
    }

    private var sightMaxSeconds: Int {
        let records = session.selectedMatchIds.compactMap { history.record(id: $0) }
        return AIMatchPrediction.maxSeconds(in: records)
    }

    private var sightSlider: some View {
        let maxS = max(10, sightMaxSeconds)
        let clamped = min(max(5, session.predictionSightSeconds), maxS)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Vid lorda")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer()
                Text("\(clamped) s od \(maxS) s")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.yellow.opacity(0.9))
            }
            Slider(
                value: Binding(
                    get: { Double(min(max(5, session.predictionSightSeconds), maxS)) },
                    set: { session.predictionSightSeconds = Int($0.rounded()) }
                ),
                in: 5...Double(maxS),
                step: 1
            )
            .tint(.yellow)
            Text("Sve nakon \(clamped)s ostaje skriveno; lord predviđa upravo to.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
        }
        .padding(10)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        .onAppear {
            session.predictionSightSeconds = min(max(5, session.predictionSightSeconds), maxS)
        }
        .onChange(of: session.selectedMatchIds) { _ in
            let m = max(10, sightMaxSeconds)
            session.predictionSightSeconds = min(max(5, session.predictionSightSeconds), m)
        }
    }

    private func predictionSummary(_ report: AIPredictionReport) -> some View {
        let pct = Int((report.actionAccuracy * 100).rounded())
        let valueText: String = {
            guard let err = report.meanValueError else { return "ishod ?" }
            return String(format: "ishod ±%.2f", err)
        }()
        return HStack(spacing: 12) {
            Text("Potez \(report.actionHits)/\(report.actionTotal) (\(pct)%)")
                .foregroundStyle(pct >= 50
                                 ? Color(red: 0.45, green: 0.82, blue: 0.45)
                                 : Color(red: 0.95, green: 0.55, blue: 0.35))
            Text(valueText)
                .foregroundStyle(.white.opacity(0.55))
            Spacer()
        }
        .font(.system(size: 14, weight: .semibold, design: .monospaced))
    }

    private func predictionList(_ report: AIPredictionReport) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(report.trials.prefix(40)) { trial in
                    predictionRow(trial)
                }
            }
        }
        .frame(maxHeight: 200)
    }

    private func predictionRow(_ trial: AIPredictionTrial) -> some View {
        let color: Color = trial.actionHit
            ? Color(red: 0.45, green: 0.82, blue: 0.45)
            : Color(red: 0.95, green: 0.4, blue: 0.35)
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(trial.actionHit ? "✔" : "✘")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(color)
                Text("vid \(trial.visibleThroughSecond)s → \(trial.second)s")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.55))
                Text(shortAction(trial.predictedActionId))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                Text("→")
                    .foregroundStyle(.white.opacity(0.35))
                Text(shortAction(trial.actualActionId))
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.65))
                Spacer()
                Text(String(format: "v %.2f", trial.predictedValue))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.45))
            }
            Text(trial.note)
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(2)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
    }

    private func shortAction(_ id: String) -> String {
        if id.hasPrefix("action:build:") { return String(id.dropFirst("action:build:".count)) }
        if id.hasPrefix("action:") { return String(id.dropFirst("action:".count)) }
        return id
    }

    private var judgmentSummary: some View {
        let good = session.judgments.filter { $0.quality == .good }.count
        let bad = session.judgments.filter { $0.quality == .bad }.count
        let mid = session.judgments.filter { $0.quality == .neutral }.count
        return HStack(spacing: 12) {
            Text("✔ \(good)")
                .foregroundStyle(Color(red: 0.45, green: 0.82, blue: 0.45))
            Text("✘ \(bad)")
                .foregroundStyle(Color(red: 0.95, green: 0.4, blue: 0.35))
            Text("· \(mid)")
                .foregroundStyle(.white.opacity(0.55))
            Spacer()
        }
        .font(.system(size: 14, weight: .semibold, design: .monospaced))
    }

    private var judgmentList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(session.judgments.prefix(40)) { item in
                    judgmentRow(item)
                }
            }
        }
        .frame(maxHeight: 200)
    }

    private func judgmentRow(_ item: JudgedDecision) -> some View {
        let color: Color = {
            switch item.quality {
            case .good: return Color(red: 0.45, green: 0.82, blue: 0.45)
            case .bad: return Color(red: 0.95, green: 0.4, blue: 0.35)
            case .neutral: return .white.opacity(0.55)
            }
        }()
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(LocalizedStrings.string(for: item.quality.localeKey, language: gameState.appLanguage))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(color)
                Text("\(item.decision.second)s · \(item.decision.actor)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.55))
                Spacer()
                // Ručna korekcija ocjene.
                ForEach(DecisionQuality.allCases, id: \.rawValue) { q in
                    Button {
                        setJudgment(item.id, quality: q)
                    } label: {
                        Text(q == .good ? "✔" : q == .bad ? "✘" : "·")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(item.quality == q ? color : .white.opacity(0.35))
                    }
                    .buttonStyle(.plain)
                }
            }
            Text(item.decision.action)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(2)
            Text(item.reason)
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
    }

    private var canTrain: Bool {
        !session.training
            && !session.selectedLords.isEmpty
            && !session.selectedMatchIds.isEmpty
    }

    private var canPredict: Bool {
        !session.training
            && !session.selectedLords.isEmpty
            && !session.selectedMatchIds.isEmpty
    }

    private func modePanel(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.custom("Georgia", size: 18))
                .foregroundStyle(.white)
            Text(detail)
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.75))
            Text(selectedLordNames)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.5))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var selectedLordNames: String {
        let names = lords.profiles
            .filter { session.selectedLords.contains($0.id) }
            .map { $0.localizedName(language: gameState.appLanguage) }
        return names.isEmpty ? "Nije odabran lord." : names.joined(separator: " · ")
    }

    private var trainingGraph: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                legendDot(.yellow, "Greška")
                legendDot(Color(red: 0.45, green: 0.82, blue: 0.45), "Snaga")
                Spacer()
                Text(session.training ? "Treniram…" : "Gotovo")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
            }
            TrainingGraph(samples: samples)
                .frame(height: 220)
                .padding(10)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func legendDot(_ color: Color, _ title: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.75))
        }
    }

    private func lordToggleRow(_ profile: AILordProfile) -> some View {
        let on = session.selectedLords.contains(profile.id)
        let level = lords.level(for: profile)
        return Button {
            toggleLord(profile.id)
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(on ? .yellow : .white.opacity(0.45))
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 6) {
                    Text(profile.localizedName(language: gameState.appLanguage))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                    Text("inačica \(profile.modelVersion)")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))
                    levelBar("Temelj", value: level.foundation, tint: Color(red: 0.55, green: 0.75, blue: 0.95), locked: true)
                    levelBar("Osnovni vojni", value: level.basicMilitary, tint: Color(red: 0.85, green: 0.7, blue: 0.35), locked: true)
                    levelBar("Ratovanje", value: level.warfare, tint: Color(red: 0.95, green: 0.45, blue: 0.35), locked: false)
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(on ? Color.yellow.opacity(0.12) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private func levelBar(_ title: String, value: Double, tint: Color, locked: Bool) -> some View {
        let fill = min(1, max(0, value / AILordLevel.displayCap))
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                if locked {
                    Text("pod")
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.4))
                }
                Spacer(minLength: 4)
                Text(String(format: "%.1f", value))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.9))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1))
                    Capsule()
                        .fill(tint.opacity(0.9))
                        .frame(width: max(fill > 0 ? 4 : 0, geo.size.width * CGFloat(fill)))
                }
            }
            .frame(height: 6)
        }
    }

    private func toggleRow(title: String, detail: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(on ? .yellow : .white.opacity(0.45))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(on ? Color.yellow.opacity(0.12) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private func actionButton(_ title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(enabled ? .black : .white.opacity(0.4))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(enabled ? Color.yellow.opacity(0.9) : Color.white.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func toggleLord(_ id: String) {
        if session.selectedLords.contains(id) { session.selectedLords.remove(id) } else { session.selectedLords.insert(id) }
    }

    private func selectAllLords() {
        session.selectedLords = Set(lords.profiles.map(\.id))
    }

    private func clearSelectedLords() {
        session.selectedLords = []
    }

    private func toggleMatch(_ id: String) {
        if session.selectedMatchIds.contains(id) { session.selectedMatchIds.remove(id) } else { session.selectedMatchIds.insert(id) }
        trained = false
        analyzed = false
        samples = []
        session.judgments = []
        session.predictionReport = nil
        session.experimentReport = nil
        session.experimentActivity = []
        session.experimentExpandedTrialId = nil
    }

    private func resetSelectedKnowledge() {
        let ids = Array(session.selectedLords)
        guard !ids.isEmpty else { return }
        let n = lords.resetKnowledge(profileIds: ids)
        resetLine = n == 0
            ? "Nije bilo što resetirati."
            : "Znanje resetirano za \(n) lordova — ratovanje i bilježnica prazni; temelj i osnovni vojni ostaju."
        statusLine = resetLine
        samples = []
        trained = false
        analyzed = false
        session.judgments = []
        session.predictionReport = nil
        session.experimentReport = nil
        session.experimentActivity = []
        session.experimentExpandedTrialId = nil
        session.clearAllProgress()
        // Aktivni modus opet počinje od 0%.
        session.beginMode(session.mode)
    }

    private func startSoloLive() {
        guard session.selectedLords.count == 1 else { return }
        statusLine = "Solo trening · \(session.trainingGoal.summary) — izaberi mapu…"
        session.setProgress(.soloLive, 0.05)
        session.requestSoloTrainingSetup()
    }

    /// Cilj: ekonomski / vojni + predložak + iznos.
    private var trainingGoalPicker: some View {
        let presets = TrainingGoalPreset.presets(for: session.goalKindFilter)
        let goal = session.trainingGoal
        return VStack(alignment: .leading, spacing: 8) {
            Text("Cilj")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
            HStack(spacing: 8) {
                ForEach(TrainingGoalKind.allCases) { kind in
                    Button {
                        session.goalKindFilter = kind
                        if let first = TrainingGoalPreset.presets(for: kind).first {
                            session.trainingGoal = TrainingGoal(preset: first)
                        }
                    } label: {
                        Label(kind.displayName, systemImage: kind.systemImage)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(session.goalKindFilter == kind ? .black : .white.opacity(0.9))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                session.goalKindFilter == kind
                                ? Color.yellow.opacity(0.9)
                                : Color.white.opacity(0.1),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack(spacing: 8) {
                ForEach(presets) { preset in
                    Button {
                        session.trainingGoal = TrainingGoal(preset: preset)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Label(preset.title, systemImage: preset.systemImage)
                                .font(.system(size: 12, weight: .semibold))
                            Text(preset.detail)
                                .font(.system(size: 10))
                                .opacity(0.8)
                        }
                        .foregroundStyle(goal.preset == preset ? .black : .white.opacity(0.9))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            goal.preset == preset
                            ? Color.yellow.opacity(0.85)
                            : Color.white.opacity(0.08),
                            in: RoundedRectangle(cornerRadius: 8)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack(spacing: 10) {
                Text("Iznos")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                Button {
                    let p = goal.preset
                    session.trainingGoal = TrainingGoal(
                        preset: p,
                        target: goal.target - p.targetStep
                    )
                } label: {
                    Image(systemName: "minus")
                        .frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                Text("\(goal.target) \(goal.preset.unitLabel)")
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
                    .frame(minWidth: 100)
                Button {
                    let p = goal.preset
                    session.trainingGoal = TrainingGoal(
                        preset: p,
                        target: goal.target + p.targetStep
                    )
                } label: {
                    Image(systemName: "plus")
                        .frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                Text(goal.summary)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }

    private func setJudgment(_ id: String, quality: DecisionQuality) {
        guard let i = session.judgments.firstIndex(where: { $0.id == id }) else { return }
        session.judgments[i].quality = quality
        session.judgments[i].reason = "Ručna ocjena."
        AIMatchDecisionAnalysis.persistJudgments(session.judgments, into: history)
    }

    private func analyze() {
        let matchIds = Array(session.selectedMatchIds)
        let records = matchIds.compactMap { history.record(id: $0) }
        let judged = AIMatchDecisionAnalysis.judge(records: records)
        session.judgments = judged
        AIMatchDecisionAnalysis.persistJudgments(judged, into: history)
        let good = judged.filter { $0.quality == .good }.count
        let bad = judged.filter { $0.quality == .bad }.count
        let mid = judged.filter { $0.quality == .neutral }.count
        statusLine = "Odluka: \(judged.count) · dobre \(good) · loše \(bad) · neutralne \(mid)"
        analyzed = true
        samples = []
        trained = false
        session.setProgress(.analysis, judged.isEmpty ? 0 : 1)
    }

    private func startTraining() {
        let ids = Array(session.selectedLords)
        let matchIds = Array(session.selectedMatchIds)
        guard !ids.isEmpty, !matchIds.isEmpty else { return }
        var judgments = session.judgments
        if judgments.isEmpty {
            let records = matchIds.compactMap { history.record(id: $0) }
            judgments = AIMatchDecisionAnalysis.judge(records: records)
            session.judgments = judgments
            AIMatchDecisionAnalysis.persistJudgments(judgments, into: history)
            analyzed = true
        }
        let warfareCount = lords.warfareDecisionCount(matchIds: matchIds)
        let beforeWarfare = Dictionary(uniqueKeysWithValues: ids.compactMap { id -> (String, Double)? in
            guard let profile = lords.profile(id: id) else { return nil }
            return (id, lords.level(for: profile).warfare)
        })
        training = true
        trained = false
        session.setProgress(.learning, 0)
        samples = [TrainSample(step: 0, loss: 1, strength: 0)]
        statusLine = "1/2 Ratovanje…"
        let epochs = 16
        Task { @MainActor in
            _ = lords.trainFromMatches(
                profileIds: ids,
                matchIds: matchIds,
                judgments: judgments,
                epochs: epochs
            ) { step, loss01 in
                if step == 0 {
                    statusLine = warfareCount == 0
                        ? "2/2 Nema ratnih odluka u označenim partijama…"
                        : "2/2 Ratne odluke (\(warfareCount))…"
                    session.setProgress(.learning, 0.08)
                    return
                }
                let t = 0.08 + 0.92 * (Double(step) / Double(epochs))
                session.setProgress(.learning, t)
                samples.append(TrainSample(
                    step: step,
                    loss: loss01,
                    strength: min(1, max(0, 1 - loss01))
                ))
            }
            training = false
            trained = true
            if warfareCount == 0 {
                statusLine = "Nema ratnih odluka u označenim partijama. Ratovanje nije poraslo."
            } else {
                let raised = ids.filter { id in
                    guard let profile = lords.profile(id: id) else { return false }
                    return lords.level(for: profile).warfare > (beforeWarfare[id] ?? 0) + 0.0001
                }.count
                if raised == 0 {
                    statusLine = "Ratovanje nije poraslo. Temelj i osnovni vojni ostaju."
                } else {
                    statusLine = "Gotovo: ratovanje poraslo za \(raised) označenih lordova (\(warfareCount) ratnih odluka)."
                }
            }
            session.setProgress(.learning, 1)
        }
    }

    private func runPrediction() {
        let ids = Array(session.selectedLords)
        let matchIds = Array(session.selectedMatchIds)
        guard let first = ids.first, !matchIds.isEmpty else { return }
        let sight = min(max(5, session.predictionSightSeconds), sightMaxSeconds)
        session.predictionSightSeconds = sight
        let report = lords.evaluatePrediction(profileId: first, matchIds: matchIds, sightSeconds: sight)
        session.predictionReport = report
        let pct = Int((report.actionAccuracy * 100).rounded())
        statusLine = "Vid \(sight)s → \(report.actionHits)/\(report.actionTotal) (\(pct)%)"
        session.setProgress(.prediction, report.actionTotal == 0 ? 0 : report.actionAccuracy)
        samples = []
        trained = false
    }

    private func startPredictionTraining() {
        let ids = Array(session.selectedLords)
        let matchIds = Array(session.selectedMatchIds)
        guard !ids.isEmpty, !matchIds.isEmpty else { return }
        let sight = min(max(5, session.predictionSightSeconds), sightMaxSeconds)
        session.predictionSightSeconds = sight
        training = true
        trained = false
        session.setProgress(.prediction, 0)
        samples = [TrainSample(step: 0, loss: 1, strength: 0)]
        statusLine = "1/2 Katalog, zatim predviđanje (vid \(sight)s)…"
        let epochs = 12
        Task { @MainActor in
            let report = lords.trainPrediction(
                profileIds: ids,
                matchIds: matchIds,
                sightSeconds: sight,
                epochs: epochs
            ) { step, loss01, live in
                if step == 1 { statusLine = "2/2 Predviđanje na partiji…" }
                let t = Double(step) / Double(epochs)
                session.setProgress(.prediction, max(t, live.actionAccuracy))
                session.predictionReport = live
                samples.append(TrainSample(
                    step: step,
                    loss: loss01,
                    strength: live.actionAccuracy
                ))
            }
            session.predictionReport = report
            training = false
            trained = true
            let pct = Int((report.actionAccuracy * 100).rounded())
            statusLine = "Gotovo (vid \(sight)s): točnost \(pct)%."
            session.setProgress(.prediction, max(report.actionAccuracy, 0.01))
        }
    }

    private func startExperiments() {
        let ids = Array(session.selectedLords)
        let matchIds = Array(session.selectedMatchIds)
        guard !ids.isEmpty, !matchIds.isEmpty else { return }
        var judgments = session.judgments
        if judgments.isEmpty {
            let records = matchIds.compactMap { history.record(id: $0) }
            judgments = AIMatchDecisionAnalysis.judge(records: records)
            session.judgments = judgments
            AIMatchDecisionAnalysis.persistJudgments(judgments, into: history)
            analyzed = true
        }
        let sight = min(max(5, session.predictionSightSeconds), sightMaxSeconds)
        session.predictionSightSeconds = sight
        training = true
        trained = false
        session.experimentReport = nil
        session.experimentActivity = []
        session.experimentExpandedTrialId = nil
        session.setProgress(.experiment, 0)
        statusLine = "1/2 Katalog / jezik…"
        let totalSteps = 5.0
        Task { @MainActor in
            var done = 0.0
            let report = lords.runExperiments(
                profileIds: ids,
                matchIds: matchIds,
                judgments: judgments,
                sightSeconds: sight,
                onActivity: { entry in
                    session.experimentActivity.append(entry)
                    statusLine = "\(entry.phase): \(entry.detail)"
                },
                onTrial: { trial in
                    done += 1
                    session.setProgress(.experiment, done / totalSteps)
                    statusLine = "\(trial.label) → \(Int((trial.accuracy * 100).rounded()))% · \(trial.lordNote)"
                }
            )
            session.experimentReport = report
            session.experimentActivity = report.activityLog
            if let best = report.trials.first(where: \.kept) {
                session.experimentExpandedTrialId = best.id
            }
            training = false
            trained = true
            let pct = Int((report.bestAccuracy * 100).rounded())
            statusLine = "Gotovo: zadržano „\(report.bestLabel ?? "—")” (\(pct)%)."
            session.setProgress(.experiment, 1)
        }
    }
}

private struct TrainingGraph: View {
    var samples: [TrainSample]

    var body: some View {
        Canvas { context, size in
            let pad = CGRect(x: 28, y: 8, width: size.width - 36, height: size.height - 24)
            var grid = Path()
            for i in 0...4 {
                let y = pad.minY + pad.height * CGFloat(i) / 4
                grid.move(to: CGPoint(x: pad.minX, y: y))
                grid.addLine(to: CGPoint(x: pad.maxX, y: y))
            }
            context.stroke(grid, with: .color(.white.opacity(0.12)), lineWidth: 1)
            guard samples.count > 1 else { return }
            context.stroke(line(samples.map(\.loss), in: pad), with: .color(.yellow), lineWidth: 2)
            context.stroke(line(samples.map(\.strength), in: pad), with: .color(Color(red: 0.45, green: 0.82, blue: 0.45)), lineWidth: 2)
        }
    }

    private func line(_ values: [Double], in pad: CGRect) -> Path {
        var path = Path()
        for (index, value) in values.enumerated() {
            let x = pad.minX + pad.width * CGFloat(index) / CGFloat(max(1, values.count - 1))
            let y = pad.maxY - pad.height * CGFloat(min(1, max(0, value)))
            if index == 0 { path.move(to: CGPoint(x: x, y: y)) }
            else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        return path
    }
}
