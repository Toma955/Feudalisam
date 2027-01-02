import Foundation
import Testing
@testable import Feudalism

@Suite("SoldierSpeedAndBowRange")
struct SoldierSpeedAndBowRangeTests {

    @Test("archers are the fastest, cavalry are quicker than before, and crossbowmen sit in the middle of the foot soldiers")
    func speedsFollowTheNewOrder() {
        #expect(SoldierType.archer.speedFactor == 2.2)
        #expect(SoldierType.mountedArcher.speedFactor == 2.05)
        #expect(SoldierType.lancer.speedFactor == 1.9)
        #expect(SoldierType.knight.speedFactor == 1.7)
        #expect(SoldierType.crossbowman.speedFactor == 1.35)

        #expect(SoldierType.spearman.speedFactor == 1.3)
        #expect(SoldierType.armoredArcher.speedFactor == 1.1)
        #expect(SoldierType.swordsman.speedFactor == 1.1)
        #expect(SoldierType.shieldSpearman.speedFactor == 1.0)
        #expect(SoldierType.shieldSwordsman.speedFactor == 0.9)
        #expect(SoldierType.heavyInfantry.speedFactor == 0.75)

        #expect(SoldierType.archer.speedFactor > SoldierType.mountedArcher.speedFactor)
        #expect(SoldierType.mountedArcher.speedFactor > SoldierType.lancer.speedFactor)
        #expect(SoldierType.lancer.speedFactor > SoldierType.knight.speedFactor)
        #expect(SoldierType.knight.speedFactor > SoldierType.crossbowman.speedFactor)
        #expect(SoldierType.crossbowman.speedFactor > SoldierType.spearman.speedFactor)
        #expect(SoldierType.crossbowman.speedFactor < SoldierType.archer.speedFactor)
        for type in SoldierType.allCases where type.isMounted {
            #expect(type.speedFactor < SoldierType.archer.speedFactor)
        }
    }

    @Test("a fast archer is not described as a horse, and mounted types keep the horse label")
    func speedTextDoesNotCallAFootArcherAHorse() {
        #expect(SoldierType.archer.speedText.contains("konj") == false)
        #expect(SoldierType.archer.isMounted == false)
        #expect(SoldierType.mountedArcher.speedText.contains("konj"))
        #expect(SoldierType.lancer.speedText.contains("konj"))
        #expect(SoldierType.knight.speedText.contains("konj"))
        for type in SoldierType.allCases where type.isMounted == false {
            #expect(type.speedText.contains("konj") == false)
        }
    }

    @Test("bow range is doubled for every bow user, and the crossbow reaches 20 percent farther")
    func bowRangeDoublesAndCrossbowIsTwentyPercentFarther() {
        #expect(CombatRules.bowRange == 12)
        #expect(CombatRules.crossbowRange == 14.4)
        #expect(abs(CombatRules.crossbowRange - CombatRules.bowRange * 1.2) < 0.0001)
        #expect(CombatRules.range(of: person(type: .archer)) == CombatRules.bowRange)
        #expect(CombatRules.range(of: person(type: .armoredArcher)) == CombatRules.bowRange)
        #expect(CombatRules.range(of: person(type: .mountedArcher)) == CombatRules.bowRange)
        #expect(CombatRules.range(of: person(type: .crossbowman)) == CombatRules.crossbowRange)
        #expect(CombatRules.longestRangedReach == CombatRules.crossbowRange)
        #expect(SoldierCombatBehavior.fightCircleRadius == 6)
        #expect(SoldierCombatBehavior.fightCircleRadius != CombatRules.bowRange)
    }

    @Test("an ordered archer shot uses the doubled bow range, and a selected archer shows that outline")
    func orderedArcherShotAndRangeCircleUseDoubledRange() {
        let inRange = makeMatch()
        inRange.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 20, type: .archer))
        inRange.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 32, type: .swordsman))
        inRange.markClickedPerson(id: "a-bow")
        #expect(hypot(32.0 - 20.0, 20.0 - 20.0) == CombatRules.bowRange)
        #expect(inRange.orderMarkedBowAttack(targetId: "b-sword"))
        #expect(inRange.lastCombatShots.contains {
            $0.shooterId == "a-bow" && $0.projectile == .arrow && $0.toRow == 20 && $0.toCol == 32
        })
        inRange.toggleArcherRangeCircles()
        #expect(inRange.selectedRangeCircles().first?.range == CombatRules.bowRange)
        #expect(inRange.selectedRangeCircles().first?.range == 12)

        let pastBow = makeMatch()
        pastBow.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 20, type: .archer))
        pastBow.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 33, type: .swordsman))
        pastBow.markClickedPerson(id: "a-bow")
        #expect(hypot(33.0 - 20.0, 20.0 - 20.0) > CombatRules.bowRange)
        #expect(pastBow.orderMarkedBowAttack(targetId: "b-sword"))
        #expect(pastBow.lastCombatShots.contains { $0.shooterId == "a-bow" } == false)
        #expect(pastBow.people.person(id: "a-bow")?.activity == .soldierMoving)
    }

    @Test("an ordered crossbow shot uses the new 14.4 range, and a selected crossbowman shows that outline")
    func orderedCrossbowShotAndRangeCircleUseNewRange() {
        let state = makeMatch()
        state.people.add(soldier(id: "a-cross", faction: "alpha", row: 20, col: 20, type: .crossbowman))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 34, type: .swordsman))
        let distance = hypot(34.0 - 20.0, 20.0 - 20.0)
        #expect(distance > CombatRules.bowRange)
        #expect(distance <= CombatRules.crossbowRange)
        state.markClickedPerson(id: "a-cross")
        #expect(state.orderMarkedBowAttack(targetId: "b-sword"))
        #expect(state.lastCombatShots.contains {
            $0.shooterId == "a-cross" && $0.projectile == .bolt && $0.toRow == 20 && $0.toCol == 34
        })
        state.toggleArcherRangeCircles()
        #expect(state.selectedRangeCircles().first?.range == CombatRules.crossbowRange)
        #expect(state.selectedRangeCircles().first?.range == 14.4)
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

    private func person(type: SoldierType) -> Person {
        soldier(id: type.id, faction: "alpha", row: 10, col: 10, type: type)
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
}
