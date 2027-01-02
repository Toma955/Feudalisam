import Foundation
import Testing
@testable import Feudalism

@Suite("Combat")
struct CombatTests {

    @Test("enemy soldiers in melee lose health")
    func soldiersLoseHealth() {
        let state = makeDuel()
        let beforeA = state.people.person(id: "a-sword")!.healthPercent
        let beforeB = state.people.person(id: "b-sword")!.healthPercent
        state.tickCombat()
        #expect(state.people.person(id: "a-sword")!.healthPercent < beforeA)
        #expect(state.people.person(id: "b-sword")!.healthPercent < beforeB)
    }

    @Test("allied soldiers do not fight")
    func alliesDoNotFight() {
        let state = makeDuel()
        // Vojna kampanja ne mijenja odnose; savez postoji samo u ekonomskoj.
        state.campaign = CampaignSettings(type: .economic, economicTarget: 100_000)
        #expect(state.setRelation(.ally, between: "alpha", and: "beta") == nil)
        state.tickCombat()
        #expect(state.people.person(id: "a-sword")!.healthPercent == 100)
        #expect(state.people.person(id: "b-sword")!.healthPercent == 100)
    }

    @Test("a soldier can kill an enemy king and military victory finishes")
    func kingDeathEndsMilitaryCampaign() {
        let state = makeDuel(includeSoldiers: false)
        state.people.add(soldier(id: "a-sword", faction: "alpha", row: 10, col: 10, type: .knight))
        // Kralj beta stoji na (10, 11), u dometu viteza.
        var guardTicks = 0
        while state.seat(of: "beta")?.kingAlive == true, guardTicks < 40 {
            state.tickCombat()
            guardTicks += 1
        }
        #expect(state.seat(of: "beta")?.kingAlive == false)
        #expect(state.realms.first(where: { $0.id == "beta" })?.isDefeated == true)
        state.checkCampaignVictory()
        #expect(state.campaignResult?.reason == .enemiesDead)
        #expect(state.campaignResult?.playerWon == true)
    }

    @Test("click marks one soldier and a map order sends him walking")
    func selectAndSendSoldier() {
        let state = makeDuel()
        state.bindMatchRuntimes()
        state.markClickedPerson(id: "a-sword")
        #expect(state.markedPeople.map(\.id) == ["a-sword"])
        let start = state.people.person(id: "a-sword")!
        state.sendMarkedSoldiers(row: 24, col: 20)
        let ordered = state.people.person(id: "a-sword")!
        #expect(ordered.activity == .soldierMoving)
        #expect(ordered.targetRow != start.row || ordered.targetCol != start.col)
        #expect(state.markedPeople.map(\.id) == ["a-sword"])
        #expect(state.groundMark == nil)
        state.people.advance(dt: 1)
        let walked = state.people.person(id: "a-sword")!
        #expect(walked.row != start.row || walked.col != start.col)
    }

    @Test("sandbox play still damages enemy soldiers")
    func sandboxCombatRuns() {
        let state = makeDuel()
        state.isSandboxPlay = true
        let before = state.people.person(id: "b-sword")!.healthPercent
        state.tickCombat()
        #expect(state.people.person(id: "b-sword")!.healthPercent < before)
    }

    @Test("map editor does not run combat")
    func mapEditorSkipsCombat() {
        let state = makeDuel()
        state.isMapEditorMode = true
        state.tickCombat()
        #expect(state.people.person(id: "a-sword")!.healthPercent == 100)
        #expect(state.people.person(id: "b-sword")!.healthPercent == 100)
    }

    @Test("a soldier at 0 health dies and leaves the map and the selection")
    func soldierDiesAtZeroHealth() {
        let state = makeDuel()
        state.markClickedPerson(id: "a-sword")
        state.people.update(id: "a-sword") { $0.healthPercent = 10 }
        state.tickCombat()
        #expect(state.people.person(id: "a-sword") == nil)
        #expect(state.people.copySnapshots().contains(where: { $0.id == "a-sword" }) == false)
        #expect(state.markedPeople.contains(where: { $0.id == "a-sword" }) == false)
        #expect(state.people.person(id: "b-sword") != nil)
    }

    @Test("a king at 0 health ends that kingdom and removes its soldiers from the fight")
    func kingAtZeroEndsKingdomAndRemovesSoldiers() {
        let state = makeDuel()
        let betaBefore = state.people.people.filter { $0.factionId == "beta" && $0.role == .soldier }.count
        #expect(betaBefore > 0)
        _ = state.realmSeats.damageKing(factionId: "beta", amount: 100)
        #expect(state.seat(of: "beta")?.kingHealthPercent == 0)
        state.killKing(factionId: "beta")
        #expect(state.seat(of: "beta")?.kingAlive == false)
        #expect(state.realms.first(where: { $0.id == "beta" })?.isDefeated == true)
        #expect(state.people.people.filter { $0.factionId == "beta" }.isEmpty)
        let alphaHealth = state.people.person(id: "a-sword")!.healthPercent
        state.tickCombat()
        #expect(state.people.person(id: "a-sword")!.healthPercent == alphaHealth)
        #expect(state.people.person(id: "b-sword") == nil)
    }

    @Test("the last living king wins the military match")
    func lastLivingKingWins() {
        let state = makeDuel(includeSoldiers: false)
        _ = state.realmSeats.damageKing(factionId: "beta", amount: 100)
        state.killKing(factionId: "beta")
        state.checkCampaignVictory()
        #expect(state.campaignResult?.playerWon == true)
        #expect(state.campaignResult?.winners.contains("alpha") == true)
        #expect(state.campaignResult?.title == "Pobjeda!")
    }

    @Test("player defeat when the other king is the last one standing")
    func lastEnemyKingIsDefeat() {
        let state = makeDuel(includeSoldiers: false)
        _ = state.realmSeats.damageKing(factionId: "alpha", amount: 100)
        state.killKing(factionId: "alpha")
        state.checkCampaignVictory()
        #expect(state.campaignResult?.playerWon == false)
        #expect(state.campaignResult?.title == "Poraz")
    }

    @Test("the last living allied group wins, and the player sees victory or defeat from that")
    func lastLivingAlliedGroupWins() {
        let state = makeTriple()
        state.campaign = CampaignSettings(type: .economic, economicTarget: 100_000)
        #expect(state.setRelation(.ally, between: "alpha", and: "ally") == nil)
        state.campaign = .standard
        _ = state.realmSeats.damageKing(factionId: "enemy", amount: 100)
        state.killKing(factionId: "enemy")
        state.checkCampaignVictory()
        #expect(state.remainingLivingSides().count == 1)
        #expect(state.campaignResult?.playerWon == true)
        #expect(state.campaignResult?.title == "Pobjeda!")

        let fallen = makeTriple()
        fallen.campaign = CampaignSettings(type: .economic, economicTarget: 100_000)
        #expect(fallen.setRelation(.ally, between: "alpha", and: "ally") == nil)
        fallen.campaign = .standard
        _ = fallen.realmSeats.damageKing(factionId: "alpha", amount: 100)
        fallen.killKing(factionId: "alpha")
        fallen.checkCampaignVictory()
        #expect(fallen.campaignResult?.playerWon == false)
        #expect(fallen.campaignResult?.title == "Poraz")
    }

    @Test("an archer hit is a bow shot, a melee hit is not")
    func archerHitIsBowShot() {
        let state = makeDuel(includeSoldiers: false)
        state.people.add(soldier(id: "a-bow", faction: "alpha", row: 20, col: 20, type: .archer))
        state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 24, type: .swordsman))
        state.tickCombat()
        #expect(state.lastCombatShots.contains { $0.shooterId == "a-bow" && $0.isBow })
        #expect(state.people.person(id: "b-sword")!.healthPercent == 100)
        state.landPendingBowHits()
        #expect(state.people.person(id: "b-sword")!.healthPercent < 100)

        let melee = makeDuel()
        melee.tickCombat()
        #expect(melee.lastCombatShots.contains { $0.isBow } == false)
        #expect(melee.lastCombatShots.contains { $0.shooterId == "a-sword" && $0.isBow == false })
    }

    @Test("stepMatch resolves combat before the campaign check")
    func stepMatchKillsKing() {
        let state = makeDuel(includeSoldiers: false)
        state.isShowingMainMenu = false
        state.isLevelReady = true
        state.isMapEditorMode = false
        state.isGamePaused = false
        state.autoSaveEnabled = false
        state.aiEnabled = false
        state.people.add(soldier(id: "a-knight", faction: "alpha", row: 10, col: 10, type: .knight))
        var guardTicks = 0
        while state.campaignResult == nil, guardTicks < 40 {
            state.stepMatch()
            guardTicks += 1
        }
        #expect(state.seat(of: "beta")?.kingAlive == false)
        #expect(state.campaignResult?.reason == .enemiesDead)
        #expect(state.campaignResult?.winners.contains("alpha") == true)
    }

    private func makeDuel(includeSoldiers: Bool = true) -> GameState {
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
        if includeSoldiers {
            state.people.add(soldier(id: "a-sword", faction: "alpha", row: 20, col: 20, type: .swordsman))
            state.people.add(soldier(id: "b-sword", faction: "beta", row: 20, col: 21, type: .swordsman))
        }
        return state
    }

    private func makeTriple() -> GameState {
        let state = GameState(mapSize: .size200)
        state.isSandboxPlay = false
        state.campaign = .standard
        state.setRealms([
            Realm(id: "alpha", name: "Alpha", lordType: .human),
            Realm(id: "ally", name: "Ally", lordType: .computer),
            Realm(id: "enemy", name: "Enemy", lordType: .computer)
        ])
        state.realmSeats.restoreSeats([
            seat(id: "alpha", name: "Alpha", kingRow: 4, kingCol: 4, player: true),
            seat(id: "ally", name: "Ally", kingRow: 8, kingCol: 8, player: false),
            seat(id: "enemy", name: "Enemy", kingRow: 16, kingCol: 16, player: false)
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
}
