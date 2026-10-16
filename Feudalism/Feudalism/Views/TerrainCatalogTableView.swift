//
//  TerrainCatalogTableView.swift
//  Feudalism
//
//  Katalog Teren: tablica površina, vode, dubine, prohodnosti i lanaca.
//

import SwiftUI

struct TerrainCatalogTableView: View {
    private let entries = TerrainCatalog.allEntries()
    private let columns = TerrainCatalog.tableColumns

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView([.horizontal, .vertical], showsIndicators: true) {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Section {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            row(entry, striped: index % 2 == 1)
                        }
                    } header: {
                        headerRow
                    }
                }
            }
            .frame(maxHeight: 480)
            .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
            )
            Text("\(entries.count) redova · cesta ×\(String(format: "%.2f", TerrainRules.roadSpeedFactor)) · podloga ≥\(Int(TerrainRules.minPadCoverage * 100)) % · brojčano za AI")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.45))
        }
    }

    private var headerRow: some View {
        HStack(spacing: 0) {
            ForEach(columns, id: \.id) { col in
                Text(col.title)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(width: col.width, alignment: leadingCols.contains(col.id) ? .leading : .center)
                    .padding(.horizontal, 6)
            }
        }
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.14))
    }

    private var leadingCols: Set<String> { ["name", "chain", "note", "speed", "depth"] }

    private func row(_ entry: TerrainCatalogEntry, striped: Bool) -> some View {
        HStack(spacing: 0) {
            cell(entry.name, width: w("name"), align: .leading, bold: true)
            cell(entry.group, width: w("group"))
            cell(entry.waterKind.displayName, width: w("water"))
            cell(entry.depthText, width: w("depth"), align: .leading)
            yesNo(entry.passable, width: w("pass"))
            cell("\(entry.speedNumberText) · \(entry.speedLabel)", width: w("speed"), align: .leading)
            cell(entry.buildChain, width: w("chain"), align: .leading)
            cell(entry.note, width: w("note"), align: .leading)
        }
        .padding(.vertical, 7)
        .background(striped ? Color.white.opacity(0.05) : Color.clear)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
        }
    }

    private func yesNo(_ on: Bool, width: CGFloat) -> some View {
        Text(on ? "da" : "ne")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(on ? Color.green.opacity(0.95) : Color.white.opacity(0.45))
            .frame(width: width, alignment: .center)
            .padding(.horizontal, 6)
    }

    private func cell(_ text: String, width: CGFloat, align: Alignment = .center, bold: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 11, weight: bold ? .semibold : .regular))
            .foregroundStyle(.white.opacity(bold ? 0.95 : 0.8))
            .lineLimit(2)
            .frame(width: width, alignment: align)
            .padding(.horizontal, 6)
    }

    private func w(_ id: String) -> CGFloat {
        columns.first(where: { $0.id == id })?.width ?? 80
    }
}
