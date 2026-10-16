//
//  AILordDNA.swift
//  Feudalism
//
//  DNK lorda = nepromjenjiva priroda (radar „početno”).
//  Napredak = što je naučio / ojačao, ali ne mijenja DNK oblik.
//  Primjer: Vuk — napad/rat/suradnja visoko; ekonomija/obrana nisko.
//

import Foundation

/// Osovine radara (redoslijed crtanja).
enum AILordDNAAxis: String, CaseIterable, Identifiable {
    case napad
    case rat
    case obrana
    case ekonomija
    case suradnja
    case sirenje

    var id: String { rawValue }

    var title: String {
        switch self {
        case .napad: return "Napad"
        case .rat: return "Rat"
        case .obrana: return "Obrana"
        case .ekonomija: return "Ekonomija"
        case .suradnja: return "Suradnja"
        case .sirenje: return "Širenje"
        }
    }

    /// Težinske osobine koje grade napredak na ovoj osi (DNK se ne dira).
    var progressTraits: [String] {
        switch self {
        case .napad: return ["aggression", "army_size", "risk"]
        case .rat: return ["army_size", "infantry", "cavalry", "archers"]
        case .obrana: return ["defense", "patience"]
        case .ekonomija: return ["economy", "trade", "greed", "tax_tolerance"]
        case .suradnja: return ["diplomacy", "patience"]
        case .sirenje: return ["expansion", "build_speed"]
        }
    }
}

enum AILordDNA {
    /// Nepromjenjivi DNK (0…1). Isti za sve partije i treninge.
    static func values(for profileId: String, style: AIFightingStyle? = nil, focus: AIStrategyFocus? = nil) -> [Double] {
        let map: [AILordDNAAxis: Double]
        if let fixed = table[profileId] {
            map = fixed
        } else if let style, let focus {
            map = fromStyle(style, focus: focus)
        } else {
            map = fallback(for: profileId)
        }
        return AILordDNAAxis.allCases.map { map[$0] ?? 0.45 }
    }

    /// Napredak na istim osovinama — raste s treningom, ali DNK ograničava koliko slabe osi mogu skočiti.
    static func progressValues(
        profileId: String,
        experienceLevel: Int,
        levelValue: Double,
        weights: AILordWeights?
    ) -> [Double] {
        let dna = values(for: profileId, style: nil, focus: nil)
        let mastery = min(1, Double(experienceLevel) / 25.0 + levelValue / 120.0)
        return zip(AILordDNAAxis.allCases, dna).map { axis, gene in
            let traitAvg = averageTrait(weights, names: axis.progressTraits)
            // Učenje vuče prema traitima, ali slabe DNK osi teško prelaze prirodu.
            let pull = max(0, traitAvg - gene) * (0.2 + 0.8 * gene)
            let trained = gene + (1 - gene) * mastery * (0.2 + 0.8 * gene) + pull * 0.35
            return min(1, max(gene, trained))
        }
    }

    // MARK: - Tablica DNK

    private static let table: [String: [AILordDNAAxis: Double]] = [
        // Vuk: napad i rat, suradnja; nije za ekonomiju ni obranu.
        "lord.vuk": [
            .napad: 0.92, .rat: 0.88, .obrana: 0.18, .ekonomija: 0.14, .suradnja: 0.78, .sirenje: 0.72
        ],
        "lord.kamen": [
            .napad: 0.22, .rat: 0.35, .obrana: 0.95, .ekonomija: 0.40, .suradnja: 0.45, .sirenje: 0.28
        ],
        "lord.trgovac": [
            .napad: 0.20, .rat: 0.18, .obrana: 0.30, .ekonomija: 0.95, .suradnja: 0.70, .sirenje: 0.55
        ],
        "lord.ravnoteza": [
            .napad: 0.55, .rat: 0.55, .obrana: 0.55, .ekonomija: 0.55, .suradnja: 0.55, .sirenje: 0.60
        ],
        "lord.pljackas": [
            .napad: 0.90, .rat: 0.75, .obrana: 0.15, .ekonomija: 0.35, .suradnja: 0.20, .sirenje: 0.50
        ],
        "lord.pleme": [
            .napad: 0.30, .rat: 0.28, .obrana: 0.40, .ekonomija: 0.55, .suradnja: 0.95, .sirenje: 0.50
        ],
        "lord.grom": [
            .napad: 0.95, .rat: 0.90, .obrana: 0.25, .ekonomija: 0.20, .suradnja: 0.30, .sirenje: 0.65
        ],
        "lord.pcela": [
            .napad: 0.18, .rat: 0.15, .obrana: 0.35, .ekonomija: 0.90, .suradnja: 0.65, .sirenje: 0.80
        ],
        "lord.sjenka": [
            .napad: 0.80, .rat: 0.55, .obrana: 0.35, .ekonomija: 0.25, .suradnja: 0.25, .sirenje: 0.40
        ],
        "lord.most": [
            .napad: 0.25, .rat: 0.22, .obrana: 0.40, .ekonomija: 0.60, .suradnja: 0.98, .sirenje: 0.45
        ],
        "lord.sokol": [
            .napad: 0.88, .rat: 0.82, .obrana: 0.20, .ekonomija: 0.25, .suradnja: 0.40, .sirenje: 0.85
        ],
        "lord.kula": [
            .napad: 0.20, .rat: 0.40, .obrana: 0.98, .ekonomija: 0.35, .suradnja: 0.35, .sirenje: 0.20
        ],
        "lord.kovac": [
            .napad: 0.45, .rat: 0.70, .obrana: 0.50, .ekonomija: 0.80, .suradnja: 0.35, .sirenje: 0.40
        ],
        "lord.lisica": [
            .napad: 0.85, .rat: 0.60, .obrana: 0.25, .ekonomija: 0.40, .suradnja: 0.45, .sirenje: 0.55
        ],
        "lord.opat": [
            .napad: 0.15, .rat: 0.15, .obrana: 0.45, .ekonomija: 0.50, .suradnja: 0.92, .sirenje: 0.35
        ],
        "lord.medvjed": [
            .napad: 0.60, .rat: 0.55, .obrana: 0.75, .ekonomija: 0.35, .suradnja: 0.40, .sirenje: 0.30
        ]
    ]

    /// Nepoznati / akademski id — stilski default, i dalje fiksiran po id-u kad se upiše u tablicu.
    static func fromStyle(_ style: AIFightingStyle, focus: AIStrategyFocus) -> [AILordDNAAxis: Double] {
        var m: [AILordDNAAxis: Double] = [
            .napad: 0.45, .rat: 0.45, .obrana: 0.45, .ekonomija: 0.45, .suradnja: 0.45, .sirenje: 0.45
        ]
        switch style {
        case .aggressive:
            m[.napad] = 0.9; m[.rat] = 0.85; m[.obrana] = 0.25; m[.ekonomija] = 0.25
        case .defensive:
            m[.obrana] = 0.9; m[.napad] = 0.25; m[.rat] = 0.4
        case .economic:
            m[.ekonomija] = 0.9; m[.napad] = 0.25; m[.rat] = 0.25
        case .raider:
            m[.napad] = 0.85; m[.obrana] = 0.2; m[.suradnja] = 0.25
        case .diplomat:
            m[.suradnja] = 0.9; m[.ekonomija] = 0.55; m[.napad] = 0.25
        case .balanced:
            break
        }
        switch focus {
        case .conquest: m[.sirenje] = max(m[.sirenje] ?? 0.45, 0.75); m[.rat] = max(m[.rat] ?? 0.45, 0.7)
        case .expansion: m[.sirenje] = max(m[.sirenje] ?? 0.45, 0.8)
        case .trade: m[.ekonomija] = max(m[.ekonomija] ?? 0.45, 0.75); m[.suradnja] = max(m[.suradnja] ?? 0.45, 0.65)
        case .military: m[.rat] = max(m[.rat] ?? 0.45, 0.85)
        case .survival: m[.obrana] = max(m[.obrana] ?? 0.45, 0.8)
        }
        return m
    }

    private static func fallback(for profileId: String) -> [AILordDNAAxis: Double] {
        _ = profileId
        return Dictionary(uniqueKeysWithValues: AILordDNAAxis.allCases.map { ($0, 0.45) })
    }

    private static func averageTrait(_ weights: AILordWeights?, names: [String]) -> Double {
        guard let weights else { return 0.35 }
        let vals = names.map { Double(weights.traitValue($0)) }
        guard !vals.isEmpty else { return 0.35 }
        return vals.reduce(0, +) / Double(vals.count)
    }
}
