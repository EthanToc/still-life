class_name HandSfx
extends RefCounted
## Sounds for things you (and it) move by hand: door hinges, latches, slams,
## drawers sliding in their runners, furniture dragged across the boards,
## rummaging in a coat, things put down or thrown. Loops are played with their
## volume following how fast the thing moves, so a door eased open is silent
## and one yanked open groans.
##
## Recordings come first: res://audio/hands/<id>.wav for the loops
## (creak_loop, slide_loop, scrape_loop, rummage_loop) and <id>_1..8.wav for
## the one-shots (latch, slam, bump, thud, clink, shove), played as a
## randomizer. Built by tools/audio_build/hands.mjs; sources and licences in
## docs/audio_sources.md. Without them, the synthesized versions below.

const RATE := Sfx.RATE
const FOLDER := "hands"
static var _cache := {}


static func get_sound(id: String) -> AudioStream:
	if not _cache.has(id):
		var synth: AudioStream = Callable(HandSfx, id).call()
		if id.ends_with("_loop"):
			_cache[id] = Sfx.recorded_loop(id, synth, FOLDER)
		else:
			_cache[id] = Sfx.recorded(id, synth, FOLDER)
	return _cache[id]


## A chain cut with bolt cutters: the snap, the links sliding off, the heap
## landing. (Recorded only in practice: audio/hands/chain_cut_1..2.)
static func chain_cut() -> AudioStreamWAV:
	return clink()


## Heavy furniture dragged across floorboards (barricades), looped. The synth
## stand-in is the drawer runners, slowed.
static func scrape_loop() -> AudioStreamWAV:
	var w: AudioStreamWAV = slide_loop()
	w.mix_rate = int(RATE * 0.6)
	return w


## A two-pole resonator: rings at `f` Hz, dying away over about 1/`decay` s.
static func _ring(x: PackedFloat32Array, f: float, decay: float) -> PackedFloat32Array:
	var r := exp(-decay / RATE)
	var c := 2.0 * r * cos(TAU * f / RATE)
	var y1 := 0.0
	var y2 := 0.0
	var out := PackedFloat32Array()
	out.resize(x.size())
	for i in x.size():
		var y := x[i] + c * y1 - r * r * y2
		y2 = y1
		y1 = y
		out[i] = y
	return out


static func _norm(s: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var m := 0.0001
	for v in s:
		m = maxf(m, absf(v))
	for i in s.size():
		s[i] = s[i] / m * peak
	return s


## Hinge creak, looped: stick-slip, a train of little catches whose rate
## wanders, each one ringing the door's wood and the hinge pin.
static func creak_loop() -> AudioStreamWAV:
	var s := Sfx._buf(1.6)
	var ph := 0.0
	for i in s.size():
		var t := float(i) / RATE
		var rate := 42.0 + 18.0 * sin(TAU * 0.9 * t) + 9.0 * sin(TAU * 2.3 * t + 1.0)
		ph += rate / RATE
		if ph >= 1.0:
			ph -= 1.0
			s[i] = 1.0 * randf_range(0.6, 1.0)
	var a := _ring(s, 620.0, 260.0)
	var b := _ring(s, 1380.0, 420.0)
	var c := _ring(s, 2900.0, 900.0)
	var out := Sfx._buf(1.6)
	for i in out.size():
		out[i] = a[i] * 1.0 + b[i] * 0.7 + c[i] * 0.25
	# fade the loop seam
	var n := 400
	for i in n:
		var k := float(i) / n
		out[i] *= k
		out[out.size() - 1 - i] *= k
	return Sfx._wav(_norm(out, 0.55), true)


## The latch: a sharp metal click with a little spring ring.
static func latch() -> AudioStreamWAV:
	var s := Sfx._buf(0.18)
	for i in s.size():
		var t := float(i) / RATE
		s[i] = (randf() * 2.0 - 1.0) * exp(-t * 600.0)
	var r := _ring(s, 3100.0, 90.0)
	for i in s.size():
		s[i] = s[i] * 0.6 + r[i] * 0.02
	return Sfx._wav(_norm(s, 0.7))


## A door slammed into its frame: a boom, the frame rattling.
static func slam() -> AudioStreamWAV:
	var s := Sfx._buf(1.1)
	var y := 0.0
	for i in s.size():
		var t := float(i) / RATE
		y += 0.2 * ((randf() * 2.0 - 1.0) - y)
		var boom := sin(TAU * (58.0 - 10.0 * t) * t) * exp(-t * 7.0)
		var crack := y * exp(-t * 45.0) * 2.0
		var rattle := (randf() * 2.0 - 1.0) * 0.25 * exp(-t * 9.0) * (0.5 + 0.5 * signf(sin(TAU * 24.0 * t)))
		s[i] = boom + crack + rattle
	var body := _ring(s, 180.0, 30.0)
	for i in s.size():
		s[i] = s[i] + body[i] * 0.004
	return Sfx._wav(_norm(s, 0.95))


## Wood runners: a dry, rough slide, looped.
static func slide_loop() -> AudioStreamWAV:
	var s := Sfx._buf(1.2)
	var y := 0.0
	var z := 0.0
	for i in s.size():
		var t := float(i) / RATE
		y += 0.45 * ((randf() * 2.0 - 1.0) - y)
		z += 0.02 * ((randf() * 2.0 - 1.0) - z)
		var rough := 0.55 + 0.45 * absf(sin(TAU * 31.0 * t + z * 4.0))
		s[i] = (y - z) * rough
	var n := 300
	for i in n:
		var k := float(i) / n
		s[i] *= k
		s[s.size() - 1 - i] *= k
	return Sfx._wav(_norm(s, 0.45), true)


## A drawer hitting the end of its runners.
static func bump() -> AudioStreamWAV:
	var s := Sfx._buf(0.25)
	for i in s.size():
		var t := float(i) / RATE
		s[i] = sin(TAU * 150.0 * t) * exp(-t * 28.0) + (randf() * 2.0 - 1.0) * exp(-t * 120.0) * 0.5
	return Sfx._wav(_norm(s, 0.8))


## Hands in a coat pocket: crumpling, a coin, a seam.
static func rummage_loop() -> AudioStreamWAV:
	var s := Sfx._buf(1.4)
	var y := 0.0
	var env := 0.0
	for i in s.size():
		var t := float(i) / RATE
		y += 0.35 * ((randf() * 2.0 - 1.0) - y)
		if randf() < 0.0012:
			env = randf_range(0.6, 1.0)
		env *= 0.9993
		var crinkle := (randf() * 2.0 - 1.0) * (0.3 if randf() < 0.01 else 0.0)
		s[i] = y * (0.25 + env) + crinkle * env
	var n := 300
	for i in n:
		var k := float(i) / n
		s[i] *= k
		s[s.size() - 1 - i] *= k
	return Sfx._wav(_norm(s, 0.4), true)


## Something solid set down or landing: a short knock.
static func thud() -> AudioStreamWAV:
	var s := Sfx._buf(0.3)
	for i in s.size():
		var t := float(i) / RATE
		s[i] = sin(TAU * 210.0 * t) * exp(-t * 22.0) + (randf() * 2.0 - 1.0) * exp(-t * 90.0) * 0.6
	return Sfx._wav(_norm(s, 0.8))


## Glass: a jar or bottle knocking down.
static func clink() -> AudioStreamWAV:
	var s := Sfx._buf(0.6)
	for i in s.size():
		var t := float(i) / RATE
		s[i] = (randf() * 2.0 - 1.0) * exp(-t * 400.0)
	var a := _ring(s, 2350.0, 9.0)
	var b := _ring(s, 3720.0, 14.0)
	for i in s.size():
		s[i] = a[i] + b[i] * 0.6 + s[i] * 30.0
	return Sfx._wav(_norm(s, 0.6))


## Something heavy shoving against a held door: a dull thump.
static func shove() -> AudioStreamWAV:
	var s := Sfx._buf(0.45)
	var y := 0.0
	for i in s.size():
		var t := float(i) / RATE
		y += 0.1 * ((randf() * 2.0 - 1.0) - y)
		s[i] = sin(TAU * 72.0 * t) * exp(-t * 11.0) + y * exp(-t * 20.0) * 1.5
	return Sfx._wav(_norm(s, 0.9))


## Breaking glass: a crack, then a long spill of shards ringing high.
static func shatter() -> AudioStreamWAV:
	var s := Sfx._buf(1.6)
	for i in s.size():
		var t := float(i) / RATE
		var crack := (randf() * 2.0 - 1.0) * exp(-t * 30.0)
		var spill := 0.0
		if randf() < 0.004 * exp(-t * 2.2):
			spill = randf_range(0.4, 1.0)
		s[i] = crack + spill
	var a := _ring(s, 3100.0, 22.0)
	var b := _ring(s, 4700.0, 30.0)
	var c := _ring(s, 6200.0, 40.0)
	for i in s.size():
		var t := float(i) / RATE
		s[i] = a[i] * 0.7 + b[i] * 0.5 + c[i] * 0.4 + s[i] * 18.0 + sin(TAU * 90.0 * t) * exp(-t * 25.0) * 0.6
	return Sfx._wav(_norm(s, 0.95))


## A jackdaw flushed off its nest: harsh "tchak" calls, fast and panicked,
## and wingbeats.
static func screech() -> AudioStreamWAV:
	var s := Sfx._buf(2.2)
	var starts := [0.0, 0.16, 0.3, 0.52, 0.66, 0.95, 1.12, 1.45, 1.75]
	for st in starts:
		var f0 := randf_range(1150.0, 1450.0)
		var ph := 0.0
		var n := int(0.13 * RATE)
		var i0 := int(st * RATE)
		for k in n:
			if i0 + k >= s.size():
				break
			var t := float(k) / RATE
			var f := f0 * (1.0 + 0.5 * t / 0.13) 
			ph += f / RATE
			var env := sin(PI * t / 0.13) * exp(-t * 6.0)
			# a raw, buzzy call: a square-ish tone with grit
			var tone := signf(sin(TAU * ph)) * 0.5 + sin(TAU * ph * 2.0) * 0.3
			s[i0 + k] += (tone + (randf() * 2.0 - 1.0) * 0.6) * env
	# wingbeats under it
	for i in s.size():
		var t := float(i) / RATE
		var beat := maxf(sin(TAU * 9.0 * t), 0.0)
		s[i] += (randf() * 2.0 - 1.0) * pow(beat, 6.0) * 0.35 * exp(-t * 0.8)
	return Sfx._wav(_norm(s, 0.9))


## Its idle call, now and then: one short "kya".
static func caw() -> AudioStreamWAV:
	var s := Sfx._buf(0.25)
	var ph := 0.0
	for i in s.size():
		var t := float(i) / RATE
		ph += (1300.0 - t * 1200.0) / RATE
		var env := sin(PI * minf(t / 0.16, 1.0)) if t < 0.16 else 0.0
		s[i] = (signf(sin(TAU * ph)) * 0.4 + (randf() * 2.0 - 1.0) * 0.35) * env
	return Sfx._wav(_norm(s, 0.6))


## Play a one-shot at `pos` under `parent`, freed when done.
static func play(parent: Node, id: String, pos: Vector3, db := 0.0, pitch := 1.0, unit := 4.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = get_sound(id)
	p.volume_db = db + (0.0 if id == "shatter" or id == "chain_cut" else Mix.HANDS)
	p.pitch_scale = pitch
	p.unit_size = unit
	parent.add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)


## A looping player for a moving thing; volume driven each frame by `level`.
static func loop(parent: Node3D, id: String, unit := 3.5) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = get_sound(id)
	p.unit_size = unit
	p.volume_db = -80.0
	parent.add_child(p)
	return p


static func set_level(p: AudioStreamPlayer3D, level: float, max_db := 0.0) -> void:
	if level <= 0.01:
		if p.playing:
			p.stop()
		return
	p.volume_db = max_db + Mix.HANDS + linear_to_db(clampf(level, 0.0, 1.0))
	if not p.playing:
		p.play(randf() * 0.8)
