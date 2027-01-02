//
//  AILordRulebook.swift
//  Feudalism
//
//  Opća pravila igre u bilježnici AI lordova: građevine, recepti, ograničenja i cjenik.
//  Ista su za sve lordove i za igrača. Ne spremaju se – uvijek se slažu iz kataloga igre,
//  pa prate svaku promjenu cjenika, recepata ili dimenzija. Format je JSON (Swift i Python).
//

import Foundation

struct AILordRulebook: Codable, Equatable {
    var buildings: [BuildingRule]
    var goods: [GoodRule]
    var seasons: SeasonRules
    var storage: [StorageRule]
    var population: PopulationRules
    var army: ArmyRules
    var happiness: HappinessRule
    var match: MatchRules
    var workplaces: WorkplaceRules
    var campaigns: [CampaignRule]
    /// Katalog Načini igre (solo, infinity, rat, ekonomija, diplomacija).
    var playModes: [PlayModeRule]
    /// Katalog Ograničenja — zakon za igrača i AI.
    var limits: LimitsRules
    /// Katalog Teren — površina, voda, brzina, lanac podloge.
    var terrain: TerrainRulesBlock
    /// Svi potezi koje lord može odigrati: sagradi kuću/farmu/oružarnicu, obuci, porez, savez…
    var actions: [ActionRule]

    struct TerrainRulesBlock: Codable, Equatable {
        let roadSpeedFactor: Double
        let slopeSpeedFactor: Double
        let roadAndSlopeSpeedFactor: Double
        let swampIfPassableSpeedFactor: Double
        let seaDepthMin: Double
        let seaDepthMax: Double
        let seaDepthDefault: Double
        let minPadCoverage: Double
        let surfaces: [TerrainSurfaceRule]
    }

    struct TerrainSurfaceRule: Codable, Equatable, Identifiable {
        let id: String
        let name: String
        let group: String
        let waterKind: String
        let depthMin: Double
        let depthMax: Double
        let depthDefault: Double
        let passable: Int
        let speedFactor: Double
        let buildChain: String
    }

    struct PlayModeRule: Codable, Equatable, Identifiable {
        let id: String
        let order: Int
        let title: String
        let detail: String
        let hasEnemies: Int
        let escalatingWaves: Int
        let code: Int
    }

    struct LimitsRules: Codable, Equatable {
        let maxSoldiers: Int
        let maxGold: Int
    }

    struct BuildingRule: Codable, Equatable, Identifiable {
        var id: String { objectId }
        let objectId: String
        let name: String
        /// Vrsta u katalogu (npr. „Smočnica”, „Trgovina”, „Farma”).
        let kind: String
        /// Grupa: farme / hrana / industrija / infrastruktura / ukrasi / resursi…
        let group: String
        let category: String
        let width: Int
        let height: Int
        let isFlammable: Bool
        let maxHealth: Int
        let fireDamagePerTick: Int
        /// Roba → količina. Prazno = besplatno.
        let price: [String: Int]
        let costStone: Int
        let costWood: Int
        let costIron: Int
        let costGold: Int
        /// Koliko radnika treba da bude operativna (0 = bez radnika).
        let workers: Int
        /// nil = nije radno mjesto.
        let work: WorkRule?
        /// "armory" / "pantry" / "warehouse" / nil.
        let storageKind: String?
        let storageCapacity: Int
        /// Koliko novih ljudi građevina omogućuje. Za kuću je to `peoplePerHouse` iz bilježnice.
        let housing: Int
        /// Naslaga koju građevina traži: "iron" / "stone" / nil.
        let requiredDeposit: String?
        let allowedOnWater: Bool
        let farmlandOnly: Bool
        /// Ostale građevine idu na ravnu podlogu.
        let requiresFlatPad: Bool
        /// Najmanji dio tlocrta na traženoj podlozi (zakon, 0.8).
        let minPadCoverage: Double
        let needsGroundwater: Bool
        /// production / capability / storage / housing / presence
        let effectKind: String
        let effectSummary: String
        /// Ulaz → izlaz (lanac).
        let chain: String
        /// 0 = proizvodnja, 1 = upravljanje, 2 = utjecaj
        let purposeCode: Int
        let purpose: String
        let conditions: [String]
    }

    struct WorkRule: Codable, Equatable {
        /// field / animal / food / resource / weapon – određuje utjecaj godišnjeg doba.
        let kind: String
        let durationTicks: Int
        let inputs: [String: Int]
        let outputs: [String: Int]
    }

    struct GoodRule: Codable, Equatable, Identifiable {
        let id: String
        let name: String
        /// "armory" / "pantry" / "warehouse" / nil (bez ograničenja).
        let storedIn: String?
        let producedBy: [String]
        let consumedBy: [String]
        /// Proizvodi se bez ulaza (farma, rudnik, štala…).
        let raw: Bool
        /// Građevine redom od sirovine do ove robe, npr. kruh: farma → mlin → pekara.
        let chain: [String]
        /// Fiksna cijena u zlatu po jedinici; 0 = nije roba (zlato).
        let unitPrice: Int
        /// 1 = roba u katalogu Cijene, 0 = novac.
        let isTradeGood: Int
    }

    struct MatchRules: Codable, Equatable {
        /// Početne zalihe svake frakcije (iz starting_resources.json).
        let startingStock: [String: Int]
        /// Ljudi na početku; dolaze jedan po jedan do kapaciteta.
        let startingPeople: Int
        /// Sreća na početku je uvijek ista i ne može se mijenjati.
        let startingHappinessFixed: Bool
        let ticksPerSecond: Int
    }

    struct CampaignRule: Codable, Equatable, Identifiable {
        /// "military" / "economic".
        let id: String
        let name: String
        let goal: String
        /// Odnos dva dvorca na početku partije.
        let startingRelation: String
        let relationsChangeable: Bool
        /// "enemies_dead" ili "treasury_paid".
        let winCondition: String
        /// Ponuđeni iznosi riznice (ekonomska); stvarni se bira prije partije.
        let treasuryTargets: [Int]
        /// Nitko ne vidi koliko je drugi uplatio.
        let treasurySecret: Bool
        /// Pao kralj = poraz u obje kampanje.
        let kingDeathLoses: Bool
    }

    struct ActionRule: Codable, Equatable, Identifiable {
        let id: String
        let name: String
        /// wait / build / train / workplace / economy / diplomacy / army / trade
        let kind: String
        /// Građevina, vojnik ili roba; prazno = opći potez.
        let target: String
        /// "military" / "economic" / prazno = obje kampanje.
        let campaign: String
        /// Treba `row`/`col` u `AILordOrderedMove` (gradnja, rušenje, slanje…).
        let needsCell: Bool
        /// Treba pravokutnik (`row`/`col` + `farRow`/`farCol`) – npr. označi vojsku.
        let needsRect: Bool

        init(
            id: String,
            name: String,
            kind: String,
            target: String = "",
            campaign: String = "",
            needsCell: Bool = false,
            needsRect: Bool = false
        ) {
            self.id = id
            self.name = name
            self.kind = kind
            self.target = target
            self.campaign = campaign
            self.needsCell = needsCell
            self.needsRect = needsRect
        }

        private enum CodingKeys: String, CodingKey {
            case id, name, kind, target, campaign, needsCell, needsRect
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(String.self, forKey: .id)
            name = try c.decode(String.self, forKey: .name)
            kind = try c.decode(String.self, forKey: .kind)
            target = try c.decodeIfPresent(String.self, forKey: .target) ?? ""
            campaign = try c.decodeIfPresent(String.self, forKey: .campaign) ?? ""
            needsCell = try c.decodeIfPresent(Bool.self, forKey: .needsCell) ?? false
            needsRect = try c.decodeIfPresent(Bool.self, forKey: .needsRect) ?? false
        }
    }

    struct WorkplaceRules: Codable, Equatable {
        let workersPerBuilding: Int
        /// Radnik dolazi samo ako postoji put od vatre vlasnika do građevine.
        let needsPathFromHearth: Bool
        /// Ciklus ne počinje (ulaz se ne troši) dok ne postoji skladište za izlaz s mjestom.
        let needsStorageForOutputs: Bool
        /// Ulaz se uzima iz zaliha vlasnika (skladišta).
        let inputsFromStorage: Bool
        /// Uspavana ili srušena građevina pušta radnika natrag vatri.
        let sleepOrDemolishFreesWorker: Bool
        let burningBuildingStops: Bool
    }

    struct SeasonRules: Codable, Equatable {
        let turnsPerSeason: Int
        let order: [String]
        /// WorkKind → godišnje doba → brzina ciklusa (0 = stoji, 1 = puna).
        let factors: [String: [String: Double]]
    }

    struct StorageRule: Codable, Equatable, Identifiable {
        let id: String
        let building: String
        let capacityPerBuilding: Int
        let goods: [String]
    }

    struct PopulationRules: Codable, Equatable {
        let baseCapacity: Int
        let maxAtFire: Int
        /// Isti broj koji je zapisan u bilježnici (`AILordNotebook.peoplePerHouse`).
        let peoplePerHouse: Int
        let immigrationEveryTicks: Int
        let walkSpeedCellsPerTick: Double
        let ticksPerMeal: Int
        /// Svakih ovoliko stanovnika +1 mjera hrane po obroku (katalog Omjera).
        let peoplePerMealPortion: Int
        let portionPerPerson: Int
        /// Što se jede, redom.
        let edible: [String]
        /// Novi ljudi dolaze samo dok je sreća barem ovoliko.
        let growsWhenHappinessAtLeast: Double
        /// Kad ljudi ima više nego mjesta (srušena kuća), višak odlazi istim ritmom.
        let overCapacityLeaves: Bool
        /// Tko prvi odlazi; vojnici ostaju.
        let leaveOrder: [String]
    }

    struct HappinessRule: Codable, Equatable {
        let start: Double
        let leaveBelow: Double
        let stepPerMeal: Double
        let stepWithoutPantry: Double
        let stepEmptyPantry: Double
        let hungerPenalty: Double
        let taxPenaltyPerLevel: Double
        let maxTaxLevel: Int
        let leaveEveryTicks: Int
        let targetOneFoodKind: Double
        let targetTwoFoodKinds: Double
        let targetManyFoodKinds: Double
        let decorBonusPerBuilding: Double
        let immigrationEveryTicks: Int
    }

    struct ArmyRules: Codable, Equatable {
        let trainingBuilding: String
        let peoplePerSoldier: Int
        /// Katalog Ograničenja.
        let maxSoldiers: Int
        let soldiers: [SoldierRule]
    }

    struct SoldierRule: Codable, Equatable, Identifiable {
        let id: String
        let name: String
        /// Oprema + zlato.
        let price: [String: Int]
        let speedFactor: Double
        let health: Int
        let attackPower: Int
        let mainWeapon: String
        let shield: Bool
        let armor: Bool
        let mounted: Bool
        let goldCost: Int
        /// Građevine koje moraju postojati: Trening + gdje se drži oprema (oružarnica, štala).
        let requiredBuildings: [String]
    }
}

extension AILordRulebook {
    static let current = build()

    private static let workKinds: [WorkKind] = [.field, .animal, .food, .resource, .weapon]

    private static func goodsMap(_ items: [Good: Int]) -> [String: Int] {
        Dictionary(uniqueKeysWithValues: items.map { ($0.key.rawValue, $0.value) })
    }

    static func build() -> AILordRulebook {
        let buildings = PlaceableSceneKitTypes.all.map { type -> BuildingRule in
            let id = type.objectId
            let object = ObjectCatalog.shared.object(id: id)
            let catalog = BuildingCatalog.entry(for: id)
            let nums = catalog?.numbers
            let cycle = catalog?.cycle ?? WorkCycleCatalog.cycle(for: id)
            let storage = catalog?.storageKind ?? StorageKind.of(buildingId: id)
            let behavior = ObjectBehaviorRegistry.behavior(for: id)
            let price = catalog?.buildPrice ?? PriceList.price(for: id)
            return BuildingRule(
                objectId: id,
                name: catalog?.name ?? object?.name ?? id,
                kind: catalog?.kindLabel ?? object?.category.key ?? ObjectCategory.ostali.key,
                group: nums?.group ?? object?.category.key ?? ObjectCategory.ostali.key,
                category: object?.category.key ?? ObjectCategory.ostali.key,
                width: nums?.width ?? object?.size.width ?? 1,
                height: nums?.height ?? object?.size.height ?? 1,
                isFlammable: (nums?.flammable ?? (behavior.isFlammable ? 1 : 0)) == 1,
                maxHealth: nums?.maxHealth ?? behavior.maxHealth,
                fireDamagePerTick: nums?.fireDamagePerTick ?? behavior.fireDamagePerTick,
                price: goodsMap(price.items),
                costStone: nums?.costStone ?? price.items[.stone] ?? 0,
                costWood: nums?.costWood ?? price.items[.wood] ?? 0,
                costIron: nums?.costIron ?? price.items[.iron] ?? 0,
                costGold: nums?.costGold ?? price.items[.gold] ?? 0,
                workers: nums?.workers ?? BuildingWorkersNotebook.required(for: id),
                work: cycle.map {
                    WorkRule(kind: $0.kind.rawValue, durationTicks: $0.durationTicks, inputs: goodsMap($0.inputs), outputs: goodsMap($0.outputs))
                },
                storageKind: storage?.rawValue,
                storageCapacity: nums?.capacity ?? storage?.capacityPerBuilding ?? 0,
                housing: id == House.objectId ? GameState.peoplePerHouse : 0,
                requiredDeposit: BuildRules.requiredDeposit(for: id)?.rawValue,
                allowedOnWater: BuildRules.waterObjectIds.contains(id),
                farmlandOnly: BuildRules.isCropFarm(id),
                requiresFlatPad: BuildRules.requiredPad(for: id) == .flat || BuildRules.isLivestock(id),
                minPadCoverage: BuildRules.minPadCoverage,
                needsGroundwater: id == Spring.objectId,
                effectKind: nums?.effectKind ?? BuildingEffectKind.presence.rawValue,
                effectSummary: nums?.effectSummary ?? "",
                chain: nums?.chain ?? catalog?.chainText ?? "—",
                purposeCode: nums?.purposeCode ?? BuildingPurpose.influence.code,
                purpose: nums?.purpose ?? BuildingPurpose.influence.rawValue,
                conditions: catalog?.conditions ?? []
            )
        }

        let goods = Good.allCases.map { good in
            let producers = buildings.filter { $0.work?.outputs[good.rawValue] != nil }
            return GoodRule(
                id: good.rawValue,
                name: good.displayName,
                storedIn: StorageKind.of(good)?.rawValue,
                producedBy: producers.map(\.objectId),
                consumedBy: buildings.filter { $0.work?.inputs[good.rawValue] != nil }.map(\.objectId),
                raw: producers.contains { $0.work?.inputs.isEmpty == true },
                chain: chain(for: good.rawValue, buildings: buildings, visited: []),
                unitPrice: PriceList.shopUnitPrice(good),
                isTradeGood: good.isTradeGood ? 1 : 0
            )
        }
        let start = StartingResourcesLoader.startingResources()

        let factors = Dictionary(uniqueKeysWithValues: workKinds.map { kind in
            (kind.rawValue, Dictionary(uniqueKeysWithValues: Season.cycle.map { ($0.rawValue, kind.seasonFactor($0)) }))
        })

        return AILordRulebook(
            buildings: buildings,
            goods: goods,
            seasons: SeasonRules(turnsPerSeason: Season.turnsPerSeason, order: Season.cycle.map(\.rawValue), factors: factors),
            storage: StorageKind.allCases.map { kind in
                StorageRule(
                    id: kind.rawValue,
                    building: kind.buildingId,
                    capacityPerBuilding: kind.capacityPerBuilding,
                    goods: kind.goods.map { $0.rawValue }.sorted()
                )
            },
            population: PopulationRules(
                baseCapacity: GameState.baseCapacity,
                maxAtFire: GameState.maxAtFire,
                peoplePerHouse: GameState.peoplePerHouse,
                immigrationEveryTicks: GameState.immigrationEveryTicks,
                walkSpeedCellsPerTick: PeopleRuntime.speedCellsPerSecond,
                ticksPerMeal: FoodRules.ticksPerMeal,
                peoplePerMealPortion: FoodRules.peoplePerMealPortion,
                portionPerPerson: FoodRules.portionPerPerson,
                edible: FoodRules.edible.map { $0.rawValue },
                growsWhenHappinessAtLeast: HappinessRules.leaveBelow,
                overCapacityLeaves: true,
                leaveOrder: [PersonRole.peasant.rawValue, PersonRole.worker.rawValue]
            ),
            army: ArmyRules(
                trainingBuilding: Training.objectId,
                peoplePerSoldier: 1,
                maxSoldiers: GameLimits.maxSoldiers,
                soldiers: SoldierType.allCases.map {
                    SoldierRule(
                        id: $0.rawValue,
                        name: $0.displayName,
                        price: goodsMap(PriceList.soldierPrice($0).items),
                        speedFactor: $0.speedFactor,
                        health: $0.health,
                        attackPower: $0.attackPower,
                        mainWeapon: $0.mainWeapon.rawValue,
                        shield: $0.hasShield,
                        armor: $0.hasArmor,
                        mounted: $0.isMounted,
                        goldCost: $0.gold,
                        requiredBuildings: [Training.objectId] + Set($0.equipment.keys.compactMap { StorageKind.of($0)?.buildingId }).sorted()
                    )
                }
            ),
            happiness: {
                let h = HappinessCatalog.numbers()
                return HappinessRule(
                    start: h.start,
                    leaveBelow: h.leaveBelow,
                    stepPerMeal: h.stepPerMeal,
                    stepWithoutPantry: h.stepWithoutPantry,
                    stepEmptyPantry: h.stepEmptyPantry,
                    hungerPenalty: HappinessRules.hungerPenalty,
                    taxPenaltyPerLevel: h.taxPenaltyPerLevel,
                    maxTaxLevel: h.maxTaxLevel,
                    leaveEveryTicks: h.leaveEveryTicks,
                    targetOneFoodKind: h.targetOneFoodKind,
                    targetTwoFoodKinds: h.targetTwoFoodKinds,
                    targetManyFoodKinds: h.targetManyFoodKinds,
                    decorBonusPerBuilding: h.decorBonusPerBuilding,
                    immigrationEveryTicks: h.immigrationEveryTicks
                )
            }(),
            match: MatchRules(
                startingStock: [
                    Good.gold.rawValue: start.gold, Good.wood.rawValue: start.wood, Good.iron.rawValue: start.iron,
                    Good.stone.rawValue: start.stone, Good.food.rawValue: start.food, Good.hop.rawValue: start.hop, "hay": start.hay
                ],
                startingPeople: 0,
                startingHappinessFixed: true,
                ticksPerSecond: 1
            ),
            workplaces: WorkplaceRules(
                workersPerBuilding: 1,
                needsPathFromHearth: true,
                needsStorageForOutputs: true,
                inputsFromStorage: true,
                sleepOrDemolishFreesWorker: true,
                burningBuildingStops: true
            ),
            campaigns: CampaignType.allCases.map { type in
                CampaignRule(
                    id: type.rawValue,
                    name: type.displayName,
                    goal: type.goalText,
                    startingRelation: FactionRelation.enemy.rawValue,
                    relationsChangeable: type == .economic,
                    winCondition: type == .military ? "enemies_dead" : "treasury_paid",
                    treasuryTargets: type == .economic ? CampaignSettings.targetOptions : [],
                    treasurySecret: true,
                    kingDeathLoses: true
                )
            },
            playModes: GameModeCatalog.allNumbers().map {
                PlayModeRule(
                    id: $0.id,
                    order: $0.order,
                    title: $0.title,
                    detail: $0.detail,
                    hasEnemies: $0.hasEnemies,
                    escalatingWaves: $0.escalatingWaves,
                    code: $0.code
                )
            },
            limits: LimitsRules(
                maxSoldiers: GameLimits.maxSoldiers,
                maxGold: GameLimits.maxGold
            ),
            terrain: TerrainRulesBlock(
                roadSpeedFactor: TerrainRules.roadSpeedFactor,
                slopeSpeedFactor: TerrainRules.slopeSpeedFactor,
                roadAndSlopeSpeedFactor: TerrainRules.roadAndSlopeSpeedFactor,
                swampIfPassableSpeedFactor: TerrainRules.swampIfPassableSpeedFactor,
                seaDepthMin: Double(TerrainRules.seaDepthMin),
                seaDepthMax: Double(TerrainRules.seaDepthMax),
                seaDepthDefault: Double(TerrainRules.seaDepthDefault),
                minPadCoverage: TerrainRules.minPadCoverage,
                surfaces: TerrainCatalog.allNumbers().map {
                    TerrainSurfaceRule(
                        id: $0.id,
                        name: $0.name,
                        group: $0.group,
                        waterKind: $0.waterKind,
                        depthMin: $0.depthMin,
                        depthMax: $0.depthMax,
                        depthDefault: $0.depthDefault,
                        passable: $0.passable,
                        speedFactor: $0.speedFactor,
                        buildChain: $0.buildChain
                    )
                }
            ),
            actions: makeActions(
                buildings: buildings,
                goods: goods,
                soldiers: SoldierType.allCases,
                specialists: SpecialistType.allCases
            )
        )
    }

    private static func makeActions(
        buildings: [BuildingRule],
        goods: [GoodRule],
        soldiers: [SoldierType],
        specialists: [SpecialistType]
    ) -> [ActionRule] {
        func action(
            _ id: String,
            _ name: String,
            kind: String,
            target: String = "",
            campaign: String = "",
            needsCell: Bool = false,
            needsRect: Bool = false
        ) -> ActionRule {
            ActionRule(
                id: id,
                name: name,
                kind: kind,
                target: target,
                campaign: campaign,
                needsCell: needsCell,
                needsRect: needsRect
            )
        }
        var list: [ActionRule] = [
            action("action:wait", "Čekaj", kind: "wait"),
            action("action:tax_up", "Digni porez", kind: "economy"),
            action("action:tax_down", "Spusti porez", kind: "economy"),
            action("action:sleep", "Uspavaj građevinu", kind: "workplace", needsCell: true),
            action("action:wake", "Probudi građevinu", kind: "workplace", needsCell: true),
            action("action:demolish", "Sruši građevinu", kind: "workplace", needsCell: true),
            action("action:deposit_gold", "Uplati zlato u riznicu", kind: "economy", campaign: "economic"),
            action("action:declare_war", "Objavi rat", kind: "diplomacy", campaign: "economic", needsCell: true),
            action("action:make_peace", "Sklopi mir", kind: "diplomacy", campaign: "economic", needsCell: true),
            action("action:make_alliance", "Sklopi savez", kind: "diplomacy", campaign: "economic", needsCell: true),
            action("action:mark_army", "Označi vojsku", kind: "army", needsRect: true),
            action("action:send_army", "Pošalji vojsku", kind: "army", needsCell: true),
            action("action:stance:sword", "Postavi mač", kind: "army"),
            action("action:stance:shield", "Postavi štit", kind: "army"),
            action("action:ranged_attack", "Naredi napad iz daljine", kind: "army", needsCell: true),
            action("action:clear_mark", "Poništi oznaku", kind: "army"),
            action("action:select_group:king", "Označi samo kralja", kind: "army"),
            action("action:king_wander_on", "Uključi nasumični hod kralja", kind: "army"),
            action("action:king_wander_off", "Isključi nasumični hod kralja", kind: "army"),
            action("action:buy_hive", "Kupi košnicu", kind: "building", needsCell: true),
            action("action:candles_on", "Uključi svijeće", kind: "building", needsCell: true),
            action("action:candles_off", "Isključi svijeće", kind: "building", needsCell: true),
            action("action:hire_keeper", "Zaposli skladištara", kind: "building", needsCell: true),
            action("action:fire_keeper", "Otpusti skladištara", kind: "building", needsCell: true)
        ]
        for type in SoldierType.allCases {
            list.append(action("action:select_group:\(type.id)", "Označi samo: \(type.displayName)", kind: "army"))
        }
        for type in SpecialistType.allCases {
            list.append(action("action:select_group:specialist:\(type.id)", "Označi samo: \(type.displayName)", kind: "army"))
        }
        for crop in FieldCropChoice.allCases {
            list.append(action("action:crop:\(crop.rawValue)", "Usjev: \(crop.displayName)", kind: "building", target: crop.rawValue, needsCell: true))
        }
        for grain in MillGrain.allCases {
            list.append(action("action:mill:\(grain.rawValue)", "Mlin: \(grain.displayName)", kind: "building", target: grain.rawValue, needsCell: true))
        }
        for mode in TowerPassageMode.allCases {
            list.append(action("action:tower_passage:\(mode.rawValue)", "Kula: \(mode.displayName)", kind: "building", target: mode.rawValue, needsCell: true))
        }
        for weapon in TowerWeapon.allCases {
            list.append(action("action:tower_weapon:\(weapon.rawValue)", "Kula: \(weapon.displayName)", kind: "building", target: weapon.rawValue, needsCell: true))
        }
        for good in Good.allCases where good != .gold {
            list.append(action("action:warehouse_slot:\(good.rawValue)", "Tlocrt: \(good.displayName)", kind: "building", target: good.rawValue, needsCell: true))
        }
        for building in buildings where building.objectId != Castle.objectId {
            list.append(action(
                "action:build:\(building.objectId)",
                "Sagradi \(building.name)",
                kind: "build",
                target: building.objectId,
                needsCell: true
            ))
        }
        for good in goods where good.id != Good.gold.rawValue {
            list.append(action(
                "action:buy:\(good.id)",
                "Kupi \(good.name)",
                kind: "trade",
                target: good.id,
                campaign: "economic"
            ))
            list.append(action(
                "action:sell:\(good.id)",
                "Prodaj \(good.name)",
                kind: "trade",
                target: good.id,
                campaign: "economic"
            ))
        }
        for type in soldiers {
            list.append(action("action:train:\(type.id)", "Obuči: \(type.displayName)", kind: "train", target: type.id))
        }
        for type in specialists {
            list.append(action("action:train:\(type.id)", "Obuči: \(type.displayName)", kind: "train", target: type.id))
        }
        return list
    }

    /// Prvi proizvođač robe, a prije njega lanci njegovih ulaza (bez ponavljanja).
    private static func chain(for good: String, buildings: [BuildingRule], visited: Set<String>) -> [String] {
        guard !visited.contains(good),
              let producer = buildings.first(where: { $0.work?.outputs[good] != nil && $0.work?.inputs.isEmpty == true })
                ?? buildings.first(where: { $0.work?.outputs[good] != nil }),
              let work = producer.work else { return [] }
        var steps: [String] = []
        for input in work.inputs.keys.sorted() {
            for step in chain(for: input, buildings: buildings, visited: visited.union([good])) where !steps.contains(step) {
                steps.append(step)
            }
        }
        if !steps.contains(producer.objectId) { steps.append(producer.objectId) }
        return steps
    }

    func building(_ objectId: String) -> BuildingRule? {
        buildings.first { $0.objectId == objectId }
    }

    func toJSONData() -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? encoder.encode(self)
    }
}
