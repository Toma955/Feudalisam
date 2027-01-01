//
//  GrassRender.swift
//  Feudalism
//
//  Crtanje uspravnih karata trave: slika vlati, materijal, Metal program i mreža.
//

import AppKit
import SceneKit
import simd

enum GrassRender {
    struct Mesh {
        var positions: [Float] = []
        var normals: [Float] = []
        var uvs: [Float] = []
        var colors: [Float] = []
        var indices: [UInt32] = []

        var isEmpty: Bool { indices.isEmpty }

        mutating func reserveCapacity(_ vertices: Int) {
            positions.reserveCapacity(vertices * 3)
            normals.reserveCapacity(vertices * 3)
            uvs.reserveCapacity(vertices * 2)
            colors.reserveCapacity(vertices * 3)
            indices.reserveCapacity(vertices * 2)
        }
    }

    static func makeGeometry(_ mesh: Mesh) -> SCNGeometry? {
        guard !mesh.isEmpty else { return nil }
        let vertexCount = mesh.positions.count / 3
        let geo = SCNGeometry(
            sources: [
                floatSource(mesh.positions, semantic: .vertex, components: 3, count: vertexCount),
                floatSource(mesh.normals, semantic: .normal, components: 3, count: vertexCount),
                floatSource(mesh.uvs, semantic: .texcoord, components: 2, count: vertexCount),
                floatSource(mesh.colors, semantic: .color, components: 3, count: vertexCount)
            ],
            elements: [SCNGeometryElement(indices: mesh.indices, primitiveType: .triangles)]
        )
        geo.materials = [GrassBladeMaterial.shared]
        return geo
    }

    static func addTuft(
        surface: CellSurface,
        u: CGFloat,
        v: CGFloat,
        salt: UInt32,
        halfW: Float,
        halfH: Float,
        tall: Bool,
        leanOutX: Float,
        leanOutZ: Float,
        mesh: inout Mesh
    ) {
        let point = sampleSurface(surface, u: u, v: v)
        let worldX = Float(point.x) - halfW
        let worldZ = Float(point.z) - halfH
        let baseY = Float(point.height) - 0.012
        let yaw = hash01(salt &+ 5) * Float.pi
        let height = (tall ? 0.26 : 0.18) + hash01(salt &+ 7) * 0.10
        let width = (tall ? 0.34 : 0.32) + hash01(salt &+ 9) * 0.10
        let lean = 0.035 + hash01(salt &+ 13) * 0.07
        let tint = tuftTint(salt)
        // Tri karte: dvije ukrštene i treća pod 60°, da se vlati vide i odozgo i s boka.
        for card in 0..<3 {
            let angle = yaw + Float(card) * (.pi / 3)
            let dirX = cos(angle)
            let dirZ = sin(angle)
            let outLeanX = leanOutX * 0.045 + dirZ * lean
            let outLeanZ = leanOutZ * 0.045 - dirX * lean
            addCard(
                baseX: worldX,
                baseZ: worldZ,
                baseY: baseY,
                dirX: dirX,
                dirZ: dirZ,
                width: width,
                height: height,
                leanX: outLeanX,
                leanZ: outLeanZ,
                flipU: (salt &+ UInt32(card)) & 1 == 1,
                tint: tint,
                mesh: &mesh
            )
        }
    }

    /// Karta u lokalnom prostoru terena: X = map X, Y = −map Z, Z = visina.
    private static func addCard(
        baseX: Float,
        baseZ: Float,
        baseY: Float,
        dirX: Float,
        dirZ: Float,
        width: Float,
        height: Float,
        leanX: Float,
        leanZ: Float,
        flipU: Bool,
        tint: SIMD3<Float>,
        mesh: inout Mesh
    ) {
        let hx = dirX * width * 0.5
        let hz = dirZ * width * 0.5
        // Lokalno: (x, −z, visina). Nagib ide u map XZ, pa u lokalni XY.
        let corners: [(Float, Float, Float)] = [
            (baseX - hx, baseZ - hz, baseY),
            (baseX + hx, baseZ + hz, baseY),
            (baseX + hx + leanX, baseZ + hz + leanZ, baseY + height),
            (baseX - hx + leanX, baseZ - hz + leanZ, baseY + height)
        ]
        let base = UInt32(mesh.positions.count / 3)
        var nx = -dirZ
        var ny: Float = 0.42
        var nz = dirX
        let nlen = max(0.0001, sqrt(nx * nx + ny * ny + nz * nz))
        nx /= nlen
        ny /= nlen
        nz /= nlen
        // Lokalna normala: map X ostaje X, map Z postaje −Y, visina postaje Z.
        let localN = SIMD3<Float>(nx, -nz, ny)
        let u0: Float = flipU ? 1 : 0
        let u1: Float = flipU ? 0 : 1
        let cardUV: [(Float, Float)] = [(u0, 0), (u1, 0), (u1, 1), (u0, 1)]
        for i in 0..<4 {
            let c = corners[i]
            mesh.positions.append(contentsOf: [c.0, -c.1, c.2])
            mesh.normals.append(contentsOf: [localN.x, localN.y, localN.z])
            mesh.uvs.append(contentsOf: [cardUV[i].0, cardUV[i].1])
            let shade = cardUV[i].1 < 0.5 ? Float(0.78) : Float(1.05)
            mesh.colors.append(contentsOf: [tint.x * shade, tint.y * shade, tint.z * shade])
        }
        mesh.indices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
    }

    private static func tuftTint(_ salt: UInt32) -> SIMD3<Float> {
        let pick = hash01(salt &+ 17)
        if pick < 0.34 { return SIMD3(0.78, 0.92, 0.70) }
        if pick < 0.67 { return SIMD3(0.90, 1.00, 0.78) }
        if pick < 0.88 { return SIMD3(1.02, 1.06, 0.82) }
        return SIMD3(0.86, 0.94, 0.68)
    }

    // MARK: - Visina ploče, isto kao mesh terena

    private static func sampleSurface(_ surface: CellSurface, u: CGFloat, v: CGFloat) -> CellSurfacePoint {
        let top = lerp(surface.topLeft, surface.topRight, u)
        let bot = lerp(surface.bottomLeft, surface.bottomRight, u)
        let plane = lerp(top, bot, v)
        let corners = surface.corners
        let pairs = [(0, 1), (1, 2), (2, 3), (3, 0)]
        var height = plane.height
        for (ia, ib) in pairs {
            let a = corners[ia]
            let b = corners[ib]
            if let w = barycentric(
                px: plane.x, pz: plane.z,
                ax: a.x, az: a.z,
                bx: b.x, bz: b.z,
                cx: surface.center.x, cz: surface.center.z
            ) {
                height = w.0 * a.height + w.1 * b.height + w.2 * surface.center.height
                break
            }
        }
        return CellSurfacePoint(x: plane.x, z: plane.z, height: height)
    }

    private static func lerp(_ a: CellSurfacePoint, _ b: CellSurfacePoint, _ t: CGFloat) -> CellSurfacePoint {
        CellSurfacePoint(
            x: a.x + (b.x - a.x) * t,
            z: a.z + (b.z - a.z) * t,
            height: a.height + (b.height - a.height) * t
        )
    }

    private static func barycentric(
        px: CGFloat, pz: CGFloat,
        ax: CGFloat, az: CGFloat,
        bx: CGFloat, bz: CGFloat,
        cx: CGFloat, cz: CGFloat
    ) -> (CGFloat, CGFloat, CGFloat)? {
        let v0x = bx - ax, v0z = bz - az
        let v1x = cx - ax, v1z = cz - az
        let v2x = px - ax, v2z = pz - az
        let den = v0x * v1z - v1x * v0z
        guard abs(den) > 1e-8 else { return nil }
        let v = (v2x * v1z - v1x * v2z) / den
        let w = (v0x * v2z - v2x * v0z) / den
        let u = 1 - v - w
        let eps: CGFloat = -0.002
        guard u >= eps, v >= eps, w >= eps else { return nil }
        return (u, v, w)
    }

    private static func floatSource(
        _ values: [Float],
        semantic: SCNGeometrySource.Semantic,
        components: Int,
        count: Int
    ) -> SCNGeometrySource {
        let data = values.withUnsafeBufferPointer { Data(buffer: $0) }
        return SCNGeometrySource(
            data: data,
            semantic: semantic,
            vectorCount: count,
            usesFloatComponents: true,
            componentsPerVector: components,
            bytesPerComponent: MemoryLayout<Float>.size,
            dataOffset: 0,
            dataStride: MemoryLayout<Float>.size * components
        )
    }

    private static func hash01(_ n: UInt32) -> Float {
        Float(n & 0xFFFFFF) / Float(0xFFFFFF)
    }
}

// MARK: - Materijal i slika vlati

private enum GrassBladeMaterial {
    static let shared: SCNMaterial = {
        let material = SCNMaterial()
        material.program = program
        let atlas = SCNMaterialProperty(contents: GrassBladeAtlas.image())
        atlas.magnificationFilter = .linear
        atlas.minificationFilter = .linear
        atlas.mipFilter = .linear
        atlas.wrapS = .clamp
        atlas.wrapT = .clamp
        material.setValue(atlas, forKey: "grassAtlas")
        material.diffuse.contents = GrassBladeAtlas.image()
        material.isDoubleSided = true
        material.lightingModel = .constant
        material.writesToDepthBuffer = true
        material.readsFromDepthBuffer = true
        material.blendMode = .replace
        return material
    }()

    private static let program: SCNProgram = {
        let program = SCNProgram()
        program.vertexFunctionName = "feudalismGrassBladeVertex"
        program.fragmentFunctionName = "feudalismGrassBladeFragment"
        program.isOpaque = true
        program.delegate = GrassBladeLog.shared
        return program
    }()
}

private final class GrassBladeLog: NSObject, SCNProgramDelegate {
    static let shared = GrassBladeLog()

    func program(_ program: SCNProgram, handleError error: Error) {
        print("Trava 3D: \(error.localizedDescription)")
    }
}

/// Prozirna slika: mnogo tankih vlati, tamna baza, svijetli vrh.
private enum GrassBladeAtlas {
    static func image() -> NSImage {
        let width = 256
        let height = 384
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return NSImage(size: NSSize(width: 4, height: 4))
        }
        ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setShouldAntialias(true)
        ctx.interpolationQuality = .high

        let blades = 28
        for i in 0..<blades {
            let salt = UInt32(i) &* 747796405 &+ 2891336453
            let x = 10 + CGFloat(i) / CGFloat(blades - 1) * CGFloat(width - 20) + CGFloat(hash01(salt) - 0.5) * 10
            let bladeH = CGFloat(height) * (0.62 + CGFloat(hash01(salt &+ 2)) * 0.34)
            let lean = CGFloat(hash01(salt &+ 4) - 0.5) * 28
            let baseW = 1.5 + CGFloat(hash01(salt &+ 6)) * 1.8
            drawBlade(
                in: ctx,
                base: CGPoint(x: x, y: 4),
                height: bladeH,
                lean: lean,
                baseWidth: baseW,
                salt: salt
            )
        }
        // Kraće vlati popune dno da se tlo ne vidi kroz kartu.
        for i in 0..<16 {
            let salt = UInt32(i) &* 2246822519 &+ 17
            let x = 8 + CGFloat(hash01(salt)) * CGFloat(width - 16)
            drawBlade(
                in: ctx,
                base: CGPoint(x: x, y: 3),
                height: CGFloat(height) * (0.28 + CGFloat(hash01(salt &+ 3)) * 0.22),
                lean: CGFloat(hash01(salt &+ 5) - 0.5) * 16,
                baseWidth: 1.8,
                salt: salt
            )
        }

        guard let cg = ctx.makeImage() else {
            return NSImage(size: NSSize(width: width, height: height))
        }
        return NSImage(cgImage: cg, size: NSSize(width: width, height: height))
    }

    private static func drawBlade(
        in ctx: CGContext,
        base: CGPoint,
        height: CGFloat,
        lean: CGFloat,
        baseWidth: CGFloat,
        salt: UInt32
    ) {
        let tip = CGPoint(x: base.x + lean, y: base.y + height)
        let mid = CGPoint(x: base.x + lean * 0.35, y: base.y + height * 0.55)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: base.x - baseWidth, y: base.y))
        path.addQuadCurve(to: tip, control: CGPoint(x: mid.x - baseWidth * 0.45, y: mid.y))
        path.addQuadCurve(to: CGPoint(x: base.x + baseWidth, y: base.y), control: CGPoint(x: mid.x + baseWidth * 0.35, y: mid.y))
        path.closeSubpath()

        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        let deep = bladeColor(salt, along: 0)
        let tipC = bladeColor(salt, along: 1)
        let colors = [deep, tipC] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
            ctx.drawLinearGradient(
                gradient,
                start: CGPoint(x: base.x, y: base.y),
                end: tip,
                options: []
            )
        }
        ctx.restoreGState()
    }

    private static func bladeColor(_ salt: UInt32, along: CGFloat) -> CGColor {
        let pick = hash01(salt &+ 8)
        let body: (CGFloat, CGFloat, CGFloat)
        if pick < 0.33 {
            body = (0.10, 0.32, 0.08)
        } else if pick < 0.66 {
            body = (0.20, 0.48, 0.12)
        } else if pick < 0.88 {
            body = (0.32, 0.60, 0.16)
        } else {
            body = (0.26, 0.40, 0.10)
        }
        let tip = (0.52 + CGFloat(hash01(salt &+ 9)) * 0.16, 0.74, 0.24)
        let r = body.0 + (tip.0 - body.0) * along
        let g = body.1 + (tip.1 - body.1) * along
        let b = body.2 + (tip.2 - body.2) * along
        return CGColor(srgbRed: r, green: g, blue: b, alpha: 1)
    }

    private static func hash01(_ n: UInt32) -> Float {
        var x = n
        x = (x ^ (x >> 13)) &* 1274126177
        return Float(x & 0xFFFFFF) / Float(0xFFFFFF)
    }
}
