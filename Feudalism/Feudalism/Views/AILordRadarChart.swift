//
//  AILordRadarChart.swift
//  Feudalism
//
//  Radar: DNK (nepromjenjivo) + napredak (trening).
//

import SwiftUI

struct AILordRadarChart: View {
    let dna: [Double]
    let progress: [Double]
    let accent: Color
    var labels: [String] = AILordDNAAxis.allCases.map(\.title)

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let radius = side * 0.36

            ZStack {
                radarGrid(center: center, radius: radius, spokes: labels.count)
                polygon(values: dna, center: center, radius: radius)
                    .fill(Color.white.opacity(0.06))
                polygon(values: dna, center: center, radius: radius)
                    .stroke(Color.white.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                polygon(values: progress, center: center, radius: radius)
                    .fill(accent.opacity(0.28))
                polygon(values: progress, center: center, radius: radius)
                    .stroke(accent, lineWidth: 2.2)
                axisLabels(center: center, radius: radius + 18)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private func radarGrid(center: CGPoint, radius: CGFloat, spokes: Int) -> some View {
        ZStack {
            ForEach([0.33, 0.66, 1.0], id: \.self) { ring in
                Circle()
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
                    .frame(width: radius * 2 * ring, height: radius * 2 * ring)
                    .position(center)
            }
            ForEach(0..<spokes, id: \.self) { i in
                Path { path in
                    path.move(to: center)
                    path.addLine(to: point(index: i, value: 1, center: center, radius: radius, count: spokes))
                }
                .stroke(Color.white.opacity(0.14), lineWidth: 1)
            }
        }
    }

    private func polygon(values: [Double], center: CGPoint, radius: CGFloat) -> Path {
        let count = max(values.count, labels.count)
        var path = Path()
        for i in 0..<count {
            let v = i < values.count ? min(1, max(0, values[i])) : 0
            let p = point(index: i, value: v, center: center, radius: radius, count: count)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }

    private func axisLabels(center: CGPoint, radius: CGFloat) -> some View {
        let count = labels.count
        return ZStack {
            ForEach(0..<count, id: \.self) { i in
                let p = point(index: i, value: 1, center: center, radius: radius, count: count)
                Text(labels[i])
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.75))
                    .position(p)
            }
        }
    }

    private func point(index: Int, value: Double, center: CGPoint, radius: CGFloat, count: Int) -> CGPoint {
        let angle = -CGFloat.pi / 2 + CGFloat(index) * (2 * .pi / CGFloat(max(count, 1)))
        let r = radius * CGFloat(value)
        return CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
    }
}

struct AILordDNARadarSection: View {
    let profile: AILordProfile
    let levelValue: Double
    let weights: AILordWeights?

    var body: some View {
        let dna = AILordDNA.values(for: profile.id, style: profile.fightingStyle, focus: profile.strategyFocus)
        let progress = AILordDNA.progressValues(
            profileId: profile.id,
            experienceLevel: profile.experienceLevel,
            levelValue: levelValue,
            weights: weights
        )
        let accent = Color(hex: profile.displayColorHex) ?? .yellow

        VStack(alignment: .leading, spacing: 10) {
            Text("DNK i napredak")
                .font(.custom("Georgia", size: 16))
                .foregroundStyle(.white.opacity(0.95))
            Text("Isprekidano = DNK (ne mijenja se). Puno = napredak kroz trening. Priroda ostaje ista.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.5))

            AILordRadarChart(dna: dna, progress: progress, accent: accent)
                .frame(height: 260)

            HStack(spacing: 16) {
                legendDot(color: .white.opacity(0.55), title: "DNK", dashed: true)
                legendDot(color: accent, title: "Napredak", dashed: false)
                Spacer()
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], spacing: 6) {
                ForEach(Array(AILordDNAAxis.allCases.enumerated()), id: \.element.id) { i, axis in
                    HStack(spacing: 6) {
                        Text(axis.title)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.7))
                        Spacer(minLength: 0)
                        Text(String(format: "%.0f→%.0f", dna[i] * 100, progress[i] * 100))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func legendDot(color: Color, title: String, dashed: Bool) -> some View {
        HStack(spacing: 6) {
            Capsule()
                .stroke(color, style: StrokeStyle(lineWidth: 2, dash: dashed ? [4, 3] : []))
                .frame(width: 18, height: 3)
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.65))
        }
    }
}
