# Still Life

A small first-person horror demo made in Godot 4.7 (GL Compatibility renderer).

You're house-sitting for Mrs Penner. She left a list. Something in the house
is pretending to be furniture. It can't move while you can see it, and every
time it moves it slips into a new spot as a lamp, a plant, a coat rack, a
stack of boxes or an armchair, a little closer to you, or to wherever her list
is about to send you. Survive until 6 AM, five nights in a row.

![screens](docs/screens.png)

## Play

- **Windows:** download `StillLife-windows.zip` from the
  [latest build](https://github.com/EthanToc/still-life/releases/tag/latest), unzip, run `StillLife.exe`.
  Every push to `first-demo` or `main` rebuilds it (`.github/workflows/build.yml`, about 3 minutes).
- **Godot:** open the folder in Godot 4.7.2 and press F5.
- **Build it yourself:** `tools/export.sh` writes `build/StillLife-windows.zip`
  (it fetches Godot 4.7.2 and the Windows template if needed; set `GODOT=` to use your own).

| Input | Action |
| --- | --- |
| WASD | walk |
| Shift | run |
| E | use: phone, clock, breaker, door, light switches, radio/kettle/alarm, dust sheets, laundry, hide/get out |
| F | flashlight on/off |
| Left click or Q | overcharge the flashlight (last resort) |
| Tab (hold) | read Mrs Penner's whole list |
| Esc | free the mouse (night demo) / pause menu (chapter 1) |

### Menus and settings (chapter 1)

The game opens on a title screen (Continue, New game, Settings, Quit); the
very first launch asks for a brightness check first. In play, **Esc** pauses:
carry on, papers, settings, go back to your last save, quit. **Tab** shows your
pockets (keys, tools, photographs, with a line about each) and
**J** the papers: every note, letter and card you've found, to read again.
Settings: mouse sensitivity, invert, field of view, brightness, Master /
Effects / Ambience volume and every key (`scripts/game_settings.gd`, saved to
`user://settings.cfg`; menus in `scripts/ui/`). Dev runs (any `--` option)
skip the title; `-- --menu` forces it, `-- --uitest --out=DIR` photographs
every menu.

### Gamepad

Plug a pad in and play; the prompts switch to its buttons. Left stick walks,
right stick looks (Settings > Looks, comfort > Stick speed), right trigger
grabs and drags (the left mouse button), left trigger throws (the right one),
A uses, B crouches (and goes back in menus), X torch, Y pockets, LB lean (hold,
then lean with the stick), RB torch burst, Back papers,
stick press runs, Start pauses. Buttons can be changed in Settings > Keys >
Pad (sticks, triggers and Start are fixed).

### Graphics presets

Settings > Graphics has low, medium and high (shadow softness, how many house
lamps cast shadows at once, the torch's haze, and drawing small props only
within 14 m on low), plus vsync and a frame cap. Low draws about a third fewer
objects than high (`-- --perf --perfdraw` measures it). Presets live in
`GameSettings.PRESETS`.

### Playtest notes

Every real launch writes a small JSON-lines file of what happened to
`user://playtest/` (Windows: `%APPDATA%\Godot\app_userdata\Still Life\playtest`):
puzzle progress with times, stalls (3 minutes without progress), catches, chases,
and frame rate every 30 s with where you were. It stays on the PC (Settings >
Graphics > Play notes turns it off). Ask a tester to send the newest file, then
`tools/playtest_report.py FOLDER_OR_FILE` prints the timeline. Dev runs (any
`--` option) don't write notes unless `--playtestlog` is given.

### Bot playthroughs (no window)

`tools/botruns.sh [SEEDS] [MINUTES] [PARALLEL]` lets a bot walk the whole
property while the creature hunts it, headless and silent, about 3.5x real
time, and prints a summary (catches, chases, time per creature state, where the
bot got stuck and what it walked into, a creature that stopped moving).
Single run: `godot --headless --audio-driver Dummy --fixed-fps 60 -- --hunt
--botrun --seed=3 --minutes=10 --out=run.json` (`--room=ID` sends the bot only
to one room). The chain test (`--ch1chain`) still needs a renderer: run it
under xvfb.

## How it works

- **One creature.** Each night it gets faster and bolder, not more numerous.
  Tuning lives in `NIGHTS` at the top of `scripts/main.gd`.
- **It can't move while you can see it.** "Seen" means lit (your beam, or the
  porch light near the front door), in front of you, with a clear line of
  sight (`is_point_seen` in `main.gd`). Everything unlit is pitch black.
- **The flashlight has no battery.** The only limit is the overcharge: after a
  flash the bulb is burnt out for 12 s (`Player.FLASH_COOLDOWN`), the last 4 s
  it stutters back, and the flash leaves a fading afterimage on your sight.
- **Overcharge** (2 or 3 a night): a blinding flare that drives it off to
  somewhere far and dark. It's loud, it blinds you for a moment, and it comes
  back angrier. Avoiding it is the game; bursts are a last resort.
- **It stalks.** When it moves it picks a free hide spot within a few metres
  that is closer to you *or* to your current task, and prefers spots behind
  your back (`Mimic.creep`). When it leaves, the prop it was posing as is just
  gone, and the only clue is a soft shift sound where it used to be.
- **One body.** Every disguise is the same creature (`scripts/creature_body.gd`):
  tall and gaunt on two legs, about 2.3 m if it ever stood straight, with
  arms long enough that its three-fingered hands hang at its knees, a narrow
  skull with a jaw that hangs open and three milky eyes, and a cloak of skin
  on six long ribs off its shoulder blades. Bone lengths never change;
  `scripts/poses.gd` folds it into a floor lamp (legs = column, feet = base,
  cloak = shade), a big floor plant (squats into the pot, cloak fans out as
  the leaves), a coat rack, an armchair under a dust sheet and a laundry pile,
  and recolours each region to match. Poses blend joint by joint.
- **It moves like something alive.** Its gait lurches through each step and
  hangs at the end of it, its head drifts, checks around and jerks now and
  then, and when you're in front of it its head turns to follow you.
- **Don't stare.** A hidden meter builds while you look at it, fast up close
  and barely from across the room, and cools when you look away. Warnings,
  never a bar: it stops breathing, then twitches and creaks, then the disguise
  starts to sag. Full, and it drops the act and comes at you.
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

- **Room lights and your eyes.** Every room has a switch. The creature
  sometimes crawls out to a switch or the breaker to put the lights out; catch
  it at that and it freezes half unfolded, then refolds on the spot, bolts, or
  chases you if you're close. With your torch on, everything outside the beam is
  black; torch off, your eyes adjust over a few seconds to a faint grey.
- **Hunts.** Now and then, and sooner when you provoke it (flares, catching it
  in the act, missed tasks), you hear a long groan. It drops the act and
  searches the house in its own shape; you can hear it walking. It heads for
  noises and for the room you're in, hears you running, and chases you if it
  sees you (your light, a lit room, or close). Then it goes silent and folds
  into a new spot, and you have to work out where (`Mimic._hunt`).
- **Tricks.** Noise lures (radio, kettle, alarm clock, phone off the hook) draw
  it away while hunting and pull its stalking toward them. Switching a light on
  in the room it's searching can scare it out. Hide in the bedroom wardrobe or
  under the bed. Pull the dust sheets off the armchairs or pick up the laundry,
  and those disguises no longer fit that room. **Every trick wears out:** each
  use makes it less likely to fall for that one again, and it starts looking in
  the hiding places you use (`Brain.lure_trust`, `hide_check`, `flush_chance`).

### Organs: how it makes the shapes

It doesn't reshape itself. It uses parts of its own body, on purpose:

- **Frill**: quills round the back of its skull with skin between. Laid back
  it's a mane; flared down round its bowed head it's a lamp shade (its eyes
  hang where the bulb would be); flared flat it's a threat display.
- **Spines**: eight quills down its back that rise in a ripple. Hackles when
  it rears, fronds when it's a plant.
- **Bladders**: five sacs (belly, back, throat, both forearms) it blows up
  into the plant's pot, the coat's bulk, the armchair's seat, arms and back.
- **Sheet**: it pulls the skin of its cloak over the bladders as a dust sheet.

Going into a disguise it sets its body first, then the skin, then blows up the
bladders, raises the spines and snaps the frill open last, each part a little
past the mark and back (`CreatureBody.FOLD`). Coming out, the organs go first
(`CreatureBody.UNFOLD`). Dev: `-- --motion=match` renders each disguise beside
the real prop.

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
- `scripts/player.gd` walking and flashlight
- `scripts/main.gd` nights, seeing, the overcharge, Mrs Penner's list, HUD updates
- `scripts/hud.gd` overlay
- `scripts/sfx.gd` all sounds are generated in code
- `scripts/dev_shots.gd` dev only: `godot -- --shots --out=DIR` saves
  screenshots; add `--sim` to simulate nights with an idle player, `--hunt`
  for hunt/hiding/lure views, `--huntsim` to log hunts over simulated nights
- `scripts/dev_motion.gd` dev only: `godot -- --motion=unfold|run|wall|chair --out=DIR`
  renders the creature's motion clips frame by frame

- **Creature test menu:** press ` (backtick) in the chapter: one-click scenarios (tail me, noise at each alert level, thrown object, hunt, chase, disguise nearby, relocate, grab through a ceiling), teleport to any room, give items, and a readout of its state and alert level. Dev: `-- --hunt --hunttest --dbgscenario=tail|hear|investigate|track|thrown|hunt|chase|near|relocate|grab`.
- **Test menu extras:** God mode (grabs shown and logged, you carry on), Fly/noclip, Spectate (follow or top-down on the creature while your body stays put), and views: fullbright with no film, vision cone + line of sight, noise rings, path + target, disguise/hide spots, learned heat map, shortcut routes, wireframe, x-ray. Built lean with ImmediateMesh lines (no addon). Dev: `--dbgscenario=views|spec|spectop`.
- **Bot player:** test menu checkbox (scripts/dev_bot.gd) drives the real Player body room to room (door/drawer noise, looking around, freezing then fleeing when it sees the creature, crouching still). Speed buttons 0.25x-4x; decision log bottom left. Dev: `--dbgscenario=bot`.
- **Watch view:** backslash (\\) = clean top-down view (bot on, fullbright, no film/HUD, building sliced above the watched floor incl. cellar/attic, actors ringed: cyan bot, red creature). `]` switches both/bot/creature, +/- zoom. Dev: `--dbgscenario=watch`.
- Grab scare is pre-warmed at chapter start (GrabScare.warm: sounds + creature body), so a catch no longer stalls ~1 s.
- **View switching:** with the bot on, `[` cycles top-down / through the bot's eyes / through the creature's eyes (starts the watch view if it is not on). Dev: `--dbgscenario=povs`.
- **Flee learning:** Brain.flee_habit (+1 each time you run the moment you see it, once per 10 s; -1 per 2 min). 2+: it follows/chases a runner within 12 m (5+ within 16 m, any within 5 m); 3+: otherwise it hunts after your sound and trail; recognition freeze shrinks from 1.3 s to 0.9 s. Capped at 1.5 while easing. Decision log: `it: you ran ...`. Test menu: Lights off/on, Night now, Dusk now.
- **Doorway ambush:** hunting creature sometimes (35%, not easing, 45-60 s cooldown) lies in wait beside a doorway on your likely route (FarmHunt.pick_ambush: belief.ambush_bonus + door geometry). Tells: breath within 13 m, fingers on the frame within 10 m. Seen -> withdraws; your back turned within ~3.6 m -> breath then lunge. Dev: `--dbgscenario=ambush` (record with `--write-movie`).
