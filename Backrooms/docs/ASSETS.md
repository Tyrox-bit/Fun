# Assets: sources, licences, pipelines

Nothing binary that can be regenerated is committed. `Art/` is git-ignored; the tools rebuild it exactly.

## Inventory

| Asset | Origin | Licence | Rebuild |
|---|---|---|---|
| Wallpaper, ceiling tile, macro variation textures | Original, procedural (`Tools/Textures/generate_level0_textures.py`) | Project | `python3 Tools/Textures/generate_level0_textures.py` |
| Carpet structure maps | Poly Haven "Dirty Carpet" by Rohit Seervi, recoloured | CC0 ([licence](https://polyhaven.com/license)) | `fetch_polyhaven.py` (MD5-verified) then the generator |
| Level 0 kit meshes | Original, scripted (`Tools/Blender/export_level0_kit.py`) | Project | Blender (tested with `bpy` 5.3.1) |
| UI fonts: IBM Plex Sans, Sans Condensed, Mono | [IBM Plex](https://github.com/IBM/plex) 6.4.1 via npm `@ibm/plex`, converted woff2 → TTF | SIL OFL 1.1 (`Content/UI/Fonts/OFL-IBM-Plex.txt`) | committed (small, licence allows redistribution) |
| Look-dev renders, UI mockup screenshots | Rendered by the tools in this repo | Project | `docs/images`, `docs/design` |

Every new third-party asset gets a row here (source URL, author, licence, date) before it is used.

## Level 0 kit pipeline

```
generate_level0_textures.py ─┐
fetch_polyhaven.py ──────────┤──> Art/Generated/Textures ─┐
export_level0_kit.py ─────────────> Art/Generated/Kit ─────┤──> setup_level0_assets.py (in UE) ──> /Game/Level0
render_level0_preview.py (look-dev, Cycles) <──────────────┘
```

Kit conventions (shared with `ABRLevel0ChunkActor::FitBox`): min-corner pivot, X length / Y width / Z height,
native sizes in `Art/Generated/Kit/kit_manifest.json`, material slots named `Wall`, `Carpet`, `Tile`, `Metal`,
`Plenum`, `Frame`, `Lens`.

Real-world dimensions the kit is built to: 2 × 2 ft mineral-fibre lay-in ceiling tiles, 2 × 4 ft troffers,
4 ft cell grid, 2.74 m (9 ft) ceiling, 12 cm walls, 42 cm pillars.

## Look-dev renders

`render_level0_preview.py` builds a scene from the **real generator output** (`brcli level0-export`) and renders
it with Cycles; `post_camera.py` adds bloom, chromatic aberration, vignette and grain. This is a reference for
mood, scale and materials, not the game renderer.

| Before (v0.0) | v0.1.0 |
|---|---|
| ![before](images/level0_lookdev_before.jpg) | ![v0.1.0](images/level0_lookdev_v0.1.0.jpg) |

![corridor, seed 4242](images/level0_lookdev_corridor.jpg)
<sub>Seed 4242, camera chosen automatically by the renderer (medium-depth view, turned towards the open side).</sub>

![v0.1.2, seed 4242](images/level0_lookdev_v0.1.2.jpg)
<sub>v0.1.2: same layout with water seepage below the ceiling and damp patches in the carpet.</sub>

| v0.1.3 corridor | v0.1.3 pillar hall |
|---|---|
| ![v0.1.3](images/level0_lookdev_v0.1.3.jpg) | ![hall](images/level0_lookdev_v0.1.3_hall.jpg) |

<sub>v0.1.3: the ceiling panels come from the core (same missing, stained and displaced panels as in Unreal), and a
dust line runs along the wall bases. Hall: `--at -3 -10 --yaw 270 --pitch 9`, a displaced panel above the left
wall.</sub>

## Yellow hazmat character: not produced yet (honest status)

A believable full-body first-person character needs a sculpted, retopologised, UV-unwrapped and rigged mesh
with cloth folds baked into normal maps. A script cannot produce that at a quality that would not undercut the
environment, so v0.1 ships a capsule placeholder (other players see it; your own body is hidden).

Pipeline for the real asset (Blender 4.2+, all free tools):

1. **Reference**: photos of real level-A/C encapsulated suits (yellow PVC, attached hood, wide clear visor,
   taped wrists and ankles, external SCBA or filter). Avoid copying any specific film or game design.
2. **Block-out** on the Unreal Mannequin proportions (export the UE5 Manny skeleton as FBX, import into
   Blender) so the suit fits the engine skeleton without retargeting.
3. **Cloth**: model the suit loose; run Blender cloth sim on the A-pose with pinned seams to get natural
   sag; apply; sculpt the creases (Multires, Cloth brush), especially elbows, knees, crotch, waist.
4. **Retopology** to ~30–40 k triangles for the third-person mesh (Quad Remesher or manual RetopoFlow),
   separate visor, gloves, boots, tank. Nanite is not used for skinned meshes, so LOD0 matters.
5. **UVs**: 2 UDIMs → baked to one 4 K set per material (PVC, rubber, visor, metal). Bake normals/AO/curvature
   from the sculpt.
6. **Texturing**: yellow PVC with subtle specular breakup, dirt and carpet dust at the knees and cuffs; the
   visor gets a separate translucent material with a thin-film scratch map.
7. **Rig**: skin to the Manny skeleton (Voxel Heat Diffuse or data transfer from Manny), corrective shape
   keys for shoulders and hips; export FBX, import with the UE5 skeleton.
8. **First person**: same mesh, head hidden via `HideBoneByName` for the owner, camera at the visor; the
   visor frame and breath fogging are a separate first-person-only overlay.

Estimated effort: 5–8 working days for an experienced character artist. Marketplace alternatives (e.g. a
licensed hazmat suit on Fab) are faster but must be checked for licence and for looking like a specific
existing game.

## Audio

Not started. Phase 2 needs: fluorescent hum (60 Hz mains with ballast harmonics, recorded or synthesised),
carpet footsteps per surface wetness, suit rustle, breathing. Sources must be CC0/CC-BY or recorded.
