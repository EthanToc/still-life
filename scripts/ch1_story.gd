class_name Ch1Story
extends Node
## Chapter 1's story beats and the whole puzzle chain, from the dead gate to
## the steel door. Added by chapter.gd; chapter._use / _take ask this first
## (`use(id)` / `take(id)` return true when they handled it). Everything it
## remembers lives in chapter.flags, so it saves with the chapter; restore()
## puts the world back on load.
##
## The chain (milestone 2 of the build plan):
##   power dies at the bureau  ->  the dead phone rings: ticking down the line
##   gear (Walt's desk drawer) -> wind the hall clock -> chime, the cellar key
##     drops out, and the lamp in the hall unfolds behind you (the reveal)
##   the cellar shows four problems:
##     generator dry        -> barn: winch the loft ladder down (loud), fuel can
##     spark plug gone      -> garage: the drill hangs in the saw's outline on
##                             the pegboard; the drawer painted with a drill
##     fifth switch handle  -> greenhouse: line up Casey's Polaroid (from her
##                             desk), one big pot has moved, her tin is under it
##     labels lie           -> attic: Walt's trunk, wheels set to 1966's counts
##                             (likeness album); his real wiring map, and a
##                             carbon from 1958 nobody was meant to keep
##   generator on (three loud pulls) -> house lights back, gate still dead
##   panel: the genny carries two circuits and the fifth, and the fifth needs
##     the cellar live -> steel door opens -> Casey's last Polaroid -> descend
##
## Doubt beats before the reveal: a second coat rack in the hall, an eighth
## dining chair, a second tall lamp by the hall door (that's it), the landing
## chair (chapter.gd), Casey's notebook and the 1987 sitter's letter.

const NOTES := {
	"casey_notes": ["Casey's notebook",
		"3rd. took the handle off the 5th switch. buried it in a tin where the big pot stands. need a spade."],
	"sitter_1987": ["A letter, never sent",
		"If the chairs come out wrong, don't sit down. Go up to bed."],
	"album_1966": ["Likeness album, 1966",
		"TRUNK 6012"],
	"wiring": ["Walt's wiring map",
		"PANEL, CELLAR. 1 UP  2 CELLAR  3 YARD  4 DOWN  5 = gate + steel door.\n5 won't go over unless the genny's running.\n\nGENNY: petrol, and a spare PLUG."],
	"carbon": ["A carbon copy, typed",
		"HARLOW FIELD STATION  14 May 1958\nParlour, 11 items listed. Count 12."],
	"hall_sketch": ["A pencilled farm plan",
		"(Pencil on the back of a seed packet: the house, a long field of corn, a barn. A small can is drawn beside the barn, and a car, crossed out, at the gate.)"],
	"farm_map": ["Walt's map, pencil",
		"PETROL: barn, up the ladder\nPLUG: garage, drill drawer\nCUTTERS: garage pegboard\nSPADE: eaves\nHANDLE: greenhouse, dug in\nGARAGE KEY: money box"],
	"money_note": ["Orla's note",
		"Walt, the money box. I need it open Friday.\nYou'll forget the number again, so I've written it on the kitchen calendar."],
	"casey_tin": ["Casey's tin",
		"A flat tobacco tin. Inside, a black bakelite switch handle."],
}

## The breaker panel. Each switch's label, as rewritten on the panel, and the
## circuit it really feeds (Walt's map).
const LABELS := ["CELLAR", "YARD", "DOWNSTAIRS", "UPSTAIRS"]
const REAL := ["upstairs", "cellar", "yard", "ground"]
const CODE := [6, 0, 1, 2]   # 1966: six chairs, no stand, one lamp, two armchairs
const WHEELS := ["CHAIRS", "COAT STANDS", "LAMPS", "ARMCHAIRS"]

var c: Node
var info: Dictionary
var world: Node3D
var f: Dictionary:
	get: return c.flags

var _ring: OccludedAudio
var _gen: OccludedAudio
var _ring_t := -1.0       # seconds until the phone rings (counting down), -1 not yet
var _ringing := 0.0       # seconds it has been ringing
var _down_t := 0.0        # seconds back on the ground floor after the power cut
var _panel: ColorRect     # the breaker panel / trunk wheels, close up
var _panel_text: Label
var _mode := ""           # "trunk" while the wheels are up close
var _sel := 0             # the wheel a gamepad has picked
var _ladder: Node3D
var _fuel_box: Node3D
var _moved_plant: Node3D
var _ghost_plant: Node3D
var _tin: Node3D
var _rack2: Node3D
var _chair8: Node3D
var _steel: Node3D
var _last_photo: Node3D
var _glints := {}         # id -> Glint: things that catch the torch, off once done
var _tin_tip: Node3D
var _winch: CrankWheel
var _grille: Node3D       # rusted grille over the crawlspace's gap into the cellar
var _out_t := 0.0
var _gate_t := 0.0
var _pre_t := 0.0         # seconds since the gate shut, before the power cut
var _tl: Dictionary       # Ch1Tells: the chain objects' wear, paint and spills
var reveal: Node          # Ch1Reveal while the lamp in the hall is there
var _since_lamp := 0.0
var _doubt_t := 0.0
var _cut_t := 0.0
var light: Ch1Light            # the lit lamp in the sitting room, once it has come on
var _light_t := -1.0           # seconds until it comes on, counting down after the clock is wound
var _garage_door: Node3D       # the roll-up door: shut until the garage key
var _rollup_chain: Array = []   # the chain on the garage car door
var _barn_leaves: Array = []   # the barn's two chained leaves
var _barn_block: Node          # their collider
var _key_nail: Node3D          # Walt's lockbox on Orla's dresser (garage key + batteries)
var _safe: SafeDial
var _safe_lid: Node3D
const SAFE_CODE := [4, 7, 1, 9]
var _spade: Node3D             # leaning in the eaves storage
var _car_arm := 0.0            # seconds left to press E again and really go
var calm: Ch1Calm              # the quiet opening: wall switches, the startle


func setup(chapter: Node) -> void:
	c = chapter
	info = c.info
	world = c.world
	_build()
	calm = Ch1Calm.new()
	calm.setup(c)
	if f.get("calm", false) and not f.get("startled", false):
		var wt := Ch1Watcher.new()
		add_child(wt)
		wt.setup(c)


# ------------------------------------------------------------ building

func _build() -> void:
	var m := func(n: String): return Props.mat(n)
	# the phone rings from the hall table; the generator runs in the cellar
	# both are followable by ear: they pan to where they are, fall off quickly
	# with distance and are muffled through walls and floors (OccludedAudio)
	_ring = OccludedAudio.make(self, c.snd.ring, Vector3(0.8, 0.9, -10.0), 3.0, 70.0, Mix.PHONE + 6.0)
	_gen = OccludedAudio.make(self, Sfx.recorded_loop("generator", _engine()), Vector3(2.0, Farm.CELLAR + 0.6, -10.6), 3.0, 35.0, Mix.GENERATOR)
	# --- cellar: the panel is close up now (one switch at a time is too
	# fiddly to aim at), the steel door is something that can open
	_drop("breaker")
	_inter("panel", Vector3(4.4, Farm.CELLAR + 1.5, -11.6), "The breaker panel")
	_steel = _node_at(Vector3(2.4, Farm.CELLAR + 1.1, -0.13))
	# --- Casey's room: her desk, the greenhouse Polaroid and her notebook
	var up: float = Farm.UP
	Props.box(world, Vector3(0.1, 0.005, 0.12), Vector3(-2.7, up + 0.753, -0.5), m.call("white"), Vector3(0, 0.3, 0))
	Props.box(world, Vector3(0.2, 0.02, 0.26), Vector3(-3.3, up + 0.76, -0.45), m.call("card"), Vector3(0, -0.15, 0))
	_inter("casey_desk", Vector3(-3.0, up + 0.85, -0.5), "Casey's desk")
	# --- sewing room: the letter from the winter of '87
	Props.box(world, Vector3(0.21, 0.004, 0.28), Vector3(4.3, up + 0.752, -0.55), m.call("paper"), Vector3(0, 0.4, 0))
	_inter("sitter_letter", Vector3(4.3, up + 0.85, -0.6), "A letter on the sewing table")
	# --- barn: the loft ladder, hauled up on its winch; the fuel can up there
	_drop("winch")
	_inter("winch", Vector3(2.0, 0.8, -51.4), "The winch")
	_ladder = Node3D.new()
	world.add_child(_ladder)
	for x in [-0.22, 0.22]:
		Props.box(_ladder, Vector3(0.06, 3.3, 0.06), Vector3(x, 1.65, 0), m.call("wood"))
	for k in 10:
		Props.box(_ladder, Vector3(0.44, 0.04, 0.05), Vector3(0, 0.25 + k * 0.32, 0), m.call("wood"))
	_ladder.position = Vector3(2.9, 2.75, -51.85)
	_fuel_box = Node3D.new()   # the fuel can in the loft: gone once you take it
	world.add_child(_fuel_box)
	_fuel_box.position = Vector3(3.5, 3.3, -53.0)
	Cc0.thing(_fuel_box, "jerrycan", Vector3(0.42, 0.56, 0.22), Vector3(0, -0.02, 0), Vector3(0, 0.5, 0))
	# --- garage: paint each drawer with its tool, the plug in the drill's
	if info.has("garage_drawers"):
		var tools := ["a saw", "a hand drill", "a wrench", "a plane"]
		var gd: Array = info.garage_drawers
		for i in gd.size():
			gd[i].label = "the drawer painted with " + tools[i]
			_outline(gd[i], i)
		FarmHands._thing(c, gd[1], Vector3(0.0, 0, -0.2), "a spark plug", Vector3(0.03, 0.08, 0.0), "steel", "spark_plug", "cyl")
	# --- greenhouse: one of the big pots has been moved since Casey's photo.
	# In the photo it stands by the bench; now it's out in the row.
	_moved_plant = _prop_near("plant", Vector3(-10.5, 0, -6.0))
	_ghost_plant = Props.build("plant")
	world.add_child(_ghost_plant)
	_ghost_plant.position = Vector3(-11.6, 0, -9.2)
	_ghost_plant.visible = false
	for k in _ghost_plant.get_children():
		if k is CollisionObject3D:
			k.queue_free()
	_tin = Props.cyl(world, 0.34, 0.36, 0.015, Vector3(-11.6, 0.022, -9.2), m.call("black"), 14)  # the dry ring the pot left
	_inter("gh_ring", Vector3(-11.6, 0.3, -9.2), "A ring in the soil", 1.7)
	# --- attic: the trunk's wheels
	_drop("trunk")
	_drop("albums")
	_inter("trunk", Vector3(2.0, Farm.ATTIC + 0.6, -9.6), "Walt's trunk")
	_inter("albums", Vector3(-2.0, Farm.ATTIC + 1.0, -11.3), "Likeness albums")
	# --- doubt: the second coat rack and the eighth chair wait out of the way
	_rack2 = Props.build("coat_rack")
	world.add_child(_rack2)
	_rack2.position = Vector3(0.88, 0, -8.3)
	# a second coat rack that was never there, with a pocket that glints: the
	# creature's lure. Putting your hand in it is the end (Ethan 2026-12-17).
	var fake := Pocket.make(_rack2, _rack2.position + Vector3(-0.1, 1.05, 0.08), "the coat's pockets",
		func(): if c.hunt != null: c.hunt.caught_by_lure(),
		FarmHands._coat(world, _rack2.position))
	_set_there(_rack2, false)
	_chair8 = _chair(Vector3(-2.0, 0, -1.2), -2.3)
	_set_there(_chair8, false)
	# --- the steel door: opening it shows the top of the stairs down, and
	# Casey's last Polaroid on the first step
	_last_photo = Props.box(world, Vector3(0.1, 0.005, 0.12), Vector3(2.4, Farm.CELLAR + 0.02, 0.35), m.call("white"), Vector3(0, 0.5, 0))
	_last_photo.visible = false
	_drop("steel_door")
	_inter("steel_door", Vector3(2.4, Farm.CELLAR + 1.2, -0.4), "A steel door")
	_tl = Ch1Tells.build(world)
	_make_winch()
	# someone's already been at the winch: the ladder is a third of the way down
	_winch.preset(0.5)
	# first clue of each chain catches the torch; the greenhouse tin shows its corner
	_glint("casey_desk", Vector3(-3.0, up + 0.82, -0.5))
	_glint("sitter_letter", Vector3(4.3, up + 0.8, -0.55))
	_glint("winch", Vector3(2.3, 0.45, -51.5))
	_glint("pegboard", Vector3(17.7, 1.75, -4.25))
	_glint("gh_ring", Vector3(-11.45, 0.08, -9.05))
	_glint("albums", Vector3(-2.93, Farm.ATTIC + 1.1, -11.45))
	if DemoHints.on:
		# Walt's penciled list, pinned by the generator (demo): where things are kept
		Props.box(world, Vector3(0.3, 0.4, 0.01), Vector3(3.2, Farm.CELLAR + 1.5, -11.93), Props.mat("paper"), Vector3(0, 0, 0.05))
		_inter("farm_map", Vector3(3.2, Farm.CELLAR + 1.5, -11.6), "A pinned map", 1.8)
		_glint("farm_map", Vector3(3.2, Farm.CELLAR + 1.5, -11.9))
	_glint("generator", Vector3(2.45, Farm.CELLAR + 1.1, -10.6))
	_glint("panel", Vector3(4.64, Farm.CELLAR + 1.5, -11.7))
	_tin_tip = Props.box(world, Vector3(0.1, 0.03, 0.07), Vector3(-11.45, 0.04, -9.05), Props.mat("steel"), Vector3(0.2, 0.5, 0.15))
	# the crawlspace's gap down into the cellar has a rusted grille in it,
	# so you can't get into the cellar from under the house without the key.
	# It knocks out from the cellar side.
	_grille = Node3D.new()
	world.add_child(_grille)
	var rust: Material = Tells.mat("rust", Color(0.36, 0.2, 0.12), Color(0.28, 0.15, 0.09))
	var gx: float = Farm.CRAWL[2]
	for k in 6:
		Props.box(_grille, Vector3(0.025, 0.8, 0.025), Vector3(gx, Farm.CRAWL_Y + 0.4, Farm.HOLE_Z - 0.33 + k * 0.13), rust)
	for yy in [0.15, 0.65]:
		Props.box(_grille, Vector3(0.03, 0.03, 0.8), Vector3(gx, Farm.CRAWL_Y + yy, Farm.HOLE_Z), rust)
	Props.collider(_grille, Vector3(0.12, 1.0, 0.85), Vector3(gx, Farm.CRAWL_Y + 0.5, Farm.HOLE_Z))
	_inter("crawl_grille", Vector3(gx - 0.35, Farm.CRAWL_Y + 0.3, Farm.HOLE_Z), "A grille in the wall", 1.4)
	_panel_ui()
	_build_early()
	_build_feed()
	_build_gates()
	_build_hood()
	tells_sync()

## What you can find in the quiet opening, before anything is a puzzle: the
## pencilled plan by the hall phone, where the fuel is drawn (so the car's
## empty needle has an answer), and Casey's pencil arrow on the cellar door.
func _build_early() -> void:
	Props.box(world, Vector3(0.01, 0.14, 0.2), Vector3(1.095, 1.2, -9.0), Props.mat("paper"), Vector3(0.04, 0, 0))
	_inter("hall_sketch", Vector3(0.95, 1.2, -9.0), "A pencilled plan", 1.6)
	# Casey's mark: a pencil C and an arrow, on the frame of the cellar door
	Props.box(world, Vector3(0.16, 0.025, 0.004), Vector3(-0.15, 1.4, -8.69), Props.mat("black"), Vector3(0, 0, -0.5))
	_inter("casey_arrow", Vector3(-0.15, 1.4, -8.9), "A pencil mark", 1.6)


## The generator's feed, run where you can follow it: conduit from the set up
## the ceiling and down the wall to the steel door, with a lamp over the door
## that is red until the feed is live (Ethan 2026-12-14: the link between the
## power and the door should be plain).
var _feed_led: MeshInstance3D
func _build_feed() -> void:
	var cy: float = Farm.CELLAR + 2.42
	var m := Props.mat("black")
	Props.box(world, Vector3(0.06, 0.06, 10.4), Vector3(2.1, cy, -5.4), m)
	Props.box(world, Vector3(0.06, 0.06, 0.06), Vector3(2.1, cy, -10.6), m)
	Props.box(world, Vector3(0.06, Farm.CELLAR + 2.42 - (Farm.CELLAR + 1.6) + 0.06, 0.06), Vector3(2.1, (cy + Farm.CELLAR + 1.6) * 0.5, -0.25), m)
	Props.box(world, Vector3(0.06, 0.06, 0.5), Vector3(2.1, cy, -10.85), m)
	_feed_led = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.12, 0.08, 0.05)
	_feed_led.mesh = bm
	_feed_led.position = Vector3(2.4, Farm.CELLAR + 2.05, -0.2)
	world.add_child(_feed_led)
	_feed_sync()


func _feed_sync() -> void:
	if _feed_led == null:
		return
	var mt := StandardMaterial3D.new()
	var live: bool = f.get("gen_on", false) and bool(f.get("sw", [true, true, true, true, false])[4]) or f.get("steel_open", false)
	var col := Color(0.2, 1.0, 0.35) if live else Color(1.0, 0.12, 0.08)
	mt.albedo_color = col
	mt.emission_enabled = true
	mt.emission = col
	mt.emission_energy_multiplier = 1.6
	_feed_led.material_override = mt


## What you can find in the quiet opening is above; this is the gates
## What keeps you going in and out of the house (Ethan, 2026-12-10): the
## garage is shut (key on a nail in the cellar), the barn is chained (cutters
## from the garage pegboard), the greenhouse ring needs digging (a spade from
## the eaves storage). Tools are never used up, so none of this can strand you.
func _build_gates() -> void:
	# --- the garage: its house door is padlocked until the garage key (the car
	# door on the drive side is rusted shut)
	var gd: Dictionary = info.doors["garage_in"]
	_garage_door = gd.node
	Props.box(_garage_door, Vector3(0.1, 0.12, 0.07), Vector3(0.3, -0.05, 0.05), Props.mat("brass"))
	Props.box(_garage_door, Vector3(0.12, 0.06, 0.07), Vector3(0.3, 0.05, 0.05), Props.mat("steel"))
	# the car door onto the drive: a chain through its handle and round the track, padlocked
	var ru: Node3D = info.doors["rollup"].node
	_rollup_chain = [
		Props.box(ru, Vector3(1.6, 0.07, 0.07), Vector3(-0.2, -1.15, -0.1), Props.mat("steel")),
		Props.box(ru, Vector3(0.07, 0.9, 0.07), Vector3(-1.0, -0.7, -0.1), Props.mat("steel")),
		Props.box(ru, Vector3(0.1, 0.16, 0.08), Vector3(0.6, -1.15, -0.1), Props.mat("brass")),
		Props.box(ru, Vector3(0.3, 0.05, 0.05), Vector3(0.4, -1.0, -0.1), Props.mat("steel"), Vector3(0, 0, 0.5))]
	_glint("rollup_door", Vector3(9.6, 0.25, -1.3))
	for iy in [0.7, 1.4]:
		_inter("garage_door", Vector3(5.5, iy, -4.2), "The garage door", 2.3)
	_glint("garage_door", Vector3(5.6, 1.05, -3.8))
	# --- the barn: two leaves on a chain, the opening x -1.6..1.6, z -22
	var block := Props.collider(world, Vector3(3.2, 4.9, 0.3), Vector3(0, 2.45, -46.0))
	_barn_block = block
	for s in [-1.0, 1.0]:
		var piv := Node3D.new()
		world.add_child(piv)
		piv.position = Vector3(s * 1.6, 0.0, -45.84)
		Props.box(piv, Vector3(1.6, 4.9, 0.1), Vector3(-s * 0.8, 2.45, 0), Props.mat("barn"))
		# a bar across the top and bottom and a Z brace, like a real barn door
		Props.box(piv, Vector3(1.5, 0.14, 0.05), Vector3(-s * 0.8, 0.5, 0.07), Props.mat("wood_dark"))
		Props.box(piv, Vector3(1.5, 0.14, 0.05), Vector3(-s * 0.8, 4.4, 0.07), Props.mat("wood_dark"))
		Props.box(piv, Vector3(0.14, 5.4, 0.05), Vector3(-s * 0.8, 2.45, 0.075), Props.mat("wood_dark"), Vector3(0, 0, -s * 0.28))
		Props.box(piv, Vector3(0.06, 0.4, 0.06), Vector3(-s * 0.1, 1.3, 0.09), Props.mat("steel"))
		_barn_leaves.append(piv)
	_barn_leaves.append(Props.box(world, Vector3(0.7, 0.07, 0.07), Vector3(0, 1.3, -45.74), Props.mat("steel")))
	_barn_leaves.append(Props.box(world, Vector3(0.1, 0.14, 0.07), Vector3(0, 1.2, -45.72), Props.mat("brass")))
	for iy in [0.8, 1.7, 2.6]:
		for ix in [-1.8, 0.0, 1.8]:
			_inter("barn_door", Vector3(ix, iy, -45.4), "The barn doors", 2.4)
	_glint("barn_door", Vector3(0, 1.12, -45.88))
	# --- the garage key, in Walt's lockbox on Orla's dresser (4-digit dial)
	var up: float = Farm.UP
	_key_nail = Node3D.new()
	world.add_child(_key_nail)
	_key_nail.position = Vector3(-1.85, up + 1.01, -7.35)
	Props.box(_key_nail, Vector3(0.3, 0.2, 0.32), Vector3(0, 0.1, 0), Props.mat("steel"))
	_safe_lid = Node3D.new()
	_key_nail.add_child(_safe_lid)
	_safe_lid.position = Vector3(0.15, 0.2, 0)
	Props.box(_safe_lid, Vector3(0.3, 0.02, 0.32), Vector3(-0.15, 0.01, 0), Props.mat("steel"))
	_safe = SafeDial.make(world, _key_nail.position + Vector3(-0.15, 0.11, 0), Vector3(-1, 0, 0), 0.05, SAFE_CODE, Props.mat("brass"))
	_safe.noise = c.hands.noise
	# the quiet opening: nothing is solvable beforehand (Ethan, 2026-12-16), so the
	# dial reads no code until the startle (unlock_safe)
	if Ch1Calm.gating:
		_safe.code = [-1, -1, -1, -1]
	_safe.on_open = _open_safe
	_safe.on_grab = func(): if not f.get("garage_key", false): c.ui.say("Four-digit lock.", 5.0)
	_glint("safe", _key_nail.position + Vector3(-0.15, 0.2, 0))
	# the code, pencilled in the kitchen calendar's margin (a different floor)
	_inter("calendar", Vector3(-5.4, 1.5, -9.2), "The calendar", 1.6)
	_glint("calendar", Vector3(-5.86, 1.5, -9.2))
	# --- the spade, leaning in the eaves storage, up the back stair
	_spade = Node3D.new()
	world.add_child(_spade)
	_spade.position = Vector3(5.75, up, -13.6)
	_spade.rotation.z = 0.12
	Cc0.thing(_spade, "spade", Vector3(0.24, 1.43, 0.07), Vector3(0, 0.715, 0), Vector3(0, PI * 0.5, 0))
	_inter("spade", Vector3(5.3, up + 0.9, -13.6), "A spade against the wall", 1.7)
	_glint("spade", Vector3(5.72, up + 0.22, -13.6))


func open_all() -> void:
	_open_garage(true)
	_open_barn(true)


func unlock_safe() -> void:
	if _safe != null:
		_safe.code = SAFE_CODE.duplicate()


func _open_safe() -> void:
	f.garage_key = true
	_drop("safe")
	var tw := create_tween()
	tw.tween_property(_safe_lid, "rotation:z", -1.7, 0.6)
	c._play(c.snd.click, -4.0)
	c._give("garage_key", "Brass key", "item", "A brass key on a loop of string, the tag worn blank.")
	c.batteries += 2
	c._battery_item()
	c.ui.say("A key on a string, two batteries.", 4.0)


func _open_garage(quiet := false) -> void:
	f.open_garage = true
	_drop("garage_door")
	if quiet:
		c._open_door_quiet("garage_in")
		return
	c.player.made_sound.emit(_garage_door.global_position, 14.0, "bang")
	c._open_door("garage_in")


## The car door onto the drive: heaved up by hand from inside, and loud.
func _open_rollup(quiet := false) -> void:
	f.open_rollup = true
	_drop("rollup_door")
	var d: Dictionary = c.info.doors["rollup"]
	d.body.queue_free()
	for ch in _rollup_chain:
		if is_instance_valid(ch):
			ch.queue_free()
	_rollup_chain.clear()
	if quiet:
		d.node.position.y += 2.6
		return
	HandSfx.play(c, "chain_cut", d.node.global_position + Vector3(0, 1.0, 0), -2.0, 1.0, 5.0)
	c._play(c.snd.creak, -1.0, d.node.global_position)   # the door heaved up on its rollers
	c.player.made_sound.emit(d.node.global_position, 30.0, "bang")
	create_tween().tween_property(d.node, "position:y", d.node.position.y + 2.6, 2.2).set_trans(Tween.TRANS_SINE)


func _open_barn(quiet := false) -> void:
	f.open_barn = true
	_drop("barn_door")
	if is_instance_valid(_barn_block):
		_barn_block.queue_free()
	for k in [2, 3]:
		if is_instance_valid(_barn_leaves[k]):
			_barn_leaves[k].queue_free()
	var sw := [-3.0, 3.0]   # folded back flat against the wall
	if quiet:
		_barn_leaves[0].rotation.y = sw[0]
		_barn_leaves[1].rotation.y = sw[1]
		return
	HandSfx.play(c, "chain_cut", Vector3(0, 1.0, -46.0), -2.0, 1.0, 5.0)
	c._play(c.snd.creak, 0.0, Vector3(0, 1.5, -46.0))   # the leaves swinging back
	c.player.made_sound.emit(Vector3(0, 1.0, -46.0), 16.0, "bang")
	var tw := create_tween().set_parallel()
	tw.tween_property(_barn_leaves[0], "rotation:y", sw[0], 1.4)
	tw.tween_property(_barn_leaves[1], "rotation:y", sw[1], 1.4)


## The bonnet: lift it and the engine is bare, two plugs black and cracked.
## (Ethan 2026-12-17.) The model's own bonnet is part of its body, so the lifted
## one is a panel propped over it with the block showing underneath.
var _hood: Node3D
var _hood_panel: Node3D


func _build_hood() -> void:
	if not info.has("car"):
		return
	var car: Node3D = info.car.node
	var paint := Props.mat("car")
	var dark := Props.mat("black")
	var metal := Props.mat("steel")
	_hood = Node3D.new()
	car.add_child(_hood)
	_hood.visible = false
	# the engine block, a cylinder head with four plugs, two of them burnt
	Props.box(_hood, Vector3(0.62, 0.26, 0.7), Vector3(0, 0.86, 1.45), dark)
	Props.box(_hood, Vector3(0.5, 0.08, 0.6), Vector3(0, 1.04, 1.45), metal)
	for i in 4:
		var x := -0.2 + i * 0.133
		var plug := Props.cyl(_hood, 0.012, 0.012, 0.07, Vector3(x, 1.12, 1.45), metal if i % 2 == 0 else dark, 6)
	# the panel, hinged at the scuttle and propped up
	_hood_panel = Node3D.new()
	_hood.add_child(_hood_panel)
	_hood_panel.position = Vector3(0, 0.95, 0.6)
	Props.box(_hood_panel, Vector3(1.4, 0.03, 1.5), Vector3(0, 0, 0.75), paint)
	_hood_panel.rotation.x = -1.15
	_inter("car_hood", car.global_position + car.global_transform.basis.z * 2.1 + Vector3(0, 0.9, 0), "Lift the hood", 1.7)


func _hood_use() -> void:
	if not f.get("hood_open", false):
		f.hood_open = true
		_hood.visible = true
		_hood_panel.rotation.x = 0.0
		create_tween().tween_property(_hood_panel, "rotation:x", -1.15, 0.8).set_trans(Tween.TRANS_SINE)
		c._play(c.snd.creak, -4.0, _hood.global_position)
	c.ui.say("Two of the plugs are burnt black and cracked. It needs new spark plugs, and petrol.", 6.0)


## Your car won't start: no petrol, a fouled plug. The same fuel can and
## spark plug the generator wants. Having both in your pockets and pressing E
## twice is the whole repair, so there is no half-fixed car and nothing the
## generator needs can be stranded in it. Tools are never used up either.
func _car() -> void:
	var fuel: bool = c.has("fuel_can")
	var plug: bool = c.has("spark_plug")
	if fuel and plug:
		if _car_arm > 0.0:
			_leave()
		else:
			_car_arm = 9.0
			if not f.get("gate_open", false):
				_car_arm = 0.0
				c.ui.say("Petrol, and a plug. It would start. The gate is shut behind you.", 5.0)
				return
			c.ui.say("Petrol, and a plug. It would start.\n\nCasey is still in there. Press E again to go.", 6.0)
		return
	_car_arm = 0.0
	var gone := []
	if f.get("fueled", false):
		gone.append("the petrol")
	if f.get("plugged", false):
		gone.append("the plug")
	if not f.get("car_tried", false):
		f.car_tried = true
		c._play(c.snd.tick, -4.0, c.info.car.node.global_position)
		c.ui.say("No fuel. Plug fouled.", 6.0)
	elif not gone.is_empty():
		c.ui.say("Still dead. Used up: " + ", ".join(gone) + ".", 4.0)
	else:
		var need := []
		if not fuel:
			need.append("petrol")
		if not plug:
			need.append("a spark plug")
		c.ui.say("Needs " + " and ".join(need) + ".", 3.5)


## The early way out: through the gate. Casey stays.
## The generator carries the gate's feed too: the keypad wakes and the leaves
## swing open, slow and loud. The way out to the road, and the car.
func _open_gate(quiet := false) -> void:
	if f.get("gate_open", false) and not quiet:
		return
	f.gate_open = true
	info.keypad_led.visible = true
	var col := Color(0.3, 1.0, 0.4)
	(info.keypad_led as OmniLight3D).light_color = col
	var tw := create_tween().set_parallel(true)
	for side in ["gate_l", "gate_r"]:
		var g: Dictionary = info[side]
		if quiet:
			g.node.rotation.y = g.side * -1.45
		else:
			tw.tween_property(g.node, "rotation:y", g.side * -1.45, 6.0).set_trans(Tween.TRANS_SINE)
	if not quiet:
		c._play(c.snd.click, -2.0)
		c._gate_audio.stream = c.snd.drone
		c._gate_audio.play()
		get_tree().create_timer(6.0).timeout.connect(func(): c._gate_audio.stop())
		c.player.made_sound.emit(info.gate_pos, 40.0, "bang")
		c.ui.say("The gate is opening.", 4.0)


func _leave() -> void:
	if f.get("ending", "") != "":
		return
	f.ending = "car"
	if c.hunt != null:
		c.hunt.stand_down()
	c.items = c.items.filter(func(it): return it.id != "fuel_can" and it.id != "spark_plug")
	c.player.enabled = false
	c.ui.say("", 5.0)
	var eng := AudioStreamPlayer3D.new()
	eng.unit_size = 10.0
	eng.volume_db = -18.0   # the truck pulling away: a little more than the drive in, still under the night
	eng.stream = Sfx.recorded_loop("run", _engine(), "truck")
	add_child(eng)
	eng.global_position = c.info.car.node.global_position
	eng.play()
	record()
	var tw := create_tween()
	tw.tween_interval(4.5)
	tw.tween_callback(func(): c._play(c.snd.get("thud", c.snd.knock), 6.0, c.info.gate_pos))
	tw.tween_property(c.ui.fade, "color:a", 1.0, 1.2)
	tw.tween_callback(func(): c.ui.title_card("Left her", "Out through the gate, and the road, and the morning.\nCasey is still in there.\n\nThanks for playing the demo. Wishlist Still Life on Steam.", 9.0))
	tw.tween_interval(10.0)
	tw.tween_callback(func():
		get_tree().set_meta("boot_scene", "res://chapter1.tscn")
		get_tree().change_scene_to_file("res://boot.tscn"))


## The gear's in: the clock strikes, far too loud, and the case unlocks.
func _wound() -> void:
	if f.get("wound", false):
		return
	f.wound = true
	_light_t = randf_range(110.0, 150.0)
	c._play(c.snd.ring, 4.0, Vector3(-0.8, 1.5, -1.2))
	c.player.made_sound.emit(Vector3(-0.8, 1.5, -1.2), 30.0, "bang")
	c.ui.say("Case open.", 5.0)
	_case_open()


# the cellar key: a brass key that falls out of the clock case, clinks on the
# boards and lies there (a glint in the torch). You pick it up by hand.
var _key: Node3D
var _case: Node3D


func _make_key() -> Node3D:
	var k := Node3D.new()
	var brass := Props.mat("brass")
	Props.cyl(k, 0.022, 0.022, 0.008, Vector3(0, 0, 0.06), brass, 10).rotation.x = PI * 0.5   # the bow
	Props.box(k, Vector3(0.008, 0.008, 0.11), Vector3(0, 0, -0.01), brass)                    # shaft
	Props.box(k, Vector3(0.008, 0.02, 0.014), Vector3(0, -0.012, -0.055), brass)             # teeth
	Props.box(k, Vector3(0.008, 0.014, 0.012), Vector3(0, -0.01, -0.035), brass)
	k.scale = Vector3.ONE * 2.2
	world.add_child(k)
	return k


## The cellar key hangs behind the clock case's glass from the start (a
## glint, out of reach). Winding the clock swings the case open.
func _build_clock_case() -> void:
	_case = Node3D.new()
	world.add_child(_case)
	_case.position = Vector3(-0.665, 0.95, -1.34)
	Props.box(_case, Vector3(0.012, 0.72, 0.28), Vector3(0, 0, 0.13), Props.mat("glass"))
	for sy in [-1.0, 1.0]:
		Props.box(_case, Vector3(0.02, 0.03, 0.3), Vector3(0, sy * 0.36, 0.13), Props.mat("wood_dark"))
	for sz in [0.0, 0.27]:
		Props.box(_case, Vector3(0.02, 0.72, 0.03), Vector3(0, 0, sz), Props.mat("wood_dark"))
	Props.box(_case, Vector3(0.024, 0.05, 0.025), Vector3(0, 0, 0.255), Props.mat("brass"))   # the little lock
	_key = _make_key()
	_key.position = Vector3(-0.654, 1.0, -1.2)
	_key.rotation = Vector3(PI * 0.5, 0, 0)
	_inter("clock_key", Vector3(-0.72, 0.98, -1.2), "A key behind glass", 1.6)
	_glint("clock_key", Vector3(-0.67, 1.0, -1.2))


func _case_open(quiet := false) -> void:
	if _case == null:
		return
	f.case_open = true
	if quiet:
		_case.rotation.y = 1.9
		return
	HandSfx.play(c, "clink", Vector3(-0.66, 0.95, -1.2), 2.0, 0.8, 5.0)
	create_tween().tween_property(_case, "rotation:y", 1.9, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## The winch's crank: each turn lets the loft ladder down a little, and
## every clack of the ratchet carries across the yard.
func _make_winch() -> void:
	# Ethan 2026-12-10: slow and very loud, so you're committed and exposed.
	# Eight full turns (was four), every clack a gunshot across the yard
	# (48 m, was 28), the rungs groan as they come down, and the ladder
	# hits the boards hard. Even E (fast) takes 1 s a turn.
	_winch = CrankWheel.make(world, Vector3(2.21, 0.3, -51.6), Vector3(1, 0, 0), 0.12, 8.0, "the winch", Props.mat("steel"))
	_winch.noise = c.hands.noise
	_winch.click_reach = 48.0
	_winch.clack_sfx = "slam"
	_winch.clack_db = 4.0
	_winch.clack_pitch = 0.55
	_winch.quick_pace = 1.0
	_winch.on_clack = func(n: int):
		if n % 2 == 0 and not f.get("ladder_down", false):
			HandSfx.play(_ladder, "clink", _ladder.global_position, -2.0, 0.5, 7.0)
			c.player.made_sound.emit(_ladder.global_position, 30.0, "bang")
	_winch.on_turn = func(p: float):
		if not f.get("ladder_down", false):
			_ladder.position.y = 2.75 * (1.0 - p)
	_winch.on_done = func():
		if not f.get("ladder_down", false):
			f.ladder_down = true
			_ladder_down(false)
			HandSfx.play(_ladder, "slam", Vector3(2.9, 0.3, -51.85), 6.0, 0.6, 10.0)
			c.player.made_sound.emit(Vector3(2.9, 0.3, -51.85), 55.0, "bang")
			c.player.nudge_to(Vector3(2.9, 1.2, -51.85), 0.8)
			c.ui.say("", 3.0)


## Taking the cutters off Walt's pegboard wakes the truck: it turns over by
## itself, the lamps blaze, the horn jams on. See TruckEvent.
func _truck_event() -> void:
	if f.get("truck_went", false):
		return
	f.truck_went = true
	var truck := world.find_child("Truck", true, false) as Node3D
	if truck == null:
		return
	await c.get_tree().create_timer(2.4).timeout
	var te := TruckEvent.start(truck)
	te.noise.connect(func(pos: Vector3, reach: float, kind: String): c.player.made_sound.emit(pos, reach, kind))


func _grille_out() -> void:
	if _grille != null:
		_grille.queue_free()
		_grille = null
	_drop("crawl_grille")


func _inter(id: String, pos: Vector3, prompt: String, r := 1.8) -> void:
	info.inter.append({"id": id, "pos": pos, "r": r, "prompt": prompt})


## A glint that shows only in the torch beam, so the torch earns its keep
## and a first-time player's eye is drawn to the thing to use.
func _glint(id: String, pos: Vector3) -> void:
	var g := Glint.attach(world)
	g.global_position = pos
	_glints[id] = g


func _drop(id: String) -> void:
	if _glints.has(id):
		_glints[id].on = false
	info.inter = info.inter.filter(func(it): return it.id != id)


## The farm's greybox piece at `pos` (it never kept a name for it).
func _node_at(pos: Vector3) -> Node3D:
	for n in world.get_children():
		if n is Node3D and (n as Node3D).global_position.distance_to(pos) < 0.05:
			return n
	return null


func _prop_near(kind: String, pos: Vector3) -> Node3D:
	for n in world.get_children():
		if n is Node3D and n.get_meta("prop", "") == kind and (n as Node3D).global_position.distance_to(pos) < 0.3:
			return n
	return null


func _chair(p: Vector3, yaw: float) -> Node3D:
	var n := Node3D.new()
	world.add_child(n)
	n.position = p
	n.rotation.y = yaw
	var w: Material = Props.mat("wood")
	Props.box(n, Vector3(0.42, 0.05, 0.42), Vector3(0, 0.45, 0), w)
	Props.box(n, Vector3(0.42, 0.5, 0.05), Vector3(0, 0.72, -0.19), w)
	for lx in [-0.18, 0.18]:
		for lz in [-0.18, 0.18]:
			Props.box(n, Vector3(0.04, 0.45, 0.04), Vector3(lx, 0.225, lz), w)
	Props.collider(n, Vector3(0.44, 0.9, 0.44), Vector3(0, 0.45, 0))
	return n


## Show or hide a piece of furniture, collision and all.
func _set_there(n: Node3D, on: bool) -> void:
	n.visible = on
	var stack: Array = [n]
	while not stack.is_empty():
		var k: Node = stack.pop_back()
		if k is CollisionObject3D:
			(k as CollisionObject3D).process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
			for s in k.get_children():
				if s is CollisionShape3D:
					(s as CollisionShape3D).disabled = not on
		stack.append_array(k.get_children())


## A tool's painted outline on a drawer front (white paint, roughly the shape).
func _outline(d: Node3D, i: int) -> void:
	var paint: Material = Props.mat("white")
	var holder := Node3D.new()
	d.add_child(holder)
	# the drawer's front faces -x; its local front is at -z (PhysDrawer)
	holder.position = Vector3(0, 0, 0.012)
	match i:
		0:  # saw: a long blade and a handle
			Props.box(holder, Vector3(0.36, 0.06, 0.004), Vector3(0.05, 0, 0), paint, Vector3(0, 0, 0.12))
			Props.box(holder, Vector3(0.1, 0.09, 0.004), Vector3(-0.18, -0.02, 0), paint)
		1:  # hand drill: a crank wheel and a long shank
			Props.cyl(holder, 0.05, 0.05, 0.004, Vector3(0.0, 0.02, 0), paint, 12).rotation.x = PI * 0.5
			Props.box(holder, Vector3(0.3, 0.025, 0.004), Vector3(0.0, -0.02, 0), paint)
		2:  # wrench
			Props.box(holder, Vector3(0.3, 0.035, 0.004), Vector3(0, 0, 0), paint, Vector3(0, 0, 0.3))
			Props.cyl(holder, 0.045, 0.045, 0.004, Vector3(0.15, 0.045, 0), paint, 8).rotation.x = PI * 0.5
		3:  # plane: a block with a knob
			Props.box(holder, Vector3(0.26, 0.07, 0.004), Vector3(0, -0.01, 0), paint)
			Props.cyl(holder, 0.025, 0.025, 0.004, Vector3(-0.08, 0.05, 0), paint, 8).rotation.x = PI * 0.5


## Photographs this file adds to the chapter's bake.
func shots() -> Array:
	return [
		{"id": "polaroid_gh", "caption": "\"Greenhouse. Day 7.\"", "eye": Vector3(-8.0, 1.5, -7.6),
			"look": Vector3(-12.5, 0.6, -8.0), "hide": [_moved_plant] if _moved_plant else [], "show": [_ghost_plant], "sepia": false,
			"daylight": Vector3(-12.0, 3.2, -6.5)},
		{"id": "polaroid_last", "caption": "(nothing written)", "eye": Vector3(-1.9, 0.75, -1.3),
			"look": Vector3(-3.6, 0.6, -3.0), "hide": [], "show": [], "sepia": false},
	]


# ------------------------------------------------------------ the loop

func _process(delta: float) -> void:
	_car_arm = maxf(0.0, _car_arm - delta)
	if c == null or c.player == null:
		return
	var p: Vector3 = c.player.global_position
	_tick_glints(delta)
	_tick_cut(delta, p)
	_tick_light(delta, p)
	_tick_phone(delta, p)
	_tick_doubt(delta, p)
	# Casey's greenhouse Polaroid, held up from where she stood: the pot
	if c.ui.holding == "polaroid_gh" and not f.get("lined_up_gh", false):
		if c.player.camera.global_position.distance_to(c.photos.polaroid_gh.eye) < 0.9:
			f.lined_up_gh = true
			c.ui.say("The big pot is out of place.", 6.0)


## The power cut comes from reading the bureau envelopes; if you never do,
## it comes anyway: the first time you go upstairs, or after a few minutes.
var _gl_t := 0.0
var _rain_t := 0.0

## Glints go out once their thing is done; the storm breaks some time after
## it got loose (Ethan: full rain for the last stretch, when it roams).
func _tick_glints(delta: float) -> void:
	if f.get("reveal_done", false) and not f.get("rain_due", false):
		_rain_t += delta
		if _rain_t > 25.0:
			f.rain_due = true
	_gl_t -= delta
	if _gl_t > 0.0 or _glints.is_empty():
		return
	_gl_t = 0.5
	if f.get("calm", false) and not f.get("startled", false):
		for id in _glints:
			_glints[id].on = false
		return
	var done := {
		"casey_desk": c.has("polaroid_gh"), "sitter_letter": c.has("sitter_1987"),
		"winch": f.get("ladder_down", false), "pegboard": c.has("bolt_cutters"),
		"gh_ring": f.get("tin", false), "albums": c.has("album_1966"),
		"generator": f.get("gen_on", false), "panel": f.get("steel_open", false)}
	for id in done:
		if _glints.has(id):
			_glints[id].on = not done[id]


func _tick_cut(delta: float, p: Vector3) -> void:
	if f.get("power_cut", false):
		return
	if f.get("calm", false):
		# Ethan (2026-12-14): a long quiet first. The storm startles you only
		# once you've lived in the house a while with the lights on.
		if not f.get("startled", false):
			if calm.tick(delta, p):
				startle()
			_pre_t = maxf(0.0, calm.indoors_time() - 70.0)
			_tick_house(p)
		return
	if not f.get("gate_closed", false):
		return
	# older saves: the lights go at a scripted moment in the first exploration
	_gate_t += delta
	if c._indoors():
		_pre_t += delta
		_tick_house(p)
	if (p.y > 2.0 and _pre_t > 10.0) or _pre_t > 40.0 or _gate_t > 70.0:
		_storm_cut()


## The startle: thunder, a slam overhead, one flicker. Then the gate shuts
## and, a few seconds on, the power goes. From here the puzzles are live.
## Dev/tests call it directly (`startle(true)` skips the waits).
func startle(instant := false) -> void:
	if f.get("startled", false):
		return
	f.startled = true
	calm.release()
	unlock_safe()
	if instant:
		c._close_gate()
		_storm_cut()
		return
	calm.fakeout()
	if c.rain != null:
		c.rain.strike()
	c._play(c.snd.board, -2.0, Vector3(0.0, Farm.UP + 1.0, -6.0))
	var tw := c.create_tween()
	tw.tween_interval(2.0)
	tw.tween_callback(func(): c._play(c.snd.knock, 0.0, Vector3(0.0, 1.2, -1.0)))
	tw.tween_interval(1.5)
	tw.tween_callback(c._close_gate)
	tw.tween_interval(5.0)
	tw.tween_callback(_storm_cut)


## The quiet before the cut (Ethan, 2026-12-11): a few ordinary old-house
## sounds, soft and spread out, so the cut lands harder. [indoors secs,
## sound, dB, where]. Nothing here is the creature; it is only the house.
const HOUSE_SOUNDS := [
	[6.0, "tick", -14.0, Vector3(0.0, 1.6, -3.5)],       # the hall clock, once
	[13.0, "knock", -20.0, Vector3(-4.0, 1.0, -10.0)],    # a pipe, far off in the kitchen
	[21.0, "board", -16.0, Vector3(0.0, 3.2, -6.0)],      # a board settling overhead
	[29.0, "creak", -18.0, Vector3(0.0, 1.2, -5.0)],      # the front door shifting in its frame
	[36.0, "tick", -12.0, Vector3(0.0, 1.6, -3.5)],       # the clock again, then nothing
]
var _house_i := 0


## The dread-only stretch (Ethan, 2026-12-16, after Puppet Combo pacing research): once
## the power is out and until the creature shows itself, the house only makes
## ordinary sounds, spread over ~4 minutes. Nothing here is the creature. [seconds since
## the cut, sound, dB, where], each played only if the spot is 7+ m from you.
const DREAD_SOUNDS := [
	[28.0, "board", -17.0, Vector3(-3.0, 3.2, -9.0)],     # a step overhead, then none
	[66.0, "knock", -21.0, Vector3(3.0, 1.0, -13.0)],     # something small knocked in the kitchen
	[104.0, "creak", -19.0, Vector3(0.0, 1.2, -5.0)],     # the front door in its frame
	[148.0, "board", -15.0, Vector3(2.0, 3.2, -4.0)],     # overhead again, nearer the stairs
	[190.0, "tick", -13.0, Vector3(0.0, 1.6, -3.5)],      # the clock: one tick, as if it had thought about it
	[232.0, "creak", -17.0, Vector3(-4.0, 0.5, -10.0)],   # a cellar-door sound, then nothing
]
var _dread_i := 0


func _tick_dread(p: Vector3) -> void:
	if _dread_i >= DREAD_SOUNDS.size() or f.get("reveal_done", false):
		return
	var h: Array = DREAD_SOUNDS[_dread_i]
	if _cut_t < h[0]:
		return
	_dread_i += 1
	var at: Vector3 = h[3]
	if p.distance_to(at) >= 7.0 and c.snd.has(h[1]):
		c._play(c.snd[h[1]], h[2], at)


func _tick_house(p: Vector3) -> void:
	if _house_i >= HOUSE_SOUNDS.size():
		return
	var h: Array = HOUSE_SOUNDS[_house_i]
	if _pre_t < h[0]:
		return
	_house_i += 1
	if c.snd.has(h[1]):
		c._play(c.snd[h[1]], h[2], h[3])


func _storm_cut() -> void:
	if f.get("power_cut", false):
		return
	if c.rain != null:
		c.rain.strike()
	c._power_cut()


func _ground(p: Vector3) -> bool:
	return p.y > -0.5 and p.y < 2.0 and p.x > -6.0 and p.x < 6.0 and p.z > -17.2 and p.z < 0.0


## The phone: dead since the power went, it rings once you're back
## downstairs. Answered, it's only ticking, and the receiver stays off the
## hook ticking until the clock's wound; then the ticking stops mid-tick and
## the line gives the off-hook tone.
func _tick_phone(delta: float, p: Vector3) -> void:
	if not f.get("power_cut", false) or f.get("phone_answered", false):
		return
	if _ring_t < 0.0:
		# Ethan 2026-12-12: it rang while he was elsewhere and he never heard it.
		# Ring a few seconds after the cut, wherever you are.
		_ring_t = 3.0
		return
	if not _ring.playing:
		_ring_t -= delta
		if _ring_t <= 0.0:
			_ring.play()
			_ringing = 0.0
			if not f.get("rang", false):
				f.rang = true
				if _ground(p) and p.distance_to(_ring.global_position) < 11.0:
					c.player.nudge_to(_ring.global_position)
				c.ui.say("", 4.0)
		return
	_ringing += delta
	if _ringing > 30.0:
		_ring.stop()
		_ring_t = 8.0


func _tick_doubt(delta: float, p: Vector3) -> void:
	_doubt_t += delta
	var room: String = c._room_id()
	# a second coat rack in the hall: a few minutes in, while you're not in
	# the hall to see it arrive
	if not f.get("rack2", false) and f.get("gate_closed", false) and _doubt_t > 150.0 and room != "hall" and room != "":
		f.rack2 = true
		_set_there(_rack2, true)
	# the eighth chair: after the power cut, while you're out of the room
	if not f.get("chair8", false) and f.get("power_cut", false) and room != "dining" and not f.get("reveal_done", false):
		f.chair8 = true
		_set_there(_chair8, true)
	# ... and gone again once it has shown itself
	if f.get("chair8", false) and f.get("reveal_done", false) and not f.get("chair8_gone", false) and room != "dining":
		f.chair8_gone = true
		_set_there(_chair8, false)
	# the second tall lamp, by the living room door: once you've gone up
	# after the power cut. That's it.
	if f.get("power_cut", false):
		_cut_t += delta
		_tick_dread(p)
	if not f.get("lamp_placed", false) and f.get("power_cut", false) and (f.get("phone_answered", false) or _ringing >= 29.0):
		f.lamp_placed = true
		_place_lamp()
	if reveal != null:
		_since_lamp += delta
		# a second fake-out (Ethan, 2026-12-16): once you've the cellar key, the
		# tall lamp in the hall starts to come apart the next time you pass through
		if f.get("key_taken", false) and not reveal.started() and room == "hall":
			reveal.start(0.6)
		# no chime yet: it doesn't wait for ever. Once you've passed it a few
		# times it goes when you turn your back on it in the hall.
		# after the glimpse in the window it knows you know: the next time you
		# turn your back on the hall lamp it moves
		if false:
			var to: Vector3 = reveal.body.global_position - p
			if to.length() < 6.0 and c.player.forward().dot(to.normalized()) < -0.3:
				reveal.start()


## The hall's second lamp goes while your eyes are on the clock.
func _lamp_vanish() -> void:
	if reveal != null and not f.get("lamp_vanished", false):
		f.lamp_vanished = true
		reveal.vanish()
		reveal = null


## Some time after the clock is wound a light comes on in the sitting room
## (Ch1Light). It waits for you to walk in.
func _tick_light(delta: float, p: Vector3) -> void:
	if not f.get("power_cut", false) or f.get("light_on", false):
		return
	if _light_t < 0.0:
		# a few minutes after the cut, a light shows somewhere in the house
		_light_t = randf_range(170.0, 230.0)
	_light_t -= delta
	if _light_t > 0.0 or c._room_id() == "living":
		return
	_place_light(p.distance_to(Ch1Light.LAMP_AT) < 40.0 and c._room_id() == "")


func _place_light(announce := false) -> void:
	f.light_on = true
	light = Ch1Light.new()
	add_child(light)
	light.setup(c, announce)
	light.handed_over.connect(func():
		f.reveal_done = true
		light = null)


func _place_lamp() -> void:
	var r = load("res://scripts/ch1_reveal.gd").new()
	add_child(r)
	r.setup(c, Vector3(-0.82, 0.0, -3.95))
	r.done.connect(func(): reveal = null)
	reveal = r


# ------------------------------------------------------------ using things

## Interactions are found by distance and where you look, with no wall test,
## so a few things must only count from the side you're meant to be on: the
## coal room and the crawlspace both touch the cellar's walls and are open
## without the cellar key. Chapter._find_focus skips what this says is blocked.
const CELLAR_ONLY := ["generator", "panel", "breaker", "farm_map", "steel_door"]

func blocked(id: String) -> bool:
	var p: Vector3 = c.player.global_position
	# the quiet opening: nothing in the house asks to be solved yet
	if f.get("calm", false) and not f.get("startled", false) and id in Ch1Calm.PRE_BLOCK:
		return true
	if id in CELLAR_ONLY:
		return not (p.y < -0.4 and p.z > -12.0 and p.x > -1.25)
	if id == "crawl_hole":
		return not (p.y < -1.8 and p.x > Farm.CRAWL[2] - 0.05)
	if id == "crawl_hole_down":
		return not f.get("grille_out", false) or not (p.y > -1.5 and p.x < Farm.CRAWL[2] + 0.1)
	return false


## Chapter._use asks this first; true when it was ours.
func use(id: String) -> bool:
	if calm != null and calm.is_switch(id):
		return calm.use(id)
	var cut: bool = f.get("power_cut", false)
	# quiet opening: the locked doors show their lock but never open yet
	if id in Ch1Calm.SHOW_LOCKED and f.get("calm", false) and not f.get("startled", false):
		c.ui.say("Chained." if id == "barn_door" else "Padlocked.", 4.0)
		return true
	match id:
		"phone":
			if _ring.playing:
				_ring.stop()
				f.phone_answered = true
				c._play(c.snd.tick, -4.0)
				c.ui.say("", 6.0)
				c.player.made_sound.emit(c.player.global_position, 4.0, "voice")
			elif f.get("phone_answered", false):
				if f.get("wound", false):
					c._play(c.snd.dial, -10.0)
					c.ui.say("", 4.5)
				else:
					c._play(c.snd.tick, -6.0)
					c.ui.say("", 4.0)
			elif cut:
				c.ui.say("Dead.")
			else:
				c._play(c.snd.dial, -8.0)
				c.ui.say("")
			return true
		"hall_sketch":
			c._give("hall_sketch", "Pencilled farm plan", "note")
			c._read("hall_sketch")
			return true
		"casey_arrow":
			f.casey_arrow = true
			c.ui.say("A pencil C, and an arrow pointing down.", 5.0)
			return true
		"farm_map":
			c._give("farm_map", "Walt's map", "note")
			c._read("farm_map")
			return true
		"calendar":
			c.ui.say("4 7 1 9.", 4.0)
			return true
		"rollup_door":
			if c.held("bolt_cutters"):
				_open_rollup()
				c.ui.say("Snip. The chain drops, and you heave the door up on its rollers, shrieking. The drive is right there.", 5.0)
			else:
				c.ui.say("Chained shut from inside, a padlock the size of your fist. Walt's tools might help.", 4.0)
			return true
		"garage_door":
			if c.held("garage_key"):
				_open_garage()
				c.ui.say("Open.", 4.0)
			else:
				c.ui.say("Padlocked.", 4.0)
			return true
		"barn_door":
			if c.held("bolt_cutters"):
				_open_barn()
				c.ui.say("Chain cut.", 4.5)
			else:
				c.ui.say("Chained.", 6.0)
			return true
		"spade":
			c._give("shovel", "Spade", "item", "A spade, the blade worn bright. Earth dried on it.")
			f.spade_taken = true
			_drop("spade")
			_spade.visible = false
			c.ui.say("Spade.", 3.5)
			return true
		"keypad", "gate":
			if f.get("gen_on", false) and f.get("gate_closed", false):
				_open_gate()
				return true
			return false
		"car_hood":
			_hood_use()
			return true
		"car":
			if not f.get("gate_closed", false):
				return false
			_car()
			return true
		"crawl_grille":
			c.ui.say("Stuck.", 4.0)
			return true
		"crawl_hole":
			if not f.get("grille_out", false):
				f.grille_out = true
				_grille_out()
				c._play(c.snd.knock, 2.0, Vector3(Farm.CRAWL[2], Farm.CRAWL_Y + 0.4, Farm.HOLE_Z))
				c.player.made_sound.emit(c.player.global_position, 18.0, "bang")
				c.ui.say("", 4.5)
				return true
			return false
		"clock":
			c.ui.say("Ticking." if not cut else "Stopped.", 3.5)
			return true
		"chairs":
			f.counted = f.get("counted", 0) + 1
			var n := 8 if (f.get("chair8", false) and not f.get("chair8_gone", false)) else 7
			if n == 8:
				c.ui.say("Eight.", 4.5)
			elif f.get("chair8_gone", false):
				c.ui.say("Seven.")
			else:
				c.ui.say("Seven." if f.counted == 1 else "Seven.")
			return true
		"casey_desk":
			if not c.has("polaroid_gh"):
				c._give("polaroid_gh", "Casey's Polaroid: the greenhouse", "photo")
				c._give("casey_notes", "Casey's notebook pages", "note")
				f.after_read = func(): c.ui.say("A Polaroid. Tab: hold it up.", 4.0)
				c._read("casey_notes")
			else:
				c._read("casey_notes")
			return true
		"sitter_letter":
			c._give("sitter_1987", "Letter, Jan '87", "note")
			c._read("sitter_1987")
			return true
		"winch":
			if f.get("ladder_down", false):
				c.ui.say("")
			else:
				c.ui.say("", 4.0)
				_winch.spin_out()
			return true
		"loft_ladder":
			c.ui.say("", 3.0)
			c._fade_to(Vector3(2.6, 3.05, -52.7))
			return true
		"loft_down":
			c._fade_to(Vector3(2.6, 0.05, -51.0))
			return true
		"fuel_can":
			c._give("fuel_can", "Fuel can", "item", "A heavy can of petrol, sloshing.")
			f.fuel_taken = true
			_drop("fuel_can")
			if _fuel_box:
				_fuel_box.visible = false
			# the can clangs off the loft boards: out here in the dark that carries
			c._play(c.snd.get("thud", c.snd.knock), 4.0, Vector3(3.5, 3.3, -53.0))
			c.player.made_sound.emit(Vector3(3.5, 3.3, -53.0), 45.0, "bang")
			c.ui.say("Fuel can.", 4.5)
			return true
		"pegboard":
			if not c.has("bolt_cutters"):
				c._give("bolt_cutters", "Bolt cutters", "item", "Long-handled bolt cutters off Walt's pegboard.")
				f.rain_due = true   # by the time you're back out, it's pouring (rain.gd)
				c.ui.say("PLUGS.", 6.0)
				_truck_event()
			else:
				c.ui.say("PLUGS.", 5.0)
			f.saw_pegboard = true
			tells_sync()
			return true
		"gh_ring":
			if f.get("tin", false):
				c.ui.say("")
			elif not c.held("shovel"):
				c.ui.say("Needs digging.", 6.0)
			else:
				# Ethan (2026-12-08): find it, take it. The dug soil is the tell.
				f.tin = true
				_drop("gh_ring")
				if _tin_tip != null:
					_tin_tip.visible = false
				c._play(c.snd.cloth, -4.0)
				c.ui.say("A tin.", 4.0)
				c._give("breaker_handle", "Black handle", "item", "A black bakelite switch handle.")
				c._give("casey_tin", "Casey's tin", "note")
				c._read("casey_tin")
			return true
		"albums":
			c._give("album_1966", "Likeness album, 1966", "note")
			tells_sync()
			c.ui.say("TRUNK 6012.", 6.0)
			f.after_read = null
			c._read("album_1966")
			return true
		"trunk":
			if f.get("trunk_open", false):
				c._give("wiring", "Walt's wiring map", "note")
				c._give("carbon", "Carbon copy, 1958", "note")
				f.after_read = func(): c._read("carbon")
				c._read("wiring")
			else:
				_open_mode("trunk")
			return true
		"generator":
			_generator()
			return true
		"panel":
			_panel_use()
			return true
		"steel_door":
			if f.get("steel_open", false):
				_descend()
			elif f.get("handle_fitted", false):
				c.ui.say("Dead.", 4.0)   # the switch is fitted: it needs the power on, then the throw
			elif c.has("breaker_handle"):
				c.ui.say("Dead. The handle in your pocket fits a switch box.", 5.0)
			else:
				c.ui.say("Dead. Nothing here to open it.", 5.0)
			return true
	return false


## Something taken by hand (a Pickup in a drawer). True when it was ours.
func take(id: String) -> bool:
	match id:
		"spark_plug":
			c._give("spark_plug", "Spark plug", "item", "A spark plug, cleaned and wrapped in oilcloth.")
			c.ui.say("Spark plug.", 4.0)
			return true
		"money_note":
			c._give("money_note", "Orla's note", "note")
			c._read("money_note")
			return true
		"coat_hall":
			if f.get("calm", false) and not f.get("startled", false):
				# nothing's urgent yet: lint, and your fingers come out empty
				var hp = c.info.get("hall_pocket")
				if hp != null:
					hp.found = false
					hp.progress = 0.0
					if hp.glint != null:
						hp.glint.on = true
				c.ui.say("Lint and a bus ticket.", 3.0)
				return true
			f.key_taken = true
			c._give("cellar_key", "Heavy key", "item", "A heavy key, newer than the house.")
			c.ui.say("A heavy key, in the coat Casey left.", 4.0)
			return true
		"cellar_key":
			# (dev/test route) Walt's desk drawer: where a man keeps the key to his own cellar
			f.key_taken = true
			c._give("cellar_key", "Heavy key", "item", "A heavy key, newer than the house.")
			c.ui.say("Heavy key.", 3.5)
			return true
	return false


# ------------------------------------------------------------ the barn

func _ladder_down(slow := false) -> void:
	if slow:
		create_tween().tween_property(_ladder, "position:y", 0.0, 4.4).set_trans(Tween.TRANS_SINE)
		c.player.nudge_to(Vector3(2.9, 2.2, -51.85), 1.0)
	else:
		_ladder.position.y = 0.0
	_inter("loft_ladder", Vector3(2.9, 1.3, -51.85), "Climb the ladder", 1.7)
	_inter("loft_down", Vector3(2.75, 3.4, -52.25), "Climb down", 1.5)
	if not f.get("fuel_taken", false) and not c.has("fuel_can"):
		_inter("fuel_can", Vector3(3.5, 3.4, -53.0), "A fuel can", 1.8)


# ------------------------------------------------------------ the cellar

func _generator() -> void:
	if f.get("gen_on", false):
		c.ui.say("")
		return
	var miss := []
	if not f.get("fueled", false):
		if c.held("fuel_can"):
			f.fueled = true
			tells_sync()
			c.items = c.items.filter(func(it): return it.id != "fuel_can")
			c._play(c.snd.cloth, -6.0)
			c.ui.say("", 3.0)
			return
		miss.append("the fuel gauge reads empty")
	if not f.get("plugged", false):
		if c.held("spark_plug"):
			f.plugged = true
			tells_sync()
			c.items = c.items.filter(func(it): return it.id != "spark_plug")
			c._play(c.snd.click, -4.0)
			c.ui.say("", 3.0)
			return
		miss.append("the spark plug's been taken out, the lead hangs loose")
	if not miss.is_empty():
		f.saw_gen = true
		f.saw_keynail = true
		var what := " and ".join(miss)
		c.ui.say("A generator. " + what.left(1).to_upper() + what.substr(1) + ".", 7.0)
		return
	# three pulls: the first two cough, the third catches. All of them loud.
	f.pulls = f.get("pulls", 0) + 1
	c._play(c.snd.knock, 0.0, _gen.global_position)
	c.player.made_sound.emit(_gen.global_position, 22.0, "bang")
	if f.pulls < 3:
		c.ui.say("" if f.pulls == 1 else "", 3.0)
		return
	f.gen_on = true
	f.pulls = 0
	_gen.play()
	c.ui.say("Power on.", 4.5)
	apply_power(true)


## Lights by circuit, as the panel and the generator say. `flicker` is the
## stutter when the generator first catches.
func apply_power(flicker := false) -> void:
	var sw: Array = f.get("sw", [true, true, true, true, false])
	var on := func(circuit: String) -> bool:
		return f.get("gen_on", false) and bool(sw[REAL.find(circuit)])
	var lights: Array = []
	for l in info.lights:
		var y: float = l.node.global_position.y
		var circ := "upstairs" if y > Farm.UP else ("cellar" if y < -0.3 else "ground")
		lights.append([l.node, on.call(circ)])
	for l in info.yard_lights:
		lights.append([l.node, on.call("yard")])
	if flicker:
		var tw := create_tween()
		for i in 3:
			tw.tween_callback(func(): for x in lights: x[0].visible = x[1])
			tw.tween_interval(0.12 + i * 0.05)
			tw.tween_callback(func(): for x in lights: x[0].visible = false)
			tw.tween_interval(0.1)
		tw.tween_callback(func(): for x in lights: x[0].visible = x[1])
	else:
		for x in lights:
			x[0].visible = x[1]
	(info.crack_mat as StandardMaterial3D).albedo_color = Color(0.8, 0.58, 0.32) if on.call("ground") else Color(0.16, 0.18, 0.24)
	# the gate's keypad comes back with the generator (Ethan 2026-12-16: a way
	# out for the secret ending, the wrecked car out on the road)
	info.keypad_led.visible = f.get("gen_on", false)
	_feed_sync()


## The fifth breaker (the lab's), thrown from _panel_use.
func _flip(_i: int) -> void:
	if not f.get("handle_fitted", false):
		if c.held("breaker_handle"):
			f.handle_fitted = true
			c.items = c.items.filter(func(it): return it.id != "breaker_handle")
			tells_sync()
			c._play(c.snd.click, -2.0)
			c.ui.say("Handle fitted.", 3.0)
		else:
			c.ui.say("No handle.", 3.0)
		_panel_refresh()
		return
	c._play(c.snd.knock, 2.0)
	c.player.made_sound.emit(c.player.global_position, 16.0, "bang")
	if not f.get("gen_on", false):
		c.ui.say("No power.", 3.5)
		_panel_refresh()
		return
	if true:
		f.steel_open = true
		c.ui.say("", 5.5)
		_open_steel()
	_panel_refresh()


## The panel, simply (Ethan, 2026-12-08: find X, unlock Y). The house
## circuits come back on with the generator by themselves; the fifth switch,
## the lab's, needs Casey's handle and the generator running. Throwing it is
## loud.
func _panel_use() -> void:
	if f.get("steel_open", false):
		c.ui.say("")
		return
	if not f.get("handle_fitted", false):
		if c.has("breaker_handle"):   # in your pockets is enough here (Ethan 2026-12-12)
			f.handle_fitted = true
			c.items = c.items.filter(func(it): return it.id != "breaker_handle")
			tells_sync()
			c._play(c.snd.click, -2.0)
			c.ui.say("Handle fits.", 4.5)
		else:
			c.ui.say("No handle.", 6.0)
			f.saw_panel = true
		return
	if not f.get("gen_on", false):
		c._play(c.snd.click, -2.0)
		c.ui.say("No power.", 6.0)
		return
	_flip(4)


func _open_steel(quiet := false) -> void:
	call_deferred("_feed_sync")
	_last_photo.visible = true
	if _steel == null:
		return
	if quiet:
		_steel.position.x += 1.15
		return
	var tw := create_tween()
	tw.tween_interval(1.5)
	tw.tween_callback(func(): c._play(c.snd.knock, 4.0, _steel.global_position); c.player.nudge_to(_steel.global_position + Vector3(0, 0.2, 0)))
	tw.tween_property(_steel, "position:x", _steel.position.x + 1.15, 2.5).set_trans(Tween.TRANS_SINE)


## What this playthrough found and did, for the endings later chapters will
## pick from (Ethan, 2026-12-08: the true ending comes from what you
## noticed and certain things you did). Nothing on screen. Kept in
## flags.record (so in saves) and in user://playthrough.cfg [ch1].
const OPTIONAL_FINDS := ["casey_brick", "casey_bag", "casey_notes", "glovebox", "sitter_1987",
	"carbon", "dining_1989", "inventory", "stubs", "fridge", "polaroid_1"]

func record() -> Dictionary:
	var finds: Array = []
	for id in OPTIONAL_FINDS:
		if c.has(id):
			finds.append(id)
	var r := {
		"finds": finds,
		"lined_up_gh": f.get("lined_up_gh", false),      # stood where Casey stood
		"saw_reveal": f.get("reveal_seen", false),       # caught the lamp unfolding
		"overloads": f.get("overloads", 0),
		"saves": f.get("journal_lines", 0),
		"ending": f.get("ending", "lab"),               # "car" = drove out and left her
	}
	f.record = r
	var cfg := ConfigFile.new()
	cfg.load("user://playthrough.cfg")
	for k in r:
		cfg.set_value("ch1", k, r[k])
	cfg.save("user://playthrough.cfg")
	return r


func _descend() -> void:
	if not c.has("polaroid_last"):
		c._give("polaroid_last", "Casey's last Polaroid", "photo")
		c.ui.hold_photo("polaroid_last", c.photos["polaroid_last"].tex, c.photos["polaroid_last"].caption)
		c.ui.say("A Polaroid.", 6.0)
		return
	c.ui.lower_photo()
	c.player.enabled = false
	if c.hunt != null:
		c.hunt.stand_down()
	f.ending = "lab"
	record()
	var tw := create_tween()
	tw.tween_property(c.ui.fade, "color:a", 1.0, 2.0)
	tw.tween_callback(func(): c.ui.title_card("End of chapter one", "The gate's power runs on down, under the farm.\nCasey went this way.\n\nThanks for playing the demo. Wishlist Still Life on Steam.", 9.0))
	tw.tween_interval(9.0)
	tw.tween_callback(func():
		get_tree().set_meta("boot_scene", "res://chapter1.tscn")
		get_tree().change_scene_to_file("res://boot.tscn"))


# ------------------------------------------------------------ up close: panel, trunk

func _panel_ui() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 5
	add_child(cl)
	_panel = ColorRect.new()
	_panel.color = Color(0.07, 0.07, 0.065, 0.9)
	_panel.position = Vector2(196, 14)
	_panel.size = Vector2(118, 112)
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(_panel)
	_panel_text = c.ui._label(_panel, 8, Vector2(5, 3))
	_panel_text.size = Vector2(110, 106)
	_panel_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _open_mode(which: String) -> void:
	_mode = which
	_panel.visible = true
	c.player.enabled = false
	_panel_refresh()


func _close_mode() -> void:
	_mode = ""
	_panel.visible = false
	c.player.enabled = true


func _panel_refresh() -> void:
	var lines := []
	if _mode == "trunk":
		var w: Array = f.get("wheels", [0, 0, 0, 0])
		lines.append("Walt's trunk")
		lines.append("Painted on the lid: AS IT WAS. '66.")
		lines.append("")
		for i in 4:
			lines.append("%s%d  [ %d ]  %s" % [">" if GameSettings.pad_active and i == _sel else " ", i + 1, w[i], WHEELS[i]])
		lines.append("")
		lines.append("D-pad pick, A turn   B step back" if GameSettings.pad_active else "1-4 turn   E step back")
	_panel_text.text = "\n".join(lines)


func _unhandled_input(event: InputEvent) -> void:
	if _mode == "" or not (event is InputEventKey or event is InputEventJoypadButton) or not event.pressed or (event is InputEventKey and event.echo):
		return
	var k: int = event.keycode if event is InputEventKey else 0
	var pad := event is InputEventJoypadButton
	if GameSettings.is_back(event) or event.is_action("inventory") or (event.is_action("interact") and not pad):
		_close_mode()
		get_viewport().set_input_as_handled()
		return
	var n := k - KEY_1
	if pad:
		# D-pad picks a wheel, A turns it
		if event.is_action("ui_left"):
			_sel = (_sel + 3) % 4
		elif event.is_action("ui_right") or event.is_action("ui_down"):
			_sel = (_sel + 1) % 4
		elif event.is_action("ui_up"):
			_sel = (_sel + 3) % 4
		elif event.is_action("interact"):
			n = _sel
		get_viewport().set_input_as_handled()
	if _mode == "trunk" and n >= 0 and n <= 3:
		var w: Array = f.get("wheels", [0, 0, 0, 0]).duplicate()
		w[n] = (int(w[n]) + 1) % 10
		f.wheels = w
		c._play(c.snd.click, -10.0)
		if w == CODE:
			f.trunk_open = true
			c._play(c.snd.creak, -2.0, Vector3(2.0, Farm.ATTIC + 0.5, -10.0))
			_close_mode()
			c.ui.say("Open.", 3.0)
			use("trunk")
		else:
			_panel_refresh()
		get_viewport().set_input_as_handled()
	elif pad:
		_panel_refresh()


func set_wheels(w: Array) -> void:
	f.wheels = w.duplicate()
	if w == CODE:
		f.trunk_open = true


# ------------------------------------------------------------ hints

## What you'd be thinking about now, shown at the top of your pockets.
func goal() -> String:
	if not f.get("gate_closed", false):
		return "Casey's last postcard came from here. Find her."
	if not f.get("power_cut", false):
		return "The gate shut behind me. Casey first. Then a way out."
	if f.get("steel_open", false):
		return "The steel door's open. Whatever holds the gate is down there."
	if not c.has("cellar_key") and not f.get("open", false):
		if _ring.playing:
			return "The phone is ringing."
		if f.get("phone_answered", false):
			return "Only ticking on the line. The hall clock has stopped."
		if not c.has("sketch"):
			return "The lights are out, and the gate with them. There has to be a way to bring them back."
		return "Walt's sketch puts the gate's feed under the cellar. The door's locked."
	if not f.get("saw_gen", false) and not f.get("gen_on", false):
		return "I have the cellar key. There's a door that wants it."
	# only what I've already seen the generator ask for, as reminders
	var need := []
	if not f.get("fueled", false) and not c.has("fuel_can"):
		need.append("It wants petrol.")
	if not f.get("plugged", false) and not c.has("spark_plug"):
		need.append("The plug's missing.")
	if f.get("gen_on", false):
		if not f.get("handle_fitted", false) and not c.has("breaker_handle"):
			return "The house has power again. Not the gate. No handle." + ((" Casey took it off and buried it." if f.get("spade_taken", false) else " Casey took it off and hid it.") if c.has("casey_notes") else "")
		return "That's everything the panel needs."
	if need.is_empty():
		return "I've got what the generator needs."
	return "The generator: " + " ".join(need)


# ------------------------------------------------------------ saving

## The chain objects that change as you take or fit them (Ch1Tells).
func tells_sync() -> void:
	if _tl.is_empty():
		return
	_tl.cutters.visible = not c.has("bolt_cutters")
	_tl.album.visible = not c.has("album_1966")
	_tl.fifth.visible = f.get("handle_fitted", false)
	for n in _tl.clock_gap:
		n.visible = false
	_tl.lead.visible = not f.get("plugged", false)
	_tl.plug_in.visible = f.get("plugged", false)
	_tl.needle.rotation.z = -1.15 if f.get("fueled", false) else 1.15


## After chapter.load_state has set the flags: put the world back.
func restore() -> void:
	tells_sync()
	if f.get("calm", false):
		calm.apply()
		if f.get("startled", false) or not f.get("calm", false):
			calm.release()
			unlock_safe()
		if f.get("startled", false) and not f.get("power_cut", false):
			if not f.get("gate_closed", false):
				c._close_gate()
			_storm_cut()
	else:
		# a save from before the quiet opening: every light stays as it was
		calm.release()
		for l in info.lights:
			l.node.visible = true
	if f.get("crashed", false):
		Ch1Opening.restore(c)
	if f.get("gate_open", false):
		_open_gate(true)
	if f.get("hood_open", false) and _hood != null:
		_hood.visible = true
	if f.get("grille_out", false):
		_grille_out()
	if f.get("case_open", false) or f.get("wound", false):
		_case_open(true)
	if (c.has("cellar_key") or f.get("open", false)) and _key != null:
		_drop("clock_key")
		_key.queue_free()
		_key = null
	if f.get("ladder_down", false):
		_winch.done = true
	if f.get("ladder_down", false):
		_ladder_down()
	if f.get("fuel_taken", false) or c.has("fuel_can") or f.get("fueled", false):
		_drop("fuel_can")
		if _fuel_box:
			_fuel_box.visible = false
	if f.get("rack2", false):
		_set_there(_rack2, true)
	if f.get("chair8", false) and not f.get("chair8_gone", false):
		_set_there(_chair8, true)
	if f.get("lamp_placed", false) and not f.get("lamp_vanished", false) and not f.get("reveal_done", false):
		_place_lamp()
	if f.get("light_on", false) and not f.get("reveal_done", false):
		_place_light()
	elif f.get("power_cut", false) and not f.get("light_on", false):
		_light_t = randf_range(110.0, 150.0)
	if f.get("gen_on", false):
		_gen.play()
	if f.get("power_cut", false):
		apply_power()
	if f.get("steel_open", false):
		_open_steel(true)
	if f.get("open_garage", false):
		_open_garage(true)
	if f.get("open_rollup", false):
		_open_rollup(true)
	if f.get("open_barn", false):
		_open_barn(true)
	if f.get("garage_key", false) or c.has("garage_key"):
		_safe.open = true
		_safe_lid.rotation.z = -1.7
		_drop("safe")
	if f.get("spade_taken", false) or c.has("shovel"):
		_drop("spade")
		_spade.visible = false
	if f.get("tin", false):
		_drop("gh_ring")
		if _tin_tip != null:
			_tin_tip.visible = false


## A rough sound for the generator: a chugging low loop.
func _engine() -> AudioStreamWAV:
	var rate: int = Sfx.RATE
	var n := rate * 2
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / rate
		ph += TAU * 31.0 / rate
		var chug := 0.5 + 0.5 * sin(TAU * 12.0 * t)
		s[i] = (sin(ph) * 0.5 + sin(ph * 2.03) * 0.25 + (randf() - 0.5) * 0.25) * (0.45 + 0.55 * chug) * 0.6
	var w := Sfx._wav(s, true)
	return w
