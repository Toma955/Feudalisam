//
//  AboutCatalogs.swift
//  Feudalism
//
//  About → Katalozi: građevine, cijene robe, lanac, ograničenja, omjeri…
//  Podaci se slažu iz postojećih kataloga (WorkCycle, PriceList, ObjectBehavior…).
//

import SwiftUI

enum AboutPage: String, CaseIterable, Identifiable {
    case elements
    case howTo
    case catalogs

    var id: String { rawValue }
}

enum AboutCatalogKind: String, CaseIterable, Identifiable {
    case buildings
    case price
    case army
    case happiness
    case terrain
    case chain
    case limits
    case ratios
    case traits
    case modes

    var id: String { rawValue }

    func title(_ language: AppLanguage) -> String {
        LocalizedStrings.string(for: "about_catalog_\(rawValue)", language: language)
    }

    var icon: String {
        switch self {
        case .buildings: return "building.2.fill"
        case .price: return "tag.fill"
        case .army: return "shield.lefthalf.filled"
        case .happiness: return "face.smiling"
        case .terrain: return "globe.europe.africa.fill"
        case .chain: return "arrow.triangle.branch"
        case .limits: return "hand.raised.fill"
        case .ratios: return "percent"
        case .traits: return "list.bullet.rectangle"
        case .modes: return "flag.fill"
        }
    }

    /// Podikone: Građevine · Cijene · Vojska · Sreća · Teren · Lanci · Ograničenja · Omjeri · Načini igre.
    static var barKinds: [AboutCatalogKind] { [.buildings, .price, .army, .happiness, .terrain, .chain, .limits, .ratios, .modes] }
}

struct AboutCatalogRow: Identifiable {
    let id: String
    let title: String
    let detail: String
    let footnote: String?
}

enum AboutCatalogData {
    /// Fiksne cijene robe (bez novca).
    static func priceRows() -> [AboutCatalogRow] {
        PriceList.tradeGoods
            .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
            .map { good in
                AboutCatalogRow(
                    id: "price:good:\(good.rawValue)",
                    title: good.displayName.capitalized,
                    detail: "\(good.unitPrice) zlata / kom",
                    footnote: "\(good.unitPrice)"
                )
            }
    }

    /// Lanac proizvodnje: ulazi → građevina → izlazi.
    static func chainRows() -> [AboutCatalogRow] {
        var rows: [AboutCatalogRow] = []
        for object in workplaceObjects() {
            guard let cycle = WorkCycleCatalog.cycle(for: object.id) else { continue }
            let ins = cycle.inputs.isEmpty
                ? "—"
                : cycle.inputs.sorted { $0.key.rawValue < $1.key.rawValue }
                    .map { "\($0.value)× \($0.key.displayName)" }
                    .joined(separator: " + ")
            let outs = cycle.outputs.isEmpty
                ? "—"
                : cycle.outputs.sorted { $0.key.rawValue < $1.key.rawValue }
                    .map { "\($0.value)× \($0.key.displayName)" }
                    .joined(separator: " + ")
            rows.append(AboutCatalogRow(
                id: "chain:\(object.id)",
                title: object.name,
                detail: "\(ins)  →  \(object.name)  →  \(outs)",
                footnote: "\(cycle.durationTicks) s"
            ))
        }
        // Sažetak lanaca po robi (tko proizvodi što).
        for good in Good.allCases {
            let producers = workplaceObjects().compactMap { obj -> String? in
                guard let cycle = WorkCycleCatalog.cycle(for: obj.id),
                      cycle.outputs[good] != nil else { return nil }
                return obj.name
            }
            guard !producers.isEmpty else { continue }
            rows.append(AboutCatalogRow(
                id: "chain:good:\(good.rawValue)",
                title: good.displayName,
                detail: "Proizvode: \(producers.joined(separator: ", "))",
                footnote: "Roba"
            ))
        }
        return rows
    }

    /// Veličina, podloga, zdravlje, zapaljivost…
    static func traitRows() -> [AboutCatalogRow] {
        var rows: [AboutCatalogRow] = []
        for object in allBuildings() {
            let behavior = ObjectBehaviorRegistry.behavior(for: object.id)
            let pad = padLabel(BuildRules.requiredPad(for: object.id))
            let hp = behavior.healthLevels * behavior.hpPerLevel
            var bits = [
                "\(object.size.width)×\(object.size.height)",
                pad,
                "HP \(hp) (\(behavior.healthLevels)×\(behavior.hpPerLevel))"
            ]
            if behavior.isFlammable {
                bits.append("zapaljivo (−\(behavior.fireDamagePerTick)/s)")
            }
            if WorkCycleCatalog.isWorkplace(object.id) {
                bits.append("radno mjesto")
            }
            rows.append(AboutCatalogRow(
                id: "trait:\(object.id)",
                title: object.name,
                detail: bits.joined(separator: " · "),
                footnote: object.category.rawValue
            ))
        }
        for type in SoldierType.allCases {
            rows.append(AboutCatalogRow(
                id: "trait:soldier:\(type.id)",
                title: type.displayName,
                detail: "\(type.speedText) · zdravlje \(type.health)",
                footnote: "Vojnik"
            ))
        }
        return rows
    }

    /// Gornje granice: vojnici, novac…
    static func limitRows() -> [AboutCatalogRow] {
        [
            AboutCatalogRow(
                id: "limit:soldiers",
                title: "Vojnici",
                detail: "Najviše \(GameLimits.maxSoldiers) vojnika",
                footnote: "Ograničenje"
            ),
            AboutCatalogRow(
                id: "limit:gold",
                title: "Novac",
                detail: "Najviše \(GameLimits.maxGold) zlata",
                footnote: "Ograničenje"
            )
        ]
    }

    /// Omjeri pravila (hrana/stanovnici, podloga…).
    static func ratioRows() -> [AboutCatalogRow] {
        let padPercent = Int(BuildRules.minPadCoverage * 100)
        let people = FoodRules.peoplePerMealPortion
        let portion = FoodRules.portionPerPerson
        let exampleBig = FoodRules.mealPortions(forPopulation: 100)
        return [
            AboutCatalogRow(
                id: "ratio:food_population",
                title: "Hrana po stanovnicima",
                detail: "Svakih \(people) stanovnika zatraži \(portion) mjeru hrane po obroku (zaokruženo nagore). Npr. \(people) ljudi → \(portion) mjera, 100 ljudi → \(exampleBig) mjera. Obrok svakih \(FoodRules.ticksPerMeal) s.",
                footnote: "\(people) : \(portion)"
            ),
            AboutCatalogRow(
                id: "ratio:pad",
                title: "Podloga za gradnju",
                detail: "Najmanje \(padPercent) % tlocrta mora biti na traženoj podlozi (plodno, ruda, ravno…)",
                footnote: "\(padPercent) %"
            ),
            AboutCatalogRow(
                id: "ratio:farm",
                title: "Farma",
                detail: "Farma treba barem \(padPercent) % tlocrta na plodnom tlu",
                footnote: "\(padPercent) %"
            ),
            AboutCatalogRow(
                id: "ratio:mine",
                title: "Rudnik / kamenolom",
                detail: "Rudnik željeza ili kamenolom treba barem \(padPercent) % tlocrta na odgovarajućoj rudi",
                footnote: "\(padPercent) %"
            )
        ]
    }

    static func modeRows(language: AppLanguage) -> [AboutCatalogRow] {
        GameModeCatalog.allEntries().map { entry in
            AboutCatalogRow(
                id: "mode:\(entry.id)",
                title: entry.title,
                detail: entry.detail,
                footnote: "\(entry.order)"
            )
        }
    }

    // MARK: - Helpers

    private static func allBuildings() -> [GameObject] {
        AboutBrowser.shared.catalogBuildings.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func workplaceObjects() -> [GameObject] {
        allBuildings().filter { WorkCycleCatalog.isWorkplace($0.id) }
    }

    private static func padLabel(_ pad: BuildRules.PadKind) -> String {
        switch pad {
        case .iron: return "željezna ruda"
        case .stone: return "kamena ruda"
        case .fertile: return "plodno tlo"
        case .flat: return "ravno tlo"
        case .none: return "bilo koje tlo"
        }
    }
}

struct AboutCatalogsView: View {
    let language: AppLanguage
    var kind: AboutCatalogKind = .buildings

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(LocalizedStrings.string(for: "about_catalogs", language: language))
                .font(.custom("Georgia", size: 26))
                .foregroundStyle(.white.opacity(0.98))
            catalogSection(kind)
        }
    }

    private func catalogSection(_ kind: AboutCatalogKind) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: kind.icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                Text(kind.title(language))
                    .font(.custom("Georgia", size: 22))
                    .foregroundStyle(.white.opacity(0.98))
            }
            Text(LocalizedStrings.string(for: "about_catalog_\(kind.rawValue)_intro", language: language))
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)
            if kind == .buildings {
                BuildingCatalogTableView()
            } else if kind == .price {
                GoodsPriceTableView()
            } else if kind == .army {
                ArmyCatalogTableView()
            } else if kind == .happiness {
                HappinessCatalogView()
            } else if kind == .terrain {
                TerrainCatalogTableView()
            } else if kind == .modes {
                GameModeCatalogView()
            } else {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(rows(for: kind)) { row in
                        catalogCard(row)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
        .id("catalog-\(kind.id)")
    }

    private func rows(for kind: AboutCatalogKind) -> [AboutCatalogRow] {
        switch kind {
        case .buildings: return []
        case .price: return AboutCatalogData.priceRows()
        case .army: return []
        case .happiness: return []
        case .terrain: return []
        case .chain: return AboutCatalogData.chainRows()
        case .limits: return AboutCatalogData.limitRows()
        case .ratios: return AboutCatalogData.ratioRows()
        case .traits: return AboutCatalogData.traitRows()
        case .modes: return []
        }
    }

    private func catalogCard(_ row: AboutCatalogRow) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(row.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.95))
                Spacer(minLength: 8)
                if let footnote = row.footnote, !footnote.isEmpty {
                    Text(footnote)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
            Text(row.detail)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
