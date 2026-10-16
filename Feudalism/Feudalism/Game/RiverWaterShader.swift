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
    var pad: Float = 0
}

final class WaterPack: NSObject {
    var uniforms = WaterUniforms(mapOrigin: .zero, mapSize: SIMD2(200, 200), quality: 1)
}

enum RiverWaterShader {
    static let program: SCNProgram = make(vertex: "feudalismRiverVertex", fragment: "feudalismRiverFragment")
    static let seaProgram: SCNProgram = make(vertex: "feudalismSeaVertex", fragment: "feudalismSeaFragment")
    static let seaFloorProgram: SCNProgram = makeFloor()

    /// Zajednička teal boja volumena (ispuna / fallback).
    static let volumeTeal = NSColor(calibratedRed: 0.04, green: 0.42, blue: 0.50, alpha: 0.85)

    private static let waterBindingName = "water"
    private static var cachedNormalMap: NSImage?
    private static var cachedDepthKey: String = ""
    private static var cachedDepthImage: NSImage?

    private static func make(vertex: String, fragment: String) -> SCNProgram {
        let program = SCNProgram()
        program.vertexFunctionName = vertex
        program.fragmentFunctionName = fragment
        program.isOpaque = false
        program.handleBinding(ofBufferNamed: waterBindingName, frequency: .perNode) { buffer, _, shadable, _ in
            let pack = (shadable as? SCNMaterial)?.value(forKey: "waterPack") as? WaterPack
            var uniforms = pack?.uniforms ?? WaterUniforms(mapOrigin: .zero, mapSize: SIMD2(200, 200), quality: 1)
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

    /// Površina mora na mapi — Metal (valovi + fresnel + depth + normal).
    static func applySeaSurface(to mat: SCNMaterial, gameMap: GameMap? = nil) {
        apply(
            to: mat,
            program: seaProgram,
            fallback: NSColor(calibratedRed: 0.04, green: 0.42, blue: 0.50, alpha: 0.40),
            transparency: 0.42,
            gameMap: gameMap
        )
    }

    /// Rijeka (isti Metal prolaz, blaži valovi).
    static func applyRiverSurface(to mat: SCNMaterial, gameMap: GameMap? = nil) {
        apply(
            to: mat,
            program: program,
            fallback: NSColor(calibratedRed: 0.25, green: 0.65, blue: 0.72, alpha: 0.40),
            transparency: 0.38,
            gameMap: gameMap
        )
    }

    /// ObjectPreview / katalog.
    static func applySeaSurfaceWaves(to mat: SCNMaterial) {
        applySeaSurface(to: mat, gameMap: nil)
    }

    private static func apply(
        to mat: SCNMaterial,
        program: SCNProgram,
        fallback: NSColor,
        transparency: CGFloat,
        gameMap: GameMap?
    ) {
        let rows = max(2, gameMap?.rows ?? 64)
        let cols = max(2, gameMap?.cols ?? 64)
        let width = Float(gameMap.map { MapScale.worldWidth(cols: $0.cols) } ?? CGFloat(cols))
        let height = Float(gameMap.map { MapScale.worldHeight(rows: $0.rows) } ?? CGFloat(rows))

        let pack = WaterPack()
        pack.uniforms = WaterUniforms(
            mapOrigin: SIMD2(-width * 0.5, -height * 0.5),
            mapSize: SIMD2(width, height),
            quality: currentWaterQuality()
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

        let depthProp = SCNMaterialProperty(contents: seaDepthMap(gameMap: gameMap, rows: rows, cols: cols))
        depthProp.magnificationFilter = .linear
        depthProp.minificationFilter = .linear
        depthProp.mipFilter = .none
        depthProp.wrapS = .clamp
        depthProp.wrapT = .clamp
        mat.setValue(depthProp, forKey: "depthMap")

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

    // MARK: - Depth mapa (R = more 0..1)

    /// Grayscale: 1 = more / duboko, 0 = kopno. Soft rub prema obali.
    static func seaDepthMap(gameMap: GameMap?, rows: Int, cols: Int) -> NSImage {
        let key = "\(rows)_\(cols)_\(gameMap?.placementsVersionHint ?? -1)"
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

        if let map = gameMap {
            var sea = [Bool](repeating: false, count: w * h)
            var seaCount = 0
            for r in 0..<h {
                for c in 0..<w {
                    let on = SeaBasin.isSea(map, row: r, col: c)
                    sea[r * w + c] = on
                    if on { seaCount += 1 }
                }
            }
            if seaCount == 0 {
                // Poligonsko more bez .more ćelija — jednolika dubina.
                fillUniform(map.seaPolygons.isEmpty ? 0 : 200)
            } else {
                for r in 0..<h {
                    for c in 0..<w {
                        let i = r * w + c
                        guard sea[i] else {
                            bytes[i * 4] = 0
                            bytes[i * 4 + 1] = 0
                            bytes[i * 4 + 2] = 0
                            bytes[i * 4 + 3] = 255
                            continue
                        }
                        var minDist = 4
                        outer: for rad in 1...4 {
                            for dr in -rad...rad {
                                for dc in -rad...rad {
                                    guard max(abs(dr), abs(dc)) == rad else { continue }
                                    let rr = r + dr, cc = c + dc
                                    if rr < 0 || cc < 0 || rr >= h || cc >= w || !sea[rr * w + cc] {
                                        minDist = rad
                                        break outer
                                    }
                                }
                            }
                        }
                        let t = Float(minDist) / 4.0
                        let d = 0.45 + 0.55 * t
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
    /// Jeftin hint za cache depth mape (broj more ćelija + polygona).
    var placementsVersionHint: Int {
        let seas = cells.values.reduce(0) { $0 + ($1.povrsina == .more ? 1 : 0) }
        return seas &+ seaPolygons.count &* 17
    }
}

private final class RiverWaterShaderLog: NSObject, SCNProgramDelegate {
    static let shared = RiverWaterShaderLog()

    func program(_ program: SCNProgram, handleError error: Error) {
        print("Voda (Metal): \(error.localizedDescription)")
    }
}
