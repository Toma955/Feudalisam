# Unit testovi – Feudalism

## Struktura

- **FeudalismTests** koristi Swift Testing (`import Testing`, `@Test`, `#expect`).
- Testovi su podijeljeni po modulima u zasebne datoteke:
  - `GameResourcesTests.swift` – zalihe, add/subtract, canAfford, reset, subtractForBuilding
  - `BuildCostAndResourceStockTests.swift` – BuildCost, ResourceStock, BuildCosts.shared
  - `HUDResourceCatalogTests.swift` – sadržaj traka (solo, resources, weapons, food)
  - `ResourceAmountPerTickTests.swift` – hasAny, hasConsumption, equality
  - `CombatTests.swift` – šteta vojnika i kralja, savez ne napada, vojna pobjeda nakon pada kralja, klik označi i pošalje vojnika (oznaka nestaje nakon slanja), Solo/sandbox borba, smrt na 0 zdravlja skida vojnika s mape i iz oznake, map editor bez borbe, kralj na 0 gasi kraljevstvo i skida vojnike, zadnji kralj ili saveznička grupa pobjeđuje, strijelac bilježi hitac lukom i šteta pada kad strelica stigne
  - `ArcherAttackOrderTests.swift` – označeni strijelac naredbom napada neprijatelja bilježi hitac lukom prema tom cilju, šteta pada kad strelica stigne, naredba ne gađa saveznika, nakon naredbe oznaka nestaje
  - `VisibleArrowsRangeTests.swift` – hitac strijelca ostaje za crtanje dok se strelica ne pokaže i bilježi se kao strelica, oznaka strijelaca pali jedan obrub dometa luka, brisanje oznake gasi obrub
  - `CircleHealthRangeTests.swift` – domet je lagano crven i proziran obrub, nije ispunjeni disk, više označenih daljinskih vojnika crta samo najdalji dohvat, mačevanje nema obrub, neoznačeni vojnik nema krug zdravlja, označeni na 100% ima puni krug, na 50% polovicu kruga, traka zdravlja iznad vojnika se više ne koristi
  - `GroupBarArrowsClearTests.swift` – mješovita oznaka grupira po vrsti vojnika (jedan unos za mačevaoce, jedan za kopljanike), klik na vrstu ostavlja samo tu vrstu, hitac lukom smanjuje zdravlje i bilježi se kao luk, slanje označenih vojnika briše oznaku
  - `AIVocabularyQuickMatchTests.swift` – rječnik i matrica imaju označi / pošalji / obuči, manja spremljena matrica se proširi, brza partija je prazna zemlja s kraljevima, 40 strijelaca i svim vrstama vojnika za obje strane
  - `SoldierTypeQuickMatchTests.swift` – brza partija ima 40 strijelaca i veći broj svake ostale vrste iz `SoldierType` na obje strane, svaka vrsta drži svoju brzinu, zdravlje i napad, luk koristi domet luka, konjanici su označeni kao konjanici
  - `MapTerrainGeneratorTests.swift` – more na rubu, otoci samo u načinu Otok, jezera i močvare odvojene od mora, jezero i rijeka se ne dodiruju, rijeka ne ide kroz močvaru, rijeke nisu kratke i završavaju u moru, uz jezero s razmakom, drugoj rijeci ili na rubu, pustinja je jedna cjelina, start i 8×8 dvorac stoje samo na običnoj zemlji, plodno u grupama uz vodu, bez zelenog u pustinji, rijeke vijugaju i ne križaju se, stabla uz zeleno, trstika samo na močvari, vrba uz rijeku i jezero, palma samo na pijesku pustinje ili obale, veći udio kopna smanjuje zemlju, bez močvare nema trstike, šumski klizači staništa mijenjaju sadnju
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
