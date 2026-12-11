extends Node
## Playtest menu for the creature (backtick ` to open or close, Esc closes).
## Sets up a situation in one click so you don't have to walk into it each
## time: tail me, noise at each alert level, a thrown object, a hunt, a chase,
## a disguise next to you, the relocate, a grab attempt through a ceiling;
## plus teleport to a room and give items. Always on in the normal build
## (the key is not bound to anything else). The small readout at the top
## shows the creature's state, goal and alert level while the menu has been
## opened; the menu's "Readout" button hides it.

var g: FarmHunt
var c
var layer: CanvasLayer
var panel: PanelContainer
var readout: Label
var status: Label
var _prev_mouse := Input.MOUSE_MODE_CAPTURED
var _open := false
var _was_enabled := true
var _show_readout := true
var _grab_probe := 0.0   # >0: a "grab through the ceiling" test is running
var _grab_blocked := 0
var views := {}          # name -> bool: the debug views
var _rings: Array = []   # [pos, reach, age] noise events drawn as expanding rings
var _env_saved := {}
var scroll: ScrollContainer
var view_grid: GridContainer
var bot: Node = null
var log_label: Label
var _prev_state := ""
var _prev_goal := ""
var _prev_lvl := ""
var _prev_seen := false
var watch := false          # the clean top-down watch view (backslash)
var view_mode := 0         # 0 top-down, 1 through the bot's eyes, 2 through the creature's
var watch_target := 0       # 0 both, 1 the bot, 2 the creature
var watch_h := 24.0
var _cut_list: Array = []   # [MeshInstance3D, min y, was visible]
var _cut_floor := -99.0
var _watch_started_bot := false
var _watch_prev_views := {}
var spec := 0            # 0 off, 1 follow the creature, 2 top-down
var spec_cam: Camera3D
var _lines: MeshInstance3D
var _spec_yaw := 0.0

const ITEMS := [
	["bolt_cutters", "Bolt cutters", "item"], ["claw_hammer", "Claw hammer", "item"],
	["shovel", "Spade", "item"], ["fuel_can", "Fuel can", "item"], ["spark_plug", "Spark plug", "item"],
	["garage_key", "Garage key", "item"], ["cellar_key", "Cellar key", "item"],
	["crank", "Clock crank", "item"], ["breaker_handle", "Switch handle (Casey's tin)", "item"],
	["glovebox_key", "Small brass key", "item"], ["journal", "Casey's journal", "item"],
]


func setup(game: FarmHunt) -> void:
	g = game
	c = game.c
	process_priority = 100   # after the chapter's own light and fog updates
	layer = CanvasLayer.new()
	layer.layer = 60
	# window resolution, outside the 320x180 game SubViewport: a layer on the
	# root window itself (a custom_viewport layer inside the game corrupted
	# memory at quit)
	get_tree().root.add_child.call_deferred(layer)
	tree_exiting.connect(layer.queue_free)
	readout = Label.new()
	readout.position = Vector2(8, 4)
	readout.add_theme_font_size_override("font_size", 13)
	readout.add_theme_color_override("font_color", Color(1.0, 0.85, 0.6))
	readout.add_theme_color_override("font_outline_color", Color.BLACK)
	readout.add_theme_constant_override("outline_size", 3)
	readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	readout.visible = false
	layer.add_child(readout)
	_build_panel()
	log_label = Label.new()
	log_label.position = Vector2(8, 360)
	log_label.add_theme_font_size_override("font_size", 12)
	log_label.add_theme_color_override("font_color", Color(0.85, 1.0, 0.85))
	log_label.add_theme_color_override("font_outline_color", Color.BLACK)
	log_label.add_theme_constant_override("outline_size", 3)
	log_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	log_label.visible = false
	layer.add_child(log_label)
	spec_cam = Camera3D.new()
	spec_cam.far = 120.0
	spec_cam.fov = 70.0
	add_child(spec_cam)
	_lines = MeshInstance3D.new()
	_lines.mesh = ImmediateMesh.new()
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.vertex_color_use_as_albedo = true
	lm.no_depth_test = true
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_lines.material_override = lm
	_lines.visible = false
	add_child(_lines)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dbgscenario="):
			_auto(a.substr(14))


## Dev: run one scenario a few seconds after load (`-- --dbgscenario=tail`).
func _auto(name: String) -> void:
	await get_tree().create_timer(6.0).timeout
	_show_readout = true
	_seen_open = true
	match name:
		"tail": _tail_me()
		"hear": _noise(0.25)
		"investigate": _noise(0.6)
		"track": _noise(0.95)
		"thrown": _thrown()
		"hunt": _hunt()
		"chase": _chase()
		"near": _near()
		"relocate": _relocate()
		"grab": _grab_wall()
		"grabtime":
			var gs: Node = null
			for n in c.get_children():
				if n.get_script() == load("res://scripts/grab_scare.gd"):
					gs = n
			for kd in ["chase", "ambush", "hiding", "wall"]:
				var t0 := Time.get_ticks_usec()
				gs.play(kd)
				print("DBG grab play(", kd, ") took ms: ", (Time.get_ticks_usec() - t0) / 1000.0)
				await get_tree().process_frame
				await get_tree().process_frame
				print("DBG   ...plus first frames ms: ", (Time.get_ticks_usec() - t0) / 1000.0)
				gs._clear()
				gs.kind = ""
		"watch":
			_set_watch(true)
			Engine.time_scale = 4.0
			await get_tree().create_timer(5.0).timeout
			get_tree().root.get_texture().get_image().save_png("/tmp/dbg_watch1.png")
			watch_target = 1
			_cut_floor = -99.0
			c.player.global_position = Vector3(-1.0, -2.5, -9.0)
			await get_tree().create_timer(2.0).timeout
			get_tree().root.get_texture().get_image().save_png("/tmp/dbg_watch2.png")
		"povs":
			_tail_me()
			_set_watch(true)
			Engine.time_scale = 2.0
			await get_tree().create_timer(4.0).timeout
			_apply_view(1)
			await get_tree().create_timer(1.0).timeout
			get_tree().root.get_texture().get_image().save_png("/tmp/dbg_pov_bot.png")
			_apply_view(2)
			await get_tree().create_timer(1.5).timeout
			get_tree().root.get_texture().get_image().save_png("/tmp/dbg_pov_creature.png")
			_apply_view(0)
			await get_tree().create_timer(1.0).timeout
			_set_watch(false)
		"menu":
			_set_open(true)
			await get_tree().create_timer(1.0).timeout
			get_tree().root.get_texture().get_image().save_png("/tmp/dbg_menu_%d.png" % get_tree().root.size.x)
		"ambush":
			await _ambush_scenario(true)
		"flee":
			_toggle_bot(true)
			Engine.time_scale = 3.0
			for trial in 7:
				var m := _fresh(-1, 9.0, 16.0)
				if m == null:
					break
				m.state = Mimic.State.CRAWLING
				m.set_exposed(1.0)
				m._caught_out()
				bot.mode = "flee"
				bot.mode_t = 7.0
				bot._flee_goal(m)
				print("DBG trial ", trial, " habit before %.1f dist %.1f" % [g.brain.flee_habit, c.player.global_position.distance_to(m.global_position)])
				await get_tree().create_timer(4.5).timeout
				print("DBG   after: state ", Mimic.State.keys()[m.state], " goal ", m.goal_kind, " habit %.1f" % g.brain.flee_habit)
				await get_tree().create_timer(6.0).timeout
				g.state = FarmHunt.PLAYING
		"bot":
			_toggle_bot(true)
			Engine.time_scale = 4.0
		"views":
			for v in ["cone", "noise", "path", "spots", "heat", "shortcuts", "xray", "fullbright"]:
				_set_view(v, true)
			_tail_me()
			await get_tree().create_timer(3.0).timeout
			get_tree().root.get_texture().get_image().save_png("/tmp/dbg_views.png")
			await get_tree().create_timer(0.5).timeout
			_cycle_spectate()
			_cycle_spectate()
			await get_tree().create_timer(1.5).timeout
			get_tree().root.get_texture().get_image().save_png("/tmp/dbg_top.png")
		"spec": _cycle_spectate()
		"spectop":
			_cycle_spectate()
			_cycle_spectate()
	print("DBG scenario ", name, ": ", status.text)
	for i in 14:
		await get_tree().create_timer(1.0).timeout
		print("DBG ", readout.text, " | ", status.text)


func _build_panel() -> void:
	panel = PanelContainer.new()
	panel.position = Vector2(12, 12)
	panel.visible = false
	layer.add_child(panel)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	var title := Label.new()
	title.text = "Creature test menu   (` or Esc to close)"
	box.add_child(title)
	_section(box, "Behaviour (the creature is replaced by a fresh one each time)")
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	_btn(grid, "Lighting: dither / smooth", _flip_lighting)
	_btn(grid, "Tail me from behind", _tail_me)
	_btn(grid, "Hear: a faint noise", func(): _noise(0.25))
	_btn(grid, "Investigate: a noise to go and look at", func(): _noise(0.6))
	_btn(grid, "Track: it follows the racket", func(): _noise(0.95))
	_btn(grid, "Investigate a thrown object", _thrown)
	_btn(grid, "Start a hunt (groan, then prowl)", _hunt)
	_btn(grid, "Chase me now", _chase)
	_btn(grid, "Disguise near me (5 m)", _near)
	_btn(grid, "Lost you: go and relocate", _relocate)
	_btn(grid, "Grab attempt through the ceiling", _grab_wall)
	_btn(grid, "Creature off / on", _toggle_off)
	_btn(grid, "Remove creature", _remove)
	_section(box, "Views")
	var vg := GridContainer.new()
	view_grid = vg
	vg.columns = 3
	box.add_child(vg)
	for v in [["fullbright", "Fullbright, no film"], ["cone", "Its vision cone + line of sight"],
			["noise", "Noise rings"], ["path", "Path + target"], ["spots", "Disguise + hide spots"],
			["heat", "Learned heat map"], ["shortcuts", "Shortcut routes"], ["wire", "Wireframe"],
			["xray", "See creature through walls"]]:
		var cb := CheckButton.new()
		cb.text = v[1]
		cb.focus_mode = Control.FOCUS_ALL
		cb.toggled.connect(func(on: bool): _set_view(v[0], on))
		vg.add_child(cb)
	_section(box, "You")
	var row := HBoxContainer.new()
	box.add_child(row)
	var tp := OptionButton.new()
	tp.add_item("Teleport to...")
	for r in g.c.info.rooms:
		tp.add_item(String(r.id))
	tp.item_selected.connect(_teleport)
	row.add_child(tp)
	var gi := OptionButton.new()
	gi.add_item("Give item...")
	for it in ITEMS:
		gi.add_item(it[1])
	gi.item_selected.connect(func(i: int):
		if i > 0:
			c._give(ITEMS[i - 1][0], ITEMS[i - 1][1], ITEMS[i - 1][2])
			_say("Gave: " + ITEMS[i - 1][1]))
	row.add_child(gi)
	var row2 := HBoxContainer.new()
	box.add_child(row2)
	var god := CheckButton.new()
	god.text = "God mode"
	god.focus_mode = Control.FOCUS_ALL
	god.toggled.connect(func(on: bool):
		g.god = on
		_say("God mode " + ("on: it can grab you, but you carry on" if on else "off")))
	row2.add_child(god)
	var fly := CheckButton.new()
	fly.text = "Fly / noclip"
	fly.focus_mode = Control.FOCUS_ALL
	fly.toggled.connect(func(on: bool):
		c.player.fly = on
		c.player.collision_mask = 0 if on else (1 | 2)
		_say("Fly " + ("on: move toward where you look, through walls" if on else "off")))
	row2.add_child(fly)
	_btn(row2, "Full torch + 3 batteries", func():
		c.player.battery = 1.0
		c.batteries += 3
		_say("Torch full, +3 batteries"))
	_btn(row2, "Spectate: off / follow / top-down", _cycle_spectate)
	_btn(row2, "Lights: off / on", _toggle_lights)
	_btn(row2, "Night now", func():
		c.t = maxf(c.t, 130.0)
		c.night = 1.0
		_say("Night"))
	_btn(row2, "Dusk now (darkens again in ~2 min)", func():
		c.night = 0.0
		c.t = 0.0
		_say("Dusk"))
	_btn(row2, "Readout on/off", func(): _show_readout = not _show_readout)
	_btn(row2, "Creature log", func(): _say("Log: " + ProjectSettings.globalize_path(FarmHunt.LOG_PATH)))
	var row3 := HBoxContainer.new()
	box.add_child(row3)
	var bt := CheckButton.new()
	bt.text = "Bot player (autopilot)"
	bt.focus_mode = Control.FOCUS_ALL
	bt.toggled.connect(_toggle_bot)
	row3.add_child(bt)
	for sp in [0.25, 1.0, 2.0, 4.0]:
		_btn(row3, "%sx" % sp, func():
			Engine.time_scale = sp
			_say("Speed %sx" % sp))
	status = Label.new()
	status.text = ""
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.x = 300.0
	box.add_child(status)
	get_tree().root.size_changed.connect(_fit)
	_fit()


## The window can be any size (and the editor's embedded game view is
## small): the menu is sized to it, scrolls, and uses a font that fits.
func _fit() -> void:
	if panel == null:
		return
	var win := Vector2(get_tree().root.size)
	var th := Theme.new()
	th.default_font_size = int(clampf(win.y / 50.0, 11.0, 18.0))
	panel.theme = th
	view_grid.columns = 3 if win.x >= 1100.0 else 2
	scroll.custom_minimum_size = Vector2(minf(win.x - 30.0, 820.0), minf(win.y - 30.0, 700.0))
	panel.reset_size()
	panel.position = Vector2(12, 12)


func _section(box: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color(0.8, 0.8, 0.5))
	box.add_child(l)


func _btn(parent: Control, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(cb)
	parent.add_child(b)


## Dither lighting <-> smooth lighting, live (also the `;` key).
func _flip_lighting() -> void:
	GameSettings.dither = not GameSettings.dither
	GameSettings.apply()
	g.say("Lighting: " + ("dither" if GameSettings.dither else "smooth"), 2.0)


func _say(t: String) -> void:
	status.text = t


# ------------------------------------------------------------ open / close

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_QUOTELEFT or (_open and event.keycode == KEY_ESCAPE):
		_set_open(not _open)
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_SEMICOLON:
		_flip_lighting()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_BACKSLASH:
		_set_watch(not watch)
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_BRACKETLEFT and (watch or bot != null):
		if not watch:
			_set_watch(true)
		_apply_view((view_mode + 1) % 3)
		get_viewport().set_input_as_handled()
	elif watch and event.keycode == KEY_BRACKETRIGHT:
		watch_target = (watch_target + 1) % 3
		_cut_floor = -99.0
		g.say("Watching: " + ["bot and creature", "the bot", "the creature"][watch_target], 2.0)
	elif watch and event is InputEventKey and event.keycode in [KEY_EQUAL, KEY_MINUS, KEY_KP_ADD, KEY_KP_SUBTRACT]:
		watch_h = clampf(watch_h + (-4.0 if event.keycode in [KEY_EQUAL, KEY_KP_ADD] else 4.0), 8.0, 60.0)


func _first_button(n: Node) -> Control:
	for ch in n.get_children():
		if ch is Button and not (ch is OptionButton):
			return ch
		var r := _first_button(ch)
		if r != null:
			return r
	return null


func _set_open(v: bool) -> void:
	_open = v
	panel.visible = v
	if v:
		_prev_mouse = Input.mouse_mode
		_was_enabled = c.player.enabled
		c.player.enabled = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_show_readout = true
		_fit()
		# the cursor can be out of step with the window after capture mode
		# (the editor's embedded game view): put it in a known place
		await get_tree().process_frame
		if Bg.may_grab():
			Input.warp_mouse(Vector2(get_tree().root.size) * 0.5)
		var fb := _first_button(panel)
		if fb != null:
			fb.grab_focus()
	else:
		c.player.enabled = _was_enabled and spec == 0
		c._grab_mouse()


# ------------------------------------------------------------ scenarios

## Replace the creature with a new one hiding at spot i (or the best far one).
func _fresh(spot := -1, far_min := 10.0, far_max := 40.0) -> Mimic:
	for m in g.mimics:
		m._release_spot()
		m.queue_free()
	g.mimics.clear()
	g.spot_owner.clear()
	var pp: Vector3 = c.player.global_position
	if spot < 0:
		var options := []
		for i in g.spots.size():
			var d: float = pp.distance_to(g.spots[i].pos)
			if g.spot_usable(i) and d >= far_min and d <= far_max and absf(g.spots[i].pos.y - pp.y) < 1.5:
				options.append(i)
		if options.is_empty():
			for i in g.spots.size():
				if g.spot_usable(i) and pp.distance_to(g.spots[i].pos) >= far_min:
					options.append(i)
		if options.is_empty():
			_say("No free spot for the creature.")
			return null
		spot = options.pick_random()
	g._armed = true
	g.state = FarmHunt.PLAYING
	g.belief.seed_arrival()
	var m := Mimic.new()
	g.add_child(m)
	m.setup(g)
	m.place_at(spot)
	g.mimics.append(m)
	g.hunt_cd = 999.0   # no surprise hunts on top of the scenario
	return m


func _hunting(far_min := 10.0, far_max := 30.0) -> Mimic:
	var m := _fresh(-1, far_min, far_max)
	if m == null:
		return null
	m.hunt_wind = 0.0
	m._start_hunt()
	m.hunt_t = 120.0
	m.listen_t = 0.0
	m.alert = 0.0
	return m


func _tail_me() -> void:
	var m := _hunting(11.0, 20.0)
	if m == null:
		return
	m.alert = 1.1
	m._last_ear = c.player.global_position
	m._go(c.player.global_position, "track")
	_say("Tailing you: walk about, keep quiet to lose it, turn round to freeze it.")


func _noise(level: float) -> void:
	var m := _hunting(9.0, 16.0)
	if m == null:
		return
	m.alert = level
	m._last_ear = c.player.global_position
	g.make_sound(c.player.global_position, 18.0, "debug")
	_say("Alert %.2f (hear 0.2 / investigate 0.5 / track 0.9). Stay put or move." % level)


func _thrown() -> void:
	var m := _hunting(14.0, 26.0)
	if m == null:
		return
	var p: Vector3 = c.player.global_position
	var ang := randf() * TAU
	var at := p + Vector3(cos(ang), 0, sin(ang)) * 7.0
	g.make_sound(at, 14.0, "thrown")
	m.alert = 0.6
	m._last_ear = at
	_say("Something clattered 7 m away. Watch whether it goes there.")


func _hunt() -> void:
	var m := _fresh(-1, 14.0, 40.0)
	if m == null:
		return
	m.begin_hunt()
	_say("Hunt: groan, then it unfolds and prowls.")


func _chase() -> void:
	var m := _hunting(6.0, 14.0)
	if m == null:
		return
	m._start_chase()
	_say("Chasing you.")


func _near() -> void:
	var m := _fresh(_nearest_spot(3.0, 7.0))
	if m != null:
		_say("It's folded into a prop nearby. Which one?")


func _nearest_spot(lo: float, hi: float) -> int:
	var pp: Vector3 = c.player.global_position
	var best := -1
	var best_d := INF
	for i in g.spots.size():
		var d: float = pp.distance_to(g.spots[i].pos)
		if g.spot_usable(i) and d >= lo and d <= hi and absf(g.spots[i].pos.y - pp.y) < 1.2 and d < best_d:
			best = i
			best_d = d
	return best


func _relocate() -> void:
	var m := _fresh(-1, 18.0, 45.0)
	if m == null:
		return
	g.far_t = g.far_after() + 1.0
	g._reloc_cd = 0.0
	if g.director != null:
		g.director.force_relax()
		g.director.phase = Director.Phase.BUILD
	_say("It's been far from you too long: it should set off to find you.")


## The cellar creature charges at you while you stand over it: a ceiling is
## between you, so the grab must not happen.
func _grab_wall() -> void:
	var cellar = null
	for r in g.c.info.rooms:
		if float(r.get("y0", 0.0)) < -1.5 and String(r.id) != "crawlspace":
			cellar = r
			break
	var p: Vector3 = c.player.global_position
	var m := _hunting(30.0, 99.0)
	if m == null:
		return
	m.set_process(true)
	m.global_position = Vector3(p.x, p.y - 2.7, p.z)
	m.state = Mimic.State.CHARGING
	m.charge_t = 0.5
	_grab_probe = 6.0
	_grab_blocked = 0
	_say("It charges from 2.7 m below you for 6 s. You should NOT be grabbed." if cellar != null else "Charging from below you (no cellar found).")


## Off: the real scripted power cut (flicker, then dark, the story's own
## flags). On: the power back and the cut flag cleared.
func _toggle_lights() -> void:
	if c.flags.get("power_cut", false):
		c.flags.power_cut = false
		c._set_power(true)
		_say("Lights on")
	else:
		c._power_cut()
		_say("Lights off (power cut)")


## The creature lies in wait beside a doorway on the bot's route; the bot
## walks through. `record`: cycles the camera (top-down, bot eyes, creature eyes).
func _ambush_scenario(record := false) -> void:
	_fresh(-1, 30.0, 99.0)
	var found := {}
	for r in g.rooms:
		if r.get("yard", false):
			continue
		var rc: Rect2 = r.rect
		c.player.global_position = Vector3(rc.get_center().x, float(r.y) + 0.1, rc.get_center().y)
		await get_tree().physics_frame
		found = g.pick_ambush(g.mimics[0], true)
		if not found.is_empty():
			break
	if found.is_empty():
		_say("No doorway ambush spot found from any room.")
		return
	var m: Mimic = g.mimics[0]
	g.hunt_cd = 999.0
	# every door standing open, so the walk-through isn't about door handling
	for dr in PhysDoor.doors:
		if is_instance_valid(dr) and not dr.small and dr.is_shut() and not dr.barred():
			dr.quick(c.player.camera)
	await get_tree().create_timer(1.5).timeout
	m.global_position = found.spot
	m._start_hunt()
	m.hunt_t = 120.0
	m._amb_door = found.door
	m._amb_spot = found.spot
	m.goal_kind = "ambush"
	m.path = PackedVector3Array()
	m.path_i = 0
	if bot == null:
		_toggle_bot(true)
	# the bot starts on the near side of the door (4-8 m from it, opposite the
	# creature's spot) and walks to the far side, through the doorway
	var door: Vector3 = found.door
	var spot: Vector3 = found.spot
	var start := Vector3.INF
	var far_goal := spot
	for id in g.nav_pos:
		var q: Vector3 = g.nav_pos[id]
		if absf(q.y - door.y) > 0.6 or g.doorway_near(q, 1.3):
			continue
		var dq := g.flat_dist(q, door)
		var side := (q - door).dot(spot - door)
		if start == Vector3.INF and dq >= 4.0 and dq <= 8.0 and side < 0.0:
			var route: PackedVector3Array = g.path_between(q, spot)
			for rp in route:
				if g.flat_dist(rp, door) < 1.2:
					start = q
					break
	if start == Vector3.INF:
		_say("No route through the doorway found.")
		return
	for id in g.nav_pos:
		var q2: Vector3 = g.nav_pos[id]
		if absf(q2.y - door.y) < 0.6 and not g.doorway_near(q2, 1.3) and g.flat_dist(q2, door) >= 3.0 \
				and g.flat_dist(q2, door) <= 7.0 and g.flat_dist(q2, spot) >= 2.5 and (q2 - door).dot(spot - door) > 0.0:
			far_goal = q2
			break
	c.player.global_position = start + Vector3(0, 0.05, 0)
	c.player.velocity = Vector3.ZERO
	var pp: Vector3 = c.player.global_position
	bot.goal = far_goal
	bot.goal_room = "past the doorway"
	bot.path = g.path_between(pp, far_goal)
	bot.pi = 0
	bot.mode = "wait" if record else "walk"
	bot.mode_t = 7.0
	bot.stuck_t = 0.0
	bot._last_pos = pp
	c.player.yaw = atan2(-(door.x - pp.x), -(door.z - pp.z))
	print("DBG ambush: player ", pp, " door ", found.door, " spot ", found.spot, " goal ", bot.goal, " path pts ", bot.path.size())
	if record:
		_set_view("fullbright", true)   # so the first-person views read in the clip
		_set_watch(true)
		watch_target = 0
		await get_tree().create_timer(4.0).timeout
		_apply_view(2)
		await get_tree().create_timer(5.0).timeout
		_apply_view(1)
		await get_tree().create_timer(2.8).timeout
		_apply_view(0)
		await get_tree().create_timer(4.0).timeout


func _toggle_off() -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_F12
	ev.pressed = true
	g._unhandled_input(ev)


func _remove() -> void:
	for m in g.mimics:
		m._release_spot()
		m.queue_free()
	g.mimics.clear()
	g.hunt_cd = 999.0
	_say("Creature removed (it comes back on its own only after a reload).")


func _teleport(i: int) -> void:
	if i <= 0:
		return
	var r = g.c.info.rooms[i - 1]
	var rc: Rect2 = r.rect
	var ctr := rc.get_center()
	c.player.global_position = Vector3(ctr.x, float(r.get("y0", 0.0)) + 0.1, ctr.y)
	c.player.velocity = Vector3.ZERO
	_say("Teleported to " + String(r.id))


# ------------------------------------------------------------ bot + decision log

func _toggle_bot(on: bool) -> void:
	if on and bot == null:
		bot = load("res://scripts/dev_bot.gd").new()
		g.add_child(bot)
		bot.setup(g)
		log_label.visible = true
		_say("Bot is playing. Spectate (follow/top-down) to watch; Speed buttons for 2x/4x.")
	elif not on and bot != null:
		bot.stop()
		bot = null
		_say("Bot off")


## What it chose, and the reason it gives: state and goal changes, alert
## crossings, being seen, the lunge. Mixed in with the chapter's own notes.
func _watch_decisions() -> void:
	if g.mimics.is_empty():
		return
	var m: Mimic = g.mimics[0]
	var st: String = Mimic.State.keys()[m.state]
	if st != _prev_state:
		g._note("it: %s -> %s as %s" % [_prev_state, st, m.kind])
		_prev_state = st
	var gk: String = m.goal_kind
	if gk != _prev_goal:
		var why := ""
		match gk:
			"sound": why = "heard %s (alert %.2f)" % [g.last_heard_kind, m.alert]
			"track": why = "kept hearing you (alert %.2f): following your trail" % m.alert
			"search": why = "searching where it thinks you are: %s" % g.belief.top(2)
			"look_in": why = "feeling the hiding place %s" % m.goal_id
			"noise": why = "going to switch off %s" % m.goal_id
		if gk != "":
			g._note("it: goal %s - %s" % [gk, why])
		_prev_goal = gk
	var lvl := "none"
	if m.alert >= Mimic.ALERT_TRACK:
		lvl = "track"
	elif m.alert >= Mimic.ALERT_INVESTIGATE:
		lvl = "investigate"
	elif m.alert >= Mimic.ALERT_HEAR:
		lvl = "hear"
	if lvl != _prev_lvl:
		g._note("it: alert level %s (%.2f)" % [lvl, m.alert])
		_prev_lvl = lvl
	var seen: bool = g.is_mimic_seen(m)
	if seen != _prev_seen:
		g._note("it: you can %s it" % ("see" if seen else "no longer see"))
		_prev_seen = seen
	if m.lunge_t >= 0.0 and not _lunged:
		g._note("it: your back is turned, clear line: breath, then lunge")
	_lunged = m.lunge_t >= 0.0


var _lunged := false


# ------------------------------------------------------------ the watch view

## ONE key (backslash): bot on, creature and bot marked, fullbright, no film,
## no HUD, top-down camera, and the building sliced away above the floor
## being watched (cellar, ground, upstairs or attic) so you see inside.
## `]` switches between both / the bot / the creature, + and - zoom.
func _set_watch(on: bool) -> void:
	if on == watch:
		return
	watch = on
	if on:
		if bot == null:
			_toggle_bot(true)
			_watch_started_bot = true
		_watch_prev_views = views.duplicate()
		_apply_view(0)
		g.say("Watch: [ top-down / bot eyes / creature eyes, ] target, +/- zoom, \\ leave", 3.5)
	else:
		for v in ["fullbright", "path", "noise"]:
			_set_view(v, _watch_prev_views.get(v, false))
		view_mode = 0
		c.ui.visible = true
		spec = 0
		c.player.camera.make_current()
		_lines.visible = false
		for e in _cut_list:
			if is_instance_valid(e[0]):
				e[0].visible = e[2]
		_cut_list.clear()
		if _watch_started_bot and bot != null:
			_toggle_bot(false)
		_watch_started_bot = false


## 0 top-down with the building sliced away; 1 first person through the
## bot's eyes (the real player camera); 2 through the creature's eyes, from
## its head, looking where it faces.
func _apply_view(v: int) -> void:
	view_mode = v
	_restore_cut()
	_cut_floor = -99.0
	if v == 0:
		for n in ["fullbright", "path", "noise"]:
			_set_view(n, true)
		c.ui.visible = false
		spec = 2
		spec_cam.fov = 70.0
		spec_cam.make_current()
		if _cut_list.is_empty():
			_collect_cut()
		g.say("Watching from above", 1.5)
	else:
		for n in ["fullbright", "path", "noise"]:
			_set_view(n, _watch_prev_views.get(n, false))
		spec = 0
		_lines.visible = false
		if v == 1:
			c.ui.visible = true
			c.player.camera.make_current()
			g.say("Through the bot's eyes", 1.5)
		else:
			c.ui.visible = false
			spec_cam.fov = 75.0
			spec_cam.make_current()
			g.say("Through the creature's eyes", 1.5)


func _restore_cut() -> void:
	for e in _cut_list:
		if is_instance_valid(e[0]):
			e[0].visible = e[2]


func _collect_cut() -> void:
	_cut_list.clear()
	var stack: Array = [c.world]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is MeshInstance3D and n.mesh != null:
			var ab: AABB = n.global_transform * n.get_aabb()
			_cut_list.append([n, ab.position.y, n.visible])


func _tick_watch(delta: float) -> void:
	if not watch:
		return
	if view_mode == 2:
		if not g.mimics.is_empty():
			var m: Mimic = g.mimics[0]
			var fwd := m.global_transform.basis.z
			var head := m.global_position + Vector3(0, maxf(m.height() * 0.8, 0.7), 0) + fwd * 0.35
			spec_cam.near = 0.05
			spec_cam.global_position = spec_cam.global_position.lerp(head, minf(delta * 12.0, 1.0))
			var want := head + fwd * 3.0 - Vector3(0, 0.25, 0)
			var tgt := spec_cam.global_position + (spec_cam.global_transform.basis * Vector3(0, 0, -1)).lerp((want - head).normalized(), minf(delta * 6.0, 1.0))
			spec_cam.look_at(tgt, Vector3.UP)
		return
	if view_mode == 1:
		return
	var bp: Vector3 = c.player.global_position
	var cp := bp
	if not g.mimics.is_empty():
		cp = g.mimics[0].global_position
	var focus := bp
	if watch_target == 2:
		focus = cp
	elif watch_target == 0:
		focus = (bp + cp) * 0.5
	var fl: float = g._floor_of(cp if watch_target == 2 else bp)
	if fl != _cut_floor:
		_cut_floor = fl
		var cut := fl + 2.3
		for e in _cut_list:
			if is_instance_valid(e[0]):
				e[0].visible = e[2] and e[1] < cut
	var h := watch_h
	if watch_target == 0:
		h = maxf(watch_h, minf(focus.distance_to(bp) * 2.6, 55.0))
	spec_cam.global_position = spec_cam.global_position.lerp(Vector3(focus.x, fl + h, focus.z + 0.1), minf(delta * 5.0, 1.0))
	spec_cam.look_at(Vector3(spec_cam.global_position.x, fl, spec_cam.global_position.z - 0.1), Vector3.FORWARD)


func _mark_actors(im: ImmediateMesh, m: Mimic) -> void:
	var bp: Vector3 = c.player.global_position
	_ring(im, bp + Vector3(0, 0.1, 0), 0.8, Color(0.2, 1, 1), 20)
	_ln(im, bp, bp + Vector3(0, 6.0, 0), Color(0.2, 1, 1))
	if m != null:
		var mp := m.global_position
		_ring(im, mp + Vector3(0, 0.1, 0), 0.9, Color(1, 0.15, 0.1), 20)
		_ln(im, mp, mp + Vector3(0, 6.0, 0), Color(1, 0.15, 0.1))


# ------------------------------------------------------------ views

func _on(n: String) -> bool:
	return views.get(n, false)


func _set_view(n: String, on: bool) -> void:
	views[n] = on
	match n:
		"fullbright":
			_apply_fullbright()
		"wire":
			get_viewport().debug_draw = Viewport.DEBUG_DRAW_WIREFRAME if on else Viewport.DEBUG_DRAW_DISABLED
		"xray":
			g._xray.visible = on


func _screen() -> Node:
	for n in get_tree().root.get_children():
		var sc = n.get_script()
		if sc != null and String(sc.resource_path).ends_with("scripts/screen.gd"):
			return n
	return null


func _apply_fullbright() -> void:
	var on := _on("fullbright")
	var sn := _screen()
	if sn != null:
		if on and not _env_saved.has("film"):
			_env_saved["film"] = sn.film
		sn.film = (not on) and _env_saved.get("film", true)
		sn._layout()
		if not on:
			_env_saved.erase("film")
	if not on:
		c.env.fog_enabled = true


## Every frame while it's on (the chapter sets ambient and fog itself).
func _tick_fullbright() -> void:
	if not _on("fullbright"):
		return
	c.env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	c.env.ambient_light_color = Color(1, 1, 1)
	c.env.ambient_light_energy = 1.6
	c.env.fog_enabled = false
	c.env.background_color = Color(0.45, 0.5, 0.6)


func _ln(im: ImmediateMesh, a: Vector3, b: Vector3, col: Color) -> void:
	im.surface_set_color(col)
	im.surface_add_vertex(a)
	im.surface_set_color(col)
	im.surface_add_vertex(b)


func _ring(im: ImmediateMesh, at: Vector3, r: float, col: Color, n := 28) -> void:
	var prev := at + Vector3(r, 0, 0)
	for i in range(1, n + 1):
		var a := TAU * float(i) / n
		var q := at + Vector3(cos(a) * r, 0, sin(a) * r)
		_ln(im, prev, q, col)
		prev = q


func _cross(im: ImmediateMesh, at: Vector3, r: float, col: Color) -> void:
	_ln(im, at - Vector3(r, 0, 0), at + Vector3(r, 0, 0), col)
	_ln(im, at - Vector3(0, 0, r), at + Vector3(0, 0, r), col)
	_ln(im, at, at + Vector3(0, r * 2.0, 0), col)


func _track_rings(delta: float) -> void:
	for r in _rings:
		r[2] += delta
	_rings = _rings.filter(func(r): return r[2] < 1.4)
	for e in g.sounds:
		var known := false
		for r in _rings:
			if r[3] == e:
				known = true
		if not known:
			_rings.append([e.pos, e.reach, 0.0, e])


func _draw_views(im: ImmediateMesh, m: Mimic) -> void:
	var pp: Vector3 = c.player.global_position
	if _on("noise"):
		for r in _rings:
			var k: float = r[2] / 1.4
			var col := Color(1.0, 0.5 - 0.4 * minf(r[1] / 20.0, 1.0), 0.1, 1.0 - k)
			_ring(im, r[0] + Vector3(0, 0.1, 0), r[1] * minf(k * 3.0, 1.0), col)
		var n: float = c.player.noise()
		if n > 0.0:
			var reach := 8.0 if n > 1.5 else (3.2 if n > 0.75 else 1.1)
			_ring(im, pp + Vector3(0, 0.1, 0), reach, Color(0.3, 0.6, 1.0, 0.8))
	if _on("spots"):
		for i in g.spots.size():
			var col := Color(1, 0.3, 0.3) if g.spot_owner.has(i) else (Color(0.4, 1, 0.4) if g.spot_usable(i) else Color(0.5, 0.5, 0.5))
			_cross(im, g.spots[i].pos, 0.25, col)
		for h in g.hides:
			_cross(im, h.check, 0.2, Color(0.3, 0.9, 1.0))
			if h.has("feel"):
				_ln(im, h.check, h.feel, Color(0.3, 0.9, 1.0, 0.6))
	if _on("heat"):
		for r in g.rooms:
			var w: float = g.belief.belief.get(r.id, 0.0)
			var rc: Rect2 = r.rect
			var y: float = float(r.y) + 0.1
			var col := Color(1.0, 0.2 + 0.6 * (1.0 - minf(w * 3.0, 1.0)), 0.1, 0.25 + 0.7 * minf(w * 3.0, 1.0))
			var a := Vector3(rc.position.x, y, rc.position.y)
			var b := Vector3(rc.end.x, y, rc.position.y)
			var c2 := Vector3(rc.end.x, y, rc.end.y)
			var d := Vector3(rc.position.x, y, rc.end.y)
			_ln(im, a, b, col)
			_ln(im, b, c2, col)
			_ln(im, c2, d, col)
			_ln(im, d, a, col)
			var ctr := rc.get_center()
			_ln(im, Vector3(ctr.x, y, ctr.y), Vector3(ctr.x, y + w * 14.0, ctr.y), col)
	if _on("shortcuts"):
		for run in g.runs:
			var open: bool = g.run_open(run)
			var col := Color(1.0, 0.3, 1.0) if open else Color(0.5, 0.3, 0.5, 0.5)
			var pts: Array = [g.info.nav.points[run.a]] + run.pts + [g.info.nav.points[run.b]]
			for i in range(1, pts.size()):
				_ln(im, pts[i - 1] + Vector3(0, 0.2, 0), pts[i] + Vector3(0, 0.2, 0), col)
	if watch:
		_mark_actors(im, m)
	if m == null:
		return
	if _on("path") or spec != 0:
		var prev := m.global_position + Vector3(0, 0.3, 0)
		for i in range(m.path_i, m.path.size()):
			var q: Vector3 = m.path[i] + Vector3(0, 0.3, 0)
			_ln(im, prev, q, Color(1, 0.2, 0.1))
			prev = q
		if m.path.size() > 0:
			_ring(im, m.path[m.path.size() - 1] + Vector3(0, 0.2, 0), 0.5, Color(1, 1, 0.2), 16)
		_ln(im, pp, pp + Vector3(0, 2.5, 0), Color(0.2, 1, 1))
		_ln(im, m.global_position + Vector3(0, 0.3, 0), m.global_position + Vector3(0, 2.2, 0), Color(1, 1, 0.2))
	if _on("cone"):
		var head := m.global_position + Vector3(0, 0.6, 0)
		var fwd := m.global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var rng := 8.0 if g.raining else 10.0
		var sees: bool = g.mimic_sees_player(m)
		var col := Color(1.0, 0.2, 0.2) if sees else Color(1.0, 0.8, 0.2, 0.8)
		for sgn in [-1.0, 1.0]:
			_ln(im, head, head + fwd.rotated(Vector3.UP, deg_to_rad(75.0) * sgn) * rng, col)
		var prev := head + fwd.rotated(Vector3.UP, deg_to_rad(-75.0)) * rng
		for i in range(1, 13):
			var a := deg_to_rad(-75.0 + 150.0 * float(i) / 12.0)
			var q := head + fwd.rotated(Vector3.UP, a) * rng
			_ln(im, prev, q, col)
			prev = q
		# the part of that cone it sees you in by a clear look, even far off, is 4 m
		_ring(im, head, 4.0, Color(1.0, 0.6, 0.2, 0.4), 20)
		_ln(im, head, c.player.camera.global_position, Color(0.2, 1.0, 0.3) if g.has_line_of_sight(head) else Color(1.0, 0.1, 0.1, 0.7))
		# and the cone you see it in
		var cam: Camera3D = c.player.camera
		var cf := -cam.global_transform.basis.z
		cf.y = 0.0
		cf = cf.normalized()
		var ce := cam.global_position
		for sgn in [-1.0, 1.0]:
			_ln(im, ce, ce + cf.rotated(Vector3.UP, deg_to_rad(FarmHunt.SEE_HALF_ANGLE) * sgn) * FarmHunt.SEE_RANGE, Color(0.3, 0.7, 1.0, 0.6))


# ------------------------------------------------------------ spectate

## Your body stays where it is (so it keeps reacting to you); the view goes
## to the creature. Follow: behind and above it. Top-down: from high above,
## with its route (red), its goal (yellow) and you (cyan).
func _cycle_spectate() -> void:
	spec = (spec + 1) % 3
	if spec == 0:
		c.player.camera.make_current()
		c.player.enabled = _was_enabled
		_lines.visible = false
		_say("Spectate off")
	else:
		if spec == 1:
			_was_enabled = c.player.enabled if _was_enabled else _was_enabled
		c.player.enabled = false
		spec_cam.make_current()
		_say("Spectate: " + ("follow (A/D turn, close the menu to watch)" if spec == 1 else "top-down"))


func _tick_spectate(delta: float) -> void:
	if spec == 0 or watch or g.mimics.is_empty():
		return
	var m: Mimic = g.mimics[0]
	var at := m.global_position + Vector3(0, 1.0, 0)
	if spec == 1:
		var back := Vector3(sin(m.rotation.y), 0, cos(m.rotation.y))
		var want := at - back * 3.2 + Vector3(0, 1.4, 0)
		spec_cam.global_position = spec_cam.global_position.lerp(want, minf(delta * 4.0, 1.0))
		spec_cam.look_at(at, Vector3.UP)
	else:
		spec_cam.global_position = at + Vector3(0, 26.0, 0.1)
		spec_cam.look_at(at, Vector3.FORWARD)


# ------------------------------------------------------------ readout

func _process(delta: float) -> void:
	_tick_spectate(delta)
	_tick_watch(delta)
	_watch_decisions()
	if log_label.visible:
		log_label.text = "\n".join(g.decisions.slice(maxi(g.decisions.size() - 16, 0)))
	_tick_fullbright()
	_track_rings(delta)
	var any := spec != 0
	for k in ["cone", "noise", "path", "spots", "heat", "shortcuts"]:
		any = any or _on(k)
	_lines.visible = any
	if any:
		var im: ImmediateMesh = _lines.mesh
		im.clear_surfaces()
		im.surface_begin(Mesh.PRIMITIVE_LINES)
		_draw_views(im, g.mimics[0] if not g.mimics.is_empty() else null)
		im.surface_end()
	readout.visible = _show_readout and (_open or _seen_open)
	if _open:
		_seen_open = true
	if _grab_probe > 0.0:
		_grab_probe -= delta
		if g.state == FarmHunt.CAUGHT:
			_say("FAIL: it grabbed you through the ceiling.")
			_grab_probe = 0.0
		elif _grab_probe <= 0.0:
			_say("PASS: 6 s and no grab through the ceiling.")
	if not readout.visible:
		return
	if g.mimics.is_empty():
		readout.text = "creature: none"
		return
	var m: Mimic = g.mimics[0]
	var bar := "#".repeat(clampi(int(m.alert * 10.0), 0, 16))
	var lvl := "-"
	if m.alert >= Mimic.ALERT_TRACK:
		lvl = "TRACK"
	elif m.alert >= Mimic.ALERT_INVESTIGATE:
		lvl = "INVESTIGATE"
	elif m.alert >= Mimic.ALERT_HEAR:
		lvl = "HEAR"
	readout.text = "%s  goal %s  alert %.2f %s [%s]  %.1f m%s%s" % [
		Mimic.State.keys()[m.state], m.goal_kind if m.goal_kind != "" else "-", m.alert, lvl, bar,
		c.player.global_position.distance_to(m.global_position),
		"  LUNGE" if m.lunge_t >= 0.0 else "", "  you see it" if g.is_mimic_seen(m) else ""]


var _seen_open := false
