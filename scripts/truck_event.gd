class_name TruckEvent
extends Node3D
## The garage scare: you take the bolt cutters off the pegboard and Walt's
## truck, up on blocks with no engine worth the name, turns over by itself.
## The starter grinds, the motor catches and roars, the headlamps come on
## full into the doorway you came in by, and the horn jams down and blares.
## Then it chokes and dies, and the lamps fade. It is the loudest thing in
## the house, the creature comes for it, and the locker and the cabinet in
## here are the places to be when it gets there.
## Dev: `-- --truck` plays it straight away.

signal noise(pos: Vector3, reach: float, kind: String)
signal finished

const TOTAL := 12.5
var truck: Node3D
var running := false
var _lamps: Array = []
var _engine: AudioStreamPlayer3D
var _horn: AudioStreamPlayer3D
var _t := 0.0
var _next_noise := 0.0
var _rev := 0.0


static func start(at: Node3D) -> TruckEvent:
	var te := TruckEvent.new()
	te.truck = at
	at.add_child(te)
	te._go()
	return te


func _go() -> void:
	running = true
	# headlamps on the nose (local -z), swung down at the floor
	for x in [-0.6, 0.6]:
		var l := SpotLight3D.new()
		l.light_color = Color(1.0, 0.88, 0.62)
		l.light_energy = 0.0
		l.spot_range = 14.0
		l.spot_angle = 32.0
		l.shadow_enabled = true
		truck.add_child(l)
		l.position = Vector3(x, 0.95, -2.55)
		l.rotation = Vector3(-0.05, 0, 0)   # -z is forward for a SpotLight3D
		_lamps.append(l)
	_engine = _player(Sfx.recorded_loop("crank", _crank_loop(), "truck"), -2.0, 8.0)
	_horn = _player(Sfx.recorded_loop("horn", _horn_loop(), "truck"), 3.0, 14.0)
	_engine.play()


func _player(s: AudioStream, db: float, unit: float) -> AudioStreamPlayer3D:
	var p := OccludedAudio.new()   # blares through the house walls, muffled
	p.stream = s
	p.volume_db = db
	p.unit_size = unit
	p.max_distance = 90.0
	truck.add_child(p)
	p.position = Vector3(0, 0.9, -2.3)
	return p


func _process(delta: float) -> void:
	if not running:
		return
	_t += delta
	var pos := truck.global_position + Vector3(0, 1.0, 0)
	if _t < 2.6:
		# the starter grinding: the lamps dip with every turn
		_engine.pitch_scale = 0.8 + 0.2 * sin(_t * 9.0)
		_set_lamps(0.25 + 0.2 * sin(_t * 9.0))
		_pulse(pos, 34.0)
	elif _t < 9.0:
		if _engine.stream != _run_stream():
			_engine.stream = _run_stream()
			_engine.play()
			_horn.play()
			noise.emit(pos, 60.0, "bang")
		# it catches and revs hard, the lamps blaze, the horn is jammed down
		_rev = minf(_rev + delta * 1.4, 1.0)
		_engine.pitch_scale = 0.9 + _rev * 0.6 + sin(_t * 1.7) * 0.08
		_set_lamps(3.6 + sin(_t * 31.0) * 0.4)
		_pulse(pos, 60.0)
	elif _t < TOTAL:
		# it chokes: the revs fall, the horn sags, the lamps gutter
		var k := (_t - 9.0) / (TOTAL - 9.0)
		_engine.pitch_scale = lerpf(1.4, 0.55, k)
		_horn.pitch_scale = lerpf(1.0, 0.6, k)
		_horn.volume_db = lerpf(3.0, -20.0, k)
		_set_lamps(lerpf(3.0, 0.0, k) * (0.4 + 0.6 * float(int(_t * 14.0) % 2)))
	else:
		running = false
		_engine.stop()
		_horn.stop()
		_set_lamps(0.0)
		finished.emit()


func _pulse(pos: Vector3, reach: float) -> void:
	if _t >= _next_noise:
		_next_noise = _t + 1.2
		noise.emit(pos, reach, "bang")


func _set_lamps(e: float) -> void:
	for l in _lamps:
		(l as SpotLight3D).light_energy = maxf(e, 0.0)


static var _run: AudioStreamWAV

static func _run_stream() -> AudioStreamWAV:
	if _run == null:
		_run = Sfx.recorded_loop("run", _engine_loop(), "truck")
	return _run


## The starter motor: a grind of low, uneven pulses.
static func _crank_loop() -> AudioStreamWAV:
	var n := Sfx.RATE * 1
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / Sfx.RATE
		ph += TAU * (62.0 + 10.0 * sin(TAU * 3.0 * t)) / Sfx.RATE
		var grind := pow(0.5 + 0.5 * sin(TAU * 7.0 * t), 2.0)
		s[i] = (sin(ph) * 0.4 + signf(sin(ph * 2.0)) * 0.12 + (randf() - 0.5) * 0.25) * (0.4 + 0.6 * grind) * 0.8
	return Sfx._wav(s, true)


## The motor running rough: lumpy low firing with a tinny rattle on top.
static func _engine_loop() -> AudioStreamWAV:
	var n := Sfx.RATE * 1
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / Sfx.RATE
		ph += TAU * 52.0 / Sfx.RATE
		var fire := pow(0.5 + 0.5 * sin(TAU * 26.0 * t), 3.0)
		var rattle := signf(sin(TAU * 410.0 * t)) * 0.05 * (0.5 + 0.5 * sin(TAU * 13.0 * t))
		s[i] = (sin(ph) * 0.5 + sin(ph * 2.0) * 0.25 + (randf() - 0.5) * 0.3) * (0.3 + 0.7 * fire) * 0.8 + rattle
	return Sfx._wav(s, true)


## An old two-tone horn held down: a flat fifth, a little buzz in it.
static func _horn_loop() -> AudioStreamWAV:
	var n := Sfx.RATE * 1
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / Sfx.RATE
		var a := signf(sin(TAU * 392.0 * t)) * 0.5 + sin(TAU * 392.0 * t) * 0.5
		var b := signf(sin(TAU * 494.0 * t)) * 0.5 + sin(TAU * 494.0 * t) * 0.5
		s[i] = (a + b) * 0.2 * (0.9 + 0.1 * sin(TAU * 100.0 * t))
	return Sfx._wav(s, true)
