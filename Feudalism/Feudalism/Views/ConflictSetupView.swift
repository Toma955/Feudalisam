//
//  ConflictSetupView.swift
//  Feudalism
//
//  Sukob: mapa 2+ → startovi (Ja / AI drag-drop) → resursi → Pokreni.
//

import SwiftUI

private enum ConflictMapChoice: Hashable {
    case catalog(String)
}

private enum ConflictSetupPage {
    case maps
    case seats
    case resources
}

/// Tko sjeda na lord start — bez akademije / razmišljanja.
enum ConflictSeatOccupant: String, Hashable, Transferable {
    case human
    case ai

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation { $0.rawValue }
    }
}

struct ConflictSetupView: View {
    @EnvironmentObject private var gameState: GameState
    @Binding var isPresented: Bool

    @State private var selected: ConflictMapChoice?
    @State private var catalogRevision = 0
    @State private var page: ConflictSetupPage = .maps
    @State private var barSelection: ConflictSetupBarItem = .maps
    @State private var loadProgress: Double = 0
    @State private var preparedMap: GameMap?
    @State private var preparedFromFile = false
    @State private var preparedUnderground: [Placement] = []
    @State private var loadToken = UUID()
    @State private var mapLoadError: String?
    /// slot (1…8) → Ja / AI
    @State private var seatAssignments: [Int: ConflictSeatOccupant] = [:]
    @State private var palettePick: ConflictSeatOccupant? = .human
    @State private var resourcePreset: SoloResourcePreset = .basic
    @State private var initialGold: Int = StartingResources.soloBasic.gold
    @State private var initialWood: Int = StartingResources.soloBasic.wood
    @State private var initialIron: Int = StartingResources.soloBasic.iron
    @State private var initialStone: Int = StartingResources.soloBasic.stone
    @State private var initialFood: Int = StartingResources.soloBasic.food
    @State private var initialHop: Int = StartingResources.soloBasic.hop
    @State private var initialHay: Int = StartingResources.soloBasic.hay
    @State private var showQuickMatchSetup = false

    private let cardSide: CGFloat = 96

    private var startSlots: [Int] {
        guard let map = preparedMap else { return [] }
        return map.lordStarts.keys.sorted()
    }

    private var seatsFilled: Bool {
        let slots = startSlots
        guard slots.count >= 2 else { return false }
        return slots.allSatisfy { seatAssignments[$0] != nil }
    }

    private var canStart: Bool {
        preparedMap != nil
            && loadProgress >= 1
            && mapLoadError == nil
            && seatsFilled
    }

    var body: some View {
        Group {
            if showQuickMatchSetup {
                QuickMatchSetupView(
                    onBack: { showQuickMatchSetup = false },
                    onStarted: {
                        showQuickMatchSetup = false
                        isPresented = false
                    }
                )
                .environmentObject(gameState)
            } else {
                conflictSetupBody
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { applyResourcePreset(.basic) }
        .onDisappear { loadToken = UUID() }
    }

    private var conflictSetupBody: some View {
        VStack(spacing: 12) {
            header
            Group {
                switch page {
                case .maps: mapsPage
                case .seats: seatsPage
                case .resources: resourcesPage
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            if let mapLoadError {
                Text(mapLoadError)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.orange)
            }
            ConflictSetupBottomBar(
                selection: barSelection,
                recordingOn: gameState.recordThisMatch,
                canStart: canStart,
                loadProgress: loadProgress
            ) { selectBarItem($0) }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(LocalizedStrings.string(for: "menu_campaign", language: gameState.appLanguage))
                    .font(.custom("Georgia", size: 22))
                    .foregroundStyle(.white.opacity(0.98))
                Text(LocalizedStrings.string(for: "conflict_setup_hint", language: gameState.appLanguage))
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.65))
            }
            Spacer(minLength: 8)
            Button {
                gameState.recordThisMatch.toggle()
            } label: {
                Label(
                    gameState.recordThisMatch
                        ? LocalizedStrings.string(for: "conflict_record_on", language: gameState.appLanguage)
                        : LocalizedStrings.string(for: "conflict_record", language: gameState.appLanguage),
                    systemImage: gameState.recordThisMatch ? "record.circle.fill" : "record.circle"
                )
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(gameState.recordThisMatch ? .black : .white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(gameState.recordThisMatch ? Color.yellow : Color.white.opacity(0.1), in: Capsule())
            }
            .buttonStyle(.plain)
            .help(LocalizedStrings.string(for: "solo_record", language: gameState.appLanguage))
            Button {
                showQuickMatchSetup = true
            } label: {
                Text(LocalizedStrings.string(for: "conflict_quick_match", language: gameState.appLanguage))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.yellow.opacity(0.95), in: Capsule())
            }
            .buttonStyle(.plain)
            .help(LocalizedStrings.string(for: "conflict_quick_match_help", language: gameState.appLanguage))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Mape

    private var mapsPage: some View {
        VStack(spacing: 10) {
            Text(LocalizedStrings.string(for: "solo_maps", language: gameState.appLanguage))
                .font(.custom("Georgia", size: 18))
                .foregroundStyle(.white.opacity(0.95))
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .top, spacing: 10) {
                ForEach(MapSizePreset.allCases) { preset in
                    sizeColumn(preset)
                }
            }
        }
    }

    private func sizeColumn(_ preset: MapSizePreset) -> some View {
        let entries = MapCatalog.entries(forSide: preset.side).filter(\.isConflictEligible)
        return VStack(alignment: .center, spacing: 8) {
            Text("\(preset.side)×\(preset.side)")
                .font(.custom("Georgia", size: 17))
                .fontWeight(.semibold)
                .foregroundStyle(.white.opacity(0.95))
                .frame(maxWidth: .infinity)
            ScrollView {
                VStack(spacing: 10) {
                    if entries.isEmpty {
                        Text("—")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.4))
                            .padding(.top, 12)
                    }
                    ForEach(entries) { entry in
                        mapCard(entry)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .id(catalogRevision)
    }

    private func mapCard(_ entry: MapCatalogEntry) -> some View {
        let choice = ConflictMapChoice.catalog(entry.path)
        let isOn = selected == choice
        return VStack(spacing: 6) {
            Button {
                selectAndLoad(choice)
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
            .help(entry.displayName)
            Text(entry.displayName)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: cardSide)
            Text(entry.suggestedPlayers)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.white.opacity(0.45))
        }
    }

    // MARK: - Startovi (drag & drop)

    private var seatsPage: some View {
        let language = gameState.appLanguage
        return VStack(alignment: .leading, spacing: 12) {
            Text(LocalizedStrings.string(for: "conflict_seats_hint", language: language))
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.6))

            HStack(spacing: 12) {
                seatPaletteChip(
                    occupant: .human,
                    title: LocalizedStrings.string(for: "conflict_seat_you", language: language),
                    color: Color(hex: "2E86AB") ?? .blue,
                    icon: "person.fill"
                )
                seatPaletteChip(
                    occupant: .ai,
                    title: LocalizedStrings.string(for: "conflict_seat_ai", language: language),
                    color: Color(hex: "C0392B") ?? .red,
                    icon: "cpu"
                )
                Spacer(minLength: 0)
                if preparedMap == nil || loadProgress < 1 {
                    Text(LocalizedStrings.string(for: "conflict_start_hint", language: language))
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }

            if let map = preparedMap, loadProgress >= 1 {
                ConflictSeatMapBoard(
                    map: map,
                    assignments: $seatAssignments,
                    palettePick: $palettePick,
                    language: language
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.06))
                    .overlay(
                        Text(LocalizedStrings.string(for: "solo_maps", language: language))
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.4))
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func seatPaletteChip(
        occupant: ConflictSeatOccupant,
        title: String,
        color: Color,
        icon: String
    ) -> some View {
        let picked = palettePick == occupant
        return HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
            Text(title)
                .font(.system(size: 13, weight: .semibold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(color.opacity(picked ? 0.85 : 0.45))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(picked ? Color.yellow.opacity(0.95) : Color.white.opacity(0.2), lineWidth: picked ? 2 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .onTapGesture { palettePick = occupant }
        .draggable(occupant)
        .help(LocalizedStrings.string(for: "conflict_opponent_hint", language: gameState.appLanguage))
    }

    // MARK: - Resursi

    private var resourcesPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                ForEach(SoloResourcePreset.allCases.filter { $0 != .manual }) { preset in
                    Button {
                        applyResourcePreset(preset)
                    } label: {
                        Text(preset.title)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(resourcePreset == preset ? .black : .white.opacity(0.9))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(resourcePreset == preset ? Color.yellow.opacity(0.9) : Color.white.opacity(0.1), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    resourcePreset = .manual
                } label: {
                    Text(SoloResourcePreset.manual.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(resourcePreset == .manual ? .black : .white.opacity(0.9))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(resourcePreset == .manual ? Color.yellow.opacity(0.9) : Color.white.opacity(0.1), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            resourceStepper("Zlato", value: $initialGold)
            resourceStepper("Drvo", value: $initialWood)
            resourceStepper("Željezo", value: $initialIron)
            resourceStepper("Kamen", value: $initialStone)
            resourceStepper("Hrana", value: $initialFood)
            resourceStepper("Hmelj", value: $initialHop)
            resourceStepper("Sijeno", value: $initialHay)
            Spacer(minLength: 0)
        }
    }

    private func resourceStepper(_ title: String, value: Binding<Int>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 72, alignment: .leading)
            Spacer()
            Button {
                value.wrappedValue = max(0, value.wrappedValue - 25)
                resourcePreset = .manual
            } label: {
                Image(systemName: "minus")
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
            Text("\(value.wrappedValue)")
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
                .frame(minWidth: 56)
            Button {
                value.wrappedValue = min(GameLimits.maxGold, value.wrappedValue + 25)
                resourcePreset = .manual
            } label: {
                Image(systemName: "plus")
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Navigacija / load

    private func selectBarItem(_ item: ConflictSetupBarItem) {
        switch item {
        case .back:
            if showQuickMatchSetup {
                showQuickMatchSetup = false
            } else {
                withAnimation(.easeInOut(duration: 0.28)) { isPresented = false }
            }
        case .start:
            guard canStart else { return }
            startSelected()
        case .record:
            gameState.recordThisMatch.toggle()
        case .maps:
            barSelection = .maps
            page = .maps
        case .seats:
            barSelection = .seats
            page = .seats
        case .resources:
            barSelection = .resources
            page = .resources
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
    }

    private func selectAndLoad(_ choice: ConflictMapChoice) {
        selected = choice
        preparedMap = nil
        preparedUnderground = []
        preparedFromFile = false
        mapLoadError = nil
        seatAssignments = [:]
        loadProgress = 0
        let token = UUID()
        loadToken = token
        Task { await loadChoice(choice, token: token) }
    }

    private func loadChoice(_ choice: ConflictMapChoice, token: UUID) async {
        switch choice {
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
                let starts = map.orderedLordStarts.count
                if starts < 2 {
                    preparedMap = nil
                    preparedUnderground = []
                    preparedFromFile = false
                    seatAssignments = [:]
                    loadProgress = 0
                    mapLoadError = LocalizedStrings.string(for: "conflict_map_needs_starts", language: gameState.appLanguage)
                    return
                }
                mapLoadError = nil
                preparedFromFile = fromFile
                preparedUnderground = underground
                seatAssignments = defaultSeatAssignments(for: map)
                withAnimation(.easeOut(duration: 0.18)) { loadProgress = 1 }
                preparedMap = map
                barSelection = .seats
                page = .seats
            } else {
                preparedMap = nil
                preparedUnderground = []
                preparedFromFile = false
                seatAssignments = [:]
                loadProgress = 0
                mapLoadError = LocalizedStrings.string(for: "conflict_map_load_failed", language: gameState.appLanguage)
            }
        }
    }

    /// Prvi start = Ja, ostali = AI (može se premjestiti).
    private func defaultSeatAssignments(for map: GameMap) -> [Int: ConflictSeatOccupant] {
        let slots = map.lordStarts.keys.sorted()
        var result: [Int: ConflictSeatOccupant] = [:]
        for (i, slot) in slots.enumerated() {
            result[slot] = i == 0 ? .human : .ai
        }
        return result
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
            if let encoded = data.vertexHeights, !encoded.isEmpty {
                heights = Dictionary(uniqueKeysWithValues: encoded.map { ($0.key, CGFloat($0.value)) })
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
            if let seas = data.seaPolygons { map.setSeaPolygons(seas) }
            await reportProgress(0.97, token: token)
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
        let slots = map.lordStarts.keys.sorted()
        var realms: [Realm] = []
        var orderedStarts: [Int: MapCoordinate] = [:]
        var aiPick = 0
        let aiPool = AILordProfileStore.shared.realmLordProfiles
        let playerName = gameState.playerProfileName.trimmingCharacters(in: .whitespacesAndNewlines)

        for (index, slot) in slots.enumerated() {
            guard let occupant = seatAssignments[slot], let coord = map.lordStarts[slot] else { continue }
            orderedStarts[index + 1] = coord
            let groupId = String(format: "%03d", index)
            switch occupant {
            case .human:
                realms.append(Realm(
                    name: playerName.isEmpty ? "Igrač" : playerName,
                    colorHex: "2E86AB",
                    groupId: groupId,
                    lordType: .human
                ))
            case .ai:
                guard !aiPool.isEmpty else { continue }
                let profile = aiPool[aiPick % aiPool.count]
                aiPick += 1
                realms.append(Realm(
                    name: profile.localizedName(language: gameState.appLanguage),
                    colorHex: profile.displayColorHex,
                    groupId: groupId,
                    lordType: .computer,
                    aiProfileId: profile.id
                ))
            }
        }
        guard realms.count >= 2 else { return }

        let playMap = map.duplicated()
        playMap.replaceLordStarts(orderedStarts)

        AudioManager.shared.stopIntroSoundtrack()
        gameState.startConflictWithPreparedMap(
            map: playMap,
            loadedFromFile: preparedFromFile,
            undergroundPlacements: preparedUnderground,
            realms: realms,
            initialGold: initialGold,
            initialWood: initialWood,
            initialIron: initialIron,
            initialStone: initialStone,
            initialFood: initialFood,
            initialHop: initialHop,
            initialHay: initialHay
        )
        isPresented = false
    }
}

// MARK: - Mapa sa start markerima

private struct ConflictSeatMapBoard: View {
    let map: GameMap
    @Binding var assignments: [Int: ConflictSeatOccupant]
    @Binding var palettePick: ConflictSeatOccupant?
    var language: AppLanguage

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let board = CGSize(width: side, height: side)
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.32, green: 0.44, blue: 0.20),
                                Color(red: 0.22, green: 0.32, blue: 0.14)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                gridLines(in: board)
                ForEach(map.lordStarts.keys.sorted(), id: \.self) { slot in
                    if let coord = map.lordStarts[slot] {
                        seatMarker(slot: slot, coord: coord, board: board)
                    }
                }
            }
            .frame(width: board.width, height: board.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func gridLines(in board: CGSize) -> some View {
        Canvas { context, size in
            let step = size.width / 10
            var path = Path()
            for i in 1..<10 {
                let x = step * CGFloat(i)
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
                let y = step * CGFloat(i)
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(path, with: .color(.white.opacity(0.12)), lineWidth: 0.8)
        }
        .frame(width: board.width, height: board.height)
    }

    private func seatMarker(slot: Int, coord: MapCoordinate, board: CGSize) -> some View {
        let rows = max(1, map.rows)
        let cols = max(1, map.cols)
        let x = (CGFloat(coord.col) + 0.5) / CGFloat(cols) * board.width
        let y = (CGFloat(coord.row) + 0.5) / CGFloat(rows) * board.height
        let occ = assignments[slot]
        let color = occ == .human
            ? (Color(hex: "2E86AB") ?? .blue)
            : (occ == .ai ? (Color(hex: "C0392B") ?? .red) : LordStartPalette.swiftUIColor(slot: slot))
        let label: String = {
            switch occ {
            case .human: return LocalizedStrings.string(for: "conflict_seat_you", language: language)
            case .ai: return LocalizedStrings.string(for: "conflict_seat_ai", language: language)
            case nil: return "\(slot)"
            }
        }()

        return ZStack {
            Circle()
                .fill(color.opacity(occ == nil ? 0.35 : 0.92))
                .frame(width: 36, height: 36)
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(0.85), lineWidth: 2)
                )
            Text(label)
                .font(.system(size: occ == nil ? 12 : 10, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: 32)
        }
        .position(x: x, y: y)
        .modifier(ConflictSeatDragModifier(occupant: occ, color: color))
        .dropDestination(for: ConflictSeatOccupant.self) { items, _ in
            guard let first = items.first else { return false }
            assignments[slot] = first
            return true
        }
        .onTapGesture {
            if let pick = palettePick {
                assignments[slot] = pick
            } else if assignments[slot] != nil {
                assignments[slot] = nil
            }
        }
        .help(LocalizedStrings.string(for: "conflict_opponent_hint", language: language))
    }
}

private struct ConflictSeatDragModifier: ViewModifier {
    let occupant: ConflictSeatOccupant?
    let color: Color

    func body(content: Content) -> some View {
        if let occupant {
            content.draggable(occupant) {
                Circle()
                    .fill(color)
                    .frame(width: 28, height: 28)
            }
        } else {
            content
        }
    }
}
