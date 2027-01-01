//
//  MapEditorChoiceView.swift
//  Feudalism
//
//  Map Editor ulaz: Generiraj (slideri) · Prazna mapa od nule · Učitaj.
//

import SwiftUI

private let choiceTileHeight: CGFloat = 52
private let choiceTransitionDuration: Double = 0.22

private enum MapEditorEntryMode {
    case root
    case generate
    case blank
    case loadPicker(MapEditorSlot)
}

struct MapEditorChoiceView: View {
    @EnvironmentObject private var gameState: GameState
    @Binding var isPresented: Bool

    @State private var mode: MapEditorEntryMode = .root
    @State private var selectedPreset: MapSizePreset = .size200
    @State private var mapNameDraft: String = ""
    @State private var params: MapGenerationParams = {
        var p = MapGenerationParams.default
        p.syncLandSeaFromLand()
        return p
    }()
    @State private var isWorking = false
    @State private var loadErrorMessage: String?
    @State private var entryToDelete: MapCatalogEntry?

    var body: some View {
        Group {
            switch mode {
            case .root:
                rootContent
            case .generate:
                generateContent
            case .blank:
                blankContent
            case .loadPicker(let slot):
                mapPickerContent(slot: slot)
            }
        }
        .animation(.easeInOut(duration: choiceTransitionDuration), value: modeKey)
        .onAppear { MapStorage.createSizeFoldersIfNeeded() }
        .alert("Učitavanje mape", isPresented: Binding(
            get: { loadErrorMessage != nil },
            set: { if !$0 { loadErrorMessage = nil } }
        )) {
            Button("OK") { loadErrorMessage = nil }
        } message: {
            if let msg = loadErrorMessage { Text(msg) }
        }
        .alert("Izbrisati mapu?", isPresented: Binding(
            get: { entryToDelete != nil },
            set: { if !$0 { entryToDelete = nil } }
        )) {
            Button("Odustani", role: .cancel) { entryToDelete = nil }
            Button("Izbriši", role: .destructive) {
                if let entry = entryToDelete {
                    _ = gameState.deleteEditorMap(entry: entry)
                    entryToDelete = nil
                }
            }
        } message: {
            if let entry = entryToDelete {
                Text("Mapa „\(entry.displayName)” (\(entry.side)×\(entry.side)) bit će trajno izbrisana.")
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
        case .root: return "root"
        case .generate: return "gen"
        case .blank: return "blank"
        case .loadPicker(let s): return "load-\(s.rawValue)"
        }
    }

    // MARK: - Root

    private var rootContent: some View {
        VStack(spacing: 20) {
            header(title: "Uređivač mape", showBack: true) {
                withAnimation(.easeInOut(duration: choiceTransitionDuration)) { isPresented = false }
            }

            Text("Generiraj teren sliderima, ili kreni od prazne mape i uredi ručno.")
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.75))
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 12) {
                choiceButton(title: "Generiraj mapu", subtitle: "Rijeke, jezera, močvare, plodno, ruda…", icon: "slider.horizontal.3") {
                    mode = .generate
                }
                choiceButton(title: "Prazna mapa od nule", subtitle: "Samo tlo — sve uređuješ četkicama", icon: "square.dashed") {
                    mode = .blank
                }
                choiceButton(title: "Učitaj mapu", subtitle: "Otvori spremljenu mapu u editoru", icon: "folder") {
                    mode = .loadPicker(.solo)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(28)
    }

    // MARK: - Generate

    private var generateContent: some View {
        VStack(spacing: 16) {
            header(title: "Generiraj mapu", showBack: true) {
                mode = .root
            }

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
            header(title: "Prazna mapa", showBack: true) {
                mode = .root
            }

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

    // MARK: - Load

    private func mapPickerContent(slot: MapEditorSlot) -> some View {
        let _ = slot
        let entries = MapCatalog.allEntries()
        return VStack(spacing: 16) {
            header(title: "Učitaj mapu", showBack: true) {
                mode = .root
            }

            if entries.isEmpty {
                Text("Nema spremljenih mapa.")
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.65))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            ScrollView {
                VStack(spacing: 10) {
                    ForEach(entries) { entry in
                        HStack(spacing: 0) {
                            Button {
                                if gameState.loadEditorMap(entry: entry) {
                                    gameState.openMapEditorAfterLoad()
                                    isPresented = false
                                } else {
                                    loadErrorMessage = "Učitavanje mape nije uspjelo."
                                }
                            } label: {
                                HStack {
                                    Text(entry.displayName)
                                        .font(.system(size: 15, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.95))
                                    Spacer(minLength: 0)
                                    Text("\(entry.side)×\(entry.side)")
                                        .font(.system(size: 13))
                                        .foregroundStyle(.white.opacity(0.7))
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)

                            Button { entryToDelete = entry } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 16))
                                    .foregroundStyle(.white.opacity(0.8))
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.plain)
                        }
                        .background(Color.white.opacity(0.15))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            }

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

    private func header(title: String, showBack: Bool, back: @escaping () -> Void) -> some View {
        HStack {
            if showBack {
                Button(action: back) {
                    Label("Nazad", systemImage: "chevron.backward")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.95))
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
            Text(title)
                .font(.custom("Georgia", size: 22))
                .fontWeight(.bold)
                .foregroundStyle(.white.opacity(0.98))
            Spacer(minLength: 0)
            Color.clear.frame(width: 72, height: 24)
        }
    }

    private func choiceButton(title: String, subtitle: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 22))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(width: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.95))
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.55))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .foregroundStyle(.white.opacity(0.4))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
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
            loadErrorMessage = "Mapa „\(name)” već postoji. Odaberi drugi naziv ili je prvo obriši u popisu mapa."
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

#Preview {
    MapEditorChoiceView(isPresented: .constant(true))
        .environmentObject(GameState())
        .frame(width: 720, height: 640)
        .background(Color.gray.opacity(0.3))
}
