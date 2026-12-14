# Art style rules

Every asset, bought, downloaded or made, has to look like it belongs beside the
walls. These rules apply to anything new.

## Texels
- **16 texels per metre**, everywhere. That is `texel_size = 0.0625` in
  `shaders/pixel_lit.gdshader` (`Cc0.PX_PER_M`).
- Detail textures are small grey maps at that size, mean 0.5, nearest filtering
  with mipmaps (`tools/asset_build/textures.gd` makes them).

## Colour
- Models bring **no textures and no colours of their own**. Every surface wears a
  game material from `Props.MATS`, so palette, grain and grime match the house.
- A new colour is a new entry in `Props.MATS`, muted and warm like the rest.

## Shape
- Chunky and plain: flat faces, flat shading, no carved relief or thin detail.
- Furniture comes from Kenney's Furniture Kit where it has the piece. Anything
  else is decimated to a few hundred triangles (`tools/asset_build/assets.json`).
- UI icons are pixel art at 16 px or smaller.

## Adding a model
- Kenney: put the `.glb` in `art/cc0/kenney/`, place it with `Cc0.kenney()` and
  map its material names in `Cc0.KENNEY` / `KENNEY_FOR`.
- Poly Haven: add it to `assets.json` with a triangle budget and the game
  material for each slot, run `fetch.mjs` then `models.py`, place it with
  `Cc0.model()` (or `Cc0.thing()` for small things set down, hung or tipped).
  Options: `keep`/`drop` pick pieces out of a set, `split` gives a tool a wooden
  handle and a steel head, `weld` stops round shapes tearing when decimated.
- CC0 only. Log the URL in `ASSET_SOURCES.md`.

## Test runs
Run Godot so it can't disturb whoever is using the PC:
- `--headless` when nothing needs to be drawn.
- Otherwise `godot --audio-driver Dummy --position -10000,-10000 --path . -- --bg ...`

## Looks to try (2026-12-10)
Settings > Looks to try has six switches, all off by default, for hiding the
creature again now that the light is smooth: PS1 look (256x144, vertex snap,
affine warp, 32-level colour with Bayer dither, fog to black at 11 m), tight
torch (19 degree beam, light gone by ~4 m), edge dither (dither only where the
light gives out and on the creature's dim parts), clutter (`scripts/hiding_clutter.gd`),
matching skin (`skin_match`), heavy lens. `godot -- --ps1look --nohunt --freezefilm --out=DIR`
renders them against the disguise spots and writes `metrics.csv`.
