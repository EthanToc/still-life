class_name LightHum
extends Node
## The electric hum that belongs to the lights (Ethan, 2026-12-10): every lamp
## that is on hums quietly where it hangs, and when it goes off (power cut, a
## switch, a circuit) the hum winds down with a small click. Silence after the
## cut should be noticeable. Polls each lamp's `visible`, so every place that
## switches lights keeps working untouched.

const MAX_DIST := 8.0
const WIND := 0.35     # seconds for the hum to die away
const DB_ON := -26.0

var _hums := []         # [{node, player, on}]
var _stream: AudioStreamWAV
var _click: AudioStream


static func _hum_stream() -> AudioStreamWAV:
	var s := Sfx._buf(2.0)       # 2 s = whole cycles of 50/100/150 Hz: loops clean
	for i in s.size():
		var t := float(i) / Sfx.RATE
		s[i] = 0.5 * sin(TAU * 100.0 * t) + 0.25 * sin(TAU * 50.0 * t) \
			+ 0.12 * sin(TAU * 150.0 * t) + 0.04 * sin(TAU * 300.0 * t + 1.0)
		s[i] *= 0.8 + 0.2 * sin(TAU * 1.0 * t)
	return Sfx._wav(s, true)


static func _click_stream() -> AudioStreamWAV:
	var s := Sfx._buf(0.12)
	var y := 0.0
	for i in s.size():
		var t := float(i) / Sfx.RATE
		y += 0.5 * ((randf() * 2.0 - 1.0) - y)
		s[i] = (y * 0.5 + sin(TAU * 140.0 * t) * 0.3) * exp(-t * 55.0)
	return Sfx._wav(s)


func setup(lights: Array) -> void:
	_stream = Sfx.recorded_loop("hum", _hum_stream())
	_click = Sfx.recorded("switch", _click_stream(), "house")
	for l in lights:
		var n: Node3D = l.node
		var p := AudioStreamPlayer3D.new()
		p.stream = _stream
		p.unit_size = 2.5
		p.max_distance = MAX_DIST
		p.volume_db = DB_ON if n.visible else -80.0
		p.bus = &"Ambience" if AudioServer.get_bus_index("Ambience") >= 0 else &"Master"
		add_child(p)
		p.global_position = n.global_position
		if n.visible:
			p.play(randf() * 2.0)
		_hums.append({"node": n, "player": p, "on": n.visible})


func _process(delta: float) -> void:
	for h in _hums:
		var n: Node3D = h.node
		if not is_instance_valid(n):
			continue
		var p: AudioStreamPlayer3D = h.player
		var on: bool = n.visible
		if on != h.on:
			h.on = on
			if p.global_position.distance_to(n.global_position) > 0.1:
				p.global_position = n.global_position
			_blip(n.global_position, on)
			if on:
				p.volume_db = -60.0
				if not p.playing:
					p.play(randf() * 2.0)
		if on:
			p.volume_db = move_toward(p.volume_db, DB_ON, delta * 90.0)
		elif p.playing:
			p.volume_db = move_toward(p.volume_db, -80.0, delta * (60.0 / WIND))
			if p.volume_db <= -79.0:
				p.stop()


func _blip(at: Vector3, on: bool) -> void:
	var c := AudioStreamPlayer3D.new()
	c.stream = _click
	c.unit_size = 3.0
	c.max_distance = MAX_DIST * 1.5
	c.volume_db = -20.0 if on else -14.0
	c.pitch_scale = 1.15 if on else 0.8
	c.bus = &"Ambience" if AudioServer.get_bus_index("Ambience") >= 0 else &"Master"
	add_child(c)
	c.global_position = at
	c.finished.connect(c.queue_free)
	c.play()
