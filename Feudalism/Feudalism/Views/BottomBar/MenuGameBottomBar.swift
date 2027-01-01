//
//  MenuGameBottomBar.swift
//  Feudalism
//
//  Donji bar kao u igri: kategorije građevina + Resursi / Katalozi / Informacije.
//  Koriste ga Solo setup i About.
//

import SwiftUI

enum MenuGameBarItem: Hashable, Identifiable {
    case back
    case build(BottomBarCategory)
    case resources
    case ingredients
    case catalogs
    case info

    var id: String {
        switch self {
        case .back: return "back"
        case .build(let cat): return "build_\(cat.rawValue)"
        case .resources: return "resources"
        case .ingredients: return "ingredients"
        case .catalogs: return "catalogs"
        case .info: return "info"
        }
    }

    /// About: Natrag + ikone kao u igri + Resursi / Ingredients / Katalozi / Info.
    static var allCases: [MenuGameBarItem] {
        [.back] + BottomBarCategory.allCases.map { .build($0) } + [.resources, .ingredients, .catalogs, .info]
    }
}

/// Red ikona u stilu in-game donjeg bara.
struct MenuGameBottomBar: View {
    @EnvironmentObject private var gameState: GameState
    var items: [MenuGameBarItem] = MenuGameBarItem.allCases
    var selection: MenuGameBarItem?
    var iconSize: CGFloat = 40
    var onSelect: (MenuGameBarItem) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                Button {
                    onSelect(item)
                } label: {
                    menuIcon(for: item)
                        .frame(maxWidth: .infinity, minHeight: iconSize)
                        .padding(.vertical, 2)
                        .background(
                            selection == item ? Color.white.opacity(0.18) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 10)
                        )
                }
                .buttonStyle(.plain)
                .help(helpTitle(for: item))
            }
        }
    }

    @ViewBuilder
    private func menuIcon(for item: MenuGameBarItem) -> some View {
        switch item {
        case .back:
            Image(systemName: "chevron.backward")
                .font(.system(size: iconSize * 0.5, weight: .bold))
                .foregroundStyle(.white.opacity(0.95))
                .frame(width: iconSize, height: iconSize)
        case .build(let cat):
            BuildCategoryIcon(category: cat, size: iconSize)
        case .resources:
            BarIconView(assetName: "goods", systemName: "shippingbox.fill", size: iconSize)
        case .ingredients:
            BarIconView(assetName: "ingredients", systemName: "fork.knife", size: iconSize)
        case .catalogs:
            Image(systemName: "books.vertical.fill")
                .font(.system(size: iconSize * 0.55, weight: .semibold))
                .foregroundStyle(.white.opacity(0.95))
                .frame(width: iconSize, height: iconSize)
        case .info:
            Image(systemName: "info.circle.fill")
                .font(.system(size: iconSize * 0.55, weight: .semibold))
                .foregroundStyle(.white.opacity(0.95))
                .frame(width: iconSize, height: iconSize)
        }
    }

    private func helpTitle(for item: MenuGameBarItem) -> String {
        let lang = gameState.appLanguage
        switch item {
        case .back:
            return LocalizedStrings.string(for: "menu_back", language: lang)
        case .build(let cat):
            return LocalizedStrings.string(for: cat.labelKey, language: lang)
        case .resources:
            return LocalizedStrings.string(for: "solo_resources", language: lang)
        case .ingredients:
            return LocalizedStrings.string(for: "about_ingredients", language: lang)
        case .catalogs:
            return LocalizedStrings.string(for: "about_catalogs", language: lang)
        case .info:
            return LocalizedStrings.string(for: "about_info", language: lang)
        }
    }
}

/// ObjectId liste po kategoriji — za About / Solo pregled (isto što igra nudi u baru).
enum BottomBarBrowseCatalog {
    static func objectIds(for category: BottomBarCategory) -> [String] {
        switch category {
        case .castle:
            return [
                HugeWall.objectId, SmallWall.objectId, Castle.objectId, Steps.objectId, Ladder.objectId,
                Gates.objectId, Stable.objectId, Miners.objectId, Engineering.objectId
            ]
        case .farm:
            return [
                AppleOrchard.objectId, Pig.objectId, Hop.objectId, Cow.objectId, Sheep.objectId,
                Farm.objectId, Corn.objectId, Chicken.objectId, Vegetables.objectId,
                Grapes.objectId, Spices.objectId, Flower.objectId
            ]
        case .sword:
            return [
                Sword.objectId, Shield.objectId, Bow.objectId, Spear.objectId, Leather.objectId,
                Training.objectId, Armory.objectId
            ]
        case .mine:
            return [
                Lager.objectId, Wood.objectId, Iron.objectId, Stone.objectId,
                Carriage.objectId, Market.objectId
            ]
        case .house:
            return [
                House.objectId, Pharmacy.objectId, Greenhouse.objectId, Hotel.objectId,
                Church.objectId, Diplomacy.objectId, Academy.objectId
            ]
        case .food:
            return [
                Windmill.objectId, Brewery.objectId, Distillery.objectId, WineCellar.objectId,
                Tavern.objectId, Smocnica.objectId, Bakery.objectId, Canteen.objectId, CandleShop.objectId
            ]
        case .cave:
            return [
                UndergroundEntrance.objectId, UndergroundCorridor.objectId,
                UndergroundLightOpening.objectId, Smocnica.objectId, Lager.objectId
            ]
        case .infra:
            return [
                Road.objectId, StoneSlab.objectId, Bridge.objectId, Tunnel.objectId,
                Canal.objectId, River.objectId, OrnamentalTree.objectId, Tree.objectId,
                Oak.objectId, Fir.objectId, Cypress.objectId, Palm.objectId,
                Reed.objectId, Willow.objectId,
                Monument.objectId, Flag.objectId, Torch.objectId, Candle.objectId,
                Fountain.objectId, Roof.objectId, Well.objectId, Spring.objectId
            ]
        case .tools:
            return []
        }
    }
}
