# Changelog

Versioning: see `docs/ROADMAP.md`. Each entry separates what was **verified** from what was only **written**.

## 0.1.2 — Look-dev and controls polish (2026-12-11)

### Added
- Level 0 materials: water seepage below the ceiling on the wallpaper and sparse damp patches in the carpet
  (Blender look-dev and the Unreal surface material, both driven by `SeepAmount` / `DampAmount`).

### Changed
- Look-dev renderer turns the camera ±14° towards the side with fewer nearby walls, so shots no longer
  start against a wall. The in-game menu camera already scores view depth.

### Fixed
- Pause menu: the key that opens it (P, gamepad Menu) now also closes it. Slate had focus while the menu was
  open, so the player controller never saw the second press. Escape already worked.

### Verified
- New look-dev render (`docs/images/level0_lookdev_v0.1.2.jpg`, seed 4242, 96 samples). Unreal module still
  not compiled here.

## 0.1.1 — First review round (2026-12-11)

### Fixed
- MSVC: the core library compiled cleanly on the first CI run; the test target failed on C4127
  (`CHECK()` on constexpr hashes folds to a constant). Suppressed for tests only.
- UE5: `FMath::FloorToInt(double)` returns `int64`; the pause menu timer used it inside `FMath::Max(0, …)`,
  which does not compile. The T-bar count narrowed `int64` → `int32` implicitly. Both now use the explicit
  32-bit variants. A sweep of every `FMath::Min/Max/Clamp/Lerp` call found no other mixed-type call.

### Verified
- CI on GitHub Actions: GCC, Clang, Clang fast-math and MSVC build and pass all tests, and MSVC generates
  a byte-identical Level 0 (same SHA-256 for two seeds and 180 chunks as every other compiler, and as the
  local builds). Windows clients and Linux-built tools see the same world.

## 0.1.0 — Foundation, Level 0, interface (2026-12-11)

### Added
- **BackroomsCore** (engine-independent C++20): SplitMix64/FNV hashing, PCG32, weighted sampling,
  Wave Function Collapse with fixed-point entropy and backtracking, JSON lore database with canons and
  verification tiers, level graph with per-canon filtering, Level 0 generator (rectangle rooms, doorways,
  open-plan areas, pillars, corner posts, Kruskal connectivity repair, WFC ceiling), chunk streaming.
- **brcli**: `lore-validate`, `lore-graph`, `level0-map`, `level0-export`.
- **UE 5.7 project**: listen-server co-op for 4 (seed + canon replicated, geometry generated locally),
  first-person character with predicted sprint and smooth crouch, runtime Enhanced Input defaults,
  instanced Level 0 chunks with collision, rect lights near local viewers, server-time-synced flicker,
  physically based exposure.
- **Interface** (code-defined Slate): main menu over a live menu camera, expedition setup (mode, canon
  cards, evidence filter, seed), join by address, pause menu with blurred backdrop, minimal HUD (location
  card with canon and tier, centre dot, notices), settings in five tabs that apply and save immediately.
- **Settings in gameplay**: FOV, look sensitivity, invert Y, exposure bias, film grain, motion blur,
  reduce flicker, lamp shadow budget (nearest 0/4/8 fixtures), interface scale, master volume.
- **Art pipeline**: procedural PBR textures + CC0 carpet, Blender kit FBX export, Unreal Python asset
  setup (materials, kit data asset, test map), Cycles look-dev renderer with camera post pass.
- **Lore**: four canons (original 2019, wikidot, Fandom historical, Kane Pixels), 8 place records,
  2 entity records, all with sources and tiers.
- **Docs**: environment analysis, architecture, risks, assets, Phase 1 acceptance criteria, design
  guide, roadmap, canon rules, research backlog.

### Fixed during internal review rounds
- Spawn facing used the wrong player index; clients could not resolve location records (no ruleset on
  clients): now resolved from the replicated canon id.
- The world manager never received a kit asset and always used engine cubes: it now loads
  `/Game/Level0/DA_Level0Kit`.
- Flickering tubes turned their light off while the diffuser kept glowing: the diffuser now dims in sync.
- Menu camera could start a shot facing a wall at arm's length: it now picks the deepest view.
- Mockups claimed an unmeasured "60 fps", showed features that do not exist (difficulty, invite codes,
  archive): removed or replaced by what is implemented.
- Non-ASCII characters in C++ string literals replaced by `\u` escapes (MSVC without `/utf-8`).

### Verified
- BackroomsCore: 30/30 test cases on GCC 13 (Release), Clang 18, GCC Debug + ASan/UBSan, Clang
  `-ffast-math`; byte-identical Level 0 export across all four.
- Lore validation: 0 errors, 4 warnings (each canon's Level 0 is implemented but not yet verified against a primary source).
- Kit FBX re-import: bounds match the native sizes used by the chunk builder.
- Unreal setup script: completes a dry run against a mocked `unreal` module.
- Chunk generation: 400 chunks + JSON export in 0.31 s on the build container.

### Not verified
- The UE module has not been compiled (no Unreal Engine in the build environment).
- No frame-time, VRAM or network measurements.
- No lore record is `primary` (source wikis unreachable from the build environment).
- No hazmat character yet (see `docs/ASSETS.md` for the pipeline).
