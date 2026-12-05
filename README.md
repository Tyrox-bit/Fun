# LOCKDOWN – Phase 1: Prozedurale Level-Welten

Roblox-Horror-Survival **LOCKDOWN**, Phase 1: **nur die Karte**. Sechs prozedural generierte
Level-Welten mit Architektur, Materialien, Beleuchtung, statischen Umgebungsobjekten,
Raumbibliotheken, Markern für spätere Systeme und automatischer Validierung.

| # | Level | Atmosphäre (aus Referenzboards + Text) |
|---|---|---|
| 1 | THE ARRIVAL | Teppich, gelbe Tapete, Rasterdecke, Rezeption mit Retro-PC, Büros, Säulenhallen |
| 2 | THE MAINTENANCE | Beton, Rohre, Tanks, gelbe Geländer, Schaltschränke, Bodenroste, 3 Etagen |
| 3 | THE BLACKOUT | Sektor M-3, Notbeleuchtung (rot, vergittert), Verteilerräume, Fässer, Pfützen |
| 4 | THE ILLUSION | Hotel/Herrenhaus: Bögen, Kronleuchter, Holzvertäfelung, Läufer, Schaufensterpuppen |
| 5 | THE DEPTHS | Gitterroste, Rohrhallen, Tunnel, Wandnischen, Notzugänge, 3 Etagen |
| 6 | THE RETURN | Zerfallene Arrival: abblätternde Tapete, Deckenlöcher, umgestürzte Stühle, rotes Licht |

Horror steigt pro Level über Licht, Zerfall und Atmosphäre – **nicht** über die Schwierigkeit
(Raumanzahlen, Schutzräume, Werkstätten hängen nur von Schwierigkeitsstufe/Spielerzahl/Größe ab).

---

## Installation & Start

### Variante A – Rojo (empfohlen)

1. [Rojo](https://rojo.space) installieren (CLI + Studio-Plugin, Version 7.x).
2. Im Projektordner: `rojo serve`
3. Roblox Studio → leeren Baseplate-Ort öffnen → **Baseplate löschen** → Rojo-Plugin → *Connect*.
   (`default.project.json` setzt StreamingEnabled, Lighting.Technology = Future und die
   Konfigurations-Attribute.)
4. **Play** drücken. Der Server generiert automatisch THE ARRIVAL mit zufälligem Seed und setzt
   dich auf den temporären DevSpawn.

Alternativ ohne Live-Sync: `rojo build -o LOCKDOWN.rbxlx` und die Datei in Studio öffnen.

### Variante B – ohne Rojo

```bash
python3 tools/build_place.py
```

Erzeugt `build/LOCKDOWN.rbxlx` (nur Python-Standardbibliothek). In Studio öffnen, Play drücken.
Hinweis: Diese Variante schreibt keine Attribute auf `LockdownServer`; der Bootstrap nutzt dann
die Standardwerte (siehe unten). Die `.rbxlx`-Erzeugung ist mit einem XML-Parser geprüft, das
Öffnen in Studio konnte ich nicht selbst testen.

### Konfiguration (Attribute auf `ServerScriptService.LockdownServer`)

| Attribut | Standard | Bedeutung |
|---|---|---|
| `AutoGenerate` | `true` | Karte beim Serverstart erzeugen |
| `StartLevel` | `Arrival` | `Arrival`, `Maintenance`, `Blackout`, `Illusion`, `Depths`, `Return` |
| `StartSeed` | `""` | leer = Zufall, Ziffern = Zahl, Text = gehasht (`"lockdown"` ist gültig) |
| `StartSize` | `Medium` | `Small`, `Medium`, `Large`, `Huge` |
| `StartDifficulty` | `Normal` | `Easy`, `Normal`, `Hard`, `Nightmare` |
| `StartPlayers` | `1` | 1–4 (beeinflusst Loot/Lager/Nahrung) |
| `Pathfinding` | `false` | zusätzlicher PathfindingService-Test (nur Warnungen) |
| `DebugEnabled` | `false` | Dev-Modus in **Live**-Servern erlauben (in Studio immer an) |
| `DebugUserIds` | `""` | weitere UserIds für den Dev-Modus in Live-Servern, z. B. `"123,456"` |

---

## Dev-/Testmodus

**F2** oder Knopf **DEV** unten links (erscheint nur, wenn der *Server* die Berechtigung bestätigt).

- Level, Größe, Schwierigkeit, Spielerzahl wählen, Seed eingeben → **GENERATE**
- **Random seed** · derselbe Seed erneut = einfach noch einmal **GENERATE** (Seed bleibt im Feld)
- Validierungsausgabe: alle Versuche mit Fehlercodes, Warnungen, Statistik (Parts, Lichter,
  Marker pro Typ, Schleifen, Sackgassen, Zeiten, Layout-Signatur)
- Teleport: Eingang, Ausgang, Zelle A/B/C, nächster Schutzraum, zufälliger Knoten
- **Markers** (lokal): zeigt alle Marker als farbige Kugeln mit Typnamen
- **X-Ray** (lokal): blendet Decken aus für die Übersicht
- **Path test**: optionaler PathfindingService-Test vom Eingang zu Schutzräumen/Zellen/Ausgang

Rechte werden **nur serverseitig** geprüft (Studio, Ortsbesitzer, Gruppenrang ≥ 254 oder
`DebugUserIds`, und in Live-Servern zusätzlich `DebugEnabled = true`).

**Reproduzierbarkeit:** gleicher Seed + gleiche Optionen + gleiche Generator-Version
(`LD-MAPGEN-1.0.0`) ⇒ gleiche Karte. Die Layout-Signatur in der Ausgabe macht das prüfbar.

---

## Projektstruktur

```
default.project.json          Rojo-Projekt
src/shared/                   -> ReplicatedStorage.LockdownShared
  Data/GenerationDefaults.json   globale Parameter, Budgets, Retry-Grenzen
  Data/LevelDefinitions.json     6 Level: Etagen, Korridorklassen, Kreaturen, Marker-Minima
  Data/ModuleCatalog.json        Raumbibliothek (65 Module, Sockets, Tags, Rezepte)
  RNG, SeedUtilities, Constants, Tags, MapConfiguration, ModuleRegistry
src/server/                   -> ServerScriptService.LockdownServer
  Bootstrap.server.luau          Testaufbau: Auto-Generierung, Dev-Spawn, Dev-Modus
  MapGenerator/init.luau         Orchestrator (Versuche, Validierung, Kartentausch)
  MapGenerator/Layout*.luau      abstraktes Layout (Zellen, Module, Verbindungen) + Validierung
  MapGenerator/Geometry/         Builder, Themes, Shell, WallLines, Doors, Structures, Licht
  MapGenerator/Props/            93 statische Objekttypen (Möbel, Umgebung, Technik)
  MapGenerator/Furnishing/       RoomCanvas, 61 Rezepte, RoomFurnisher, CorridorDressing
  MapGenerator/MapValidator.luau Validierung der gebauten Karte (Raycasts, Budgets, Marker)
  MapGenerator/LightingConfiguration.luau  Lighting-Profil pro Level + Lichtbudget
  DebugTools/DebugService.luau   Dev-Modus (Server, Rechteprüfung, Remotes)
src/client/DebugPanel.client.luau  Dev-Panel (kein finales UI)
tools/sim/                    Python-Spiegel des Layout-Generators + Testlauf
tools/luau_lint.py            statischer Struktur-Check der Luau-Dateien
tools/build_place.py          .rbxlx ohne Rojo
tools/gen_room_docs.py        erzeugt docs/ROOM_TYPES.md aus den Daten
docs/                         Dokumentation (siehe unten)
```

## Dokumentation

- [docs/GENERATOR_PARAMETERS.md](docs/GENERATOR_PARAMETERS.md) – alle Parameter und Formeln
- [docs/ROOM_TYPES.md](docs/ROOM_TYPES.md) – Raumtypen pro Level (aus den Daten erzeugt)
- [docs/LEVELS.md](docs/LEVELS.md) – Gestaltung, Licht und Kreaturen-Vorbereitung pro Level
- [docs/VALIDATION_RULES.md](docs/VALIDATION_RULES.md) – alle Prüfregeln (V01–V13, B00–B13)
- [docs/MARKERS.md](docs/MARKERS.md) – Tags, Marker, Attribute für spätere Systeme
- [docs/LIMITATIONS.md](docs/LIMITATIONS.md) – Grenzen, Teststand, umgesetzt vs. vorbereitet
- [docs/REFERENCE_CONFLICTS.md](docs/REFERENCE_CONFLICTS.md) – Bild/Text-Konflikte und Entscheidungen

## Tests, die ohne Studio laufen

```bash
python3 tools/sim/run_tests.py 30
```

```bash
python3 tools/luau_lint.py
```

Der erste Befehl testet den Layout-Algorithmus (Python-Spiegel der Luau-Logik) über alle Level,
Größen und Schwierigkeiten inkl. Determinismus; der zweite prüft die Luau-Dateien statisch auf
Block-/Klammerfehler und fehlende `require`-Ziele. **Beides ersetzt keinen Test in Roblox Studio**
– siehe [docs/LIMITATIONS.md](docs/LIMITATIONS.md).
