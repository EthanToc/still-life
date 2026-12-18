extends Node
## Dev only: `godot -- --shots --out=/some/dir` stages a few views and saves
## screenshots, then quits. Not used in normal play.

var g: Node
var out := "user://shots"


func _ready() -> void:
	g = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
	await RenderingServer.frame_post_draw


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")


func _look(pos: Vector3, target: Vector3) -> void:
	var p = g.player
	p.reset(pos, 0.0)
	var eye := pos + Vector3(0, 1.55, 0)
	var d := target - eye
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	await _frames(3)
	p._snap_flashlight()
	await _frames(3)


func _sitter(spot: int, kind: String) -> Mimic:
	var m := Mimic.new()
	g.add_child(m)
	m.setup(g)
	m.place_at(spot, kind)
	g.mimics.append(m)
	return m


func _run() -> void:
	if "--aitrace" in OS.get_cmdline_user_args():
		await _ai_trace()
		return
	if "--watch" in OS.get_cmdline_user_args():
		await _watching()
		return
	if "--probe" in OS.get_cmdline_user_args():
		await _probe()
		return
	if "--hunt" in OS.get_cmdline_user_args():
		await _hunt()
		return
	if "--huntsim" in OS.get_cmdline_user_args():
		await _hunt_sim()
		return
	if "--chasesim" in OS.get_cmdline_user_args():
		await _chase_sim()
		return
	if "--acts" in OS.get_cmdline_user_args():
		await _acts()
		return
	if "--lineup" in OS.get_cmdline_user_args():
		await _lineup()
		return
	if "--hides" in OS.get_cmdline_user_args():
		await _hides()
		return
	if "--disguise" in OS.get_cmdline_user_args():
		await _disguise()
		return
	if "--scare" in OS.get_cmdline_user_args():
		await _scare()
		return
	if "--sim" in OS.get_cmdline_user_args():
		await _sim()
		return
	if "--hearing" in OS.get_cmdline_user_args():
		await _hearing()
		return
	await _frames(5)
	await _shot("00_title")
	g.start_night(0)
	for m in g.mimics:
		m.queue_free()
	g.mimics.clear()
	g.spot_owner.clear()
	g.spawn_times.clear()
	g.move_interval = 99999.0
	g.close_grace = 99999.0
	await _frames(2)
	await _shot("01_hall_start")

	var lamp := _sitter(0, "lamp")         # living room, west wall
	var plant := _sitter(2, "plant")       # living room, north wall
	await _look(Vector3(-1.6, 0.05, -4.0), Vector3(-5.0, 0.8, -4.5))
	await _shot("02_living_from_door")
	await _look(Vector3(-6.4, 0.05, -1.0), lamp.global_position + Vector3(0, 1.2, 0))
	await _look(Vector3(-6.6, 0.05, -0.9), lamp.global_position + Vector3(0, 1.2, 0))
	await _shot("03_lamp_from_side")
	await _look(Vector3(-3.6, 0.05, -6.6), plant.global_position + Vector3(0, 0.7, 0))
	await _shot("04_plant_from_side")

	await _look(Vector3(-2.0, 0.05, -4.0), lamp.global_position + Vector3(0, 1.0, 0))
	await _look(Vector3(-5.2, 0.05, -2.6), lamp.global_position + Vector3(0, 1.0, 0))
	await _shot("05_lamp_close_seams")
	g.burst()
	await _frames(4)
	await _shot("06_burst")
	await get_tree().create_timer(2.5).timeout
	var box := _sitter(13, "laundry")
	await _look(Vector3(0, 0.05, 3.0), Vector3(0, 0.8, -4.0))
	await _shot("07_hall_north")
	await _look(Vector3(-4.2, 0.05, 1.4), Vector3(-4.2, 0.8, 7.0))
	await _shot("08_kitchen")
	await _look(Vector3(2.2, 0.05, -2.6), Vector3(6.0, 0.8, -6.0))
	await _shot("09_bedroom")

	# caught
	g.on_pounce(box)
	await _frames(8)
	await _shot("10_pounce")
	await get_tree().create_timer(1.0).timeout
	await _shot("11_caught")
	get_tree().quit()


## Stand in the hall facing a wall and see how long night 3 takes to kill you.
## Prints what it hears from where: same room, through one wall, two.
func _hearing() -> void:
	await _frames(3)
	g.start_night(0)
	for m in g.mimics:
		m.queue_free()
	g.mimics.clear()
	g.move_interval = 99999.0
	var m := Mimic.new()
	g.add_child(m)
	m.setup(g)
	m.global_position = Vector3(-4.0, 0, -4.0)  # living room
	await _frames(2)
	for at in [Vector3(-4.0, 0.05, -1.5), Vector3(-1.6, 0.05, -4.0), Vector3(0.0, 0.05, -4.0), Vector3(2.5, 0.05, -4.0), Vector3(-4.0, 0.05, 2.5)]:
		g.player.global_position = at
		await _frames(2)
		var walls: int = g._walls_between(at + Vector3(0, 1, 0), m.global_position + Vector3(0, 1, 0))
		var res := []
		for kind in [["creep", 0.5], ["walk", 1.0], ["run", 2.0]]:
			var reach: float = 8.0 if kind[1] > 1.5 else (3.2 if kind[1] > 0.75 else 1.1)
			res.append("%s=%s" % [kind[0], g.audible(at, m.global_position, reach) > 0.0])
		var rt: Array = g.router.route(m.global_position + Vector3(0, 0.6, 0))
		print("from %s (%.1f m, %d walls): %s | its sound plays from %s, %d Hz, x%.2f" % [at, g.flat_dist(at, m.global_position), walls, " ".join(res), rt[0], rt[1], rt[2]])
	get_tree().quit()


func _sim() -> void:
	await _frames(3)
	Engine.time_scale = 6.0
	Engine.physics_ticks_per_second = 60
	for run in [[0, 0.0], [0, 0.9], [2, 0.9]]:
		var n: int = run[0]
		var spin: float = run[1]
		g.start_night(n)
		await _look(Vector3(0, 0.05, 2.0), Vector3(-3, 1.5, 2.0))
		var t0: float = g.elapsed
		var moves := 0
		var last := {}
		while g.state == g.PLAYING and g.elapsed < 150.0:
			await get_tree().physics_frame
			g.player.yaw += spin / 60.0
			for m in g.mimics:
				if last.get(m, -2) != m.spot:
					moves += 1
					last[m] = m.spot
		print("spin %.1f night %d: state=%d at %.1fs, moves=%d, caught_by=%s, tasks=%s, cooldown=%.2f, porch=%s" % [spin, n + 1, g.state, g.elapsed - t0, moves, g.caught_by, g.tasks, g.player.cooldown, g.porch_on])
		await get_tree().create_timer(2.0).timeout
	get_tree().quit()


## Same seed, same fixed frame rate, same spinning player: logs every
## creature's state, spot and position each frame and prints a hash, so a
## change to how its brain is wired can be checked to behave identically.
## `godot --headless --fixed-fps 60 -- --shots --aitrace`
func _ai_trace() -> void:
	await _frames(3)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	for run in [[0, 0.0, 11], [0, 0.9, 12], [2, 0.9, 13], [4, 0.4, 14]]:
		g.brain.forget()
		seed(run[2])
		g.start_night(run[0])
		await _look(Vector3(0, 0.05, 2.0), Vector3(-3, 1.5, 2.0))
		seed(run[2])
		var states := {}
		var frames := 0
		# the game and its creatures step at exactly 1/60 s, driven from here,
		# so the run doesn't depend on how fast this machine renders
		var steppers: Array = [g, g.player]
		for n in g.get_children():
			if n.get_script() == load("res://scripts/director.gd"):
				steppers.append(n)
		for n in steppers:
			n.set_process(false)
		while g.state == g.PLAYING and frames < 60 * 150:
			await get_tree().physics_frame
			frames += 1
			for n in steppers:
				n._process(1.0 / 60.0)
			for m in g.mimics:
				if is_instance_valid(m):
					m.set_process(false)
					m._process(1.0 / 60.0)
			g.player.yaw += run[1] / 60.0
			for m in g.mimics:
				if not is_instance_valid(m):
					continue
				var line := "%d %d %d %s %.3f\n" % [frames, m.state, m.spot, m.global_position.snapped(Vector3.ONE * 0.001), m.rotation.y]
				ctx.update(line.to_utf8_buffer())
				states[m.state] = states.get(m.state, 0) + 1
		for n in steppers:
			n.set_process(true)
		print("AITRACE night %d spin %.1f: game state %d after %d frames, caught_by=%s, frames per creature state %s" % [run[0] + 1, run[1], g.state, frames, g.caught_by, states])
	print("AITRACE hash ", ctx.finish().hex_encode())
	get_tree().quit()


## Records the jump scare frame by frame, plus each body fully exposed.
func _scare() -> void:
	await _frames(3)
	g.start_night(0)
	for m in g.mimics:
		m.queue_free()
	g.mimics.clear()
	g.spot_owner.clear()
	g.spawn_times.clear()
	g.move_interval = 99999.0
	g.close_grace = 99999.0
	# exposed forms, lit by the flashlight
	var i := 0
	for k in ["lamp", "plant", "coat_rack", "laundry", "armchair"]:
		var m := _sitter(12, k)
		m.set_exposed(1.0)
		await _look(Vector3(-0.3, 0.05, 2.6), m.global_position + Vector3(0, m.height() * 0.55, 0))
		await _shot("form_%d_%s" % [i, k])
		i += 1
		g.spot_owner.clear()
		g.mimics.erase(m)
		m.queue_free()
	# jump scare: you look away, it charges, it strikes
	var lamp := _sitter(12, "lamp")
	await _look(Vector3(-0.3, 0.05, 2.0), Vector3(-0.3, 1.5, 6.0))
	lamp._start_charge()
	var f := 0
	while g.state == g.PLAYING:
		await _shot("scare_%03d" % f)
		f += 1
		await get_tree().process_frame
	for j in 70:
		await _shot("scare_%03d" % f)
		f += 1
		await get_tree().process_frame
	get_tree().quit()


## Disguised sitters next to the real props they copy, front and side.
func _disguise() -> void:
	await _frames(3)
	g.start_night(0)
	for m in g.mimics:
		m.queue_free()
	g.mimics.clear()
	g.spot_owner.clear()
	g.spawn_times.clear()
	g.move_interval = 99999.0
	g.close_grace = 99999.0
	var lamp := _sitter(4, "lamp")    # (-6.0,-7.5) beside the real lamp at (-7.4,-7.4)
	var plant := _sitter(2, "plant")  # (-2.7,-7.5) beside the real plant at (-1.6,-7.4)
	await _look(Vector3(-4.6, 0.05, -4.6), Vector3(-6.7, 1.0, -7.45))
	await _shot("d1_lamps_front")
	await _look(Vector3(-5.0, 0.05, -6.6), Vector3(-6.7, 1.1, -7.45))
	await _shot("d2_lamps_side")
	await _look(Vector3(-2.0, 0.05, -4.8), Vector3(-2.15, 0.7, -7.45))
	await _shot("d3_plants_front")
	await _look(Vector3(-3.9, 0.05, -6.9), Vector3(-2.15, 0.7, -7.45))
	await _shot("d4_plants_side")
	await _look(Vector3(-2.7, 0.05, -6.2), Vector3(-2.7, 1.0, -7.5))
	await _shot("d5_plant_inspect_close")
	await _look(Vector3(-6.0, 0.05, -6.3), Vector3(-6.0, 1.4, -7.5))
	await _shot("d6_lamp_inspect_close")
	get_tree().quit()


## Plain hiding: each hiding spot from where you'd first come in (you
## shouldn't see it), then turned to check the corner (you should see the
## tell), torch on.
func _hides() -> void:
	await _frames(3)
	g.start_night(0)
	for m in g.mimics:
		m.queue_free()
	g.mimics.clear()
	g.spot_owner.clear()
	g.spawn_times.clear()
	g.move_interval = 99999.0
	g.close_grace = 99999.0
	g.touch_range = -1.0
	g.pounce_range = -1.0
	var at := {}
	for i in g.spots.size():
		var ks: Array = g.spots[i].kinds
		if ks.size() == 1 and String(ks[0]).begins_with("hide_") and not at.has(ks[0]):
			at[ks[0]] = i
			_sitter(i, ks[0])
	g.player.light_on = true
	await _look(Vector3(0.0, 0.05, -3.6), Vector3(-3.5, 1.0, -4.2))
	await _shot("h1_corner_from_hall")
	await _look(Vector3(-2.4, 0.05, -3.9), Vector3(-1.45, 0.45, -5.25))
	await _shot("h2_corner_checked")
	await _look(Vector3(0.0, 0.05, -3.0), Vector3(3.5, 1.0, -3.0))
	await _shot("h3_door_from_hall")
	await _look(Vector3(2.6, 0.05, -3.2), Vector3(1.45, 1.4, -2.05))
	await _shot("h4_door_checked")
	await _look(Vector3(6.6, 0.05, -3.4), Vector3(6.6, 0.3, -6.0))
	await _shot("h5_bed_from_door")
	await _look(Vector3(6.4, 0.05, -4.6), Vector3(6.6, 0.05, -5.9))
	await _shot("h6_bed_checked")
	# a turn: step through the living room door, then check the corner
	for f in 36:
		var u := clampf(f / 30.0, 0.0, 1.0)
		var w := smoothstep(0.0, 1.0, clampf((u - 0.45) / 0.35, 0.0, 1.0))
		var pos := Vector3(-0.2, 0.05, -4.0).lerp(Vector3(-2.3, 0.05, -4.0), minf(u / 0.5, 1.0))
		var look := Vector3(-5.0, 1.0, -4.0).lerp(Vector3(-1.45, 0.5, -5.25), w)
		await _look(pos, look)
		await _shot("t%02d" % f)
	get_tree().quit()


## Each real prop next to the sitter folded into it, outside the house on a
## bare floor: front, three-quarter and back views. Real prop on the left.
func _lineup() -> void:
	await _frames(3)
	g.start_night(0)
	for m in g.mimics:
		m.queue_free()
	g.mimics.clear()
	g.spot_owner.clear()
	g.spawn_times.clear()
	g.move_interval = 99999.0
	g.close_grace = 99999.0
	g.touch_range = -1.0
	g.pounce_range = -1.0
	Props.solid(g, Vector3(20, 0.1, 10), Vector3(0, -0.05, 14), Props.mat("floor_wood"))
	Props.box(g, Vector3(20, 3, 0.1), Vector3(0, 1.5, 10.5), Props.mat("wall_living"))
	Poses.report()
	var i := 0
	for k in ["lamp", "plant", "coat_rack", "armchair", "laundry"]:
		var x := -6.0 + i * 3.0
		var real := Props.build(k)
		real.position = Vector3(x - 0.55, 0, 11.3)
		g.add_child(real)
		g.spots.append({"pos": Vector3(x + 0.55, 0, 11.3), "kinds": [k], "view": Vector3(x + 0.55, 0, 20)})
		var m := _sitter(g.spots.size() - 1, k)
		var c := Vector3(x, 0.8, 11.3)
		await _look(Vector3(x, 0.05, 14.4), c)
		await _shot("l%d_%s_a_front" % [i, k])
		await _look(Vector3(x + 2.3, 0.05, 13.3), c)
		await _shot("l%d_%s_b_side" % [i, k])
		await _look(Vector3(x + 1.6, 0.05, 11.0), c + Vector3(0.55, 0, 0))
		await _shot("l%d_%s_c_close" % [i, k])
		real.queue_free()
		g.mimics.erase(m)
		m.queue_free()
		i += 1
	get_tree().quit()


## Room lights, eyes adjusting to the dark, and catching it at a switch.
func _acts() -> void:
	await _frames(3)
	g.start_night(0)
	for m in g.mimics:
		m.queue_free()
	g.mimics.clear()
	g.spot_owner.clear()
	g.spawn_times.clear()
	g.move_interval = 99999.0
	g.close_grace = 99999.0
	await _look(Vector3(-1.6, 0.05, -2.6), Vector3(-5.0, 0.8, -5.5))
	await _shot("a0_torch_on")
	g.player.light_on = false
	await get_tree().create_timer(0.3).timeout
	await _shot("a1_torch_off_eyes_shut")
	await get_tree().create_timer(5.0).timeout
	await _shot("a2_eyes_adjusted")
	var living: Dictionary = g.rooms[0]
	g.room_on[living.id] = true
	g._refresh_lights()
	await _frames(4)
	await _shot("a3_room_light_on")
	# it crawls out to the switch while you're watching
	var m := _sitter(2, "plant")
	await _frames(2)
	g.touch_range = -1.0
	m.errand = "switch"
	m.errand_room = living
	m._start_path(g.stand_point(living.switch), 2.0)
	await _look(Vector3(-4.0, 0.05, -5.6), Vector3(-2.2, 0.5, -4.0))
	for f in 40:
		await get_tree().process_frame
		if m.state == Mimic.State.CAUGHT_OUT:
			break
	await _frames(3)
	await _shot("a4_caught_in_the_act")
	await get_tree().create_timer(1.6).timeout
	await _shot("a5_after")
	get_tree().quit()


## A hunt seen from inside the wardrobe, then from under the bed, plus a lure.
## Watching: it goes to stand in a dark doorway and watch you; you look
## round with the torch beam off to one side, then put it right on it.
## Frames w_000.. for a GIF; prints what it did.
func _watching() -> void:
	await _frames(3)
	g.brain.forget()
	g.start_night(0)
	for m in g.mimics:
		m.queue_free()
	g.mimics.clear()
	g.spot_owner.clear()
	g.spawn_times.clear()
	g.move_interval = 99999.0
	g.close_grace = 99999.0
	g.hunt_cd = 99999.0
	g.elapsed = 30.0
	for r in g.rooms:
		g.room_on[r.id] = false
	g._refresh_lights()
	var m := _sitter(17, "armchair")
	var me := Vector3(5.6, 0.05, -2.2)
	await _look(me, Vector3(8.0, 1.4, -2.2))   # in the bedroom, facing the far wall
	g.player.enabled = false
	var eye0: Vector3 = g.player.camera.global_position
	for id in g.nav_pos:
		var q: Vector3 = g.nav_pos[id]
		var r = g.room_at(q)
		print("node %s %s room=%s d=%.1f los=%s seen=%s" % [id, q, r.id if r != null else "-", g.flat_dist(q, eye0), g.has_line_of_sight(q + Vector3(0, 1.6, 0)), g.is_point_seen(q + Vector3(0, 1.0, 0))])
	var tries := 0
	g.watch_cd = 0.0
	while not m._maybe_watch() and tries < 200:
		g.watch_cd = 0.0
		tries += 1
	print("watch errand: %s, heading for %s" % [m.errand, m.path[m.path.size() - 1] if m.path.size() > 0 else "-"])
	var t := 0.0
	while m.state != m.State.WATCHING and t < 20.0:
		await get_tree().create_timer(0.2).timeout
		t += 0.2
	print("watching at %s after %.1f s" % [m.global_position, t])
	var at := m.global_position + Vector3(0, 1.5, 0)
	var eye: Vector3 = g.player.camera.global_position
	var d: Vector3 = at - eye
	var yaw_on := atan2(-d.x, -d.z)
	var pitch_on := atan2(d.y, Vector2(d.x, d.z).length())
	var n := 0
	for f in 90:
		var k := 0.0
		if f < 25:
			k = lerpf(1.6, 0.6, f / 25.0)       # turning round, beam off to the side
		elif f < 50:
			k = 0.6                               # eyes in the dark, beam beside it
		else:
			k = lerpf(0.6, 0.0, minf((f - 50) / 6.0, 1.0))  # light right on it
		g.player.yaw = yaw_on + k
		g.player.pitch = pitch_on
		await get_tree().create_timer(0.066).timeout
		await _shot("w_%03d" % n)
		n += 1
		if f % 10 == 0:
			print("f%d state=%s watch_t=%.1f" % [f, m.state, m.watch_t])
		if f == 60:
			print("after the light: state=%s errand=%s" % [m.state, m.errand])
	get_tree().quit()


## The touch probe from inside the wardrobe: first visit you hold your
## breath and it misses; it comes back, and this time the hand reaches the
## back. Frames p_000.. for a GIF; prints each outcome.
func _probe() -> void:
	await _frames(3)
	g.brain.forget()
	g.start_night(0)
	for m in g.mimics:
		m.queue_free()
	g.mimics.clear()
	g.spot_owner.clear()
	g.spawn_times.clear()
	g.move_interval = 99999.0
	g.close_grace = 99999.0
	g.hunt_cd = 99999.0
	g.elapsed = 30.0
	g.room_on["bedroom"] = true
	g._refresh_lights()
	var m := _sitter(17, "armchair")
	await _look(Vector3(2.15, 0.05, -6.3), Vector3(4.0, 1.0, -6.3))
	g._hide(g.hides[0])
	g.player.enabled = true
	await _frames(4)
	m.begin_hunt()
	m.hunt_t = 99.0
	g.suspect("wardrobe", 0.6)
	var n := 0
	for visit in 2:
		await get_tree().create_timer(1.5).timeout
		print("visit start: state=%s hunt_t=%.1f" % [m.state, m.hunt_t])
		m._go(g.hides[0].check, "look_in", "wardrobe")
		var t := 0.0
		var started := false
		while t < 9.0 and g.state == g.PLAYING:
			# first visit: hold your breath as soon as it starts feeling
			if visit == 0 and not m._probe.is_empty():
				Input.action_press("crouch")
			else:
				Input.action_release("crouch")
			if not m._probe.is_empty():
				started = true
			if started and m._probe.is_empty() and m._strike_t < 0.0 and visit == 0:
				break
			await get_tree().create_timer(0.1).timeout
			t += 0.1
			await _shot("p_%03d" % n)
			n += 1
		Input.action_release("crouch")
		print("visit %d: probed=%s held=%.1f s, state=%s, lost=%s" % [visit + 1, started, m._probe_held, m.state, g.state != g.PLAYING])
		await _frames(10)
	get_tree().quit()


func _hunt() -> void:
	await _frames(3)
	g.brain.forget()
	g.start_night(0)
	for m in g.mimics:
		m.queue_free()
	g.mimics.clear()
	g.spot_owner.clear()
	g.spawn_times.clear()
	g.move_interval = 99999.0
	g.close_grace = 99999.0
	g.hunt_cd = 99999.0
	g.elapsed = 30.0
	g.room_on["bedroom"] = true
	g._refresh_lights()
	var m := _sitter(17, "armchair")
	await _look(Vector3(2.15, 0.05, -6.3), Vector3(4.0, 1.0, -6.3))
	g._hide(g.hides[0])
	await _frames(4)
	await _shot("h0_wardrobe")
	m.begin_hunt()
	await get_tree().create_timer(2.4).timeout
	m._go(Vector3(3.4, 0, -5.6), "search")
	for i in 6:
		await get_tree().create_timer(0.7).timeout
		await _shot("h1_wardrobe_%d" % i)
	g._unhide()
	m.hunt_t = 99.0
	await _look(Vector3(6.6, 0.05, -5.3), Vector3(6.6, 0.5, -3.0))
	g._hide(g.hides[1])
	m._go(Vector3(5.2, 0, -4.4), "search")
	for i in 4:
		await get_tree().create_timer(0.8).timeout
		await _shot("h2_bed_%d" % i)
	g._unhide()
	# a radio left on draws it out to the living room
	g.brain.uses.erase("lure_radio")
	g.start_noise("radio", g.usables[0].pos)
	await _look(Vector3(-1.4, 0.05, -2.0), Vector3(-4.2, 0.4, -6.0))
	for i in 14:
		await get_tree().create_timer(0.7).timeout
		if m.global_position.distance_to(Vector3(-4.2, 0, -6.1)) < 2.6:
			break
	await _shot("h3_at_the_radio")
	await get_tree().create_timer(1.5).timeout
	await _shot("h4_radio_off")
	# the dust sheet comes off
	await _look(Vector3(-5.8, 0.05, -4.6), Vector3(-7.3, 0.5, -5.2))
	g.player.light_on = true
	await _frames(2)
	await _shot("h5_sheet_on")
	g._use(g.usables[4])
	await _frames(3)
	await _shot("h6_sheet_off")
	print("noises left: ", g.noises.keys(), " state ", m.state, " pos ", m.global_position)
	get_tree().quit()


var _tick_print := -1

## Several nights, fast, with you standing about: when do hunts start and end?
func _hunt_sim() -> void:
	await _frames(3)
	Engine.time_scale = 6.0
	for n in [0, 2, 4]:
		g.start_night(n)
		g.close_grace = 99999.0  # it never strikes from hiding, so we see the hunts
		await _look(Vector3(0, 0.05, 2.0), Vector3(-3, 1.5, 2.0))
		g.player.light_on = n != 0
		if n == 0:
			g._hide(g.hides[0])  # night 1: spend it in the wardrobe
		var last := -1
		var log := []
		while g.state == g.PLAYING and g.elapsed < 150.0:
			await get_tree().physics_frame
			if g.player.hidden == "":
				g.player.yaw += 0.4 / 60.0
			if int(g.elapsed) % 10 == 0 and int(g.elapsed) != _tick_print:
				_tick_print = int(g.elapsed)
				print("t=", _tick_print, " cd=", g.hunt_cd, " anger=", g.anger, " since=", g.since_hunt, " n=", g.mimics.size(), " ", log, " ", g.mimics.map(func(mm): return [mm.global_position, mm.hunt_wind, g.is_mimic_seen(mm)]))
			for m in g.mimics:
				if m.state != last:
					log.append("%.0f:%s" % [g.elapsed, Mimic.State.keys()[m.state]])
					last = m.state
		print("night %d: end state=%d at %.0f caught_by=%s\n  %s" % [n + 1, g.state, g.elapsed, g.caught_by, " ".join(log)])
		await get_tree().create_timer(2.0).timeout
	get_tree().quit()


## How long a chase lasts once you break away: 1) dive into the wardrobe,
## 2) run off and stand still out of sight, 3) keep running in circles.
func _chase_sim() -> void:
	await _frames(3)
	Engine.time_scale = 4.0
	for mode in ["wardrobe", "slip_away", "run"]:
		g.start_night(2)
		g.close_grace = 99999.0
		g.touch_range = 0.4
		await _look(Vector3(0, 0.05, 2.0), Vector3(-3, 1.5, 2.0))
		g.player.light_on = true
		var m: Mimic = g.mimics[0]
		m.global_position = Vector3(-2.5, 0, 2.0)
		m._start_chase()
		var t0: float = g.elapsed
		var log := []
		var last := -1
		var acted := false
		while g.state == g.PLAYING and g.elapsed - t0 < 45.0:
			await get_tree().physics_frame
			var e: float = g.elapsed - t0
			if not acted and e > 2.0:
				acted = true
				match mode:
					"wardrobe": g._hide(g.hides[0])
					"slip_away": g.player.global_position = Vector3(6.6, 0.05, -6.0)
			if mode == "run":
				var a := e * 0.5
				g.player.global_position = Vector3(1.5 + cos(a) * 2.5, 0.05, -1.0 + sin(a) * 2.5)
			if m.state != last:
				log.append("%.1f:%s" % [e, Mimic.State.keys()[m.state]])
				last = m.state
			if m.state == Mimic.State.HIDING and e > 3.0:
				break
		print("chase %s: end state=%d after %.1fs  %s" % [mode, g.state, g.elapsed - t0, " ".join(log)])
		if g.player.hidden != "":
			g._unhide()
		await get_tree().create_timer(1.0).timeout
	get_tree().quit()
