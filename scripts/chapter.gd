extends Node3D
## Chapter 1, milestone 1: walking the Penner farm. No creature yet. You
## arrive at dusk, the gate shuts behind you, the power dies while you search
## the house, and the notes, photographs and the likeness viewer tell the
## rest. Run with `-- --open` to have every lock open (for walking the greybox).

const NOTES := {
	"postcard": ["Postcard, from Casey",
		"Got the job. Mrs Penner's, for the winter. Don't tell Mum yet.\nC x"],
	"fridge": ["Card, taped to the fridge",
		"Lights off by ten.\nCount the dining chairs before bed. There should be six."],
	"polaroid_1": ["Polaroid, in Casey's writing",
		"day 1. 7 chairs??"],
	"envelopes": ["A bundle of envelopes",
		"Typed envelopes to Mrs O. Penner, all the same."],
	"stubs": ["Cheque stubs, in Walt's hand",
		"Monthly stubs, 1966 to 1994. Nothing else on them."],
	"sketch": ["Pencil sketch, Walt's hand",
		"Panel in the CELLAR."],
	"casey_bag": ["Casey's bag",
		"Half packed. A jumper, a charger, a torch with no batteries.\n\nBiro on an envelope: A. 9pm every night. hall phone NOT kitchen"],
	"casey_brick": ["A note in Casey's writing",
		"5th handle's with the pots. not yet."],
	"glovebox": ["Walt's glovebox",
		"A torch, dead. Two batteries in a sandwich bag."],
	"porch_note": ["Folded note, under the tin",
		"Orla. Milk money's in the tin. Porch light off by nine, the moths. W."],
	"inventory": ["Orla's ledger: sitting room",
		"Settee. Armchairs 2. Standard lamp. Fern. Footstool."],
}

var player: Player
var ui: ChapterUI
var info: Dictionary
var world: Node3D
var sun: DirectionalLight3D
var env: Environment
var flags := {}
var items: Array = []         # {id, name, kind: note/photo/item}
var photos := {}              # id -> {tex, caption, eye}
var t := 0.0
var dark_adapt := 0.0
var focus = null
var night := 1.0              # 0 dusk .. 1 full night (Ethan 2026-12-16: pitch black from the start)
var snd := {}
var _gate_t := -1.0
var batteries := 0
var _low_warned := false
var _gate_audio: OccludedAudio
var ambience: Ambience          # night beds and far-off sounds; set ambience.raining for rain
## Rooms with bare earth, stone or concrete underfoot; every other room is boards
const DIRT_ROOMS := ["cellar", "root_cellar", "stair_foot", "coal_room", "crawlspace", "tunnel",
	"barn", "coop", "woodshed", "garage", "greenhouse"]
var hands: Hands
var _loading := false
var save_points: SavePoints
var hunt: FarmHunt              # the creature loose on the farm (null with --nohunt)
var rain: Rain
var _transit := false         # dropping through or climbing out of a trapdoor
var _crawl_hinted := false
var _hatch_synced := false
var _gap_block: StaticBody3D
var _hole_block: StaticBody3D
var _over_t := 8.0            # crawlspace: seconds until the next steps cross overhead
var _over := {}               # the steps crossing now: {pos, dir, n, t}
var _dimmed := {}             # crack mesh -> seconds left in shadow
var story: Ch1Story            # the puzzle chain and story beats (ch1_story.gd)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if get_viewport() == get_tree().root:
		# run on its own (F6): go through the boot scene so the film look
		# works the same as a normal run
		get_tree().set_meta("boot_scene", "res://chapter1.tscn")
		get_tree().change_scene_to_file.call_deferred("res://boot.tscn")
		return
	randomize()
	# recorded where there are files in res://audio/ (docs/audio_sources.md), else the synth
	snd = {"click": Sfx.recorded("switch", Sfx.click(), "house"), "ring": Sfx.recorded_loop("ring", Sfx.ring()), "drone": Sfx.recorded_loop("drone", Sfx.drone()),
		"knock": Sfx.recorded_loop("knock", Sfx.knock()), "creak": Sfx.recorded("door", Sfx.creak(), "house"), "board": Sfx.recorded("settle", Sfx.creak(), "ambience"),
		"pop": Sfx.recorded("fuse", Sfx.pop(), "house"), "dial": Sfx.recorded_loop("dial", Sfx.dial_tone()), "cloth": Sfx.recorded("cloth", Sfx.cloth(), "house"),
		"tick": Sfx.recorded_loop("tick", Sfx.tick()), "step": Sfx.recorded("step", Sfx.step())}
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.09, 0.085, 0.12)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.32, 0.42)
	env.ambient_light_energy = 0.1
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_light_color = Color(0.09, 0.085, 0.12)
	env.fog_density = 0.035
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	world = Node3D.new()
	world.name = "Farm"
	add_child(world)
	info = Farm.build(world)
	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.7, 0.5)
	sun.light_energy = 0.22
	# no sun shadows: at this grazing dusk angle the cascades follow the
	# camera, so their texels swam across walls as a moving grid
	sun.shadow_enabled = false
	sun.rotation = Vector3(-0.22, -2.3, 0)
	add_child(sun)
	player = Player.new()
	add_child(player)
	player.reset(info.start_pos, info.start_yaw)
	player.light_on = false
	# a fresh battery lasts about five minutes and never recovers by itself:
	# spares are hidden round the property
	player.drain = 1.0 / 300.0
	player.recover = 0.0
	player.battery = 0.7
	player.interact_requested.connect(_interact)
	# Amnesia-style hands: doors, drawers, cupboards, pockets, jars
	hands = Hands.new(player)
	add_child(hands)
	hands.noise = func(pos: Vector3, reach: float, kind: String): player.made_sound.emit(pos, reach, kind)
	hands.hint = func(text: String): ui.say(text, 5.0)
	Grabbable.tell = func(text: String): ui.say(text, 3.5)
	Glint.player = player
	Ch1Calm.gating = true
	FarmHands.build(self, world, info, "--open" in args)
	add_child(load("res://scripts/looks.gd").new())
	ui = ChapterUI.new()
	ui.chapter = self
	# drawn on the sharp layer when there is one (screen.gd)
	var host = get_tree().get_meta("ui_host", null)
	if host != null and is_instance_valid(host):
		ui.process_mode = Node.PROCESS_MODE_PAUSABLE
		host.add_child(ui)
		tree_exiting.connect(ui.queue_free)
	else:
		add_child(ui)
	ambience = Ambience.new()
	add_child(ambience)
	ambience.setup(player, func() -> bool: return not _sheltered(), _room_lit)
	var lamp_hum := LightHum.new()
	add_child(lamp_hum)
	lamp_hum.setup(info.lights + info.yard_lights)
	story = Ch1Story.new()
	add_child(story)
	story.setup(self)
	var pt := Playtest.new()
	pt.name = "Playtest"
	add_child(pt)
	pt.setup(self)
	_gate_audio = OccludedAudio.make(self, null, info.gate_pos + Vector3(0, 0, 0.5), 8.0, 80.0)
	if "--open" in args:
		flags.open = true
		_open_shortcuts()
	for hid in info.hatches:
		HatchLid.new().setup(self, hid)
	# the gap into the root cellar is a way through only by the squeeze
	# (_squeeze_through): walking or crawling into it dropped you, half
	# standing, through the wall and the floor
	_hole_block = Props.collider(world, Vector3(0.5, 1.0, 0.84), Vector3(Farm.CRAWL[2], info.crawl.y + 0.5, Farm.HOLE_Z))
	_gap_block = Props.collider(world, Vector3(0.74, 0.84, 0.5), Vector3(Farm.ROOT_GAP_X, info.crawl.y + 0.4, -12.0))
	# controls first: if the photo bake stalls on some machine, you can
	# still walk and look around
	player.enabled = true
	_grab_mouse()
	# hide the load: the photo bake and the spawn happen behind black, with
	# no player body or arms on show
	ui.fade.color.a = 1.0
	player.visible = false
	await _bake_photos()
	var saved: Dictionary = {}
	if get_tree().has_meta("load_save"):
		get_tree().remove_meta("load_save")
		saved = SaveGame.read()
	if not saved.is_empty():
		load_state(saved.chapter)
		SaveGame.restore_grabs(saved)
		ui.say("", 3.0)
		Ch1WhatWas.maybe(self)
	else:
		SaveGame.taken.clear()
		_give("postcard", "Postcard from Casey", "note")
		# the drive up the lane (scripts/ch1_opening.gd); dev runs skip it
		if args.is_empty() or "--intro" in args:
			var op = load("res://scripts/ch1_opening.gd").new()
			op.name = "Opening"
			add_child(op)
			op.setup(self)
			if "--introfilm" in args:
				add_child(load("res://scripts/dev_chain.gd").new())
		else:
			ui.title_card("Penner farm", "Harlow County, December. Dusk.\nCasey's last postcard came from here.", 3.5)
	if not (get_node_or_null("Opening") != null):
		player.visible = true
		var ft := create_tween()
		ft.tween_property(ui.fade, "color:a", 0.0, 0.8)
	save_points = SavePoints.new()
	add_child(save_points)
	# once the power's gone, it comes onto the farm (scripts/farm_hunt.gd)
	if not ("--nohunt" in args):
		hunt = FarmHunt.new()
		add_child(hunt)
		hunt.setup(self)
		# Ethan 2026-12-16: put your hand in the coat that isn't a coat and it has you
		hands.touched = func(m): hunt.on_pounce(m)
	rain = Rain.new()
	add_child(rain)
	rain.setup(self)
	var wt := WorldTells.new()    # the world reacts to you and to it (scripts/world_tells.gd)
	add_child(wt)
	wt.setup(self)
	var immersion := Immersion.new()   # breath, moths, rain on glass, fear (scripts/immersion.gd)
	add_child(immersion)
	immersion.setup(self)
	immersion.name = "Immersion"
	add_child(load("res://scripts/creature_viewer.gd").new())
	add_child(load("res://scripts/chase_fx.gd").new())
	add_child(load("res://scripts/grab_scare.gd").new())
	if "--ch1creature" in args:
		add_child(load("res://scripts/dev_creature.gd").new())
	if "--ps1look" in args:
		add_child(load("res://scripts/dev_ps1.gd").new())
	if "--looks" in args:
		add_child(load("res://scripts/dev_looks.gd").new())
	if "--dress" in args:
		add_child(load("res://scripts/dev_dress.gd").new())
	if "--audit" in args:
		add_child(load("res://scripts/dev_audit.gd").new())
	if "--grip" in args:
		add_child(load("res://scripts/dev_grip.gd").new())
	if "--crawlexit" in args:
		add_child(load("res://scripts/dev_crawlexit.gd").new())
	if "--hands" in args:
		add_child(load("res://scripts/dev_hands.gd").new())
	if "--fill" in args:
		add_child(load("res://scripts/dev_fill.gd").new())
	if "--whatwas" in args:
		add_child(load("res://scripts/dev_whatwas.gd").new())
	if "--doorshot" in args:
		add_child(load("res://scripts/dev_door.gd").new())
	if "--hunttest" in args:
		add_child(load("res://scripts/dev_hunt.gd").new())
	if "--findtest" in args:
		add_child(load("res://scripts/dev_find.gd").new())
	if "--savetest" in args:
		add_child(load("res://scripts/dev_save.gd").new())
	if "--worldtells" in args:
		add_child(load("res://scripts/dev_worldtells.gd").new())
	if "--corn" in args:
		add_child(load("res://scripts/dev_corn.gd").new())
	if "--botrun" in args:
		add_child(load("res://scripts/dev_botrun.gd").new())
	if "--foglook" in args:
		add_child(load("res://scripts/dev_fog.gd").new())
	if "--perf" in args:
		add_child(load("res://scripts/dev_perf.gd").new())
	if "--ch1chain" in args or ("--ch1calm" in args) or ("--ch1yard" in args) or ("--ch1reveal" in args) or ("--ch1glimpse" in args) or ("--crashstills" in args):
		add_child(load("res://scripts/dev_chain.gd").new())
	if "--ch1breaks" in args:
		add_child(load("res://scripts/dev_breaks.gd").new())
	if "--immersion" in args:
		add_child(load("res://scripts/dev_immersion.gd").new())
	if "--tense" in args:
		add_child(load("res://scripts/dev_tense.gd").new())
	if "--clrcheck" in args:
		add_child(load("res://scripts/dev_clr.gd").new())
	if "--windowcheck" in args:
		add_child(load("res://scripts/dev_windows.gd").new())
	if "--windive" in args:
		add_child(load("res://scripts/dev_windive.gd").new())
	if "--hatchamb" in args:
		add_child(load("res://scripts/dev_hatchamb.gd").new())
	if "--keycheck" in args:
		add_child(load("res://scripts/dev_key.gd").new())
	if "--crawlcheck" in args:
		add_child(load("res://scripts/dev_crawl.gd").new())
	if "--hudcheck" in args:
		add_child(load("res://scripts/dev_hudcheck.gd").new())
	if _has_arg_prefix(args, "--snap="):
		add_child(load("res://scripts/dev_snap.gd").new())
	if "--meshcount" in args:
		add_child(load("res://scripts/dev_meshcount.gd").new())
	if "--dbgtest" in args:
		add_child(load("res://scripts/dev_dbgtest.gd").new())
	if "--focuscheck" in args:
		add_child(load("res://scripts/dev_focus.gd").new())
	if "--ch1walk" in args:
		add_child(load("res://scripts/dev_walk.gd").new())
	if "--ch1tour" in args:
		var tour = load("res://scripts/dev_tour.gd").new()
		add_child(tour)


func _has_arg_prefix(args: PackedStringArray, pre: String) -> bool:
	for a in args:
		if a.begins_with(pre):
			return true
	return false


# ------------------------------------------------------------ photographs

## Old photographs are real renders of the house, taken before you arrive,
## with whatever was different back then put back the way it was.
func _bake_photos() -> void:
	var shots := [
		{"id": "dining_1989", "caption": "Dining room, 1989", "eye": info.likeness.dining_1989.eye,
			"look": info.likeness.dining_1989.look, "hide": info.likeness.dining_1989.hide, "sepia": true},
		{"id": "polaroid_1", "caption": "\"Day 1. Seven chairs.\"", "eye": Vector3(-1.7, 1.45, -1.2),
			"look": Vector3(-4.0, 0.6, -3.4), "hide": [], "sepia": false},
	]
	shots.append_array(story.shots())
	for s in shots:
		if DisplayServer.get_name() == "headless":
			# no renderer to bake with (bot runs, tools/botruns.sh): blank prints
			photos[s.id] = {"tex": ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8)), "caption": s.caption, "eye": s.eye}
			continue
		for n in s.hide:
			n.visible = false
		for n in s.get("show", []):
			n.visible = true
		# a photo taken by daylight: light it like day while it bakes
		var day: OmniLight3D = null
		if s.has("daylight"):
			day = OmniLight3D.new()
			day.light_color = Color(1.0, 0.95, 0.85)
			day.light_energy = 2.2
			day.omni_range = 16.0
			add_child(day)
			day.global_position = s.daylight
		var vp := SubViewport.new()
		vp.size = Vector2i(160, 120)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(vp)
		var cam := Camera3D.new()
		cam.fov = 62.0
		vp.add_child(cam)
		cam.global_position = s.eye
		cam.look_at(s.look)
		cam.current = true
		for i in 3:
			await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		_age(img, s.sepia)
		photos[s.id] = {"tex": ImageTexture.create_from_image(img), "caption": s.caption, "eye": s.eye}
		vp.queue_free()
		if day != null:
			day.queue_free()
		for n in s.hide:
			n.visible = true
		for n in s.get("show", []):
			n.visible = false


func _age(img: Image, sepia: bool) -> void:
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var l := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
			if sepia:
				c = Color(l * 1.15 + 0.05, l * 0.98 + 0.03, l * 0.75, 1.0)
			else:
				# a Polaroid: washed out, greenish shadows, warm highlights
				c = Color(c.r * 0.8 + 0.1, c.g * 0.82 + 0.1, c.b * 0.7 + 0.08, 1.0)
			img.set_pixel(x, y, c)


# ------------------------------------------------------------ the loop

func _process(delta: float) -> void:
	t += delta
	# dusk drains away over the first few minutes; the power cut finishes it
	# last light is nearly gone when you arrive; full dark within two minutes,
	# and at once when the gate shuts behind you
	var target := 1.0
	if flags.get("gate_closed", false):
		target = maxf(target, 0.8)
	if flags.get("power_cut", false):
		target = maxf(target, 0.9)
	night = move_toward(night, target, delta * 0.08)
	sun.light_energy = lerpf(0.22, 0.0, night)
	sun.light_color = Color(1.0, 0.7, 0.5).lerp(Color(0.5, 0.6, 0.9), night)
	env.background_color = Color(0.09, 0.085, 0.12).lerp(Color(0.012, 0.012, 0.02), night)
	env.fog_light_color = env.background_color
	env.ambient_light_energy = lerpf(0.1, 0.0, night)
	_adapt_eyes(delta)
	Grass.push(0, player.global_position)
	_set_surface()
	_tick_crawl(delta)
	if player.battery < 0.15 and player.light_on and not _low_warned:
		_low_warned = true
		ui.say("Torch low. R: new battery." if batteries > 0 else "Torch low. Find batteries.", 3.5)
	elif player.battery > 0.3:
		_low_warned = false
	if Input.mouse_mode == Input.MOUSE_MODE_CONFINED_HIDDEN:
		# recentre only near an edge, and drop the jump that warping causes
		var vp := get_viewport()
		var size := vp.get_visible_rect().size
		var m := vp.get_mouse_position()
		if m.x < size.x * 0.2 or m.x > size.x * 0.8 or m.y < size.y * 0.2 or m.y > size.y * 0.8:
			player.skip_motion = true
			vp.warp_mouse(size * 0.5)
	_tick_gate(delta)
	# Walt's marks only show with your torch off
	for g in info.glow:
		g.visible = not player.beam_on()
	# the gate shuts at the startle now (Ch1Story.startle), not at the porch; only a save from
	# before the quiet opening still closes it when you reach the porch
	if not flags.get("calm", false) and not flags.get("gate_closed", false) and player.global_position.distance_to(info.porch) < 2.6:
		_close_gate()
	_find_focus()
	if ui.holding != "":
		var e: Vector3 = photos[ui.holding].eye
		if player.camera.global_position.distance_to(e) < 0.8:
			ui.prompt.text = "You're standing where it was taken."


func _adapt_eyes(delta: float) -> void:
	var lit: bool = player.beam_on() or _in_light() or night < 0.25
	if lit:
		dark_adapt = maxf(dark_adapt - delta * 3.0, 0.0)
	else:
		dark_adapt = minf(dark_adapt + delta / 4.5, 1.0)
	RenderingServer.global_shader_parameter_set("dark_adapt", dark_adapt * dark_adapt * (1.0 - (rain.blind if rain else 0.0)))


## Standing in any lamp's pool (room lights, porch, yard lamp, the barn's
## work lamp) sets your eyes for the light, just like the torch.
func _in_light() -> bool:
	var eye := player.global_position + Vector3(0, 1.2, 0)
	var ls: Array = []
	for l in info.lights + info.yard_lights:
		ls.append(l.node)
	if info.has("barn_lamp") and info.barn_lamp is Light3D:
		ls.append(info.barn_lamp)
	for n in ls:
		var l: Light3D = n
		if not l.is_visible_in_tree() or l.light_energy <= 0.05:
			continue
		var r: float = (l as OmniLight3D).omni_range if l is OmniLight3D else 6.0
		if l.global_position.distance_to(eye) < r * 0.6:
			return true
	return false


func _indoors() -> bool:
	return _room_id() != ""


## Under a roof or the floor, for the background sound: in a room, crawling
## under the house, below ground, or anywhere inside the farmhouse's footprint
## (the rooms don't cover every gap: stair wells, the crawlspace, the trapdoor).
func _sheltered() -> bool:
	if _indoors() or player.crawling:
		return true
	var p := player.global_position
	return p.y < -0.4 or (p.x > -6.4 and p.x < 6.4 and p.z > -12.4 and p.z < 0.2)


## Whether the room you're standing in has a house light on (lights go out
## with the power). Outside counts as unlit.
func _room_lit() -> bool:
	var p := player.global_position
	for r in info.rooms:
		if r.rect.has_point(Vector2(p.x, p.z)) and p.y > r.y0 - 0.5 and p.y < r.y1:
			for l in info.lights:
				var n: Node3D = l.node
				var q := n.global_position
				if n.visible and r.rect.has_point(Vector2(q.x, q.z)) and q.y > r.y0 - 0.1 and q.y < r.y1 + 0.1:
					return true
			return false
	return false


## The room you're standing in, or "" outside.
func _room_id() -> String:
	var p := player.global_position
	for r in info.rooms:
		if r.rect.has_point(Vector2(p.x, p.z)) and p.y > r.y0 - 0.5 and p.y < r.y1:
			return r.id
	return ""


## Your footsteps follow the ground: boards indoors, earth in cellars and
## outbuildings, grass in the yard, mud once it rains.
func _set_surface() -> void:
	# wading through the corn is slow; the path is clear
	var pp := Vector2(player.global_position.x, player.global_position.z)
	var in_corn := false
	for r in info.get("corn", []):
		if (r as Rect2).has_point(pp):
			in_corn = true
			break
	player.speed_scale = 0.62 if in_corn and player.global_position.y < 1.0 else 1.0
	var id := _room_id()
	if id == "":
		player.surface = "mud" if ambience.raining else "grass"
	else:
		player.surface = "dirt" if id in DIRT_ROOMS else "wood"


func _find_focus() -> void:
	focus = null
	if equipped != "" and not has(equipped):
		equip("")   # used up, fitted, poured in
	if ui.reading or ui.inv_open:
		ui.set_prompt("")
		return
	# your hands come first: a door or drawer right in front of you
	if hands.holding():
		ui.set_prompt("")
		return
	var hp := hands.prompt_text()
	if hp != "":
		ui.set_prompt(hp, true)
		return
	var eye := player.camera.global_position
	var fwd := player.forward()
	var best := 0.0
	for it in info.inter:
		var to: Vector3 = it.pos - eye
		var d := to.length()
		if d > it.r or story.blocked(it.id):
			continue
		if _walled_off(eye, it.pos, d):
			continue
		var dot := fwd.dot(to / maxf(d, 0.01))
		var need := 0.9 if d > 0.9 else 0.6
		if dot > need and dot > best:
			best = dot
			focus = it
	ui.set_prompt(focus.prompt if focus != null else "")
	if focus != null and equipped != "" and NEEDS.get(focus.id, []).has(equipped) and _wants(focus.id, equipped):
		ui.set_prompt("Use " + String(TOOL_NAMES[equipped]))
	if focus == null and hands.notice != "":
		ui.set_notice(hands.notice)
	if player.enabled and Bg.may_grab() and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		ui.set_prompt("Click to look around")


## True when a wall or shut door stands between your eye and the spot, so
## prompts don't show (or fire) through walls. Spots set into furniture get
## 0.35 m of slack at the far end.
func _walled_off(eye: Vector3, pos: Vector3, d: float) -> bool:
	if d < 0.8:
		return false
	var q := PhysicsRayQueryParameters3D.create(eye, pos, Props.LAYER_WORLD)
	q.exclude = [player.get_rid()]
	var h := player.get_world_3d().direct_space_state.intersect_ray(q)
	return not h.is_empty() and eye.distance_to(h.position) < d - 0.35


func _unhandled_input(event: InputEvent) -> void:
	if (event is InputEventKey or event is InputEventJoypadButton) and event.pressed and not (event is InputEventKey and event.echo):
		# keys are the player's (Settings > Keys): actions, not key codes
		if ui.archive.visible:
			return   # the papers handle their own keys
		if event.is_action("inventory"):
			if ui.reading:
				return
			if ui.inv_open:
				ui.hide_inventory()
				player.enabled = true
			else:
				ui.lower_photo()
				ui.goal = story.goal()
				ui.show_inventory(pocket_items())
				player.enabled = false
		elif event.is_action("notes") and not ui.reading and save_points.writing == "":
			if ui.inv_open:
				ui.hide_inventory()
			ui.lower_photo()
			player.enabled = false
			ui.archive.open(papers(), story.goal())
		elif ui.inv_open and (event.is_action("move_forward") or event.is_action("ui_up")):
			ui.inv_sel = maxi(ui.inv_sel - 1, 0)
			ui.refresh_inventory(pocket_items())
		elif ui.inv_open and (event.is_action("move_back") or event.is_action("ui_down")):
			ui.inv_sel = mini(ui.inv_sel + 1, pocket_items().size() - 1)
			ui.refresh_inventory(pocket_items())
		elif ui.inv_open and event.is_action("interact"):
			_use_item()
		elif ui.reading and event.is_action("interact"):
			_interact()
		elif event.is_action("reload") and player.enabled:
			_swap_battery()
		elif GameSettings.is_back(event) and (ui.reading or ui.inv_open):
			# Esc puts things down first; the next Esc pauses (scripts/ui/menus.gd)
			get_viewport().set_input_as_handled()
			if ui.reading:
				_interact()
			else:
				ui.hide_inventory()
				player.enabled = true
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			_grab_mouse()
		elif event.button_index == MOUSE_BUTTON_LEFT and ui.reading and not ui.archive.visible:
			_interact()    # a click puts the paper down, like E
		elif event.button_index == MOUSE_BUTTON_LEFT and ui.inv_open:
			_use_item()
		elif event.button_index == MOUSE_BUTTON_RIGHT and ui.holding != "":
			ui.lower_photo()


# Capture the mouse for looking. Some hosts (the editor's embedded Game view)
# refuse capture; then hide and confine it instead, which still sends motion.
func _grab_mouse() -> void:
	if not Bg.may_grab():
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await get_tree().process_frame
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CONFINED_HIDDEN
	if Input.mouse_mode == Input.MOUSE_MODE_CONFINED_HIDDEN:
		player.skip_motion = true
		var vp := get_viewport()
		vp.warp_mouse(vp.get_visible_rect().size * 0.5)


## What the pockets show: everything you carry but the papers (those are
## in the papers archive, J).
func pocket_items() -> Array:
	return items.filter(func(it): return it.kind != "note")


## Every paper you've found, in the order you found it, for the archive.
func papers() -> Array:
	var out := []
	for it in items:
		if it.kind != "note":
			continue
		var n: Array = NOTES[it.id] if NOTES.has(it.id) else Ch1Story.NOTES.get(it.id, [])
		if n.size() >= 2:
			out.append({"id": it.id, "title": n[0], "text": n[1]})
	return out


func _use_item() -> void:
	var pocket := pocket_items()
	if pocket.is_empty():
		return
	var it: Dictionary = pocket[clampi(ui.inv_sel, 0, pocket.size() - 1)]
	ui.hide_inventory()
	match it.kind:
		"note":
			_read(it.id)
		"battery":
			player.enabled = true
			_swap_battery()
		"photo":
			ui.hold_photo(it.id, photos[it.id].tex, photos[it.id].caption)
			player.enabled = true
			ui.say("Right click: lower.", 3.0)
		"item" when TOOL_NAMES.has(it.id):
			player.enabled = true
			if equipped == it.id:
				equip("")
				ui.say("", 2.0)
			else:
				equip(it.id)
				ui.say("Holding " + String(TOOL_NAMES[it.id]) + ".", 3.0)
		_:
			player.enabled = true
			ui.say(it.get("desc", it.name), 3.0)


## Each spot gives one battery, once. Returns true if one was found.
func _find_battery(spot: String) -> bool:
	if flags.has("bat_" + spot):
		return false
	flags["bat_" + spot] = true
	batteries += 1
	_battery_item()
	_play(snd.click, -12.0)
	return true


func _battery_item() -> void:
	for it in items:
		if it.id == "batteries":
			if batteries <= 0:
				items.erase(it)
			else:
				it.name = "Batteries (%d)" % batteries
			return
	if batteries > 0:
		items.append({"id": "batteries", "name": "Batteries (%d)" % batteries, "kind": "battery", "desc": ""})


func _swap_battery() -> void:
	if batteries <= 0:
		ui.say("No batteries.")
		return
	if player.battery > 0.9:
		ui.say("Torch still fine.")
		return
	batteries -= 1
	player.battery = 1.0
	_battery_item()
	_play(snd.click, -6.0)
	ui.say("", 2.5)


## What goes through your head when you pick a tool or key up (Ethan 2026-12-12:
## more inner thoughts, never where anything is or what it opens).
const THOUGHTS := {
	"crank": "Worn smooth on one side. Something turns on this.",
	"cellar_key": "Newer than the house. Odd.",
	"garage_key": "The string is new. The key isn't.",
	"glovebox_key": "Tiny. Whoever hid it meant to come back.",
	"bolt_cutters": "Heavy. Chain would give before these do.",
	"claw_hammer": "Walt's. Nails would come out easy.",
	"shovel": "Earth still fresh on the blade. Someone's been digging.",
	"fuel_can": "Full. I'd rather not drop it.",
	"spark_plug": "Clean. Someone kept this one back.",
	"breaker_handle": "Casey kept it somewhere she thought was safe.",
	"journal": "Her handwriting gets smaller toward the end.",
}


func _give(id: String, name: String, kind: String, desc := "") -> void:
	for it in items:
		if it.id == id:
			return
	items.append({"id": id, "name": name, "kind": kind, "desc": desc})
	if kind == "item" and not _loading and ui != null:
		# a key or tool joins your pockets: a clink and its name, faint on the screen
		ui.show_item(name, 3.5)
		if THOUGHTS.has(id):
			var th: String = THOUGHTS[id]
			get_tree().create_timer(1.2).timeout.connect(func():
				if ui != null and not ui.reading:
					ui.say(th, 4.5))
		HandSfx.play(self, "clink", player.global_position + Vector3(0, 1.0, 0), -4.0, 1.0, 4.0)
	if hunt != null and hunt.director != null:
		hunt.director.on_progress()   # getting somewhere: the creature needn't ease off


func has(id: String) -> bool:
	for it in items:
		if it.id == id:
			return true
	return false


# ------------------------------------------------------------ in your hand
# (Ethan, 2026-12-08) Keys and tools aren't used straight out of your
# pockets: take one out (Tab, pick it, E), walk up to what it's for, and the
# prompt there says "Use the crank". Only one thing in hand at a time; the
# torch keeps the other.

## What each tool is called in a prompt.
const TOOL_NAMES := {"crank": "the gear", "cellar_key": "the heavy key", "attic_key": "the iron key",
	"glovebox_key": "the little key", "claw_hammer": "the hammer", "bolt_cutters": "the bolt cutters",
	"fuel_can": "the fuel can", "spark_plug": "the spark plug", "breaker_handle": "the black handle",
	"garage_key": "the brass key on string", "shovel": "the spade"}
## What each thing in the world needs in your hand.
const NEEDS := {"clock": ["crank"], "cellar_door": ["cellar_key"], "attic_hatch": ["attic_key"],
	"truck": ["glovebox_key"], "back_door": ["claw_hammer"], "storm_doors": ["bolt_cutters"],
	"generator": ["fuel_can", "spark_plug"], "panel": ["breaker_handle"],
	"garage_door": ["garage_key"], "rollup_door": ["bolt_cutters"], "barn_door": ["bolt_cutters"], "gh_ring": ["shovel"]}

var equipped := ""


## Take a tool out of your pockets ("" puts it away).
func equip(id: String) -> void:
	equipped = id if (id == "" or has(id)) else ""
	if hands != null:
		hands.tool = equipped
	if equipped != "":
		_play(snd.cloth, -14.0)
		ui.show_item(String(TOOL_NAMES.get(equipped, equipped)))


## In your hand right now (not just somewhere in a pocket).
func held(id: String) -> bool:
	return equipped == id and has(id)


## Would `item` do something at `target` now?
func _wants(target: String, item: String) -> bool:
	match target:
		"clock":
			return flags.get("power_cut", false) and not flags.get("wound", false) and not flags.get("crank_fitted", false)
		"generator":
			return not flags.get("fueled", false) if item == "fuel_can" else not flags.get("plugged", false)
		"panel":
			return not flags.get("handle_fitted", false)
		"truck":
			return not flags.get("glovebox_open", false)
		"back_door":
			return player.global_position.z >= Farm.REAR and not flags.get("open_back", false)
		"storm_doors":
			return player.global_position.y >= -0.4 and not flags.get("open_storm", false)
		"garage_door":
			return not flags.get("open_garage", false)
		"rollup_door":
			return not flags.get("open_rollup", false)
		"barn_door":
			return not flags.get("open_barn", false)
		"gh_ring":
			return not flags.get("tin", false)
	return true


## Using something that needs a tool you have but left in your pocket: say so
## after whatever it says by itself.
func _need_hint(id: String) -> String:
	if not NEEDS.has(id):
		return ""
	for item in NEEDS[id]:
		if held(item):
			return ""
	for item in NEEDS[id]:
		if has(item) and _wants(id, item):
			return "You have %s in a pocket: take it out (%s)." % [TOOL_NAMES[item], GameSettings.key_text("inventory")]
	return ""


func _read(id: String) -> void:
	var n: Array = NOTES[id] if NOTES.has(id) else Ch1Story.NOTES[id]
	ui.read(n[0], n[1], id)
	player.enabled = false
	_play(snd.cloth, -10.0)


func _play(stream: AudioStream, db := 0.0, at = null) -> void:
	if _loading:
		return   # replaying a save: what happened then makes no sound now
	var a: Node
	db += Mix.ONE_SHOT
	if at == null:
		var p := AudioStreamPlayer.new()
		p.stream = stream
		p.volume_db = db
		add_child(p)
		p.play()
		a = p
	else:
		var p3 := OccludedAudio.make(self, stream, at, 5.0, 60.0, db)
		p3.play()
		a = p3
	get_tree().create_timer(6.0).timeout.connect(a.queue_free)


# ------------------------------------------------------------ using things

func _interact() -> void:
	if ui.reading:
		ui.close_paper()
		player.enabled = true
		var after = flags.get("after_read", null)
		flags.erase("after_read")
		if after != null:
			after.call()
		return
	if ui.inv_open or focus == null:
		return
	_use(focus.id)


func _use(id: String) -> void:
	if id.begins_with("journal_"):
		save_points.use(id)
		return
	var hint := _need_hint(id)
	if hint != "":
		var t := get_tree().create_timer(0.0)
		t.timeout.connect(func():
			if not ui.reading:
				ui.say((ui.message.text + "\n" if ui.message.text != "" and ui._msg_t > 0.0 else "") + hint, 5.0))
	if story.use(id):
		return
	var cut: bool = flags.get("power_cut", false)
	match id:
		"car":
			ui.say("" if flags.get("gate_closed", false) else "Postcard: (" + GameSettings.key_text("notes") + ").")
		"keypad":
			if cut:
				ui.say("No power.")
			else:
				_play(snd.click, -6.0)
				ui.say("Gate won't open." if flags.get("gate_closed", false) else "")
		"gate":
			ui.say("Gate shut." if flags.get("gate_closed", false) else "")
		"fridge":
			_give("fridge", "House rules (fridge)", "note")
			_read("fridge")
		"drawer":
			if _find_battery("drawer"):
				ui.say("A battery.")
			else:
				ui.say("Nothing.")
		"bath_cabinet":
			if _find_battery("bath_cabinet"):
				ui.say("Two batteries.")
				_find_battery("bath_cabinet_2")
			else:
				ui.say("Nothing.")
		"nightstand":
			if _find_battery("nightstand"):
				ui.say("A battery.", 4.0)
			else:
				ui.say("Nothing.")
		"chairs":
			flags.counted = flags.get("counted", 0) + 1
			ui.say("Seven." if flags.counted == 1 else "Seven.")
		"likeness_dining":
			if not has("dining_1989"):
				_give("dining_1989", "Likeness: dining room, 1989", "photo")
				ui.say("A photograph.")
			else:
				ui.say("")
		"polaroid_1":
			_give("polaroid_1", "Casey's Polaroid: day 1", "photo")
			_read("polaroid_1")
		"clock":
			if held("crank") and not flags.get("wound", false):
				flags.wound = true
				_play(snd.ring, 4.0, Vector3(-0.8, 1.5, -1.2))
				ui.say("A key drops inside the case.", 5.0)
				_give("cellar_key", "Heavy key", "item", "A heavy key, newer than the house.")
			elif flags.get("wound", false):
				ui.say("")
			else:
				ui.say("A gear is missing.")
		"bureau":
			_give("envelopes", "Envelopes, P.O. Box 19", "note")
			_read("envelopes")
			if not cut:
				flags.after_read = _power_cut
		"phone":
			if cut:
				ui.say("Dead.")
			else:
				_play(snd.dial, -8.0)
				ui.say("")
		"desk":
			_give("stubs", "Cheque stubs", "note")
			_give("sketch", "Walt's wiring sketch", "note")
			_read("stubs")
			flags.after_read = func(): _read("sketch")
		"cellar_door":
			if held("cellar_key") or flags.get("open", false):
				_open_door("cellar")
				ui.say("Unlocked.")
			else:
				ui.say("Locked.")
		"casey_bag":
			_give("casey_bag", "Envelope (Casey's bag)", "note")
			if not has("journal"):
				_give("journal", "Casey's journal", "item", "Casey's journal, half full. Sit somewhere quiet to write in it (that saves).")
				flags.after_read = func(): ui.say("Casey's journal.", 5.0)
			_read("casey_bag")
		"inventory":
			_give("inventory", "Orla's ledger page", "note")
			_read("inventory")
		"camera":
			ui.say("", 4.5)
		"landing_window":
			ui.say("", 4.0)
		"attic_hatch":
			if flags.get("open", false) or flags.get("open_attic", false) or held("attic_key"):
				_fade_to(info.attic_up)
			else:
				ui.say("Bolted from above.", 6.0)
		"attic_down":
			if not flags.get("open_attic", false):
				flags.open_attic = true
				ui.say("Unbolted.", 4.5)
			_fade_to(info.attic_down)
		"albums":
			ui.say("", 4.0)
		"trunk":
			ui.say("Four-digit lock.")
		"generator":
			ui.say("Needs fuel.")
		"breaker":
			ui.say("Fifth switch has no handle.", 4.0)
		"steel_door":
			ui.say("No handle.")
		"chute":
			ui.say("", 4.0)
			_fade_to(info.chute_out)
		"barn_bench":
			if _find_battery("barn_bench"):
				ui.say("A battery.", 4.0)
			else:
				ui.say("", 4.0)
		"winch":
			ui.say("Turn to lower the ladder. Loud.")
		"truck":
			if flags.get("glovebox_open", false):
				ui.say("Open.")
			elif held("glovebox_key"):
				flags.glovebox_open = true
				ui.say("Glovebox open.", 3.0)
				_find_battery("glovebox")
				_find_battery("glovebox_2")
				_give("glovebox", "Walt's card (glovebox)", "note")
				_read("glovebox")
			else:
				ui.say("Glovebox locked.")
		"pegboard":
			if not has("bolt_cutters"):
				_give("bolt_cutters", "Bolt cutters", "item", "Long-handled bolt cutters off Walt's pegboard.")
				flags.rain_due = true   # by the time you're back out, it's pouring (rain.gd)
				ui.say("Bolt cutters.", 4.5)
			else:
				ui.say("")
		"hammer":
			if not has("claw_hammer"):
				_give("claw_hammer", "Claw hammer", "item", "Walt's claw hammer. Good for pulling nails.")
				ui.say("Claw hammer.", 4.0)
			else:
				ui.say("")
		"back_door":
			if player.global_position.z < Farm.REAR:
				ui.say("Nailed shut.")
			elif held("claw_hammer"):
				ui.say("Boards off.", 5.0)
				_open_back()
			else:
				ui.say("Nailed shut.", 4.0)
		"storm_doors":
			if player.global_position.y < -0.4:
				ui.say("Chained.")
			elif held("bolt_cutters"):
				ui.say("Chain cut.", 4.5)
				_open_storm()
			else:
				ui.say("Chained.", 4.0)
		"foot_door":
			if player.global_position.z < -12.0:
				ui.say("Bolted.")
			else:
				ui.say("Unbolted.", 4.0)
				flags.open_foot = true
				_open_door("foot")
		"wardrobe_door":
			if player.global_position.z > -6.0:
				ui.say("", 4.5)
				flags.open_wardrobe = true
				_open_door("wardrobe")
			else:
				ui.say("")
		"laundry_chute":
			ui.say("", 4.5)
			_fade_to(info.chute_land)
		"coal_bin":
			ui.say("", 5.0)
		"crawl_panel":
			ui.say("", 4.0)
			_fade_to(info.attic_crawl)
		"crawl_back":
			_fade_to(info.eaves_in)
		"tunnel_ladder":
			if _bin_on_trap():
				ui.say("Blocked.", 4.0)
				_play(snd.get("thud", snd.cloth), -6.0)
			else:
				ui.say("", 3.5)
				_fade_to(info.tunnel_top)
		"barn_trap":
			if _bin_on_trap():
				ui.say("Blocked.", 4.0)
			else:
				ui.say("", 4.0)
				_fade_to(info.tunnel_bottom)
		"freezer":
			ui.say("")
		"pantry_shelves":
			if _find_battery("pantry"):
				ui.say("A battery.", 4.0)
			else:
				ui.say("", 4.0)
		"back_wardrobe":
			ui.say("")
		"garage_drawers":
			if _find_battery("garage_drawers"):
				ui.say("A battery.")
			else:
				ui.say("")
		"dining_hatch", "kitchen_hatch", "rug_hatch":
			var which := id.split("_")[0]
			if not flags.get("open_hatch_" + which, false):
				if hunt != null and hunt.hatch_ambush_opened(which):
					return   # it was right under the lid
				_open_hatch(which)
				if not flags.get("hatch_found_" + which, false):
					flags["hatch_found_" + which] = true
					ui.say("", 4.5)
			else:
				_drop_through(which)
		"dining_hatch_up", "kitchen_hatch_up", "rug_hatch_up":
			var which := id.split("_")[0]
			if not flags.get("open_hatch_" + which, false):
				_open_hatch(which)
				ui.say("", 3.5)
			_rise_through(which)
		"dining_lid", "kitchen_lid", "rug_lid":
			_close_hatch(id.split("_")[0])
		"root_gap":
			_squeeze_through(true)
		"crawl_root":
			_squeeze_through(false)
		"crawl_nest":
			if _find_battery("crawl_nest"):
				ui.say("A battery.", 5.0)
			else:
				ui.say("", 4.0)
		"crawl_hole":
			_squeeze_east(true)
		"crawl_hole_down":
			_squeeze_east(false)
		"crawl_vent":
			if not flags.get("open_vent", false):
				ui.say("Vent kicked out.", 5.0)
				_open_vent()
			else:
				ui.say("", 3.5)
				_fade_to(info.crawl.vent_out)
		"vent_well":
			if flags.get("open_vent", false):
				ui.say("", 3.5)
				_fade_to(info.crawl.vent_in, true)
			else:
				ui.say("", 5.0)
		"potting_bench":
			ui.say("", 4.0)


func _open_door_quiet(id: String) -> void:
	var d: Dictionary = info.doors[id]
	if _to_phys_door(d) == null:
		d.body.queue_free()
		d.node.rotation.y += 1.4


func _open_door(id: String) -> void:
	var d: Dictionary = info.doors[id]
	info.inter = info.inter.filter(func(it): return it.id != id + "_door")
	# unlocked, a door is just a door: swing it by hand from now on
	var pd := _to_phys_door(d)
	if pd != null:
		pd.w = 2.0
		return
	_play(snd.creak, -2.0, d.node.global_position)
	d.body.queue_free()
	var tw := create_tween()
	tw.tween_property(d.node, "rotation:y", 1.4, 0.8)


## Swap a locked door (a box on a pivot) for a PhysDoor in the same frame.
func _to_phys_door(d: Dictionary) -> PhysDoor:
	var n: Node3D = d.node
	var mesh: MeshInstance3D = null
	for k in n.get_children():
		if k is MeshInstance3D and (k as MeshInstance3D).mesh is BoxMesh:
			mesh = k
			break
	if mesh == null:
		return null
	var size: Vector3 = (mesh.mesh as BoxMesh).size
	if size.y < 1.5 or size.x < 0.6:
		return null
	var along := n.global_transform.basis.x.normalized()
	var hinge := n.global_position - along * size.x * 0.5 - Vector3(0, size.y * 0.5, 0)
	var pd := PhysDoor.make(world, hinge, along, size.x, size.y, 1.0, Props.mat("wood_dark"), 0.0)
	pd.noise = hands.noise
	n.queue_free()
	return pd


## Something you took out of a drawer, a cupboard or a pocket by hand.
func _take(id: String) -> void:
	if story.take(id):
		return
	if id.begins_with("bat:"):
		_find_battery(id.substr(4))
		match id:
			"bat:nightstand":
				ui.say("A battery.", 4.0)
			"bat:pantry_jar":
				ui.say("A battery.", 3.5)
			"bat:woodshed_tin":
				ui.say("A battery.", 3.5)
			"bat:bath_cabinet", "bat:bath_cabinet_2":
				ui.say("A battery.", 3.0)
			_:
				ui.say("A battery.", 2.0)
		return
	match id:
		"porch_note":
			flags.porch_note = true
			_give("porch_note", "Note from the tin", "note")
			_read("porch_note")
		"crank":
			_give("crank", "Clock gear", "item", "A brass gear, worn smooth on one side.")
			ui.say("Brass gear.", 3.0)
		"stubs":
			_give("stubs", "Cheque stubs", "note")
			_read("stubs")
		"sketch":
			_give("sketch", "Walt's wiring sketch", "note")
			_read("sketch")
		"glovebox_key":
			_give("glovebox_key", "Small brass key", "item", "Brass key. The jackdaw had it in its nest.")
			ui.say("Brass key.", 3.5)
		"casey_brick":
			_give("casey_brick", "Casey's note (behind the brick)", "note")
			_read("casey_brick")
		"coat_hall":
			ui.say("", 5.0)
		"coat_mud":
			ui.say("", 4.0)


## The feed bin still standing on the barn trapdoor?
func _bin_on_trap() -> bool:
	var bin = info.get("feed_bin")
	return bin != null and is_instance_valid(bin) and bin.t > 0.45


## The nailed back door: boards off, door open, for good.
func _open_back() -> void:
	flags.open_back = true
	if is_instance_valid(info.back_boards):
		info.back_boards.queue_free()
	_open_door("back")


## The storm doors: chain cut, both leaves thrown back, for good.
func _open_storm() -> void:
	flags.open_storm = true
	var st: Dictionary = info.storm
	_play(snd.creak, -2.0, Vector3(-4.5, 0.5, -18.8))
	st.chain.queue_free()
	st.body.queue_free()
	var tw := create_tween().set_parallel()
	tw.tween_property(st.leaves[0], "rotation:z", 1.9, 0.9)
	tw.tween_property(st.leaves[1], "rotation:z", -1.9, 0.9)
	info.inter = info.inter.filter(func(it): return it.id != "storm_doors")


## A crawlspace trapdoor: swung up on its hinges. An invisible kerb round the
## hole so you can't walk into it upright (you drop through it on purpose,
## _drop_through). It can be pulled shut again from either side.
func _open_hatch(which: String, animate := true) -> void:
	flags["open_hatch_" + which] = true
	var h: Dictionary = info.hatches[which]
	if h.has("block"):
		return
	var hole: Array = h.hole
	_play(snd.creak, -4.0, h.node.global_position)
	for k in h.rim:
		info.cracks.erase(k)
		k.queue_free()
	h.rim = []
	if h.has("tw") and h.tw != null:
		h.tw.kill()
	if animate:
		var tw := create_tween()
		h.tw = tw
		tw.tween_property(h.node, "rotation:z", 1.75, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	h.block = Props.collider(world, Vector3(hole[2] - hole[0], 0.8, hole[3] - hole[1]), Vector3((hole[0] + hole[2]) * 0.5, 0.4, (hole[1] + hole[3]) * 0.5))
	_sync_hatches()


## Swing the lid down: shut, with a thud the house can hear, and the light
## round its edges comes back. The creature can't use a shut hatch.
func _close_hatch(which: String, animate := true) -> void:
	if not flags.get("open_hatch_" + which, false):
		return
	flags["open_hatch_" + which] = false
	var h: Dictionary = info.hatches[which]
	if h.has("block"):
		h.block.queue_free()
		h.erase("block")
	if h.has("tw") and h.tw != null:
		h.tw.kill()
	var landed := func():
		var at: Vector3 = h.node.global_position
		_play(snd.get("thud", snd.knock), -2.0, at)
		player.made_sound.emit(at, 6.0, "thud")
		_dust(at + Vector3(0.3, -0.2, 0))
		_make_rim(h)
	if animate:
		var tw := create_tween()
		h.tw = tw
		tw.tween_property(h.node, "rotation:z", 0.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(landed)
	else:
		h.node.rotation.z = 0.0
		landed.call()
	_sync_hatches()


func _make_rim(h: Dictionary) -> void:
	var hole: Array = h.hole
	var w: float = hole[2] - hole[0]
	var d: float = hole[3] - hole[1]
	var cm: Material = info.crack_mat
	var rim := []
	for ez in [hole[1], hole[3]]:
		rim.append(Props.box(world, Vector3(w, 0.004, 0.016), Vector3(hole[0] + w * 0.5, -0.224, ez), cm))
	for ex in [hole[0], hole[2]]:
		rim.append(Props.box(world, Vector3(0.016, 0.004, d), Vector3(ex, -0.224, (hole[1] + hole[3]) * 0.5), cm))
	h.rim = rim
	info.cracks.append_array(rim)


func _inter_of(id: String) -> Dictionary:
	for it in info.inter:
		if it.id == id:
			return it
	return {}


## Prompts that depend on whether the trapdoor stands open or is shut.
func _sync_hatches() -> void:
	for which in info.hatches:
		var open: bool = flags.get("open_hatch_" + which, false)
		# lifting and shutting the lid is by hand now (HatchLid): the only prompt
		# left on top is the drop through an open one
		var lid := _inter_of(which + "_lid")
		if not lid.is_empty():
			lid.pos = Vector3(0, -80, 0)
		var down := _inter_of(which + "_hatch")
		if not down.is_empty():
			if not down.has("home"):
				down.home = down.pos
			down.pos = down.home if open else Vector3(0, -80, 0)
			down.prompt = "Drop down through the trapdoor"
		var up := _inter_of(which + "_hatch_up")
		if not up.is_empty():
			up.prompt = "Climb out through the trapdoor" if open else "Push the trapdoor up"


func _place_player(p: Vector3) -> void:
	player.global_position = p
	player.velocity = Vector3.ZERO


## Down through the hole, for real: step over the edge, drop a metre and land
## on your belly in the dirt. No fade.
func _drop_through(which: String) -> void:
	if _transit:
		return
	var h: Dictionary = info.hatches[which]
	var hole: Array = h.hole
	var cx: float = (hole[0] + hole[2]) * 0.5
	var cz: float = (hole[1] + hole[3]) * 0.5
	var floor_y: float = info.crawl.y + 0.05
	_transit = true
	player.enabled = false
	if h.has("block"):
		h.block.collision_layer = 0
	var from := player.global_position
	var tw := create_tween()
	tw.tween_method(func(t: float): _place_player(Vector3(lerpf(from.x, cx, t), lerpf(from.y, 0.05, t), lerpf(from.z, cz, t))), 0.0, 1.0, 0.3).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func(): player.set_crawl(true))
	tw.tween_method(func(t: float): _place_player(Vector3(cx, lerpf(0.05, floor_y, t), cz)), 0.0, 1.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		var at := Vector3(cx, floor_y, cz)
		_play(snd.get("thud", snd.knock), -3.0, at)
		player.made_sound.emit(at, 6.0, "thud")
		player.shake = maxf(player.shake, 0.35)
		_dust(at + Vector3(0, 0.1, 0))
		_end_transit(h)
		if not flags.get("crawled", false):
			flags.crawled = true
			ui.say("", 5.0))


## Up through the hole: pull yourself up and out onto the boards.
func _rise_through(which: String) -> void:
	if _transit:
		return
	var h: Dictionary = info.hatches[which]
	var hole: Array = h.hole
	var cx: float = (hole[0] + hole[2]) * 0.5
	var cz: float = (hole[1] + hole[3]) * 0.5
	var floor_y: float = info.crawl.y + 0.05
	var out: Vector3 = info.crawl[which + "_out"]
	_transit = true
	player.enabled = false
	if h.has("block"):
		h.block.collision_layer = 0
	var from := player.global_position
	_play(snd.get("cloth", snd.creak), -8.0, from)
	var tw := create_tween()
	tw.tween_method(func(t: float): _place_player(Vector3(lerpf(from.x, cx, t), lerpf(from.y, floor_y, t), lerpf(from.z, cz, t))), 0.0, 1.0, 0.3).set_trans(Tween.TRANS_SINE)
	tw.tween_method(_rise_step.bind(cx, cz, floor_y), 0.0, 1.0, 0.8).set_trans(Tween.TRANS_SINE)
	tw.tween_method(func(t: float): _place_player(Vector3(lerpf(cx, out.x, t), 0.05, lerpf(cz, out.z, t))), 0.0, 1.0, 0.3).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func(): _end_transit(h))


## The gap in the east stem wall, between the main cellar and the
## crawlspace: haul yourself up and in, or lower yourself down and out.
func _squeeze_east(up: bool) -> void:
	if _transit:
		return
	var wx: float = Farm.CRAWL[2] + 0.4        # at the wall's foot, cellar side
	var inx: float = Farm.CRAWL[2] - 0.7       # in under the floor
	var z: float = Farm.HOLE_Z
	var floor_y: float = info.crawl.y + 0.05
	var cel := Farm.CELLAR + 0.05
	_transit = true
	player.enabled = false
	_hole_block.collision_layer = 0
	var from := player.global_position
	_play(snd.get("cloth", snd.creak), -8.0, from)
	var tw := create_tween()
	if up:
		tw.tween_method(func(t: float): _place_player(from.lerp(Vector3(wx, cel, z), t)), 0.0, 1.0, 0.3).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(func(): player.set_crawl(true))
		tw.tween_method(func(t: float): _place_player(Vector3(wx, lerpf(cel, floor_y, t), z)), 0.0, 1.0, 0.8).set_trans(Tween.TRANS_SINE)
		tw.tween_method(func(t: float): _place_player(Vector3(lerpf(wx, inx, t), floor_y, z)), 0.0, 1.0, 0.6).set_trans(Tween.TRANS_SINE)
	else:
		tw.tween_method(func(t: float): _place_player(from.lerp(Vector3(inx, floor_y, z), t)), 0.0, 1.0, 0.25).set_trans(Tween.TRANS_SINE)
		tw.tween_method(func(t: float): _place_player(Vector3(lerpf(inx, wx, t), floor_y, z)), 0.0, 1.0, 0.6).set_trans(Tween.TRANS_SINE)
		tw.tween_method(func(t: float): _place_player(Vector3(wx, lerpf(floor_y, cel, t), z)), 0.0, 1.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(func():
			player.set_crawl(false)
			_play(snd.get("thud", snd.knock), -3.0, Vector3(wx, cel, z))
			player.made_sound.emit(Vector3(wx, cel, z), 5.0, "thud"))
	tw.tween_callback(func():
		_hole_block.collision_layer = Props.LAYER_WORLD
		_end_transit({}))


## The gap in the wall between the root cellar and the crawlspace: haul
## yourself up and in (up = true), or lower yourself down and out.
func _squeeze_through(up: bool) -> void:
	if _transit:
		return
	var x: float = Farm.ROOT_GAP_X
	var floor_y: float = info.crawl.y + 0.05
	var cel := Farm.CELLAR + 0.05
	_transit = true
	player.enabled = false
	_gap_block.collision_layer = 0
	var from := player.global_position
	_play(snd.get("cloth", snd.creak), -8.0, from)
	var tw := create_tween()
	if up:
		tw.tween_method(func(t: float): _place_player(from.lerp(Vector3(x, cel, -12.85), t)), 0.0, 1.0, 0.3).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(func(): player.set_crawl(true))
		tw.tween_method(func(t: float): _place_player(Vector3(x, lerpf(cel, floor_y, t), -12.85)), 0.0, 1.0, 0.8).set_trans(Tween.TRANS_SINE)
		tw.tween_method(func(t: float): _place_player(Vector3(x, floor_y, lerpf(-12.85, -11.5, t))), 0.0, 1.0, 0.5).set_trans(Tween.TRANS_SINE)
	else:
		tw.tween_method(func(t: float): _place_player(from.lerp(Vector3(x, floor_y, -11.7), t)), 0.0, 1.0, 0.3).set_trans(Tween.TRANS_SINE)
		tw.tween_method(func(t: float): _place_player(Vector3(x, floor_y, lerpf(-11.7, -12.85, t))), 0.0, 1.0, 0.5).set_trans(Tween.TRANS_SINE)
		tw.tween_method(func(t: float): _place_player(Vector3(x, lerpf(floor_y, cel, t), -12.85)), 0.0, 1.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(func():
			player.set_crawl(false)
			_play(snd.get("thud", snd.knock), -3.0, Vector3(x, cel, -12.85))
			player.made_sound.emit(Vector3(x, cel, -12.85), 5.0, "thud"))
	tw.tween_callback(func():
		_gap_block.collision_layer = Props.LAYER_WORLD
		_end_transit({}))


## Room to stand: nothing solid in the 1.7 m above you. Coming out of the
## crawlspace you only get up once you're somewhere you fit (the cellar floor,
## not still in the gap in the wall).
func _headroom() -> bool:
	var from := player.global_position + Vector3(0, 0.3, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, 1.5, 0), 1)
	q.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _rise_step(t: float, cx: float, cz: float, floor_y: float) -> void:
	_place_player(Vector3(cx, lerpf(floor_y, 0.05, t), cz))
	if t > 0.7 and player.crawling:
		player.set_crawl(false)


func _end_transit(h: Dictionary) -> void:
	_transit = false
	player.enabled = true
	if h.has("block") and is_instance_valid(h.block):
		h.block.collision_layer = Props.LAYER_WORLD


## The vent grille, kicked out into the well. Loud.
func _open_vent() -> void:
	if flags.get("open_vent", false):
		return
	flags.open_vent = true
	var v: Dictionary = info.vent
	_play(snd.knock, 2.0, v.node.global_position)
	v.body.queue_free()
	var tw := create_tween()
	tw.tween_property(v.node, "position", v.node.position + Vector3(-0.55, -0.3, 0.0), 0.35).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(v.node, "rotation:z", 1.45, 0.35)
	player.made_sound.emit(v.node.global_position, 14.0, "bang")


## Under the floor: down on your belly while you're in there (and up again
## when you drop out into the cellar), and every so often something walks
## across the boards above you. Each step creaks, sifts dust down and puts
## the cracks under it in shadow.
func _tick_crawl(delta: float) -> void:
	var cr: Dictionary = info.crawl
	var p := player.global_position
	var r: Rect2 = cr.rect
	var under: bool = r.has_point(Vector2(p.x, p.z)) and p.y > cr.y - 0.3 and p.y < -0.5
	if not _hatch_synced:
		_hatch_synced = true
		_sync_hatches()
	if _transit:
		return
	player.crawl_hold = under
	if under and not _crawl_hinted and player.enabled:
		_crawl_hinted = true
		ui.say("Hold " + GameSettings.key_text("crouch") + " to crawl. Let go to lie still.", 5.0)
	if player.crawling and not under and player.hidden == "" and _headroom():
		player.set_crawl(false)
	elif under and not player.crawling:
		player.set_crawl(true)
	for k in _dimmed.keys():
		_dimmed[k] -= delta
		if _dimmed[k] <= 0.0:
			if is_instance_valid(k):
				k.visible = true
			_dimmed.erase(k)
	if not player.crawling:
		return
	if _over.is_empty():
		_over_t -= delta
		if _over_t <= 0.0:
			_over_t = randf_range(9.0, 20.0)
			# from somewhere near you, across, in a straight line
			var a := Vector3(p.x + randf_range(-2.0, 2.0), 0.0, p.z + randf_range(-2.5, 2.5))
			var dir := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
			_over = {"pos": a - dir * 2.0, "dir": dir, "n": randi_range(4, 7), "t": 0.0}
		return
	_over.t -= delta
	if _over.t > 0.0:
		return
	_over.t = randf_range(0.7, 0.95)
	_over.pos += _over.dir * 0.75
	_over.n -= 1
	var at: Vector3 = _over.pos
	if r.has_point(Vector2(at.x, at.z)):
		_play(snd.step, -3.0, at + Vector3(0, -0.1, 0))
		if randf() < 0.6:
			_play(snd.board, -10.0, at)
		for c in info.cracks:
			if c.visible and Vector2(c.global_position.x - at.x, c.global_position.z - at.z).length() < 0.5:
				c.visible = false
				_dimmed[c] = 0.55
		_dust(at + Vector3(0, -0.23, 0))
	if _over.n <= 0:
		_over = {}


func _dust(at: Vector3) -> void:
	var d := CPUParticles3D.new()
	d.one_shot = true
	d.amount = 14
	d.lifetime = 1.4
	d.explosiveness = 0.8
	d.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	d.emission_box_extents = Vector3(0.25, 0.01, 0.25)
	d.direction = Vector3.DOWN
	d.spread = 15.0
	d.initial_velocity_min = 0.05
	d.initial_velocity_max = 0.2
	d.gravity = Vector3(0, -0.4, 0)
	var q := QuadMesh.new()
	q.size = Vector2(0.012, 0.012)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(0.55, 0.48, 0.38)
	q.material = mat
	d.mesh = q
	add_child(d)
	d.global_position = at
	d.emitting = true
	get_tree().create_timer(2.0).timeout.connect(d.queue_free)


## `--open`: every shortcut already opened, for walking the greybox.
func _open_shortcuts() -> void:
	_open_back()
	_open_storm()
	_open_hatch("dining")
	_open_hatch("kitchen")
	_open_vent()
	flags.open_foot = true
	_open_door("foot")
	flags.open_wardrobe = true
	_open_door("wardrobe")
	flags.open_attic = true
	story.open_all()


func _fade_to(pos: Vector3, crawl := false) -> void:
	player.enabled = false
	var tw := create_tween()
	tw.tween_property(ui.fade, "color:a", 1.0, 0.35)
	tw.tween_callback(func(): player.set_crawl(crawl); player.global_position = pos; player.velocity = Vector3.ZERO)
	tw.tween_property(ui.fade, "color:a", 0.0, 0.45)
	tw.tween_callback(func(): player.enabled = true)


# ------------------------------------------------------------ events

func _close_gate() -> void:
	flags.gate_closed = true
	_gate_t = 0.0
	_gate_audio.stream = snd.drone
	_gate_audio.play()
	ui.say("The gate is closing.", 4.0)
	if not _indoors():
		player.nudge_to(info.gate_pos + Vector3(0, -0.3, 0), 1.1)


func _tick_gate(delta: float) -> void:
	if _gate_t < 0.0:
		return
	_gate_t += delta
	var k := smoothstep(0.0, 6.0, _gate_t)
	for side in ["gate_l", "gate_r"]:
		var g: Dictionary = info[side]
		g.node.rotation.y = lerpf(g.side * -1.45, 0.0, k)
	if _gate_t >= 6.0:
		_gate_t = -1.0
		_gate_audio.stop()
		_play(snd.knock, 6.0, info.gate_pos + Vector3(0, 0, 0.5))


## The lights go, all of them: the house, the yard, the keypad.
func _power_cut() -> void:
	flags.power_cut = true
	story.tells_sync()
	var tw := create_tween()
	for i in 3:
		tw.tween_callback(func(): _set_power(false))
		tw.tween_interval(0.08 + i * 0.05)
		tw.tween_callback(func(): _set_power(true))
		tw.tween_interval(0.15)
	tw.tween_callback(func(): _set_power(false); _play(snd.pop, -2.0))
	tw.tween_interval(1.2)
	tw.tween_callback(func(): ui.say("Power out.", 5.0))
	# in the dark, upstairs, the landing chair moves: to the top of the
	# stairs, facing whoever comes up. One soft scrape overhead.
	tw.tween_interval(4.0)
	tw.tween_callback(_move_landing_chair)


func _move_landing_chair() -> void:
	var c: Node3D = info.landing_chair
	if player.global_position.y > 2.0:
		return  # never while you're up there
	_play(snd.board, -12.0, c.global_position)
	c.position = Vector3(0.9, c.position.y, -10.7)
	c.rotation.y = 0.0


## The quiet chapter keeps the yard dark until the generator runs.
func f_calm_dark() -> bool:
	return flags.get("calm", false) and not flags.get("gen_on", false)


func _set_power(on: bool) -> void:
	for l in info.lights:
		# the rooms you left switched off stay off through the flicker
		l.node.visible = on and (story == null or story.calm == null or story.calm.wants_on(l.node) or not on)
	for l in info.yard_lights:
		l.node.visible = on and not (story != null and story.calm != null and f_calm_dark())
	info.keypad_led.visible = on
	# between the floorboards: lamplight, or only the moon from the windows
	(info.crack_mat as StandardMaterial3D).albedo_color = Color(0.8, 0.58, 0.32) if on else Color(0.16, 0.18, 0.24)


# ------------------------------------------------------------ saving

## Everything about this playthrough that isn't a door, drawer or carried
## thing (those save themselves, see SaveGame).
func save_state() -> Dictionary:
	var f := {}
	for k in flags:
		if not (flags[k] is Callable):
			f[k] = flags[k]
	var c: Node3D = info.landing_chair
	return {
		"flags": f, "items": items.duplicate(true), "batteries": batteries,
		"battery": player.battery, "light_on": player.light_on,
		"pos": player.global_position, "yaw": player.yaw, "pitch": player.pitch,
		"crawling": player.crawling, "t": t, "night": night,
		"chair": [c.position, c.rotation.y],
	}


## Back to a saved moment: the house as it was built, then everything the
## flags say has happened since, done again without a sound.
func load_state(d: Dictionary) -> void:
	_loading = true
	var f: Dictionary = d.get("flags", {})
	if f.get("open_back", false):
		_open_back()
	if f.get("open_storm", false):
		_open_storm()
	for which in info.hatches:
		if f.get("open_hatch_" + which, false):
			_open_hatch(which)
	_sync_hatches()
	if f.get("open_vent", false):
		_open_vent()
	for door in ["foot", "wardrobe"]:
		if f.get("open_" + door, false):
			_open_door(door)
	if f.get("gate_closed", false):
		for side in ["gate_l", "gate_r"]:
			info[side].node.rotation.y = 0.0
	if f.get("power_cut", false):
		_set_power(false)
	flags = f.duplicate(true)
	items = (d.get("items", []) as Array).duplicate(true)
	if f.get("jackdaw_gone", false) and info.has("jackdaw"):
		info.jackdaw.set_gone(has("glovebox_key"))
	batteries = int(d.get("batteries", 0))
	_battery_item()
	player.battery = float(d.get("battery", player.battery))
	player.light_on = bool(d.get("light_on", true))
	t = float(d.get("t", t))
	night = float(d.get("night", night))
	var chair: Array = d.get("chair", [])
	if chair.size() == 2:
		info.landing_chair.position = chair[0]
		info.landing_chair.rotation.y = chair[1]
	player.set_crawl(bool(d.get("crawling", false)))
	player.global_position = d.get("pos", player.global_position)
	player.velocity = Vector3.ZERO
	player.yaw = float(d.get("yaw", player.yaw))
	player.pitch = float(d.get("pitch", player.pitch))
	story.restore()
	_loading = false


## Save now (a save point calls this). False if it couldn't write.
func save_game() -> bool:
	var ok := SaveGame.write(self)
	if ok:
		ui.flash_save()
	return ok


## Rebuild the chapter and continue from the last save.
func load_game() -> void:
	get_tree().set_meta("load_save", true)
	get_tree().set_meta("boot_scene", "res://chapter1.tscn")
	get_tree().change_scene_to_file("res://boot.tscn")
