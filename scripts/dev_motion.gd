extends Node
## Dev only: renders the creature's motion clips frame by frame, on a small
## stage away from the house. `godot -- --motion=unfold|run|wall|chair --out=DIR`
## Frames are written as DIR/<clip>_0000.png ... at 15 fps of game time.

const FPS := 15.0
const STAGE := Vector3(40, 0, 0)
const CAM_EYE := 1.5

var g: Node
var out := "user://motion"
var clip := "unfold"
var cam: Camera3D
var rig: Node3D
var body: CreatureBody
var frame := 0
var phase := 0.0
var props: Array = []
var shake := 0.0

const UNFOLD := CreatureBody.UNFOLD
const FOLD := CreatureBody.FOLD
var clock := 0.0


## The gait with signs of life on top.
func _gp(stride := 0.32, lean := 0.0) -> Dictionary:
	var l := Poses.life(clock)
	return Poses.walk(phase, stride, lean, l.x, l.y)


func _ready() -> void:
	g = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a.begins_with("--motion="):
			clip = a.substr(9)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _run() -> void:
	for i in 3:
		await get_tree().process_frame
	g.start_night(0)
	for m in g.mimics:
		m.queue_free()
	g.mimics.clear()
	g.move_interval = 99999.0
	g.close_grace = 99999.0
	g.touch_range = -1.0
	g.pounce_range = -1.0
	g.hud.visible = false
	_build_stage()
	rig = Node3D.new()
	g.add_child(rig)
	body = CreatureBody.new()
	rig.add_child(body)
	match clip:
		"unfold": await _unfold()
		"run": await _run_charge()
		"wall": await _wall()
		"chair": await _chair()
		"poses": await _poses()
		"match": await _match()
		"stalk": await _stalk()
		"house": await _house()
		"wardrobe": await _wardrobe()
		"disguise": await _disguise()
	get_tree().quit()


# ------------------------------------------------------------------ stage

func _w(v: Vector3) -> Vector3:
	return STAGE + v


func _build_stage() -> void:
	Props.solid(g, Vector3(7, 0.1, 7), _w(Vector3(0, -0.05, 0)), Props.mat("floor_wood"))
	Props.box(g, Vector3(7, 3, 0.1), _w(Vector3(0, 1.5, -3.05)), Props.mat("wall_living"))
	Props.box(g, Vector3(0.1, 3, 7), _w(Vector3(-3.55, 1.5, 0)), Props.mat("wall_living"))
	Props.box(g, Vector3(0.1, 3, 7), _w(Vector3(3.55, 1.5, 0)), Props.mat("wall_living"))
	Props.box(g, Vector3(7, 0.1, 7), _w(Vector3(0, 3.05, 0)), Props.mat("ceiling") if Props.MATS.has("ceiling") else Props.mat("wall_living"))
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.86, 0.66)
	l.light_energy = 1.5
	l.omni_range = 7.5
	l.shadow_enabled = true
	l.position = _w(Vector3(0.3, 2.6, 0.2))
	g.add_child(l)
	cam = Camera3D.new()
	cam.fov = 70
	g.add_child(cam)
	cam.make_current()
	# a torch in your hand, like in the game
	var torch := SpotLight3D.new()
	torch.light_color = Color(1.0, 0.95, 0.85)
	torch.light_energy = 1.6
	torch.spot_range = 9.0
	torch.spot_angle = 27.0
	torch.shadow_enabled = true
	torch.position = Vector3(0.15, -0.25, 0)
	cam.add_child(torch)


func _prop(kind: String, at: Vector3) -> void:
	var p := Props.build(kind)
	p.position = _w(at)
	g.add_child(p)
	props.append(p)


func _cam(eye: Vector3, look: Vector3) -> void:
	cam.position = _w(eye)
	cam.look_at(_w(look))
	if shake > 0.0:
		cam.position += Vector3(randf() - 0.5, randf() - 0.5, 0) * shake * 0.12
		cam.rotation.z += (randf() - 0.5) * shake * 0.05


# ------------------------------------------------------------------ creature

func _skin(kind: String, wall := false) -> void:
	if kind == "flesh":
		body.set_skin({})
	elif wall:
		var m := {}
		for r in body.parts.keys():
			m[r] = "wall_living"
		body.set_skin(m)
	else:
		body.set_skin(Poses.skin(kind))
	for m in body.all_mats():
		m.set_shader_parameter("flesh_cut", -10.0)
		if wall:
			m.set_shader_parameter("texel_size", 0.0625)
			m.set_shader_parameter("world_tex", 1.0)
			m.set_shader_parameter("tex_offset", _w(Vector3(0, 1.5, -3.05)))


func _drain(v: float) -> void:
	for m in body.all_mats():
		m.set_shader_parameter("flesh_mix", v)
		m.set_shader_parameter("mimic_origin", rig.global_position)
		m.set_shader_parameter("mimic_face", rig.global_transform.basis.z)


func _breathe(t: float) -> void:
	rig.scale = Vector3(1.0, 1.0 + 0.006 * sin(t * 1.8), 1.0)
	for m in body.all_mats():
		m.set_shader_parameter("pulse", 0.5 + 0.5 * sin(t * 1.8))


func _place(at: Vector3, yaw: float) -> void:
	rig.position = _w(at)
	rig.rotation.y = yaw


func _face(dir: Vector3) -> float:
	return atan2(dir.x, dir.z)


## Crawl along `pts` (a polyline) at `speed`; returns [position, yaw, done].
func _along(pts: Array, dist: float) -> Array:
	var d := dist
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var seg := a.distance_to(b)
		if d <= seg:
			return [a.lerp(b, d / seg), _face(b - a), false]
		d -= seg
	var n := pts.size()
	return [pts[n - 1], _face(pts[n - 1] - pts[n - 2]), true]


func _gait(dt: float, speed: float, stride := 0.32) -> void:
	phase += speed * dt / (stride * 4.0) * TAU * Poses.hitch(phase)


func _snap() -> void:
	clock += 1.0 / FPS
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s_%04d.png" % [out, clip, frame])
	frame += 1


func _black(n: int) -> void:
	var cl := CanvasLayer.new()
	var r := ColorRect.new()
	r.color = Color.BLACK
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	cl.add_child(r)
	g.add_child(cl)
	for i in n:
		await _snap()


# ------------------------------------------------------------------ clips

## A plant beside a real plant unfolds into its true shape, crawls across
## and folds itself into a floor lamp beside a real one.
func _unfold() -> void:
	_prop("plant", Vector3(-1.6, 0, -2.4))
	_prop("lamp", Vector3(0.75, 0, -2.5))  # the real one it folds in beside
	var a := Vector3(-0.4, 0, -2.3)
	var b := Vector3(1.7, 0, -2.4)
	var path := [a + Vector3(0, 0, 0.5), Vector3(0.6, 0, -1.2), b + Vector3(0, 0, 0.4), b]
	_skin("plant")
	body.set_disguise("plant")
	var plant := Poses.plant()
	var lamp := Poses.lamp()
	var yaw := 0.0
	var pos := a
	var walked := 0.0
	var dt := 1.0 / FPS
	var t := 0.0
	var crawl_at_fold := {}
	while t < 12.0:
		var eye := Vector3(0.1, CAM_EYE, 0.7)
		_cam(eye, Vector3(0.1, 0.6, -2.3))
		if t < 1.2:
			body.apply(plant)
			_drain(0.0)
		elif t < 2.1:  # the colour drains out of it in blotches
			body.apply(plant)
			_drain(smoothstep(1.2, 2.1, t))
		elif t < 4.3:  # it unfolds, facing you: organs first, then the body
			body.set_disguise("")
			var u := (t - 2.1) / 2.2
			body.apply(CreatureBody.blend_bones(plant, Poses.listen(0.0, 0.1), u, UNFOLD))
			pos = a.lerp(a + Vector3(0, 0, 0.5), smoothstep(0.5, 1.0, u))
			_drain(1.0)
		elif t < 4.8:  # a beat: it looks at you
			body.apply(Poses.listen(0.0, 0.1))
		elif t < 7.8:
			walked += 1.25 * dt
			var r := _along(path, walked)
			pos = r[0]
			yaw = lerp_angle(yaw, r[1], 0.35)
			_gait(dt, 1.25)
			body.apply(_gp())
			if r[2]:
				t = maxf(t, 7.79)
		elif t < 8.3:  # turns its back to the wall
			yaw = lerp_angle(yaw, 0.0, 0.3)
			_gait(dt, 0.6)
			crawl_at_fold = _gp()
			body.apply(crawl_at_fold)
			if t + dt >= 8.3:
				_skin("lamp")
				body.set_disguise("lamp")  # the real lamp's shadow, as in the game
				_drain(1.0)
		elif t < 11.0:  # folds into a lamp: body, then knob, then the shade snaps open
			yaw = 0.0
			var u := (t - 8.3) / 2.7
			body.apply(CreatureBody.blend_bones(crawl_at_fold, lamp, u, FOLD))
		elif t < 11.6:  # and the lamp's colours seep back in
			body.apply(lamp)
			_drain(1.0 - smoothstep(11.0, 11.6, t))
		else:
			_drain(0.0)
		_place(pos, yaw)
		_breathe(t)
		if t >= 2.1 and t < 11.6:
			for m in body.all_mats():
				m.set_shader_parameter("mimic_origin", rig.global_position)
		await _snap()
		t += dt


## Its true form scuttling round the room, then it turns and comes for you.
func _run_charge() -> void:
	_skin("flesh")
	_drain(1.0)
	var dt := 1.0 / FPS
	var t := 0.0
	var centre := Vector3(0, 0, -1.0)
	var rad := 1.6
	var ang := PI
	var pos := centre + Vector3(cos(ang), 0, sin(ang)) * rad
	var yaw := 0.0
	var eye := Vector3(0, CAM_EYE, 3.0)
	var rear_from := {}
	var reared := 0.0
	var look := Vector3(0, 0.75, -1.0)
	while t < 6.4:
		if t < 3.4:  # laps the room, fast and low
			ang -= 3.1 / rad * dt
			var np := centre + Vector3(cos(ang), 0, sin(ang)) * rad
			yaw = lerp_angle(yaw, _face(np - pos), 0.5)
			pos = np
			_gait(dt, 3.1, 0.4)
			body.apply(_gp(0.4, 0.45))
		elif t < 3.9:  # skids round to face you
			var to := eye - pos
			to.y = 0
			yaw = lerp_angle(yaw, _face(to), 0.35)
			_gait(dt, 0.8, 0.4)
			body.apply(_gp(0.4, 0.45))
		elif reared == 0.0:  # charges
			var to := eye - pos
			to.y = 0
			yaw = _face(to)
			pos += to.normalized() * 4.6 * dt
			_gait(dt, 4.6, 0.44)
			body.apply(_gp(0.44, 0.6))
			if to.length() < 2.9:
				reared = t
				rear_from = _gp(0.44, 0.6)
		else:  # rears up into your face
			var u := (t - reared) / 0.3
			var to := eye - pos
			to.y = 0
			if to.length() > 2.0:
				pos += to.normalized() * 2.5 * dt
			body.apply(CreatureBody.blend_bones(rear_from, Poses.rear(), minf(u, 1.0)))
			shake = clampf(u, 0.0, 1.0)
			if t - reared > 0.75:
				_place(pos, yaw)
				await _black(8)
				return
		var bob := absf(sin(phase)) * 0.05 if reared == 0.0 else 0.0
		_place(pos + Vector3(0, bob, 0), yaw)
		_breathe(t)
		if t > 3.4:  # your eyes snap to it
			var want := pos + Vector3(0, 0.9 if reared == 0.0 else 1.7, 0)
			look = look.lerp(want, 0.25)
		_cam(eye, look)
		await _snap()
		t += dt


## It comes at you slowly down the room in its own shape, ribs up: stops
## dead mid-stride, holds, snaps its head round, comes on. Then it stands
## still in front of you, and folds down over you.
func _stalk() -> void:
	_skin("flesh")
	_drain(1.0)
	var dt := 1.0 / FPS
	var t := 0.0
	var pos := Vector3(-0.4, 0, -2.4)
	var eye := Vector3(0, CAM_EYE, 3.0)
	var hold := 0.0
	var holds := [0.9, 2.3]
	var look := 0.0
	var look_to := 0.0
	var reared := -1.0
	var from := {}
	var p := {}
	while t < 7.5:
		var to := eye - pos
		to.y = 0
		var yaw := _face(to)
		if reared < 0.0 and to.length() > 2.2:
			if hold <= 0.0 and not holds.is_empty() and t > holds[0]:
				holds.pop_front()
				hold = randf_range(0.8, 1.3)
				look_to = [0.9, -0.7][holds.size() % 2]
			if hold > 0.0:
				hold -= dt
				if hold < 0.35:
					look_to = 0.0
			else:
				pos += to.normalized() * 1.1 * dt
				_gait(dt, 1.1, 0.3)
			look = move_toward(look, look_to, dt * 9.0)
			var l := Poses.life(clock)
			p = Poses.walk(phase, 0.3, 0.0, look, l.y * 0.5)
		elif reared < 0.0:
			reared = t
			from = p
		else:
			var u := (t - reared - 1.2) / 0.35
			if u < 0.0:  # stands, watching
				p = CreatureBody.blend_bones(from, Poses.stand(0.25), minf((t - reared) / 0.5, 1.0))
			else:
				p = CreatureBody.blend_bones(Poses.stand(0.25), Poses.rear(), minf(u, 1.0))
				shake = clampf(u, 0.0, 1.0) * 0.5
				if u > 2.0:
					await _black(8)
					return
		body.apply(p)
		_place(pos, yaw)
		_cam(eye, pos.lerp(eye, 0.1) + Vector3(0, 1.3, 0))
		await _snap()
		t += dt


## It crawls into the corner, climbs the wall backwards and flattens into
## the wallpaper. Then you walk up to it.
func _wall() -> void:
	_skin("flesh")
	_drain(1.0)
	var dt := 1.0 / FPS
	var t := 0.0
	var spot := Vector3(-2.35, 0, -3.0)
	var path := [Vector3(1.4, 0, -0.4), Vector3(-1.0, 0, -1.4), spot + Vector3(0, 0, 0.75)]
	var pos: Vector3 = path[0]
	var yaw := 0.0
	var walked := 0.0
	var from := {}
	var flat := Poses.wall_flat()
	var arrive := 99.0
	while t < 10.5:
		var eye := Vector3(-0.6, CAM_EYE, 1.4)
		var look := Vector3(-2.2, 1.0, -2.9)
		if t < arrive:
			walked += 1.4 * dt
			var r := _along(path, walked)
			pos = r[0]
			yaw = lerp_angle(yaw, r[1], 0.35)
			_gait(dt, 1.4)
			body.apply(_gp())
			if r[2]:
				arrive = t
		elif t < arrive + 0.6:  # turns round, back to the wall
			yaw = lerp_angle(yaw, 0.0, 0.3)
			_gait(dt, 0.7)
			from = _gp()
			body.apply(from)
		elif t < arrive + 2.0:  # backs up and climbs, spreading flat
			yaw = 0.0
			var u := (t - arrive - 0.6) / 1.4
			pos = (spot + Vector3(0, 0, 0.75)).lerp(spot, smoothstep(0.0, 0.7, u))
			body.apply(CreatureBody.blend_bones(from, flat, u, FOLD))
			if t + dt >= arrive + 2.0:
				_skin("wall", true)
				_drain(1.0)
		elif t < arrive + 3.0:  # the wallpaper's stripes seep into its hide
			body.apply(flat)
			_drain(1.0 - smoothstep(arrive + 2.0, arrive + 3.0, t))
		else:
			_drain(0.0)
			# hold, then walk up to the corner
			var u := smoothstep(arrive + 4.2, arrive + 6.6, t)
			eye = eye.lerp(Vector3(-1.9, CAM_EYE, -0.9), u)
			look = look.lerp(Vector3(-2.6, 1.25, -3.0), u)
		_place(pos, yaw)
		if t < arrive + 2.0:
			_breathe(t)
		else:
			# on the wall it is a flat picture: no breathing, nothing moves
			rig.scale = Vector3.ONE
			for m in body.all_mats():
				m.set_shader_parameter("pulse", 0.5)
		for m in body.all_mats():
			m.set_shader_parameter("mimic_origin", rig.global_position)
		_cam(eye, look)
		await _snap()
		t += dt


## It crawls in beside the dust-sheeted armchair and folds into a second one.
func _chair() -> void:
	_prop("armchair", Vector3(-1.2, 0, -2.3))
	_skin("flesh")
	_drain(1.0)
	var dt := 1.0 / FPS
	var t := 0.0
	var spot := Vector3(0.4, 0, -2.3)
	var path := [Vector3(2.4, 0, 0.2), Vector3(1.4, 0, -1.0), spot + Vector3(0, 0, 0.4), spot]
	var pos: Vector3 = path[0]
	var yaw := 0.0
	var walked := 0.0
	var from := {}
	var chair := Poses.armchair()
	var arrive := 99.0
	while t < 11.0:
		if t < arrive:
			walked += 1.3 * dt
			var r := _along(path, walked)
			pos = r[0]
			yaw = lerp_angle(yaw, r[1], 0.35)
			_gait(dt, 1.3)
			body.apply(_gp())
			if r[2]:
				arrive = t
		elif t < arrive + 0.6:
			yaw = lerp_angle(yaw, 0.0, 0.3)
			_gait(dt, 0.7)
			from = _gp()
			body.apply(from)
		elif t < arrive + 3.6:
			yaw = 0.0
			var u := (t - arrive - 0.6) / 3.0
			body.apply(CreatureBody.blend_bones(from, chair, u, FOLD))
			if t + dt >= arrive + 3.6:
				_skin("armchair")
				_drain(1.0)
		elif t < arrive + 4.4:
			body.apply(chair)
			_drain(1.0 - smoothstep(arrive + 3.6, arrive + 4.4, t))
		else:
			_drain(0.0)
		_place(pos, yaw)
		_breathe(t)
		for m in body.all_mats():
			m.set_shader_parameter("mimic_origin", rig.global_position)
		_cam(Vector3(-0.3, CAM_EYE, 1.6), Vector3(-0.35, 0.55, -2.3))
		await _snap()
		t += dt


## Every pose in flesh, front and three-quarter, for checking the body.
func _poses() -> void:
	_skin("flesh")
	_drain(1.0)
	var list := {"walk": Poses.walk(0.8), "stalk": Poses.listen(0.5, 0.2), "rear": Poses.rear(),
		"lamp": Poses.lamp(), "plant": Poses.plant(), "coat_rack": Poses.coat_rack(),
		"armchair": Poses.armchair(), "laundry": Poses.laundry(), "wall": Poses.wall_flat()}
	for k in list.keys():
		body.apply(list[k])
		var at := Vector3(0, 0, -1.6) if k != "wall" else Vector3(0, 0, -3.0)
		_place(at, 0.0)
		for v in [["front", Vector3(0, 1.3, 1.3)], ["side", Vector3(2.2, 1.3, at.z + 1.4)]]:
			_cam(v[1], at + Vector3(0, 0.95, 0))
			clip = "pose_%s_%s" % [k, v[0]]
			frame = 0
			await _snap()


## Each disguise beside the real thing: front, side, and the same pose in
## bare flesh so you can see what the body is doing.
func _match() -> void:
	for k in ["lamp", "plant", "coat_rack", "armchair", "scarecrow", "laundry", "hay_bale", "feed_sack", "tarp"]:
		for p in props:
			p.queue_free()
		props.clear()
		# the low heaps are wider: further apart, seen from lower down
		var low: bool = k in ["laundry", "hay_bale", "feed_sack", "tarp"]
		var dx := 0.85 if low else 0.6
		var eye := 1.1 if low else 1.45
		var aim := 0.3 if low else 0.9
		_prop(k, Vector3(-dx, 0, -2.2))
		body.apply(Poses.get_pose(k))
		_place(Vector3(dx, 0, -2.2), 0.0)
		body.set_disguise(k)  # it throws the real thing's shadow, as in the game
		for sk in ["skin", "flesh"]:
			_skin(k if sk == "skin" else "flesh")
			_drain(0.0 if sk == "skin" else 1.0)
			for v in [["front", Vector3(0, eye, 0.6)], ["side", Vector3(2.0, eye, -0.4)]]:
				_cam(v[1], Vector3(0, aim, -2.2))
				clip = "match_%s_%s_%s" % [k, sk, v[0]]
				frame = 0
				await _snap()
				await _snap()


## Hiding in the wardrobe while it hunts the bedroom: it comes to the
## wardrobe, runs a hand over the slats, and goes. --view=in films it
## through the slats from where you hide; --view=out from across the room.
func _wardrobe() -> void:
	rig.queue_free()
	seed(3)
	var inside := "--view=out" not in OS.get_cmdline_user_args()
	var h: Dictionary = g.hides[0]
	g._hide(h)
	var m := Mimic.new()
	g.add_child(m)
	m.setup(g)
	g.mimics.append(m)
	m._set_kind("lamp")
	m.creature.set_skin({})
	m.mats = m.creature.mats
	m.set_exposed(1.0)
	m.global_position = Vector3(5.4, 0, -3.2)
	m.rotation.y = -PI * 0.75
	m.motion.snap(Poses.stand())
	m._from_pose = m.creature.pose
	m._blend = 1.0
	m._start_hunt()
	m.listen_t = 0.6
	m._go(h.check, "look_in", "bed")  # it means to look somewhere else: you aren't found
	var t := 0.0
	while t < 14.0:
		t += 1.0 / 30.0
		var at := m.global_position
		if inside:
			cam.global_position = h.eye
			cam.look_at(Vector3(at.x, 1.2, lerpf(-6.3, at.z, 0.5)))
		else:
			cam.global_position = Vector3(4.2, 1.6, -4.4)
			cam.look_at(Vector3(2.0, 1.0, -6.2))
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%04d.png" % [out, clip, frame])
		print("frame %d  pos %s  state %d  listen %.1f  feel %.1f  grips %s  events %s" % [frame, at, m.state, m.listen_t, m.motion._feel_t, m.motion._grip.map(func(x): return x != null), m.motion.events])
		frame += 1


## The game's own creature folding into a disguise and out again, in the
## living room's corner: it walks to the spot, folds into the lamp, sits
## as one, then unfolds and prowls off; then the same as the armchair.
func _disguise() -> void:
	rig.queue_free()
	seed(5)
	g.player.reset(Vector3(0.2, 0, 6.4), 0.0)
	var spot := 0  # (-7.4, -2.8): a lamp or an armchair
	var sp: Dictionary = g.spots[spot]
	for k in ["lamp", "armchair"]:
		var m := Mimic.new()
		g.add_child(m)
		m.setup(g)
		g.mimics.append(m)
		m._set_kind(k)
		m.creature.set_skin({})
		m.mats = m.creature.mats
		m.set_exposed(1.0)
		m.global_position = Vector3(-4.6, 0, -1.6)
		m.rotation.y = -PI * 0.6
		m.motion.snap(Poses.stand())
		m._from_pose = m.creature.pose
		m._blend = 1.0
		m.errand = "hide"
		m.target_spot = spot
		m.state = Mimic.State.CRAWLING
		m.speed = Mimic.CRAWL_SPEED * 0.7
		m.path = PackedVector3Array([sp.pos])
		m.path_i = 0
		var hid_t := -1.0
		var t := 0.0
		while t < 15.0:
			t += 1.0 / 30.0
			if m.state == Mimic.State.REFOLDING and m.refold_kind != k:
				m.refold_kind = k
				m.creature.set_skin(Poses.skin(k))
				m.mats = m.creature.mats
				m._gather = Poses.gather_for(k)
			if m.state == Mimic.State.HIDING and hid_t < 0.0:
				hid_t = t
			if hid_t > 0.0 and t > hid_t + 2.5 and m.state == Mimic.State.HIDING:
				m._start_hunt()
				m._go(Vector3(-3.0, 0, -5.5), "search")
			cam.global_position = Vector3(-4.4, 1.55, -4.6)
			cam.look_at(Vector3(-6.6, 0.85, -2.6))
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%04d.png" % [out, clip, frame])
			print("frame %d  %s  state %d  pos %s" % [frame, k, m.state, m.global_position])
			frame += 1
			if hid_t > 0.0 and t > hid_t + 7.0:
				break
		g.mimics.erase(m)
		m.queue_free()
		g.spot_owner.clear()
		await get_tree().process_frame


## The real thing: the game's own creature (Mimic, on CreatureMotion) in
## the house. It prowls out of the living room, folds up through the
## doorway, comes down the hall feeling along the walls, stops to listen,
## sees you and comes for you. Run with --fixed-fps 30: one frame per step.
func _house() -> void:
	rig.queue_free()
	g.player.reset(Vector3(0.2, 0, 6.4), 0.0)
	var m := Mimic.new()
	g.add_child(m)
	m.setup(g)
	g.mimics.append(m)
	m._set_kind("lamp")
	m.creature.set_skin({})
	m.mats = m.creature.mats
	m.set_exposed(1.0)
	m.global_position = Vector3(-4.3, 0, -4.2)
	m.rotation.y = PI * 0.5
	m.motion.snap(Poses.stand())
	m._from_pose = m.creature.pose
	m._blend = 1.0
	m.errand = "hide"
	m.target_spot = -1
	m.state = Mimic.State.CRAWLING
	m.speed = Mimic.HUNT_SPEED
	m.path = PackedVector3Array([Vector3(-1.7, 0, -4.0), Vector3(0, 0, -3.6), Vector3(0, 0, 0.2)])
	m.path_i = 0
	var a_eye := Vector3(0.75, 1.45, -1.9)
	var a_look := Vector3(-1.2, 1.0, -4.1)
	var b_eye: Vector3 = g.player.camera.global_position
	var hunted := false
	var t := 0.0
	while t < 16.0:
		t += 1.0 / 30.0
		var at := m.global_position
		var near_b: bool = hunted or at.z > -1.0
		cam.global_position = b_eye if near_b else a_eye
		cam.look_at(Vector3(at.x * 0.5, 1.15, at.z) if near_b else a_look)
		if not hunted and m.state == Mimic.State.CRAWLING and at.z > -0.2:
			hunted = true
			m._start_hunt()
			m.listen_t = 1.8
		if at.distance_to(Vector3(b_eye.x, 0, b_eye.z)) < 1.7:
			break
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%04d.png" % [out, clip, frame])
		print("frame %d  z %.2f  state %d  squeeze %.2f  grips %s  steps %d  events %s" % [frame, at.z, m.state, m.motion.squeeze, m.motion._grip.map(func(x): return x != null), m.motion.landed, m.motion.events])
		frame += 1
