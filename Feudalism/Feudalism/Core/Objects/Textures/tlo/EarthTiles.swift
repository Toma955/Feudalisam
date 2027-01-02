//
//  EarthTiles.swift
//  Feudalism
//
//  Obično tlo iz Textures/ground i podzemno tlo. Uzorak se ne slaže u rešetku.
//

import AppKit

enum EarthTiles {
    /// Core/Objects/Textures/ground — sve *_Color.jpg (npr. ground_Color).
    private static let groundFolders: [String] = [
        "Core/Objects/Textures/ground",
        "Objects/Textures/ground",
        "Textures/ground",
        "Feudalism/Core/Objects/Textures/ground",
    ]
    /// underground_soil Ground039.
    private static let undergroundName = "Ground039_1K-JPG_Color"
    private static let undergroundFolders: [String?] = [
        "Core/Objects/Textures/tlo/underground_soil",
        "Core/Objects/Textures/tlo",
        "Textures/tlo",
        "Feudalism/Core/Objects/Textures/tlo/underground_soil",
        nil,
    ]

    private struct SurfaceAsset {
        let colorStem: String
        let displacementStem: String?
    }

    private static let surfaceAssets: [SurfaceAsset] = discoverGroundAssets()
    private static let surfaceNames: [String] = surfaceAssets.map(\.colorStem)

    static let images: [CGImage] = surfaceNames.compactMap { loadGround($0) }
    static let heights: [CGImage] = surfaceAssets.compactMap { asset in
        asset.displacementStem.flatMap { loadGround($0) }
    }
    static var tileCount: Int { max(1, images.count) }
    static let underground: CGImage? = load(undergroundName, folders: undergroundFolders)

    private static let cacheLock = NSLock()
    private static var atlasCache: NSImage?
    private static var undergroundFloorCache: NSImage?
    private static var previewCache: NSImage?
    private static var splatCache: [String: NSImage] = [:]

    /// Dekodira teksture i složi atlas, podzemlje i pregled. Zove se dok traje uvodno učitavanje.
    static func prepare() {
        _ = images
        _ = heights
        _ = underground
        _ = colorAtlas()
        _ = undergroundFloorImage()
        _ = previewImage()
    }

    /// Sve varijante jedna uz drugu. Alfa je visina (displacement), za height blend.
    private static func makeColorAtlas() -> NSImage? {
        guard let first = images.first else { return nil }
        let n = images.count
        let tileW = first.width
        let tileH = first.height
        let w = tileW * n
        guard let ctx = CGContext(
            data: nil, width: w, height: tileH, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        for i in 0..<n {
            ctx.draw(images[i], in: CGRect(x: i * tileW, y: 0, width: tileW, height: tileH))
            if i < heights.count {
                stampHeight(heights[i], into: ctx, x: i * tileW, tileW: tileW, tileH: tileH)
            }
        }
        guard let cg = ctx.makeImage() else { return nil }
        let image = NSImage(cgImage: cg, size: NSSize(width: w, height: tileH))
        cacheLock.lock()
        atlasCache = image
        cacheLock.unlock()
        return image
    }

    static func colorAtlas() -> NSImage? {
        cacheLock.lock()
        if let atlasCache {
            cacheLock.unlock()
            return atlasCache
        }
        cacheLock.unlock()
        return makeColorAtlas()
    }

    /// Jedan teksel po ćeliji: koja varijanta tla prevladava. Susjedi ne smiju dobiti istu (kad imamo ≥2).
    static func splat(rows: Int, cols: Int, salt: Int = 1) -> NSImage? {
        guard rows > 0, cols > 0 else { return nil }
        let cacheKey = "\(rows)x\(cols)x\(salt)"
        cacheLock.lock()
        if let cached = splatCache[cacheKey] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()
        let variantCount = min(3, max(1, tileCount))
        var pick = Array(repeating: 0, count: rows * cols)
        for row in 0..<rows {
            for col in 0..<cols {
                let idx = row * cols + col
                pick[idx] = cellVariant(row: row, col: col, salt: salt, variantCount: variantCount)
                if variantCount > 1 {
                    if col > 0, pick[idx] == pick[row * cols + (col - 1)] {
                        pick[idx] = (pick[idx] + 1) % variantCount
                    }
                    if row > 0, pick[idx] == pick[(row - 1) * cols + col] {
                        pick[idx] = (pick[idx] + 1) % variantCount
                    }
                }
            }
        }
        guard let ctx = CGContext(
            data: nil, width: cols, height: rows, bitsPerComponent: 8, bytesPerRow: cols * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let data = ctx.data else { return nil }
        let pixels = data.bindMemory(to: UInt8.self, capacity: rows * cols * 4)
        for row in 0..<rows {
            for col in 0..<cols {
                let which = pick[row * cols + col]
                let i = ((rows - 1 - row) * cols + col) * 4
                pixels[i] = which == 0 ? 255 : 0
                pixels[i + 1] = which == 1 ? 255 : 0
                pixels[i + 2] = which == 2 ? 255 : 0
                pixels[i + 3] = 255
            }
        }
        guard let cg = ctx.makeImage() else { return nil }
        let image = NSImage(cgImage: cg, size: NSSize(width: cols, height: rows))
        cacheLock.lock()
        splatCache[cacheKey] = image
        cacheLock.unlock()
        return image
    }

    private static func cellVariant(row: Int, col: Int, salt: Int, variantCount: Int) -> Int {
        var n = UInt32(truncatingIfNeeded: row) &* 374761393
        n &+= UInt32(truncatingIfNeeded: col) &* 668265263
        n &+= UInt32(truncatingIfNeeded: salt) &* 1440671
        n = (n ^ (n >> 13)) &* 1274126177
        return Int(n % UInt32(max(1, variantCount)))
    }

    /// Podzemni pod, složen jednom. Ne računa se pri otvaranju scene.
    static func undergroundFloorImage() -> NSImage {
        cacheLock.lock()
        if let undergroundFloorCache {
            cacheLock.unlock()
            return undergroundFloorCache
        }
        cacheLock.unlock()
        let image = bakedField(cells: 64, scale: 16, tiles: underground.map { [$0] } ?? images)
        cacheLock.lock()
        undergroundFloorCache = image
        cacheLock.unlock()
        return image
    }

    /// Mali pregled običnog tla za About.
    static func previewImage() -> NSImage {
        cacheLock.lock()
        if let previewCache {
            cacheLock.unlock()
            return previewCache
        }
        cacheLock.unlock()
        let image = bakedField(cells: 8, scale: 64, tiles: images)
        cacheLock.lock()
        previewCache = image
        cacheLock.unlock()
        return image
    }

    private static func bakedField(cells: Int, scale: Int, tiles: [CGImage]) -> NSImage {
        let side = cells * scale
        guard let ctx = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return NSImage(size: NSSize(width: 8, height: 8))
        }
        paint(in: ctx, rows: cells, cols: cells, scale: scale, tiles: tiles)
        guard let cg = ctx.makeImage() else {
            return NSImage(size: NSSize(width: 8, height: 8))
        }
        return NSImage(cgImage: cg, size: NSSize(width: side, height: side))
    }

    private static func stampHeight(_ height: CGImage, into ctx: CGContext, x: Int, tileW: Int, tileH: Int) {
        guard let data = ctx.data else { return }
        let w = tileW * max(1, images.count)
        let pixels = data.bindMemory(to: UInt8.self, capacity: w * tileH * 4)
        guard let hctx = CGContext(
            data: nil, width: tileW, height: tileH, bitsPerComponent: 8, bytesPerRow: tileW * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return }
        hctx.draw(height, in: CGRect(x: 0, y: 0, width: tileW, height: tileH))
        guard let raw = hctx.data else { return }
        let src = raw.bindMemory(to: UInt8.self, capacity: tileW * tileH * 4)
        for y in 0..<tileH {
            for px in 0..<tileW {
                let s = (y * tileW + px) * 4
                let d = (y * w + x + px) * 4
                pixels[d + 3] = src[s]
            }
        }
    }

    private static func discoverGroundAssets() -> [SurfaceAsset] {
        guard let dir = resolveGroundDirectoryURL() else {
            return [SurfaceAsset(colorStem: "ground_Color", displacementStem: nil)]
        }
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else {
            return [SurfaceAsset(colorStem: "ground_Color", displacementStem: nil)]
        }
        let colorFiles = files.filter { name in
            let lower = name.lowercased()
            guard lower.hasSuffix(".jpg") || lower.hasSuffix(".jpeg") else { return false }
            return lower.contains("_color") || lower == "ground_color.jpg"
        }.sorted()
        let stems = colorFiles.map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent }
        if stems.isEmpty {
            return [SurfaceAsset(colorStem: "ground_Color", displacementStem: nil)]
        }
        return stems.prefix(3).map { stem in
            let disp = displacementStem(forColorStem: stem, in: files)
            return SurfaceAsset(colorStem: stem, displacementStem: disp)
        }
    }

    private static func displacementStem(forColorStem stem: String, in files: [String]) -> String? {
        let candidate = stem.replacingOccurrences(of: "_Color", with: "_Displacement")
        let stems = Set(files.map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent })
        if stems.contains(candidate) { return candidate }
        return nil
    }

    private static func resolveGroundDirectoryURL() -> URL? {
        let bundle = Bundle.main
        for sub in groundFolders {
            if let url = bundle.url(forResource: "ground_Color", withExtension: "jpg", subdirectory: sub) {
                return url.deletingLastPathComponent()
            }
        }
        for sub in groundFolders {
            if let root = bundle.resourceURL?.appendingPathComponent(sub),
               FileManager.default.fileExists(atPath: root.path) {
                return root
            }
        }
        return nil
    }

    private static func loadGround(_ name: String) -> CGImage? {
        load(name, folders: groundFolders.map { Optional($0) } + [nil])
    }

    private static func load(_ name: String, folders: [String?]) -> CGImage? {
        for folder in folders {
            let url = folder == nil
                ? Bundle.main.url(forResource: name, withExtension: "jpg")
                : Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: folder)
            if let url, let img = NSImage(contentsOf: url),
               let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                return cg
            }
        }
        return nil
    }

    /// Puna zemlja. Svaki komad dobiva nasumičan pomak i okret, pa se uzorak ne ponavlja.
    static func paint(in ctx: CGContext, rows: Int, cols: Int, scale: Int, tiles: [CGImage]) {
        guard rows > 0, cols > 0 else { return }
        let width = cols * scale
        let height = rows * scale
        ctx.setFillColor(red: 0.42, green: 0.30, blue: 0.18, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard !tiles.isEmpty, let data = ctx.data else { return }
        let layerCount = min(tiles.count, 3)
        let samples = tiles.prefix(layerCount).map { ImageSample($0) }
        let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let gx = Float(x) / Float(scale)
                let gy = Float(y) / Float(scale)
                let col = min(cols - 1, max(0, Int(gx)))
                let row = min(rows - 1, max(0, Int(gy)))
                let variant = cellVariant(row: row, col: col, salt: 1, variantCount: layerCount)
                var rgb = SIMD3<Float>(0, 0, 0)
                if layerCount == 1 {
                    rgb = stochastic(samples[0], u: gx * 0.22, v: gy * 0.22)
                } else {
                    var total: Float = 0
                    for i in 0..<layerCount {
                        let weight: Float = i == variant ? 0.72 : 0.28 / Float(max(1, layerCount - 1))
                        rgb += stochastic(samples[i], u: gx * 0.22, v: gy * 0.22) * weight
                        total += weight
                    }
                    if total > 0 { rgb /= total }
                }
                let macro = fbm(gx * 0.012, gy * 0.012)
                rgb *= 0.80 + macro * 0.34
                let i = (y * width + x) * 4
                pixels[i] = UInt8(min(255, max(0, rgb.x * 255)))
                pixels[i + 1] = UInt8(min(255, max(0, rgb.y * 255)))
                pixels[i + 2] = UInt8(min(255, max(0, rgb.z * 255)))
                pixels[i + 3] = 255
            }
        }
    }

    private static func stochastic(_ sample: ImageSample, u: Float, v: Float) -> SIMD3<Float> {
        let skewedX = u + v * 0.5
        let skewedY = v * 0.8660254
        let cellX = floor(skewedX)
        let cellY = floor(skewedY)
        let fx = skewedX - cellX
        let fy = skewedY - cellY
        let v1: (Float, Float)
        let v2: (Float, Float)
        let v3: (Float, Float)
        var w1: Float
        var w2: Float
        var w3: Float
        if fx + fy < 1 {
            v1 = (cellX, cellY)
            v2 = (cellX + 1, cellY)
            v3 = (cellX, cellY + 1)
            w1 = 1 - fx - fy
            w2 = fx
            w3 = fy
        } else {
            v1 = (cellX + 1, cellY + 1)
            v2 = (cellX + 1, cellY)
            v3 = (cellX, cellY + 1)
            w1 = fx + fy - 1
            w2 = 1 - fy
            w3 = 1 - fx
        }
        w1 = pow(max(w1, 0), 3)
        w2 = pow(max(w2, 0), 3)
        w3 = pow(max(w3, 0), 3)
        let sum = max(w1 + w2 + w3, 0.0001)
        let c1 = sampleAtVertex(sample, u: u, v: v, vertex: v1)
        let c2 = sampleAtVertex(sample, u: u, v: v, vertex: v2)
        let c3 = sampleAtVertex(sample, u: u, v: v, vertex: v3)
        return (c1 * w1 + c2 * w2 + c3 * w3) / sum
    }

    private static func sampleAtVertex(_ sample: ImageSample, u: Float, v: Float, vertex: (Float, Float)) -> SIMD3<Float> {
        let angle = hash(vertex.0, vertex.1) * Float.pi * 2
        let turned = rot(u, v, angle)
        let offsetU = hash(vertex.0 + 19.7, vertex.1 + 7.3)
        let offsetV = hash(vertex.0 + 3.1, vertex.1 + 11.4)
        return sample.sample((turned.0 + offsetU, turned.1 + offsetV))
    }

    private static func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let t = min(1, max(0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    private static func rot(_ u: Float, _ v: Float, _ angle: Float) -> (Float, Float) {
        let c = cos(angle)
        let s = sin(angle)
        return (c * u - s * v, s * u + c * v)
    }

    private static func fbm(_ x: Float, _ y: Float) -> Float {
        noise(x, y) * 0.55 + noise(x * 2.13 + 4, y * 2.13) * 0.3 + noise(x * 4.27, y * 4.27 + 9) * 0.15
    }

    private static func noise(_ x: Float, _ y: Float) -> Float {
        let ix = floor(x)
        let iy = floor(y)
        let fx = x - ix
        let fy = y - iy
        let ux = fx * fx * (3 - 2 * fx)
        let uy = fy * fy * (3 - 2 * fy)
        let a = hash(ix, iy)
        let b = hash(ix + 1, iy)
        let c = hash(ix, iy + 1)
        let d = hash(ix + 1, iy + 1)
        return a + (b - a) * ux + (c - a) * uy + (a - b - c + d) * ux * uy
    }

    private static func hash(_ x: Float, _ y: Float) -> Float {
        let n = sin(x * 127.1 + y * 311.7) * 43758.5453
        return n - floor(n)
    }
}

private struct ImageSample {
    let pixels: [UInt8]
    let width: Int
    let height: Int

    init(_ image: CGImage) {
        let w = image.width
        let h = image.height
        var buffer = [UInt8](repeating: 0, count: w * h * 4)
        buffer.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(
                data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        pixels = buffer
        width = w
        height = h
    }

    func sample(_ uv: (Float, Float)) -> SIMD3<Float> {
        guard width > 0, height > 0 else { return SIMD3(0.4, 0.3, 0.18) }
        let u = uv.0 - floor(uv.0)
        let v = uv.1 - floor(uv.1)
        let x = u * Float(width - 1)
        let y = v * Float(height - 1)
        let x0 = Int(x)
        let y0 = Int(y)
        let x1 = min(width - 1, x0 + 1)
        let y1 = min(height - 1, y0 + 1)
        let tx = x - Float(x0)
        let ty = y - Float(y0)
        let c00 = rgb(x0, y0)
        let c10 = rgb(x1, y0)
        let c01 = rgb(x0, y1)
        let c11 = rgb(x1, y1)
        let top = c00 + (c10 - c00) * tx
        let bottom = c01 + (c11 - c01) * tx
        return top + (bottom - top) * ty
    }

    private func rgb(_ x: Int, _ y: Int) -> SIMD3<Float> {
        let i = (y * width + x) * 4
        return SIMD3(Float(pixels[i]) / 255, Float(pixels[i + 1]) / 255, Float(pixels[i + 2]) / 255)
    }
}
