//
//  HappinessCatalogView.swift
//  Feudalism
//
//  Katalog Sreća: dolazak/odlazak i utjecaji po ciklusu.
//

import SwiftUI

struct HappinessCatalogView: View {
    private let entries = HappinessCatalog.allEntries()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(entries) { entry in
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(entry.title)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.95))
                            Spacer(minLength: 8)
                            Text(entry.valueText)
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                .foregroundStyle(.yellow.opacity(0.9))
                        }
                        Text(entry.detail)
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.75))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            Text("Isti brojevi u pravilniku AI lordova")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.45))
        }
    }
}
