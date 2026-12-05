# Validierungsregeln

Die Generierung läuft in drei Prüfstufen. Ein **Fehler** verwirft den Versuch; eine **Warnung**
erscheint nur im Bericht. Nichts schlägt still fehl: jeder Versuch steht mit seinen Codes im
Bericht (`report.attempts`) und in der Dev-Panel-Ausgabe.

```
Layout (abstrakt)  --V01..V13-->  Bau (Instanzen, noch nicht in Workspace)  --B00..B06, B10/B11-->
Einhängen in Workspace  --B07..B13 (Raycasts)-->  fertig
```

## Ablauf bei Fehlern

1. **Reparatur im Layout:** fehlende Pflichträume werden nachträglich angesetzt
   (`repairTriesPerItem` = 400 Versuche je Raum), Schleifen über Brückenkorridore ergänzt.
2. **Neuer Versuch:** schlägt die Validierung fehl, folgt ein neues Layout mit abgeleitetem Seed
   (`deriveSeed(seed, "layout", versuch)`). Das bleibt reproduzierbar: gleicher Seed ⇒ gleiche Versuchsfolge.
3. **Grenzen:** höchstens 12 Layout-Versuche und 3 Bauversuche.
4. **Endgültiger Fehlschlag:** Der Bericht hat `ok = false` und den Code `GENERATION_FAILED` mit
   allen Codes aller Versuche. **Die vorherige Karte bleibt erhalten.** Sie wird erst gelöscht,
   wenn die neue Karte auch die physische Prüfung bestanden hat.
5. Ein Absturz im Generator selbst wird abgefangen (`FATAL`) und gemeldet.

## Stufe 1 – Layout (`LayoutValidator.luau`, gespiegelt in `tools/sim`)

| Code | Stufe | Regel |
|---|---|---|
| `V01_BOUNDS` | Fehler | jede Zelle liegt im Raster (`gridHalf`) und in den Etagen des Levels |
| `V01_OVERLAP` | Fehler | keine Zelle gehört zu zwei Platzierungen |
| `V02_DANGLING` | Fehler | keine Öffnung ins Nichts: jeder Socket ist verbunden oder zugemauert |
| `V02_MISALIGNED` | Fehler | Verbindungen liegen auf benachbarten Zellen derselben Etage, Richtungen passen |
| `V02_NARROW` | Fehler | jede Öffnung ist ≥ 4.5 Studs breit |
| `V03_CONTAINMENT` | Fehler | genau 3 Haftzellen (A, B, C) |
| `V03_ENTRY` / `V03_EXIT` | Fehler | genau ein Eingang und genau ein Ausgangsbereich |
| `V03_MISSING_<Tag>` | Fehler | Pflichtmenge pro Funktion (SafeRoom ≥ 8, Workshop, Storage, Security, Technical, SupplyLift, Secret, VerticalLink) |
| `V03_CRAFTING` | Fehler | genügend Crafting-Plätze (`Workshop × 2 + 2`) |
| `V04_UNREACHABLE` | Fehler | jede Platzierung ist vom Eingang erreichbar |
| `V04_SECRET_UNREACHABLE` | Fehler | Geheimräume sind über ihre Geheimtür erreichbar |
| `V04_SECRET_EXPOSED` | Warnung | Geheimraum auch ohne Geheimtür erreichbar |
| `V05_LOOPS` | Fehler | unabhängige Schleifen ≥ 0.7 × Zielwert (keine reinen Bäume, Alternativrouten) |
| `V06_DEEP_BRANCH` | Fehler / Warnung | Fehler bei Asttiefe > `maxDeadEndDepth + 1`, Warnung bei > `maxDeadEndDepth` |
| `V07_PURPOSELESS_DEAD_END` | Fehler | kein Korridor endet blind: Korridor-Sackgassen brauchen einen Abschluss mit Zweck (`DeadEndPurpose`-Modul, z. B. Vorratsnische). Räume mit nur einer Tür sind erlaubt (Schutzräume, Lager …) |
| `V08_EXIT_TOO_CLOSE` | Fehler | Ausgang ≥ 55 % der größten Graphdistanz vom Eingang |
| `V09_TRANSPORT` | Fehler | SafeRoom, Workshop, Storage, Containment, Exit, SupplyLift, Security sind vom Eingang über Öffnungen ≥ 5.5 Studs und ohne Leitern erreichbar (spätere Transporte) |
| `V10_VERTICAL` | Fehler | benachbarte Etagen sind durch ≥ 2 begehbare Vertikalverbindungen verbunden (≥ 1, wenn eine der Etagen < 20 Zellen hat) |
| `V11_TOO_SMALL` | Fehler | ≥ 85 % der Zielzellen erreicht |
| `V12_SIGHTLINES` | Fehler | Mindestanzahl langer Sichtachsen (`sightlineCount` mit Länge ≥ `sightlineMin`) |
| `V13_HIDE` / `V13_LOOT` | Warnung | Versteck- und Loot-Kapazität der Module; der Bau ergänzt fehlende Marker |

## Stufe 2 – Bau, strukturell (`MapValidator.validateStructure`)

Läuft, bevor die Karte in den Workspace kommt.

| Code | Regel |
|---|---|
| `B00_BUILD_CRASH` | Bau hat einen Laufzeitfehler geworfen (Meldung im Bericht) |
| `B10_RECIPE_MISSING` | Modul verweist auf ein unbekanntes Einrichtungsrezept |
| `B10_RECIPE_ERROR` | Rezept hat einen Fehler geworfen (der Raum ist dann unvollständig) |
| `B11_FURNISH_ERROR` | Rollenmarker, Loot-, Versteck-, Crafting-Ergänzung, Licht oder Verfall gescheitert |
| `B01_PART_BUDGET` | Parts ≤ `maxParts` (70 000) |
| `B02_LIGHT_BUDGET` | aktive Lichter ≤ 900 (nach Kürzung), Schattenlichter ≤ 60 |
| `B03_MARKERS` | globale Minima: genau 1 `LevelEntry`; ≥ 1 `DevSpawn`, `ExitPoint`, `LevelTransition`, `SecurityMonitor`, `ConnectionPoint`; `PlayerSpawnCandidate` ≥ 8, `EntitySpawnCandidate` ≥ 6, `SecurityCameraMount` ≥ 12, `EventSocket` ≥ 10 (davon `GasValve` ≥ 6), `PatrolNode` ≥ 20; `CraftingStation`, `LootSpawn`, `FoodSource`, `HideSpot`, `SupplyLift`, `SecretRoom` je ≥ Konfiguration |
| `B03_LEVEL_MARKERS` | levelspezifische Minima aus `markerMinimums` |
| `B04_CONTAINMENT` | genau je eine Zelle A, B, C mit `ContainmentCell`, Hold-Points und Zellentür |
| `B05_SAFEROOM` | jeder Schutzraum: genau 4 `SleepSlot` (2 Etagenbetten), ≥ 1 Versteck/Spind, abschließbare Sicherheitstür; Anzahl ≥ Konfiguration und ≥ 8; Kandidaten-Marker = Anzahl Schutzräume |
| `B06_DOOR_INTEGRITY` | jede Öffnung ist in **beide** Wände geschnitten, ≥ 6.5 Studs hoch, ≥ 4.9 Studs breit |

## Stufe 3 – Bau, physisch (`MapValidator.validatePhysical`)

Läuft im Workspace mit Raycasts, die nur die neue Karte treffen (`RespectCanCollide`).

| Code | Stufe | Regel |
|---|---|---|
| `B07_FLOOR` | Fehler | unter jeder begehbaren Zelle liegt kollidierender Boden (keine Lücken) |
| `B08_CEILING` | Fehler | über jeder Zelle ist eine Decke |
| `B09_OPENING_BLOCKED` | Fehler | jede Tür/Öffnung ist in Hüfthöhe 6 Studs tief frei (keine Möbel im Weg) |
| `B10_WALKWAY_WIDTH` | Fehler | Korridorzellen (außer Schächte) bleiben ≥ 5.5 Studs breit |
| `B12_BOUNDS` | Fehler | keine Geometrie außerhalb der Rastergrenzen (keine Streu-Parts) |
| `B13_PATHFINDING` | Warnung | optional: `PathfindingService` vom DevSpawn zu Schutzräumen, Zellen und Ausgang |

B13 ist bewusst nur eine Warnung: Das Navmesh von Roblox hat bekannte Grenzen an Leitern und
Rampen, und die Erreichbarkeit ist schon durch V04/V09/V10 auf Graphebene garantiert.
Obere Zellen von Hallen, Treppen und Leiterschächten werden bei B07 ausgelassen (dort ist
absichtlich Luftraum).

## Was (noch) nicht geprüft wird

- **Engstellen / Artikulationspunkte:** Es gibt keine eigene Regel gegen einzelne Korridore, deren
  Sperrung die Karte teilt. Fairness entsteht indirekt über V05 (Mindestzahl Schleifen),
  Brückenkorridore und V10 (zwei Vertikalverbindungen). `validation.maxBottleneckFailures` in
  `GenerationDefaults.json` ist dafür reserviert, wird aber noch nicht ausgewertet.
- Erreichbarkeit mit echter Spielerphysik (nur optional über B13).

## Zusätzliche Checks ohne Roblox

| Werkzeug | Prüft |
|---|---|
| `python3 tools/sim/run_tests.py N` | Layout-Generator + V01–V13 für alle Level × Größen × Schwierigkeiten mit N Seeds, Determinismus (gleicher Seed ⇒ gleiche Signatur) |
| `python3 tools/luau_lint.py` | Block-/Klammerbalance, typische Fremdsyntax (`!=`, `&&`, `elif` …), `require`-Ziele. Kein Typcheck |
