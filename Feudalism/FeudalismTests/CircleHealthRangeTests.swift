import AppKit
import Foundation
import SceneKit
import Testing
@testable import Feudalism

@Suite("CircleHealthRange")
struct CircleHealthRangeTests {

    @Test("range display is a light red transparent outline, not a filled disc")
    func rangeCircleMaterialIsLightRedAndTransparent() {
        let node = makeRangeCircleNode(range: 6)
        #expect(node.name == "rangeCircle")
        #expect(node.childNodes.isEmpty)
        #expect((node.geometry is SCNCylinder) == false)
        let material = node.geometry?.firstMaterial
        #expect(material != nil)
        let color = sceneColor(material?.diffuse.contents)
        #expect(color != nil)
        guard let color else { return }
        #expect(color.redComponent > 0.7)
        #expect(color.redComponent > color.greenComponent)
        #expect(color.redComponent > color.blueComponent)
        #expect(color.greenComponent > 0.25)
        #expect(color.blueComponent > 0.25)
        #expect(color.alphaComponent < 0.55)
        #expect(color.alphaComponent > 0.08)
        #expect((material?.transparency ?? 0) > 0.5)
        let yellow = color.greenComponent > 0.7 && color.blueComponent < 0.35
        #expect(yellow == false)
        let radius = rangeOutlineWorldRadius(of: node)
        #expect(radius != nil)
        #expect(abs((radius ?? 0) - 6) < 0.001)
        let rim = outlineRadii(of: node.geometry)
        #expect(rim != nil)
        guard let rim else { return }
        #expect(rim.min > 5.7)
        #expect(rim.max < 6.3)
        #expect(rim.min > 0.5)
    }

    @Test("an unmarked soldier has no health circle")
    func unmarkedSoldierHasNoHealthCircle() {
        let person = placedSoldier(health: 100, marked: false)
        #expect(person.childNode(withName: "healthCircle", recursively: false) == nil)
        #expect(soldierHealthCircleShare(on: person) == nil)
        #expect(person.childNode(withName: "selectionRing", recursively: false) == nil)
    }

    @Test("a marked soldier at 100% health has a full health circle")
    func fullHealthShowsFullCircle() {
        let person = placedSoldier(health: 100, marked: true)
        #expect(person.childNode(withName: "healthCircle", recursively: false) != nil)
        #expect(soldierHealthCircleShare(on: person) == 1)
        let share = angularShare(of: person.childNode(withName: "healthCircle", recursively: false)?.geometry)
        #expect(share != nil)
        #expect(abs((share ?? 0) - 1) < 0.08)
    }

    @Test("a marked soldier at 50% health has a half health circle")
    func halfHealthShowsHalfCircle() {
        let person = placedSoldier(health: 50, marked: true)
        #expect(person.childNode(withName: "healthCircle", recursively: false) != nil)
        #expect(soldierHealthCircleShare(on: person) == 0.5)
        let share = angularShare(of: person.childNode(withName: "healthCircle", recursively: false)?.geometry)
        #expect(share != nil)
        #expect(abs((share ?? 0) - 0.5) < 0.08)
    }

    @Test("the health bar above the soldier is no longer used")
    func overheadHealthBarIsGone() {
        let person = placedSoldier(health: 80, marked: true)
        #expect(person.childNode(withName: "soldierHealth", recursively: true) == nil)
        #expect(person.childNode(withName: "healthCircle", recursively: false) != nil)
        #expect(person.childNode(withName: "selectionRing", recursively: false) != nil)
        let healthY = person.childNode(withName: "healthCircle", recursively: false)?.position.y ?? 99
        #expect(healthY < 0.2)
    }

    @Test("many selected ranged soldiers draw only the farthest range outline")
    func manySelectedSoldiersDrawOnlyFarthestOutline() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 20, type: .archer))
        state.people.add(soldier(id: "a-bow-2", faction: "alpha", row: 24, col: 20, type: .archer))
        state.people.add(soldier(id: "a-spear", faction: "alpha", row: 22, col: 22, type: .spearman))
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 21, col: 21, type: .swordsman))
        state.markedPeople = [
            MarkedPerson(id: "a-bow", name: "Strijelac", colorHex: "FFFFFF"),
            MarkedPerson(id: "a-bow-2", name: "Strijelac", colorHex: "FFFFFF"),
            MarkedPerson(id: "a-spear", name: "Kopljanik", colorHex: "FFFFFF"),
            MarkedPerson(id: "a-sword", name: "Mačevalac", colorHex: "FFFFFF")
        ]
        state.toggleArcherRangeCircles()
        let circles = state.selectedRangeCircles()
        #expect(circles.count == 1)
        #expect((circles.first?.range ?? 0) > CombatRules.bowRange)
        #expect((circles.first?.range ?? 0) >= 8)

        let root = SCNNode()
        let map = GameMap(rows: 40, cols: 40)
        refreshRangeCircles(
            on: root,
            circles: circles,
            rows: 40,
            cols: 40,
            gameMap: map,
            viewUnderground: false
        )
        let drawn = root.childNodes.filter { $0.name?.hasPrefix("range-") == true }
        #expect(drawn.count == 1)
        let outline = drawn.first?.childNode(withName: "rangeCircle", recursively: false)
        #expect(outline != nil)
        #expect((outline?.geometry is SCNCylinder) == false)
        let radius = rangeOutlineWorldRadius(of: outline ?? SCNNode())
        #expect(radius != nil)
        #expect(abs(Double(radius ?? 0) - (circles.first?.range ?? 0)) < 0.001)

        refreshRangeCircles(
            on: root,
            circles: [],
            rows: 40,
            cols: 40,
            gameMap: map,
            viewUnderground: false
        )
        #expect(root.childNodes.filter { $0.name?.hasPrefix("range-") == true }.isEmpty)
    }

    @Test("a melee-only selection shows no ranged outline")
    func meleeOnlySelectionShowsNoRangeOutline() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 20, type: .swordsman))
        state.people.add(soldier(id: "a-knight", faction: "alpha", row: 21, col: 20, type: .knight))
        state.markedPeople = [
            MarkedPerson(id: "a-sword", name: "Mačevalac", colorHex: "FFFFFF"),
            MarkedPerson(id: "a-knight", name: "Vitez", colorHex: "FFFFFF")
        ]
        #expect(state.selectionShowsBowRangeButton() == false)
        state.showsArcherRangeCircles = true
        #expect(state.selectedRangeCircles().isEmpty)
    }

    private func placedSoldier(health: Double, marked: Bool) -> SCNNode {
        let root = SCNNode()
        let map = GameMap(rows: 16, cols: 16)
        var snap = PersonRenderSnapshot(
            id: "a-sword",
            colorHex: "FFFFFF",
            role: .soldier,
            soldierType: .swordsman,
            row: 4,
            col: 4,
            facing: 0.4,
            moving: false,
            walkPhase: 0,
            visible: true,
            layer: .surface,
            healthPercent: health
        )
        snap.marked = marked
        syncPeople(on: root, snapshots: [snap], rows: 16, cols: 16, gameMap: map)
        guard let person = root.childNode(withName: "person-a-sword", recursively: false) else {
            Issue.record("Vojnik se nije pojavio na sceni")
            return SCNNode()
        }
        return person
    }

    private func makeMatch() -> GameState {
        let state = GameState(mapSize: .size200)
        state.isSandboxPlay = false
        state.campaign = .standard
        state.setRealms([
            Realm(id: "alpha", name: "Alpha", lordType: .human),
            Realm(id: "beta", name: "Beta", lordType: .computer)
        ])
        state.realmSeats.restoreSeats([
            seat(id: "alpha", name: "Alpha", kingRow: 4, kingCol: 4, player: true),
            seat(id: "beta", name: "Beta", kingRow: 10, kingCol: 11, player: false)
        ])
        state.resetRelations()
        return state
    }

    private func seat(id: String, name: String, kingRow: Double, kingCol: Double, player: Bool) -> RealmSeat {
        RealmSeat(
            id: id,
            realmIds: [id],
            displayName: name,
            colorHex: player ? "2E86AB" : "E74C3C",
            castleRow: kingRow,
            castleCol: kingCol,
            kingRow: kingRow,
            kingCol: kingCol,
            destinationRow: Int(kingRow),
            destinationCol: Int(kingCol),
            patrolIndex: 0,
            pauseRemaining: 0,
            walkPhase: 0,
            facing: 0,
            kingHealthPercent: 100,
            kingAlive: true,
            isPlayerFaction: player
        )
    }

    private func soldier(id: String, faction: String, row: Double, col: Double, type: SoldierType) -> Person {
        Person(
            id: id,
            factionId: faction,
            colorHex: "FFFFFF",
            role: .soldier,
            activity: .soldierIdle,
            row: row,
            col: col,
            targetRow: row,
            targetCol: col,
            healthPercent: 100,
            weapon: type.mainWeapon,
            soldierType: type
        )
    }

    private func sceneColor(_ contents: Any?) -> NSColor? {
        if let color = contents as? NSColor {
            return color.usingColorSpace(.sRGB) ?? color
        }
        return nil
    }

    /// Najmanji i najveći polumjer vrhova obruba. Puni disk bi imao vrhove blizu središta.
    private func outlineRadii(of geometry: SCNGeometry?) -> (min: Double, max: Double)? {
        guard let source = geometry?.sources(for: .vertex).first, source.vectorCount > 2 else { return nil }
        var minR = Double.greatestFiniteMagnitude
        var maxR = 0.0
        source.data.withUnsafeBytes { raw in
            for i in 0..<source.vectorCount {
                let base = source.dataOffset + i * source.dataStride
                let x = Double(raw.load(fromByteOffset: base, as: Float.self))
                let z = Double(raw.load(fromByteOffset: base + MemoryLayout<Float>.size * 2, as: Float.self))
                let r = hypot(x, z)
                minR = min(minR, r)
                maxR = max(maxR, r)
            }
        }
        return (minR, maxR)
    }

    /// Udio punog kruga prema kutu vrhova geometrije, ne prema zapisanom imenu.
    private func angularShare(of geometry: SCNGeometry?) -> Double? {
        guard let source = geometry?.sources(for: .vertex).first, source.vectorCount > 2 else { return nil }
        var angles: [Double] = []
        source.data.withUnsafeBytes { raw in
            for i in 0..<source.vectorCount {
                let base = source.dataOffset + i * source.dataStride
                let x = Double(raw.load(fromByteOffset: base, as: Float.self))
                let z = Double(raw.load(fromByteOffset: base + MemoryLayout<Float>.size * 2, as: Float.self))
                angles.append(atan2(z, x))
            }
        }
        let unique = Array(Set(angles.map { ($0 * 1000).rounded() / 1000 })).sorted()
        guard unique.count >= 2 else { return nil }
        var maxGap = unique[0] + 2 * Double.pi - unique[unique.count - 1]
        for i in 1..<unique.count {
            maxGap = max(maxGap, unique[i] - unique[i - 1])
        }
        return min(1, max(0, 1 - maxGap / (2 * Double.pi)))
    }
}
