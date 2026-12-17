## Dev: `-- --ch1creature --out=DIR` puts the creature on the farm at night
## and saves what the window shows (film look included): true form in the yard and
## hall, lit and unlit, near and far; disguises beside the real props.
extends Node

var c
var out := "/tmp/creature"
var body: CreatureBody
var fold_kind := "hay_bale"
var fold_only := false
var kit_only: Array = []
var ribs_only := false
var glow_only := false
var outdoor_only := false
var flash_only := false
var crawl_only := false


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--glow":
			glow_only = true
		elif a == "--flash":
			flash_only = true
		elif a == "--outdoor":
			outdoor_only = true
		elif a == "--crawl":
			crawl_only = true
		elif a == "--ribs":
			ribs_only = true
		elif a.begins_with("--kit="):
			kit_only = Array(a.substr(6).split(","))
		elif a.begins_with("--fold="):
			fold_kind = a.substr(7)
			fold_only = true
	if "--smooth" in OS.get_cmdline_user_args():
		GameSettings.smooth_light = true
		GameSettings.apply()
	DirAccess.make_dir_recursive_absolute(out)
	await get_tree().create_timer(9.0).timeout
	c.flags.open = true
	c.flags.gate_closed = true
	c.flags.power_cut = true
	c._set_power(false)
	c.night = 1.0
	c.t = 999.0
	body = CreatureBody.new()
	c.world.add_child(body)
	_flesh()
	if crawl_only:
		await _crawl()
		get_tree().quit()
		return
	if flash_only:
		await _flash()
		get_tree().quit()
		return
	if outdoor_only:
		await _outdoor()
		get_tree().quit()
		return
	if glow_only:
		await _glow()
		get_tree().quit()
		return
	if ribs_only:
		c._set_power(true)
		await _ribs()
		get_tree().quit()
		return
	if not kit_only.is_empty():
		c._set_power(true)
		await _kit(kit_only)
		get_tree().quit()
		return
	if fold_only:
		c._set_power(true)
		await _fold_frames()
		get_tree().quit()
		return
	# --- true form in the yard, by the yard lamp's pool and beyond it
	body.apply(Poses.stand())
	await _place(Vector3(0, 0, 6.0), 0.0)
	await _view(Vector3(0, 0.05, 9.0), "01_yard_3m_torch", true)
	await _view(Vector3(2.6, 0.05, 7.6), "01b_yard_3m_side_torch", true)
	await _view(Vector3(0, 0.05, 9.0), "02_yard_3m_torch_off", false, 5.0)
	await _view(Vector3(0, 0.05, 14.5), "03_yard_10m_torch", true)
	body.apply(Poses.rear())
	await _place(Vector3(0, 0, 6.0), 0.0)
	await _view(Vector3(0, 0.05, 8.2), "04_yard_rearing_2m_torch", true, 0.3)
	body.apply(Poses.listen(0.4, 0.25))
	await _place(Vector3(0.2, 0, 6.0), 0.0)
	await _view(Vector3(0, 0.05, 10.0), "05_yard_stalking_4m_torch", true)
	# --- in the dark hall, half round the stair
	body.apply(Poses.stand(-0.5))
	await _place(Vector3(0.3, 0, -6.5), 0.0)
	await _view(Vector3(0, 0.05, -1.5), "06_hall_5m_torch", true)
	await _view(Vector3(0, 0.05, -4.5), "07_hall_2m_torch_off", false, 5.0)
	# --- disguises next to the real thing, living room
	_skin("lamp")
	body.apply(Poses.lamp())
	await _place(Vector3(4.3, 0, -0.5), PI)
	await _view(Vector3(3.6, 0.05, -4.2), "08_lamp_disguise_beside_real_lamp", true, 0.3, PI - 0.05)
	await _view(Vector3(1.8, 0.05, -1.0), "09_lamp_disguise_from_the_side", true, 0.3, -PI * 0.5 + 0.1)
	_skin("plant")
	body.apply(Poses.plant())
	await _place(Vector3(-0.6, 0, -11.0), 0.0)
	await _view(Vector3(0.7, 0.05, -7.0), "10_plant_disguise_end_of_hall", true)
	# --- the kit: every disguise in the lit living room, torch on
	c._set_power(true)
	await _kit(["lamp", "plant", "coat_rack", "armchair", "laundry", "hay_bale", "feed_sack", "covered_table", "scarecrow", "tarp"])
	await _fold_frames()
	get_tree().quit()


func _kit(kinds: Array) -> void:
	for k in kinds:
		_skin(k)
		body.apply(Poses.get_pose(k))
		# facing the sofa side of the room; front view and three-quarter
		var yaw := 0.0
		await _place(Vector3(1.5, 0, -26.0), yaw)
		var f := Vector3(sin(yaw), 0, cos(yaw))
		var sd := Vector3(cos(yaw), 0, -sin(yaw))
		var low: bool = k in ["hay_bale", "feed_sack", "laundry", "covered_table", "armchair", "hide_corner", "hide_under", "tarp"]
		var h := 0.45 if low else 1.25
		var dist := 1.9 if low else 2.8
		await _view(body.global_position + f * dist + Vector3(0, 0.05, 0), "kit_front_" + k, true, 0.2, null, h)
		await _view(body.global_position + (f + sd).normalized() * dist + Vector3(0, 0.05, 0), "kit_34_" + k, true, 0.2, null, h)


## The slow fold into a disguise, on the barn floor under the lamp, seen
## from the front three-quarter (frames for a GIF): crouch, curl, the
## bladders swell, the ribs and hands drag the skin over, the hide changes.
func _fold_frames() -> void:
	_flesh()
	await _place(Vector3(1.5, 0, -26.0), 0.0)
	var a := Poses.stand()
	var b := Poses.get_pose(fold_kind)
	var g := Poses.gather_for(fold_kind)
	_skin(fold_kind)
	body.set_flesh_mix(1.0)
	var cam := body.global_position + Vector3(1.2, 0.05, 1.6)
	for f in 84:
		var u := f / 76.0
		body.apply(CreatureBody.fold(a, b, minf(u, 1.0), g))
		body.set_flesh_mix(1.0 - smoothstep(0.72, 1.0, u))
		await _view(cam, "fold_%02d" % f, true, 0.0, null, 0.35)


## The ribs, peacock-style: each way of carrying them, front and 3/4
## (rib_<mode>_front / _34), then frames of it changing between them.
func _ribs() -> void:
	_flesh()
	await _place(Vector3(1.5, 0, -26.0), 0.0)
	var looks := []
	for m in Poses.RIB_MODES:
		looks.append([m, 0])
	looks.append(["sectioned", 1])
	looks.append(["sectioned", 3])
	var f := Vector3(0, 0, 1)
	var sd := Vector3(1, 0, 0)
	for l in looks:
		var p := Poses.stand()
		Poses.ribs_mode(p, l[0], Poses.SECTIONS[l[1]])
		body.apply(p)
		var nm: String = l[0] + ("" if l[0] != "sectioned" else str(l[1]))
		await _view(body.global_position + f * 3.4 + Vector3(0, 0.05, 0), "rib_%s_front" % nm, true, 0.2, null, 1.4)
		await _view(body.global_position + (f + sd * 0.8).normalized() * 3.4 + Vector3(0, 0.05, 0), "rib_%s_34" % nm, true, 0.2, null, 1.4)
	# changing: folded -> spiky -> mane -> sectioned -> folded
	var seq := [["folded", 0], ["spiky", 0], ["mane", 0], ["sectioned", 0], ["sectioned", 1], ["folded", 0]]
	var n := 0
	var cam := body.global_position + (f + sd * 0.6).normalized() * 3.4 + Vector3(0, 0.05, 0)
	for j in seq.size() - 1:
		var a := Poses.stand()
		Poses.ribs_mode(a, seq[j][0], Poses.SECTIONS[seq[j][1]])
		var b := Poses.stand()
		Poses.ribs_mode(b, seq[j + 1][0], Poses.SECTIONS[seq[j + 1][1]])
		for k in 22:
			var u := minf(k / 14.0, 1.0)
			body.apply(CreatureBody.blend(a, b, u))
			await _view(cam, "ribchange_%03d" % n, true, 0.0, null, 1.4)
			n += 1


## Its own light, in the dark house with the power off and the torch off
## (frames for a GIF): a lamp ON in the living-room corner, walked up to;
## a wall light in the hall; the lure low at the end of the hall.
func _glow() -> void:
	var n := 0
	var shots := [
		["lamp_lit", Vector3(5.5, 0, -4.5), -PI * 0.25, Vector3(1.7, 0.05, -0.6), Vector3(4.2, 0.05, -3.0), 1.3, 70],
		["wall_light", Vector3(-1.2, 0, -6.5), PI * 0.5, Vector3(0.6, 0.05, -1.0), Vector3(0.5, 0.05, -4.6), 1.6, 50],
		["lure", Vector3(0.0, 0, -10.6), 0.0, Vector3(0.0, 0.05, -2.0), Vector3(0.0, 0.05, -8.6), 0.3, 70],
	]
	# the wall light goes on the first flat stretch of hall wall to the west
	var space := body.get_world_3d().direct_space_state
	for z in [-3.0, -4.0, -5.0, -7.0, -8.0]:
		var q := PhysicsRayQueryParameters3D.create(Vector3(0, 1.6, z), Vector3(-4, 1.6, z))
		var h := space.intersect_ray(q)
		if not h.is_empty() and absf((h.normal as Vector3).x) > 0.9 and absf((h.position as Vector3).x) < 2.0:
			var hp: Vector3 = h.position
			var nrm: Vector3 = h.normal
			shots[1] = ["wall_light", Vector3(hp.x, 0, hp.z), atan2(nrm.x, nrm.z), Vector3(hp.x + nrm.x * 1.0, 0.05, hp.z + 4.0), Vector3(hp.x + nrm.x * 1.0, 0.05, hp.z + 1.3), 1.75, 50]
			print("wall light at ", hp)
			break
	for s in shots:
		_skin(s[0])
		body.apply(Poses.get_pose(s[0]))
		await _place(s[1], s[2])
		var frames: int = s[6]
		for f in frames:
			var u := smoothstep(0.0, 1.0, minf(f / float(frames - 12), 1.0))
			body.glow_clock = n / 15.0
			body._process(0.0)
			var cam: Vector3 = (s[3] as Vector3).lerp(s[4], u)
			await _view(cam, "glow_%03d" % n, false, 0.0, null, s[5])
			n += 1
	body.glow_clock = -1.0


func _flesh() -> void:
	body.set_skin({})
	body.set_disguise("")
	for m in body.all_mats():
		m.set_shader_parameter("flesh_cut", -1000.0)


func _skin(kind: String) -> void:
	body.set_skin(Poses.skin(kind))
	body.set_disguise(kind if not ("--realshadow" in OS.get_cmdline_user_args()) else "")
	for m in body.all_mats():
		m.set_shader_parameter("flesh_cut", -1000.0)


func _place(pos: Vector3, yaw: float) -> void:
	body.global_position = pos
	body.rotation.y = yaw
	await get_tree().process_frame


## stand the player at `pos` looking at the creature, torch on or off
func _view(pos: Vector3, name: String, torch: bool, wait := 0.3, yaw = null, aim := 1.0) -> void:
	var p: Player = c.player
	p.global_position = pos
	p.velocity = Vector3.ZERO
	var to := body.global_position + Vector3(0, aim, 0) - (pos + Vector3(0, 1.6, 0))
	p.yaw = yaw if yaw != null else atan2(-to.x, -to.z)
	p.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	p.light_on = torch
	p.cooldown = 0.0
	c.dark_adapt = 0.0 if torch else 1.0
	for i in 4:
		await get_tree().physics_frame
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


## `--outdoor`: the outdoor disguises beside the real things they copy
## (scarecrow behind the barn, tarp by the woodshed), then frames of it
## creeping crouched through the tall grass by the west hedge (grass_NN).
func _outdoor() -> void:
	# a work light over each pair, so the comparison reads
	var lamp := OmniLight3D.new()
	lamp.omni_range = 7.0
	lamp.light_energy = 1.6
	c.world.add_child(lamp)
	for k in [["scarecrow", Vector3(-7.0, 0, -31.0), Vector3(-8.0, 3.2, -29.0), Vector3(-7.6, 0.05, -25.6), 1.3],
			["tarp", Vector3(14.6, 0, -22.8), Vector3(13.0, 2.5, -22.0), Vector3(11.6, 0.05, -21.4), 0.3]]:
		_skin(k[0])
		body.apply(Poses.get_pose(k[0]))
		await _place(k[1], -0.15 if k[0] == "scarecrow" else -PI * 0.5)
		lamp.global_position = k[2]
		await _view(k[3], "out_%s_beside_real" % k[0], true, 0.3, null, k[4])
		# aim between the two: the camera looks at the creature, nudge it
		var p: Player = c.player
		p.yaw += -0.2 if k[0] == "scarecrow" else 0.3
		await get_tree().create_timer(0.2).timeout
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png("%s/out_%s_pair.png" % [out, k[0]])
	lamp.queue_free()
	# creeping through the grass: crouched in its own skin, torch on it
	_flesh()
	var a := Vector3(-19.4, 0, -12.0)
	var b := Vector3(-19.2, 0, -22.0)
	var eye := Vector3(-14.5, 0.05, -15.0)
	for i in 70:
		var u := i / 69.0
		var pos := a.lerp(b, u)
		body.apply(Poses.gather())
		await _place(pos, PI)
		Grass.push(1, pos, 1.0)
		await _view(eye, "grass_%02d" % i, i % 30 < 18, 0.0, null, 0.5)


## `--crawl`: the crawlspace. You on your belly under the dining room, torch
## on, house lights on (crawl_NN): it comes at you prone between the piers.
## Then from the kitchen, with the trapdoor open (reach_NN): its arm comes up
## through the hole and its hand lays itself flat on the boards.
func _crawl() -> void:
	c._set_power(true)
	c._open_hatch("kitchen")
	var p: Player = c.player
	var eye := Vector3(-3.0, -0.95, -1.4)
	p.set_crawl(true)
	# along its lanes: up from under the kitchen trapdoor, then straight at you
	var route := [Vector3(-4.6, -1.0, -7.6), Vector3(-3.0, -1.0, -4.8), Vector3(-3.0, -1.0, -3.0)]
	var n := 0 if "--reach" in OS.get_cmdline_user_args() else 64
	var total: float = route[0].distance_to(route[1]) + route[1].distance_to(route[2])
	for i in n:
		var d := total * float(i) / (n - 1)
		var seg := 0 if d < route[0].distance_to(route[1]) else 1
		var d0: float = d if seg == 0 else d - route[0].distance_to(route[1])
		var dir: Vector3 = (route[seg + 1] - route[seg]).normalized()
		var pos: Vector3 = route[seg] + dir * d0
		body.apply(Poses.prone(0.01 + i * 0.55))
		await _place(pos, atan2(dir.x, dir.z))
		p.global_position = eye
		p.velocity = Vector3.ZERO
		p.yaw = 0.0
		p.pitch = 0.12
		p.light_on = i > 12
		p.cooldown = 0.0
		c.dark_adapt = 1.0
		for k in 2:
			await get_tree().physics_frame
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png("%s/crawl_%02d.png" % [out, i])
	# the kitchen: standing by the counter, the open trapdoor ahead
	p.set_crawl(false)
	# trapdoor centre minus Poses.REACH_HOLE turned by its yaw (PI)
	await _place(Vector3(-4.6 + Poses.REACH_HOLE.x, -1.0, -8.6 + Poses.REACH_HOLE.z), PI)
	Input.action_press("crouch")
	p.global_position = Vector3(-4.3, 0.05, -10.0)
	await get_tree().create_timer(0.6).timeout
	var m := 48
	for i in m:
		var r := smoothstep(0.0, 1.0, clampf(float(i - 6) / (m - 14), 0.0, 1.0))
		var pz := Poses.prone(0.0, r)
		# the fingers open as it feels about, then grip the boards
		pz.spread = [0.6, 0.8 + r * 1.2]
		body.apply(pz)
		await get_tree().process_frame
		p.global_position = Vector3(-4.3, 0.05, -10.0)
		p.velocity = Vector3.ZERO
		var to := Vector3(-4.6, 0.3, -8.6) - (p.global_position + Vector3(0, 0.95, 0))
		p.yaw = atan2(-to.x, -to.z)
		p.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		p.light_on = true
		p.cooldown = 0.0
		c.dark_adapt = 0.0
		for k in 2:
			await get_tree().physics_frame
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png("%s/reach_%02d.png" % [out, i])


## `--flash`: the overcharge flash and what it leaves on your sight, by time.
func _flash() -> void:
	body.apply(Poses.stand(-0.5))
	await _place(Vector3(0.3, 0, -6.5), 0.0)
	await _view(Vector3(0, 0.05, -1.5), "f0_before", true)
	c.player.fire_burst()
	var t0 := Time.get_ticks_msec()
	for shot in [["f1_flash", 0.12], ["f2_clearing", 0.9], ["f3_afterimage", 1.8], ["f4_afterimage", 4.0], ["f5_fading", 7.5]]:
		var wait: float = shot[1] - (Time.get_ticks_msec() - t0) / 1000.0
		if wait > 0.0:
			await get_tree().create_timer(wait).timeout
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png("%s/%s.png" % [out, shot[0]])
		print("shot ", shot[0], " cooldown ", c.player.cooldown, " beam ", c.player.beam_on())
