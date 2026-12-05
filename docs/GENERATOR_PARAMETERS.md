# Generator-Parameter

Alle Zahlen stehen in Daten, nicht im Code:

| Datei | Inhalt |
|---|---|
| `src/shared/Data/GenerationDefaults.json` | globale Raster-, Mengen-, Budget- und Retry-Parameter |
| `src/shared/Data/LevelDefinitions.json` | pro Level: Etagen, Wachstum, Korridorklassen, Kreaturen, Marker-Minima |
| `src/shared/Data/ModuleCatalog.json` | Raumbibliothek (Größe, Sockets, Tags, Gewichte, Rezept) |
| `src/shared/MapConfiguration.luau` | rechnet daraus eine eingefrorene Konfiguration (`resolve`) |

Der Python-Spiegel `tools/sim/layout_sim.py` (`resolve_config`) muss bei Änderungen an
`MapConfiguration.resolve` mitgezogen werden, sonst testet die Simulation etwas anderes.

## 1. Aufruf

```lua
local MapGenerator = require(ServerScriptService.LockdownServer.MapGenerator)
local report = MapGenerator.generate({
	levelId = "Blackout",      -- Arrival | Maintenance | Blackout | Illusion | Depths | Return
	seed = "lockdown",          -- Zahl, Text (wird gehasht) oder nil = Zufall
	size = "Medium",            -- Small | Medium | Large | Huge
	difficulty = "Normal",      -- Easy | Normal | Hard | Nightmare
	players = 2,                -- 1..4
	pathfinding = false,        -- optionaler B13-Test (nur Warnungen)
	devSpawn = true,            -- temporären DevSpawn erzeugen (Standard true)
	overrides = nil,            -- siehe Abschnitt 5
})
```

`report` enthält `ok`, `seed`, `seedText`, `levelId`, `attempt`, `attempts[]` (pro Versuch
Layout- und Build-Fehler), `errors[]`, `warnings[]`, `stats`, `timings`, `signature`, `totalMs`.

Weitere Funktionen: `generateLayout(options)` (nur abstraktes Layout, keine Instanzen),
`layoutSignature(layout)`, `getCurrent()`, `getLastReport()`, `isBusy()`, `clear()`.

## 2. Globale Parameter (`GenerationDefaults.json`)

| Schlüssel | Wert | Bedeutung |
|---|---|---|
| `generatorVersion` | `LD-MAPGEN-1.0.0` | Teil der Reproduzierbarkeit; bei Algorithmusänderung erhöhen |
| `grid.cellSize` | 20 | Studs pro Rasterzelle (X/Z) |
| `grid.storeyHeight` | 24 | Studs pro Etage; Bodenoberkante = Etage × 24 |
| `sizes` | 0.6 / 1.0 / 1.45 / 2.0 | Größenfaktor `sf` für Small / Medium / Large / Huge |
| `difficulties.*.safeRooms` | 12 / 10 / 9 / 8 | Basis-Schutzräume (Easy → Nightmare) |
| `difficulties.*.workshops` | 5 / 4 / 3 / 3 | Basis-Werkstätten |
| `difficulties.*.storageBase` | 6 / 5 / 4 / 4 | Basis-Lagerräume |
| `difficulties.*.supplyMult` | 1.3 / 1.0 / 0.85 / 0.8 | Faktor für Lager, Loot, Nahrung |
| `difficulties.*.secretRooms` | 3 / 2 / 2 / 2 | geheime Vorratsräume |
| `difficulties.*.loopMult` | 1.15 / 1.0 / 1.0 / 1.0 | Faktor für die Ziel-Schleifenzahl |
| `requirements.containmentCells` | 3 | immer genau A, B, C |
| `requirements.minSafeRooms` | 8 | harte Untergrenze (7 Schlafzyklen + 1 Reserve) |
| `requirements.minWorkshops` / `minStorage` | 3 / 4 | harte Untergrenzen |
| `requirements.securityRooms` | 2 | +1 ab `sf ≥ securityRoomsLargeBonusAt` (1.4) |
| `requirements.technicalRooms` | 3 | skaliert mit √sf |
| `requirements.supplyLifts` | 2 | Versorgungsaufzüge |
| `requirements.stairsPerStoreyLink` | 2 | Vertikalverbindungen je Etagenübergang (Redundanz) |
| `requirements.loot*/food*` | 20+6p / 4+2p | Loot- bzw. Nahrungsquellen (p = Spieler) |
| `requirements.playerSpawnCandidates` | 8 | Spawn-Kandidaten für das spätere Spawnsystem |
| `requirements.entitySpawnCandidates` | 6 | Kreatur-Spawn-Kandidaten (weit vom Eingang) |
| `requirements.securityCameraMounts` | 12 | Kamerahalterungen |
| `requirements.hideSpotsPer100Cells` | 4 | Versteck-Dichte |
| `requirements.eventSockets` / `gasValvesMin` | 10 / 6 | Event-Sockel / davon mindestens Gasventile |
| `requirements.transportMinWidth` | 5.5 | freie Mindestbreite für spätere Transporte (Korridore) |
| `spacing.*` | 3–9 | Mindest-Graphabstand zwischen Räumen gleicher Funktion |
| `retry.maxLayoutAttempts` | 12 | Layout-Versuche (jeweils neuer abgeleiteter Seed) |
| `retry.maxBuildAttempts` | 3 | Bauversuche insgesamt |
| `retry.repairTriesPerItem` | 400 | Reparaturversuche pro fehlendem Pflichtraum |
| `validation.minCellRatio` | 0.85 | Karte muss ≥ 85 % der Zielzellen erreichen (V11) |
| `validation.exitDistanceRatio` | 0.55 | Ausgang ≥ 55 % der maximalen Graphdistanz vom Eingang (V08) |
| `validation.minVerticalLinksPerStorey` | 2 | V10 |
| `performance.maxParts` | 70000 | B01 |
| `performance.maxDynamicLights` | 900 | aktive Lichter; darüber wird nach Priorität gekürzt, Rest ist B02 |
| `performance.maxShadowLights` | 60 | schattenwerfende Lichter |
| `performance.yieldBudgetMs` | 12 | Bau gibt nach so vielen ms pro Frame ab (`task.wait`) |

## 3. Formeln (`MapConfiguration.resolve`)

`sf` = Größenfaktor, `r = √sf`, `d` = Schwierigkeit, `p` = Spieler (1–4), `round` = kaufmännisch.

| Größe | Formel |
|---|---|
| Zielzellen | `round(level.baseTargetCells × sf)` |
| Rasterhälfte | `round(level.gridHalf × √max(1, sf))` |
| Containment | `3` (fest) |
| SafeRoom | `max(8, round(d.safeRooms × r) + level.safeRoomMod)` |
| Workshop | `max(3, round(d.workshops × r) + level.workshopMod)` |
| Storage | `max(4, round((d.storageBase + 0.75p) × d.supplyMult × r))` |
| Security | `2 (+1 wenn sf ≥ 1.4)` |
| Technical | `max(3, round(3 × r))` |
| SupplyLift | `2` |
| Secret | `d.secretRooms` |
| VerticalLink | `2 × (level.storeys − 1)` |
| Crafting-Plätze | `Workshop × 2 + 2` |
| Loot-Plätze | `round((20 + 6p) × d.supplyMult × sf)` |
| Nahrungsquellen | `round((4 + 2p) × d.supplyMult × r)` |
| Ziel-Schleifen | `max(4, round(level.loopsPer100 × Zielzellen / 100 × d.loopMult))` |
| Versteck-Plätze | `round(4 × Zielzellen / 100)` |

`safeRoomMod`/`workshopMod` sind in späteren Leveln −1, aber die Untergrenzen (8 / 3) greifen
immer. Dadurch steigt der Horror, nicht die Schwierigkeit: die Mengen hängen von
Schwierigkeit/Größe/Spielern ab, die Levelwerte verändern nur Form und Atmosphäre.

## 4. Level-Parameter (`LevelDefinitions.json`)

| Feld | Bedeutung |
|---|---|
| `id`, `index`, `displayName` | Kennung, Reihenfolge, Anzeigename |
| `sectorNumber`, `sectorLetters` | Sektorbeschriftung (`A-1`, `B-1` …) für Schilder und `SectorId` |
| `theme`, `lighting` | Materialthema (`Geometry/Themes.luau`) und Lighting-Profil |
| `storeys`, `startStorey` | Anzahl Etagen, Etage des Eingangs |
| `gridHalf` | halbe Rasterbreite in Zellen (Grenzen für V01/B12) |
| `baseTargetCells` | Zielzellen bei Medium |
| `roomCeil` | Standard-Deckenhöhe der Räume |
| `runLength` | min/max Länge gerader Korridorstücke |
| `forwardWeight`, `sideWeight` | Wahrscheinlichkeit geradeaus vs. abbiegen |
| `roomSocketWeight`, `recentBias` | wie oft an Raum-Sockets bzw. an neuen Stellen weitergebaut wird |
| `keepClassChance` | Chance, die Korridorklasse beizubehalten |
| `roomCellRatio` | Zielanteil Raum- vs. Korridorzellen |
| `roomToRoomChance`, `corridorFromRoomChance` | direkte Raum-Raum-Verbindungen bzw. Korridor ab Raum |
| `adjacencyLoop.cc/cr/rr` | Chance, benachbarte Korridor/Raum-Zellen zusätzlich zu verbinden (Schleifen) |
| `loopsPer100` | Ziel-Schleifen pro 100 Zellen |
| `bridgeMaxLen`, `minLoopGraphDist` | Brückenkorridore für Schleifen: maximale Länge, Mindestabstand im Graph |
| `maxDeadEnds`, `maxDeadEndDepth` | erlaubte Sackgassen (nur mit Zweck) und ihre Tiefe |
| `sightlineMin`, `sightlineCount` | lange Sichtachsen (Zellen) und deren Mindestanzahl (V12) |
| `safeRoomMod`, `workshopMod` | Korrektur (siehe oben, Untergrenzen bleiben) |
| `corridorClasses[]` | `id`, `w` (Breite), `ceil`, `style`, Gewicht, Material-Overrides |
| `creatures` | aktive / passive / geheime Kreatur, für die Marker vorbereitet werden |
| `markerMinimums` | levelspezifische Marker-Mindestmengen (B03_LEVEL_MARKERS) |

## 5. Overrides (nur Debug/Tuning)

| Override | Wirkung |
|---|---|
| `targetCells` | Zielzellen (80–4000), Raster wird bei Bedarf vergrößert |
| `loopTarget` | Ziel-Schleifen (≥ 0) |
| `counts = { Tag = n }` | Pflichtmengen ändern; `Containment` bleibt immer 3 |
| `weights = { moduleId = w }` | Modulgewichte überschreiben (0 = nie zufällig) |

Unbekannte Schlüssel werden ignoriert. Das Dev-Panel setzt keine Overrides.

## 6. Modulkatalog (`ModuleCatalog.json`)

```json
{ "id": "office_2x2", "type": "Office", "cat": "room", "tags": [], "levels": ["Arrival", "Return"],
  "size": [2, 1, 2], "weight": 1.0, "furnish": "office", "loot": 3, "hide": 2,
  "s": [["N", 0, "door"], ["E", 1, "door"]] }
```

- `size` = Zellen X × Etagen × Z, `s` = Sockets `[Seite, Index, Art, Etage?, Breite?]`
- Seiten: `E` = +X, `S` = +Z, `W` = −X, `N` = −Z; Index läuft entlang der Seite
- `cat`: `start`, `exit`, `room`, `hall`, `stairs`, `ladder`, `corridorPiece`, `cap`
- `tags`: Funktion (`Entry`, `Exit`, `Containment`, `SafeRoom`, `Workshop`, `Storage`, `Security`,
  `SupplyLift`, `Secret`, `Technical`, `VerticalLink`, `VerticalLinkLadder`, `DeadEndPurpose`)
- `req: "only"` = nur über die Pflichtliste, `max` = Obergrenze pro Karte, `ceil` = eigene Deckenhöhe
- `furnish` = Rezept in `Furnishing/Recipes.luau` (B10_RECIPE_MISSING, falls es fehlt)
- `loot` / `hide` / `craft` = garantierte Marker im Raum (`RoomFurnisher` ergänzt fehlende)

Übersicht aller Module: [ROOM_TYPES.md](ROOM_TYPES.md).

## 7. Attribute auf `LockdownServer`

Siehe [README](../README.md#konfiguration-attribute-auf-serverscriptservicelockdownserver).
