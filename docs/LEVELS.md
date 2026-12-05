# Level-Gestaltung

Die Referenzboards bestimmen den **Stil** (Materialien, Licht, Objekte), nicht das Layout. Das
Layout ist bei jedem Seed anders. Wo Bild und Text sich widersprechen, gilt der Text
(siehe [REFERENCE_CONFLICTS.md](REFERENCE_CONFLICTS.md)).

**Horror steigt, Schwierigkeit nicht:** Ab Level 3 ist die Notbeleuchtung an, die Grundhelligkeit
sinkt, Nebel und Kontrast steigen, und es gibt mehr Verfall und Nischen. Mengen (Schutzräume,
Werkstätten, Loot) folgen nur Schwierigkeit, Größe und Spielerzahl, mit festen Untergrenzen.

## Übersicht

| # | Level | Etagen | Korridorklassen (Breite) | Normal-Licht | Notlicht an | Kreaturen (aktiv / passiv / geheim) |
|---|---|---|---|---|---|---|
| 1 | THE ARRIVAL | 2 | wide 14, standard 10, narrow 7 | warmweiß, 1.1 | nein | Wanderer / Lurker / Watcher |
| 2 | THE MAINTENANCE | 3 | artery 16, standard 10, narrow 7, duct 5 | kaltweiß, 1.2 | nein | Listener / VentDweller / – |
| 3 | THE BLACKOUT | 2 | wide 14, standard 10, narrow 7, duct 5 | warm, 1.0 | **ja** | Hollow / Lurker / Reflection |
| 4 | THE ILLUSION | 2 | grand 14, standard 10, servant 7 | Bernstein, 0.9 | nein | Impostor / Guest / EmptyChair |
| 5 | THE DEPTHS | 3 | grate 10, tunnel 8, narrow 6, duct 5 | warm, 0.85 | **ja** | Crawler / Buried / – |
| 6 | THE RETURN | 2 | wide 14, standard 10, narrow 7 | warm, 0.9 | **ja** | Echo / Forgotten / Remnants |

Verfall-Parameter aus `Geometry/Themes.luau` (Anteile 0–1):

| Level | kaputte Lichter | Flackern | Schäden | Nässe | umgestürzt | Trümmer |
|---|---|---|---|---|---|---|
| Arrival | 0.02 | 0.03 | 0 | 0 | 0 | 0 |
| Maintenance | 0.05 | 0.08 | 0.1 | 0.15 | 0 | 0.05 |
| Blackout | 0.6 | 0.25 | 0.35 | 0.35 | 0.05 | 0.2 |
| Illusion | 0.03 | 0.05 | 0 | 0 | 0 | 0 |
| Depths | 0.25 | 0.2 | 0.45 | 0.3 | 0.05 | 0.25 |
| Return | 0.45 | 0.3 | 0.55 | 0.4 | 0.3 | 0.35 |

Illusion ist bewusst „sauber“: der Horror kommt dort aus Figuren, Spiegeln und Sitzplätzen,
nicht aus Verfall.

Die Kreaturen sind **nicht** implementiert: das Level erzeugt nur die Marker, die sie später
brauchen (siehe [MARKERS.md](MARKERS.md)).

## 1 · THE ARRIVAL

- **Stil:** Teppich, gelbliche Tapete mit Holzsockel, abgehängte Rasterdecke mit Paneelleuchten,
  Rezeption mit Retro-PC, Großraumbüros, Säulenhallen, Wartebereiche, Konferenzräume, Archive.
- **Licht:** Profil `Arrival`: Ambient (34,31,26), leichter Dunst, Bloom 0.35. Fast alle
  Deckenleuchten an, einzelne mit `FlickerCandidate`.
- **Marker-Minima:** MirrorEncounterPoint ≥ 4, DarkNiche ≥ 6, SightlineAnchor ≥ 4.
- **Kreatur-Vorbereitung:** Sichtachsen und Patrouillenknoten (Wanderer), dunkle Ecken (Lurker),
  ApparitionPoints am Ende langer Achsen (Watcher).

## 2 · THE MAINTENANCE

- **Stil:** Beton, Stahl, gelbe Geländer, Rohrbündel, Tanks, Pumpen, Kessel, Schaltschränke,
  Bodenroste, Kabeltrassen. 3 Etagen mit Treppen, Leitern und Hallen mit Laufsteg.
- **Licht:** Profil `Maintenance`: kühles Grün-Grau, Käfigleuchten, Röhren.
- **Marker-Minima:** VentEncounterPoint ≥ 10, NoiseSource ≥ 8, DistractionPoint ≥ 8.
- **Kreatur-Vorbereitung:** NoiseSource an Maschinen (Listener), Lüftungsschächte mit
  `VentShortcutCandidate`-Paaren und VentEncounterPoints (VentDweller).

## 3 · THE BLACKOUT

- **Stil:** Sektor M-3, Verteilerräume, Generatorräume, Fässer, Pfützen, vergitterte rote
  Notleuchten, viele Leitstellen.
- **Licht:** Profil `Blackout`: sehr dunkles Ambient (12,9,9), dichter roter Dunst, Kontrast 0.16.
  Notlicht-Gruppe ist an, viele Normal-Lichter sind aus oder kaputt (`Broken`).
- **Marker-Minima:** MirrorEncounterPoint ≥ 5, DarkNiche ≥ 8, LightIsland ≥ 10.
- **Kreatur-Vorbereitung:** LightIsland = verlässlich beleuchtete Zonen (Hollow), dunkle Nischen
  (Lurker), Spiegel (Reflection).

## 4 · THE ILLUSION

- **Stil:** Hotel/Herrenhaus: Bögen, Kronleuchter, Holzvertäfelung, Läufer, Gemälde, Bibliothek,
  Speisesaal, Ballsaal, Kamine, Schaufensterpuppen, Sessel.
- **Licht:** Profil `Illusion`: warmes Bernstein, Wandleuchten statt Deckenleuchten in Korridoren,
  Bloom 0.5.
- **Marker-Minima:** DecorFigureSocket ≥ 12, SeatedFigureSocket ≥ 10, MirrorEncounterPoint ≥ 3.
- **Kreatur-Vorbereitung:** Puppen-Positionen (Impostor), Sessel (Guest / EmptyChair).

## 5 · THE DEPTHS

- **Stil:** Gitterroste, Rohrhallen, Tunnel, Zisternenhalle, Bunkerbüros, Notzugänge,
  beschädigte Kammern. 3 Etagen, niedrigere Decken, mehr Schleifen (`loopsPer100` = 5).
- **Licht:** Profil `Depths`: fast schwarzes Ambient (9,10,11), Haze 2, Sättigung −0.25.
  Notlicht an.
- **Marker-Minima:** CeilingMovementPath ≥ 12, WallNiche ≥ 14, HideSpot ≥ 30.
- **Kreatur-Vorbereitung:** Deckenpfade mit `PathId`/`PathIndex` (Crawler), tiefe Wandnischen
  (Buried); jeder Raum bekommt ein zusätzliches Versteck.

## 6 · THE RETURN

- **Stil:** zerfallene Arrival: abblätternde Tapete, fehlende Deckenplatten, umgestürzte Stühle,
  Flecken, Trümmer, rotes Notlicht.
- **Licht:** Profil `Return`: dunkel (14,10,10), Kontrast 0.2, Sättigung −0.22. Notlicht an.
- **Marker-Minima:** MirrorEncounterPoint ≥ 5, DarkNiche ≥ 10, SightlineAnchor ≥ 5,
  ApparitionPoint ≥ 8.
- **Kreatur-Vorbereitung:** Patrouillen und Sichtachsen (Echo), dunkle Nischen (Forgotten),
  ApparitionPoints (Remnants).
- **Ausgang:** `LevelTransition` mit `NextLevel = "FacilityExit"` (Anzeigename SURFACE).

## Lichtgruppen

Jede Leuchte ist ein Model mit `LightFixture` und genau einem der Tags `LightNormal` /
`LightEmergency`, dazu die Attribute `LightGroup`, `PowerCircuitGroup` (`<Sektor>/MAIN` bzw.
`<Sektor>/EMERGENCY`), `BaseBrightness`, `BaseEnabled`, `Broken`, `FlickerCandidate`,
`Priority` (1–3), `RoomId` und `SectorId`. Ein späteres Strom-/Lockdown-System kann Gruppen über diese Tags schalten.
**Es gibt keinen Lockdown-Timer und kein Umschalten in Phase 1.**

Lichtbudget: Über `maxDynamicLights` werden Lichter mit Priorität 3, dann 2 deterministisch
abgeschaltet (`BudgetCulled = true`, `BaseEnabled = false`).
