extends Node
## Dev: the creature diving through a window at you (`-- --hunt --windive
## --out=DIR [--broken] [--bright]`, needs a real renderer). You stand in the
## yard west of the dining room; it's chasing you from inside. Logs WINDIVE
## lines and saves a frame every 3 physics ticks through the vault.

var out := "/tmp/windive"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _run() -> void:
	var c := get_parent()
	var args := OS.get_cmdline_user_args()
	await _wait(420)
	var h: FarmHunt = c.hunt
	while h.mimics.is_empty():
		await _wait(10)
	await _wait(30)
	print("WINDIVE ways ", h.windows.ways.size())
	for w in h.windows.ways:
		print("WINDIVE way at ", h._where(w.sw._centre), " ", w.pa.snapped(Vector3.ONE * 0.01), " ", w.pb.snapped(Vector3.ONE * 0.01))
	var m: Mimic = h.mimics[0]
	var p: Player = c.player
	c.flags.power_cut = true
	p.enabled = false
	p.light_on = true
	p.battery = 1.0
	p.drain = 0.0
	h.god = true
	h.windows.cooldown = 0.0
	if "--bright" in args:
		var dbg = h.get_children().filter(func(n): return n.has_method("_set_view"))
		if not dbg.is_empty():
			dbg[0]._set_view("fullbright", true)
	if "--broken" in args:
		for w in h.windows.ways:
			if w.sw.win.c == -6.0 and absf(w.sw._centre.z + 3.0) < 0.2:
				w.sw._break(false)
		h.windows.refresh()
	# you: in the yard, west of the dining room, torch on its window
	p.global_position = Vector3(-9.3, 0.05, 0.6) if "--side" in args else Vector3(-11.5, 0.05, -2.2)
	p.velocity = Vector3.ZERO
	var eye := p.global_position + Vector3(0, 1.55, 0)
	var d := Vector3(-6.3, 1.0, -3.0) - eye
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	# it: in the dining room, chasing you
	m.place_at(0)
	m.global_position = Vector3(-3.0, 0.0, -2.0)
	m.rotation.y = atan2(-1.0, -0.3)
	m._release_spot()
	m.state = Mimic.State.CHASING
	m._last_seen = p.global_position
	m.chase_t = 0.0
	m.lost_t = 0.0
	m.repath_t = 0.0
	m.path = PackedVector3Array()
	m.creature.set_disguise("")
	m.motion.snap(Poses.walk(0.0, 0.0))
	m.set_exposed(1.0)
	m.creature.set_flesh_mix(1.0)
	var started := -1
	var n := 0
	for f in 600:
		await get_tree().physics_frame
		if m.state != Mimic.State.CHASING:
			m.state = Mimic.State.CHASING
		m._last_seen = p.global_position
		m.lost_t = 0.0
		if "--track" in args:
			# like a player would: the torch follows it (a little behind)
			# steer the torch itself (it hangs off the hand, not the eye) onto its body
			var aim := m.global_position + Vector3(0, 0.6 if m.vault == null else 1.0, 0)
			if m.vault == null and started < 0:
				aim = Vector3(-6.0, 1.3, -3.0)
			var fl: SpotLight3D = p.flashlight
			var want := (aim - fl.global_position).normalized()
			var have := -fl.global_basis.z
			p.yaw += angle_difference(atan2(-have.x, -have.z), atan2(-want.x, -want.z)) * 0.35
			p.pitch += (asin(clampf(want.y, -1.0, 1.0)) - asin(clampf(have.y, -1.0, 1.0))) * 0.35
		if m.vault != null and started < 0:
			started = f
			print("WINDIVE vault start f", f, " smash ", m.vault.smash, " len ", m.vault.length)
		if f % 10 == 0:
			print("WINDIVE f", f, " pos ", m.global_position.snapped(Vector3.ONE * 0.01), " vault ", m.vault != null, " path ", m.path.size(), " i ", m.path_i)
		var clip := "--clip" in args and f >= 40 and f % 2 == 0 and (started < 0 or f - started < 260)
		if clip or (not "--clip" in args and started >= 0 and (f - started) % 4 == 0 and f - started < 220):
			await RenderingServer.frame_post_draw
			get_tree().root.get_texture().get_image().save_png("%s/f%03d.png" % [out, n])
			n += 1
		if started >= 0 and m.vault == null and f - started > 262:
			break
	print("WINDIVE end pos ", m.global_position.snapped(Vector3.ONE * 0.01), " broken ", h.windows.ways.filter(func(w): return w.sw.broken).size())
	get_tree().quit()
