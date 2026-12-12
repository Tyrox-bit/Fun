# Roadmap and versioning

## Version numbers

| Version | Meaning |
|---|---|
| `0.x.y` | Development builds. `0.x` adds content or systems; `0.x.y` patches are internal review rounds (find bugs, fix, improve). |
| `1.0` | The complete core game. Playable start to finish, not yet focused on being bug-free, but not broken either. |
| `1.5` | 1.0 plus extras (more levels per canon, more entities where lore supports them, polish features). |
| `2.0` | Complete and well fixed. Still not bug-free: each version is measurably more stable than the last. |

Every version gets a `CHANGELOG.md` entry that says what was verified and what was not.

## Phases

| Phase | Goal | Exit criteria | Version |
|---|---|---|---|
| 1 | One convincing, walkable Level 0 for up to 4 players; interface and settings | `ACCEPTANCE_PHASE1.md` all ✅ | 0.1 – 0.3 |
| 2 | Bodies and sound: hazmat character (full-body first person), audio (hum, footsteps, suit, breathing), Steam/EOS sessions | Character passes a side-by-side with reference photos; 30 min co-op session over the internet | 0.4 – 0.6 |
| 3 | Canon content: verified levels, transitions and entities per canon, with their documented exits | Every shipped record `primary` or `secondary`; graph validator clean | 0.7 – 0.9 |
| 4 | Game loop: objectives, failure states, journal/archive of discovered records, save/resume | Playtest: 8 groups finish a session and want another | 1.0 |
| 5 | Extras and hardening | Crash rate < 1 per 10 h of play; performance targets met on the minimum spec | 1.5 → 2.0 |

## Next patches (0.1.x)

- First real compile in UE 5.7, fix what it reports, run `setup_level0_assets.py` in the editor.
- Measure V1/V2 on an RTX 4060 and adjust the High preset.
- Lore research R1–R6 from a machine that can reach the wikis.
- Look-dev: a second wallpaper variant, carpet traffic paths through doorways. (Done: water stains 0.1.2; displaced panels, dust lines 0.1.3.)
