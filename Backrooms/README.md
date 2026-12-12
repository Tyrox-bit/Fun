# BACKROOMS (working title)

A cooperative, photorealistic Backrooms horror game for PC: Unreal Engine 5.7, C++, up to four players,
an endless deterministic Level 0, and lore that keeps its canons apart.

![Level 0 look-dev, v0.1.0](docs/images/level0_lookdev_v0.1.0.jpg)
<sub>Look-dev render (Blender Cycles) of real generator output. Not an in-engine screenshot.</sub>

| | |
|---|---|
| ![corridor](docs/images/level0_lookdev_v0.1.3.jpg) | ![menu](docs/design/ui_menu.jpg) |
| ![pillar hall with a displaced panel](docs/images/level0_lookdev_v0.1.3_hall.jpg) | |

## Status: v0.1.4 (pre-alpha)

- **Works and is tested:** the engine-independent core (generator, WFC, lore database, streaming),
  byte-identical across four compiler configurations.
- **Written, not yet compiled:** the Unreal module (gameplay, networking, interface). The build
  environment had no Unreal Engine; see [docs/ENVIRONMENT.md](docs/ENVIRONMENT.md).
- **Not started:** hazmat character, audio, entities, levels beyond Level 0.

Full details: [CHANGELOG.md](CHANGELOG.md) · [Phase 1 acceptance](docs/ACCEPTANCE_PHASE1.md) ·
[Roadmap](docs/ROADMAP.md)

## Build the core and run the tests (any OS, no Unreal needed)

```bash
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
```

```bash
cmake --build build -j
```

```bash
./build/BackroomsCoreTests
```

```bash
./build/brcli lore-validate Content/Lore
```

Render a top-down map of the generator output:

```bash
./build/brcli level0-map 1337 -4 -4 8 8 map.ppm 6 --grid
```

## Run the game (Windows, Unreal Engine 5.7 or newer)

1. Install **Unreal Engine 5.7 or newer** (Epic Games Launcher → Unreal Engine → Library). `Setup.bat` picks the
   newest installed version and points the project at it.
2. Double-click **`Setup.bat`**. It installs what is missing (after asking), generates the art, compiles and
   sets up the assets. If the compile fails, send `Saved/Logs/Build.log`.
3. Double-click **`Spielen.bat`**.

Manual steps: [docs/ENVIRONMENT.md](docs/ENVIRONMENT.md#first-steps-on-a-machine-with-unreal-engine-57).

## Documentation

| Topic | File |
|---|---|
| Environment analysis | [docs/ENVIRONMENT.md](docs/ENVIRONMENT.md) |
| Architecture and folder structure | [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) |
| Risks and contradictions | [docs/RISKS.md](docs/RISKS.md) |
| Assets, licences, kit and character pipelines | [docs/ASSETS.md](docs/ASSETS.md) |
| Interface design guide | [docs/DESIGN.md](docs/DESIGN.md) |
| Canon rules and lore research | [docs/lore/CANON_RULES.md](docs/lore/CANON_RULES.md), [docs/lore/RESEARCH_BACKLOG.md](docs/lore/RESEARCH_BACKLOG.md) |

## Credits and licences

IBM Plex fonts (SIL OFL 1.1). Carpet structure from Poly Haven "Dirty Carpet" by Rohit Seervi (CC0).
The Backrooms concept originates from an anonymous 2019 4chan /x/ post; this project reproduces no wiki
text, images or footage. Not affiliated with Kane Parsons or the Backrooms wikis.
