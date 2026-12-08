extends Node
## Chapter 1's opening (Ethan, 2026-12-08): the title over black, then you
## drive up the lane at dusk, in through the open gate, and pull up in the
## yard, in first person from the driver's seat. The engine dies, and you
## are standing beside the car. About 12 seconds, through the same film as
## everything else. E, Space, Escape or a click skips it.
## Played on a new game only. Dev: `-- --intro` forces it, `--introfilm
## --out=DIR` saves its frames.

signal finished

const DRIVE_SECS := 9.0
## The car's path: up the lane, through the gate, round onto the gravel.
## It ends nosed in beside the drive, facing the house.
const PATH := [Vector3(0.0, 0, 25.0), Vector3(0.0, 0, 19.5), Vector3(0.3, 0, 15.0),
	Vector3(2.4, 0, 12.9), Vector3(5.3, 0, 11.9), Vector3(6.0, 0, 9.8)]

var c: Node
var car: Node3D
var cam: Camera3D
var curve := Curve3D.new()
var _t := -1.0
var _done := false
var _engine: AudioStreamPlayer3D
var _extra: Array = []        # dashboard, lamps: taken away after
var _hidden: Array = []       # the car's black windscreen panel (you're looking through it)
var _car_xf: Transform3D


func setup(chapter: Node) -> void:
	c = chapter
	for n in c.world.get_children():
		if n is Node3D and (n as Node3D).position.distance_to(Vector3(6.0, 0, 9.8)) < 0.05:
			car = n
	if car == null:
		_finish()
		return
	_car_xf = car.transform
	for i in PATH.size():
		var p: Vector3 = PATH[i]
		var a: Vector3 = PATH[maxi(i - 1, 0)]
		var b: Vector3 = PATH[mini(i + 1, PATH.size() - 1)]
		var tan := (b - a) * 0.25
		curve.add_point(p, -tan, tan)
	# inside: the dashboard and wheel, the headlights
	var dark: Material = Props.mat("black")
	# just the top of the dashboard along the bottom of the view
	_extra.append(Props.box(car, Vector3(1.6, 0.05, 0.45), Vector3(0, 0.98, 0.78), dark))
	for x in [-0.6, 0.6]:
		var l := SpotLight3D.new()
		l.light_color = Color(1.0, 0.92, 0.75)
		l.light_energy = 2.4
		l.spot_range = 20.0
		l.spot_angle = 28.0
		l.spot_attenuation = 0.8
		car.add_child(l)
		l.position = Vector3(x, 0.72, 2.25)
		l.rotation = Vector3(-0.06, PI, 0)
		_extra.append(l)
	for k in car.get_children():
		if k is MeshInstance3D and (k as MeshInstance3D).position.distance_to(Vector3(0, 1.32, 0.91)) < 0.05:
			k.visible = false
			_hidden.append(k)
	cam = Camera3D.new()
	cam.fov = 62.0
	car.add_child(cam)
	cam.position = Vector3(-0.38, 1.3, 0.15)
	cam.rotation = Vector3(-0.05, PI, 0)
	cam.current = true
	_engine = AudioStreamPlayer3D.new()
	_engine.stream = Sfx._wav(_rumble(), true)
	_engine.unit_size = 6.0
	_engine.volume_db = -6.0
	car.add_child(_engine)
	_engine.position = Vector3(0, 0.6, 1.6)
	_engine.play()
	c.player.enabled = false
	c.player.visible = false
	_place(0.0)
	c.ui.title_card("Penner farm", "Harlow County, December. Dusk.\nCasey's last postcard came from here.", 3.0)
	_t = 0.0


func _process(delta: float) -> void:
	if _t < 0.0 or _done:
		return
	_t += delta
	var drive := clampf((_t - 1.2) / DRIVE_SECS, 0.0, 1.0)
	# rolling in, easing off to a stop
	var u := 1.0 - pow(1.0 - drive, 2.2)
	_place(u)
	_engine.pitch_scale = 0.75 + 0.4 * (1.0 - drive)
	# the car rocks a little on the gravel
	cam.position.y = 1.3 + sin(_t * 9.0) * 0.006 * (1.0 - drive) + sin(_t * 2.3) * 0.004
	if drive >= 1.0 and _t > 1.2 + DRIVE_SECS + 0.6:
		_engine.stop()
		c._play(c.snd.click, -8.0)
		_finish()


func _place(u: float) -> void:
	var len := curve.get_baked_length()
	var off := len * u
	var p := curve.sample_baked(off)
	var q := curve.sample_baked(minf(off + 0.6, len))
	if q.distance_to(p) < 0.05:
		q = p + (p - curve.sample_baked(maxf(off - 0.6, 0.0)))
	car.position = p
	car.rotation.y = atan2(q.x - p.x, q.z - p.z)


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
		_place(1.0)
		_engine.stop()
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	var tw := create_tween()
	tw.tween_property(c.ui.fade, "color:a", 1.0, 0.45)
	tw.tween_callback(func():
		for e in _extra:
			e.queue_free()
		for h in _hidden:
			h.visible = true
		if cam:
			cam.queue_free()
		c.player.visible = true
		c.player.camera.current = true
		c.player.reset(c.info.start_pos, c.info.start_yaw)
		c.player.enabled = true)
	tw.tween_interval(0.3)
	tw.tween_property(c.ui.fade, "color:a", 0.0, 0.8)
	tw.tween_callback(func():
		c.ui.say("Casey's last postcard is in your pocket (Tab).", 4.0)
		finished.emit()
		queue_free())


## A tired old engine at idle: a low uneven chug.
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
