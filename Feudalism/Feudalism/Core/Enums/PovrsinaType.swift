//
//  PovrsinaType.swift
//  Feudalism
//
//  Teren jedne ćelije. Put nije površina.
//  Trava (zelena) ≠ obično tlo (smeđe) — stoka: tor na travi/plodnoj, štala na tlu/pijesku.
//

import Foundation

/// Teren jedne ćelije. Broj je šifra u snimci i u datoteci mape.
enum PovrsinaType: Int, Codable, CaseIterable, Identifiable {
    case pustinja = 0
    case kamen = 1
    case zeljezo = 2
    case tlo = 3
    case plodna = 4
    case more = 5
    case mocvara = 6
    case voda = 7
    /// Plaža / obala između kopna i mora (prsten oko površine mora).
    case obala = 8
    /// Trava — zelena površina za usjeve i tor stoke (odvojeno od običnog tla).
    case trava = 9

    var id: Int { rawValue }

    /// Ključ u starom map_textures.json, dok se datoteka ne prepiše brojevima.
    var textureKey: String {
        switch self {
        case .pustinja: return "D"
        case .kamen: return "S"
        case .zeljezo: return "2"
        case .tlo: return "G"
        case .plodna: return "F"
        case .more: return "M"
        case .mocvara: return "B"
        case .voda: return "W"
        case .obala: return "C"
        case .trava: return "T"
        }
    }

    var displayName: String {
        switch self {
        case .pustinja: return "Pijesak"
        case .kamen: return "Kamen"
        case .zeljezo: return "Željezo"
        case .tlo: return "Tlo obično"
        case .plodna: return "Plodna ravnica"
        case .more: return "More"
        case .mocvara: return "Močvara"
        case .voda: return "Voda"
        case .obala: return "Obala"
        case .trava: return "Trava"
        }
    }

    /// 1 = normalno, 0 = neprohodno.
    /// Rijeka/jezero/more neprohodni; močvara prolazna ali spora (duckweed).
    var defaultMovementIndex: Double {
        switch self {
        case .tlo, .plodna, .trava: return 1
        case .pustinja, .obala: return 0.8
        case .kamen, .zeljezo: return 0.6
        case .mocvara: return TerrainRules.swampIfPassableSpeedFactor
        case .voda, .more: return 0
        }
    }

    /// Teren po kojem se ne smije hodati (rijeka, jezero, more — močvara je prolazna).
    var blocksWalking: Bool {
        switch self {
        case .voda, .more: return true
        default: return false
        }
    }

    var isBuildable: Bool {
        switch self {
        case .voda, .more, .mocvara: return false
        case .pustinja, .kamen, .zeljezo, .tlo, .plodna, .obala, .trava: return true
        }
    }

    var isWalkable: Bool { defaultMovementIndex > 0 }

    /// Plodnost za farme: 0 = ništa ne raste, 1 = najbolje.
    var fertility: Double {
        switch self {
        case .plodna: return 1
        case .trava: return 0.85
        case .tlo: return 0.4
        case .mocvara: return 0.3
        case .pustinja, .obala: return 0.1
        case .voda, .more, .kamen, .zeljezo: return 0
        }
    }

    static var `default`: PovrsinaType { .tlo }

    init(from decoder: Decoder) throws {
        let box = try decoder.singleValueContainer()
        if let number = try? box.decode(Int.self), let value = PovrsinaType(rawValue: number) {
            self = value
            return
        }
        let raw = (try? box.decode(String.self)) ?? ""
        if let number = Int(raw), let value = PovrsinaType(rawValue: number) {
            self = value
            return
        }
        switch raw {
        case "D": self = .pustinja
        case "S": self = .kamen
        case "F": self = .plodna
        case "M": self = .more
        case "B": self = .mocvara
        case "W": self = .voda
        case "C": self = .obala
        case "T": self = .trava
        case "G", "R", "P": self = .tlo
        default: self = .tlo
        }
    }

    func encode(to encoder: Encoder) throws {
        var box = encoder.singleValueContainer()
        try box.encode(rawValue)
    }
}
