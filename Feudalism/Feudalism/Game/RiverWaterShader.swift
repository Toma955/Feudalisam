//
//  RiverWaterShader.swift
//  Feudalism
//
//  Metal shader za vodu (RiverWater.metal):
//  - feudalismSeaVertex / feudalismSeaFragment  → more (plavo, prozirno, valovi)
//  - feudalismRiverVertex / feudalismRiverFragment → rijeka
//  Depth mapa (more po karti) + tileable normal mapa — iz WaterRenderer pristupa, preko SCNProgram.
//

import SceneKit
import AppKit
import simd

struct WaterUniforms {
    var mapOrigin: SIMD2<Float>
    var mapSize: SIMD2<Float>
    /// 0 Eco, 1 Standard (normal), 2 Power (red) — bez planarne refleksije za sada.
    var quality: Float
    /// 0 rijeka, 1 more, 2 močvara, 3 jezero.
    var kind: Float = 0
    /// Smjer toka (XZ) za rijeku; zero = mirno / auto.
    var flowDir: SIMD2<Float> = .zero
}

enum WaterSurfaceKind: Float {
    case river = 0
    case sea = 1
    case swamp = 2
    case lake = 3
    /// Kompatibilnost.
    static var riverLake: WaterSurfaceKind { .river }
}

final class WaterPack: NSObject {
    var uniforms = WaterUniforms(mapOrigin: .zero, mapSize: SIMD2(200, 200), quality: 1, kind: 0, flowDir: .zero)
}

enum RiverWaterShader {
    static let program: SCNProgram = make(vertex: "feudalismRiverVertex", fragment: "feudalismRiverFragment")
    static let seaProgram: SCNProgram = make(vertex: "feudalismSeaVertex", fragment: "feudalismSeaFragment")
    static let seaFloorProgram: SCNProgram = makeFloor()

    /// Volumen mora (tamnoplavo).
    static let volumeSea = NSColor(calibratedRed: 0.03, green: 0.18, blue: 0.36, alpha: 0.88)
    /// Volumen rijeke / jezera (mokri mulj uz obalu).
    static let volumeRiver = NSColor(calibratedRed: 0.28, green: 0.32, blue: 0.24, alpha: 0.92)
    /// Volumen močvare (tamni mokri mulj).
    static let volumeSwamp = NSColor(calibratedRed: 0.20, green: 0.24, blue: 0.14, alpha: 0.95)
    @available(*, deprecated, renamed: "volumeSea")
    static let volumeTeal = volumeSea

    private static let waterBindingName = "water"
    private static var cachedNormalMap: NSImage?
    private static var cachedDepthKey: String = ""
    private static var cachedDepthImage: NSImage?
    private static var cachedFlowKey: String = ""
    private static var cachedFlowImage: NSImage?
    private static var cachedNeutralFlow: NSImage?
    private static var cachedMouthKey: String = ""
    private static var cachedMouthImage: NSImage?
    private static var cachedNeutralMouth: NSImage?

    private static func make(vertex: String, fragment: String) -> SCNProgram {
        let program = SCNProgram()
        program.vertexFunctionName = vertex
        program.fragmentFunctionName = fragment
        program.isOpaque = false
        program.handleBinding(ofBufferNamed: waterBindingName, frequency: .perNode) { buffer, _, shadable, _ in
            let pack = (shadable as? SCNMaterial)?.value(forKey: "waterPack") as? WaterPack
            var uniforms = pack?.uniforms ?? WaterUniforms(mapOrigin: .zero, mapSize: SIMD2(200, 200), quality: 1, kind: 0, flowDir: .zero)
            uniforms.quality = Self.currentWaterQuality()
            buffer.writeBytes(&uniforms, count: MemoryLayout<WaterUniforms>.stride)
        }
        program.delegate = RiverWaterShaderLog.shared
        return program
    }

    private static func makeFloor() -> SCNProgram {
        let program = SCNProgram()
        program.vertexFunctionName = "feudalismSeaFloorVertex"
        program.fragmentFunctionName = "feudalismSeaFloorFragment"
        program.isOpaque = true
        program.delegate = RiverWaterShaderLog.shared
        return program
    }

    /// Dno mora: stijena + podvodni tint + caustics (sunce kroz vodu).
    static func applySeaFloor(to mat: SCNMaterial) {
        let colorContents = mat.diffuse.contents
            ?? NSColor(calibratedRed: 0.35, green: 0.38, blue: 0.36, alpha: 1)
        mat.program = seaFloorProgram
        let colorProp = SCNMaterialProperty(contents: colorContents)
        colorProp.wrapS = .repeat
        colorProp.wrapT = .repeat
        colorProp.magnificationFilter = .linear
        colorProp.minificationFilter = .linear
        colorProp.mipFilter = .linear
        mat.setValue(colorProp, forKey: "colorMap")
        mat.lightingModel = .constant
        mat.isDoubleSided = true
        mat.writesToDepthBuffer = true
        mat.readsFromDepthBuffer = true
        mat.blendMode = .alpha
        mat.transparency = 1
        mat.diffuse.contents = colorContents
    }

    /// Površina mora — tamnoplavo + veliki valovi.
    static func applySeaSurface(to mat: SCNMaterial, gameMap: GameMap? = nil) {
        apply(
            to: mat,
            program: seaProgram,
            kind: .sea,
            fallback: NSColor(calibratedRed: 0.03, green: 0.20, blue: 0.40, alpha: 0.45),
            transparency: 0.40,
            gameMap: gameMap
        )
    }

    /// Rijeka — mutnija riječna voda, tok u smjeru korita.
    static func applyRiverSurface(to mat: SCNMaterial, gameMap: GameMap? = nil, flowDir: SIMD2<Float> = SIMD2(1, 0)) {
        apply(
            to: mat,
            program: program,
            kind: .river,
            fallback: NSColor(calibratedRed: 0.22, green: 0.42, blue: 0.40, alpha: 0.55),
            transparency: 0.28,
            gameMap: gameMap,
            flowDir: flowDir
        )
    }

    /// Jezero — mirnije, malo dublje od rijeke.
    static func applyLakeSurface(to mat: SCNMaterial, gameMap: GameMap? = nil) {
        apply(
            to: mat,
            program: program,
            kind: .lake,
            fallback: NSColor(calibratedRed: 0.16, green: 0.38, blue: 0.42, alpha: 0.52),
            transparency: 0.30,
            gameMap: gameMap,
            flowDir: .zero
        )
    }

    /// Močvara — statična, zelenija i mutnija plitka voda.
    static func applySwampSurface(to mat: SCNMaterial, gameMap: GameMap? = nil) {
        apply(
            to: mat,
            program: program,
            kind: .swamp,
            fallback: NSColor(calibratedRed: 0.14, green: 0.34, blue: 0.10, alpha: 0.86),
            transparency: 0.62,
            gameMap: gameMap,
            flowDir: .zero
        )
    }

    /// ObjectPreview / katalog.
    static func applySeaSurfaceWaves(to mat: SCNMaterial) {
        applySeaSurface(to: mat, gameMap: nil)
    }

    private static func apply(
        to mat: SCNMaterial,
        program: SCNProgram,
        kind: WaterSurfaceKind,
        fallback: NSColor,
        transparency: CGFloat,
        gameMap: GameMap?,
        flowDir: SIMD2<Float> = .zero
    ) {
        let rows = max(2, gameMap?.rows ?? 64)
        let cols = max(2, gameMap?.cols ?? 64)
        let width = Float(gameMap.map { MapScale.worldWidth(cols: $0.cols) } ?? CGFloat(cols))
        let height = Float(gameMap.map { MapScale.worldHeight(rows: $0.rows) } ?? CGFloat(rows))

        var flow = flowDir
        let fl = simd_length(flow)
        if fl > 1e-4 { flow /= fl }

        let pack = WaterPack()
        pack.uniforms = WaterUniforms(
            mapOrigin: SIMD2(-width * 0.5, -height * 0.5),
            mapSize: SIMD2(width, height),
            quality: currentWaterQuality(),
            kind: kind.rawValue,
            flowDir: flow
        )

        mat.program = program
        mat.setValue(pack, forKey: "waterPack")

        let normalProp = SCNMaterialProperty(contents: waveNormalMap())
        normalProp.magnificationFilter = .linear
        normalProp.minificationFilter = .linear
        normalProp.mipFilter = .linear
        normalProp.wrapS = .repeat
        normalProp.wrapT = .repeat
        // Linear (ne sRGB) — inače SceneKit krivo interpretira normale.
        normalProp.textureComponents = .all
        mat.setValue(normalProp, forKey: "normalMap")

        let depthProp = SCNMaterialProperty(contents: waterDepthMap(gameMap: gameMap, rows: rows, cols: cols, kind: kind))
        depthProp.magnificationFilter = .linear
        depthProp.minificationFilter = .linear
        depthProp.mipFilter = .none
        depthProp.wrapS = .clamp
        depthProp.wrapT = .clamp
        mat.setValue(depthProp, forKey: "depthMap")

        let flowProp = SCNMaterialProperty(contents: waterFlowMap(gameMap: gameMap, rows: rows, cols: cols, kind: kind, flowDir: flow))
        flowProp.magnificationFilter = .linear
        flowProp.minificationFilter = .linear
        flowProp.mipFilter = .none
        flowProp.wrapS = .clamp
        flowProp.wrapT = .clamp
        mat.setValue(flowProp, forKey: "flowMap")

        let mouthProp = SCNMaterialProperty(contents: waterMouthMap(gameMap: gameMap, rows: rows, cols: cols))
        mouthProp.magnificationFilter = .linear
        mouthProp.minificationFilter = .linear
        mouthProp.mipFilter = .none
        mouthProp.wrapS = .clamp
        mouthProp.wrapT = .clamp
        mat.setValue(mouthProp, forKey: "mouthMap")

        // Jednostrano — rub plohe ne crta plavu crtu na boku kad kamera gleda odozgo/sa strane.
        mat.isDoubleSided = false
        mat.cullMode = .back
        mat.blendMode = .alpha
        mat.transparencyMode = .singleLayer
        mat.writesToDepthBuffer = false
        mat.readsFromDepthBuffer = true
        mat.lightingModel = .constant
        mat.diffuse.contents = fallback
        mat.transparency = transparency
    }

    /// Eco = 0, Standard = 1, Power (red) = 2.
    private static func currentWaterQuality() -> Float {
        let raw = UserDefaults.standard.string(forKey: "Feudalism.islandPowerMode") ?? IslandPowerMode.eco.rawValue
        switch IslandPowerMode(rawValue: raw) ?? .eco {
        case .eco: return 0
        case .normal: return 1
        case .red: return 2
        }
    }

    // MARK: - Depth mapa (R = voda 0..1)

    /// Grayscale: 1 = voda / duboko, 0 = kopno. Soft rub prema obali.
    static func waterDepthMap(gameMap: GameMap?, rows: Int, cols: Int, kind: WaterSurfaceKind) -> NSImage {
        let key = "\(rows)_\(cols)_\(Int(kind.rawValue))_\(gameMap?.placementsVersionHint ?? -1)"
        if key == cachedDepthKey, let cached = cachedDepthImage { return cached }

        let w = max(2, cols)
        let h = max(2, rows)
        var bytes = [UInt8](repeating: 0, count: w * h * 4)

        func fillUniform(_ value: UInt8) {
            for i in 0..<(w * h) {
                bytes[i * 4] = value
                bytes[i * 4 + 1] = value
                bytes[i * 4 + 2] = value
                bytes[i * 4 + 3] = 255
            }
        }

        func isWaterCell(_ map: GameMap, row: Int, col: Int) -> Bool {
            guard let pov = map.cell(row: row, col: col)?.povrsina else { return false }
            switch kind {
            // Ušće: rijeka i more su spojena voda, inače depth mapa crta obalu na spoju.
            case .sea: return pov == .more || pov == .voda
            case .river, .lake: return pov == .voda || pov == .more
            case .swamp: return pov == .mocvara
            }
        }

        if let map = gameMap {
            var wet = [Bool](repeating: false, count: w * h)
            var wetCount = 0
            for r in 0..<h {
                for c in 0..<w {
                    let on = isWaterCell(map, row: r, col: c)
                    wet[r * w + c] = on
                    if on { wetCount += 1 }
                }
            }
            if wetCount == 0 {
                if kind == .sea {
                    fillUniform(map.seaPolygons.isEmpty ? 0 : 200)
                } else {
                    fillUniform(180)
                }
            } else {
                for r in 0..<h {
                    for c in 0..<w {
                        let i = r * w + c
                        guard wet[i] else {
                            bytes[i * 4] = 0
                            bytes[i * 4 + 1] = 0
                            bytes[i * 4 + 2] = 0
                            bytes[i * 4 + 3] = 255
                            continue
                        }
                        let search = kind == .lake ? 12 : 4
                        var minDist = search
                        var hitShore = false
                        outer: for rad in 1...search {
                            for dr in -rad...rad {
                                for dc in -rad...rad {
                                    guard max(abs(dr), abs(dc)) == rad else { continue }
                                    let rr = r + dr, cc = c + dc
                                    // Jezero i močvara: rub mape je presjek korita, ne plitka obala.
                                    if (kind == .lake || kind == .swamp), rr < 0 || cc < 0 || rr >= h || cc >= w { continue }
                                    if rr < 0 || cc < 0 || rr >= h || cc >= w || !wet[rr * w + cc] {
                                        minDist = rad
                                        hitShore = true
                                        break outer
                                    }
                                }
                            }
                        }
                        if (kind == .lake || kind == .swamp), !hitShore { minDist = search }
                        let t = Float(minDist) / Float(search)
                        // More ostaje. Rijeka/močvara: plitka obala, dublji kanal. Jezero dublje u sredini.
                        let d: Float
                        if kind == .sea {
                            d = 0.45 + 0.55 * t
                        } else if kind == .swamp {
                            d = 0.22 + 0.46 * t
                        } else if kind == .lake {
                            let s = t * t * (3 - 2 * t)
                            d = 0.10 + 0.86 * s
                        } else {
                            d = 0.12 + 0.70 * t
                        }
                        let v = UInt8(min(255, max(0, Int((d * 255).rounded()))))
                        bytes[i * 4] = v
                        bytes[i * 4 + 1] = v
                        bytes[i * 4 + 2] = v
                        bytes[i * 4 + 3] = 255
                    }
                }
            }
        } else {
            fillUniform(200)
        }

        let image = rgbaImage(width: w, height: h, bytes: bytes)
        cachedDepthKey = key
        cachedDepthImage = image
        return image
    }

    /// Kompatibilnost: more depth mapa.
    static func seaDepthMap(gameMap: GameMap?, rows: Int, cols: Int) -> NSImage {
        waterDepthMap(gameMap: gameMap, rows: rows, cols: cols, kind: .sea)
    }

    /// RG = smjer toka (0.5 = mirno). Rijeka: lokalni tok od izvora prema moru.
    static func waterFlowMap(gameMap: GameMap?, rows: Int, cols: Int, kind: WaterSurfaceKind, flowDir: SIMD2<Float>) -> NSImage {
        if kind != .river {
            return neutralFlowMap()
        }
        let key = "\(rows)_\(cols)_\(gameMap?.placementsVersionHint ?? -1)_\(flowDir.x)_\(flowDir.y)"
        if key == cachedFlowKey, let cached = cachedFlowImage { return cached }

        let w = max(2, cols)
        let h = max(2, rows)
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let classes = gameMap.map { InlandWater.classifyVodaCells(gameMap: $0) } ?? [:]
        var fallback = flowDir
        let fl = simd_length(fallback)
        if fl > 1e-4 { fallback /= fl } else { fallback = SIMD2(1, 0) }

        for r in 0..<h {
            for c in 0..<w {
                let i = (r * w + c) * 4
                var fx = fallback.x
                var fy = fallback.y
                if let cls = classes[r * w + c], !cls.isLake, simd_length(cls.flow) > 0.05 {
                    let n = cls.flow / simd_length(cls.flow)
                    fx = n.x
                    fy = n.y
                } else if gameMap?.cell(row: r, col: c)?.povrsina != .voda {
                    fx = 0
                    fy = 0
                }
                bytes[i] = UInt8(min(255, max(0, Int(((fx * 0.5 + 0.5) * 255).rounded()))))
                bytes[i + 1] = UInt8(min(255, max(0, Int(((fy * 0.5 + 0.5) * 255).rounded()))))
                bytes[i + 2] = 0
                bytes[i + 3] = 255
            }
        }
        let image = rgbaImage(width: w, height: h, bytes: bytes, linear: true)
        cachedFlowKey = key
        cachedFlowImage = image
        return image
    }

    private static func neutralFlowMap() -> NSImage {
        if let cachedNeutralFlow { return cachedNeutralFlow }
        let bytes: [UInt8] = [128, 128, 0, 255]
        let image = rgbaImage(width: 1, height: 1, bytes: bytes, linear: true)
        cachedNeutralFlow = image
        return image
    }

    /// R = utjecaj ušća 0..1, G/B = tok rijeke produžen u more (0.5 = mirno).
    static func waterMouthMap(gameMap: GameMap?, rows: Int, cols: Int) -> NSImage {
        guard let map = gameMap else { return neutralMouthMap() }
        let key = "\(rows)_\(cols)_\(map.placementsVersionHint)"
        if key == cachedMouthKey, let cached = cachedMouthImage { return cached }

        let w = max(2, cols)
        let h = max(2, rows)
        let n = w * h
        var bytes = [UInt8](repeating: 0, count: n * 4)
        var influence = [Float](repeating: 0, count: n)
        var flowX = [Float](repeating: 0, count: n)
        var flowY = [Float](repeating: 0, count: n)
        var riverDist = [Int](repeating: Int.max / 4, count: n)
        var seaDist = [Int](repeating: Int.max / 4, count: n)

        func idx(_ r: Int, _ c: Int) -> Int { r * w + c }
        func surface(_ r: Int, _ c: Int) -> PovrsinaType? {
            guard r >= 0, c >= 0, r < h, c < w else { return nil }
            return map.cell(row: r, col: c)?.povrsina
        }

        let classes = InlandWater.classifyVodaCells(gameMap: map)
        var riverQueue: [(Int, Int)] = []
        var seaQueue: [(Int, Int)] = []
        for r in 0..<h {
            for c in 0..<w {
                guard surface(r, c) == .voda else { continue }
                var touchesSea = false
                var sx: Float = 0, sy: Float = 0
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    if surface(r + dr, c + dc) == .more {
                        touchesSea = true
                        sx += Float(dc)
                        sy += Float(dr)
                    }
                }
                guard touchesSea else { continue }
                let i = idx(r, c)
                riverDist[i] = 0
                riverQueue.append((r, c))
                if let cls = classes[i], !cls.isLake, simd_length(cls.flow) > 0.05 {
                    let f = cls.flow / simd_length(cls.flow)
                    flowX[i] = f.x
                    flowY[i] = f.y
                } else {
                    let len = hypot(sx, sy)
                    if len > 1e-4 {
                        flowX[i] = sx / len
                        flowY[i] = sy / len
                    } else {
                        flowX[i] = 1
                    }
                }
            }
        }

        var head = 0
        while head < riverQueue.count {
            let (r, c) = riverQueue[head]
            head += 1
            let d = riverDist[idx(r, c)]
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = r + dr, cc = c + dc
                guard surface(rr, cc) == .voda else { continue }
                let ii = idx(rr, cc)
                guard riverDist[ii] > d + 1 else { continue }
                riverDist[ii] = d + 1
                flowX[ii] = flowX[idx(r, c)]
                flowY[ii] = flowY[idx(r, c)]
                if let cls = classes[ii], !cls.isLake, simd_length(cls.flow) > 0.05 {
                    let f = cls.flow / simd_length(cls.flow)
                    flowX[ii] = f.x
                    flowY[ii] = f.y
                }
                riverQueue.append((rr, cc))
            }
        }

        for r in 0..<h {
            for c in 0..<w {
                guard surface(r, c) == .more else { continue }
                var fromRiver = false
                var fx: Float = 0, fy: Float = 0
                var hits = 0
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    let rr = r + dr, cc = c + dc
                    guard surface(rr, cc) == .voda, riverDist[idx(rr, cc)] == 0 else { continue }
                    fromRiver = true
                    fx += flowX[idx(rr, cc)]
                    fy += flowY[idx(rr, cc)]
                    hits += 1
                }
                guard fromRiver else { continue }
                let i = idx(r, c)
                seaDist[i] = 0
                if hits > 0 {
                    let len = hypot(fx, fy)
                    if len > 1e-4 {
                        flowX[i] = fx / len
                        flowY[i] = fy / len
                    }
                }
                seaQueue.append((r, c))
            }
        }

        head = 0
        while head < seaQueue.count {
            let (r, c) = seaQueue[head]
            head += 1
            let i = idx(r, c)
            let d = seaDist[i]
            guard d < 8 else { continue }
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let rr = r + dr, cc = c + dc
                guard surface(rr, cc) == .more else { continue }
                let ii = idx(rr, cc)
                guard seaDist[ii] > d + 1 else { continue }
                seaDist[ii] = d + 1
                flowX[ii] = flowX[i]
                flowY[ii] = flowY[i]
                seaQueue.append((rr, cc))
            }
        }

        func smoothFalloff(_ dist: Int, far: Int) -> Float {
            if dist <= 0 { return 1 }
            if dist >= far { return 0 }
            let t = 1 - Float(dist) / Float(far)
            return t * t * (3 - 2 * t)
        }

        for r in 0..<h {
            for c in 0..<w {
                let i = idx(r, c)
                if surface(r, c) == .voda, riverDist[i] < Int.max / 8 {
                    influence[i] = smoothFalloff(riverDist[i], far: 5)
                } else if surface(r, c) == .more, seaDist[i] < Int.max / 8 {
                    influence[i] = smoothFalloff(seaDist[i], far: 8)
                }
                let inf = influence[i]
                let fx = inf > 0.001 ? flowX[i] : 0
                let fy = inf > 0.001 ? flowY[i] : 0
                bytes[i * 4] = UInt8(min(255, max(0, Int((inf * 255).rounded()))))
                bytes[i * 4 + 1] = UInt8(min(255, max(0, Int(((fx * 0.5 + 0.5) * 255).rounded()))))
                bytes[i * 4 + 2] = UInt8(min(255, max(0, Int(((fy * 0.5 + 0.5) * 255).rounded()))))
                bytes[i * 4 + 3] = 255
            }
        }

        let image = rgbaImage(width: w, height: h, bytes: bytes, linear: true)
        cachedMouthKey = key
        cachedMouthImage = image
        return image
    }

    private static func neutralMouthMap() -> NSImage {
        if let cachedNeutralMouth { return cachedNeutralMouth }
        let bytes: [UInt8] = [0, 128, 128, 255]
        let image = rgbaImage(width: 1, height: 1, bytes: bytes, linear: true)
        cachedNeutralMouth = image
        return image
    }

    // MARK: - Tileable normal mapa valova

    /// Generirana normal mapa (sine bump) — bez vanjskog asseta.
    static func waveNormalMap(size: Int = 256) -> NSImage {
        if let cached = cachedNormalMap { return cached }
        let n = max(64, size)
        var bytes = [UInt8](repeating: 0, count: n * n * 4)
        let inv = 1.0 / Double(n)
        for y in 0..<n {
            for x in 0..<n {
                let u = Double(x) * inv
                let v = Double(y) * inv
                // Visina iz nekoliko frekvencija (tileable: 2π periodi).
                func h(_ uu: Double, _ vv: Double) -> Double {
                    let a = sin(uu * .pi * 2 * 3 + vv * .pi * 2 * 1.2) * 0.45
                    let b = sin(uu * .pi * 2 * -1.7 + vv * .pi * 2 * 4) * 0.30
                    let c = sin(uu * .pi * 2 * 5.5 + vv * .pi * 2 * -3.1) * 0.18
                    return a + b + c
                }
                let eps = inv
                let hx = (h(u + eps, v) - h(u - eps, v)) / (2 * eps)
                let hy = (h(u, v + eps) - h(u, v - eps)) / (2 * eps)
                // Normala u tangent prostoru.
                var nx = -hx * 0.55
                var ny = -hy * 0.55
                var nz = 1.0
                let len = sqrt(nx * nx + ny * ny + nz * nz)
                nx /= len; ny /= len; nz /= len
                let i = (y * n + x) * 4
                bytes[i] = UInt8(min(255, max(0, Int(((nx * 0.5 + 0.5) * 255).rounded()))))
                bytes[i + 1] = UInt8(min(255, max(0, Int(((ny * 0.5 + 0.5) * 255).rounded()))))
                bytes[i + 2] = UInt8(min(255, max(0, Int(((nz * 0.5 + 0.5) * 255).rounded()))))
                bytes[i + 3] = 255
            }
        }
        // linearSRGB — bez sRGB gamma na normalama.
        let image = rgbaImage(width: n, height: n, bytes: bytes, linear: true)
        cachedNormalMap = image
        return image
    }

    private static func rgbaImage(width: Int, height: Int, bytes: [UInt8], linear: Bool = false) -> NSImage {
        let data = Data(bytes)
        let cs: CGColorSpace = {
            if linear, let linearCS = CGColorSpace(name: CGColorSpace.linearSRGB) {
                return linearCS
            }
            return CGColorSpaceCreateDeviceRGB()
        }()
        guard let provider = CGDataProvider(data: data as CFData),
              let cg = CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: width * 4,
                space: cs,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
              ) else {
            return NSImage(size: NSSize(width: width, height: height))
        }
        return NSImage(cgImage: cg, size: NSSize(width: width, height: height))
    }
}

private extension GameMap {
    /// Jeftin hint za cache depth mape (broj vodenih ćelija + polygona).
    var placementsVersionHint: Int {
        let wet = cells.values.reduce(0) {
            $0 + (($1.povrsina == .more || $1.povrsina == .voda || $1.povrsina == .mocvara) ? 1 : 0)
        }
        return wet &+ seaPolygons.count &* 17
    }
}

private final class RiverWaterShaderLog: NSObject, SCNProgramDelegate {
    static let shared = RiverWaterShaderLog()

    func program(_ program: SCNProgram, handleError error: Error) {
        print("Voda (Metal): \(error.localizedDescription)")
    }
}
