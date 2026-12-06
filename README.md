# Still Life

A small first-person horror demo made in Godot 4.3+ (GL Compatibility renderer).

Something in the house is pretending to be furniture. It only moves while you
aren't looking at it, and every time it moves it slips into a new spot as a
lamp, a plant, a coat rack, a stack of boxes or an armchair, a little closer
to you, or to wherever your chores are about to take you. Survive until 6 AM,
five nights in a row.

![screens](docs/screens.png)

## Play

Open the folder in Godot 4.3 or newer and press F5.

| Input | Action |
| --- | --- |
| WASD | walk |
| Shift | run |
| E | deal with a chore (phone, kettle, breaker, tap) |
| Hold right mouse | raise the camera (zooms in, mouse wheel for more zoom) |
| Left mouse, camera raised | take a photo |
| Esc | free the mouse |

## How it works

- **One creature.** Each night it gets faster and bolder, not more numerous.
  Tuning lives in `NIGHTS` at the top of `scripts/main.gd`.
- **It only moves unseen.** "Seen" means inside your flashlight cone with a
  clear line of sight (`is_point_seen` in `main.gd`). Outside the flashlight
  everything is pitch black.
- **It stalks.** When it moves it picks a free hide spot it can reach that is
  closer to you *or* to your next chore, and prefers spots behind your back
  (`Mimic.creep`). When it leaves, the prop it was posing as is simply gone,
  and the only clue is a soft shift sound where it used to be.
- **Its disguise only works from the front.** Each hide spot faces the way you
  usually look at it. From the side or back you see grey hide, flesh and three
  milky eyes. The hide is also slightly greyer than the real furniture, and it
  breathes very slowly.
- **Get too close with your back turned** and it charges: you hear a growl. Look
  at it in time and it freezes. Otherwise it gets you.
- **Don't touch.** Walk right up to it or bump into it and it takes you, even
  while you're looking at it. Exploring carelessly gets you killed.
- **The camera.** The viewfinder only flickers faintly when it's in frame. The
  photo shows what it really is, and the flash drives it off to somewhere far
  away and dark. Film is limited.
- **Chores** (phone, kettle, breaker, tap) start at random and must be dealt
  with within 25 seconds. Ignore one and the noise makes it bolder for the rest
  of the night.

## Look

Everything renders at 320x180 and is scaled up. `shaders/pixel_lit.gdshader`
computes colour patterns and the light dither in each mesh's own object space,
so texels and dither stick to surfaces instead of crawling over the screen.
Light is quantised to four levels with a Bayer pattern in the falloff. No
outlines.

## Files

- `scripts/house.gd` the fixed house layout, furniture, hide spots and chores
- `scripts/props.gd` furniture built from primitives, materials, mimic eyes
- `scripts/mimic.gd` the creature
- `scripts/player.gd` walking, flashlight, camera
- `scripts/main.gd` nights, seeing, photos, chores, HUD updates
- `scripts/hud.gd` overlay
- `scripts/sfx.gd` all sounds are generated in code
- `scripts/dev_shots.gd` dev only: `godot -- --shots --out=DIR` saves
  screenshots; add `--sim` to simulate nights with an idle player
