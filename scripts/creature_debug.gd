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
	layer = CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	# the game draws into a 320x180 viewport; the menu is window-sized
	layer.custom_viewport = get_tree().root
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
	print("DBG scenario ", name, ": ", status.text)
	for i in 14:
		await get_tree().create_timer(1.0).timeout
		print("DBG ", readout.text, " | ", status.text)


func _build_panel() -> void:
	panel = PanelContainer.new()
	panel.position = Vector2(20, 40)
	panel.visible = false
	layer.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.text = "Creature test menu   (` or Esc to close)"
	box.add_child(title)
	_section(box, "Behaviour (the creature is replaced by a fresh one each time)")
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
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
	_btn(row2, "Full torch + 3 batteries", func():
		c.player.battery = 1.0
		c.batteries += 3
		_say("Torch full, +3 batteries"))
	_btn(row2, "Readout on/off", func(): _show_readout = not _show_readout)
	_btn(row2, "Creature log", func(): _say("Log: " + ProjectSettings.globalize_path(FarmHunt.LOG_PATH)))
	status = Label.new()
	status.text = ""
	box.add_child(status)


func _section(box: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color(0.8, 0.8, 0.5))
	box.add_child(l)


func _btn(parent: Control, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	parent.add_child(b)


func _say(t: String) -> void:
	status.text = t


# ------------------------------------------------------------ open / close

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_QUOTELEFT or (_open and event.keycode == KEY_ESCAPE):
		_set_open(not _open)
		get_viewport().set_input_as_handled()


func _set_open(v: bool) -> void:
	_open = v
	panel.visible = v
	if v:
		_prev_mouse = Input.mouse_mode
		_was_enabled = c.player.enabled
		c.player.enabled = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_show_readout = true
	else:
		c.player.enabled = _was_enabled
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


# ------------------------------------------------------------ readout

func _process(delta: float) -> void:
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
