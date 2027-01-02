//
//  QuickMatchSetupView.swift
//  Feudalism
//
//  Prije Brze igre / Brze partije: izbor AI lorda, Snimi, Pokreni / Natrag.
//

import SwiftUI

struct QuickMatchSetupView: View {
    @EnvironmentObject private var gameState: GameState
    @ObservedObject private var lords = AILordProfileStore.shared
    var onBack: () -> Void
    var onStarted: () -> Void

    @State private var selectedLordId: String?

    private var language: AppLanguage { gameState.appLanguage }

    private var chosenProfile: AILordProfile? {
        if let selectedLordId, let profile = lords.realmLordProfiles.first(where: { $0.id == selectedLordId }) {
            return profile
        }
        return lords.realmLordProfiles.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            Text(L("quick_match_setup_hint"))
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.65))
                .fixedSize(horizontal: false, vertical: true)
            recordingBlock
            Text(L("quick_match_pick_lord"))
                .font(.custom("Georgia", size: 16))
                .foregroundStyle(.white.opacity(0.95))
            lordGrid
            Spacer(minLength: 0)
            actionRow
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            if selectedLordId == nil {
                selectedLordId = lords.realmLordProfiles.first?.id
            }
        }
    }

    private var header: some View {
        HStack {
            Button(action: onBack) {
                Label(L("menu_back"), systemImage: "chevron.backward")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white.opacity(0.95))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("quick_match_setup_back")
            Spacer(minLength: 0)
            Text(L("quick_match_setup_title"))
                .font(.custom("Georgia", size: 22))
                .fontWeight(.bold)
                .foregroundStyle(.white.opacity(0.98))
            Spacer(minLength: 0)
            Color.clear.frame(width: 80, height: 24)
        }
    }

    private var recordingBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                gameState.recordThisMatch.toggle()
            } label: {
                Label(
                    gameState.recordThisMatch ? L("conflict_record_on") : L("conflict_record"),
                    systemImage: gameState.recordThisMatch ? "record.circle.fill" : "record.circle"
                )
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(gameState.recordThisMatch ? .black : .white.opacity(0.92))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    gameState.recordThisMatch ? Color.yellow.opacity(0.95) : Color.white.opacity(0.12),
                    in: Capsule()
                )
            }
            .buttonStyle(.plain)
            .help(L("solo_record"))
            .accessibilityIdentifier("quick_match_setup_record")

            if gameState.recordThisMatch {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("quick_match_save_folder"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.8))
                    Text(MatchHistoryStore.playerFacingSaveFolderPath)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.yellow.opacity(0.95))
                        .textSelection(.enabled)
                    Text(L("quick_match_save_files"))
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.6))
                }
            } else {
                Text(L("quick_match_not_saved"))
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var lordGrid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 10)], spacing: 10) {
                ForEach(lords.realmLordProfiles) { profile in
                    lordCard(profile)
                }
            }
            .padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func lordCard(_ profile: AILordProfile) -> some View {
        let selected = chosenProfile?.id == profile.id
        let color = Color(hex: profile.displayColorHex) ?? .gray
        return Button {
            selectedLordId = profile.id
        } label: {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    Circle()
                        .fill(color.opacity(0.25))
                    Circle()
                        .strokeBorder(color.opacity(0.85), lineWidth: 2)
                    Image(systemName: profile.displayIconName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(color)
                }
                .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 4) {
                    Text(profile.localizedName(language: language))
                        .font(.custom("Georgia", size: 17))
                        .foregroundStyle(.white.opacity(0.95))
                        .lineLimit(1)
                    Text(profile.localizedDescription(language: language))
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(2)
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
        .accessibilityIdentifier("quick_match_lord_\(profile.id)")
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            Button(action: onBack) {
                Text(L("menu_back"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.95))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
            Button(action: startMatch) {
                Text(L("solo_start"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                    .background(Color.yellow.opacity(0.95), in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(chosenProfile == nil && lords.realmLordProfiles.isEmpty)
            .accessibilityIdentifier("quick_match_setup_start")
        }
    }

    private func startMatch() {
        QuickMatchStartLog.beginClick()
        let handlerStarted = QuickMatchStartLog.now()
        let playerName = gameState.playerProfileName.trimmingCharacters(in: .whitespacesAndNewlines)
        AudioManager.shared.stopIntroSoundtrack()
        gameState.startQuickConflict(
            humanName: playerName,
            aiProfile: chosenProfile,
            language: gameState.appLanguage
        )
        onStarted()
        QuickMatchStartLog.log(
            "click handler returned, isLevelReady=\(gameState.isLevelReady), seats=\(gameState.realmSeats.seats.count), people=\(gameState.people.people.count)",
            stepStartedAt: handlerStarted
        )
    }

    private func L(_ key: String) -> String {
        LocalizedStrings.string(for: key, language: language)
    }
}
