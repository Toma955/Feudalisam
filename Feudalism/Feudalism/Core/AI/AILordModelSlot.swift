//
//  AILordModelSlot.swift
//  Feudalism
//
//  Tri „jezika” modela po lordu:
//  - mjesto 0: temelj 1.0 (nikad se ne mijenja),
//  - mjesta 1 i 2: istrenirane kopije (npr. 1.5, 2.0).
//  Ako jedna ode krivo, ostaju temelj i verzija s koje se treniralо.
//

import Foundation

enum AILordModelSlotKind: String, Codable, Equatable {
    case foundation
    case trained
    case empty
}

struct AILordModelSlot: Identifiable, Codable, Equatable {
    let id: String
    var kind: AILordModelSlotKind
    /// npr. "1.0", "1.5", "2.0"
    var versionLabel: String
    /// Gdje žive težine. Prazno mjesto ima prazan string.
    var weightsLevelId: String
    /// Iz kojeg mjesta je kopirano (treniranje).
    var parentSlotId: String?
    var trainedAt: Date?

    var isEmpty: Bool { kind == .empty }
    var isFoundation: Bool { kind == .foundation }
    var isSelectable: Bool { kind != .empty }

    var kindTitle: String {
        switch kind {
        case .foundation: return "Temelj"
        case .trained: return "Istrenirano"
        case .empty: return "Prazno"
        }
    }

    static func foundation(profileId: String, weightsLevelId: String) -> AILordModelSlot {
        AILordModelSlot(
            id: "\(profileId).jezik.0",
            kind: .foundation,
            versionLabel: "1.0",
            weightsLevelId: weightsLevelId,
            parentSlotId: nil,
            trainedAt: nil
        )
    }

    static func empty(profileId: String, index: Int) -> AILordModelSlot {
        AILordModelSlot(
            id: "\(profileId).jezik.\(index)",
            kind: .empty,
            versionLabel: "—",
            weightsLevelId: "",
            parentSlotId: nil,
            trainedAt: nil
        )
    }

    static func defaultTrio(profileId: String, foundationLevelId: String) -> [AILordModelSlot] {
        [
            .foundation(profileId: profileId, weightsLevelId: foundationLevelId),
            .empty(profileId: profileId, index: 1),
            .empty(profileId: profileId, index: 2)
        ]
    }

    /// Sljedeća oznaka: 1.5 → 2.0 → 2.5 …
    static func nextVersionLabel(in slots: [AILordModelSlot]) -> String {
        let values = slots.compactMap { slot -> Double? in
            guard slot.kind != .empty else { return nil }
            return Double(slot.versionLabel.replacingOccurrences(of: ",", with: "."))
        }
        let peak = values.max() ?? 1.0
        if peak < 1.5 - 0.001 { return "1.5" }
        if peak < 2.0 - 0.001 { return "2.0" }
        let next = (peak * 2).rounded() / 2 + 0.5
        return String(format: "%g", next)
    }
}
