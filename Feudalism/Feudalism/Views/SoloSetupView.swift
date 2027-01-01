import SwiftUI
import UniformTypeIdentifiers

enum SoloMapType: String, CaseIterable, Identifiable {
    case level = "Level (bundle)"
    case procedural = "Proceduralna"
    var id: String { rawValue }
    var levelName: String? {
        switch self {
        case .level: return "Level"
        case .procedural: return nil
        }
    }
}

private enum SoloMapChoice: Hashable {
    case empty(Int)
    case catalog(String)
}

private enum SoloSetupPage {
    case maps
    case resources
    case persona
}

private let stepperButtonSize: CGFloat = 40
private let resourceStep: Int = 25
private let resourceMax: Int = GameLimits.maxGold

struct SoloSetupView: View {
    @EnvironmentObject private var gameState: GameState
    @Binding var isPresented: Bool
    @Binding var showResources: Bool
    @Binding var showPersona: Bool
    var importTick: Int = 0
    /// Ako nije nil — eksperimentalna partija (mapa + resursi; osoba i snimanje su fiksirani).
    var experimentLordId: String? = nil
    /// Ako nije nil — solo trening (mapa + resursi; AI lord + cilj iz TrainingSession).
    var soloTrainingLordId: String? = nil
    @State private var selected: SoloMapChoice?
    @State private var catalogRevision = 0
    @State private var entryToDelete: MapCatalogEntry?
    @State private var page: SoloSetupPage = .maps
    @State private var loadProgress: Double = 0
    @State private var preparedMap: GameMap?
    @State private var preparedFromFile = false
    @State private var preparedUnderground: [Placement] = []
    @State private var loadToken = UUID()
    @State private var initialGold: Int = StartingResources.soloBasic.gold
    @State private var initialWood: Int = StartingResources.soloBasic.wood
    @State private var initialIron: Int = StartingResources.soloBasic.iron
    @State private var initialStone: Int = StartingResources.soloBasic.stone
    @State private var initialFood: Int = StartingResources.soloBasic.food
    @State private var initialHop: Int = StartingResources.soloBasic.hop
    @State private var initialHay: Int = StartingResources.soloBasic.hay
    @State private var initialChicken: Int = 0
    @State private var initialEggs: Int = 0
    @State private var initialCorn: Int = 0
    @State private var initialGrapes: Int = 0
    @State private var initialMeat: Int = 0
    @State private var initialCheese: Int = 0
    @State private var initialBeer: Int = 0
    @State private var initialApple: Int = StartingResources.soloBasic.apple
    @State private var initialBanana: Int = 0
    @State private var initialHoney: Int = 0
    @State private var initialCandle: Int = 0
    @State private var initialFlowers: Int = 0
    @State private var initialLeather: Int = 0
    @State private var initialMedicine: Int = 0
    @State private var initialShield: Int = 0
    @State private var initialSausages: Int = 0
    @State private var initialSpear: Int = 0
    @State private var initialSpices: Int = 0
    @State private var initialSword: Int = 0
    @State private var initialVegetables: Int = 0
    @State private var initialVine: Int = 0
    @State private var initialCrossbow: Int = 0
    @State private var initialMace: Int = 0
    @State private var initialBowAndSparrow: Int = 0
    @State private var barSelection: SoloSetupBarItem = .maps
    @State private var resourcePreset: SoloResourcePreset = .basic

    private let cardSide: CGFloat = 96

    /// Pokreni samo kad je mapa stvarno učitana do kraja (animacija 100 %).
    private var canStart: Bool { preparedMap != nil && loadProgress >= 1 }

    private var isExperimentSetup: Bool { experimentLordId != nil }
    private var isSoloTrainingSetup: Bool { soloTrainingLordId != nil }
    private var isTrainingMapSetup: Bool { isExperimentSetup || isSoloTrainingSetup }

    private var barHiddenItems: Set<SoloSetupBarItem> {
        isTrainingMapSetup ? [.persona, .record] : []
    }

    private var resolvedPage: SoloSetupPage {
        switch barSelection {
        case .back, .maps, .record, .start: return .maps
        case .resources: return .resources
        case .persona: return isTrainingMapSetup ? .maps : .persona
        }
    }

    var body: some View {
        setupBody
        .padding(.horizontal, 22)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            loadDefaultsFromFile()
            if let lordId = experimentLordId ?? soloTrainingLordId {
                gameState.sandboxPersonaLordId = lordId
                gameState.recordThisMatch = isExperimentSetup
                showPersona = false
                if barSelection == .persona { barSelection = .maps }
            }
            syncBindingsFromBar()
            page = resolvedPage
        }
        .onDisappear { loadToken = UUID() }
        .onChange(of: showResources) { open in
            if open {
                showPersona = false
                barSelection = .resources
            } else if barSelection == .resources {
                barSelection = .maps
            }
            page = resolvedPage
        }
        .onChange(of: showPersona) { open in
            if open {
                showResources = false
                barSelection = .persona
            } else if barSelection == .persona {
                barSelection = .maps
            }
            page = resolvedPage
        }
        .onChange(of: importTick) { tick in
            if tick > 0 { importMap() }
        }
        .alert("Izbrisati mapu?", isPresented: Binding(
            get: { entryToDelete != nil },
            set: { if !$0 { entryToDelete = nil } }
        )) {
            Button("Odustani", role: .cancel) {
                entryToDelete = nil
            }
            Button("Izbriši", role: .destructive) {
                if let entry = entryToDelete {
                    deleteSoloMap(entry)
                    entryToDelete = nil
                }
            }
        } message: {
            if let entry = entryToDelete {
                Text("Mapa „\(entry.displayName)” (\(entry.side)×\(entry.side)) bit će trajno izbrisana.")
            }
        }
    }

    private var setupBody: some View {
        VStack(spacing: 12) {
            if isTrainingMapSetup {
                VStack(alignment: .leading, spacing: 4) {
                    Text(isSoloTrainingSetup ? "Solo trening — izaberi mapu" : "Eksperiment — izaberi mapu")
                        .font(.custom("Georgia", size: 18))
                        .foregroundStyle(.white.opacity(0.95))
                    Text(isSoloTrainingSetup
                         ? "Katalog mapa. Cilj: \(TrainingSession.shared.trainingGoal.summary). Zatim resursi → Pokreni."
                         : "Ovo je katalog mapa, ne snimka partije. Zatim resursi → Pokreni.")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.65))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Group {
                switch page {
                case .maps:
                    mapsPage
                case .resources:
                    resourcesSection
                case .persona:
                    if isTrainingMapSetup {
                        mapsPage
                    } else {
                        personaSection
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            bottomBar
        }
    }

    private var mapsPage: some View {
        VStack(spacing: 10) {
            HStack {
                Text(LocalizedStrings.string(for: "solo_maps", language: gameState.appLanguage))
                    .font(.custom("Georgia", size: 22))
                    .foregroundStyle(.white.opacity(0.98))
                Spacer(minLength: 0)
                Button {
                    importMap()
                } label: {
                    Label(L("solo_import_map"), systemImage: "square.and.arrow.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            HStack(alignment: .top, spacing: 10) {
                ForEach(MapSizePreset.allCases) { preset in
                    sizeColumn(preset)
                }
            }
        }
    }

    private var bottomBar: some View {
        SoloSetupBottomBar(
            selection: barSelection,
            recordingOn: gameState.recordThisMatch,
            canStart: canStart,
            loadProgress: loadProgress,
            iconSize: 40,
            hiddenItems: barHiddenItems
        ) { item in
            selectBarItem(item)
        }
    }

    private func syncBindingsFromBar() {
        showResources = (barSelection == .resources)
        showPersona = !isTrainingMapSetup && (barSelection == .persona)
    }

    private func selectBarItem(_ item: SoloSetupBarItem) {
        switch item {
        case .back:
            withAnimation(.easeInOut(duration: 0.28)) { isPresented = false }
        case .record:
            guard !isTrainingMapSetup else { return }
            gameState.recordThisMatch.toggle()
            if gameState.recordThisMatch, gameState.isLevelReady, !gameState.isShowingMainMenu {
                MatchHistoryStore.shared.beginRecording(from: gameState)
            }
        case .start:
            guard canStart else { return }
            startSelected()
        case .maps, .resources:
            barSelection = item
            syncBindingsFromBar()
            page = resolvedPage
        case .persona:
            guard !isTrainingMapSetup else { return }
            barSelection = item
            syncBindingsFromBar()
            page = resolvedPage
        }
    }

    private func applyResourcePreset(_ preset: SoloResourcePreset) {
        resourcePreset = preset
        guard let pack = preset.resources else { return }
        initialGold = pack.gold
        initialWood = pack.wood
        initialIron = pack.iron
        initialStone = pack.stone
        initialFood = pack.food
        initialHop = pack.hop
        initialHay = pack.hay
        initialApple = pack.apple
    }

    private func chooseMap(_ choice: SoloMapChoice, preset: SoloResourcePreset) {
        if preset == .manual {
            applyResourcePreset(.basic)
            resourcePreset = .manual
            selectAndLoad(choice)
            barSelection = .resources
            syncBindingsFromBar()
            page = .resources
        } else {
            applyResourcePreset(preset)
            selectAndLoad(choice)
            if barSelection != .maps {
                barSelection = .maps
                syncBindingsFromBar()
                page = .maps
            }
        }
    }

    private func sizeColumn(_ preset: MapSizePreset) -> some View {
        VStack(alignment: .center, spacing: 8) {
            Text("\(preset.side)x\(preset.side)")
                .font(.custom("Georgia", size: 17))
                .fontWeight(.semibold)
                .foregroundStyle(.white.opacity(0.95))
                .frame(maxWidth: .infinity)
            ScrollView {
                VStack(spacing: 10) {
                    mapCard(
                        title: L("solo_empty_map"),
                        choice: .empty(preset.side),
                        accessibilityId: "solo_empty_map_\(preset.side)"
                    )
                    ForEach(MapCatalog.entries(forSide: preset.side)) { entry in
                        mapCard(
                            title: entry.displayName,
                            choice: .catalog(entry.path),
                            accessibilityId: "solo_map_\(entry.path)",
                            entry: entry
                        )
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .id(catalogRevision)
    }

    private func mapCard(
        title: String,
        choice: SoloMapChoice,
        accessibilityId: String,
        entry: MapCatalogEntry? = nil
    ) -> some View {
        let isOn = selected == choice
        return VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                Button {
                    // Klik na mapu: odaberi mapu uz trenutni paket (ručno ostaje ručno).
                    if resourcePreset == .manual {
                        selectAndLoad(choice)
                    } else {
                        chooseMap(choice, preset: resourcePreset)
                    }
                } label: {
                    EmptyMapThumbnail()
                        .frame(width: cardSide, height: cardSide)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(isOn ? Color.green : Color.white.opacity(0.22), lineWidth: isOn ? 3 : 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(accessibilityId)
                .help(title)

                if let entry {
                    Button {
                        entryToDelete = entry
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.95))
                            .frame(width: 26, height: 26)
                            .background(Color.black.opacity(0.55), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .offset(x: 6, y: -6)
                    .help("Izbriši mapu")
                    .accessibilityIdentifier("solo_delete_\(entry.path)")
                }
            }
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: cardSide)

            // Ispod mape: osnovni / bogati / ručni resursi.
            HStack(spacing: 4) {
                ForEach(SoloResourcePreset.allCases) { preset in
                    Button {
                        chooseMap(choice, preset: preset)
                    } label: {
                        Text(preset.title)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(isOn && resourcePreset == preset ? .black : .white.opacity(0.9))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 5)
                            .frame(maxWidth: .infinity)
                            .background(
                                isOn && resourcePreset == preset ? Color.yellow : Color.white.opacity(0.12),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                    .help(preset.title)
                }
            }
            .frame(width: max(cardSide, 118))
        }
    }

    private func deleteSoloMap(_ entry: MapCatalogEntry) {
        if case .catalog(let path) = selected, path == entry.path {
            selected = nil
            preparedMap = nil
            preparedUnderground = []
            preparedFromFile = false
            loadProgress = 0
            loadToken = UUID()
        }
        _ = gameState.deleteEditorMap(entry: entry)
        catalogRevision += 1
    }

    private func selectAndLoad(_ choice: SoloMapChoice) {
        selected = choice
        preparedMap = nil
        preparedUnderground = []
        preparedFromFile = false
        loadProgress = 0
        let token = UUID()
        loadToken = token
        Task { await loadChoice(choice, token: token) }
    }

    private func loadChoice(_ choice: SoloMapChoice, token: UUID) async {
        switch choice {
        case .empty(let side):
            let map = await buildEmptyMap(side: side, token: token)
            await finishLoad(map: map, fromFile: false, underground: [], token: token)
        case .catalog(let path):
            let loaded = await loadCatalogMap(path: path, token: token)
            await finishLoad(map: loaded?.map, fromFile: true, underground: loaded?.underground ?? [], token: token)
        }
    }

    private func finishLoad(map: GameMap?, fromFile: Bool, underground: [Placement], token: UUID) async {
        guard loadToken == token else { return }
        await MainActor.run {
            guard loadToken == token else { return }
            if let map {
                preparedFromFile = fromFile
                preparedUnderground = underground
                // Prvo 100 %, pa tek onda mapa — Pokreni se ne pali prije kraja animacije.
                withAnimation(.easeOut(duration: 0.18)) { loadProgress = 1 }
                preparedMap = map
            } else {
                preparedMap = nil
                preparedUnderground = []
                preparedFromFile = false
                loadProgress = 0
            }
        }
    }

    private func buildEmptyMap(side: Int, token: UUID) async -> GameMap? {
        let rows = side
        let cols = side
        return await Task.detached(priority: .userInitiated) {
            var cells: [String: MapCell] = [:]
            cells.reserveCapacity(rows * cols)
            let step = max(1, rows / 20)
            for r in 0..<rows {
                if Task.isCancelled { return nil }
                for c in 0..<cols {
                    let coord = MapCoordinate(row: r, col: c)
                    cells[coord.cellId] = MapCell(coordinate: coord, povrsina: .default)
                }
                if r % step == 0 {
                    let p = Double(r + 1) / Double(rows) * 0.9
                    await reportProgress(p, token: token)
                }
            }
            let heights = GameMap.makeInitialVertexHeights(rows: rows, cols: cols)
            await reportProgress(0.97, token: token)
            return GameMap(rows: rows, cols: cols, cells: cells, vertexHeights: heights)
        }.value
    }

    private func loadCatalogMap(path: String, token: UUID) async -> (map: GameMap, underground: [Placement])? {
        await reportProgress(0.08, token: token)
        guard let root = MapStorage.mapsRoot() else { return nil }
        let url = root.appendingPathComponent(path)
        return await Task.detached(priority: .userInitiated) {
            await reportProgress(0.2, token: token)
            guard let data = MapFileManager.load(from: url) else { return nil }
            await reportProgress(0.55, token: token)
            let cells = data.cells ?? GameMap.makeGrid(rows: data.rows, cols: data.cols)
            let heights: [String: CGFloat]
            if let vh = data.vertexHeights {
                heights = Dictionary(uniqueKeysWithValues: vh.map { ($0.key, CGFloat($0.value)) })
            } else {
                heights = GameMap.makeInitialVertexHeights(rows: data.rows, cols: data.cols)
            }
            await reportProgress(0.88, token: token)
            let map = GameMap(rows: data.rows, cols: data.cols, cells: cells, vertexHeights: heights)
            map.replacePlacements(data.placements)
            map.replaceVertexOffsets(data.vertexOffsetPoints)
            map.replaceLordStarts(data.lordStartSlots)
            map.originOffsetX = CGFloat(data.originOffsetX ?? 0)
            map.originOffsetZ = CGFloat(data.originOffsetZ ?? 0)
            return (map, data.undergroundPlacements ?? [])
        }.value
    }

    private func reportProgress(_ value: Double, token: UUID) async {
        await MainActor.run {
            guard loadToken == token else { return }
            loadProgress = min(0.99, max(loadProgress, value))
        }
    }

    private func startSelected() {
        guard canStart, let map = preparedMap else { return }
        AudioManager.shared.stopIntroSoundtrack()
        if let lordId = soloTrainingLordId {
            gameState.startSoloTrainingWithPreparedMap(
                profileId: lordId,
                map: map,
                loadedFromFile: preparedFromFile,
                undergroundPlacements: preparedUnderground,
                goal: TrainingSession.shared.trainingGoal
            )
            TrainingSession.shared.pendingSoloTrainingLordId = nil
            TrainingSession.shared.setProgress(.soloLive, 0.12)
        } else if let lordId = experimentLordId {
            gameState.startExperimentWithPreparedMap(
                profileId: lordId,
                map: map,
                loadedFromFile: preparedFromFile,
                undergroundPlacements: preparedUnderground
            )
            TrainingSession.shared.pendingExperimentLordId = nil
        } else {
            gameState.startSandboxWithPreparedMap(
                map: map,
                loadedFromFile: preparedFromFile,
                undergroundPlacements: preparedUnderground,
                initialGold: initialGold,
                initialWood: initialWood,
                initialIron: initialIron,
                initialStone: initialStone,
                initialFood: initialFood,
                initialHop: initialHop,
                initialHay: initialHay
            )
        }
        gameState.enqueueOpeningSupplies(openingDrops())
        isPresented = false
    }

    /// Basic paket + eventualne izmjene iz panela Resursi (samo ova partija).
    private func openingDrops() -> [SupplyDrop] {
        var drops: [SupplyDrop] = []
        func add(_ icon: String, _ fallback: String, _ amount: Int, _ good: Good) {
            let count = max(0, amount)
            guard count > 0 else { return }
            drops.append(SupplyDrop(icon: icon, fallback: fallback, amount: count, good: good))
        }
        add("gold", "dollarsign.circle.fill", initialGold, .gold)
        add("wood_resource", "leaf.fill", initialWood, .wood)
        add("iron_resource", "cylinder.fill", initialIron, .iron)
        add("stone_resource", "mountain.2.fill", initialStone, .stone)
        add("bread_resource", "fork.knife", initialFood, .food)
        add("hop_resource", "mug.fill", initialHop, .hop)
        add("hay_resource", "circle.hexagongrid.fill", initialHay, .hay)
        add("eggs_resouce", "oval.fill", initialEggs, .eggs)
        add("corn_resource", "leaf.fill", initialCorn, .corn)
        add("grapes_resource", "leaf.circle.fill", initialGrapes, .grapes)
        add("meat_resouce", "fork.knife", initialMeat, .meat)
        add("cheese_resource", "square.fill", initialCheese, .cheese)
        add("beer_resource", "mug.fill", initialBeer, .beer)
        add("apple_resource", "apple.logo", initialApple, .apple)
        add("honey_resource", "drop.fill", initialHoney, .honey)
        add("vegetables_resource", "carrot.fill", initialVegetables, .vegetables)
        add("spices_resources", "leaf.fill", initialSpices, .spices)
        add("candle_resource", "flame.fill", initialCandle, .candle)
        add("vine_resources", "drop.fill", initialVine, .wine)
        add("sosages_resouce", "fork.knife", initialSausages, .sausages)
        add("leather_resources", "square.fill", initialLeather, .leather)
        add("flowers_resoiurce", "camera.macro", initialFlowers, .flowers)
        add("shield_resource", "shield.fill", initialShield, .shield)
        add("spear_resource", "line.diagonal", initialSpear, .spear)
        add("sword_resource", "line.diagonal", initialSword, .sword)
        add("crosbow_resource", "scope", initialCrossbow, .crossbow)
        add("bow_and_sparrow_resouce", "arrow.up", initialBowAndSparrow, .bow)
        return drops
    }

    private static let resourceGridColumns = 6
    private var resourceItems: [(iconName: String, value: Binding<Int>, fallback: String)] {
        [
            ("gold", $initialGold, "dollarsign.circle.fill"),
            ("wood_resource", $initialWood, "leaf.fill"),
            ("iron_resource", $initialIron, "cylinder.fill"),
            ("stone_resource", $initialStone, "mountain.2.fill"),
            ("bread_resource", $initialFood, "fork.knife"),
            ("hop_resource", $initialHop, "mug.fill"),
            ("hay_resource", $initialHay, "circle.hexagongrid.fill"),
            ("chicken_resource", $initialChicken, "bird.fill"),
            ("eggs_resouce", $initialEggs, "oval.fill"),
            ("corn_resource", $initialCorn, "leaf.fill"),
            ("grapes_resource", $initialGrapes, "leaf.circle.fill"),
            ("meat_resouce", $initialMeat, "fork.knife"),
            ("cheese_resource", $initialCheese, "square.fill"),
            ("beer_resource", $initialBeer, "mug.fill"),
            ("apple_resource", $initialApple, "apple.logo"),
            ("banana_resource", $initialBanana, "leaf.fill"),
            ("honey_resource", $initialHoney, "drop.fill"),
            ("vegetables_resource", $initialVegetables, "carrot.fill"),
            ("spices_resources", $initialSpices, "leaf.fill"),
            ("candle_resource", $initialCandle, "flame.fill"),
            ("vine_resources", $initialVine, "drop.fill"),
            ("sosages_resouce", $initialSausages, "fork.knife"),
            ("leather_resources", $initialLeather, "square.fill"),
            ("flowers_resoiurce", $initialFlowers, "camera.macro"),
            ("medicine_reousrce", $initialMedicine, "cross.case.fill"),
            ("shield_resource", $initialShield, "shield.fill"),
            ("spear_resource", $initialSpear, "line.diagonal"),
            ("sword_resource", $initialSword, "line.diagonal"),
            ("crosbow_resource", $initialCrossbow, "scope"),
            ("mece_resource", $initialMace, "hammer.fill"),
            ("bow_and_sparrow_resouce", $initialBowAndSparrow, "arrow.up"),
        ]
    }

    private var resourcesSection: some View {
        ScrollView(.vertical, showsIndicators: true) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 20), count: Self.resourceGridColumns), spacing: 16) {
                ForEach(Array(resourceItems.enumerated()), id: \.offset) { _, item in
                    resourceRow(iconName: item.iconName, value: item.value, systemFallback: item.fallback)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .scrollContentBackground(.hidden)
    }

    private var personaSection: some View {
        let language = gameState.appLanguage
        let selectedId = gameState.sandboxPersonaLordId
        let meName: String = {
            let n = gameState.playerProfileName.trimmingCharacters(in: .whitespacesAndNewlines)
            return n.isEmpty ? L("solo_persona_me") : n
        }()
        return ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 10) {
                Text(L("help_soloPersona_detail"))
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 10)], spacing: 10) {
                    personaCard(
                        title: meName,
                        subtitle: L("solo_persona_me"),
                        icon: PlayerEmblem(rawValue: gameState.playerEmblemId)?.sfSymbolName ?? "person.fill",
                        colorHex: "2E86AB",
                        selected: selectedId == nil
                    ) {
                        gameState.sandboxPersonaLordId = nil
                    }
                    ForEach(AILordProfileStore.shared.profiles) { profile in
                        personaCard(
                            title: profile.localizedName(language: language),
                            subtitle: profile.localizedDescription(language: language),
                            icon: profile.displayIconName,
                            colorHex: profile.displayColorHex,
                            selected: selectedId == profile.id
                        ) {
                            gameState.sandboxPersonaLordId = profile.id
                        }
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .scrollContentBackground(.hidden)
    }

    private func personaCard(
        title: String,
        subtitle: String,
        icon: String,
        colorHex: String,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color(hex: colorHex) ?? .gray)
                    .frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.95))
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.green)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                selected ? Color.green.opacity(0.18) : Color.white.opacity(0.08),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(selected ? Color.green.opacity(0.7) : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }

    /// Vrati basic paket (100 zlato / jabuke / daske, 50 kamena). Izmjene u Resursima vrijede samo dok je ovaj setup otvoren.
    private func loadDefaultsFromFile() {
        let def = StartingResourcesLoader.startingResources(for: "solo")
        initialGold = def.gold
        initialWood = def.wood
        initialIron = def.iron
        initialStone = def.stone
        initialFood = def.food
        initialHop = def.hop
        initialHay = def.hay
        initialApple = def.apple
        initialChicken = 0
        initialEggs = 0
        initialCorn = 0
        initialGrapes = 0
        initialMeat = 0
        initialCheese = 0
        initialBeer = 0
        initialBanana = 0
        initialHoney = 0
        initialCandle = 0
        initialFlowers = 0
        initialLeather = 0
        initialMedicine = 0
        initialShield = 0
        initialSausages = 0
        initialSpear = 0
        initialSpices = 0
        initialSword = 0
        initialVegetables = 0
        initialVine = 0
        initialCrossbow = 0
        initialMace = 0
        initialBowAndSparrow = 0
    }

    private func resourceRow(iconName: String, value: Binding<Int>, systemFallback: String) -> some View {
        let img = loadBarIcon(named: iconName)
        return VStack(spacing: 8) {
            Group {
                if let nsImg = img {
                    Image(nsImage: nsImg)
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(systemName: systemFallback)
                        .font(.system(size: 48))
                        .foregroundStyle(.white.opacity(0.95))
                }
            }
            .frame(width: 88, height: 88)
            HStack(spacing: 8) {
                Button {
                    value.wrappedValue = max(0, value.wrappedValue - resourceStep)
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(width: stepperButtonSize, height: stepperButtonSize)
                        .background(Color.white.opacity(0.15))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                Text("\(value.wrappedValue)")
                    .font(.system(size: 16, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.98))
                    .frame(minWidth: 40, alignment: .center)
                Button {
                    value.wrappedValue = min(resourceMax, value.wrappedValue + resourceStep)
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(width: stepperButtonSize, height: stepperButtonSize)
                        .background(Color.white.opacity(0.15))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 6)
    }

    private func importMap() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.title = L("solo_import_map")
        guard panel.runModal() == .OK, let url = panel.url,
              let data = MapFileManager.load(from: url) else { return }
        showResources = false
        showPersona = false
        page = .maps
        let side = MapStorage.folderSide(rows: data.rows, cols: data.cols)
        let name = data.mapName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? url.deletingPathExtension().lastPathComponent
            : data.mapName
        if let path = storeImportedMap(data, from: url, side: side, name: name) {
            catalogRevision += 1
            selectAndLoad(.catalog(path))
        } else {
            loadImportedDirectly(data)
        }
    }

    private func storeImportedMap(_ data: MapEditorSaveData, from url: URL, side: Int, name: String) -> String? {
        let fileName = MapStorage.fileName(forMapName: name, slotFallback: .solo)
        guard let relative = MapStorage.relativePath(side: side, fileName: fileName),
              let destination = MapStorage.fileURL(side: side, fileName: fileName) else { return nil }
        MapStorage.createSizeFoldersIfNeeded()
        if destination.path != url.path {
            if FileManager.default.fileExists(atPath: destination.path) {
                try? FileManager.default.removeItem(at: destination)
            }
            do {
                try FileManager.default.copyItem(at: url, to: destination)
            } catch {
                return nil
            }
        }
        let category = MapSizeCategory.from(rows: data.rows, cols: data.cols)
        MapCatalog.addOrUpdate(entry: MapCatalogEntry(
            path: relative,
            rows: data.rows,
            cols: data.cols,
            slot: MapEditorSlot.solo.rawValue,
            displayName: name,
            sizeCategory: category.rawValue,
            suggestedPlayers: MapEditorSlot.solo.defaultSuggestedPlayers,
            tags: MapEditorSlot.solo.defaultTags
        ))
        return relative
    }

    private func loadImportedDirectly(_ data: MapEditorSaveData) {
        selected = nil
        let cells = data.cells ?? GameMap.makeGrid(rows: data.rows, cols: data.cols)
        let heights: [String: CGFloat]
        if let stored = data.vertexHeights {
            heights = Dictionary(uniqueKeysWithValues: stored.map { ($0.key, CGFloat($0.value)) })
        } else {
            heights = GameMap.makeInitialVertexHeights(rows: data.rows, cols: data.cols)
        }
        let map = GameMap(rows: data.rows, cols: data.cols, cells: cells, vertexHeights: heights)
        map.replacePlacements(data.placements)
        map.replaceVertexOffsets(data.vertexOffsetPoints)
        map.replaceLordStarts(data.lordStartSlots)
        map.originOffsetX = CGFloat(data.originOffsetX ?? 0)
        map.originOffsetZ = CGFloat(data.originOffsetZ ?? 0)
        preparedFromFile = true
        preparedUnderground = data.undergroundPlacements ?? []
        withAnimation(.easeOut(duration: 0.18)) { loadProgress = 1 }
        preparedMap = map
    }

    private func L(_ key: String) -> String {
        LocalizedStrings.string(for: key, language: gameState.appLanguage)
    }
}

struct EmptyMapThumbnail: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.36, green: 0.48, blue: 0.22),
                    Color(red: 0.28, green: 0.38, blue: 0.16)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Canvas { context, size in
                let step = size.width / 8
                var path = Path()
                for i in 1..<8 {
                    let x = step * CGFloat(i)
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                    let y = step * CGFloat(i)
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                }
                context.stroke(path, with: .color(.white.opacity(0.12)), lineWidth: 0.8)
            }
        }
    }
}

#Preview {
    SoloSetupView(
        isPresented: .constant(true),
        showResources: .constant(false),
        showPersona: .constant(false)
    )
        .environmentObject(GameState())
        .frame(width: 1600, height: 920)
        .background(Color.black.opacity(0.5))
}
