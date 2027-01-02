//
//  PeopleNodes.swift
//  Feudalism
//
//  Likovi osoba: seljak (lan i slamnati šešir), radnik (tunika frakcije i kožna pregača),
//  vojnik (tunika frakcije, oprema prema SoldierType). Radnik unutra u građevini se ne vidi.
//

import SceneKit
import AppKit

func syncPeople(on root: SCNNode, snapshots: [PersonRenderSnapshot], rows: Int, cols: Int, viewUnderground: Bool = false, gameMap: GameMap) {
    let live = Set(snapshots.map(\.id))
    var existingByName: [String: SCNNode] = [:]
    existingByName.reserveCapacity(root.childNodes.count)
    for child in root.childNodes {
        guard let name = child.name else { continue }
        existingByName[name] = child
        if name.hasPrefix("person-"), !live.contains(String(name.dropFirst(7))) {
            child.removeFromParentNode()
            existingByName[name] = nil
        }
    }
    let cell = MapScale.worldUnitsPerMapCell
    let halfW = MapScale.worldWidth(cols: cols) / 2
    let halfH = MapScale.worldHeight(rows: rows) / 2
    for snap in snapshots {
        let look = "\(snap.role.rawValue)-\(snap.soldierType?.rawValue ?? "")-\(snap.colorHex)"
        let name = "person-\(snap.id)"
        var node = existingByName[name]
        if let existing = node, existing.childNode(withName: "look:\(look)", recursively: false) == nil {
            existing.removeFromParentNode()
            node = nil
        }
        let person: SCNNode
        if let node {
            person = node
        } else {
            person = makePersonNode(snapshot: snap)
            person.name = name
            let marker = SCNNode()
            marker.name = "look:\(look)"
            person.addChildNode(marker)
            root.addChildNode(person)
            existingByName[name] = person
        }
        let onView = (snap.layer == .underground) == viewUnderground
        let hidden = !snap.visible || !onView
        if person.isHidden != hidden {
            person.isHidden = hidden
        }
        guard snap.visible, onView else { continue }
        let parts = personPartMap(person)
        let x = CGFloat(snap.col) * cell - halfW + cell / 2
        let z = CGFloat(snap.row) * cell - halfH + cell / 2
        let bob = snap.moving ? CGFloat(abs(sin(snap.walkPhase * 2))) * 0.035 : 0
        let ground = gameMap.vertexHeightAt(vertexRow: Int(snap.row.rounded()), vertexCol: Int(snap.col.rounded()))
        let elev = CGFloat(snap.walkElevation)
        let yBase: CGFloat = snap.layer == .underground ? -Underground.depthMeters : ground + elev
        let nextPosition = SCNVector3(x, yBase + bob, z)
        if person.position.x != nextPosition.x || person.position.y != nextPosition.y || person.position.z != nextPosition.z {
            person.position = nextPosition
        }
        if person.eulerAngles.y != CGFloat(snap.facing) {
            person.eulerAngles = SCNVector3(0, snap.facing, 0)
        }
        if snap.moving {
            let swing = CGFloat(sin(snap.walkPhase))
            let leg = swing * 0.6
            let arm = -swing * 0.45
            parts["legL"]?.eulerAngles.x = leg
            parts["legR"]?.eulerAngles.x = -leg
            parts["armL"]?.eulerAngles.x = arm
            parts["armR"]?.eulerAngles.x = snap.role == .soldier ? -0.5 : -arm
            for i in 0..<4 {
                parts["horseLeg\(i)"]?.eulerAngles.x = (i == 0 || i == 3) ? leg * 0.8 : -leg * 0.8
            }
        } else if (parts["legL"]?.eulerAngles.x ?? 0) != 0 || (parts["armL"]?.eulerAngles.x ?? 0) != 0 {
            parts["legL"]?.eulerAngles.x = 0
            parts["legR"]?.eulerAngles.x = 0
            parts["armL"]?.eulerAngles.x = 0
            parts["armR"]?.eulerAngles.x = snap.role == .soldier ? -0.5 : 0
            for i in 0..<4 {
                parts["horseLeg\(i)"]?.eulerAngles.x = 0
            }
        }
        parts["soldierHealth"]?.removeFromParentNode()
        if !snap.marked {
            parts["healthCircle"]?.removeFromParentNode()
            parts["selectionRing"]?.removeFromParentNode()
        }
        syncSoldierHealthCircle(on: person, snapshot: snap, existing: snap.marked ? parts["healthCircle"] : nil)
        syncSelectionRing(on: person, snapshot: snap, existing: snap.marked ? parts["selectionRing"] : nil)
    }
}

/// Imena djece lika, uključujući konjanika čiji udovi vise na figuri.
private func personPartMap(_ person: SCNNode) -> [String: SCNNode] {
    var parts: [String: SCNNode] = [:]
    parts.reserveCapacity(person.childNodes.count + 8)
    for child in person.childNodes {
        if let name = child.name { parts[name] = child }
        for nested in child.childNodes {
            if let name = nested.name, parts[name] == nil {
                parts[name] = nested
            }
        }
    }
    return parts
}

/// Krug na tlu ispod označenog vojnika: puni krug je 100% zdravlja, kraći luk znači manje zdravlja.
private func syncSoldierHealthCircle(on person: SCNNode, snapshot: PersonRenderSnapshot, existing: SCNNode? = nil) {
    let existing = existing ?? person.childNode(withName: "healthCircle", recursively: false)
    let share = min(1, max(0, snapshot.healthPercent / 100))
    guard snapshot.role == .soldier, snapshot.marked, share > 0.001 else {
        existing?.removeFromParentNode()
        return
    }
    let circle: SCNNode
    if let existing {
        circle = existing
    } else {
        circle = SCNNode()
        circle.name = "healthCircle"
        circle.categoryBitMask = 1
        person.addChildNode(circle)
    }
    if circle.position.y != 0.05 {
        circle.position = SCNVector3(0, 0.05, 0)
    }
    let counterFacing = CGFloat(-snapshot.facing)
    if circle.eulerAngles.y != counterFacing {
        circle.eulerAngles = SCNVector3(0, counterFacing, 0)
    }
    let quantized = (share * 100).rounded() / 100
    let shown = healthCircleShare(from: circle.geometry) ?? -1
    if abs(shown - quantized) > 0.001 || circle.geometry == nil {
        circle.geometry = cachedHealthCircleGeometry(share: quantized)
    }
}

private var healthCircleGeometryCache: [String: SCNGeometry] = [:]
private let healthCircleCacheLock = NSLock()

private func cachedHealthCircleGeometry(share: Double) -> SCNGeometry {
    let clamped = min(1, max(0, share))
    let key = String(format: "%.2f", clamped)
    healthCircleCacheLock.lock()
    defer { healthCircleCacheLock.unlock() }
    if let cached = healthCircleGeometryCache[key] {
        return cached
    }
    let geometry = makeHealthCircleGeometry(share: (Double(key) ?? clamped))
    healthCircleGeometryCache[key] = geometry
    return geometry
}

/// Udio punog kruga koji geometrija zdravlja trenutno crta.
func healthCircleShare(from geometry: SCNGeometry?) -> Double? {
    guard let name = geometry?.name, name.hasPrefix("healthShare:") else { return nil }
    return Double(name.dropFirst("healthShare:".count))
}

/// Vidljivi udio kruga zdravlja ispod vojnika. Nil kad kruga nema.
func soldierHealthCircleShare(on person: SCNNode) -> Double? {
    healthCircleShare(from: person.childNode(withName: "healthCircle", recursively: false)?.geometry)
}

private func makeHealthCircleGeometry(share: Double) -> SCNGeometry {
    let clamped = min(1, max(0, share))
    let inner: Float = 0.30
    let outer: Float = 0.46
    let steps = max(4, Int((72 * clamped).rounded(.up)))
    let sweep = Float(clamped) * 2 * Float.pi
    let start = Float.pi / 2
    var vertices: [SCNVector3] = []
    var normals: [SCNVector3] = []
    vertices.reserveCapacity((steps + 1) * 2)
    normals.reserveCapacity((steps + 1) * 2)
    for i in 0...steps {
        let t = Float(i) / Float(steps)
        let angle = start - t * sweep
        let c = cos(angle)
        let s = sin(angle)
        vertices.append(SCNVector3(c * inner, 0, s * inner))
        vertices.append(SCNVector3(c * outer, 0, s * outer))
        normals.append(SCNVector3(0, 1, 0))
        normals.append(SCNVector3(0, 1, 0))
    }
    var indices: [Int32] = []
    indices.reserveCapacity(steps * 12)
    for i in 0..<steps {
        let a = Int32(i * 2)
        indices.append(contentsOf: [a, a + 1, a + 2, a + 1, a + 3, a + 2])
        indices.append(contentsOf: [a, a + 2, a + 1, a + 1, a + 2, a + 3])
    }
    let vertexSource = SCNGeometrySource(vertices: vertices)
    let normalSource = SCNGeometrySource(normals: normals)
    let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
    let geometry = SCNGeometry(sources: [vertexSource, normalSource], elements: [element])
    geometry.name = String(format: "healthShare:%.4f", clamped)
    let mat = SCNMaterial()
    if clamped > 0.5 {
        mat.diffuse.contents = NSColor(red: 0.22, green: 0.82, blue: 0.34, alpha: 0.92)
        mat.emission.contents = NSColor(red: 0.12, green: 0.45, blue: 0.18, alpha: 1)
    } else if clamped > 0.25 {
        mat.diffuse.contents = NSColor(red: 0.92, green: 0.74, blue: 0.18, alpha: 0.92)
        mat.emission.contents = NSColor(red: 0.55, green: 0.4, blue: 0.08, alpha: 1)
    } else {
        mat.diffuse.contents = NSColor(red: 0.88, green: 0.24, blue: 0.2, alpha: 0.92)
        mat.emission.contents = NSColor(red: 0.5, green: 0.1, blue: 0.08, alpha: 1)
    }
    mat.lightingModel = .constant
    mat.isDoubleSided = true
    geometry.materials = [mat]
    return geometry
}

/// Zajednička geometrija prstena: svaki označeni vojnik dijeli isti torus, umjesto novog po liku.
private let soldierSelectionRingGeometry: SCNGeometry = {
    let ring = SCNTorus(ringRadius: 0.58, pipeRadius: 0.025)
    let mat = SCNMaterial()
    mat.diffuse.contents = NSColor(red: 0.95, green: 0.95, blue: 0.92, alpha: 1)
    mat.emission.contents = NSColor(red: 0.7, green: 0.7, blue: 0.66, alpha: 1)
    mat.lightingModel = .constant
    ring.materials = [mat]
    return ring
}()

private let otherSelectionRingGeometry: SCNGeometry = {
    let ring = SCNTorus(ringRadius: 0.42, pipeRadius: 0.045)
    let mat = SCNMaterial()
    mat.diffuse.contents = NSColor(red: 0.25, green: 0.9, blue: 0.4, alpha: 1)
    mat.emission.contents = NSColor(red: 0.2, green: 0.75, blue: 0.35, alpha: 1)
    mat.lightingModel = .constant
    ring.materials = [mat]
    return ring
}()

/// Oznaka odabira ostaje odvojena od kruga zdravlja. Vojnik ima tanji vanjski prsten, ostali zelenu aureolu.
private func syncSelectionRing(on person: SCNNode, snapshot: PersonRenderSnapshot, existing: SCNNode? = nil) {
    let existing = existing ?? person.childNode(withName: "selectionRing", recursively: false)
    if !snapshot.marked {
        existing?.removeFromParentNode()
        return
    }
    if let existing {
        if existing.geometry == nil {
            existing.geometry = snapshot.role == .soldier ? soldierSelectionRingGeometry : otherSelectionRingGeometry
        }
        return
    }
    let node = SCNNode(geometry: snapshot.role == .soldier ? soldierSelectionRingGeometry : otherSelectionRingGeometry)
    node.name = "selectionRing"
    node.position = SCNVector3(0, 0.06, 0)
    node.categoryBitMask = 1
    person.addChildNode(node)
}

func makeSoldierPreviewNode(type: SoldierType, colorHex: String = "#8B1E1E") -> SCNNode {
    let snap = PersonRenderSnapshot(
        id: type.rawValue,
        colorHex: colorHex,
        role: .soldier,
        soldierType: type,
        row: 0,
        col: 0,
        facing: 0,
        moving: false,
        walkPhase: 0,
        visible: true,
        layer: .surface
    )
    return makePersonNode(snapshot: snap)
}

private func makePersonNode(snapshot: PersonRenderSnapshot) -> SCNNode {
    let figure = makeFigure(snapshot: snapshot)
    guard snapshot.role == .soldier, snapshot.soldierType?.isMounted == true else { return figure }
    let root = SCNNode()
    root.categoryBitMask = 1
    addHorse(to: root)
    figure.position = SCNVector3(0, 0.3, -0.05)
    figure.childNode(withName: "legL", recursively: false)?.eulerAngles = SCNVector3(-0.9, 0, -0.35)
    figure.childNode(withName: "legR", recursively: false)?.eulerAngles = SCNVector3(-0.9, 0, 0.35)
    figure.childNode(withName: "armR", recursively: false)?.eulerAngles.x = -0.5
    root.addChildNode(figure)
    return root
}

/// Konj gleda u +z kao i lik; noge su zglobovi "horseLeg0…3" za hod.
private func addHorse(to root: SCNNode) {
    let coat = NSColor(red: 0.45, green: 0.28, blue: 0.15, alpha: 1)
    let mane = NSColor(red: 0.18, green: 0.11, blue: 0.06, alpha: 1)
    let saddle = NSColor(red: 0.3, green: 0.17, blue: 0.08, alpha: 1)
    addNamedPart(to: root, SCNBox(width: 0.36, height: 0.4, length: 1.05, chamferRadius: 0.15), coat, at: SCNVector3(0, 0.95, 0), name: "horse")
    addPart(to: root, SCNBox(width: 0.4, height: 0.06, length: 0.4, chamferRadius: 0.02), saddle, at: SCNVector3(0, 1.17, -0.05))
    let neck = addPart(to: root, SCNBox(width: 0.2, height: 0.5, length: 0.24, chamferRadius: 0.08), coat, at: SCNVector3(0, 1.25, 0.5))
    neck.eulerAngles.x = 0.5
    addPart(to: root, SCNBox(width: 0.18, height: 0.18, length: 0.4, chamferRadius: 0.06), coat, at: SCNVector3(0, 1.48, 0.72))
    addPart(to: root, SCNBox(width: 0.04, height: 0.36, length: 0.2, chamferRadius: 0.02), mane, at: SCNVector3(0, 1.4, 0.44)).eulerAngles.x = 0.5
    let tail = addPart(to: root, SCNCylinder(radius: 0.05, height: 0.5), mane, at: SCNVector3(0, 0.85, -0.6))
    tail.eulerAngles.x = -0.4
    let legs: [(CGFloat, CGFloat)] = [(-0.12, 0.38), (0.12, 0.38), (-0.12, -0.38), (0.12, -0.38)]
    for (i, spot) in legs.enumerated() {
        root.addChildNode(personLimb(name: "horseLeg\(i)", length: 0.72, radius: 0.055, color: coat, at: SCNVector3(spot.0, 0.8, spot.1)))
    }
}

private func makeFigure(snapshot: PersonRenderSnapshot) -> SCNNode {
    let root = SCNNode()
    root.categoryBitMask = 1
    let faction = personColor(hex: snapshot.colorHex)
    let skin = NSColor(red: 0.9, green: 0.73, blue: 0.58, alpha: 1)
    let linen = NSColor(red: 0.72, green: 0.65, blue: 0.5, alpha: 1)
    let leather = NSColor(red: 0.36, green: 0.23, blue: 0.13, alpha: 1)
    let iron = NSColor(white: 0.62, alpha: 1)
    let boot = NSColor(red: 0.22, green: 0.15, blue: 0.1, alpha: 1)

    let tunic: NSColor
    switch snapshot.role {
    case .peasant: tunic = linen
    case .worker: tunic = faction.blended(withFraction: 0.35, of: linen) ?? faction
    case .soldier: tunic = faction
    case .specialist: tunic = NSColor(red: 0.42, green: 0.38, blue: 0.32, alpha: 1)
    }

    let soldierType = snapshot.role == .soldier ? (snapshot.soldierType ?? .swordsman) : nil
    let bulky = soldierType?.hasArmor == true
    let bodyW: CGFloat = bulky ? 0.44 : 0.34
    let bodyH: CGFloat = bulky ? 0.48 : 0.42
    let bodyD: CGFloat = bulky ? 0.24 : 0.18
    let armX: CGFloat = bulky ? 0.28 : 0.23
    let legX: CGFloat = bulky ? 0.11 : 0.09
    let legR: CGFloat = bulky ? 0.078 : 0.065
    addPart(to: root, SCNBox(width: bodyW, height: bodyH, length: bodyD, chamferRadius: 0.04), tunic, at: SCNVector3(0, bulky ? 1.1 : 1.08, 0))
    root.addChildNode(personLimb(name: "legL", length: 0.72, radius: legR, color: boot, at: SCNVector3(-legX, 0.86, 0)))
    root.addChildNode(personLimb(name: "legR", length: 0.72, radius: legR, color: boot, at: SCNVector3(legX, 0.86, 0)))
    root.addChildNode(personLimb(name: "armL", length: 0.48, radius: bulky ? 0.058 : 0.05, color: tunic, at: SCNVector3(-armX, 1.24, 0)))
    root.addChildNode(personLimb(name: "armR", length: 0.48, radius: bulky ? 0.058 : 0.05, color: tunic, at: SCNVector3(armX, 1.24, 0)))
    addPart(to: root, SCNSphere(radius: 0.13), skin, at: SCNVector3(0, 1.45, 0))

    switch snapshot.role {
    case .peasant:
        let brim = SCNCylinder(radius: 0.22, height: 0.02)
        addPart(to: root, brim, NSColor(red: 0.85, green: 0.72, blue: 0.4, alpha: 1), at: SCNVector3(0, 1.55, 0))
        addPart(to: root, SCNCone(topRadius: 0.04, bottomRadius: 0.12, height: 0.12), NSColor(red: 0.8, green: 0.67, blue: 0.36, alpha: 1), at: SCNVector3(0, 1.62, 0))
    case .worker:
        addPart(to: root, SCNBox(width: 0.3, height: 0.36, length: 0.02, chamferRadius: 0.01), leather, at: SCNVector3(0, 1.0, 0.1))
        addPart(to: root, SCNSphere(radius: 0.135), NSColor(red: 0.3, green: 0.2, blue: 0.12, alpha: 1), at: SCNVector3(0, 1.5, -0.02), scale: SCNVector3(1, 0.5, 0.9))
    case .specialist:
        addPart(to: root, SCNBox(width: 0.28, height: 0.08, length: 0.22, chamferRadius: 0.01), leather, at: SCNVector3(0, 0.92, 0))
        addPart(to: root, SCNBox(width: 0.06, height: 0.28, length: 0.06, chamferRadius: 0), iron, at: SCNVector3(0.28, 1.15, 0))
        addPart(to: root, SCNSphere(radius: 0.13), NSColor(red: 0.28, green: 0.22, blue: 0.16, alpha: 1), at: SCNVector3(0, 1.52, 0), scale: SCNVector3(1, 0.55, 0.9))
    case .soldier:
        let type = snapshot.soldierType ?? .swordsman
        addSoldierLook(type, to: root, faction: faction, iron: iron, leather: leather, boot: boot)
    }
    return root
}

/// Svaka vrsta ima prepoznatljiv izgled prema opremi iz `SoldierType`. Uniforma ostaje u boji tima.
private func addSoldierLook(
    _ type: SoldierType,
    to root: SCNNode,
    faction: NSColor,
    iron: NSColor,
    leather: NSColor,
    boot: NSColor
) {
    let teamArmor = faction.blended(withFraction: 0.28, of: iron) ?? faction
    let teamDark = faction.blended(withFraction: 0.45, of: .black) ?? faction
    let helmY: CGFloat = 1.5

    switch type {
    case .archer, .crossbowman, .spearman, .swordsman:
        addNamedPart(to: root, SCNSphere(radius: 0.13), faction, at: SCNVector3(0, helmY, -0.01), scale: SCNVector3(1.05, 0.55, 1.05), name: "soldierCap")
        addNamedPart(to: root, SCNBox(width: 0.05, height: 0.08, length: 0.03, chamferRadius: 0.01), faction, at: SCNVector3(0, 1.6, -0.04), name: "soldierPlume")
    case .armoredArcher, .shieldSpearman, .shieldSwordsman:
        addNamedPart(to: root, SCNSphere(radius: 0.145), teamArmor, at: SCNVector3(0, helmY, 0), scale: SCNVector3(1, 0.75, 1), name: "soldierHelm")
        addNamedPart(to: root, SCNBox(width: 0.02, height: 0.1, length: 0.03, chamferRadius: 0), iron, at: SCNVector3(0, 1.43, 0.135), name: "soldierNasal")
        addNamedPart(to: root, SCNBox(width: 0.08, height: 0.12, length: 0.04, chamferRadius: 0.01), faction, at: SCNVector3(0, 1.62, -0.02), name: "soldierPlume")
    case .mountedArcher:
        addNamedPart(to: root, SCNSphere(radius: 0.14), teamArmor, at: SCNVector3(0, helmY, 0), scale: SCNVector3(1, 0.62, 1), name: "soldierHelm")
        addNamedPart(to: root, SCNBox(width: 0.07, height: 0.16, length: 0.04, chamferRadius: 0.01), faction, at: SCNVector3(0, 1.66, -0.03), name: "soldierPlume")
    case .lancer:
        addNamedPart(to: root, SCNSphere(radius: 0.15), teamArmor, at: SCNVector3(0, helmY, 0), scale: SCNVector3(1, 0.8, 1), name: "soldierHelm")
        addNamedPart(to: root, SCNBox(width: 0.025, height: 0.12, length: 0.04, chamferRadius: 0), iron, at: SCNVector3(0, 1.42, 0.14), name: "soldierNasal")
        addNamedPart(to: root, SCNBox(width: 0.06, height: 0.18, length: 0.05, chamferRadius: 0.01), faction, at: SCNVector3(0, 1.68, -0.02), name: "soldierPlume")
    case .heavyInfantry, .knight:
        addNamedPart(to: root, SCNBox(width: 0.28, height: 0.28, length: 0.28, chamferRadius: 0.06), teamArmor, at: SCNVector3(0, helmY, 0), name: "soldierHelm")
        addNamedPart(to: root, SCNBox(width: 0.18, height: 0.06, length: 0.04, chamferRadius: 0), iron, at: SCNVector3(0, 1.44, 0.14), name: "soldierVisor")
        addNamedPart(to: root, SCNBox(width: 0.1, height: 0.16, length: 0.05, chamferRadius: 0.01), faction, at: SCNVector3(0, 1.7, -0.02), name: "soldierPlume")
    }

    addNamedPart(to: root, SCNBox(width: type.hasArmor ? 0.46 : 0.36, height: 0.06, length: type.hasArmor ? 0.24 : 0.2, chamferRadius: 0.01), teamDark, at: SCNVector3(0, 0.9, 0), name: "soldierBelt")

    if type.hasArmor {
        addNamedPart(to: root, SCNBox(width: 0.46, height: 0.34, length: 0.26, chamferRadius: 0.05), teamArmor, at: SCNVector3(0, 1.16, 0), name: "soldierArmor")
        addNamedPart(to: root, SCNBox(width: 0.14, height: 0.1, length: 0.18, chamferRadius: 0.03), teamArmor, at: SCNVector3(-0.3, 1.28, 0), name: "soldierPauldronL")
        addNamedPart(to: root, SCNBox(width: 0.14, height: 0.1, length: 0.18, chamferRadius: 0.03), teamArmor, at: SCNVector3(0.3, 1.28, 0), name: "soldierPauldronR")
        addNamedPart(to: root, SCNBox(width: 0.4, height: 0.16, length: 0.22, chamferRadius: 0.03), leather, at: SCNVector3(0, 0.96, 0), name: "soldierLeatherSkirt")
        addNamedPart(to: root, SCNBox(width: 0.12, height: 0.22, length: 0.08, chamferRadius: 0.02), boot, at: SCNVector3(-0.11, 0.42, 0.02), name: "soldierGreaveL")
        addNamedPart(to: root, SCNBox(width: 0.12, height: 0.22, length: 0.08, chamferRadius: 0.02), boot, at: SCNVector3(0.11, 0.42, 0.02), name: "soldierGreaveR")
    } else if type == .armoredArcher {
        addNamedPart(to: root, SCNBox(width: 0.36, height: 0.26, length: 0.2, chamferRadius: 0.03), teamArmor, at: SCNVector3(0, 1.12, 0), name: "soldierArmor")
    }

    addWeapon(type, to: root, iron: iron, wood: leather)
    if type.hasShield {
        let shieldR: CGFloat = type.hasArmor ? 0.26 : 0.22
        let shield = SCNCylinder(radius: shieldR, height: type.hasArmor ? 0.04 : 0.03)
        let node = addNamedPart(to: root, shield, faction, at: SCNVector3(type.hasArmor ? -0.34 : -0.3, 1.05, 0.06), name: "soldierShield")
        node.eulerAngles = SCNVector3(CGFloat.pi / 2, 0, 0)
        addNamedPart(to: root, SCNSphere(radius: 0.04), iron, at: SCNVector3(type.hasArmor ? -0.34 : -0.3, 1.05, 0.08), name: "soldierShieldBoss")
    }
}

private func addWeapon(_ type: SoldierType, to root: SCNNode, iron: NSColor, wood: NSColor) {
    switch type.mainWeapon {
    case .spear:
        let tall: CGFloat = type == .lancer ? 2.25 : 1.9
        let midY: CGFloat = type == .lancer ? 1.2 : 1.05
        let tipY: CGFloat = midY + tall / 2 + 0.08
        let shaft = addNamedPart(to: root, SCNCylinder(radius: type == .lancer ? 0.024 : 0.02, height: tall), wood, at: SCNVector3(0.32, midY, 0.12), name: "soldierSpear")
        if type == .lancer {
            shaft.eulerAngles = SCNVector3(0.15, 0, -0.08)
        }
        addNamedPart(to: root, SCNCone(topRadius: 0, bottomRadius: 0.04, height: 0.16), iron, at: SCNVector3(0.32, tipY, 0.12), name: "soldierSpearTip")
    case .bow:
        let bow = SCNTorus(ringRadius: type == .mountedArcher ? 0.32 : 0.36, pipeRadius: 0.015)
        let node = addNamedPart(to: root, bow, wood, at: SCNVector3(0.32, 1.1, 0.05), name: "soldierBow")
        node.eulerAngles = SCNVector3(0, 0, CGFloat.pi / 2)
        node.scale = SCNVector3(1, 1, 0.35)
        addNamedPart(to: root, SCNCylinder(radius: 0.05, height: 0.4), wood, at: SCNVector3(0.05, 1.2, -0.13), name: "soldierQuiver")
        if type == .armoredArcher {
            addNamedPart(to: root, SCNBox(width: 0.08, height: 0.18, length: 0.06, chamferRadius: 0.01), wood, at: SCNVector3(-0.08, 1.28, -0.14), name: "soldierQuiverExtra")
        }
    case .crossbow:
        addNamedPart(to: root, SCNBox(width: 0.08, height: 0.07, length: 0.62, chamferRadius: 0.015), wood, at: SCNVector3(0.32, 1.12, 0.08), name: "soldierCrossbowStock")
        addNamedPart(to: root, SCNBox(width: 0.52, height: 0.035, length: 0.045, chamferRadius: 0.008), iron, at: SCNVector3(0.32, 1.16, 0.28), name: "soldierCrossbowProd")
        let cord = addNamedPart(to: root, SCNCylinder(radius: 0.008, height: 0.46), NSColor(white: 0.82, alpha: 1), at: SCNVector3(0.32, 1.16, 0.16), name: "soldierCrossbowString")
        cord.eulerAngles = SCNVector3(0, 0, CGFloat.pi / 2)
        addNamedPart(to: root, SCNCylinder(radius: 0.012, height: 0.34), wood, at: SCNVector3(0.32, 1.17, 0.12), name: "soldierCrossbowBolt").eulerAngles.x = .pi / 2
    default:
        let bladeH: CGFloat = type == .knight ? 0.7 : 0.6
        addNamedPart(to: root, SCNBox(width: type.hasArmor ? 0.05 : 0.04, height: bladeH, length: 0.015, chamferRadius: 0), iron, at: SCNVector3(0.32, 0.85, 0.15), name: "soldierSword")
        addNamedPart(to: root, SCNBox(width: 0.16, height: 0.03, length: 0.03, chamferRadius: 0), wood, at: SCNVector3(0.32, 0.85 + bladeH / 2, 0.15), name: "soldierSwordGuard")
    }
}

@discardableResult
private func addNamedPart(
    to root: SCNNode,
    _ geometry: SCNGeometry,
    _ color: NSColor,
    at position: SCNVector3,
    scale: SCNVector3 = SCNVector3(1, 1, 1),
    name: String
) -> SCNNode {
    let node = addPart(to: root, geometry, color, at: position, scale: scale)
    node.name = name
    return node
}

@discardableResult
private func addPart(to root: SCNNode, _ geometry: SCNGeometry, _ color: NSColor, at position: SCNVector3, scale: SCNVector3 = SCNVector3(1, 1, 1)) -> SCNNode {
    let mat = SCNMaterial()
    mat.diffuse.contents = color
    mat.lightingModel = .blinn
    geometry.materials = [mat]
    let node = SCNNode(geometry: geometry)
    node.position = position
    node.scale = scale
    node.categoryBitMask = 1
    root.addChildNode(node)
    return node
}

private func personLimb(name: String, length: CGFloat, radius: CGFloat, color: NSColor, at pivot: SCNVector3) -> SCNNode {
    let joint = SCNNode()
    joint.name = name
    joint.position = pivot
    joint.categoryBitMask = 1
    let cap = SCNCapsule(capRadius: radius, height: length)
    let mat = SCNMaterial()
    mat.diffuse.contents = color
    mat.lightingModel = .blinn
    cap.materials = [mat]
    let node = SCNNode(geometry: cap)
    node.position = SCNVector3(0, -length / 2, 0)
    node.categoryBitMask = 1
    joint.addChildNode(node)
    return joint
}

private func personColor(hex: String) -> NSColor {
    var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.hasPrefix("#") { s.removeFirst() }
    guard s.count == 6, let num = UInt64(s, radix: 16) else { return .brown }
    return NSColor(red: CGFloat((num >> 16) & 0xFF) / 255, green: CGFloat((num >> 8) & 0xFF) / 255, blue: CGFloat(num & 0xFF) / 255, alpha: 1)
}
