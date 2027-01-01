//
//  SwampTextures.swift
//  Feudalism
//
//  Močvara: PBR dno iz Core/Objects/Textures/map/swamp/swamp_bottom (Ground036).
//

import SceneKit
import AppKit
import Foundation

enum SwampTextures {
    private static var cached: SeaBasinPBR?
    private static let lock = NSLock()
    private static let rootCandidates: [String] = [
        "Core/Objects/Textures/map/swamp/swamp_bottom",
        "Objects/Textures/map/swamp/swamp_bottom",
        "Textures/map/swamp/swamp_bottom"
    ]

    static func bottomPBR(bundle: Bundle = .main) -> SeaBasinPBR {
        lock.lock()
        defer { lock.unlock() }
        if let cached { return cached }
        let loaded = loadPBR(bundle: bundle) ?? loadFlattenedBundle(bundle: bundle) ?? SeaBasinPBR(
            color: fallbackColorImage(),
            normal: nil,
            roughness: nil,
            ambientOcclusion: nil,
            displacement: nil
        )
        cached = loaded
        return loaded
    }

    static func applyBottom(to mat: SCNMaterial) {
        applyBed(to: mat, tile: 0.35, multiply: NSColor(calibratedRed: 0.62, green: 0.74, blue: 0.48, alpha: 1), roughnessBoost: 1.15)
    }

    /// Šljunak / mulj na dnu rijeke — ista mapa, hladniji i svjetliji tint da se vidi kroz plitku vodu.
    static func applyRiverBottom(to mat: SCNMaterial) {
        applyBed(to: mat, tile: 0.55, multiply: NSColor(calibratedRed: 0.78, green: 0.74, blue: 0.58, alpha: 1), roughnessBoost: 1.05)
    }

    private static func applyBed(to mat: SCNMaterial, tile: CGFloat, multiply: NSColor, roughnessBoost: CGFloat) {
        let maps = bottomPBR()
        mat.lightingModel = .physicallyBased
        mat.isDoubleSided = true
        mat.writesToDepthBuffer = true
        mat.readsFromDepthBuffer = true
        mat.diffuse.contents = maps.color ?? fallbackColorImage()
        mat.diffuse.wrapS = .repeat
        mat.diffuse.wrapT = .repeat
        mat.diffuse.contentsTransform = SCNMatrix4MakeScale(tile, tile, 1)
        if let n = maps.normal {
            mat.normal.contents = n
            mat.normal.wrapS = .repeat
            mat.normal.wrapT = .repeat
            mat.normal.contentsTransform = mat.diffuse.contentsTransform
            mat.normal.intensity = 1.4
        }
        if let r = maps.roughness {
            mat.roughness.contents = r
            mat.roughness.wrapS = .repeat
            mat.roughness.wrapT = .repeat
            mat.roughness.contentsTransform = mat.diffuse.contentsTransform
            mat.roughness.intensity = roughnessBoost
        } else {
            mat.roughness.contents = NSColor(white: 0.82, alpha: 1)
        }
        if let ao = maps.ambientOcclusion {
            mat.ambientOcclusion.contents = ao
            mat.ambientOcclusion.wrapS = .repeat
            mat.ambientOcclusion.wrapT = .repeat
            mat.ambientOcclusion.contentsTransform = mat.diffuse.contentsTransform
        }
        mat.metalness.contents = NSColor.black
        mat.multiply.contents = multiply
    }

    private static func loadPBR(bundle: Bundle) -> SeaBasinPBR? {
        guard let dir = resolveFolderURL(bundle: bundle),
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
            return nil
        }
        let images = files.filter {
            let e = $0.pathExtension.lowercased()
            return e == "png" || e == "jpg" || e == "jpeg"
        }
        guard !images.isEmpty else { return nil }

        func pick(_ suffixes: [String]) -> NSImage? {
            for s in suffixes {
                if let url = images.first(where: { $0.lastPathComponent.localizedCaseInsensitiveContains(s) }),
                   let img = NSImage(contentsOf: url) {
                    return img
                }
            }
            return nil
        }

        let color = pick(["_Color.", "_Color_"])
            ?? pickPreviewColor(images)
        let normal = pick(["_NormalGL.", "NormalGL"]) ?? pick(["_Normal.", "Normal"])
        let roughness = pick(["_Roughness.", "Roughness"])
        let ao = pick(["_AmbientOcclusion.", "AmbientOcclusion", "_AO."])
        let displacement = pick(["_Displacement.", "Displacement", "_Height.", "Height"])
        guard color != nil || normal != nil else { return nil }
        return SeaBasinPBR(
            color: color,
            normal: normal,
            roughness: roughness,
            ambientOcclusion: ao,
            displacement: displacement
        )
    }

    private static func pickPreviewColor(_ images: [URL]) -> NSImage? {
        let banned = ["normal", "roughness", "displacement", "ambient", "_ao", "metalness"]
        let sorted = images.sorted { $0.lastPathComponent < $1.lastPathComponent }
        for url in sorted {
            let name = url.lastPathComponent.lowercased()
            if banned.contains(where: { name.contains($0) }) { continue }
            if let img = NSImage(contentsOf: url) { return img }
        }
        return sorted.first.flatMap { NSImage(contentsOf: $0) }
    }

    private static func resolveFolderURL(bundle: Bundle) -> URL? {
        for root in rootCandidates {
            if let url = bundle.resourceURL?.appendingPathComponent(root),
               FileManager.default.fileExists(atPath: url.path) {
                return url
            }
            if let urls = bundle.urls(forResourcesWithExtension: "jpg", subdirectory: root),
               let first = urls.first {
                return first.deletingLastPathComponent()
            }
            if let urls = bundle.urls(forResourcesWithExtension: "png", subdirectory: root),
               let first = urls.first {
                return first.deletingLastPathComponent()
            }
        }
        return nil
    }

    /// Xcode zna spljoštiti swamp mapu u root bundlea (Ground036_*.jpg), bez foldera.
    private static func loadFlattenedBundle(bundle: Bundle) -> SeaBasinPBR? {
        func image(_ name: String, ext: String) -> NSImage? {
            guard let url = bundle.url(forResource: name, withExtension: ext) else { return nil }
            return NSImage(contentsOf: url)
        }
        let color = image("Ground036_1K-JPG_Color", ext: "jpg") ?? image("Ground036", ext: "png")
        let normal = image("Ground036_1K-JPG_NormalGL", ext: "jpg")
        let roughness = image("Ground036_1K-JPG_Roughness", ext: "jpg")
        let ao = image("Ground036_1K-JPG_AmbientOcclusion", ext: "jpg")
        let displacement = image("Ground036_1K-JPG_Displacement", ext: "jpg")
        guard color != nil || normal != nil else { return nil }
        return SeaBasinPBR(
            color: color,
            normal: normal,
            roughness: roughness,
            ambientOcclusion: ao,
            displacement: displacement
        )
    }

    private static func fallbackColorImage() -> NSImage {
        let color = NSColor(calibratedRed: 0.28, green: 0.36, blue: 0.20, alpha: 1)
        let img = NSImage(size: NSSize(width: 64, height: 64))
        img.lockFocus()
        color.setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: 64, height: 64)).fill()
        img.unlockFocus()
        return img
    }
}
