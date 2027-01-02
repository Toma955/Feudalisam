# Unit testovi – Feudalism

## Struktura

- **FeudalismTests** koristi Swift Testing (`import Testing`, `@Test`, `#expect`).
- Testovi su podijeljeni po modulima u zasebne datoteke:
  - `GameResourcesTests.swift` – zalihe, add/subtract, canAfford, reset, subtractForBuilding
  - `BuildCostAndResourceStockTests.swift` – BuildCost, ResourceStock, BuildCosts.shared
  - `HUDResourceCatalogTests.swift` – sadržaj traka (solo, resources, weapons, food)
  - `ResourceAmountPerTickTests.swift` – hasAny, hasConsumption, equality
  - `CombatTests.swift` – šteta vojnika i kralja, savez ne napada, vojna pobjeda nakon pada kralja, klik označi i pošalje vojnika (oznaka ostaje nakon slanja), Solo/sandbox borba, smrt na 0 zdravlja skida vojnika s mape i iz oznake, map editor bez borbe, kralj na 0 gasi kraljevstvo i skida vojnike, zadnji kralj ili saveznička grupa pobjeđuje, strijelac bilježi hitac lukom i šteta pada kad strelica stigne
  - `ArcherAttackOrderTests.swift` – označeni strijelac naredbom napada neprijatelja bilježi hitac lukom prema tom cilju, šteta pada kad strelica stigne, naredba ne gađa saveznika, nakon naredbe oznaka ostaje
  - `CrossbowSpearThrowTests.swift` – samostrijelac je u brzoj partiji, domet 14.4 je dalji od luka 12, strelica samostrijela jača je od strelice luka, bačeno koplje ostaje kraće od luka, naređeni hitac samostrijela i bačeno koplje bilježe projektil i šteta pada kad stignu
  - `CrossbowRangeReloadTests.swift` – samostrijelac puca strelicom i dalje od dometa luka, šteta pada kad strelica stigne, naređeni napad koristi novi domet, punjenje od 3 sekunde igre blokira sljedeći hitac, strijelac zadržava svoj ritam, označeni samostrijelac pokazuje obrub dometa 14.4
  - `SoldierSpeedAndBowRangeTests.swift` – strijelac 2.2 je najbrži, konjanici 2.05 / 1.9 / 1.7, samostrijelac 1.35 je sredina, ostale brzine ostaju, brzi strijelac nije označen kao konj, luk 12 za svakog korisnika luka, samostrijel 14.4, krug borbe ostaje 6, naređeni hitac i obrub koriste nove domete
  - `CastleRoofAndKingTests.swift` – krov dvorca je hodajući za pješake, specijaliste, radnike, seljake i kralja; konjanici ne ulaze u tlocrt; kralj stoji i hoda po krovu; visina krova je 8 m; mješovita naredba šalje pješake na krov, a konjanike na tlo uz dvorac
  - `VisibleArrowsRangeTests.swift` – hitac strijelca ostaje za crtanje dok se strelica ne pokaže i bilježi se kao strelica, oznaka strijelaca pali jedan obrub dvostrukog dometa luka 12, brisanje oznake gasi obrub
  - `CircleHealthRangeTests.swift` – domet je lagano crven i proziran obrub, nije ispunjeni disk, više označenih daljinskih vojnika crta samo najdalji dohvat, mačevanje nema obrub, neoznačeni vojnik nema krug zdravlja, označeni na 100% ima puni krug, na 50% polovicu kruga, traka zdravlja iznad vojnika se više ne koristi
  - `GroupBarArrowsClearTests.swift` – mješovita oznaka grupira po vrsti vojnika (jedan unos za mačevaoce, jedan za kopljanike), klik na vrstu ostavlja samo tu vrstu, hitac lukom smanjuje zdravlje i bilježi se kao luk, slanje označenih vojnika ostavlja oznaku
  - `AIVocabularyQuickMatchTests.swift` – rječnik i matrica imaju označi / pošalji / obuči, manja spremljena matrica se proširi, brza partija je prazna zemlja s kraljevima, 40 strijelaca i svim vrstama vojnika za obje strane
  - `AILordHumanActionsTests.swift` – AI lord može označiti podskup, poslati na izabranu ćeliju, mač/štit, napad iz daljine, diplomaciju i riznicu; igračeva oznaka ostaje; manja matrica se proširi
  - `AILordWarfareLevelsTests.swift` – starter Temelj 1.0 i Osnovni vojni 1.0, stari save migrira ratovanje iz starog levela, reset ostavlja podove, ratne odluke (vojska, stav, napad) se broje, gradnja nije ratovanje, Učenje zadržava samo ratne lekcije
  - `SoldierTypeQuickMatchTests.swift` – brza partija ima 40 strijelaca i veći broj svake ostale vrste iz `SoldierType` na obje strane, svaka vrsta drži svoju brzinu, zdravlje i napad, luk koristi domet luka, konjanici su označeni kao konjanici
  - `SwordShieldStanceTests.swift` – oznaka vojnika pokazuje mač/štit i kad Domet nije vidljiv, stav ostaje nakon brisanja oznake, mač i dalje sam ulazi u borbu, štit ne otvara borbu i ne vuče grupu, strijelac u maču puca kad neprijatelj uđe u domet, naredba napada i dalje radi u štitu
  - `MoveOrderPathTests.swift` – put po praznoj zemlji ide ravno na naređeno polje, slanje vojske ostavlja oznaku, grafički korak pokreće naređenu vojsku i ne baca naredbu, hod na istoj mapi ne slaže put ponovno, promjena građevine diže verziju puta jednom
  - `MoveDestinationSlotTests.swift` – slanje pokazuje ista stajališta koja naredba dodijeli, ponovno označavanje hodača pokazuje samo njihove ciljeve, stajalište nestaje kad vojnik stigne
  - `RemarkMovingSoldiersTests.swift` – zakašnjelo brisanje nacrta ne briše novu oznaku, hodači se mogu ponovno označiti i poslati na novo polje
  - `MarkWalkingStutterTests.swift` – ista oznaka okvira se ne objavljuje ponovno, zakašnjelo brisanje nacrta je ne skida, hodači ostaju označeni i mogu se poslati
  - `QuickMatchStartLogTests.swift` – Brza partija starta praznu zemlju, dva kraljevstva, vježbovne vojske i kraljeve, zapisuje korake starta, i prazna zemlja preskače blur pokrova i minerala
  - `MatchRecordingArmyDecisionTests.swift` – snimka partije sprema slanje vojske kao `action:send_army`, a Snimi iz pauze uključuje snimanje pa i stav mač/štit ostaje u zapisu za trening
  - `QuickMatchSetupAndTrainingTests.swift` – put snimki za igrača, izabrani AI lord u brzoj partiji, završena snimka (kraj, glavni izbornik, pauza) ulazi u popis za trening, `reloadFromDisk` je vraća, stringovi izbornika u hr/en/de/es/fr/it
  - `MapTerrainGeneratorTests.swift` – more na rubu, otoci samo u načinu Otok, jezera i močvare odvojene od mora, jezero i rijeka se ne dodiruju, rijeka ne ide kroz močvaru, rijeke nisu kratke i završavaju u moru, uz jezero s razmakom, drugoj rijeci ili na rubu, pustinja je jedna cjelina, start i 8×8 dvorac stoje samo na običnoj zemlji, plodno u grupama uz vodu, bez zelenog u pustinji, rijeke vijugaju i ne križaju se, stabla uz zeleno, trstika samo na močvari, vrba uz rijeku i jezero, palma samo na pijesku pustinje ili obale, veći udio kopna smanjuje zemlju, bez močvare nema trstike, šumski klizači staništa mijenjaju sadnju
  - `RiverPathDraftTimingTests.swift` – nacrt rijeke na 200×200 ostaje ispod pola sekunde i ne diže verziju terena dok nacrt traje
  - `PeopleRuntimeAdvanceSafetyTests.swift` – hod gleda osobu po id-u nakon traženja puta, ugniježđeni advance ne pomakne vojnika dvaput, snapshot ostaje kopija
  - `KeepArmySelectionTests.swift` – slanje i napad iz daljine ostavljaju igračevu oznaku, ista skupina se može poslati ponovno, X i desni klik bez vučenja skidaju oznaku, nova oznaka zamjenjuje staru, pali vojnik izlazi iz oznake, AI napad i dalje briše samo AI oznaku
  - `MapPointerDragTests.swift` – trackpad klik ostaje klik unutar 20 točaka, miš unutar 6, desni klik bez vučenja skida oznaku vojske, desno vučenje oznaku ostavlja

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
