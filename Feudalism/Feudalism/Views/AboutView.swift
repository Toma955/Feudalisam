//
//  AboutView.swift
//  Feudalism
//
//  About: podloge, sve građevine, svi vojnici — svaka stavka u 3D.
//

import SwiftUI

enum AboutGoodsKind: String, CaseIterable, Identifiable {
    /// Skladište (lager): sirovine i međuproizvodi.
    case resources
    /// Smočnica: hrana koja se jede.
    case ingredients
    case weapons

    var id: String { rawValue }

    var title: String {
        switch self {
        case .resources: return "Skladište"
        case .ingredients: return "Smočnica"
        case .weapons: return "Oružje"
        }
    }

    var items: [AboutGoodKind] {
        switch self {
        // StorageKind.warehouse (što imamo u 3D pregledu)
        case .resources: return [
            .plank, .iron, .stone, .corn, .spices, .wine,
            .lucerne, .sunflower, .coffee, .oil
        ]
        // StorageKind.pantry
        case .ingredients: return [
            .appleBasket, .cheese, .meat, .bread, .eggBasket, .chicken,
            .grapes, .banana, .vegetables, .sausages
        ]
        case .weapons: return [.sword, .shield, .spear, .bow, .arrow, .crossbow, .mace, .leather]
        }
    }
}

/// Zajedničko stanje About zaslona i donjeg islanda.
final class AboutBrowser: ObservableObject {
    static let shared = AboutBrowser()

    @Published var page: AboutPage = .elements
    @Published var menuSelection: MenuGameBarItem = .resources
    @Published var catalogKind: AboutCatalogKind = .buildings
    @Published var category: ObjectCategory = .farme
    @Published var goodsKind: AboutGoodsKind = .resources
    @Published var showSoldiers = false

    private static let peopleCategories: Set<ObjectCategory> = [.vojnici, .radnici]

    var selectedBuildCategory: BottomBarCategory? {
        if case .build(let cat) = menuSelection { return cat }
        return nil
    }

    func showElements() {
        page = .elements
    }

    func showHowTo() {
        page = .howTo
    }

    func showCatalogs(_ kind: AboutCatalogKind = .buildings) {
        page = .catalogs
        catalogKind = kind
        menuSelection = .catalogs
    }

    func selectCatalogKind(_ kind: AboutCatalogKind) {
        catalogKind = kind
        page = .catalogs
        menuSelection = .catalogs
    }

    func selectMenuItem(_ item: MenuGameBarItem) {
        guard item != .back else { return }
        menuSelection = item
        switch item {
        case .back:
            break
        case .resources, .ingredients:
            showSoldiers = false
            showElements()
        case .build:
            showSoldiers = false
            showElements()
        case .catalogs:
            showCatalogs()
        case .info:
            showHowTo()
        }
    }

    /// Samo objekti koji služe igri (bez resursa karte i ukrasa/stabala).
    var catalogBuildings: [GameObject] {
        var seen = Set<String>()
        var list: [GameObject] = []
        for cat in ObjectCategory.gameObjectGroups {
            for obj in ObjectCatalog.shared.objects(in: cat) {
                if seen.insert(obj.id).inserted {
                    list.append(obj)
                }
            }
        }
        for type in PlaceableSceneKitTypes.all {
            guard let obj = ObjectCatalog.shared.object(id: type.objectId),
                  obj.category.isGameObject,
                  seen.insert(type.objectId).inserted else { continue }
            list.append(obj)
        }
        return list
    }

    var buildCategories: [ObjectCategory] {
        let buildings = catalogBuildings
        return ObjectCategory.gameObjectGroups.filter { cat in
            buildings.contains { $0.category == cat }
        }
    }
}

struct AboutView: View {
    @EnvironmentObject private var gameState: GameState
    @Binding var isPresented: Bool
    @Binding var showHowTo: Bool
    var infoTick: Int
    @ObservedObject private var browser = AboutBrowser.shared

    private var language: AppLanguage { gameState.appLanguage }

    private var catalogBuildings: [GameObject] { browser.catalogBuildings }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String
        if let build, !build.isEmpty, build != version {
            return "\(version) (\(build))"
        }
        return version
    }

    private var visibleCategories: [ObjectCategory] { browser.buildCategories }

    private var buildingsForMenuCategory: [GameObject] {
        guard let cat = browser.selectedBuildCategory else { return [] }
        return BottomBarBrowseCatalog.objectIds(for: cat).compactMap { ObjectCatalog.shared.object(id: $0) }
    }

    var body: some View {
        Group {
            switch browser.menuSelection {
            case .catalogs:
                ScrollView {
                    AboutCatalogsView(language: language, kind: browser.catalogKind)
                        .padding(.horizontal, 4)
                        .padding(.bottom, 8)
                }
            case .info:
                infoPage
            case .resources, .back:
                goodsKindPage(.resources)
            case .ingredients:
                goodsKindPage(.ingredients)
            case .build:
                objectsPage
            }
        }
        .onChange(of: showHowTo) { open in
            if open { browser.selectMenuItem(.info) }
        }
        .onAppear {
            if showHowTo { browser.selectMenuItem(.info) }
        }
        .onChange(of: infoTick) { tick in
            guard tick > 0 else { return }
            browser.selectMenuItem(.info)
        }
    }

    private func goodsKindPage(_ kind: AboutGoodsKind) -> some View {
        ScrollView {
            goodsSection(kind)
                .padding(.bottom, 8)
        }
    }

    private var objectsPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let cat = browser.selectedBuildCategory {
                    Text(LocalizedStrings.string(for: cat.labelKey, language: language))
                        .font(.custom("Georgia", size: 20))
                        .foregroundStyle(.white.opacity(0.95))
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 14)], spacing: 14) {
                    ForEach(Array(buildingsForMenuCategory.enumerated()), id: \.element.id) { index, object in
                        buildingCard(object, slot: index)
                    }
                }
            }
            .padding(.bottom, 8)
        }
    }

    private var infoPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                informationBlock
                VStack(alignment: .leading, spacing: 8) {
                    Text(LocalizedStrings.string(for: "about_how_to", language: language))
                        .font(.custom("Georgia", size: 20))
                        .foregroundStyle(.white.opacity(0.95))
                    Text(LocalizedStrings.string(for: "about_how_to_body", language: language))
                        .font(.system(size: 16))
                        .foregroundStyle(.white.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
            }
            .padding(.bottom, 8)
        }
    }

    private func goodsSection(_ kind: AboutGoodsKind) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(kind.title)
                .font(.custom("Georgia", size: 22))
                .foregroundStyle(.white.opacity(0.98))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 14)], spacing: 14) {
                ForEach(Array(kind.items.enumerated()), id: \.element.id) { index, item in
                    goodCard(item, slot: index)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.yellow.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.yellow.opacity(0.45), lineWidth: 1)
        )
    }

    private var informationBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(LocalizedStrings.string(for: "about_info", language: language))
                .font(.custom("Georgia", size: 20))
                .foregroundStyle(.white.opacity(0.95))
            Text("\(LocalizedStrings.string(for: "about_version", language: language)) \(appVersion)")
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.65))
            Text(LocalizedStrings.string(for: "about_body", language: language))
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    private func goodCard(_ kind: AboutGoodKind, slot: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            GoodPreviewView(kind: kind, slot: slot)
                .frame(height: 150)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            Text(kind.title)
                .font(.custom("Georgia", size: 16))
                .foregroundStyle(.white.opacity(0.95))
        }
        .padding(10)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    private func buildingCard(_ object: GameObject, slot: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ObjectPreviewView(objectId: object.id, slot: slot)
                .frame(height: 150)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            Text(object.name)
                .font(.custom("Georgia", size: 16))
                .foregroundStyle(.white.opacity(0.95))
                .lineLimit(2)
            Text("\(object.size.width)×\(object.size.height) · \(padNeed(object.id))")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    private func padNeed(_ objectId: String) -> String {
        if BuildRules.isLivestock(objectId) {
            return "Trava/plodna → tor 5×5; tlo/pijesak → štala 5×4"
        }
        switch BuildRules.requiredPad(for: objectId) {
        case .iron:
            return LocalizedStrings.string(for: "about_need_iron", language: language)
        case .stone:
            return LocalizedStrings.string(for: "about_need_stone", language: language)
        case .fertile:
            return LocalizedStrings.string(for: "about_need_farm", language: language)
        case .flat:
            return LocalizedStrings.string(for: "about_need_flat", language: language)
        case .none:
            return LocalizedStrings.string(for: "about_need_none", language: language)
        }
    }
}
