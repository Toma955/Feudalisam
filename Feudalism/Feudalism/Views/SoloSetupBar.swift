//
//  SoloSetupBar.swift
//  Feudalism
//
//  Donji bar Solo setupa: Natrag · Mape · Resursi · Osoba · Snimi · Pokreni.
//

import SwiftUI

enum SoloSetupBarItem: String, CaseIterable, Identifiable {
    case back
    case maps
    case resources
    case persona
    case record
    case start

    var id: String { rawValue }

    func title(_ language: AppLanguage) -> String {
        switch self {
        case .back: return LocalizedStrings.string(for: "menu_back", language: language)
        case .maps: return LocalizedStrings.string(for: "solo_maps", language: language)
        case .resources: return LocalizedStrings.string(for: "solo_resources", language: language)
        case .persona: return LocalizedStrings.string(for: "solo_persona", language: language)
        case .record: return LocalizedStrings.string(for: "solo_record", language: language)
        case .start: return LocalizedStrings.string(for: "solo_start", language: language)
        }
    }
}

enum SoloResourcePreset: String, CaseIterable, Identifiable {
    case basic
    case rich
    case manual

    var id: String { rawValue }

    var title: String {
        switch self {
        case .basic: return "Osnovni"
        case .rich: return "Bogati"
        case .manual: return "Ručno"
        }
    }

    var resources: StartingResources? {
        switch self {
        case .basic: return StartingResourcesLoader.startingResources(for: "solo")
        case .rich: return .soloRich
        case .manual: return nil
        }
    }
}

struct SoloSetupBottomBar: View {
    @EnvironmentObject private var gameState: GameState
    var selection: SoloSetupBarItem
    var recordingOn: Bool
    var canStart: Bool
    var loadProgress: Double
    var iconSize: CGFloat = 40
    /// Npr. eksperiment: bez Osobe / Snimi (snimanje je uvijek uključeno).
    var hiddenItems: Set<SoloSetupBarItem> = []
    var onSelect: (SoloSetupBarItem) -> Void

    private var visibleItems: [SoloSetupBarItem] {
        SoloSetupBarItem.allCases.filter { !hiddenItems.contains($0) }
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(visibleItems) { item in
                if item == .start {
                    startButton
                } else {
                    Button {
                        onSelect(item)
                    } label: {
                        icon(for: item)
                            .frame(maxWidth: .infinity, minHeight: iconSize)
                            .padding(.vertical, 2)
                            .background(
                                highlight(for: item) ? Color.white.opacity(0.18) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 10)
                            )
                    }
                    .buttonStyle(.plain)
                    .help(item.title(gameState.appLanguage))
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(maxWidth: 620)
        .background { BottomBarIslandChrome(corner: 26) }
        .clipShape(RoundedRectangle(cornerRadius: 26))
    }

    private var startButton: some View {
        // Dok mapa nije 100 %, nije Button — inače .plain + .disabled na macOS i dalje prima klik.
        Group {
            if canStart {
                Button {
                    onSelect(.start)
                } label: {
                    startLabel
                }
                .buttonStyle(.plain)
            } else {
                startLabel
                    .allowsHitTesting(false)
            }
        }
        .help(canStart
              ? SoloSetupBarItem.start.title(gameState.appLanguage)
              : "Pričekaj dok se mapa ne učita (100 %).")
        .accessibilityIdentifier("solo_pokreni")
        .accessibilityAddTraits(canStart ? .isButton : .updatesFrequently)
        .accessibilityValue(canStart ? "spremno" : "\(Int((loadProgress * 100).rounded())) posto")
    }

    private var startLabel: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                Capsule()
                    .fill(canStart ? Color.green : Color.green.opacity(0.4))
                    .frame(width: max(0, geo.size.width * min(1, max(0, loadProgress))))
                Text(canStart
                     ? LocalizedStrings.string(for: "solo_start", language: gameState.appLanguage)
                     : "\(Int((loadProgress * 100).rounded()))%")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white.opacity(canStart ? 1 : 0.85))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: 110, height: max(36, iconSize - 2))
        .padding(.horizontal, 6)
        .opacity(canStart ? 1 : 0.88)
    }

    private func highlight(for item: SoloSetupBarItem) -> Bool {
        switch item {
        case .record: return recordingOn
        case .start: return false
        default: return selection == item
        }
    }

    @ViewBuilder
    private func icon(for item: SoloSetupBarItem) -> some View {
        switch item {
        case .back:
            Image(systemName: "chevron.backward")
                .font(.system(size: iconSize * 0.5, weight: .bold))
                .foregroundStyle(.white.opacity(0.95))
                .frame(width: iconSize, height: iconSize)
        case .maps:
            BarIconView(assetName: "map", systemName: "map.fill", size: iconSize)
        case .resources:
            BarIconView(assetName: "goods", systemName: "shippingbox.fill", size: iconSize)
        case .persona:
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: iconSize * 0.55, weight: .semibold))
                .foregroundStyle(.white.opacity(0.95))
                .frame(width: iconSize, height: iconSize)
        case .record:
            Image(systemName: recordingOn ? "record.circle.fill" : "record.circle")
                .font(.system(size: iconSize * 0.55, weight: .semibold))
                .foregroundStyle(recordingOn ? Color.yellow : .white.opacity(0.95))
                .frame(width: iconSize, height: iconSize)
        case .start:
            EmptyView()
        }
    }
}
