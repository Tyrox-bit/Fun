# Raumtypen pro Level

> Automatisch erzeugt mit `python3 tools/gen_room_docs.py` aus `ModuleCatalog.json` und
> `LevelDefinitions.json`. Nicht von Hand bearbeiten – Daten ändern und neu erzeugen.

Größe = Zellen X × Etagen × Z (1 Zelle = 20 × 20 Studs, 1 Etage = 24 Studs). Sockets: Seite,
Zellindex, Öffnungsart (E2 = obere Etage). `loot/hide/craft` = garantierte Marker-Anzahl im Raum.
Gewicht 0 / `nur Pflicht` = wird nur über die Pflichtliste gesetzt, nie zufällig.

## Gemeinsame Funktionsräume (alle Level)

| Modul | Typ | Größe | Tags | Sockets | loot/hide/craft |
|---|---|---|---|---|---|
| `exit_area` | ExitArea (Ausgang) | 3×1×3 | Exit | N1 blast | 0/0/0 |
| `containment_cell` | ContainmentCell (Raum) | 2×1×2 | Containment | N0 cell | 0/0/0 |
| `saferoom_square` | SafeRoom (Raum) | 2×1×2 | SafeRoom | N1 security | 2/2/0 |
| `saferoom_wide` | SafeRoom (Raum) | 3×1×2 | SafeRoom | N1 security | 3/2/0 |
| `workshop` | Workshop (Raum) | 2×1×2 | Workshop | N0 double, S1 door, E0 door | 3/1/2 |
| `workshop_large` | Workshop (Raum) | 3×1×2 | Workshop | N1 double, W0 door, E1 door | 4/1/3 |
| `storage_small` | Storage (Raum) | 1×1×2 | Storage | N0 door | 4/1/0 |
| `storage_large` | Storage (Raum) | 2×1×3 | Storage | N0 double, S1 door | 8/2/0 |
| `security_room` | SecurityRoom (Raum) | 2×1×2 | Security | N0 door, E1 door | 2/1/0 |
| `supply_lift` | SupplyLift (Raum) | 1×1×2 | SupplyLift | N0 double | 1/0/0 |
| `secret_storage` | SecretStorage (Raum) | 1×1×2 | Secret | N0 secret | 5/0/0 |
| `secret_study` | SecretStudy (Raum) | 2×1×2 | Secret | N0 secret | 4/0/0 |
| `closet_cap` | Closet (Abschluss) | 1×1×1 | DeadEndPurpose | N0 door | 1/1/0 |
| `stairs` | Stairwell (Treppe) | 1×2×3 | VerticalLink | N0 stair, S0 stair E2 | 0/0/0 |

## 1 · THE ARRIVAL (`Arrival`)

- Etagen: 2 (Start auf Etage 1), Zielgröße Medium: 520 Zellen, Sektoren: A-1 …
- Korridorklassen: wide (Breite 14, Decke 13, main), standard (Breite 10, Decke 11, standard), narrow (Breite 7, Decke 10, service)
- Kreaturen-Vorbereitung: aktiv **Wanderer**, passiv **Lurker**, geheim **Watcher**
- Marker-Mindestmengen: MirrorEncounterPoint ≥ 4, DarkNiche ≥ 6, SightlineAnchor ≥ 4

| Modul | Typ | Größe | Tags | Gewicht | max | Rezept |
|---|---|---|---|---|---|---|
| `start_lobby` | EntryLobby | 3×1×3 | Entry | nur Pflicht | – | `entry_lobby` |
| `corridor_arc` | CurvedCorridor | 2×1×2 | – | 0.25 | 10 | `none` |
| `junction_hub` | Junction | 2×1×2 | Landmark | 0.35 | 8 | `junction` |
| `office_2x2` | Office | 2×1×2 | – | 1.0 | – | `office` |
| `office_landscape` | OfficeLandscape | 3×1×3 | Landmark | 0.5 | 6 | `office_landscape` |
| `break_room` | BreakRoom | 2×1×2 | FoodSource | 0.7 | – | `break_room` |
| `dormitory` | Dormitory | 2×1×3 | – | 0.6 | – | `dormitory` |
| `reception_room` | Reception | 2×1×2 | – | 0.45 | – | `reception` |
| `arrival_hall` | PillarHall | 3×1×4 | Landmark, Sightline | 0.35 | 5 | `pillar_hall` |
| `restroom` | Restroom | 1×1×2 | Mirror | 0.4 | – | `restroom` |
| `tech_niche` | TechNiche | 1×1×1 | Technical | 0.5 | – | `tech_niche` |
| `records_room` | RecordsRoom | 2×1×2 | – | 0.45 | – | `records` |
| `conference_room` | ConferenceRoom | 2×1×2 | – | 0.4 | – | `conference` |
| `waiting_area` | WaitingArea | 2×1×1 | – | 0.35 | – | `waiting_area` |

## 2 · THE MAINTENANCE (`Maintenance`)

- Etagen: 3 (Start auf Etage 2), Zielgröße Medium: 560 Zellen, Sektoren: A-2 …
- Korridorklassen: artery (Breite 16, Decke 16, main), standard (Breite 10, Decke 12, standard), narrow (Breite 7, Decke 10, service), duct (Breite 5, Decke 7, duct)
- Kreaturen-Vorbereitung: aktiv **Listener**, passiv **VentDweller**, geheim **–**
- Marker-Mindestmengen: VentEncounterPoint ≥ 10, NoiseSource ≥ 8, DistractionPoint ≥ 8

| Modul | Typ | Größe | Tags | Gewicht | max | Rezept |
|---|---|---|---|---|---|---|
| `start_service_lift` | EntryLift | 2×1×3 | Entry | nur Pflicht | – | `entry_service` |
| `ladder_shaft` | LadderShaft | 1×2×1 | VerticalLinkLadder | nur Pflicht | 6 | `ladder` |
| `corridor_arc` | CurvedCorridor | 2×1×2 | – | 0.25 | 10 | `none` |
| `junction_hub` | Junction | 2×1×2 | Landmark | 0.35 | 8 | `junction` |
| `machine_hall` | MachineHall | 3×2×4 | Technical, Landmark, VerticalLink, NoiseSource | 0.25 | 4 | `machine_hall` |
| `pump_room` | PumpRoom | 2×1×2 | Technical, NoiseSource | 0.6 | – | `pump_room` |
| `generator_room` | GeneratorRoom | 2×1×3 | Technical, NoiseSource | 0.45 | – | `generator_room` |
| `pipe_distribution` | PipeDistribution | 2×1×2 | Technical | 0.5 | – | `pipe_distribution` |
| `material_storage` | MaterialStorage | 2×1×3 | Storage | 0.5 | – | `material_storage` |
| `control_room` | ControlRoom | 2×1×2 | Technical | 0.45 | – | `control_room` |
| `ventilation_room` | VentilationRoom | 2×1×2 | Technical, NoiseSource, Vent | 0.45 | – | `ventilation_room` |
| `maintenance_office` | MaintenanceOffice | 1×1×2 | – | 0.55 | – | `maintenance_office` |
| `breaker_room` | BreakerRoom | 2×1×2 | Technical | 0.5 | – | `breaker_room` |
| `maintenance_break` | BreakRoom | 2×1×2 | FoodSource | 0.35 | – | `break_room` |

## 3 · THE BLACKOUT (`Blackout`)

- Etagen: 2 (Start auf Etage 1), Zielgröße Medium: 520 Zellen, Sektoren: K-3 …
- Korridorklassen: wide (Breite 14, Decke 14, main), standard (Breite 10, Decke 12, standard), narrow (Breite 7, Decke 10, service), duct (Breite 5, Decke 7, duct)
- Kreaturen-Vorbereitung: aktiv **Hollow**, passiv **Lurker**, geheim **Reflection**
- Marker-Mindestmengen: MirrorEncounterPoint ≥ 5, DarkNiche ≥ 8, LightIsland ≥ 10

| Modul | Typ | Größe | Tags | Gewicht | max | Rezept |
|---|---|---|---|---|---|---|
| `start_service_lift` | EntryLift | 2×1×3 | Entry | nur Pflicht | – | `entry_service` |
| `ladder_shaft` | LadderShaft | 1×2×1 | VerticalLinkLadder | nur Pflicht | 6 | `ladder` |
| `junction_hub` | Junction | 2×1×2 | Landmark | 0.35 | 8 | `junction` |
| `machine_hall` | MachineHall | 3×2×4 | Technical, Landmark, VerticalLink, NoiseSource | 0.25 | 4 | `machine_hall` |
| `pump_room` | PumpRoom | 2×1×2 | Technical, NoiseSource | 0.6 | – | `pump_room` |
| `generator_room` | GeneratorRoom | 2×1×3 | Technical, NoiseSource | 0.45 | – | `generator_room` |
| `pipe_distribution` | PipeDistribution | 2×1×2 | Technical | 0.5 | – | `pipe_distribution` |
| `material_storage` | MaterialStorage | 2×1×3 | Storage | 0.5 | – | `material_storage` |
| `control_room` | ControlRoom | 2×1×2 | Technical | 0.45 | – | `control_room` |
| `ventilation_room` | VentilationRoom | 2×1×2 | Technical, NoiseSource, Vent | 0.45 | – | `ventilation_room` |
| `maintenance_office` | MaintenanceOffice | 1×1×2 | – | 0.55 | – | `maintenance_office` |
| `breaker_room` | BreakerRoom | 2×1×2 | Technical | 0.5 | – | `breaker_room` |
| `emergency_chamber` | EmergencyChamber | 2×1×2 | DarkNiche | 0.5 | – | `emergency_chamber` |
| `power_hall` | PowerDistributionHall | 3×1×3 | Technical, Landmark, NoiseSource | 0.3 | 4 | `power_hall` |
| `maintenance_break` | BreakRoom | 2×1×2 | FoodSource | 0.35 | – | `break_room` |

## 4 · THE ILLUSION (`Illusion`)

- Etagen: 2 (Start auf Etage 1), Zielgröße Medium: 500 Zellen, Sektoren: A-4 …
- Korridorklassen: grand (Breite 14, Decke 14, main), standard (Breite 10, Decke 12, standard), servant (Breite 7, Decke 10, service)
- Kreaturen-Vorbereitung: aktiv **Impostor**, passiv **Guest**, geheim **EmptyChair**
- Marker-Mindestmengen: DecorFigureSocket ≥ 12, SeatedFigureSocket ≥ 10, MirrorEncounterPoint ≥ 3

| Modul | Typ | Größe | Tags | Gewicht | max | Rezept |
|---|---|---|---|---|---|---|
| `start_hotel_foyer` | EntryFoyer | 3×1×3 | Entry | nur Pflicht | – | `entry_foyer` |
| `corridor_arc` | CurvedCorridor | 2×1×2 | – | 0.25 | 10 | `none` |
| `junction_hub` | Junction | 2×1×2 | Landmark | 0.35 | 8 | `junction` |
| `restroom` | Restroom | 1×1×2 | Mirror | 0.4 | – | `restroom` |
| `tech_niche` | TechNiche | 1×1×1 | Technical | 0.5 | – | `tech_niche` |
| `records_room` | RecordsRoom | 2×1×2 | – | 0.45 | – | `records` |
| `grand_lounge` | GrandLounge | 3×1×3 | Landmark, Seating, Sightline | 0.4 | 5 | `grand_lounge` |
| `sitting_room` | SittingRoom | 2×1×2 | Seating | 0.8 | – | `sitting_room` |
| `guest_chamber` | GuestChamber | 2×1×2 | Mirror, Seating | 0.8 | – | `guest_chamber` |
| `dining_room` | DiningRoom | 2×1×3 | Seating, FoodSource | 0.5 | – | `dining_room` |
| `library` | Library | 2×1×2 | Seating | 0.5 | – | `library` |
| `gallery_hall` | Gallery | 2×1×4 | Landmark, Sightline, Figures | 0.4 | 5 | `gallery` |
| `hotel_reception` | HotelReception | 3×1×2 | Seating | 0.35 | 4 | `hotel_reception` |
| `staff_office` | StaffOffice | 1×1×2 | – | 0.5 | – | `staff_office` |
| `hidden_side_room` | SideRoom | 1×1×1 | DarkNiche | 0.45 | – | `side_room` |
| `ballroom` | Ballroom | 3×2×3 | Landmark, VerticalLink, Seating, Figures | 0.2 | 3 | `ballroom` |

## 5 · THE DEPTHS (`Depths`)

- Etagen: 3 (Start auf Etage 3), Zielgröße Medium: 560 Zellen, Sektoren: D-5 …
- Korridorklassen: grate (Breite 10, Decke 9, main), tunnel (Breite 8, Decke 8.5, standard), narrow (Breite 6, Decke 8, service), duct (Breite 5, Decke 7, duct)
- Kreaturen-Vorbereitung: aktiv **Crawler**, passiv **Buried**, geheim **–**
- Marker-Mindestmengen: CeilingMovementPath ≥ 12, WallNiche ≥ 14, HideSpot ≥ 30

| Modul | Typ | Größe | Tags | Gewicht | max | Rezept |
|---|---|---|---|---|---|---|
| `start_shaft_landing` | EntryShaft | 2×1×2 | Entry | nur Pflicht | – | `entry_shaft` |
| `ladder_shaft` | LadderShaft | 1×2×1 | VerticalLinkLadder | nur Pflicht | 6 | `ladder` |
| `service_junction` | ServiceJunction | 2×1×2 | Landmark | 0.5 | 10 | `service_junction` |
| `pump_room` | PumpRoom | 2×1×2 | Technical, NoiseSource | 0.6 | – | `pump_room` |
| `generator_room` | GeneratorRoom | 2×1×3 | Technical, NoiseSource | 0.45 | – | `generator_room` |
| `ventilation_room` | VentilationRoom | 2×1×2 | Technical, NoiseSource, Vent | 0.45 | – | `ventilation_room` |
| `maintenance_office` | MaintenanceOffice | 1×1×2 | – | 0.55 | – | `maintenance_office` |
| `maintenance_break` | BreakRoom | 2×1×2 | FoodSource | 0.35 | – | `break_room` |
| `pipe_hall` | PipeHall | 2×1×4 | Technical, Sightline, NoiseSource | 0.45 | 6 | `pipe_hall` |
| `grate_room` | GrateChamber | 2×1×2 | CeilingPath | 0.6 | – | `grate_room` |
| `storage_pocket` | StoragePocket | 1×1×1 | Storage | 0.8 | – | `storage_pocket` |
| `boiler_room` | BoilerRoom | 2×1×2 | Technical, NoiseSource | 0.45 | – | `boiler_room` |
| `emergency_access` | EmergencyAccess | 2×2×2 | VerticalLink | 0.25 | 4 | `emergency_access` |
| `damaged_chamber` | DamagedChamber | 1×1×2 | WallNiche, DarkNiche | 0.6 | – | `damaged_chamber` |
| `bunker_office` | BunkerOffice | 1×1×2 | – | 0.5 | – | `bunker_office` |
| `cistern_hall` | CisternHall | 3×2×3 | Landmark, VerticalLink, CeilingPath | 0.2 | 3 | `cistern_hall` |

## 6 · THE RETURN (`Return`)

- Etagen: 2 (Start auf Etage 1), Zielgröße Medium: 520 Zellen, Sektoren: A-1 …
- Korridorklassen: wide (Breite 14, Decke 13, main), standard (Breite 10, Decke 11, standard), narrow (Breite 7, Decke 10, service)
- Kreaturen-Vorbereitung: aktiv **Echo**, passiv **Forgotten**, geheim **Remnants**
- Marker-Mindestmengen: MirrorEncounterPoint ≥ 5, DarkNiche ≥ 10, SightlineAnchor ≥ 5, ApparitionPoint ≥ 8

| Modul | Typ | Größe | Tags | Gewicht | max | Rezept |
|---|---|---|---|---|---|---|
| `start_lobby` | EntryLobby | 3×1×3 | Entry | nur Pflicht | – | `entry_lobby` |
| `corridor_arc` | CurvedCorridor | 2×1×2 | – | 0.25 | 10 | `none` |
| `junction_hub` | Junction | 2×1×2 | Landmark | 0.35 | 8 | `junction` |
| `office_2x2` | Office | 2×1×2 | – | 1.0 | – | `office` |
| `office_landscape` | OfficeLandscape | 3×1×3 | Landmark | 0.5 | 6 | `office_landscape` |
| `break_room` | BreakRoom | 2×1×2 | FoodSource | 0.7 | – | `break_room` |
| `dormitory` | Dormitory | 2×1×3 | – | 0.6 | – | `dormitory` |
| `reception_room` | Reception | 2×1×2 | – | 0.45 | – | `reception` |
| `arrival_hall` | PillarHall | 3×1×4 | Landmark, Sightline | 0.35 | 5 | `pillar_hall` |
| `restroom` | Restroom | 1×1×2 | Mirror | 0.4 | – | `restroom` |
| `tech_niche` | TechNiche | 1×1×1 | Technical | 0.5 | – | `tech_niche` |
| `records_room` | RecordsRoom | 2×1×2 | – | 0.45 | – | `records` |
| `conference_room` | ConferenceRoom | 2×1×2 | – | 0.4 | – | `conference` |
| `waiting_area` | WaitingArea | 2×1×1 | – | 0.35 | – | `waiting_area` |
| `collapsed_office` | CollapsedOffice | 2×1×2 | DarkNiche | 0.6 | – | `collapsed_office` |
| `looping_hall` | LoopingHall | 3×1×3 | Landmark, Sightline | 0.3 | 4 | `looping_hall` |

