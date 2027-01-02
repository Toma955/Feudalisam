//
//  EarthGroundMaterial.swift
//  Feudalism
//
//  Kontinuirana zemlja: splat težine po 3×3 mikro-polju, miješanje po pikselu u Metal shaderu.
//  Pokrov trave (trava i plodna) i obale ide iz TerrainCover. Ćelija za gradnju ostaje 1×1 m.
//  Pijesak, kamen i željezna ruda idu iz drugog pokrova. Kamen koristi Rock030, ruda Rock030 i Metal053C.
//  Isti materijal ide i na okomite bokove kopna (rub mape i obala prema vodi).
//

import AppKit
import SceneKit
import simd

struct EarthUniforms {
    var origin: SIMD2<Float>
    var mapSize: SIMD2<Float>
    var preview: Float
    var previewSize: Float
    var tileCount: Float = 1
    var pad: SIMD2<Float> = .zero
}

enum EarthGroundMaterial {
    static let program: SCNProgram = {
        let program = SCNProgram()
        program.vertexFunctionName = "feudalismEarthVertex"
        program.fragmentFunctionName = "feudalismEarthFragment"
        program.isOpaque = true
        program.handleBinding(ofBufferNamed: "earth", frequency: .perNode) { buffer, _, shadable, _ in
            let pack = (shadable as? SCNMaterial)?.value(forKey: "earthPack") as? EarthPack
            var uniforms = pack?.uniforms ?? EarthUniforms(origin: .zero, mapSize: SIMD2(200, 200), preview: 0, previewSize: 2.2, tileCount: 1)
            buffer.writeBytes(&uniforms, count: MemoryLayout<EarthUniforms>.stride)
        }
        program.delegate = EarthGroundLog.shared
        return program
    }()

    static func apply(
        to material: SCNMaterial,
        rows: Int,
        cols: Int,
        origin: SIMD2<Float>,
        mapSize: SIMD2<Float>,
        preview: Bool,
        coverMap: GameMap? = nil
    ) {
        let pack = EarthPack()
        pack.uniforms = EarthUniforms(
            origin: origin,
            mapSize: mapSize,
            preview: preview ? 1 : 0,
            previewSize: 2.2,
            tileCount: Float(max(1, EarthTiles.tileCount))
        )
        material.program = program
        material.setValue(pack, forKey: "earthPack")
        let atlasStarted = QuickMatchStartLog.now()
        let atlas = EarthTiles.colorAtlas() ?? NSImage(size: NSSize(width: 4, height: 4))
        QuickMatchStartLog.logSceneWait("terrain color atlas", stepStartedAt: atlasStarted)
        let split = preview ? 1 : TerrainCover.split
        let splatStarted = QuickMatchStartLog.now()
        let splatImage = EarthTiles.splat(rows: max(2, rows * split), cols: max(2, cols * split), salt: preview ? 4 : 1)
            ?? NSImage(size: NSSize(width: 4, height: 4))
        QuickMatchStartLog.logSceneWait("terrain splat image", stepStartedAt: splatStarted)
        let coverImage = (!preview ? coverMap.flatMap { TerrainCover.blendImage(gameMap: $0) } : nil)
            ?? TerrainCover.emptyImage()
        let mineralImage = (!preview ? coverMap.flatMap { TerrainCover.mineralImage(gameMap: $0) } : nil)
            ?? TerrainCover.emptyImage()
        let colors = SCNMaterialProperty(contents: atlas)
        colors.magnificationFilter = .linear
        colors.minificationFilter = .linear
        colors.mipFilter = .linear
        colors.wrapS = .repeat
        colors.wrapT = .repeat
        let splat = SCNMaterialProperty(contents: splatImage)
        splat.magnificationFilter = .linear
        splat.minificationFilter = .linear
        splat.mipFilter = .none
        splat.wrapS = .clamp
        splat.wrapT = .clamp
        let cover = SCNMaterialProperty(contents: coverImage)
        cover.magnificationFilter = .linear
        cover.minificationFilter = .linear
        cover.mipFilter = .none
        cover.wrapS = .clamp
        cover.wrapT = .clamp
        let mineral = SCNMaterialProperty(contents: mineralImage)
        mineral.magnificationFilter = .linear
        mineral.minificationFilter = .linear
        mineral.mipFilter = .none
        mineral.wrapS = .clamp
        mineral.wrapT = .clamp
        let rock = SCNMaterialProperty(contents: TerrainSurfaceTextures.rockColor())
        rock.magnificationFilter = .linear
        rock.minificationFilter = .linear
        rock.mipFilter = .linear
        rock.wrapS = .repeat
        rock.wrapT = .repeat
        let rockHeight = SCNMaterialProperty(contents: TerrainSurfaceTextures.rockHeight())
        rockHeight.magnificationFilter = .linear
        rockHeight.minificationFilter = .linear
        rockHeight.mipFilter = .linear
        rockHeight.wrapS = .repeat
        rockHeight.wrapT = .repeat
        let rust = SCNMaterialProperty(contents: TerrainSurfaceTextures.rustColor())
        rust.magnificationFilter = .linear
        rust.minificationFilter = .linear
        rust.mipFilter = .linear
        rust.wrapS = .repeat
        rust.wrapT = .repeat
        material.setValue(colors, forKey: "colors")
        material.setValue(splat, forKey: "splat")
        material.setValue(cover, forKey: "cover")
        material.setValue(mineral, forKey: "mineral")
        material.setValue(rock, forKey: "rock")
        material.setValue(rockHeight, forKey: "rockHeight")
        material.setValue(rust, forKey: "rust")
        material.diffuse.contents = atlas
        material.lightingModel = .constant
        material.isDoubleSided = true
    }

    static func applyTerrain(_ material: SCNMaterial, map: GameMap) {
        let width = Float(map.cols)
        let height = Float(map.rows)
        apply(
            to: material,
            rows: map.rows,
            cols: map.cols,
            origin: SIMD2(-width * 0.5, -height * 0.5),
            mapSize: SIMD2(width, height),
            preview: false,
            coverMap: map
        )
    }

    static func applyPreview(_ material: SCNMaterial) {
        apply(to: material, rows: 16, cols: 16, origin: .zero, mapSize: SIMD2(2.2, 2.2), preview: true)
    }
}

final class EarthPack: NSObject {
    var uniforms = EarthUniforms(origin: .zero, mapSize: SIMD2(200, 200), preview: 0, previewSize: 2.2, tileCount: 1)
}

private final class EarthGroundLog: NSObject, SCNProgramDelegate {
    static let shared = EarthGroundLog()

    func program(_ program: SCNProgram, handleError error: Error) {
        print("Zemlja: \(error.localizedDescription)")
    }
}

/// Postojeće slike kamena i hrđavog željeza. Ako datoteka nedostaje, shader i dalje crta stijenu i rudu.
private enum TerrainSurfaceTextures {
    private static var rockColorCache: NSImage?
    private static var rockHeightCache: NSImage?
    private static var rustColorCache: NSImage?

    static func rockColor() -> NSImage {
        if let rockColorCache { return rockColorCache }
        let image = load("Rock030_1K-JPG_Color", folders: [
            "Core/Objects/Textures/goods/stone",
            "Objects/Textures/goods/stone",
            "Textures/goods/stone"
        ], fallback: NSColor(calibratedRed: 0.46, green: 0.44, blue: 0.40, alpha: 1))
        rockColorCache = image
        return image
    }

    static func rockHeight() -> NSImage {
        if let rockHeightCache { return rockHeightCache }
        let image = load("Rock030_1K-JPG_Displacement", folders: [
            "Core/Objects/Textures/goods/stone",
            "Objects/Textures/goods/stone",
            "Textures/goods/stone"
        ], fallback: NSColor(calibratedWhite: 0.5, alpha: 1))
        rockHeightCache = image
        return image
    }

    static func rustColor() -> NSImage {
        if let rustColorCache { return rustColorCache }
        let image = load("Metal053C_1K-JPG_Color", folders: [
            "Core/Objects/Textures/goods/metal",
            "Objects/Textures/goods/metal",
            "Textures/goods/metal"
        ], fallback: NSColor(calibratedRed: 0.62, green: 0.32, blue: 0.18, alpha: 1))
        rustColorCache = image
        return image
    }

    private static func load(_ name: String, folders: [String], fallback: NSColor) -> NSImage {
        for folder in folders {
            if let url = Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: folder),
               let image = NSImage(contentsOf: url) {
                return image
            }
        }
        if let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
           let image = NSImage(contentsOf: url) {
            return image
        }
        let size = NSSize(width: 4, height: 4)
        let image = NSImage(size: size)
        image.lockFocus()
        fallback.setFill()
        NSRect(origin: .zero, size: size).fill()
        image.unlockFocus()
        return image
    }
}
