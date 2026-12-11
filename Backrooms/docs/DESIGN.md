# Interface design guide

The interface should feel like a piece of research equipment found in an abandoned office: quiet, precise,
a little clinical. Not a toy, not a horror-movie poster. The world does the scaring; the UI stays out of the way.

| Main menu | Expedition setup |
|---|---|
| ![menu](design/ui_menu.jpg) | ![lobby](design/ui_lobby.jpg) |
| **In game** | **Pause + settings** |
| ![hud](design/ui_hud.jpg) | ![pause](design/ui_pause.jpg) |

Source of truth for layout: `docs/design/mockups/ui_mockups.html` (open with `?screen=menu|lobby|hud|pause`
and `&bg=<image>`). The Slate code mirrors its tokens in `FBRUIStyle`; the screenshots above are the mockup
over the v0.1.0 look-dev render, aligned with what is implemented.

## Principles

1. **Few things, placed well.** One accent colour, one typeface family, generous margins (128 px / 96 px at
   1080p). If something can be removed, remove it.
2. **The world is the background.** Menus sit over the live generated Level 0 (menu camera), darkened with
   gradients and blur, never over a flat colour or a logo wall.
3. **Information, not decoration.** Mono labels carry real data (seed, chunk, canon, tier, party size). No
   fake loading bars, no invented numbers, no claims the build cannot back up.
4. **Honest about lore.** Every place shown carries its canon and verification tier.
5. **Every input works everywhere.** Keyboard, mouse and gamepad on every screen; hover selects, click
   activates; key hints are always visible.

## Tokens

| Token | Value | Use |
|---|---|---|
| Ink | `#0a0a09` | Shades, plates |
| Paper | `#ece6d6` (100 / 64 / 38 / 18 / 13 % alpha) | Text levels: primary, secondary, tertiary, rules, faint |
| Accent | `#e4cc7e` | Selection bar, primary button, focus. Max one accent element per view. |
| Warn | `#d0694e` | Destructive actions, live indicator |
| Ok | `#9fb98a` | Host / ready |
| Margins | 128 px horizontal, 96 px vertical, footer at 72 px | 1920 × 1080 reference |

## Type

IBM Plex (OFL). Pixel sizes refer to 1080p; Slate uses points (px × 0.75).

| Role | Face | Size | Tracking |
|---|---|---|---|
| Title | Plex Sans Condensed SemiBold, upper case | 104 px | 0.30 em |
| Screen heading | Plex Sans Condensed SemiBold, upper case | 46 px (HUD location: 54 px) | 0.22–0.26 em |
| Menu item | Plex Sans Light → Regular when selected | 32 px (pause menu: 25 px) | 0.005 em |
| Body | Plex Sans | 17–19 px | 0 |
| Label / data | Plex Mono, upper case | 11–13 px | 0.10–0.18 em |

## Motion

Short and physical: selection bars ease (interp speed 18), screens fade in over 0.9 s, the location card
fades in 0.6 s, holds 4 s, fades out 1.2 s while drifting 8 px. Nothing bounces, nothing flashes. With
"Reduce flicker" on, no light in the world strobes.

## Do not

- Use emoji, cartoon icons, heavy drop shadows (HUD text gets a soft 1 px shadow for legibility on bright walls,
  nothing more), gradients on buttons, or more than one accent.
- Show performance figures the build has not measured.
- Mix canons in one view without labels.
