//
//  SandDune.swift
//  Feudalism
//
//  Blago valovit pijesak za pregled podloge. Visina je samo izgled.
//

import SceneKit

enum SandDune {
    static func make(side: CGFloat = 2.2) -> SCNNode {
        let root = SCNNode()
        let bed = SCNBox(width: side, height: 0.08, length: side, chamferRadius: 0)
        let bedMat = SCNMaterial()
        bedMat.diffuse.contents = NSColor(calibratedRed: 0.50, green: 0.38, blue: 0.20, alpha: 1)
        bedMat.lightingModel = .lambert
        bed.materials = [bedMat]
        let bedNode = SCNNode(geometry: bed)
        bedNode.position.y = 0.04
        root.addChildNode(bedNode)

        let steps = 28
        let half = Float(side) * 0.5
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var colors: [Float] = []
        var indices: [UInt32] = []
        func heightAt(_ x: Float, _ z: Float) -> Float {
            let warp = sin(x * 1.7 + z * 0.9) * 0.18
            let dune = sin(x * 3.1 + z * 1.1 + warp)
            let ripple = sin(x * 8.4 - z * 6.2)
            return 0.10 + dune * 0.035 + ripple * 0.008
        }
        for iz in 0...steps {
            for ix in 0...steps {
                let x = -half + Float(side) * Float(ix) / Float(steps)
                let z = -half + Float(side) * Float(iz) / Float(steps)
                let y = heightAt(x, z)
                vertices.append(SCNVector3(x, y, z))
                let dx = heightAt(x + 0.04, z) - heightAt(x - 0.04, z)
                let dz = heightAt(x, z + 0.04) - heightAt(x, z - 0.04)
                let nx = -dx
                let ny: Float = 0.08
                let nz = -dz
                let len = sqrt(nx * nx + ny * ny + nz * nz)
                normals.append(SCNVector3(nx / len, ny / len, nz / len))
                let shade = min(1, max(0, (y - 0.07) / 0.07))
                colors.append(contentsOf: [
                    0.46 + shade * 0.16,
                    0.34 + shade * 0.14,
                    0.18 + shade * 0.08
                ])
            }
        }
        let stride = steps + 1
        for iz in 0..<steps {
            for ix in 0..<steps {
                let i00 = UInt32(iz * stride + ix)
                let i10 = i00 + 1
                let i01 = i00 + UInt32(stride)
                let i11 = i01 + 1
                indices.append(contentsOf: [i00, i10, i11, i00, i11, i01])
            }
        }
        let vertexSource = SCNGeometrySource(vertices: vertices)
        let normalSource = SCNGeometrySource(normals: normals)
        let colorSource = SCNGeometrySource(
            data: colors.withUnsafeBufferPointer { Data(buffer: $0) },
            semantic: .color,
            vectorCount: colors.count / 3,
            usesFloatComponents: true,
            componentsPerVector: 3,
            bytesPerComponent: MemoryLayout<Float>.size,
            dataOffset: 0,
            dataStride: MemoryLayout<Float>.size * 3
        )
        let geo = SCNGeometry(
            sources: [vertexSource, normalSource, colorSource],
            elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)]
        )
        let mat = SCNMaterial()
        mat.diffuse.contents = NSColor.white
        mat.lightingModel = .blinn
        mat.isDoubleSided = true
        geo.materials = [mat]
        root.addChildNode(SCNNode(geometry: geo))
        return root
    }
}
