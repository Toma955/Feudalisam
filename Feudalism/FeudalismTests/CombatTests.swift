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
