# Unit testovi – Feudalism

## Struktura

- **FeudalismTests** koristi Swift Testing (`import Testing`, `@Test`, `#expect`).
- Testovi su podijeljeni po modulima u zasebne datoteke:
  - `GameResourcesTests.swift` – zalihe, add/subtract, canAfford, reset, subtractForBuilding
  - `BuildCostAndResourceStockTests.swift` – BuildCost, ResourceStock, BuildCosts.shared
  - `HUDResourceCatalogTests.swift` – sadržaj traka (solo, resources, weapons, food)
  - `ResourceAmountPerTickTests.swift` – hasAny, hasConsumption, equality
  - `CombatTests.swift` – šteta vojnika i kralja, savez ne napada, vojna pobjeda nakon pada kralja
  - `MapTerrainGeneratorTests.swift` – more na rubu, otoci samo u načinu Otok, jezera i močvare odvojene od mora, jezero i rijeka se ne dodiruju, rijeka ne ide kroz močvaru, rijeke nisu kratke i završavaju u moru, uz jezero s razmakom, drugoj rijeci ili na rubu, pustinja je jedna cjelina, start je na tlu ili travi, plodno u grupama uz vodu, bez zelenog u pustinji, rijeke vijugaju i ne križaju se, stabla uz zeleno, trstika samo na močvari, vrba uz rijeku i jezero, palma samo na pijesku pustinje ili obale, veći udio kopna smanjuje zemlju, bez močvare nema trstike, šumski klizači staništa mijenjaju sadnju
  - `RiverPathDraftTimingTests.swift` – nacrt rijeke na 200×200 ostaje ispod pola sekunde i ne diže verziju terena dok nacrt traje

## Što testirati sljedeće

1. **ObjectBehaviorRegistry** – `behavior(for: objectId)` za poznate objekte (npr. zid, dvorac), `maxHealth`, `transformsResources`.
2. **GameState** – `resourceValue(for: id)` za "gold", "stone", itd. (potrebna instanca GameState s postavljenim `resources`).
3. **ProductionConsumptionCatalog** – broj producers/consumers/transformers, `entry(for: objectId)`.
4. **MapCatalog / MapSizePreset** – `entries(forSide:)`, preseti.
5. **GameMap** – `setPlacementHealth`, `applyDamage` (ako želiš testirati logiku oštećenja).

## Pokretanje

U Xcodeu: **Product → Test** (⌘U), ili desni klik na FeudalismTests → Run Tests.

## Pravila

- Jedan `@Suite` po datoteci (po želji), više `@Test` funkcija.
- Koristi `@testable import Feudalism` da vidiš internal API.
- Za ovisnosti (npr. GameState) koristi stvarne instance ili, ako zatreba, dependency injection (npr. GameState(resources: mockResources)).
