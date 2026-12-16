extends Node
## Chapter 1's opening (Ethan, 2026-12-08): the title over black, then you
## drive the last stretch of the lane at dusk from the driver's seat, between
## tall hedges, under the telephone line, round the bends to the farm gate.
## You slow through the gate, swing in onto the gravel and stop beside the
## drive. The engine dies, the lights go off, you look round at the house,
## open the door and climb out, and the game is yours, standing by the car.
## No cut away from your eyes. E, Space, Escape or a click skips it.
## The car is Car (scripts/car.gd): the modelled sedan.
## Played on a new game only. Dev: `-- --intro` forces it, `--introfilm
## --out=DIR` saves its frames.

signal finished

const CRUISE := 6.0      # m/s down the lane
const GATE_SPEED := 2.4  # through the gate and onto the gravel
const BRAKE := 1.6       # m/s^2
const WB := 2.8          # wheelbase: the rear axle follows the road, the front steers

var c: Node
var car: Dictionary
var cam: Camera3D
var curve := Curve3D.new()
var _t := -1.0
var _s := 0.0            # distance along the path
var _v := 0.0
var _stop_t := -1.0      # seconds since the car stopped
var _gate_s := 0.0       # where the gate is along the path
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
	for i in range(lane.size() - 2, 0, -1):
		pts.append(lane[i])
	var gz: float = Farm.GATE_Z
	pts.append_array([Vector3(0, 0, gz + 0.5), Vector3(0.6, 0, gz - 2.0), Vector3(2.0, 0, gz - 3.6),
		Vector3(4.0, 0, gz - 4.4), Farm.CAR_AT])
	for i in pts.size():
		var p: Vector3 = pts[i]
		var a: Vector3 = pts[maxi(i - 1, 0)]
		var b: Vector3 = pts[mini(i + 1, pts.size() - 1)]
		var tan := (b - a) * 0.22
		curve.add_point(p, -tan, tan)
	_gate_s = curve.get_closest_offset(Vector3(0, 0, gz)) - WB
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
	_look = car.eye.global_position + _fwd() * 10.0
	_aim(1.0, 0.0)
	c.ui.title_card("Penner farm", "Harlow County, December. Night.\nCasey's last postcard came from here.", 3.0)
	c.ui.fade.color.a = 0.0   # the title card is black and covers the cut
	_t = 0.0


func _process(delta: float) -> void:
	if _t < 0.0 or _done:
		return
	_t += delta
	var len := curve.get_baked_length() - WB * 0.5
	if _stop_t < 0.0:
		# cruise, ease off for the gate, crawl in, brake to a stop
		var want := CRUISE
		var to_gate := _gate_s - _s
		if to_gate < 22.0:
			want = lerpf(GATE_SPEED, CRUISE, clampf(to_gate / 22.0, 0.0, 1.0))
		var left := len - _s
		want = minf(want, sqrt(2.0 * BRAKE * maxf(left - 0.1, 0.0)) + 0.05)
		_v = move_toward(_v, want, delta * (2.5 if want < _v else 1.2))
		var yaw0: float = car.node.rotation.y
		_s = minf(_s + _v * delta, len)
		_place(_s)
		var turn := angle_difference(yaw0, car.node.rotation.y) / maxf(delta, 0.001)
		car.wheel.rotation.z = lerp_angle(car.wheel.rotation.z, clampf(turn * 1.6, -2.4, 2.4), minf(delta * 4.0, 1.0))
		for w in car.wheels:
			w.rotation.x += _v * delta / 0.33
		_engine.pitch_scale = 0.7 + 0.08 * _v
		_aim(delta, _v)
		if left < 0.05 or (_v < 0.02 and left < 0.6):
			_stop_t = 0.0
			_engine.stop()
			c._play(c.snd.click, -8.0)
		return
	_stop_t += delta
	_step_out()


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
		_place(curve.get_baked_length() - WB * 0.5)
		_engine.stop()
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
		c.ui.say("The fuel needle is on E. Casey's last postcard is in your pocket (Tab).", 5.0)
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
