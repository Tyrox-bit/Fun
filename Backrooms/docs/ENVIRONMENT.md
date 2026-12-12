# Environment analysis

Snapshot of the environment the project was started in (2026-12-11), and what that means for which
results can be trusted.

## What the build environment has

| Item | Present | Notes |
|---|---|---|
| OS | Ubuntu 24.04 container, 4 cores, 15 GB RAM | No GPU, no display |
| C++ | GCC 13.3, Clang 18.1, CMake 3.28 | BackroomsCore builds and is tested with all of them |
| Python | 3.13 + numpy, Pillow, fonttools | Texture generation, font conversion |
| Blender | `bpy` 5.3.1 as a Python module (Cycles CPU) | Kit export and look-dev renders |
| Browser | Chromium + Playwright | Renders the UI mockups |
| Network | Package registries, GitHub, Poly Haven API | Wikis (wikidot, fandom), Reddit, YouTube and archive.org are **blocked** |

## What it does not have

| Missing | Consequence |
|---|---|
| Unreal Engine 5 | The `Backrooms` UE module (gameplay, networking, UI) has **never been compiled**. Every claim about it is a code review claim, not a build result. |
| Windows / MSVC | MSVC-specific warnings and errors are not caught. `BackroomsCore` is written to the subset GCC, Clang and MSVC agree on and is built with `-Werror` locally. |
| GPU | No Lumen, Nanite or frame-time measurements. All performance numbers in the docs are targets, labelled as such. |
| Wiki access | Lore records can only cite search-engine summaries, so none is `primary` yet (see `docs/lore/`). |

## How results are labelled

- **Verified here:** BackroomsCore unit tests (30 cases), determinism across 4 compiler configurations
  (identical Level 0 export hash), lore validation, kit FBX re-import bounds, Blender renders,
  mockup screenshots, mocked dry run of the Unreal setup script.
- **Written, not verified:** all UE C++ under `Source/Backrooms`, `Tools/Unreal/setup_level0_assets.py`
  in a real editor, the config files' effect in UE.
- **Targets, not measurements:** performance (RTX 4060 / Ryzen 5 3600 / 16 GB).

## First steps on a machine with Unreal Engine 5.7

**Easy way:** install Unreal Engine 5.7 or newer with the Epic Games Launcher (the setup takes the newest
installed 5.x ≥ 5.7 and rewrites `EngineAssociation` in `Backrooms.uproject` to match), then double-click `Setup.bat` in the
`Backrooms` folder. It finds or installs (with `winget`, after asking) Visual Studio 2022 with C++, Python 3
with numpy/pillow and Blender. Then it generates the art, compiles `BackroomsEditor` and runs the asset script
in an editor that closes itself. Afterwards `Spielen.bat` starts the game without the editor UI. Logs go to
`Saved/Logs/` (`Setup.log`, `Build.log`, `Blender.log`). The manual steps below do the same.

1. Generate the art sources (both are reproducible, nothing binary is committed):

   ```bash
   python3 Tools/Textures/fetch_polyhaven.py
   ```

   ```bash
   python3 Tools/Textures/generate_level0_textures.py
   ```

   ```bash
   blender --background --python Tools/Blender/export_level0_kit.py
   ```

2. Right-click `Backrooms.uproject` → *Generate Visual Studio project files*, build `BackroomsEditor`
   (Development Editor, Win64). Fix whatever the first real compile reports. Expect some: see `RISKS.md`.
3. In the editor: *Tools → Execute Python Script…* → `Tools/Unreal/setup_level0_assets.py`.
4. Play in editor: an expedition starts directly. The front end (main menu over the live world) is what
   packaged builds boot into; in PIE open it with the console command `open L_Level0_Test?Menu=1`.
5. Work through `ACCEPTANCE_PHASE1.md` and record the measured results there.
