//
//  ConflictSetupBar.swift
//  Feudalism
//
//  Donji bar Sukoba: Natrag · Mape · Startovi · Resursi · Snimi · Pokreni.
//

import SwiftUI

enum ConflictSetupBarItem: String, CaseIterable, Identifiable {
    case back
    case maps
    case seats
    case resources
    case record
    case start

    var id: String { rawValue }

    func title(_ language: AppLanguage) -> String {
        switch self {
        case .back: return LocalizedStrings.string(for: "menu_back", language: language)
        case .maps: return LocalizedStrings.string(for: "solo_maps", language: language)
        case .seats: return LocalizedStrings.string(for: "conflict_opponent", language: language)
        case .resources: return LocalizedStrings.string(for: "solo_resources", language: language)
        case .record: return LocalizedStrings.string(for: "solo_record", language: language)
        case .start: return LocalizedStrings.string(for: "solo_start", language: language)
        }
    }

    var systemImage: String {
        switch self {
        case .back: return "chevron.backward"
        case .maps: return "map.fill"
        case .seats: return "mappin.and.ellipse"
        case .resources: return "shippingbox.fill"
        case .record: return "record.circle"
        case .start: return "play.fill"
        }
    }
}

struct ConflictSetupBottomBar: View {
    @EnvironmentObject private var gameState: GameState
    var selection: ConflictSetupBarItem
    var recordingOn: Bool
    var canStart: Bool
    var loadProgress: Double
    var iconSize: CGFloat = 40
    var onSelect: (ConflictSetupBarItem) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(ConflictSetupBarItem.allCases) { item in
                if item == .start {
                    startButton
                } else {
                    Button {
                        onSelect(item)
                    } label: {
                        Image(systemName: recordImage(for: item))
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(recordForeground(for: item))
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
        Button {
            onSelect(.start)
        } label: {
            ZStack {
                Circle()
                    .strokeBorder(Color.white.opacity(canStart ? 0.35 : 0.12), lineWidth: 3)
                    .frame(width: iconSize + 8, height: iconSize + 8)
                if loadProgress > 0, loadProgress < 1 {
                    Circle()
                        .trim(from: 0, to: loadProgress)
                        .stroke(Color.yellow.opacity(0.9), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: iconSize + 8, height: iconSize + 8)
                }
                Image(systemName: "play.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(canStart ? Color.black : Color.white.opacity(0.35))
                    .frame(width: iconSize, height: iconSize)
                    .background(
                        Circle().fill(canStart ? Color.yellow.opacity(0.95) : Color.white.opacity(0.08))
                    )
            }
            .frame(maxWidth: .infinity, minHeight: iconSize + 10)
        }
        .buttonStyle(.plain)
        .disabled(!canStart)
        .help(canStart
              ? ConflictSetupBarItem.start.title(gameState.appLanguage)
              : LocalizedStrings.string(for: "conflict_start_hint", language: gameState.appLanguage))
    }

    private func highlight(for item: ConflictSetupBarItem) -> Bool {
        if item == .record { return recordingOn }
        return selection == item
    }

    private func recordImage(for item: ConflictSetupBarItem) -> String {
        if item == .record {
            return recordingOn ? "record.circle.fill" : "record.circle"
        }
        return item.systemImage
    }

    private func recordForeground(for item: ConflictSetupBarItem) -> Color {
        if item == .record {
            return recordingOn ? Color.yellow : .white.opacity(0.75)
        }
        return selection == item ? .white : .white.opacity(0.75)
    }
}
