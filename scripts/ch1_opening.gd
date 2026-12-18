class_name Ch1Opening
extends Node
## Chapter 1's opening (Ethan, 2026-12-16): you drive the last of the lane at
## night, headlights only. A pair of eyes catches the lights in the roadside
## dark, a wet shine at head height; as you close on them it is only a
## scarecrow (the creature's first lure, never explained). Then something
## huge is in the road, too late. The car hits it. Black. You come to with one
## headlamp guttering, the road empty, and big prints in the gravel where it
## stood. You climb out and walk the rest of the lane to the house; the car
## is dead for good (flags.crashed). No cut away from your eyes except the
## blackout. E, Space, Escape or a click skips it.
## Played on a new game only. Dev: `-- --intro` forces it, `--introfilm
## --out=DIR` saves its frames.

signal finished

const CRUISE := 5.5      # m/s down the lane
const OBJ_BACK := 7.0    # the thing in the road stands this far before the path's end
const SEE_AHEAD := 13.0  # it is only lit this far out: no time to stop
const REACT := 0.6       # seconds before you brake
const RAM := 10.0        # m/s once it is seen: the car slams into it, no slowing
const WB := 2.8          # wheelbase: the rear axle follows the road, the front steers

var c: Node
var car: Dictionary
var cam: Camera3D
var curve := Curve3D.new()
var _t := -1.0
var _s := 0.0            # distance along the path
var _v := 0.0
var _stop_t := -1.0      # seconds since the car stopped
var _ph := "drive"       # drive, crash, black, wake, out
var _pt := 0.0           # seconds in this phase
var _obj: Node3D
var _obj_s := 0.0
var _hit_s := 0.0
var _seen_obj := false
var _eyes: Array = []
var _eyes_at := Vector3.ZERO
var _dir0 := Vector3.ZERO
var _flick: Light3D
var _ring: AudioStreamPlayer
var _steam: CPUParticles3D
var _look := Vector3.ZERO
var _done := false
var _creaked := false
## The car heard from inside it: a low hum under the night ambience, not on
## top of it (the recording is -16 dB RMS and the farm bed -35).
const ENGINE_DB := -22.0
var _engine: AudioStreamPlayer3D


func setup(chapter: Node) -> void:
	c = chapter
	if not c.info.has("car"):
		_finish(true)
		return
	car = c.info.car
	var pts: Array = []
	var lane: Array = Farm.LANE
	for i in range(lane.size() - 1, 1, -1):
		pts.append(lane[i])
	for i in pts.size():
		var p: Vector3 = pts[i]
		var a: Vector3 = pts[maxi(i - 1, 0)]
		var b: Vector3 = pts[mini(i + 1, pts.size() - 1)]
		var tan := (b - a) * 0.22
		curve.add_point(p, -tan, tan)
	_obj_s = curve.get_baked_length() - OBJ_BACK
	_hit_s = _obj_s - 0.5 - 3.7
	_make_eyes()
	for s in car.shell:
		s.visible = false
	for l in car.lamps:
		l.visible = true
	cam = Camera3D.new()
	cam.fov = 64.0
	c.add_child(cam)
	cam.current = true
	_engine = AudioStreamPlayer3D.new()
	_engine.stream = Sfx.recorded_loop("run", Sfx._wav(_rumble(), true), "truck")
	_engine.unit_size = 6.0
	_engine.volume_db = ENGINE_DB
	car.node.add_child(_engine)
	_engine.position = Vector3(0, 0.6, 1.6)
	_engine.play()
	# a storm somewhere over the hills: one slow roll of thunder on the way in
	var th := AudioStreamPlayer.new()
	th.stream = Sfx.recorded("thunder", null, "ambience")
	th.volume_db = -16.0
	add_child(th)
	get_tree().create_timer(6.0).timeout.connect(func(): if is_instance_valid(th): th.play())
	c.player.enabled = false
	c.player.visible = false
	_s = 0.0
	_v = CRUISE
	_place(0.0)
	_dir0 = _fwd()
	_look = car.eye.global_position + _fwd() * 10.0
	_aim(1.0, 0.0)
	c.ui.title_card("Penner farm", "Harlow County, December. Night.\nCasey's last postcard came from here.", 3.0)
	c.ui.fade.color.a = 0.0   # the title card is black and covers the cut
	_t = 0.0


func _process(delta: float) -> void:
	if _t < 0.0 or _done:
		return
	_t += delta
	_pt += delta
	match _ph:
		"drive":
			_drive(delta)
		"crash":
			_crash(delta)
		"black":
			_black(delta)
		"wake":
			_wake(delta)
		"out":
			_stop_t += delta
			_step_out()


func _drive(delta: float) -> void:
	var gap := _hit_s - _s
	if not _seen_obj and gap < SEE_AHEAD:
		_seen_obj = true
		_make_object()
		_pt = 0.0
		c._play(c.snd.board, -6.0, _obj.global_position)
	var want := CRUISE
	if _seen_obj and _pt > REACT:
		want = RAM   # Ethan 2026-12-18: no braking, you floor it into the thing
	_v = move_toward(_v, want, delta * (3.2 if want < _v else 3.0))
	var yaw0: float = car.node.rotation.y
	_s = minf(_s + _v * delta, _hit_s)
	_place(_s)
	var turn := angle_difference(yaw0, car.node.rotation.y) / maxf(delta, 0.001)
	car.wheel.rotation.z = lerp_angle(car.wheel.rotation.z, clampf(turn * 1.6, -2.4, 2.4), minf(delta * 4.0, 1.0))
	for w in car.wheels:
		w.rotation.x += _v * delta / 0.33
	_engine.pitch_scale = 0.7 + 0.08 * _v
	_aim(delta, _v)
	_tick_eyes()
	if _s >= _hit_s - 0.001:
		_ph = "crash"
		_pt = 0.0
		_v = 0.0
		_engine.stop()
		c._play(c.snd.board, 6.0, _obj.global_position)
		c._play(c.snd.knock, 4.0, _obj.global_position)
		c.player.made_sound.emit(_obj.global_position, 40.0, "bang")


## The hit: the camera is thrown forward and the world shakes, then black.
func _crash(delta: float) -> void:
	var k := clampf(1.0 - _pt / 0.8, 0.0, 1.0) * 1.8
	var eye: Vector3 = car.eye.global_position
	cam.global_position = eye + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.07 * k \
		+ _fwd() * 0.22 * sin(minf(_pt * 6.0, PI))
	cam.look_at(_look + Vector3(0, -0.7 * smoothstep(0.0, 0.5, _pt), 0))
	if _pt > 0.35 and c.ui.fade.color.a < 0.5:
		create_tween().tween_property(c.ui.fade, "color:a", 1.0, 0.3)
	if _pt > 0.8:
		_ph = "black"
		_pt = 0.0
		_wreck()
		_ring_start()


func _black(delta: float) -> void:
	if _pt > 3.2:
		_ph = "wake"
		_pt = 0.0
		_look = car.eye.global_position + _fwd() * 2.0 + Vector3(0, -0.9, 0)
		cam.global_position = car.eye.global_position + Vector3(0, -0.12, 0)
		create_tween().tween_property(c.ui.fade, "color:a", 0.0, 1.8)
		if _ring:
			create_tween().tween_property(_ring, "volume_db", -60.0, 5.0)
		c.ui.say("", 3.0)


## Coming to: head up off the wheel, one headlamp guttering over an empty
## road with prints in it.
func _wake(delta: float) -> void:
	var eye: Vector3 = car.eye.global_position
	var u := smoothstep(0.8, 4.0, _pt)
	var road: Vector3 = _obj.global_position if _obj else eye + _fwd() * 6.0
	var target := (eye + _fwd() * 2.0 + Vector3(0, -0.9, 0)).lerp(road + Vector3(0, 0.2, 0) + _fwd() * -0.5, u)
	_look = _look.lerp(target, minf(delta * 3.0, 1.0))
	cam.global_position = eye + Vector3(sin(_pt * 1.3) * 0.015, -0.12 * (1.0 - u) + sin(_pt * 0.9) * 0.01, 0)
	cam.look_at(_look)
	if _flick:
		_flick.light_energy = 1.6 * (0.2 + 0.8 * (1.0 if sin(_pt * 23.0) + sin(_pt * 7.0) > -0.6 else 0.0))
	if _pt > 5.5:
		_ph = "out"
		_stop_t = 0.0
		_look = eye + _fwd() * 10.0


func _fwd() -> Vector3:
	return car.node.global_transform.basis.z.normalized()


## Where the driver looks: down the road a little ahead of the car, into
## the bends, with the small sway of the suspension.
func _aim(delta: float, v: float) -> void:
	var len := curve.get_baked_length()
	var road := _at(_s + WB + 7.0) + Vector3(0, 1.15, 0)
	var straight: Vector3 = car.eye.global_position + _fwd() * 10.0 - Vector3(0, 0.12, 0)
	var into_bend := 0.35 if _s + WB + 7.0 < len else 0.0
	var ahead := straight.lerp(road, into_bend)
	_look = _look.lerp(ahead, minf(delta * 3.0, 1.0))
	var eye: Vector3 = car.eye.global_position + Vector3(0, sin(_t * 8.5) * 0.006 * minf(v, 3.0) / 3.0 + sin(_t * 1.9) * 0.004, 0)
	cam.global_position = eye
	cam.look_at(_look)


## `s` is how far the rear axle is along the road. The front axle is on the
## road a wheelbase further on, so the body cuts corners and swings round
## them the way a real car does instead of pivoting on the line.
func _place(s: float) -> void:
	var rear := _at(s)
	var front := _at(s + WB)
	var d := front - rear
	car.node.global_position = rear + d * 0.5
	car.node.rotation.y = atan2(d.x, d.z)


## A point on the road, carried straight on past its end.
func _at(s: float) -> Vector3:
	var len := curve.get_baked_length()
	if s <= len:
		return curve.sample_baked(s)
	var e := curve.sample_baked(len)
	var t := (e - curve.sample_baked(len - 0.5)).normalized()
	return e + t * (s - len)


## The roadside lure: a scarecrow stands at the verge. For a moment in the
## headlights its eyes shine back (floating discs, no body), and then, close
## up, it is only an old scarecrow.
func _make_eyes() -> void:
	_eyes_at = Farm.SCARE_AT + Vector3(0.18, 1.72, 0)
	for sx in [-0.17, 0.17]:
		var m := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.06
		sp.height = 0.12
		m.mesh = sp
		var mt := StandardMaterial3D.new()
		mt.albedo_color = Color(0.05, 0.05, 0.04)
		mt.emission_enabled = true
		mt.emission = Color(0.85, 0.95, 0.7)
		mt.emission_energy_multiplier = 9.0
		m.material_override = mt
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.add_child(m)
		m.global_position = _eyes_at + Vector3(0, 0, sx)
		m.visible = false
		_eyes.append(m)


func _tick_eyes() -> void:
	if _eyes.is_empty():
		return
	var to := _eyes_at - cam.global_position
	var d := to.length()
	var fwd := -cam.global_transform.basis.z
	var on := d < 24.0 and d > 7.5 and fwd.dot(to / d) > 0.93
	for e in _eyes:
		e.visible = on
	if d <= 7.5:
		for e in _eyes:
			e.queue_free()
		_eyes.clear()


## A big tree down across the lane, lit only by your lamps: trunk, torn root
## plate, a few leafless limbs. (Ethan 2026-12-17: the shape that was here
## before looked goofy.) It is gone when you wake.
func _make_object() -> void:
	_obj = Node3D.new()
	c.world.add_child(_obj)
	var at := curve.sample_baked(_obj_s)
	_obj.global_position = at
	var back := (curve.sample_baked(_obj_s - 1.0) - at).normalized()
	_obj.rotation.y = atan2(back.x, back.z)
	var bark := Props.mat("wood_dark")
	var soil := Props.mat("soil")
	# the trunk lies across the lane (local x), about 0.45 m through, 8 m long
	var trunk := Props.cyl(_obj, 0.4, 0.5, 8.0, Vector3(0, 0.55, 0), bark, 10)
	trunk.rotation.z = PI * 0.5
	# the torn root plate on the near end, standing up, with the earth in it
	var plate := Props.cyl(_obj, 1.5, 1.3, 0.5, Vector3(-4.1, 1.5, 0), soil, 12)
	plate.rotation.z = PI * 0.5
	for i in 9:
		var ang := float(i) / 9.0 * TAU
		var r := Props.cyl(_obj, 0.03, 0.12, 1.4, Vector3(-4.3, 1.5 + sin(ang) * 1.0, cos(ang) * 1.0), bark, 6)
		r.rotation = Vector3(cos(ang) * 0.9, 0, PI * 0.5 + sin(ang) * 0.7)
	# limbs off the trunk, bare and snapped
	for i in 6:
		var x := -2.4 + i * 1.2
		var limb := Props.cyl(_obj, 0.03, 0.12, 1.6 + fmod(i * 0.7, 1.0), Vector3(x, 1.2, (0.5 if i % 2 == 0 else -0.5)), bark, 6)
		limb.rotation = Vector3(0.7 if i % 2 == 0 else -0.7, 0, fmod(i * 0.5, 0.6) - 0.3)
	Props.collider(_obj, Vector3(8.0, 1.1, 1.0), Vector3(0, 0.55, 0))


## The same minute, seen from after: the thing gone, the car stopped a little
## crooked and a little further on, and big prints where it stood. Also run
## when the opening is skipped.
func _wreck() -> void:
	var at := Vector3.ZERO
	if _obj:
		at = _obj.global_position
		_obj.queue_free()
		_obj = null
	else:
		at = curve.sample_baked(_obj_s)
	for e in _eyes:
		e.queue_free()
	_eyes.clear()
	var tail := (curve.sample_baked(_obj_s - 1.0) - at).normalized()
	place_wreck(c, at, -tail)
	car.lamps[1].visible = false
	car.lamps[0].visible = true
	_flick = car.lamps[0]
	_steam_start()


## The wreck as it stays for the rest of the chapter: `at` is where the thing
## stood, `f` the way you were driving. Also used when a save is loaded.
static func place_wreck(c: Node, at: Vector3, f: Vector3) -> void:
	var car: Dictionary = c.info.car
	car.node.global_position = at - f * 4.1 + Vector3(0, 0.05, 0)
	car.node.rotation.y = atan2(f.x, f.z) + 0.16
	var side: Vector3 = car.node.global_transform.basis.x.normalized()
	var soil := Props.mat("black")
	for i in 3:
		var stag := 0.5 * (1.0 if i % 2 == 0 else -1.0)
		var p := at + side * (0.3 + i * 0.8) + Vector3(-side.z, 0, side.x) * stag + Vector3(0, 0.03, 0)
		var n := Node3D.new()
		c.world.add_child(n)
		n.global_position = p
		n.rotation.y = atan2(side.x, side.z)
		# a big barefoot print, not a monster's: a little longer than a man's
		Props.box(n, Vector3(0.14, 0.012, 0.3), Vector3.ZERO, soil)
		for tx in [-0.05, 0.0, 0.05]:
			Props.box(n, Vector3(0.035, 0.012, 0.1), Vector3(tx, 0, 0.2), soil)
	c.info.start_pos = car.node.global_position + side * 1.5
	c.info.start_pos.y = 0.05
	c.info.start_yaw = atan2(-f.x, -f.z)
	c.flags.crashed = true
	c.flags.crash_at = [at.x, at.z, f.x, f.z]
	for it in c.info.inter:
		if it.id == "car":
			it.pos = car.node.global_position + Vector3(0, 1.0, 0) + side * 1.2
		elif it.id == "car_hood":
			it.pos = car.node.global_position + car.node.global_transform.basis.z.normalized() * 2.1 + Vector3(0, 0.9, 0)
	c.info["prints_at"] = at


## Save loaded after the crash: put the wreck back where it was.
static func restore(c: Node) -> void:
	var a: Array = c.flags.get("crash_at", [])
	if a.size() == 4 and c.info.has("car"):
		place_wreck(c, Vector3(a[0], 0, a[1]), Vector3(a[2], 0, a[3]))


func _steam_start() -> void:
	_steam = CPUParticles3D.new()
	_steam.amount = 14
	_steam.lifetime = 2.6
	_steam.direction = Vector3(0, 1, 0)
	_steam.spread = 25.0
	_steam.initial_velocity_min = 0.3
	_steam.initial_velocity_max = 0.7
	var qm := QuadMesh.new()
	qm.size = Vector2(0.5, 0.5)
	var mt := StandardMaterial3D.new()
	mt.albedo_color = Color(0.7, 0.72, 0.74, 0.18)
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.material = mt
	_steam.mesh = qm
	car.node.add_child(_steam)
	_steam.position = Vector3(0, 1.0, 2.0)


## A high thin ringing in the blackness, then nothing.
func _ring_start() -> void:
	var n := Sfx.RATE * 4
	var arr := PackedFloat32Array()
	arr.resize(n)
	for i in n:
		var t := float(i) / Sfx.RATE
		arr[i] = (sin(TAU * 3100.0 * t) * 0.5 + sin(TAU * 3140.0 * t) * 0.5) * 0.25 * exp(-t * 0.7)
	_ring = AudioStreamPlayer.new()
	_ring.stream = Sfx._wav(arr, false)
	_ring.volume_db = -14.0
	add_child(_ring)
	_ring.play()


## Parked: lights off, a look round at the house, the door, out.
func _step_out() -> void:
	var t := _stop_t
	if t > 0.6 and car.lamps[0].visible:
		for l in car.lamps:
			l.visible = false
	var side: Vector3 = car.node.global_transform.basis.x.normalized()   # the driver's side
	var eye: Vector3 = car.eye.global_position
	var house := eye + side * 6.0 + Vector3(0, 0.7, 0)
	if t < 2.3:
		# turn to look out of the side window, at the house; the door opens
		var u := smoothstep(0.6, 1.6, t)
		cam.global_position = eye
		cam.look_at(_look.lerp(house, u))
		var d := smoothstep(1.6, 2.2, t)
		car.door.rotation.y = -1.15 * d
		if d > 0.0 and not _creaked:
			_creaked = true
			c._play(c.snd.creak, -6.0, car.door.global_position)
	elif t < 3.9:
		# swing your legs out and stand up beside the car
		var u := smoothstep(2.3, 3.8, t)
		var stand: Vector3 = c.info.start_pos + Vector3(0, 1.55, 0)
		cam.global_position = eye.lerp(stand, u) + Vector3(0, -sin(u * PI) * 0.18, 0)
		var ahead: Vector3 = stand + Vector3(sin(c.info.start_yaw) * -6.0, -0.4, cos(c.info.start_yaw) * -6.0)
		cam.look_at(house.lerp(ahead, u))
	else:
		_finish(false)


func _unhandled_input(event: InputEvent) -> void:
	if _done or _t < 0.0:
		return
	var skip := false
	if event is InputEventKey and event.pressed and not event.echo:
		skip = event.keycode in [KEY_E, KEY_SPACE, KEY_ESCAPE, KEY_ENTER]
	elif event is InputEventMouseButton and event.pressed:
		skip = true
	if skip:
		get_viewport().set_input_as_handled()
		_engine.stop()
		if _ph != "out" and c.info.get("prints_at", null) == null:
			if _obj == null:
				_make_object()
			_wreck()
		_finish(true)


func _finish(cut: bool) -> void:
	if _done:
		return
	_done = true
	var hand := func():
		if car.has("shell"):
			for s in car.shell:
				s.visible = true
			for l in car.lamps:
				l.visible = false
		if cam:
			cam.queue_free()
		c.player.visible = true
		c.player.camera.current = true
		c.player.reset(c.info.start_pos, c.info.start_yaw)
		c.player.enabled = true
		# you've sat in the black: your eyes are already set for the dark
		c.dark_adapt = 1.0
		# you push the door shut behind you
		if car.has("door") and absf(car.door.rotation.y) > 0.1:
			var tw2 := create_tween()
			tw2.tween_interval(0.5)
			tw2.tween_property(car.door, "rotation:y", 0.0, 0.35).set_ease(Tween.EASE_IN)
			tw2.tween_callback(func(): c._play(c.snd.knock, -8.0, car.door.global_position))
	var tw := create_tween()
	if cut:
		tw.tween_property(c.ui.fade, "color:a", 1.0, 0.35)
		tw.tween_callback(hand)
		tw.tween_property(c.ui.fade, "color:a", 0.0, 0.6)
	else:
		tw.tween_callback(hand)
	tw.tween_interval(1.0)
	tw.tween_callback(func():
		# an automatic first save: dying before any checkpoint reloads here
		# rather than dropping you at the title
		c.save_game()
		c.ui.say("The engine won't turn over. Casey's last postcard is in your pocket (Tab).", 5.0)
		finished.emit())


## A tired old engine: a low uneven chug.
func _rumble() -> PackedFloat32Array:
	var rate: int = Sfx.RATE
	var n := rate * 2
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / rate
		ph += TAU * 46.0 / rate
		var fire := pow(0.5 + 0.5 * sin(TAU * 23.0 * t), 3.0)
		s[i] = (sin(ph) * 0.45 + sin(ph * 0.5) * 0.35 + (randf() - 0.5) * 0.3) * (0.35 + 0.65 * fire) * 0.55
	return s
