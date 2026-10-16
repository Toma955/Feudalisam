//
//  PopulationFlow.swift
//  Feudalism
//
//  Brojač dolaska i odlaska ljudi, na krugu oko vatre ispred dvorca.
//  Partija (ne uređivač mape) prima 10 osoba, plus 10 za svaku kuću.
//  Jedna osoba svakih 15 s samo dok je sreća ≥ 50 % i ima mjesta.
//  Ispod 50 % ljudi odlaze (crveni krug). Iznad kapaciteta također odlaze.
//  Dok netko dolazi: krug je proziran i puni se od 0° do 360°.
//  Kad nitko ne dolazi: cijeli krug je pun i zelen.
//

import Foundation
import QuartzCore

enum PopulationTrend: Equatable {
    case steady
    case growing
    case shrinking
}

struct PopulationRingSnapshot: Equatable {
    let trend: PopulationTrend
    /// 0...1 nakon zadnjeg poteza.
    let progress: Double
    /// Vrijednost prije zadnjeg poteza, za glatki prijelaz.
    let previous: Double
    let changedAt: CFTimeInterval
    let interval: CFTimeInterval
    /// Polumjer kruga oko vatre – računa se prema broju mjesta.
    let radius: Double

    func shown(at now: CFTimeInterval) -> Double {
        let t = interval > 0 ? min(1, max(0, (now - changedAt) / interval)) : 1
        return previous + (progress - previous) * t
    }
}

final class PopulationRingRuntime {
    private let lock = NSLock()
    private var rings: [String: PopulationRingSnapshot] = [:]

    func set(_ values: [String: (trend: PopulationTrend, progress: Double, radius: Double)]) {
        let now = CACurrentMediaTime()
        lock.lock()
        var next: [String: PopulationRingSnapshot] = [:]
        for (id, value) in values {
            let old = rings[id]
            // Pun krug / reset: bez interpolacije da osoba i krug stignu zajedno.
            let snap = old.map {
                value.progress + 1e-6 < $0.progress
                    || (value.progress >= 1 - 1e-9 && $0.progress < 1 - 1e-9)
            } ?? false
            let continues = !snap && (old.map { $0.trend == value.trend && $0.progress <= value.progress + 1e-6 } ?? false)
            next[id] = PopulationRingSnapshot(
                trend: value.trend,
                progress: value.progress,
                previous: snap ? value.progress : (continues ? old!.progress : 0),
                changedAt: now,
                interval: snap ? 0 : (old.map { min(3, max(0.05, now - $0.changedAt)) } ?? 1),
                radius: value.radius
            )
        }
        rings = next
        lock.unlock()
    }

    func copySnapshots() -> [String: PopulationRingSnapshot] {
        lock.lock()
        defer { lock.unlock() }
        return rings
    }

    func reset() {
        lock.lock()
        rings = [:]
        lock.unlock()
    }
}

extension GameState {
    /// Polumjer kruga na samoj vatri, ne krug na kojem stoje ljudi.
    static let hearthRingRadius = 1.08

    func populationTrend(of seat: RealmSeat) -> PopulationTrend {
        let present = peopleOf(faction: seat.id)
        let capacity = populationCapacity(of: seat.id)
        let happyEnough = happinessPercent(of: seat.id) >= HappinessRules.leaveBelow
        // Dolazak samo uz sreću ≥ 50 % i slobodno mjesto.
        if present.count < capacity, happyEnough {
            return .growing
        }
        // Ispod 50 % ili preko kapaciteta — odlazak (vojnici ostaju).
        if !happyEnough || present.count > capacity {
            return present.contains { $0.role != .soldier } ? .shrinking : .steady
        }
        return .steady
    }

    /// Koliko je poteza već odrađeno u ciklusu dolaska (0 ..< immigrationEveryTicks).
    /// Stari saveovi mogu imati razlomak 0...1 — pretvori u poteze.
    private func arrivalTicks(from raw: Double?, needed: Int) -> Int {
        guard let raw, raw > 0 else { return 0 }
        if raw < 1 { return min(needed - 1, max(0, Int((raw * Double(needed)).rounded(.down)))) }
        return min(needed, max(0, Int(raw.rounded(.towardZero))))
    }

    private func arrivalRingShown(ticks: Int, needed: Int) -> Double {
        min(1, Double(max(0, ticks)) / Double(max(1, needed)))
    }

    /// Svaki potez pomakne brojač; tek nakon točno `immigrationEveryTicks` poteza osoba dođe.
    func tickPopulationFlow() {
        let needed = max(1, Self.immigrationEveryTicks)
        var rings: [String: (trend: PopulationTrend, progress: Double, radius: Double)] = [:]
        for seat in realmSeats.seats where seat.kingAlive {
            refreshFireCircle(of: seat)
            let trend = populationTrend(of: seat)
            var progress = populationProgress[seat.id] ?? 0
            var shown: Double
            switch trend {
            case .growing:
                var ticks = arrivalTicks(from: progress, needed: needed)
                ticks += 1
                if ticks >= needed {
                    immigrate(seat: seat)
                    progress = 0
                    shown = 1
                } else {
                    progress = Double(ticks)
                    shown = arrivalRingShown(ticks: ticks, needed: needed)
                }
            case .shrinking:
                if progress > 0 { progress = 0 }
                progress = min(0, progress) - 1 / Double(HappinessRules.leaveEveryTicks)
                shown = -progress
                if progress <= -1 + 1e-9 {
                    sendAwayOne(from: seat)
                    progress = 0
                    shown = 1
                }
            case .steady:
                progress = 0
                shown = 0
            }
            populationProgress[seat.id] = progress
            rings[seat.id] = (trend, min(1, shown), Self.hearthRingRadius)
        }
        if showsGraphics { populationRing.set(rings) }
    }

    /// Čim partija krene, krug na vatri je vidljiv: proziran dok prvih 10 još dolazi.
    func presentOpeningPopulationRing() {
        guard showsGraphics else { return }
        let needed = max(1, Self.immigrationEveryTicks)
        var rings: [String: (trend: PopulationTrend, progress: Double, radius: Double)] = [:]
        for seat in realmSeats.seats where seat.kingAlive {
            let trend = populationTrend(of: seat)
            let shown: Double
            switch trend {
            case .growing:
                shown = arrivalRingShown(ticks: arrivalTicks(from: populationProgress[seat.id], needed: needed), needed: needed)
            case .steady:
                shown = 1
            case .shrinking:
                shown = 0
            }
            rings[seat.id] = (trend, min(1, max(0, shown)), Self.hearthRingRadius)
        }
        populationRing.set(rings)
    }
}
