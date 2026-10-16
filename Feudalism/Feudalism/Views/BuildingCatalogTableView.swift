//
//  BuildingCatalogTableView.swift
//  Feudalism
//
//  Vizualna tablica: Objekti / Resursi / Ukrasi.
//  Redovi = nazivi (po grupama), stupci = kategorije uključujući lanac.
//

import SwiftUI

struct BuildingCatalogTableView: View {
    @State private var scope: BuildingCatalogScope = .objects

    private var entries: [BuildingCatalogEntry] {
        BuildingCatalog.allEntries(scope: scope)
    }

    private var grouped: [(group: ObjectCategory, rows: [BuildingCatalogEntry])] {
        var order: [ObjectCategory] = []
        var map: [ObjectCategory: [BuildingCatalogEntry]] = [:]
        for entry in entries {
            if map[entry.group] == nil {
                order.append(entry.group)
                map[entry.group] = []
            }
            map[entry.group, default: []].append(entry)
        }
        return order.compactMap { g in
            guard let rows = map[g], !rows.isEmpty else { return nil }
            return (g, rows)
        }
    }

    private let columns = BuildingCatalog.tableColumns

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            scopePicker
            legend
            ScrollView([.horizontal, .vertical], showsIndicators: true) {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Section {
                        ForEach(grouped, id: \.group) { block in
                            groupHeader(block.group, count: block.rows.count)
                            ForEach(Array(block.rows.enumerated()), id: \.element.id) { index, entry in
                                row(entry, striped: index % 2 == 1)
                            }
                        }
                    } header: {
                        headerRow
                    }
                }
            }
            .frame(maxHeight: 520)
            .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
            )
            Text(footerText)
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.45))
        }
    }

    private var footerText: String {
        switch scope {
        case .objects:
            return "\(entries.count) objekata · grupe Farme/Hrana/… · brojčano za AI"
        case .resources:
            return "\(entries.count) resursa karte · zasebno od objekata"
        case .decor:
            return "\(entries.count) stabala i ukrasa · zasebno od objekata"
        }
    }

    private var scopePicker: some View {
        HStack(spacing: 6) {
            ForEach(BuildingCatalogScope.allCases) { item in
                Button {
                    scope = item
                } label: {
                    Text(item.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(scope == item ? .black : .white.opacity(0.9))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            scope == item ? Color.yellow : Color.white.opacity(0.1),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }

    private var legend: some View {
        HStack(spacing: 14) {
            legendChip("Proizvodnja", Color.green.opacity(0.85))
            legendChip("Upravljanje", Color.yellow.opacity(0.85))
            legendChip("Utjecaj", Color.cyan.opacity(0.85))
            Spacer(minLength: 0)
        }
    }

    private func legendChip(_ title: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
        }
    }

    private func groupHeader(_ group: ObjectCategory, count: Int) -> some View {
        HStack(spacing: 8) {
            Circle().fill(group.accentColor).frame(width: 8, height: 8)
            Text(group.rawValue)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white.opacity(0.92))
            Text("\(count)")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.white.opacity(0.45))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.09))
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

    private var leadingCols: Set<String> { ["name", "group", "kind", "price", "cycle", "chain", "effect"] }

    private func row(_ entry: BuildingCatalogEntry, striped: Bool) -> some View {
        HStack(spacing: 0) {
            cell(entry.name, width: colWidth("name"), align: .leading, bold: true)
            cell(entry.groupLabel, width: colWidth("group"), align: .leading)
            cell(entry.kindLabel, width: colWidth("kind"), align: .leading)
            cell(entry.footprintText, width: colWidth("footprint"))
            cell(entry.buildPrice.description, width: colWidth("price"), align: .leading)
            cell("\(entry.maxHealth)", width: colWidth("health"))
            cell(entry.flammableText, width: colWidth("flammable"))
            cell("\(entry.workers)", width: colWidth("workers"))
            cell(entry.capacityText, width: colWidth("capacity"))
            cell(entry.cycleText, width: colWidth("cycle"), align: .leading)
            cell(entry.chainText, width: colWidth("chain"), align: .leading)
            purposeCell(entry.purpose)
            cell(entry.effect.summary, width: colWidth("effect"), align: .leading)
        }
        .padding(.vertical, 7)
        .background(striped ? Color.white.opacity(0.05) : Color.clear)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
        }
    }

    private func purposeCell(_ purpose: BuildingPurpose) -> some View {
        Text(purpose.label)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(purposeColor(purpose))
            .frame(width: colWidth("purpose"), alignment: .center)
            .padding(.horizontal, 6)
    }

    private func purposeColor(_ purpose: BuildingPurpose) -> Color {
        switch purpose {
        case .production: return .green.opacity(0.95)
        case .management: return .yellow.opacity(0.95)
        case .influence: return .cyan.opacity(0.95)
        }
    }

    private func cell(
        _ text: String,
        width: CGFloat,
        align: Alignment = .center,
        bold: Bool = false
    ) -> some View {
        Text(text)
            .font(.system(size: 11, weight: bold ? .semibold : .regular))
            .foregroundStyle(.white.opacity(bold ? 0.95 : 0.78))
            .lineLimit(2)
            .minimumScaleFactor(0.75)
            .multilineTextAlignment(align == .leading ? .leading : .center)
            .frame(width: width, alignment: align)
            .padding(.horizontal, 6)
    }

    private func colWidth(_ id: String) -> CGFloat {
        columns.first { $0.id == id }?.width ?? 80
    }
}
