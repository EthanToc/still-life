# Prop audit

`godot --rendering-driver opengl3 --path . -- --audit [--auditshots] --out=DIR` (run under xvfb in the cloud)
builds the real chapter and writes `audit.md` / `audit.json`. With `--auditshots` it also renders
`pic_NN.png` for every hung picture (contact sheet) and `shot_NN.png` for the worst findings.
`--probe=x,y,z` lists every mesh near a point. Code: `scripts/dev_audit.gd`.

Checks: `pic` (every Cc0.frame picture on a wall, clear of doors, windows, casings and other props),
`window` (props sitting in a window opening), `hung` (wall dressing floating or sunk), `clip` (oblique
box overlap between different props), `doorway`, `floor`, `spot` (creature disguise column), `nav`,
`door` (doors that stop short, from `PhysDoor.fit_to_dressing`). The raw list is noisy on purpose
(composed props, closets, creature-size disguise boxes); read the `pic`, `window` and `clip` sections first.

## Fixed (2026-12-10)
- Dining west picture hung across the window: moved to z -4.35.
- Dining and kitchen pictures touching the kitchen door casing (door swung into one): moved east.
- Living picture across the study doorway: shrunk and moved west of the door.
- Living 0.6 m picture clipped by a peeling-paper decal: moved east.
- Casey picture 62 mm inside the wardrobe, Casey south picture over the window, back-bedroom picture over
  the window and a bedside panel: moved.
- Mudroom shelf across the kitchen/mudroom window: moved beside it.
- Dining table prop brings two end chairs and the farm added seven more: two doubled chairs 8 cm apart. Removed the table's own.
- Curtains ran down through counters and wall cupboards: now stop above whatever is in front, or are left out.
- Stain, peel and mould decals across doorways, windows or pictures are dropped (`_tidy_decals`).

## Judgement calls (not changed)
- Dressing behind the big floor plants (living 2.2,-4.88 and kitchen -1.9,-6.12) is half hidden by leaves.
- Dining piano (-5.55,-1.7) overlaps the west window by ~8 cm; the sheet hides it.
- Kitchen wall cupboards (-3.4,1.95,-11.74) cover the upper half of the kitchen/mudroom window.
- Phone table (0.85,-10) stands in front of the bath door in the hall (probably intended for the call).
- Coats in Casey's closet read as "in the doorway" because the closet is that shallow.
- Back-bedroom picture at (-2.0,4.5,-17.08) has a wardrobe close in front of it.
- Outdoor `farm_check` problem list (6, hedge/yard links) is unchanged and not from dressing.
