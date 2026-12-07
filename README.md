# Still Life

A small first-person horror demo made in Godot 4.3+ (GL Compatibility renderer).

You're house-sitting for Mrs Penner. She left a list. Something in the house
is pretending to be furniture. It can't move while you can see it, and every
time it moves it slips into a new spot as a lamp, a plant, a coat rack, a
stack of boxes or an armchair, a little closer to you, or to wherever her list
is about to send you. Survive until 6 AM, five nights in a row.

![screens](docs/screens.png)

## Play

Open the folder in Godot 4.3 or newer and press F5.

| Input | Action |
| --- | --- |
| WASD | walk |
| Shift | run |
| E | use (phone, clock, breaker, door) |
| F | flashlight on/off |
| Left click or Q | overcharge the flashlight (last resort) |
| Tab (hold) | read Mrs Penner's whole list |
| Esc | free the mouse |

## How it works

- **One creature.** Each night it gets faster and bolder, not more numerous.
  Tuning lives in `NIGHTS` at the top of `scripts/main.gd`.
- **It can't move while you can see it.** "Seen" means lit (your beam, or the
  porch light near the front door), in front of you, with a clear line of
  sight (`is_point_seen` in `main.gd`). Everything unlit is pitch black.
- **The flashlight battery drains** while it's on and recovers slowly while
  it's off. When it's low the beam weakens and stutters.
- **Overcharge** (2 or 3 a night): a blinding flare that drives it off to
  somewhere far and dark. It's loud, it blinds you for a moment, and it comes
  back angrier. Avoiding it is the game; bursts are a last resort.
- **It stalks.** When it moves it picks a free hide spot within a few metres
  that is closer to you *or* to your current task, and prefers spots behind
  your back (`Mimic.creep`). When it leaves, the prop it was posing as is just
  gone, and the only clue is a soft shift sound where it used to be.
- **One body.** Every disguise is the same creature (`scripts/creature_body.gd`):
  a soft torso, a three-joint spine ending in a head with a webbed hood of six
  ribs, and four two-joint arms with padded hands. Bone lengths never change;
  `scripts/poses.gd` folds it into a floor lamp (torso = base, spine = pole,
  hood = shade), a big floor plant, a coat rack, an armchair under a dust sheet
  and a laundry pile, and recolours each region to match. Poses can be blended
  for unfolding animations later.
- **It learns** (`scripts/brain.gd`, saved between sessions; Backspace on the
  title screen makes it forget). Disguises you walk up and study get used less;
  ones you glance at and pass get used more. Between nights it unlocks counters
  to your habits: always keeping the light on, checking behind you, leaning on
  overcharges, sticking to the list. The morning screen tells you what it learned.
- **Spotting it.** Its disguise only works from the front: from the side you see
  flesh and three milky eyes. Up close (within ~2 m) you can see seams in its hide, it is a
  touch greyer than the real furniture, and it breathes very slowly. These tells
  are deliberately faint: seams only show within about 2 m, and the flesh only
  shows from well behind it. If it is
  posing as a chair while you count the chairs, you count five.
- **Turn your back near it** and it charges: you hear a growl. Look at it in
  time and it freezes. **Walk right up to it or bump into it** and it takes
  you, watched or not.
- **Mrs Penner's list**, the same every night, each task once at a set hour:
  count the chairs before bed (there are four), pick up when she rings at a
  quarter to one, wind the hall clock at two, never let the porch light go out
  (the breaker is in the bedroom), and if someone knocks before six, don't
  answer. Missing a task makes it bolder for the rest of the night.

## Look

Everything renders at 320x180 and is scaled up. `shaders/pixel_lit.gdshader`
computes colour patterns and the light dither in each mesh's own object space,
so texels and dither stick to surfaces instead of crawling over the screen.
Light is quantised to four levels with a Bayer pattern in the falloff. No
outlines.

## Files

- `scripts/house.gd` the fixed house layout, furniture, hide spots and list fixtures
- `scripts/props.gd` furniture built from primitives, materials, mimic eyes
- `scripts/mimic.gd` the creature
- `scripts/player.gd` walking, flashlight and battery
- `scripts/main.gd` nights, seeing, the overcharge, Mrs Penner's list, HUD updates
- `scripts/hud.gd` overlay
- `scripts/sfx.gd` all sounds are generated in code
- `scripts/dev_shots.gd` dev only: `godot -- --shots --out=DIR` saves
  screenshots; add `--sim` to simulate nights with an idle player
