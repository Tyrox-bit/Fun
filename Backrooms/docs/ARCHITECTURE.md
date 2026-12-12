# Architecture

## Folder structure

```
Backrooms/
├── Backrooms.uproject            UE 5.7 project (C++ only, no Blueprints required)
├── CMakeLists.txt                standalone build of BackroomsCore + tests + brcli (UBT ignores it)
├── Config/                       DefaultEngine/Game/Input/Scalability ini
├── Content/
│   ├── Lore/*.json               canon-separated lore database (loose files, staged as non-UFS)
│   └── UI/Fonts/                 IBM Plex TTF (OFL), loaded by path from Slate
├── Source/
│   ├── BackroomsCore/            engine-independent C++20: hashing, RNG, WFC, lore DB, level graph,
│   │                             Level 0 generator, chunk streaming. No UObject, no exceptions, no RTTI.
│   └── Backrooms/                UE gameplay module
│       ├── Core/                 GameMode, GameState (replicated seed + canon), PlayerController
│       ├── Player/               first-person character, predicted sprint movement component
│       ├── World/                Level 0 world manager, chunk actor, kit data asset
│       ├── Lore/                 lore subsystem (wraps BackroomsCore lore DB), ruleset data asset
│       └── UI/                   Slate front end, HUD, settings model, user prefs, menu camera
├── Tests/CoreTests/              unit tests for BackroomsCore (own tiny framework, no dependencies)
├── Tools/
│   ├── CoreCLI/brcli.cpp         lore-validate, lore-graph, level0-map, level0-export
│   ├── Textures/                 Poly Haven fetch (CC0, MD5-checked) + procedural PBR texture generator
│   ├── Blender/                  kit FBX export, look-dev preview renderer, camera post pass
│   └── Unreal/                   editor Python: imports kit + textures, builds materials and the kit asset
├── Art/                          generated / downloaded raw art (git-ignored, reproducible by Tools/)
└── docs/                         this documentation, design mockups, images, lore notes
```

## The one rule: generate everywhere, replicate only the seed

Level 0 is effectively endless, so nothing about its geometry is ever sent over the network.

1. The server (listen host) picks a 64-bit seed and a canon ruleset. `ABRGameState` replicates
   `WorldSeed`, `RulesetId`, `CanonId`, `MinTier`, `CurrentLevelId` and the front-end flag.
2. Every machine (server and each client) spawns its own non-replicated `ABRLevel0WorldManager`.
   It streams chunks around **all** pawns it knows about (so the server keeps collision under remote
   players) and creates rect lights only near its **local** viewers.
3. `br::FLevel0Generator` is a pure function of `(seed, chunk coordinate)`. Integer and fixed-point
   arithmetic only (no floats in decisions), so GCC, Clang and MSVC produce identical layouts. This is
   tested: four compiler configurations (including `-ffast-math`) export a byte-identical layout.
4. Flicker is a function of `(fixture seed, server world time)`, so all players see the same tube drop out.

Player movement uses the standard `UCharacterMovementComponent` prediction; sprint is a predicted
compressed flag (`FSavedMove`), so it does not rubber-band.

## Canon rulesets

Lore lives in `Content/Lore/*.json`, one file per canon. Every record has a `canon` and a verification
tier (`primary`, `secondary`, `unverified`). `FLevelGraph::Build(canon, minTier)` only ever links records of
one canon at or above the chosen tier: canons are never merged automatically. The expedition setup screen
exposes exactly this choice (canon + evidence filter), and `FindEntryLevel` refuses to start an
expedition when no implemented place meets the filter. See `docs/lore/CANON_RULES.md`.

## Interface

- Slate widgets defined in code (`SBR*`), styled by `FBRUIStyle`. No UMG assets, so the UI is diffable
  and reviewable as text. Design reference: `docs/design/mockups/ui_mockups.html` and `docs/DESIGN.md`.
- `ABRHUD` owns screen flow: front end (menu camera, main menu, expedition setup, join), in-game HUD,
  pause menu. Front end = the same game mode with the `?Menu=1` URL option: the menu background is the
  real generated world, not a video.
- Settings: `BRSettings::Build(tab)` returns data rows (`FBRFormRow`) with getters/setters into
  `UGameUserSettings` (engine scalability) or `FBRUserPrefs` (our own: FOV, sensitivity, exposure bias,
  grain, flicker reduction, lamp shadows, HUD scale, volume). Every change applies and saves immediately.
  Consumers subscribe to `FBRUserPrefs::OnChanged()`.

## Rendering budget decisions

- Lumen GI and reflections, virtual shadow maps, TSR. No baked lighting (the world is procedural).
- Ceiling fixtures: one rect light per troffer only within `LightRadius` chunks of a local viewer; beyond
  that the emissive diffusers plus Lumen carry the look. Only the N nearest fixtures (setting: 0/4/8) cast
  shadows, re-ranked at 5 Hz. `UBRLevel0Kit::bTroffersCastShadows` switches every fixture to shadowed for
  MegaLights builds.
- Kit pieces are instanced (`UInstancedStaticMeshComponent` per piece type per chunk). Floors, plenum and
  grid bars are stretched boxes, which is why their materials are world-aligned.
- Ceiling panels (tile, stained, missing, displaced, troffer) are decided in the core
  (`FLevel0Chunk::Panels`), not in the engine layer, so every renderer builds the same ceiling.
- The carpet dust line reads the global distance field (`DistanceToNearestSurface`). It costs one lookup per
  carpet pixel and is behind the `EdgeGrime` static switch. Without mesh distance fields it fades to nothing.
