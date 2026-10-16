//
//  GoodsPriceTableView.swift
//  Feudalism
//
//  Katalog Cijene: naziv robe + fiksna cijena. Novac nije roba.
//

import SwiftUI

struct GoodsPriceTableView: View {
    private var goods: [Good] {
        PriceList.tradeGoods.sorted {
            $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                Text("Roba")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Cijena")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(width: 110, alignment: .trailing)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.14))

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(goods.enumerated()), id: \.element.rawValue) { index, good in
                        HStack(spacing: 0) {
                            Text(good.displayName.capitalized)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.95))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text("\(good.unitPrice) zlata")
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundStyle(.yellow.opacity(0.95))
                                .frame(width: 110, alignment: .trailing)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(index % 2 == 1 ? Color.white.opacity(0.05) : Color.clear)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
                        }
                    }
                }
            }
            .frame(maxHeight: 480)

            Text("\(goods.count) robe · fiksne cijene · zlato nije roba · isto brojčano za AI")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.45))
        }
        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
        )
    }
}
