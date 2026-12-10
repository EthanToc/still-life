# Player-facing asset audit (Steam AI disclosure)

Audited 2026-12-10 on `first-demo`. Steam (Jan 2026 rules) asks about AI-generated
content players see or hear. AI help with code and dev tools is exempt.
"Authored by code" below means a Claude-written script made it (Blender Python, GDScript);
no image, audio or 3D generator model produced it. Whether Valve counts that as AI content is a
judgement call (grey area); the safe route is to hand-finish or replace those items.

| Asset | Current source | AI-generated? | Proposed replacement | Status |
|---|---|---|---|---|
| audio/** (142 wavs: creature, hands, house, player, ambience) | Real CC0 Freesound recordings, layered and levelled by `tools/audio_build/` (DSP, not a generator). Per-file URLs in `docs/audio_sources.md` | No | None needed. Keep credit file | Done |
| Synth sounds in `scripts/sfx.gd`, `chase_fx.gd`, `ch1_story.gd:_engine` | Code-synthesised waveforms (fallbacks, plus truck engine, heartbeat, drone) | Authored by code (grey) | Replace remaining ones with CC0 recordings (truck engine, heartbeat, drone loop), then delete fallbacks | Needs asset downloads (blocked here) |
| Fonts (Special Elite, Courier Prime, Caveat, Reenie Beanie) | Google Fonts, Apache 2 / OFL, human-made | No | None | Done (`art/fonts/LICENSES.md`) |
| Shaders (film grain, pixel_lit, paper, grass, mist, sky) | Written in code; no AI image or texture | Code (exempt as tooling) | None | Fine |
| Textures | None. Surfaces are flat colours and shader noise, no image files | No | Optional: CC0 textures (ambientCG, Poly Haven) for wood, plaster, floor | Optional upgrade |
| House, barn, garage, greenhouse, farm geometry | Primitive meshes assembled in GDScript (`chapter.gd`, `farm.gd`, `house.gd`, `props.gd`) | Authored by code (grey) | CC0 models (Poly Haven, Kenney) for furniture and clutter, or Ethan hand-modelled | Needs downloads |
| art/props/*.glb (armchair, lamp, plant, coat rack, scarecrow, laundry, tarp, feed sack, hay bale, car) | Blender scripts `tools/blender/build_props.py`, `build_car.py` | Authored by code (grey) | Ethan is redoing the disguise props in Blender on his PC (chair done). Car: CC0 or commissioned | Do not touch (Blender thread active) |
| art/creature/creature_body.glb, rig, motion | `build_creature.py`, `anim.py` + hand direction in Blender MCP | Authored by code (grey) | Ethan finishes by hand in Blender, or a commissioned artist | Do not touch |
| art/player/arms.glb, flashlight.glb | `build_arms.py` | Authored by code (grey) | CC0 flashlight; hand-finished arms | Needs Ethan |
| In-game notes, journal, phone and UI text | Written by Claude (about 20 notes, `chapter.gd`, `ch1_story.gd`, `docs/story_bible.md`) | Yes (text players read) | Ethan rewrites in his own words; `tools/notes_lint.py` keeps them consistent with the bible | Needs Ethan |
| UI icons (floppy, journal, HUD dot) | Drawn in code (`scripts/ui/ui_kit.gd`) | Authored by code (grey) | Kenney or game-icons.net CC0/CC BY set, or hand-drawn | Needs downloads |
| Steam capsule art, trailer, screenshots | Not made yet | n/a | Make by hand or commission | Future |
| docs/*.gif, docs/*.png | Engine captures | n/a (not shipped) | None | Fine |

## Why no replacements were swapped in this pass

Downloads are blocked: this session's network policy denies freesound.org, ambientcg.com,
api.polyhaven.com and kenney.nl, so no CC0 files could be fetched. Audio, the largest player-facing
category, was already sourced from CC0 recordings, so nothing needed swapping there.

## Suggested order

1. Ethan decides how strict to be on "authored by code" items; if strict, the creature, disguise props and car are the visible ones.
2. Allow ambientcg.com, polyhaven.com, kenney.nl (and freesound.org if more sound is wanted) in the cloud environment, then a thread can replace furniture/clutter, add CC0 textures and swap the synth sounds.
3. Ethan rewrites the notes.
