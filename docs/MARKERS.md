# Marker, Tags und Attribute

Alle Namen stehen zentral in `src/shared/Tags.luau`. Spätere Systeme (KI, Loot, Schlaf, Kameras,
Events, Türen, Strom) sollen **nur** diese Namen benutzen und die Karte über `CollectionService`
abfragen, nicht über Instanzpfade.

```lua
local CollectionService = game:GetService("CollectionService")
for _, att in ipairs(CollectionService:GetTagged("SleepSlot")) do
	print(att:GetAttribute("RoomId"), att.WorldCFrame)
end
```

## Aufbau

- **Marker** sind `Attachment`s in einem unsichtbaren, nicht kollidierenden Part `MarkerAnchor` im
  jeweiligen Raum-Model. Position und Ausrichtung = `WorldCFrame` (LookVector zeigt in die
  sinnvolle Richtung, z. B. aus der Nische in den Raum).
- Jeder Marker trägt den Tag `LockdownMarker` **und** seinen Typ-Tag, plus die Attribute
  `MarkerType`, `MarkerId`, `RoomId`, `SectorId`, `LevelId`, `Storey`.
- **Interaktive Objekte** sind Models mit Tag `Interactable` und den Attributen
  `InteractableType`, `InteractableId`, `PropType`, `RoomId`, `Variant`.
- **Tragbare Objekte** haben zusätzlich Tag `CarryableObject` und `CarryClass`
  (`Light` / `Medium` / `Heavy` / `TwoPerson`) plus `Weight`. Ein Tragesystem gibt es nicht.

## Struktur-Tags

| Tag | Auf | Attribute |
|---|---|---|
| `LockdownGeneratedMap` | Wurzel-Model der Karte | `Seed`, `SeedText`, `GeneratorVersion`, `LevelId`, `Difficulty`, `PlayerCount`, `MapSize`, `LayoutAttempt`, `LayoutSignature`, `NextLevel` |
| `LockdownRoom` | jedes Raum- und Korridor-Model | `RoomId`, `RoomType`, `ModuleId`, `SectorId`, `RoomNumber`, `Storey`, `PowerCircuitGroup` |
| `LockdownCorridor` | Korridorzellen | wie oben |
| `LockdownDoor` | jedes Tür-/Öffnungs-Model | `DoorId`, `DoorType`, `DoorState` (`"Open"`), `Lockable`, `ConnectsRooms`, `RoomId`, `Width`, `Height`; Türblätter mit `ClosedYaw`, `ClosedOffsetY` |
| `DoorPeephole` | Sicherheitstüren mit Spion | – |
| `SecretDoor` | getarnte Geheimtüren | `Disguise` |
| `LightFixture` | jedes Leuchten-Model | siehe Licht |
| `LightNormal` / `LightEmergency` | die `Light`-Instanz | `LightGroup`, `PowerCircuitGroup`, `BaseBrightness`, `BaseEnabled`, `Broken`, `FlickerCandidate`, `Priority`, `RoomId`, `SectorId`, ggf. `BudgetCulled` |
| `Mirror`, `WallClock` | Spiegel, Uhren | – |

`DoorType`: `door`, `double`, `security`, `cell`, `blast`, `secret`, `arch`, `stair`.
Alle Türen sind in Phase 1 **offen**; `ClosedYaw`/`ClosedOffsetY` beschreiben die Schließlage
für ein späteres Türsystem.

## Marker-Typen

| Marker | Erzeugt von | Zusatzattribute / Bedeutung |
|---|---|---|
| `ConnectionPoint` | jeder Durchgang (Doors) | Mitte der Öffnung |
| `LevelEntry` | Eingangsraum | genau einer pro Karte |
| `DevSpawn` | Eingangsraum + unsichtbare `SpawnLocation` (`DevOnly`) | **temporär**, kein Spawnsystem |
| `PlayerSpawnCandidate` | Eingangsbereich | ≥ 8 Kandidaten |
| `ExitPoint`, `LevelTransition` | Ausgangsbereich | `FromLevel`, `NextLevel` |
| `ContainmentCell` | Haftzellen | `ContainmentLabel` = `A` / `B` / `C` |
| `ContainmentHoldPoint` | Haftzellen | 2 pro Zelle, Platz für gefangene Spieler |
| `SafeRoomCandidate` | Schutzräume | einer pro Schutzraum (Raummitte) |
| `SleepSlot` | Etagenbetten | 4 pro Schutzraum (2 Betten × 2 Matratzen) |
| `HideSpot` | Spinde, Betten, Schreibtische, Theken, Nischen | `HideType` = `Locker`, `UnderBed`, `UnderDesk`, `BehindCounter`, `WallNiche`, `Corner`, `Crouch` |
| `LootSpawn` | Regale, Kisten, Notfallkästen, Ergänzung | `LootTier` = `Common`, `Uncommon`, `Tools`, `Supplies`, `Rare`, `Emergency`, `Supply` |
| `FoodSource` | Automaten, Wasserspender, Speiseaufzüge, Versorgungsaufzüge | – |
| `CraftingStation` | Werkbänke | ≥ Workshop × 2 + 2 |
| `SupplyLift` | Versorgungsaufzug | Käfig mit Loot/Food/Event-Sockel |
| `Dumbwaiter` | Speiseaufzug | – |
| `SecretRoom` | geheime Vorratsräume | – |
| `SecurityCameraMount` | Kameras (Räume + Korridor-Kreuzungen) | ≥ 12 |
| `SecurityMonitor` | Sicherheitskonsolen | – |
| `SpeakerMount` | Lautsprecher | – |
| `ClockMount` | Wanduhren | – |
| `EventSocket` | Ventile, Sicherungskästen, Versorgungsaufzug, Ergänzung | `EventType` = `GasValve`, `PowerNode`, `SupplyDrop`, `Breach` |
| `TaskSocket` | Sicherungskästen, Generatoren, Ventile, Schaltschränke | Reparatur-/Aufgabenpunkte |
| `PatrolNode` | jeder Raum und Korridor | Knoten für spätere KI-Pfade |
| `EntitySpawnCandidate` | globale Ergänzung, sortiert nach Graphdistanz zum Eingang | ≥ 6, weit vom Eingang |
| `NavigationLandmark` | Säulen, markante Objekte | Orientierung |
| `SightlineAnchor` | Start/Ende langer gerader Sichtachsen | Wanderer, Watcher, Echo |
| `ApparitionPoint` | fernes Ende langer Sichtachsen | Watcher, Remnants |
| `MirrorEncounterPoint` | Spiegel | Reflection |
| `DarkNiche` | unbeleuchtete Ecken/Nischen | Lurker, Forgotten |
| `WallNiche` | tiefe Wandnischen (Depths) | Buried |
| `CeilingMovementPath` | Deckenpfade (Depths) | `PathId`, `PathIndex`; Crawler |
| `VentEncounterPoint` | Lüftungsgitter, Schächte | VentDweller |
| `VentShortcutCandidate` | Schachtenden | paarweise über `VentLinkId` |
| `NoiseSource` | Maschinen | Listener |
| `DistractionPoint` | Alarmknöpfe, Jukeboxen, Radios | Ablenkung |
| `LightIsland` | verlässlich beleuchtete Zonen | Hollow; nur mit Notlicht-Leveln gehäuft |
| `DecorFigureSocket` | Schaufensterpuppen | Impostor |
| `SeatedFigureSocket` | Sessel | Guest, EmptyChair |
| `InteractableSocket` | – | **reserviert**, wird noch nicht erzeugt |

## Mindestmengen

Globale Minima: siehe `B03_MARKERS` in [VALIDATION_RULES.md](VALIDATION_RULES.md).
Levelspezifische Minima: `markerMinimums` in `LevelDefinitions.json`, aufgelistet in
[LEVELS.md](LEVELS.md). Fehlen Marker nach der Einrichtung, ergänzt `CorridorDressing.globalPass`
sie deterministisch an passenden Stellen. Gelingt das nicht, schlägt der Versuch mit
`B03_LEVEL_MARKERS` fehl.

## Debug-Ansicht

Im Dev-Panel blendet **Markers** alle Marker lokal als farbige Kugeln mit Typnamen ein.
