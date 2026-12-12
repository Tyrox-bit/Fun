# Changelog

Versioning: see `docs/ROADMAP.md`. Each entry separates what was **verified** from what was only **written**.

## 0.1.5 — First real Unreal compile (2026-12-12)

The first build on real hardware: Unreal Engine 5.9 on Windows 11 with Visual Studio 18 (MSVC 14.44).
BackroomsCore compiled and linked. Of the 24 game files, 23 compiled; one failed.

### Fixed
- `BRSettingsModel.cpp`: the tab builder `Audio()` collided with Unreal's `namespace Audio` (C2872/C2882). The tab
  builders are now `GraphicsRows()` … `AccessibilityRows()`, and `Settings()` is now `GameSettings()` to be safe.
- Editor start on 5.9 failed with "Ray tracing requires skin cache to be enabled". `r.RayTracing` is now off (hardware
  Lumen was already off by default, and the first shader compile gets much shorter), and
  `r.SkinCache.CompileShaders=True` is set for later. The error came back with the corrected ini, so Setup and
  Spielen.bat now also force both on the command line (`-ini:Engine:[/Script/Engine.RendererSettings]:…`), and
  Setup prints every RayTracing/SkinCache line it finds in `Config/` and `Saved/Config/` to show which layer
  turns it on.
- Deprecated in 5.9: `EKeys::Virtual_Accept` / `Virtual_Back` were removed from the UI key map (the explicit
  gamepad face buttons were already mapped). The `FSlateFontInfo(FString path, …)` constructor was replaced with an
  explicit `FStandaloneCompositeFont`.

### Verified
- On the user's machine: the Windows setup ran steps 1–5 (engine, VS, Python, Blender, art generation), and UBT
  compiled all of BackroomsCore plus 23 of 24 game files.
- On the user's machine, after the rename fix: `BackroomsEditor` compiled and linked completely, and the editor
  started, then hit the ray tracing fatal error above.
- **Not verified yet:** the editor start with the new config, the asset script in the
  real editor and playing are still ahead.

## 0.1.4 — One-click Windows setup (2026-12-12)

### Added
- `Setup.bat` / `Tools/Windows/Setup.ps1`: finds the newest installed Unreal Engine 5.x ≥ 5.7 (registry,
  launcher manifest, default path, or `BACKROOMS_UE_ROOT`) and sets the project's `EngineAssociation` to it,
  checks Visual Studio 2022 with C++ (vswhere) and offers to install or extend it with winget or the VS
  Installer. It also checks Python 3 (skipping the Microsoft Store placeholder) and Blender, offering winget
  installs for both. Then it generates the art, builds `BackroomsEditor` with `Build.bat` and runs the asset
  script in an editor that quits itself. Logs go to `Saved/Logs`; on a failed compile the first errors are
  printed.
- `Spielen.bat` / `Tools/Windows/Play.ps1`: starts the game with `-game`, which boots into the main menu.

### Fixed
- Setup: checks for the .NET Framework SDK (≥ 4.6, the registry key UnrealBuildTool reads) and offers the 4.8.1
  Developer Pack via winget. The first real Windows build stopped with `RulesError` (SwarmInterface: "Could not
  find NetFxSDK install dir"). A failed build now also prints UBT rule errors, not only compiler errors.
- Setup: entering the engine folder overwrote the project folder (`$root` and `$Root` are the same variable in
  PowerShell), so step 5 looked for the texture tools inside Unreal. Found on the first real Windows run. The
  variable is renamed, a guard checks the project folder after step 1, and an AST scan of all three scripts finds no
  other collisions with the shared variables.
- `blender --background --python Tools/Blender/export_level0_kit.py` (the documented command) aborted, because
  argparse saw Blender's own options. It now ignores unknown options.
- `setup_level0_assets.py` reports a failure with a traceback and still closes the editor in unattended runs.

### Verified
- All three PowerShell scripts parse without errors in PowerShell 7.7. On Linux, Setup.ps1 stops cleanly at step 1
  ("Unreal Engine 5.7 not found") and writes `Setup.log`. The Blender export works with Blender's options in
  argv. The asset script passes the mock dry run with and without the quit flag.
- If no engine is found, Setup lists what it did find and why it is unusable, then asks for the folder. It
  accepts the UE folder, `Engine`, `Binaries\Win64` or `UnrealEditor.exe`, reads the version from
  `Build.version` and remembers it in `Saved/EnginePath.txt` for `Spielen.bat`. It also scans every drive for
  `Epic Games\UE_*`. Tested with a fake engine at a custom path (pasted with quotes, pointing at the exe).
- Engine choice tested with fake install folders 5.6/5.7/5.9: 5.9 was picked, 5.6 rejected, and the `.uproject`
  was rewritten to 5.9.
- **Not verified:** the scripts have not run on Windows yet, and nothing in Unreal has been compiled yet.

## 0.1.3 — Ceiling panels from the core, dust lines (2026-12-12)

### Added
- **Ceiling panels in the core**: `FLevel0Chunk::Panels` (2 × 2 per cell) decides tile, stained, missing,
  displaced and troffer for every opening in the grid. Unreal, `brcli level0-export` and the look-dev renderer now
  build the *same* ceiling. Before, the renderer used its own hash, so missing tiles sat in different places.
- **Displaced panels**: about 3 % of plain cells have one panel pushed up off the grid. It rests on one edge, the
  opposite edge is 12–71 mm higher, and a dark gap to the plenum shows. Only with ceiling set dressing on.
- **Dust line along wall bases** (carpet): Unreal probes the global distance field 30 cm above the floor (static
  switch `EdgeGrime`, on for `MI_L0_Carpet`). The renderer uses a precomputed wall-distance mask. Both fade from 8 cm
  to 22 cm and are broken up by noise.
- Renderer: `--at X Y` for exact camera placement, `--edge-grime` strength.

### Verified
- 31/31 core tests on GCC, Clang, Clang fast-math and GCC ASan/UBSan, including a new test (panels match their
  cell type, displaced rate 3.1 % over 7 × 7 chunks, poses in range).
- `level0-export` is byte-identical across the four local builds. The export hash changed, because the file now
  carries `panels` and `displaced`. Walls are unchanged and `GenerationVersion` stays 1.
- Look-dev renders `docs/images/level0_lookdev_v0.1.3.jpg` and `…_v0.1.3_hall.jpg` (seed 4242, 96 samples).
- CI green on the core change (incl. MSVC). The Unreal material script passes the mock dry run. Neither the
  material nor the chunk code has been compiled in Unreal.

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
