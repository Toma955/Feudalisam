//
//  BuildingCatalog.swift
//  Feudalism
//
//  Katalog građevina = zakon.
//  Korisnik: tablica (red = naziv, stupci = kategorije).
//  AI lord: brojčani red (`BuildingCatalogNumbers`) u pravilniku.
//

import CoreGraphics
import Foundation

/// Učinak građevine: što daje kad postoji / radi.
enum BuildingEffectKind: String, Codable, Equatable {
    case production
    case capability
    case storage
    case housing
    case presence
}

/// Tri svrhe u tablici: proizvodnja · upravljanje · utjecaj.
enum BuildingPurpose: String, Codable, Equatable, CaseIterable {
    case production
    case management
    case influence

    /// Kod za AI (0 / 1 / 2).
    var code: Int {
        switch self {
        case .production: return 0
        case .management: return 1
        case .influence: return 2
        }
    }

    var label: String {
        switch self {
        case .production: return "Proizvodnja"
        case .management: return "Upravljanje"
        case .influence: return "Utjecaj"
        }
    }

    static func from(effect: BuildingEffectKind) -> BuildingPurpose {
        switch effect {
        case .production: return .production
        case .capability, .storage: return .management
        case .housing, .presence: return .influence
        }
    }
}

struct BuildingEffect: Equatable {
    let kind: BuildingEffectKind
    let summary: String
}

/// Opseg kataloga: objekti igre · resursi · ukrasi.
enum BuildingCatalogScope: String, CaseIterable, Identifiable {
    case objects
    case resources
    case decor

    var id: String { rawValue }

    var title: String {
        switch self {
        case .objects: return "Objekti"
        case .resources: return "Resursi"
        case .decor: return "Ukrasi"
        }
    }

    func matches(_ category: ObjectCategory) -> Bool {
        switch self {
        case .objects: return category.isGameObject
        case .resources: return category.isMapResource
        case .decor: return category.isDecor
        }
    }
}

/// Jedan red tablice / kataloga.
struct BuildingCatalogEntry: Identifiable, Equatable {
    let id: String
    let name: String
    let kindLabel: String
    /// Grupa (Farme, Hrana, Industrija…).
    let group: ObjectCategory
    let category: String
    let footprintWidth: Int
    let footprintHeight: Int
    let buildPrice: Price
    let workers: Int
    let cycle: WorkCycle?
    let capacity: Int?
    let storageKind: StorageKind?
    let conditions: [String]
    let effect: BuildingEffect
    let maxHealth: Int
    let isFlammable: Bool
    let fireDamagePerTick: Int

    var footprintText: String { "\(footprintWidth)×\(footprintHeight)" }

    var groupLabel: String { group.rawValue }

    var purpose: BuildingPurpose { BuildingPurpose.from(effect: effect.kind) }

    var cycleText: String {
        guard let cycle else { return "—" }
        let outs = cycle.outputs.isEmpty
            ? "—"
            : cycle.outputs.sorted { $0.key.rawValue < $1.key.rawValue }
                .map { "\($0.value) \($0.key.displayName)" }
                .joined(separator: "+")
        return "\(cycle.durationTicks)s → \(outs)"
    }

    /// Lanac: ulaz → građevina → izlaz.
    var chainText: String {
        guard let cycle else {
            if storageKind != nil { return "zaliha" }
            return "—"
        }
        let ins = cycle.inputs.isEmpty
            ? "—"
            : cycle.inputs.sorted { $0.key.rawValue < $1.key.rawValue }
                .map { "\($0.value)×\($0.key.displayName)" }
                .joined(separator: "+")
        let outs = cycle.outputs.isEmpty
            ? "—"
            : cycle.outputs.sorted { $0.key.rawValue < $1.key.rawValue }
                .map { "\($0.value)×\($0.key.displayName)" }
                .joined(separator: "+")
        return "\(ins) → \(outs)"
    }

    var capacityText: String {
        guard let capacity else { return "—" }
        return "\(capacity)"
    }

    var flammableText: String {
        isFlammable ? "da (−\(fireDamagePerTick)/s)" : "ne"
    }

    /// Brojčani red za AI lorda (isti zakon kao tablica).
    var numbers: BuildingCatalogNumbers {
        BuildingCatalogNumbers(
            objectId: id,
            name: name,
            kind: kindLabel,
            group: group.key,
            category: category,
            width: footprintWidth,
            height: footprintHeight,
            costStone: buildPrice.items[.stone] ?? 0,
            costWood: buildPrice.items[.wood] ?? 0,
            costIron: buildPrice.items[.iron] ?? 0,
            costGold: buildPrice.items[.gold] ?? 0,
            workers: workers,
            maxHealth: maxHealth,
            flammable: isFlammable ? 1 : 0,
            fireDamagePerTick: fireDamagePerTick,
            capacity: capacity ?? 0,
            cycleDuration: cycle?.durationTicks ?? 0,
            purposeCode: purpose.code,
            purpose: purpose.rawValue,
            effectKind: effect.kind.rawValue,
            effectSummary: effect.summary,
            chain: chainText,
            cycleInputs: Dictionary(uniqueKeysWithValues: (cycle?.inputs ?? [:]).map { ($0.key.rawValue, $0.value) }),
            cycleOutputs: Dictionary(uniqueKeysWithValues: (cycle?.outputs ?? [:]).map { ($0.key.rawValue, $0.value) })
        )
    }
}

/// Brojčani / strojni oblik reda — zakon za AI.
struct BuildingCatalogNumbers: Codable, Equatable, Identifiable {
    var id: String { objectId }
    let objectId: String
    let name: String
    let kind: String
    let group: String
    let category: String
    let width: Int
    let height: Int
    let costStone: Int
    let costWood: Int
    let costIron: Int
    let costGold: Int
    let workers: Int
    let maxHealth: Int
    /// 1 = zapaljivo, 0 = ne.
    let flammable: Int
    let fireDamagePerTick: Int
    let capacity: Int
    let cycleDuration: Int
    /// 0 = proizvodnja, 1 = upravljanje, 2 = utjecaj.
    let purposeCode: Int
    let purpose: String
    let effectKind: String
    let effectSummary: String
    let chain: String
    let cycleInputs: [String: Int]
    let cycleOutputs: [String: Int]
}

enum BuildingCatalog {
    /// Stupci tablice (redoslijed za UI).
    static let tableColumns: [(id: String, title: String, width: CGFloat)] = [
        ("name", "Naziv", 130),
        ("group", "Grupa", 90),
        ("kind", "Vrsta", 90),
        ("footprint", "Otisak", 52),
        ("price", "Cijena", 90),
        ("health", "HP", 40),
        ("flammable", "Vatra", 64),
        ("workers", "Radnici", 52),
        ("capacity", "Kap.", 48),
        ("cycle", "Ciklus", 100),
        ("chain", "Lanac", 130),
        ("purpose", "Svrha", 84),
        ("effect", "Učinak", 180)
    ]

    static func allEntries(scope: BuildingCatalogScope = .objects) -> [BuildingCatalogEntry] {
        var seen = Set<String>()
        var ids: [String] = []
        for cat in ObjectCategory.allCases where scope.matches(cat) {
            for obj in ObjectCatalog.shared.objects(in: cat) where seen.insert(obj.id).inserted {
                ids.append(obj.id)
            }
        }
        // Placeable tipovi u istom opsegu (ako su u katalogu).
        for type in PlaceableSceneKitTypes.all where seen.insert(type.objectId).inserted {
            guard let obj = ObjectCatalog.shared.object(id: type.objectId),
                  scope.matches(obj.category) else { continue }
            ids.append(type.objectId)
        }
        return ids.compactMap { entry(for: $0) }
            .sorted { a, b in
                if a.group.rawValue != b.group.rawValue {
                    return a.group.rawValue.localizedCaseInsensitiveCompare(b.group.rawValue) == .orderedAscending
                }
                return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }
    }

    /// Brojčana tablica za AI (isti redoslijed kao UI objekata).
    static func allNumbers(scope: BuildingCatalogScope = .objects) -> [BuildingCatalogNumbers] {
        allEntries(scope: scope).map(\.numbers)
    }

    static func entry(for objectId: String) -> BuildingCatalogEntry? {
        guard let object = ObjectCatalog.shared.object(id: objectId) else { return nil }

        let cycle = WorkCycleCatalog.cycle(for: objectId)
        let storage = StorageKind.of(buildingId: objectId)
        let workers = BuildingWorkersNotebook.required(for: objectId)
        let price = PriceList.price(for: objectId)
        let behavior = ObjectBehaviorRegistry.behavior(for: objectId)
        let effect = effect(for: objectId, object: object, cycle: cycle, storage: storage)
        let conditions = conditions(
            objectId: objectId,
            workers: workers,
            cycle: cycle,
            storage: storage
        )

        return BuildingCatalogEntry(
            id: objectId,
            name: object.name,
            kindLabel: kindLabel(objectId: objectId, object: object, cycle: cycle, storage: storage, effect: effect),
            group: object.category,
            category: object.category.rawValue,
            footprintWidth: object.size.width,
            footprintHeight: object.size.height,
            buildPrice: price,
            workers: workers,
            cycle: cycle,
            capacity: storage?.capacityPerBuilding,
            storageKind: storage,
            conditions: conditions,
            effect: effect,
            maxHealth: behavior.maxHealth,
            isFlammable: behavior.isFlammable,
            fireDamagePerTick: behavior.fireDamagePerTick
        )
    }

    // MARK: - Vrsta

    private static func kindLabel(
        objectId: String,
        object: GameObject,
        cycle: WorkCycle?,
        storage: StorageKind?,
        effect: BuildingEffect
    ) -> String {
        if let storage { return storage.displayName }
        switch objectId {
        case Market.objectId: return "Trgovina"
        case Training.objectId: return "Obuka"
        case House.objectId: return "Stanovanje"
        case Castle.objectId: return "Dvorac"
        case Monument.objectId, Fountain.objectId, Flag.objectId: return "Ukras"
        default: break
        }
        if let cycle {
            switch cycle.kind {
            case .field: return "Farma"
            case .animal: return "Stočarstvo"
            case .food: return "Prerada hrane"
            case .resource: return "Resursi"
            case .weapon: return "Oružje"
            }
        }
        return effect.kind == .presence ? "Prisutnost" : object.category.rawValue
    }

    // MARK: - Učinak

    private static func effect(
        for objectId: String,
        object: GameObject,
        cycle: WorkCycle?,
        storage: StorageKind?
    ) -> BuildingEffect {
        if let storage {
            let role: String
            switch storage {
            case .pantry: role = "Hrana za obroke; bez nje sreća pada."
            case .warehouse: role = "Sirovine i međuproizvodi."
            case .armory: role = "Oružje i oprema."
            case .stable: role = "Konji za konjanike."
            case .foodHall: role = "Zaliha hrane."
            }
            return BuildingEffect(kind: .storage, summary: role)
        }
        if objectId == Market.objectId {
            return BuildingEffect(kind: .capability, summary: "Kupnja / prodaja na tržnici.")
        }
        if objectId == Training.objectId {
            return BuildingEffect(kind: .capability, summary: "Obuka vojnika.")
        }
        if objectId == House.objectId {
            return BuildingEffect(kind: .housing, summary: "+\(GameState.peoplePerHouse) stanovnika.")
        }
        if objectId == Castle.objectId {
            return BuildingEffect(kind: .capability, summary: "Sjedište frakcije.")
        }
        if let cycle, !cycle.outputs.isEmpty {
            let outs = cycle.outputs.sorted { $0.key.rawValue < $1.key.rawValue }
                .map { "\($0.value) \($0.key.displayName)" }
                .joined(separator: ", ")
            return BuildingEffect(
                kind: .production,
                summary: "Svakih \(cycle.durationTicks) s: \(outs)."
            )
        }
        if objectId == Monument.objectId || objectId == Fountain.objectId
            || objectId == Flag.objectId || objectId == Torch.objectId
            || objectId == OrnamentalTree.objectId {
            return BuildingEffect(kind: .presence, summary: "Ukras / oznaka.")
        }
        if cycle != nil {
            return BuildingEffect(kind: .capability, summary: "Usluga dok radi.")
        }
        return BuildingEffect(kind: .presence, summary: "Samo postoji.")
    }

    // MARK: - Uvjeti

    private static func conditions(
        objectId: String,
        workers: Int,
        cycle: WorkCycle?,
        storage: StorageKind?
    ) -> [String] {
        guard cycle != nil || objectId == Market.objectId else {
            if storage != nil { return ["Pasivno skladištenje"] }
            return ["Samo postojanje"]
        }

        var list: [String] = []
        if workers > 0 {
            list.append("\(workers) radnika")
        } else {
            list.append("Bez radnika")
        }
        list.append("Bez vatre")
        list.append("Otvoreno")
        if let cycle {
            if !cycle.inputs.isEmpty { list.append("Ulazni resursi") }
            if cycle.outputs.contains(where: { StorageKind.of($0.key) != nil }) {
                list.append("Mjesto na skladištu")
            }
        }
        list.append("Put od vatre")
        list.append("Svijeća pod zemljom")
        return list
    }
}
