//
//  SoloTraining.swift
//  Feudalism
//
//  Solo trening: AI napravi potez → pauza → ti kažeš dobro/loše.
//  Dobro = nagrada težinama. Loše = kazna + vraćanje stanja (vrijeme unatrag).
//

import Foundation

/// Potez na koji čekamo tvoju ocjenu.
struct SoloTrainingPending: Equatable {
    var lordId: String
    var profileId: String
    var lordName: String
    var thought: String
    var actionId: String
    var stateFeatures: [Float]
    /// Snimka partije prije poteza (SoloMatchSave JSON).
    var checkpoint: Data
}
