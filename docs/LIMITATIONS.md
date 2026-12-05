# Grenzen, Teststand, umgesetzt vs. vorbereitet

## Ehrlicher Teststand

| Was | Status |
|---|---|
| Layout-Algorithmus (Python-Spiegel `tools/sim`) | **getestet:** alle 6 Level × mehrere Größen/Schwierigkeiten/Spielerzahlen, je viele Seeds, 0 fehlgeschlagene Karten, deterministisch |
| Luau-Code statisch (`tools/luau_lint.py`) | **geprüft:** Blockstruktur, Klammern, Fremdsyntax, `require`-Ziele, 0 Befunde |
| `.rbxlx` aus `tools/build_place.py` | **geprüft:** gültiges XML mit korrektem Baum |
| Luau-Code in Roblox Studio | **nicht ausgeführt.** In meiner Umgebung gibt es kein Roblox Studio. Den Download eines Luau-Interpreters (`luau`/`lune`) zum lokalen Ausführen hat die Sicherheitsrichtlinie der Sitzung blockiert. |
| Typprüfung (`--!strict`, Luau-LSP) | nicht ausgeführt |
| Python-Spiegel ↔ Luau | Logik von Hand portiert; Abweichungen im Detail sind möglich, bis die Layout-Signatur in Studio mit der Simulation verglichen wurde |

**Das heißt:** Der Layout-Algorithmus ist gut getestet. Geometrie, Möbel, Licht und Marker sind
sorgfältig geschrieben und statisch geprüft, liefen aber noch nie in Roblox. Rechne beim ersten
Start mit Laufzeitfehlern und optischen Fehlern. Die Validierung (`B00`–`B13`) ist dafür gebaut,
solche Fehler laut zu melden statt sie zu verschweigen.

### Luau lokal erlauben (optional)

Wenn du willst, dass ich den Luau-Code künftig selbst ausführe, braucht die Cloud-Umgebung Zugriff
auf den Download des Interpreters (z. B. GitHub-Releases von `luau-lang/luau` oder `lune-org/lune`)
oder ein Setup-Skript, das ihn installiert. Ohne Roblox-Engine ließe sich damit nur der reine
Layout-Teil testen (`LayoutGenerator`, `LayoutValidator`, `MapConfiguration`), nicht der Bau.

## Bitte in Studio prüfen (Reihenfolge)

1. **Start:** Ausgabe-Fenster auf `[LOCKDOWN] … generated` oder `generation FAILED` prüfen.
   Bei Fehlern steht der Code (`B00_BUILD_CRASH` mit Stacktrace-Meldung usw.) im Dev-Panel.
2. **Orientierung:** Wandschilder, Türnummern, Uhren, Wandleuchten zeigen in den Raum?
   Bogen-Ecken (Illusion), Doppeltüren, Treppenrichtung.
3. **Begehbarkeit:** Treppen (unsichtbare Keil-Collider), Hallen-Laufsteg, Leitern (`TrussPart`).
4. **SurfaceGui-Texte** auf Schildern und Zellen-Labels (Seite/Ausrichtung).
5. **Leistung:** Parts/Lichter im Bericht, FPS bei `Large`/`Huge`, Bauzeit.
6. **Raycast-Validierung:** zu streng oder zu locker? (z. B. B09 durch Türrahmen-Details)
7. **Rojo:** `$attributes` in `default.project.json` (Rojo 7.x) werden übernommen?
8. **Determinismus:** gleicher Seed zweimal ⇒ gleiche `LayoutSignature`.

## Bekannte Grenzen

- **Keine eigene Engstellen-Prüfung** (Artikulationspunkte). Fairness über Schleifen-Mindestzahl,
  Brückenkorridore und doppelte Vertikalverbindungen, siehe VALIDATION_RULES.md.
- **B13 Pathfinding** nur als Warnung und nur auf Wunsch (langsam, Navmesh-Grenzen an Leitern).
- **Lichtbudget:** Bei großen Karten werden Lichter niedriger Priorität abgeschaltet
  (`BudgetCulled`). Das ist Absicht, aber in sehr dunklen Leveln sichtbar.
- **Keine Textur-Assets:** Alle Oberflächen nutzen eingebaute Roblox-Materialien und Farben;
  Schrift über SurfaceGui. Keine Toolbox-Modelle, keine externen Assets, keine Asset-IDs.
- **`build_place.py`** schreibt keine Attribute (Binärformat) → Bootstrap nutzt Standardwerte.
- **Lighting.Technology = Future** wird über die Projektdatei gesetzt (Skripte dürfen es nicht).
- **Streaming:** Karten werden auf dem Server komplett gebaut; Clients sehen nur den gestreamten
  Teil. Die Dev-Overlays (Marker, X-Ray) wirken nur auf geladene Bereiche.
- **Vorherige Karte bleibt** bei Fehlschlag erhalten. Stürzt der Generator mitten im Kartentausch
  ab (`FATAL`), kann die alte Karte verloren sein.
- **Mehrspieler-Testlauf** nur über Studio „Local Server“; nie mit echten Spielern getestet.
- **Referenzbilder** zeigen Layouts, die bewusst nicht nachgebaut werden (Text hat Vorrang).

## Umgesetzt vs. vorbereitet

| Bereich | Umgesetzt (Phase 1) | Nur vorbereitet (Marker/Daten/Attribute) |
|---|---|---|
| Karte | 6 Level, prozedural, seed-basiert, 65 Module, 61 Einrichtungsrezepte, Korridor-Autotiling, Etagen, Treppen, Leitern, Hallen | – |
| Validierung | V01–V13, B00–B13, Reparatur, Neuversuche, Bericht | – |
| Objekte | 93 statische Objekttypen (Möbel, Umgebung, Technik) | Interaktion (`Interactable`), Tragen (`CarryableObject`) |
| Türen | Geometrie aller Türarten, offen, Spion, Zellenlabel, Geheimtür-Tarnung | Öffnen/Schließen/Abschließen (`ClosedYaw`, `Lockable`) |
| Licht | Normal- und Notlichtgruppe, Lighting-Profile, Budget | Strom, Flackern, Lockdown-Umschaltung |
| Schutzräume | ≥ 8, je 2 Etagenbetten, Spinde, Lager, Sicherheitstür | Schlafen, Beanspruchen, Abschließen |
| Haftzellen | genau A/B/C mit Gittertür und Hold-Points | Fangen, Befreien, Code-System |
| Kreaturen | – | alle Spawn-, Patrouillen-, Nischen-, Spiegel-, Schacht-, Deckenpfad-, Figuren-Marker |
| Spieler | temporärer DevSpawn | Spawnsystem (`PlayerSpawnCandidate`) |
| Loot/Crafting | – | `LootSpawn`, `FoodSource`, `CraftingStation`, `SupplyLift` |
| Events | – | `EventSocket` (GasValve, PowerNode, SupplyDrop, Breach), `TaskSocket` |
| Kameras/Sicherheit | statische Kameras, Konsolen | `SecurityCameraMount`, `SecurityMonitor` |
| Levelwechsel | – | `LevelTransition` (`NextLevel`) |
| Dev-Modus | Level/Seed/Größe/Schwierigkeit/Spieler, Neu generieren, Bericht, Teleport, Marker, X-Ray | – |

**Nicht enthalten** (wie gefordert): Menüs, HUD, Lobby/Matchmaking, Shop, Speichern, Währung,
Klassen, Charaktermodelle, Inventar, Crafting, Tragephysik, Spawnsystem, Fangen/Befreien,
Monster-KI/-Modelle, Lockdown-Zeit, Schlafen, Events, Sounddesign, Voice, Kamerasystem,
Zuschauer, Admin-Panel.
