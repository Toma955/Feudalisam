//
//  CampaignMenuView.swift
//  Feudalism
//
//  Ulaz u Sukob — setup mape, protivnika i resursa.
//

import SwiftUI

struct CampaignMenuView: View {
    @EnvironmentObject private var gameState: GameState
    @Binding var isPresented: Bool

    var body: some View {
        ConflictSetupView(isPresented: $isPresented)
            .environmentObject(gameState)
    }
}
