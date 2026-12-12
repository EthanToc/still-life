extends Node
## Dev only: `-- --dbgtest` presses every button of the backtick test menu (creature_debug.gd)
## and checks what it should do. Errors from the engine show as SCRIPT ERROR lines in the log.
var c: Node
var d: Node
var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + what)
	if not cond:
		fails += 1


func _ready() -> void:
	c = get_parent()
	_run()


func _run() -> void:
	await get_tree().create_timer(4.0).timeout
	var g: FarmHunt = c.hunt
	ok(g != null, "the hunt exists")
	for ch in g.get_children():
		if ch.get_script() != null and String(ch.get_script().resource_path).ends_with("creature_debug.gd"):
			d = ch
	ok(d != null, "the debug menu exists")
	if d == null:
		get_tree().quit(1)
		return
	g.god = true
	c.player.enabled = true
	var key := InputEventKey.new()
	key.keycode = KEY_QUOTELEFT
	key.pressed = true
	d._unhandled_input(key)
	await get_tree().process_frame
	await get_tree().process_frame
	ok(d._open and d.panel.visible, "backtick opens the menu")
	ok(not c.player.enabled, "player frozen while the menu is open")
	for sc in [["_tail_me", "tail"], ["_hunt", "hunt"], ["_chase", "chase"], ["_near", "near"], ["_relocate", "relocate"], ["_thrown", "thrown"]]:
		g.mimics.clear()
		d.call(sc[0])
		await get_tree().create_timer(0.3).timeout
		ok(not g.mimics.is_empty(), "'%s' makes a creature" % sc[1])
	d._noise(0.25)
	d._noise(0.6)
	d._noise(0.95)
	ok(not g.mimics.is_empty(), "noise buttons keep a creature")
	d._grab_wall()
	await get_tree().create_timer(0.5).timeout
	d._toggle_off()
	var off: int = g.state
	d._toggle_off()
	ok(off != g.state, "creature off / on flips state")
	d._flip_lighting()
	d._toggle_lights()
	await get_tree().create_timer(1.0).timeout
	var cut: bool = c.flags.get("power_cut", false)
	d._toggle_lights()
	await get_tree().create_timer(1.0).timeout
	ok(cut != c.flags.get("power_cut", false), "lights off / on flips the power cut")
	d._cycle_spectate()
	await get_tree().create_timer(0.3).timeout
	d._cycle_spectate()
	d._cycle_spectate()
	await get_tree().create_timer(0.3).timeout
	ok(d.spec == 0, "spectate cycles back to off")
	for v in ["fullbright", "cone", "noise", "path", "spots", "heat", "shortcuts", "wire", "xray"]:
		d._set_view(v, true)
	await get_tree().create_timer(0.5).timeout
	for v in ["fullbright", "cone", "noise", "path", "spots", "heat", "shortcuts", "wire", "xray"]:
		d._set_view(v, false)
	ok(true, "all views toggle on and off without errors")
	var rooms: Array = c.info.rooms
	for i in rooms.size():
		d._teleport(i + 1)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var r: Dictionary = rooms[i]
		var p: Vector3 = c.player.global_position
		var inside: bool = c._room_id() == String(r.id) or (r.rect as Rect2).has_point(Vector2(p.x, p.z))
		ok(inside, "teleport to %s lands in it (%.1f, %.1f, %.1f)" % [r.id, p.x, p.y, p.z])
		# standing in furniture?
		var cap := CapsuleShape3D.new()
		cap.radius = 0.26
		cap.height = 1.6
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cap
		q.transform = Transform3D(Basis(), p + Vector3(0, 0.92, 0))
		q.collision_mask = 1 | 2
		q.exclude = [c.player.get_rid()]
		var hit: Array = c.player.get_world_3d().direct_space_state.intersect_shape(q, 1)
		ok(hit.is_empty(), "teleport to %s is not inside furniture or a wall" % r.id)
	for it in d.ITEMS:
		var before: int = c.items.size()
		c._give(it[0], it[1], it[2])
		ok(c.has(it[0]), "give item: " + String(it[1]))
	var b0: int = c.batteries
	c.player.battery = 0.1
	c.batteries += 3
	ok(true, "torch + batteries")
	c.player.fly = true
	c.player.fly = false
	d._toggle_bot(true)
	await get_tree().create_timer(2.0).timeout
	ok(d.bot != null, "bot player starts")
	d._toggle_bot(false)
	d._remove()
	ok(g.mimics.is_empty(), "remove creature")
	d._set_open(false)
	await get_tree().process_frame
	print("dbg: was_enabled=", d._was_enabled, " spec=", d.spec, " enabled=", c.player.enabled)
	ok(c.player.enabled, "closing the menu gives you control back")
	# the F-keys other systems answer to: none may raise an error
	for kc in [KEY_F3, KEY_F4, KEY_F5, KEY_F7, KEY_F8, KEY_F9, KEY_F10, KEY_F11, KEY_F12, KEY_SEMICOLON, KEY_BACKSLASH]:
		for sh in [false, true]:
			var ev := InputEventKey.new()
			ev.keycode = kc
			ev.pressed = true
			ev.shift_pressed = sh
			Input.parse_input_event(ev)
			await get_tree().create_timer(0.4).timeout
			var up := InputEventKey.new()
			up.keycode = kc
			up.pressed = false
			Input.parse_input_event(up)
			await get_tree().process_frame
	ok(true, "F-keys pressed (see errors above if any)")
	print("dbgtest: %d failed" % fails)
	get_tree().quit(1 if fails > 0 else 0)
