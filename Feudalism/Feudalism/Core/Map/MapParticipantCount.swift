//
//  MapParticipantCount.swift
//  Feudalism
//
//  Broj sudionika na mapi za filter Mape: prvo lordStarts iz datoteke, inače slot kataloga.
//  Čitanje ide izvan glavne niti — puna mapa ne smije zamrznuti ekran.
//

import Foundation

enum MapParticipantCount {
    /// Najmanji i najveći broj gumbova: 1 … GameMap.maxLordStarts (8).
    static var allCounts: [Int] { Array(1...GameMap.maxLordStarts) }

    static var allOn: Set<Int> { Set(allCounts) }

    /// Broj sudionika iz katalog-slota. Slot `six` pokriva i 7 i 8, zato datoteka ima prednost.
    static func fromCatalogSlot(_ slot: String) -> Int {
        switch MapEditorSlot(rawValue: slot) {
        case .solo: return 1
        case .dual: return 2
        case .trio: return 3
        case .quatro: return 4
        case .five: return 5
        case .six: return 6
        case .none: return 1
        }
    }

    /// Stvarni broj sudionika: broj početnih mjesta na mapi, ili slot ako datoteka nema startova.
    static func resolved(lordStartCount: Int?, catalogSlot: String) -> Int {
        if let count = lordStartCount, count > 0 {
            return min(GameMap.maxLordStarts, max(1, count))
        }
        return fromCatalogSlot(catalogSlot)
    }

    /// Broj valjanih `lordStarts` ključeva (1…8). Nil ako datoteka nema startova.
    /// Pozivati izvan glavne niti.
    static func lordStartCount(catalogPath: String) -> Int? {
        guard let root = MapStorage.mapsRoot() else { return nil }
        return lordStartCount(fileURL: root.appendingPathComponent(catalogPath))
    }

    static func lordStartCount(fileURL: URL) -> Int? {
        guard FileManager.default.fileExists(atPath: fileURL.path),
              let raw = try? Data(contentsOf: fileURL),
              let file = try? JSONDecoder().decode(LordStartsFile.self, from: raw),
              let starts = file.lordStarts, !starts.isEmpty else {
            return nil
        }
        let valid = starts.keys.compactMap(Int.init).filter { (1...GameMap.maxLordStarts).contains($0) }
        return valid.isEmpty ? nil : valid.count
    }

    static func groupTitle(for count: Int) -> String {
        count <= 1 ? "Solo" : "Sukob"
    }
}

/// Filter mreže: mapa se vidi kad je njezin broj sudionika jedan od uključenih brojeva.
struct MapParticipantFilter: Equatable {
    var enabled: Set<Int>

    static let showAll = MapParticipantFilter(enabled: MapParticipantCount.allOn)
    static let showNone = MapParticipantFilter(enabled: [])

    var isDefault: Bool { enabled == MapParticipantCount.allOn }

    func isOn(_ count: Int) -> Bool { enabled.contains(count) }

    mutating func toggle(_ count: Int) {
        guard (1...GameMap.maxLordStarts).contains(count) else { return }
        if enabled.contains(count) {
            enabled.remove(count)
        } else {
            enabled.insert(count)
        }
    }

    var caption: String {
        if enabled.isEmpty { return "Nijedan broj sudionika" }
        if isDefault { return "Svi sudionici" }
        let numbers = enabled.sorted().map(String.init).joined(separator: ", ")
        return "Sudionici: \(numbers)"
    }
}

enum MapParticipantBrowse {
    static func count(for entry: MapCatalogEntry, counts: [String: Int]) -> Int {
        if let known = counts[entry.path] { return known }
        return MapParticipantCount.fromCatalogSlot(entry.slot)
    }

    /// Filtriraj pa grupiraj: 1 = Solo, 2 i više = Sukob.
    static func sections(
        from entries: [MapCatalogEntry],
        counts: [String: Int],
        filter: MapParticipantFilter
    ) -> [MapCatalogSection] {
        let sorted = entries.sorted {
            $0.side < $1.side || ($0.side == $1.side && ($0.displayName, $0.path) < ($1.displayName, $1.path))
        }
        let filtered = sorted.filter { filter.isOn(count(for: $0, counts: counts)) }
        guard !filtered.isEmpty else { return [] }

        let solo = filtered.filter { count(for: $0, counts: counts) <= 1 }
        let conflict = filtered.filter { count(for: $0, counts: counts) >= 2 }
        var sections: [MapCatalogSection] = []
        if !solo.isEmpty {
            sections.append(MapCatalogSection(id: "solo", title: "Solo", entries: solo))
        }
        if !conflict.isEmpty {
            sections.append(MapCatalogSection(id: "sukob", title: "Sukob", entries: conflict))
        }
        return sections
    }
}

/// Red čekanja: najviše dvije mape odjednom, cache po putanji i vremenu izmjene.
actor MapParticipantCountLoader {
    static let shared = MapParticipantCountLoader()

    private var cache: [String: CachedCount] = [:]
    private var inFlight = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private let maxConcurrent = 2

    private struct CachedCount {
        let modified: Date
        /// Nil znači da datoteka nema startova.
        let lordStartCount: Int?
    }

    func lordStartCount(catalogPath: String) async -> Int? {
        guard let root = MapStorage.mapsRoot() else { return nil }
        let url = root.appendingPathComponent(catalogPath)
        let modified = (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? .distantPast
        if let hit = cache[catalogPath], hit.modified == modified {
            return hit.lordStartCount
        }
        await acquire()
        defer { release() }
        if let hit = cache[catalogPath], hit.modified == modified {
            return hit.lordStartCount
        }
        let count = await Task.detached(priority: .utility) {
            MapParticipantCount.lordStartCount(fileURL: url)
        }.value
        cache[catalogPath] = CachedCount(modified: modified, lordStartCount: count)
        return count
    }

    private func acquire() async {
        if inFlight < maxConcurrent {
            inFlight += 1
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    private func release() {
        if waiters.isEmpty {
            inFlight = max(0, inFlight - 1)
        } else {
            let next = waiters.removeFirst()
            next.resume()
        }
    }
}

private struct LordStartsFile: Decodable {
    let lordStarts: [String: LordStartCoord]?
}

private struct LordStartCoord: Decodable {}
