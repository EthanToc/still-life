# Player-facing asset audit (Steam AI disclosure)

Audited 2026-12-10 on `first-demo`. Steam (Jan 2026 rules) asks about AI-generated
content players see or hear. AI help with code and dev tools is exempt.
"Authored by code" below means a Claude-written script made it (Blender Python, GDScript);
no image, audio or 3D generator model produced it. Whether Valve counts that as AI content is a
judgement call (grey area); the safe route is to hand-finish or replace those items.

| Asset | Current source | AI-generated? | Proposed replacement | Status |
|---|---|---|---|---|
| audio/** (142 wavs: creature, hands, house, player, ambience) | Real CC0 Freesound recordings, layered and levelled by `tools/audio_build/` (DSP, not a generator). Per-file URLs in `docs/audio_sources.md` | No | None needed. Keep credit file | Done |
| Synth sounds in `scripts/sfx.gd`, `chase_fx.gd`, `ch1_story.gd:_engine` | CC0 Freesound recordings now play in their place; the synth code stays as a fallback that only runs if a file is missing | No | Optional: delete the fallback code | Done |
| Fonts (Special Elite, Courier Prime, Caveat, Reenie Beanie) | Google Fonts, Apache 2 / OFL, human-made | No | None | Done (`art/fonts/LICENSES.md`) |
| Shaders (film grain, pixel_lit, paper, grass, mist, sky) | Written in code; no AI image or texture | Code (exempt as tooling) | None | Fine |
| Textures | CC0 Poly Haven maps as detail over the game's own colours at 16 texels per metre (`art/cc0/tex/`, `docs/art_style.md`); wallpaper stripes and a few patterns are still drawn by the shader | No | None | Done |
| House, barn, garage, greenhouse, farm geometry | Walls, floors, bookcases, shelving units, windows, doors, tub, piano, mower, truck and tractor bodies are still boxes built in GDScript. Furniture, tools (spade, bolt cutters, barn and bench tools), petrol cans, tyres, pots, bottles, boots, sacks and suitcases are CC0 models (`ASSET_SOURCES.md`) | Authored by code (grey) | Hand-built replacements in Blender where no CC0 model fits. Tractor, push mower and clawfoot tub are now modelled (`tools/blender/build_farm_props.py`, human-directed script like the other props); still boxes: truck body is the car model, piano (under a dust sheet), walls/doors/windows | Partly done |
| art/props/*.glb (armchair, lamp, plant, coat rack, scarecrow, laundry, tarp, feed sack, hay bale, car) | Blender scripts `tools/blender/build_props.py`, `build_car.py` | Authored by code (grey) | Ethan is redoing the disguise props in Blender on his PC (chair done). Car: no CC0 sedan with a usable interior and door found (2026-12-12); hand-finish or commission | Do not touch (Blender thread active) |
| art/creature/creature_body.glb, rig, motion | `build_creature.py`, `anim.py` + hand direction in Blender MCP | Authored by code (grey) | Ethan finishes by hand in Blender, or a commissioned artist | Do not touch |
| art/player/arms.glb, flashlight.glb | `build_arms.py` | Authored by code (grey) | Flashlight: no CC0 1950s tube torch on Poly Haven (theirs is a box lantern, or modern plastic); hand-finish with the arms | Needs Ethan |
| In-game notes, journal, phone and UI text | Written by Claude (about 20 notes, `chapter.gd`, `ch1_story.gd`, `docs/story_bible.md`) | Yes (text players read) | Ethan rewrites in his own words; `tools/notes_lint.py` keeps them consistent with the bible | Needs Ethan |
| UI icons (save floppy, hand) | Kenney CC0 (`art/cc0/ui/`) | No | None | Done |
| Steam capsule art, trailer, screenshots | Not made yet | n/a | Make by hand or commission | Future |
| docs/*.gif, docs/*.png | Engine captures | n/a (not shipped) | None | Fine |

## Still to do

1. The creature and the disguise props (being redone in Blender), the car, the arms and the flashlight.
2. Ethan rewrites the notes and other written text.
3. Capsule art and trailer, made by hand or commissioned.
