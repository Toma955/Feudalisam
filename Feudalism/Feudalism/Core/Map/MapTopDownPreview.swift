//
//  MapTopDownPreview.swift
//  Feudalism
//
//  Pogled odozgo za popis mapa: jedna kockica po ćeliji, smanjeno da popis ostane brz.
//  Učitavanje ide izvan glavne niti — puna mapa od 9 MB ne smije zamrznuti ekran.
//

import CoreGraphics
import Foundation

enum MapTopDownPreview {
    /// Najveća strana sličice. 200×200 i veće mape se smanje na ovu mrežu.
    static let maxPreviewSide = 80

    struct RGB: Equatable, Sendable {
        let r: UInt8
        let g: UInt8
        let b: UInt8
    }

    /// Boje pogleda odozgo. Imenovane površine drže tražene tonove; ostalo tlo ostaje čitljivo.
    static func rgb(for surface: PovrsinaType) -> RGB {
        switch surface {
        case .pustinja: return RGB(r: 236, g: 196, b: 48)   // žuta
        case .mocvara: return RGB(r: 18, g: 72, b: 32)      // tamno zelena
        case .plodna: return RGB(r: 148, g: 214, b: 86)     // svijetlo zelena
        case .voda: return RGB(r: 92, g: 196, b: 232)       // svijetlo plava (rijeka, jezero)
        case .more: return RGB(r: 16, g: 48, b: 118)        // tamno plava
        case .kamen: return RGB(r: 142, g: 142, b: 142)     // siva
        case .zeljezo: return RGB(r: 214, g: 84, b: 36)     // narančasto crvena
        case .tlo: return RGB(r: 118, g: 84, b: 52)         // zemlja
        case .trava: return RGB(r: 62, g: 122, b: 46)       // trava, tamnija od oranice
        case .obala: return RGB(r: 214, g: 184, b: 96)      // obala uz pijesak
        }
    }

    /// Smanji mrežu površina na najviše `maxSide` po strani. Većina u bloku čuva oblik mape.
    static func downsample(
        rows: Int,
        cols: Int,
        surfaces: [PovrsinaType],
        maxSide: Int = maxPreviewSide
    ) -> (rows: Int, cols: Int, surfaces: [PovrsinaType]) {
        guard rows > 0, cols > 0, surfaces.count >= rows * cols else {
            return (0, 0, [])
        }
        let side = max(rows, cols)
        let cap = max(1, maxSide)
        if side <= cap {
            return (rows, cols, Array(surfaces.prefix(rows * cols)))
        }
        let scale = Double(side) / Double(cap)
        let outRows = max(1, Int((Double(rows) / scale).rounded()))
        let outCols = max(1, Int((Double(cols) / scale).rounded()))
        var out = [PovrsinaType](repeating: .tlo, count: outRows * outCols)
        for or in 0..<outRows {
            let r0 = or * rows / outRows
            let r1 = max(r0 + 1, (or + 1) * rows / outRows)
            for oc in 0..<outCols {
                let c0 = oc * cols / outCols
                let c1 = max(c0 + 1, (oc + 1) * cols / outCols)
                var counts = [Int](repeating: 0, count: PovrsinaType.allCases.count)
                for r in r0..<min(r1, rows) {
                    let rowBase = r * cols
                    for c in c0..<min(c1, cols) {
                        counts[surfaces[rowBase + c].rawValue] += 1
                    }
                }
                out[or * outCols + oc] = majoritySurface(counts: counts)
            }
        }
        return (outRows, outCols, out)
    }

    /// RGBA pikseli, red 0 gore. Svaka izlazna ćelija je jedan piksel.
    static func rgbaPixels(surfaces: [PovrsinaType]) -> [UInt8] {
        var pixels = [UInt8](repeating: 255, count: surfaces.count * 4)
        for (i, surface) in surfaces.enumerated() {
            let color = rgb(for: surface)
            let p = i * 4
            pixels[p] = color.r
            pixels[p + 1] = color.g
            pixels[p + 2] = color.b
            pixels[p + 3] = 255
        }
        return pixels
    }

    static func makeImage(rows: Int, cols: Int, surfaces: [PovrsinaType]) -> CGImage? {
        guard rows > 0, cols > 0, surfaces.count >= rows * cols else { return nil }
        let pixels = rgbaPixels(surfaces: Array(surfaces.prefix(rows * cols)))
        let data = Data(pixels) as CFData
        guard let provider = CGDataProvider(data: data) else { return nil }
        return CGImage(
            width: cols,
            height: rows,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: cols * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }

    /// Učitaj i nacrtaj pregled. Pozivati izvan glavne niti.
    static func loadImage(catalogPath: String) -> CGImage? {
        guard let root = MapStorage.mapsRoot() else { return nil }
        let url = root.appendingPathComponent(catalogPath)
        return loadImage(fileURL: url)
    }

    static func loadImage(fileURL: URL, maxSide: Int = maxPreviewSide) -> CGImage? {
        guard let grid = loadSurfaceGrid(fileURL: fileURL) else { return nil }
        let small = downsample(rows: grid.rows, cols: grid.cols, surfaces: grid.surfaces, maxSide: maxSide)
        return makeImage(rows: small.rows, cols: small.cols, surfaces: small.surfaces)
    }

    /// Lagani decode: samo dimenzije i `povrsina`, bez visina i objekata.
    static func loadSurfaceGrid(fileURL: URL) -> (rows: Int, cols: Int, surfaces: [PovrsinaType])? {
        guard FileManager.default.fileExists(atPath: fileURL.path),
              let raw = try? Data(contentsOf: fileURL),
              let file = try? JSONDecoder().decode(PreviewMapFile.self, from: raw) else {
            return nil
        }
        let rows = file.rows
        let cols = file.cols
        guard rows > 0, cols > 0 else { return nil }
        var surfaces = [PovrsinaType](repeating: .tlo, count: rows * cols)
        if let cells = file.cells {
            for (key, cell) in cells {
                let row: Int
                let col: Int
                if let coordinate = cell.coordinate {
                    row = coordinate.row
                    col = coordinate.col
                } else if let parsed = parseCellKey(key) {
                    row = parsed.row
                    col = parsed.col
                } else {
                    continue
                }
                guard row >= 0, row < rows, col >= 0, col < cols else { continue }
                surfaces[row * cols + col] = cell.povrsina ?? .tlo
            }
        }
        return (rows, cols, surfaces)
    }

    private static func majoritySurface(counts: [Int]) -> PovrsinaType {
        var best = PovrsinaType.tlo
        var bestCount = -1
        for surface in PovrsinaType.allCases {
            let count = counts[surface.rawValue]
            if count > bestCount || (count == bestCount && tiePriority(surface) > tiePriority(best)) {
                best = surface
                bestCount = count
            }
        }
        return best
    }

    /// Pri izjednačenju zadrži rijetke, prepoznatljive površine.
    private static func tiePriority(_ surface: PovrsinaType) -> Int {
        switch surface {
        case .zeljezo: return 10
        case .kamen: return 9
        case .voda: return 8
        case .mocvara: return 7
        case .more: return 6
        case .pustinja: return 5
        case .plodna: return 4
        case .trava: return 3
        case .obala: return 2
        case .tlo: return 1
        }
    }

    private static func parseCellKey(_ key: String) -> (row: Int, col: Int)? {
        let parts = key.split(separator: "_")
        guard parts.count == 2, let row = Int(parts[0]), let col = Int(parts[1]) else { return nil }
        return (row, col)
    }
}

/// Red čekanja: najviše dvije mape odjednom, cache po putanji i vremenu izmjene.
actor MapTopDownPreviewLoader {
    static let shared = MapTopDownPreviewLoader()

    private var cache: [String: CachedPreview] = [:]
    private var inFlight = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private let maxConcurrent = 2

    private struct CachedPreview {
        let modified: Date
        let image: CGImage
    }

    func image(catalogPath: String) async -> CGImage? {
        guard let root = MapStorage.mapsRoot() else { return nil }
        let url = root.appendingPathComponent(catalogPath)
        let modified = (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? .distantPast
        if let hit = cache[catalogPath], hit.modified == modified {
            return hit.image
        }
        await acquire()
        defer { release() }
        if let hit = cache[catalogPath], hit.modified == modified {
            return hit.image
        }
        let image = await Task.detached(priority: .utility) {
            MapTopDownPreview.loadImage(fileURL: url)
        }.value
        if let image {
            cache[catalogPath] = CachedPreview(modified: modified, image: image)
        }
        return image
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

private struct PreviewMapFile: Decodable {
    let rows: Int
    let cols: Int
    let cells: [String: PreviewMapCell]?
}

private struct PreviewMapCell: Decodable {
    let coordinate: MapCoordinate?
    let povrsina: PovrsinaType?
}
