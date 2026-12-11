# Risks and contradictions

## Contradictions inside the specification

| # | Requirement A | Requirement B | Resolution |
|---|---|---|---|
| C1 | "Photorealistic" with Lumen + Nanite | RTX 4060 (8 GB) at playable frame rates | Lumen software tracing, TSR upscaling by default, rect lights only near players, shadow budget of 4 fixtures. "High" preset is the 4060 target; it is **not measured yet**. |
| C2 | "Never invent entities, levels or exits" | Ship a game with content | Gameplay only uses records in the lore DB. Records are `unverified` until checked against the source; the evidence filter in the setup screen lets players exclude them. Where a canon describes nothing (e.g. the 2019 presence has no body), the game represents it by sound only. |
| C3 | Keep canons strictly separate | One continuous co-op world | One canon per expedition, chosen by the host before start. No cross-canon transitions exist in the graph. |
| C4 | A faithful yellow hazmat character | "If it cannot be produced genuinely, say so" | Not produced yet. A script-built placeholder would look cheap; the pipeline in `ASSETS.md` describes how to make a real one. Until then other players see a capsule placeholder. |
| C5 | Fully server-authoritative | Endless world generated locally | Authority over *state* (players, events, entities later) is on the server; geometry is deterministic, so the server and clients agree without transferring it. A client that generated different geometry would desync: guarded by the cross-compiler determinism test and a generation version number. |
| C6 | Kane Pixels canon | Copyright | Only facts about the series are recorded (dates, setting terms). No footage, likenesses, logos, music or level recreations. |

## Technical risks

| Risk | Likelihood | Impact | Mitigation / status |
|---|---|---|---|
| UE module has never been compiled | Certain | First build will need fixes | Code kept to common UE idioms; self-review rounds caught ~15 issues (literal `Printf` formats, aggregate init, Slate arg name clashes, non-ASCII literals). Budget a day for the first compile. |
| UE Python API names differ in 5.7 | Medium | Setup script stops at a step | Each step logs what it does; a dry run against a mocked `unreal` module passes; version-dependent properties (PerInstanceCustomData default) are set defensively. |
| Lumen light leaking or noise with hundreds of small emitters | Medium | Look | Emissive diffusers are not used for lighting at distance alone; rect lights near players; test `r.Lumen.ScreenProbeGather` settings on hardware. |
| Many rect lights cost | Medium | Frame time | Radius 1 chunk (3 × 3 chunks ≈ 58 m square around each local viewer), shadows budgeted. Measure; MegaLights is the upgrade path. |
| Chunk build hitch when streaming | Medium | Stutter | One chunk build per frame, ISM batching. Needs profiling (Unreal Insights) on target hardware. |
| Listen-server NAT | High | Friends cannot join | v0.1 uses direct IP + UDP 7777 (documented in the UI). Online subsystem (Steam/EOS) sessions are Phase 2. |
| Lore records wrong | High (none primary yet) | Credibility | All records carry sources and tiers. Research backlog in `docs/lore/RESEARCH_BACKLOG.md`. Wikis must be checked from a machine that can reach them. |
| Determinism break by a later change | Medium | Desync | Generation version constant + export hash comparison across compilers in CI. |
| Fonts not staged in packaged build | Low | Fallback font | `DirectoriesToAlwaysStageAsUFS=UI/Fonts`; verify in the first package. |
