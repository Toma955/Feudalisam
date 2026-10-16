//
//  GameModeCatalogView.swift
//  Feudalism
//
//  Katalog Načini igre — lista s zastavom.
//

import SwiftUI

struct GameModeCatalogView: View {
    private let entries = GameModeCatalog.allEntries()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(entries) { entry in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "flag.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.yellow.opacity(0.95))
                        .frame(width: 28, height: 28)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text("\(entry.order).")
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.45))
                            Text(entry.title)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.95))
                        }
                        Text(entry.detail)
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.75))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            Text("\(entries.count) načina · brojčano za AI (code 0…4)")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.45))
        }
    }
}
