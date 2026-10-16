//
//  ArmyCatalogTableView.swift
//  Feudalism
//
//  Katalog Vojska: tablica svih vojnika (brzina, HP, napad, jaše…).
//

import SwiftUI

struct ArmyCatalogTableView: View {
    private let entries = ArmyCatalog.allEntries()
    private let columns = ArmyCatalog.tableColumns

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
            Text("\(entries.count) vojnika · brzina ×\(String(format: "%.2f", PeopleRuntime.speedCellsPerSecond)) ćel/s · brojčano za AI")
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

    private var leadingCols: Set<String> { ["name", "speed", "weapon", "gear"] }

    private func row(_ entry: ArmyCatalogEntry, striped: Bool) -> some View {
        HStack(spacing: 0) {
            cell(entry.name, width: w("name"), align: .leading, bold: true)
            cell("\(entry.speedNumberText) · \(entry.speedLabel)", width: w("speed"), align: .leading)
            cell("\(entry.health)", width: w("health"))
            cell("\(entry.attackPower)", width: w("attack"))
            yesNo(entry.mounted, width: w("mounted"))
            yesNo(entry.hasShield, width: w("shield"))
            yesNo(entry.hasArmor, width: w("armor"))
            cell(entry.mainWeapon.capitalized, width: w("weapon"), align: .leading)
            cell("\(entry.goldCost)", width: w("cost"))
            cell(entry.equipmentText, width: w("gear"), align: .leading)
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

    private func w(_ id: String) -> CGFloat {
        columns.first { $0.id == id }?.width ?? 80
    }
}
