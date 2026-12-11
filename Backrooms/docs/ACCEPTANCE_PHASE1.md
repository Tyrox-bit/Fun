# Phase 1 acceptance criteria

Phase 1 = "one walkable, convincing Level 0 for up to four players". Every criterion is measurable. Status is
what has actually been demonstrated, not what the code is meant to do.

Legend: ✅ verified · 🟡 implemented, not yet verified (needs UE / hardware) · ⬜ not started

## World generation

| # | Criterion | How to measure | Status |
|---|---|---|---|
| W1 | Same seed → identical layout on every machine and compiler | `brcli level0-export` hash equal on GCC, Clang, GCC ASan/UBSan, Clang `-ffast-math` (CI), and MSVC | ✅ GCC, Clang, Clang fast-math, MSVC (CI), GCC ASan/UBSan (local) |
| W2 | Every cell reachable from every other (no sealed rooms), across chunk borders | Core test: flood fill over a 7 × 7 chunk window incl. negative coordinates, 3 seeds | ✅ |
| W3 | No visible seams at chunk borders | Rooms are a function of global cell coordinates; visual check of `brcli level0-map` over 8 × 8 chunks | ✅ (map) |
| W4 | Ceiling fixtures never adjacent (also across seams); ≥ 95 % of cells have a fixture within one cell | Core test over a 5 × 5 chunk window | ✅ |
| W5 | Chunk generation ≤ 2 ms on a Ryzen 5 3600 | `time brcli level0-export <seed> -10 -10 20 20 out.json` (400 chunks), Release | ✅ container CPU: 0.31 s incl. JSON export (< 0.8 ms per chunk) · 🟡 Ryzen 5 3600 |
| W6 | No hitch > 8 ms when a chunk is built in UE | Unreal Insights while sprinting in a straight line for 60 s | 🟡 |

## Visuals (target hardware: RTX 4060, Ryzen 5 3600, 16 GB, 1440p, "High", TSR Quality)

| # | Criterion | How to measure | Status |
|---|---|---|---|
| V1 | ≥ 60 fps average, ≥ 45 fps 1 % low in a 2-minute walk | `stat unit` + CSV profiler | 🟡 |
| V2 | VRAM ≤ 6.5 GB | `stat RHI` / Task Manager | 🟡 |
| V3 | Kit reads at real scale: 2 × 2 ft tiles, 2 × 4 ft troffers, 2.74 m ceiling | Side-by-side with the look-dev render (`docs/images/level0_lookdev_v0.1.0.jpg`) | ✅ Blender · 🟡 UE |
| V4 | No z-fighting, no light leaks at wall/ceiling junctions | Walk 10 junction types with `r.ScreenPercentage 100` | 🟡 |
| V5 | Flickering tubes are synchronised for all players and their diffusers dim with them | Two clients side by side, record both | 🟡 |
| V6 | Blind test: 5 of 8 people rate a screenshot "photo-like" or better on a 4-step scale | Survey | ⬜ |

## Network and players

| # | Criterion | How to measure | Status |
|---|---|---|---|
| N1 | 4 players on a listen server, 30 minutes, no desync of geometry | 4 clients, compare `BRInfo` chunk fingerprints | 🟡 |
| N2 | Sprinting under 150 ms latency + 2 % loss without visible correction | `NetEmulation.PktLag 150`, `PktLoss 2` | 🟡 |
| N3 | Join by IP works from the menu; wrong address shows an error, not a hang | Manual | 🟡 |
| N4 | Server bandwidth per client ≤ 8 KB/s while all four walk | `stat net` | 🟡 |

## Interface and settings

| # | Criterion | How to measure | Status |
|---|---|---|---|
| U1 | Every screen fully usable with keyboard only, mouse only, and gamepad only | Manual pass per input | 🟡 |
| U2 | Every setting applies immediately and survives a restart | Change each, restart, compare | 🟡 |
| U3 | Text readable at 1080p on bright walls (contrast ≥ 4.5 : 1 for body text) | Screenshot sampling | ✅ mockups · 🟡 UE |
| U4 | Reduce flicker stops all strobing | Enable, stand under a flickering fixture 30 s | 🟡 |
| U5 | UI matches `docs/design/ui_*.jpg` (layout within 8 px at 1920 × 1080) | Overlay screenshots | 🟡 |

## Lore

| # | Criterion | How to measure | Status |
|---|---|---|---|
| L1 | `brcli lore-validate` reports 0 errors | CI | ✅ |
| L2 | Every record has a canon and a tier (the loader rejects it otherwise); secondary and primary records list sources | Loader + validator | ✅ |
| L3 | Canons are never mixed in one expedition | Core test "Canon and verification filters never mix canons silently" | ✅ |
| L4 | At least the Level 0 records of each canon are `primary` | Research backlog R1, R4–R6 | ⬜ |
