//
//  MapEditorChoiceView.swift
//  Feudalism
//
//  Mape: mreža pregleda odozgo; Nazad, Generiraj mapu, Uredi mapu i brojevi sudionika su u donjem baru.
//

import SwiftUI
import CoreGraphics

private let choiceTileHeight: CGFloat = 52
private let choiceTransitionDuration: Double = 0.22
private let mapPreviewSide: CGFloat = 118
private let mapsGridMinCell: CGFloat = 148

private enum MapEditorEntryMode {
    case list
    case generate
    case blank
}

struct MapEditorChoiceView: View {
    @EnvironmentObject private var gameState: GameState
    @Binding var isPresented: Bool

    @State private var mode: MapEditorEntryMode = .list
    @State private var selectedPreset: MapSizePreset = .size200
    @State private var mapNameDraft: String = ""
    @State private var params: MapGenerationParams = {
        var p = MapGenerationParams.default
        p.syncLandSeaFromLand()
        return p
    }()
    @State private var isWorking = false
    @State private var loadErrorMessage: String?
    @State private var selectedPaths: Set<String> = []
    @State private var infoEntry: MapCatalogEntry?
    @State private var participantFilter = MapParticipantFilter.showAll
    @State private var participantCounts: [String: Int] = [:]
    @State private var catalogTick = 0

    var body: some View {
        VStack(spacing: 12) {
            Group {
                switch mode {
                case .list:
                    mapsGridContent
                case .generate:
                    generateContent
                case .blank:
                    blankContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            mapsBottomBar
        }
        .animation(.easeInOut(duration: choiceTransitionDuration), value: modeKey)
        .onAppear { MapStorage.createSizeFoldersIfNeeded() }
        .task(id: catalogTick) {
            await refreshParticipantCounts()
        }
        .alert("Učitavanje mape", isPresented: Binding(
            get: { loadErrorMessage != nil },
            set: { if !$0 { loadErrorMessage = nil } }
        )) {
            Button("OK") { loadErrorMessage = nil }
        } message: {
            if let msg = loadErrorMessage { Text(msg) }
        }
        .alert("Info", isPresented: Binding(
            get: { infoEntry != nil },
            set: { if !$0 { infoEntry = nil } }
        )) {
            Button("OK") { infoEntry = nil }
        } message: {
            if let entry = infoEntry {
                Text(mapInfoMessage(for: entry))
            }
        }
        .disabled(isWorking)
        .overlay {
            if isWorking {
                ZStack {
                    Color.black.opacity(0.35)
                    ProgressView("Radim…")
                        .padding(20)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                }
            }
        }
    }

    private var modeKey: String {
        switch mode {
        case .list: return "list"
        case .generate: return "gen"
        case .blank: return "blank"
        }
    }

    // MARK: - Grid

    private var mapsGridContent: some View {
        let entries = MapCatalog.allEntries()
        let sections = MapCatalog.participantSections(
            from: entries,
            counts: participantCounts,
            filter: participantFilter
        )
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Mape")
                    .font(.custom("Georgia", size: 22))
                    .fontWeight(.bold)
                    .foregroundStyle(.white.opacity(0.98))
                Spacer(minLength: 8)
                Text(participantFilter.caption)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.yellow.opacity(0.92))
            }

            if entries.isEmpty {
                Text("Nema spremljenih mapa.")
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.65))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
            } else if sections.isEmpty {
                Text("Nema mapa za ovaj filter.")
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.65))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(sections) { section in
                            mapGridSection(section, showHeader: true)
                        }
                    }
                    .padding(.bottom, 8)
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 16)
        .id(catalogTick)
    }

    private func mapGridSection(_ section: MapCatalogSection, showHeader: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if showHeader {
                Text(section.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.78))
            }
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: mapsGridMinCell), spacing: 12)],
                spacing: 12
            ) {
                ForEach(section.entries) { entry in
                    mapGridCell(entry)
                }
            }
        }
    }

    private func mapGridCell(_ entry: MapCatalogEntry) -> some View {
        let selected = selectedPaths.contains(entry.path)
        return ZStack(alignment: .topTrailing) {
            Button {
                toggleMapSelection(entry)
            } label: {
                VStack(spacing: 8) {
                    MapTopDownPreviewThumb(catalogPath: entry.path, side: mapPreviewSide)
                    Text(entry.displayName)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.95))
                        .lineLimit(1)
                    Text("\(entry.side)×\(entry.side)")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.7))
                    Text(participantLabel(for: entry))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.yellow.opacity(0.8))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)

            Button { infoEntry = entry } label: {
                Image(systemName: "info.circle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.95))
                    .frame(width: 28, height: 28)
                    .background(Color.black.opacity(0.35), in: Circle())
            }
            .buttonStyle(.plain)
            .padding(6)
            .help("Info")
            .accessibilityLabel("Info")
        }
        .background(selected ? Color.yellow.opacity(0.28) : Color.white.opacity(0.14))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(selected ? Color.yellow.opacity(0.95) : Color.clear, lineWidth: 2.5)
        )
    }

    // MARK: - Bottom bar

    private var mapsBottomBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                mapsDockButton(title: "Nazad", icon: "chevron.backward", on: false, expands: mode != .list) {
                    mapsDockBack()
                }
                if mode == .list {
                    mapsDockButton(title: "Generiraj mapu", icon: "slider.horizontal.3", on: false, expands: false) {
                        mode = .generate
                    }
                    mapsDockButton(title: "Uredi mapu", icon: "pencil", on: selectedPaths.count == 1, expands: false) {
                        openSelectedMapForEditing()
                    }
                    .opacity(selectedPaths.count == 1 ? 1 : 0.55)
                    mapsDockButton(title: "Prazna mapa", icon: "square.dashed", on: false, expands: false) {
                        mode = .blank
                    }
                    Spacer(minLength: 8)
                    participantToggleRow
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
        }
        .frame(maxWidth: 1080)
        .background { BottomBarIslandChrome(corner: 26) }
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .padding(.horizontal, 18)
        .padding(.bottom, 12)
    }

    private var participantToggleRow: some View {
        HStack(spacing: 6) {
            ForEach(MapParticipantCount.allCounts, id: \.self) { n in
                let on = participantFilter.isOn(n)
                Button {
                    participantFilter.toggle(n)
                } label: {
                    Text("\(n)")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(on ? .black : .white.opacity(0.38))
                        .frame(width: 28, height: 28)
                        .background(
                            on ? Color.yellow.opacity(0.92) : Color.white.opacity(0.08),
                            in: Circle()
                        )
                        .overlay(
                            Circle().stroke(on ? Color.clear : Color.white.opacity(0.18), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .help(n == 1 ? "1 Solo" : "\(n) Sukob")
            }
        }
    }

    private func participantLabel(for entry: MapCatalogEntry) -> String {
        let count = MapParticipantBrowse.count(for: entry, counts: participantCounts)
        return count <= 1 ? "Solo" : "Sukob · \(count)"
    }

    private func mapKindLabel(for entry: MapCatalogEntry) -> String {
        MapParticipantCount.groupTitle(for: MapParticipantBrowse.count(for: entry, counts: participantCounts))
    }

    private func mapInfoMessage(for entry: MapCatalogEntry) -> String {
        let count = MapParticipantBrowse.count(for: entry, counts: participantCounts)
        return """
        Naziv: \(entry.displayName)
        Veličina: \(entry.side)×\(entry.side)
        Sudionici: \(count)
        \(mapKindLabel(for: entry))
        """
    }

    private func toggleMapSelection(_ entry: MapCatalogEntry) {
        if selectedPaths.contains(entry.path) {
            selectedPaths.remove(entry.path)
        } else {
            selectedPaths.insert(entry.path)
        }
    }

    private func openSelectedMapForEditing() {
        guard selectedPaths.count == 1, let path = selectedPaths.first else { return }
        guard let entry = MapCatalog.allEntries().first(where: { $0.path == path }) else { return }
        if gameState.loadEditorMap(entry: entry) {
            gameState.openMapEditorAfterLoad()
            isPresented = false
        } else {
            loadErrorMessage = "Učitavanje mape nije uspjelo."
        }
    }

    private func refreshParticipantCounts() async {
        let entries = MapCatalog.allEntries()
        var next: [String: Int] = [:]
        for entry in entries {
            next[entry.path] = MapParticipantCount.fromCatalogSlot(entry.slot)
        }
        participantCounts = next
        for entry in entries {
            let lordCount = await MapParticipantCountLoader.shared.lordStartCount(catalogPath: entry.path)
            next[entry.path] = MapParticipantCount.resolved(
                lordStartCount: lordCount,
                catalogSlot: entry.slot
            )
            participantCounts = next
        }
    }

    private func mapsDockBack() {
        if mode == .list {
            withAnimation(.easeInOut(duration: choiceTransitionDuration)) { isPresented = false }
        } else {
            mode = .list
        }
    }

    private func mapsDockButton(title: String, icon: String, on: Bool, expands: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(on ? .black : .white.opacity(0.95))
            .frame(maxWidth: expands ? .infinity : nil, minHeight: 44)
            .padding(.horizontal, expands ? 0 : 10)
            .padding(.vertical, 4)
            .background(
                on ? Color.yellow.opacity(0.92) : Color.clear,
                in: RoundedRectangle(cornerRadius: 10)
            )
        }
        .buttonStyle(.plain)
        .help(title)
    }

    // MARK: - Generate

    private var generateContent: some View {
        VStack(spacing: 16) {
            header(title: "Generiraj mapu")

            mapNameField
            sizePicker

            ScrollView {
                VStack(spacing: 14) {
                    startPositionsRow
                    modeHintRow
                    if params.clampedStartPositions == 1 {
                        Text("Solo: odaberi veličinu (200×200 …) i naziv iznad, zatim generiraj.")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.6))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    sectionLabel("Mapa (100%)")
                    Text("Kopno + more = cijela mapa. Povećaj more → kopno se smanjuje.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    sliderRow("Kopno", value: landMassBinding)
                    sliderRow("More", value: seaBinding)
                    if params.hasSea {
                        coastShapeRow
                    }

                    Divider().background(Color.white.opacity(0.2))

                    sectionLabel("Od kopna")
                    Text("Na kopnu je zemlja 100%. Rijeke, jezera, kamen, željezo i oranice smanjuju zemlju. Sve to i dalje ostaje kopno, ne more.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    earthRemainderRow
                    riverCountRow
                    landShareRow("Jezera", feature: .lakes)
                    landShareRow("Močvare", feature: .swamps)
                    landShareRow("Plodna zemlja", feature: .fertile)
                    landShareRow("Pustinja", feature: .desert)
                    landShareRow("Željezo", feature: .iron)
                    landShareRow("Kamen", feature: .stone)
                    sliderRow("Stabla", value: $params.trees)
                    sliderRow("Od toga šuma", value: $params.forest)
                    if params.forestHabitatsVisible {
                        forestHabitatSliders
                    }
                    sliderRow("Brda (visina)", value: $params.hills)

                    HStack {
                        Text("Sjeme: \(params.seed)")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.55))
                        Spacer()
                        Button("Novo sjeme") {
                            params.randomizeSeed()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.12), in: Capsule())
                    }
                }
                .padding(.vertical, 4)
            }

            Text("Mapa se sprema kao „\(resolvedMapName(prefix: "Generirano"))” (\(selectedPreset.rawValue)).")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.55))
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                startCreate(generation: params, namePrefix: "Generirano")
            } label: {
                Text("Generiraj, spremi i otvori editor")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: choiceTileHeight)
                    .background(
                        canCreateMap ? Color.green.opacity(0.85) : Color.white.opacity(0.2),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
            }
            .buttonStyle(.plain)
            .disabled(!canCreateMap || isWorking)
        }
        .padding(28)
    }

    // MARK: - Blank

    private var blankContent: some View {
        VStack(spacing: 20) {
            header(title: "Prazna mapa")

            Text("Sve ćelije su obično tlo. Rijeke, rude i ostalo postavljaš u editoru.")
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.75))
                .frame(maxWidth: .infinity, alignment: .leading)

            mapNameField
            sizePicker

            Text("Sprema se kao „\(resolvedMapName(prefix: "Prazna"))” (\(selectedPreset.rawValue)).")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.55))
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                startCreate(generation: nil, namePrefix: "Prazna")
            } label: {
                Text("Spremi i otvori praznu mapu")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: choiceTileHeight)
                    .background(
                        canCreateMap ? Color.white.opacity(0.22) : Color.white.opacity(0.1),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
            }
            .buttonStyle(.plain)
            .disabled(!canCreateMap || isWorking)

            Spacer(minLength: 0)
        }
        .padding(28)
    }

    // MARK: - Shared UI

    private var mapNameField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Naziv mape")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
            TextField("npr. Moja solo 200", text: $mapNameDraft)
                .textFieldStyle(.plain)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .foregroundStyle(.white)
            Text("Obavezno za solo i sve nove mape.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.45))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var sizePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Veličina (200×200 pa nadalje)")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
            HStack(spacing: 8) {
                ForEach(MapSizePreset.allCases) { preset in
                    Button {
                        selectedPreset = preset
                    } label: {
                        Text(preset.rawValue)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(selectedPreset == preset ? .black : .white.opacity(0.85))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(
                                selectedPreset == preset ? Color.yellow : Color.white.opacity(0.12),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var canCreateMap: Bool {
        !mapNameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func resolvedMapName(prefix: String) -> String {
        let trimmed = mapNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return "\(prefix) \(selectedPreset.side)"
    }

    private var startPositionsRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Početne pozicije")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                Text("\(params.clampedStartPositions)")
                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.yellow.opacity(0.95))
            }
            Text(params.clampedStartPositions == 1
                 ? "1 dvorac = Solo građenje / Infinity"
                 : "\(params.clampedStartPositions) dvorca = Rat / Ekonomija / Diplomacija")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.55))
            HStack(spacing: 10) {
                ForEach(1...GameMap.maxLordStarts, id: \.self) { n in
                    Button {
                        params.startPositions = n
                    } label: {
                        Text("\(n)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(params.clampedStartPositions == n ? .black : .white.opacity(0.85))
                            .frame(width: 28, height: 28)
                            .background(
                                params.clampedStartPositions == n ? Color.yellow : Color.white.opacity(0.12),
                                in: Circle()
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var modeHintRow: some View {
        HStack(spacing: 8) {
            Image(systemName: params.clampedStartPositions <= 1 ? "hammer.fill" : "shield.fill")
                .foregroundStyle(.yellow.opacity(0.9))
            Text(GameModeKind.summary(forLordStartCount: params.clampedStartPositions))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    /// Kopno ↔ more: zbroj uvijek 100%.
    private var landMassBinding: Binding<Double> {
        Binding(
            get: { params.landMass },
            set: { newValue in
                params.landMass = min(1, max(0, newValue))
                params.syncLandSeaFromLand()
            }
        )
    }

    private var seaBinding: Binding<Double> {
        Binding(
            get: { params.sea },
            set: { newValue in
                params.sea = min(1, max(0, newValue))
                params.syncLandSeaFromSea()
            }
        )
    }

    /// Oblik obale samo kad more postoji. Zadano: Uvala.
    private var coastShapeRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Oblik obale")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.9))
            HStack(spacing: 8) {
                ForEach(CoastShape.allCases) { shape in
                    Button {
                        params.coastShape = shape
                    } label: {
                        Text(shape.displayName)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(params.coastShape == shape ? .black : .white.opacity(0.85))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(
                                params.coastShape == shape ? Color.yellow : Color.white.opacity(0.12),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Zemlja je ostatak kopna. Raste kad se ostali udjeli kopna smanje.
    private var earthRemainderRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Zemlja")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                Text("\(Int((params.earthShare * 100).rounded()))%")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.55))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Capsule()
                        .fill(Color.yellow.opacity(0.75))
                        .frame(width: max(4, geo.size.width * params.earthShare))
                }
            }
            .frame(height: 8)
            Text("Ostatak kopna nakon rijeka, jezera, močvara, oranica, pustinje, kamena i željeza.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.4))
        }
    }

    @ViewBuilder
    private var forestHabitatSliders: some View {
        Text("Šumska staništa. Klizač se vidi samo ako to stanište postoji na mapi.")
            .font(.system(size: 11))
            .foregroundStyle(.white.opacity(0.45))
            .frame(maxWidth: .infinity, alignment: .leading)
        if params.showsTreesBySeaSlider {
            sliderRow("Stabla uz more", value: $params.treesBySea)
        }
        if params.showsPalmSlider {
            sliderRow("Stabla na pijesku (palme)", value: $params.treesOnSand)
        }
        if params.showsFarmlandTreeSlider {
            sliderRow("Stabla na oranicama", value: $params.treesOnFarmland)
        }
        if params.showsWillowSlider {
            sliderRow("Stabla uz vodu / jezera (vrbe)", value: $params.treesByWater)
        }
        if params.showsReedSlider {
            sliderRow("Biljke u močvari (trstika)", value: $params.reedsInSwamp)
        }
    }

    private func landShareRow(_ title: String, feature: LandCompositionFeature) -> some View {
        sliderRow(title, value: Binding(
            get: {
                switch feature {
                case .lakes: return params.lakes
                case .swamps: return params.swamps
                case .fertile: return params.fertile
                case .desert: return params.desert
                case .iron: return params.iron
                case .stone: return params.stone
                case .rivers: return params.riverLandShare
                }
            },
            set: { newValue in
                params.setLandShare(feature, newValue)
                if params.clampedRivers > params.maxAllowedRivers {
                    params.setRiverCount(params.maxAllowedRivers)
                }
            }
        ))
    }

    private var riverCountRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Rijeke")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                Text("\(params.clampedRivers)")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.55))
            }
            Slider(
                value: Binding(
                    get: { Double(params.clampedRivers) },
                    set: { params.setRiverCount(Int($0.rounded())) }
                ),
                in: 0...Double(MapGenerationParams.maxRivers),
                step: 1
            )
            .tint(.yellow)
        }
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.yellow.opacity(0.85))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sliderRow(_ title: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                Text("\(Int((value.wrappedValue * 100).rounded()))%")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.55))
            }
            Slider(value: value, in: 0...1, step: 0.01)
                .tint(.yellow)
        }
    }

    private func header(title: String) -> some View {
        Text(title)
            .font(.custom("Georgia", size: 22))
            .fontWeight(.bold)
            .foregroundStyle(.white.opacity(0.98))
            .frame(maxWidth: .infinity)
    }

    private func startCreate(generation: MapGenerationParams?, namePrefix: String) {
        let name = resolvedMapName(prefix: namePrefix)
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            loadErrorMessage = "Unesi naziv mape."
            return
        }
        let catalogSlot = generation?.catalogSlot ?? .solo
        let fileName = MapStorage.fileName(forMapName: name, slotFallback: catalogSlot)
        if let fileURL = MapStorage.fileURL(side: selectedPreset.side, fileName: fileName),
           FileManager.default.fileExists(atPath: fileURL.path) {
            loadErrorMessage = "Mapa „\(name)” već postoji. Odaberi drugi naziv ili je prvo obriši u mreži mapa."
            return
        }
        // Solo (1 start): uvijek solo slot; više startova → dual/trio…
        var gen = generation
        if var g = gen {
            g.syncLandSeaFromLand()
            g.clampLandComposition()
            if g.clampedStartPositions == 1 {
                g.startPositions = 1
            }
            gen = g
        }
        isWorking = true
        gameState.createMapAndOpenEditor(
            name: name,
            side: selectedPreset.side,
            generation: gen
        ) { success in
            isWorking = false
            if success { isPresented = false }
            else { loadErrorMessage = "Kreiranje mape nije uspjelo." }
        }
    }
}

/// Sličica mape: učitava se izvan glavne niti, prikaz ostaje na njoj.
private struct MapTopDownPreviewThumb: View {
    let catalogPath: String
    var side: CGFloat = mapPreviewSide
    @State private var image: CGImage?

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
            } else {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(0.08))
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 1)
        )
        .task(id: catalogPath) {
            image = await MapTopDownPreviewLoader.shared.image(catalogPath: catalogPath)
        }
    }
}

#Preview {
    MapEditorChoiceView(isPresented: .constant(true))
        .environmentObject(GameState())
        .frame(width: 720, height: 640)
        .background(Color.gray.opacity(0.3))
}
