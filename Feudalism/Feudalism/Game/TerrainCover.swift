//
//  TerrainCover.swift
//  Feudalism
//
//  Pokrov teksture unutar ćelije: 3×3 mikro-polja. Ćelija za gradnju ostaje 1×1 m.
//  R = zelena površina (trava i plodna), G = vlažna obala rijeke/močvare, B = pješčana obala mora.
//  Drugi sloj: R = pijesak (pustinja), G = kamen, B = željezna ruda.
//

import AppKit

enum TerrainCover {
    /// Vizualna podjela jedne ćelije za prijelaze teksture.
    static let split = 3

    static func blendImage(gameMap: GameMap) -> NSImage? {
        let rows = gameMap.rows
        let cols = gameMap.cols
        guard rows > 0, cols > 0 else { return nil }
        let split = split
        let microRows = rows * split
        let microCols = cols * split
        let count = microRows * microCols

        func surface(_ row: Int, _ col: Int) -> PovrsinaType {
            guard row >= 0, col >= 0, row < rows, col < cols else { return .tlo }
            return gameMap.cell(row: row, col: col)?.povrsina ?? .tlo
        }

        // Prazna zemlja: nema trave ni vode. Prvo samo ćelije, bez 600×600 polja.
        var anyCover = false
        for cell in gameMap.cells.values {
            let s = cell.povrsina
            if s == .trava || s == .plodna || s == .voda || s == .mocvara || s == .more {
                anyCover = true
                break
            }
        }
        if !anyCover {
            QuickMatchStartLog.logSceneWait("terrain cover image skipped, empty earth \(rows)×\(cols)")
            return emptyImage()
        }

        var grass = [Float](repeating: 0, count: count)
        var riverWater = [Float](repeating: 0, count: count)
        var seaWater = [Float](repeating: 0, count: count)

        for row in 0..<rows {
            for col in 0..<cols {
                let s = surface(row, col)
                let grassValue: Float = (s == .trava || s == .plodna) ? 1 : 0
                let riverValue: Float = (s == .voda || s == .mocvara) ? 1 : 0
                let seaValue: Float = (s == .more) ? 1 : 0
                for sr in 0..<split {
                    for sc in 0..<split {
                        let i = (row * split + sr) * microCols + (col * split + sc)
                        grass[i] = grassValue
                        riverWater[i] = riverValue
                        seaWater[i] = seaValue
                    }
                }
            }
        }

        func sample(_ field: [Float], _ row: Int, _ col: Int) -> Float {
            let r = min(microRows - 1, max(0, row))
            let c = min(microCols - 1, max(0, col))
            return field[r * microCols + c]
        }

        func blurred(_ field: [Float]) -> [Float] {
            if !field.contains(where: { $0 > 0 }) { return field }
            var out = field
            for row in 0..<microRows {
                for col in 0..<microCols {
                    var sum: Float = 0
                    for dr in -1...1 {
                        for dc in -1...1 {
                            sum += sample(field, row + dr, col + dc)
                        }
                    }
                    out[row * microCols + col] = sum / 9
                }
            }
            return out
        }

        let coverBlurStarted = QuickMatchStartLog.now()
        let grassBlend = blurred(grass)
        let riverNear = blurred(riverWater)
        let seaNear = blurred(seaWater)
        QuickMatchStartLog.logSceneWait("terrain cover blur", stepStartedAt: coverBlurStarted)

        guard let ctx = CGContext(
            data: nil, width: microCols, height: microRows, bitsPerComponent: 8, bytesPerRow: microCols * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let data = ctx.data else { return nil }
        let pixels = data.bindMemory(to: UInt8.self, capacity: count * 4)
        for row in 0..<microRows {
            for col in 0..<microCols {
                let src = row * microCols + col
                let land = riverWater[src] < 0.5 && seaWater[src] < 0.5
                let grassW = land ? grassBlend[src] : 0
                let riverW = land ? riverNear[src] : 0
                let seaW = land ? seaNear[src] : 0
                let i = ((microRows - 1 - row) * microCols + col) * 4
                pixels[i] = UInt8(min(255, max(0, grassW * 255)))
                pixels[i + 1] = UInt8(min(255, max(0, riverW * 255)))
                pixels[i + 2] = UInt8(min(255, max(0, seaW * 255)))
                pixels[i + 3] = 255
            }
        }
        guard let cg = ctx.makeImage() else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: microCols, height: microRows))
    }

    private static var cachedEmptyImage: NSImage?

    static func emptyImage() -> NSImage {
        if let cachedEmptyImage { return cachedEmptyImage }
        let size = 1
        guard let ctx = CGContext(
            data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let data = ctx.data else {
            return NSImage(size: NSSize(width: 1, height: 1))
        }
        let pixels = data.bindMemory(to: UInt8.self, capacity: 4)
        pixels[0] = 0
        pixels[1] = 0
        pixels[2] = 0
        pixels[3] = 255
        guard let cg = ctx.makeImage() else {
            return NSImage(size: NSSize(width: 1, height: 1))
        }
        let image = NSImage(cgImage: cg, size: NSSize(width: 1, height: 1))
        cachedEmptyImage = image
        return image
    }

    /// Pijesak, kamen i željezna ruda. Naslaga kamena/željeza prekriva površinu ispod.
    static func mineralImage(gameMap: GameMap) -> NSImage? {
        let rows = gameMap.rows
        let cols = gameMap.cols
        guard rows > 0, cols > 0 else { return nil }
        let split = split
        let microRows = rows * split
        let microCols = cols * split
        let count = microRows * microCols

        // Prazna zemlja nema pijeska, kamena ni rude. Prvo samo ćelije, bez 600×600 polja.
        var anyMineral = false
        for cell in gameMap.cells.values {
            let surface = cell.povrsina
            let resource = cell.resource
            if resource == .iron || surface == .zeljezo || resource == .stone || surface == .kamen || surface == .pustinja {
                anyMineral = true
                break
            }
        }
        if !anyMineral {
            QuickMatchStartLog.logSceneWait("terrain mineral image skipped, empty earth \(rows)×\(cols)")
            return emptyImage()
        }

        var sand = [Float](repeating: 0, count: count)
        var stone = [Float](repeating: 0, count: count)
        var iron = [Float](repeating: 0, count: count)

        for row in 0..<rows {
            for col in 0..<cols {
                let cell = gameMap.cell(row: row, col: col)
                let surface = cell?.povrsina ?? .tlo
                let resource = cell?.resource
                let ironValue: Float = (resource == .iron || surface == .zeljezo) ? 1 : 0
                let stoneValue: Float = (ironValue < 0.5 && (resource == .stone || surface == .kamen)) ? 1 : 0
                let sandValue: Float = (ironValue < 0.5 && stoneValue < 0.5 && surface == .pustinja) ? 1 : 0
                for sr in 0..<split {
                    for sc in 0..<split {
                        let i = (row * split + sr) * microCols + (col * split + sc)
                        sand[i] = sandValue
                        stone[i] = stoneValue
                        iron[i] = ironValue
                    }
                }
            }
        }

        func sample(_ field: [Float], _ row: Int, _ col: Int) -> Float {
            let r = min(microRows - 1, max(0, row))
            let c = min(microCols - 1, max(0, col))
            return field[r * microCols + c]
        }

        func blurred(_ field: [Float]) -> [Float] {
            if !field.contains(where: { $0 > 0 }) { return field }
            var out = field
            for row in 0..<microRows {
                for col in 0..<microCols {
                    var sum: Float = 0
                    for dr in -1...1 {
                        for dc in -1...1 {
                            sum += sample(field, row + dr, col + dc)
                        }
                    }
                    out[row * microCols + col] = sum / 9
                }
            }
            return out
        }

        let mineralBlurStarted = QuickMatchStartLog.now()
        let sandBlend = blurred(sand)
        let stoneBlend = blurred(stone)
        let ironBlend = blurred(iron)
        QuickMatchStartLog.logSceneWait("terrain mineral blur", stepStartedAt: mineralBlurStarted)

        guard let ctx = CGContext(
            data: nil, width: microCols, height: microRows, bitsPerComponent: 8, bytesPerRow: microCols * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let data = ctx.data else { return nil }
        let pixels = data.bindMemory(to: UInt8.self, capacity: count * 4)
        for row in 0..<microRows {
            for col in 0..<microCols {
                let src = row * microCols + col
                let ironW = ironBlend[src]
                let stoneW = stoneBlend[src] * (1 - ironW)
                let sandW = sandBlend[src] * (1 - max(ironW, stoneW))
                let i = ((microRows - 1 - row) * microCols + col) * 4
                pixels[i] = UInt8(min(255, max(0, sandW * 255)))
                pixels[i + 1] = UInt8(min(255, max(0, stoneW * 255)))
                pixels[i + 2] = UInt8(min(255, max(0, ironW * 255)))
                pixels[i + 3] = 255
            }
        }
        guard let cg = ctx.makeImage() else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: microCols, height: microRows))
    }
}
