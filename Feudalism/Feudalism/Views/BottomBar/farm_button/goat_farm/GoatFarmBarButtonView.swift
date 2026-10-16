//
//  GoatFarmBarButtonView.swift
//  Feudalism
//
//  Gumb „Koza” u donjem izborniku – kategorija Farma.
//

import SwiftUI

struct GoatFarmBarButtonView: View {
    @EnvironmentObject private var gameState: GameState
    var action: () -> Void
    var iconOnly: Bool = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                BarIconView(assetName: "goat", systemName: "hare")
                if !iconOnly {
                    Text(LocalizedStrings.string(for: "goat_farm", language: gameState.appLanguage))
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
        }
        .buttonStyle(.plain)
    }
}
