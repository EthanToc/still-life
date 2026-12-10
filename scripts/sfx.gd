class_name Sfx
extends RefCounted
## Procedural sounds, so the demo has no audio files to manage.

const RATE := 22050


static func _wav(s: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	var b := PackedByteArray()
	b.resize(s.size() * 2)
	for i in s.size():
		b.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	w.data = b
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = s.size()
	return w


static func _buf(sec: float) -> PackedFloat32Array:
	var s := PackedFloat32Array()
	s.resize(int(sec * RATE))
	return s


static func ring() -> AudioStreamWAV:
	var s := _buf(3.0)
	for i in s.size():
		var t := float(i) / RATE
		if t < 1.2:
			var am := 0.5 + 0.5 * signf(sin(TAU * 20.0 * t))
			s[i] = 0.35 * am * (sin(TAU * 440.0 * t) + sin(TAU * 480.0 * t)) * 0.5
	return _wav(s, true)


static func kettle() -> AudioStreamWAV:
	var s := _buf(2.0)
	for i in s.size():
		var t := float(i) / RATE
		var f := 1750.0 + 40.0 * sin(TAU * 5.0 * t)
		s[i] = 0.18 * sin(TAU * f * t) + 0.04 * (randf() * 2.0 - 1.0)
	return _wav(s, true)


static func buzz() -> AudioStreamWAV:
	var s := _buf(1.0)
	for i in s.size():
		var t := float(i) / RATE
		var v := 0.2 * signf(sin(TAU * 60.0 * t)) + 0.1 * sin(TAU * 120.0 * t)
		if randf() < 0.002:
			v += 0.6
		s[i] = v * 0.6
	return _wav(s, true)


static func water() -> AudioStreamWAV:
	var s := _buf(1.0)
	var y := 0.0
	for i in s.size():
		y += 0.25 * ((randf() * 2.0 - 1.0) - y)
		s[i] = y * 0.6
	return _wav(s, true)


static func growl() -> AudioStreamWAV:
	var s := _buf(1.6)
	var y := 0.0
	for i in s.size():
		var t := float(i) / RATE
		y += 0.05 * ((randf() * 2.0 - 1.0) - y)
		var saw := fmod(t * 62.0, 1.0) * 2.0 - 1.0
		var env := minf(t * 3.0, 1.0) * (0.6 + 0.4 * sin(TAU * 7.0 * t))
		s[i] = env * (y * 2.5 + saw * 0.25)
	return _wav(s)


static func scream() -> AudioStreamWAV:
	var s := _buf(1.3)
	for i in s.size():
		var t := float(i) / RATE
		var f := 900.0 - 500.0 * t
		var v := (fmod(t * f, 1.0) * 2.0 - 1.0) * 0.5 + (randf() * 2.0 - 1.0) * 0.5
		s[i] = v * exp(-t * 1.6)
	return _wav(s)


static func shriek() -> AudioStreamWAV:
	var s := _buf(0.5)
	for i in s.size():
		var t := float(i) / RATE
		var v := sin(TAU * (1300.0 + 900.0 * sin(TAU * 13.0 * t)) * t) * 0.4 + (randf() * 2.0 - 1.0) * 0.25
		s[i] = v * exp(-t * 6.0)
	return _wav(s)


static func shutter() -> AudioStreamWAV:
	var s := _buf(0.18)
	for i in s.size():
		var t := float(i) / RATE
		var v := (randf() * 2.0 - 1.0)
		var env := exp(-t * 120.0) + 0.7 * exp(-absf(t - 0.09) * 160.0)
		s[i] = v * env * 0.7
	return _wav(s)


static func creak() -> AudioStreamWAV:
	var s := _buf(0.7)
	var y := 0.0
	for i in s.size():
		var t := float(i) / RATE
		y += 0.08 * ((randf() * 2.0 - 1.0) - y)
		var f := 180.0 + 60.0 * sin(TAU * 1.5 * t)
		s[i] = (sin(TAU * f * t) * 0.2 + y * 1.6) * sin(PI * t / 0.7)
	return _wav(s)


static func step() -> AudioStreamWAV:
	var s := _buf(0.12)
	var y := 0.0
	for i in s.size():
		var t := float(i) / RATE
		y += 0.1 * ((randf() * 2.0 - 1.0) - y)
		s[i] = y * 2.0 * exp(-t * 40.0)
	return _wav(s)


static func drone() -> AudioStreamWAV:
	var s := _buf(4.0)
	var y := 0.0
	for i in s.size():
		var t := float(i) / RATE
		y += 0.01 * ((randf() * 2.0 - 1.0) - y)
		s[i] = 0.12 * sin(TAU * 55.0 * t) * (0.7 + 0.3 * sin(TAU * 0.25 * t)) + y * 1.5
	return _wav(s, true)


## The soft sound of something heavy settling somewhere it shouldn't.
static func shift() -> AudioStreamWAV:
	var s := _buf(0.9)
	var y := 0.0
	var y2 := 0.0
	for i in s.size():
		var t := float(i) / RATE
		y += 0.04 * ((randf() * 2.0 - 1.0) - y)
		y2 += 0.3 * ((randf() * 2.0 - 1.0) - y2)
		var scrape := y * 3.0 * sin(PI * clampf(t / 0.55, 0.0, 1.0))
		var cloth := y2 * 0.25 * exp(-absf(t - 0.6) * 25.0)
		var thud := sin(TAU * 70.0 * t) * 0.5 * exp(-maxf(t - 0.62, 0.0) * 18.0) * float(t > 0.62)
		s[i] = scrape + cloth + thud
	return _wav(s)


static func tick() -> AudioStreamWAV:
	var s := _buf(2.0)
	for i in s.size():
		var t := float(i) / RATE
		var a := exp(-fmod(t, 1.0) * 220.0) * (1.0 if t < 1.0 else 0.75)
		s[i] = (randf() * 2.0 - 1.0) * a * 0.5 + sin(TAU * 2200.0 * t) * a * 0.2
	return _wav(s, true)


static func burst() -> AudioStreamWAV:
	var s := _buf(0.9)
	for i in s.size():
		var t := float(i) / RATE
		var whine := sin(TAU * (3000.0 - 2500.0 * t) * t) * 0.3 * exp(-t * 3.0)
		var crack := (randf() * 2.0 - 1.0) * exp(-t * 14.0)
		s[i] = whine + crack * 0.9
	return _wav(s)


static func pop() -> AudioStreamWAV:
	var s := _buf(0.4)
	for i in s.size():
		var t := float(i) / RATE
		s[i] = (randf() * 2.0 - 1.0) * exp(-t * 60.0) * 0.8 + sin(TAU * 120.0 * t) * exp(-t * 10.0) * 0.3
	return _wav(s)


static func knock() -> AudioStreamWAV:
	var s := _buf(3.0)
	for i in s.size():
		var t := float(i) / RATE
		var v := 0.0
		for k in [0.0, 0.35, 0.7]:
			if t >= k:
				v += sin(TAU * 90.0 * (t - k)) * exp(-(t - k) * 30.0)
		s[i] = v * 0.8
	return _wav(s, true)


static func click() -> AudioStreamWAV:
	var s := _buf(0.05)
	for i in s.size():
		var t := float(i) / RATE
		s[i] = (randf() * 2.0 - 1.0) * exp(-t * 300.0) * 0.6
	return _wav(s)


static func hiss() -> AudioStreamWAV:
	var s := _buf(0.9)
	var prev := 0.0
	for i in s.size():
		var t := float(i) / RATE
		var n := randf() * 2.0 - 1.0
		var hp := n - prev
		prev = n
		s[i] = hp * 0.5 * minf(t * 20.0, 1.0) * exp(-t * 2.5)
	return _wav(s)


## A hunt is coming: a long low groan that rises, with wet clicks in it.
static func hunt_call() -> AudioStreamWAV:
	var s := _buf(2.6)
	var y := 0.0
	for i in s.size():
		var t := float(i) / RATE
		y += 0.04 * ((randf() * 2.0 - 1.0) - y)
		var f := 48.0 + 30.0 * t
		var saw := fmod(t * f, 1.0) * 2.0 - 1.0
		var env := minf(t * 1.5, 1.0) * exp(-maxf(t - 2.0, 0.0) * 6.0)
		var clicks := 0.0
		if fmod(t * 9.0 + sin(t * 3.0), 1.0) < 0.02:
			clicks = (randf() * 2.0 - 1.0) * 0.8
		s[i] = env * (saw * 0.3 + y * 2.2) + clicks * env
	return _wav(s)


## An old radio between stations, with a tune drifting in and out.
static func radio() -> AudioStreamWAV:
	var s := _buf(4.0)
	var notes := [392.0, 440.0, 494.0, 440.0, 392.0, 330.0, 349.0, 392.0]
	for i in s.size():
		var t := float(i) / RATE
		var f: float = notes[int(t * 2.0) % notes.size()]
		var tune := sin(TAU * f * t) * 0.5 + sin(TAU * f * 2.0 * t) * 0.15
		var fade := 0.5 + 0.5 * sin(TAU * 0.3 * t)
		s[i] = 0.16 * tune * fade + 0.07 * (randf() * 2.0 - 1.0) * (1.2 - fade)
	return _wav(s, true)


## A receiver left off the hook.
static func dial_tone() -> AudioStreamWAV:
	var s := _buf(1.0)
	for i in s.size():
		var t := float(i) / RATE
		s[i] = 0.12 * (sin(TAU * 350.0 * t) + sin(TAU * 440.0 * t))
	return _wav(s, true)


## A wind-up alarm clock going off.
static func alarm() -> AudioStreamWAV:
	var s := _buf(1.0)
	for i in s.size():
		var t := float(i) / RATE
		var on := 1.0 if fmod(t, 0.5) < 0.32 else 0.0
		var ring := signf(sin(TAU * 2100.0 * t)) * 0.5 + sin(TAU * 3300.0 * t) * 0.3
		s[i] = 0.15 * ring * on * (0.6 + 0.4 * signf(sin(TAU * 24.0 * t)))
	return _wav(s, true)


## Cloth dragged off furniture.
static func cloth() -> AudioStreamWAV:
	var s := _buf(0.7)
	var y := 0.0
	for i in s.size():
		var t := float(i) / RATE
		y += 0.3 * ((randf() * 2.0 - 1.0) - y)
		s[i] = y * 0.5 * sin(PI * t / 0.7)
	return _wav(s)


## Crawling: cloth and skin dragged over packed dirt, a little grit.
static func scrape() -> AudioStreamWAV:
	var s := _buf(0.45)
	var y := 0.0
	for i in s.size():
		var t := float(i) / RATE
		y += 0.45 * ((randf() * 2.0 - 1.0) - y)
		var grit := (randf() * 2.0 - 1.0) * 0.6 if randf() < 0.004 else 0.0
		s[i] = (y * 0.55 + grit) * sin(PI * t / 0.45) * (0.6 + 0.4 * sin(TAU * 7.0 * t))
	return _wav(s)


## You ran out of air: a ragged, loud intake.
static func gasp() -> AudioStreamWAV:
	var s := _buf(0.6)
	var y := 0.0
	for i in s.size():
		var t := float(i) / RATE
		y += 0.22 * ((randf() * 2.0 - 1.0) - y)
		var env := minf(t / 0.03, 1.0) * exp(-t * 4.5)
		var rasp := 0.6 + 0.4 * sin(TAU * 31.0 * t)
		s[i] = y * 2.2 * env * rasp
	return _wav(s)


## Recorded layers for a sound, if any are in the project:
## res://audio/<folder>/<name>_1.ogg (or .wav) up to _8, played as a
## randomizer (pitch 0.92-1.08, +-2 dB) so no two are the same. Without any,
## the synthesized `fallback` (which may be null). Sources and licences:
## docs/audio_sources.md.
static func recorded(name: String, fallback: AudioStream, folder := "creature") -> AudioStream:
	var r := AudioStreamRandomizer.new()
	for i in range(1, 9):
		for ext in ["ogg", "wav"]:
			var path := "res://audio/%s/%s_%d.%s" % [folder, name, i, ext]
			if ResourceLoader.exists(path):
				r.add_stream(-1, load(path))
	if r.streams_count == 0:
		return fallback
	r.random_pitch = 1.08
	r.random_volume_offset_db = 2.0
	return r


## One recorded file, res://audio/<folder>/<name>.wav, played as it is (for
## sounds the game picks by index, like breaths from calm to ragged); else
## the synthesized `fallback`.
static func recorded_one(name: String, fallback: AudioStream, folder := "player") -> AudioStream:
	var path := "res://audio/%s/%s.wav" % [folder, name]
	return load(path) if ResourceLoader.exists(path) else fallback


## The creature's limb sounds for the disguise folds, which move one limb at a
## time like an insect or a marionette. One call per limb move:
##   "joint"   a jointed limb taking weight: a short dry creak (5 variants)
##   "pop"     a knuckle or joint seating: a hard click (4)
##   "skitter" chitin on a hard floor: a quick burst of tiny scratches (5)
##   "wood"    a long wooden creak, as if the limb were timber (4)
##   "settle"  wood letting go of the weight (3)
##   "tap"     one soft joint tap per footfall (4); also "creak_loop" (a loop)
##   "auto"    LimbSfx picks one of the above from the move (see creature_limb_play)
##   "freeze"  the beat of silence between moves: no sound (returns null; ask
##             limb_freeze_time() how long to hold it)
## Recordings only (res://audio/limb/, built from CC0 files by
## tools/audio_build/limbs.mjs, sources in docs/audio_sources.md); returns
## null if a phase has none, never a synthesized stand-in.
static var _limb := {}
const LIMB_FREEZE := Vector2(0.25, 0.7)


static func creature_limb(phase: String) -> AudioStream:
	if phase == "freeze":
		return null
	if not _limb.has(phase):
		_limb[phase] = recorded(phase, null, "limb")
	return _limb[phase]


## How long to hold still between limb moves (s), a little different each time.
static func limb_freeze_time() -> float:
	return randf_range(LIMB_FREEZE.x, LIMB_FREEZE.y)


## Fire one limb sound at `pos` under `parent` (freed when done); "freeze" and
## missing phases do nothing. Give it the move (speed rad/s, angle swept rad,
## duration s) and the sound follows it: quiet short ticks for small slow
## moves, long creaks that last as long as a long slow move, sharp pops for
## fast snaps; phase "auto" chooses the sound from the move. See LimbSfx.
static func creature_limb_play(parent: Node, phase: String, pos: Vector3, db := -6.0, speed := -1.0, amount := -1.0, duration := -1.0, unit := 4.0) -> void:
	LimbSfx.play(parent, phase, pos, db, speed, amount, duration, unit)


## A recorded loop, res://audio/<folder>/<name>.wav, cut to the length the
## synth loop had (tick: 2 s, knock: 3 s, ring: 3 s, radio: 4 s, kettle: 2 s,
## alarm and dial tone: 1 s) so the game's timing holds; else the synthesized
## `fallback`.
static func recorded_loop(name: String, fallback: AudioStream, folder := "house") -> AudioStream:
	var one = recorded_one(name, null, folder)
	if one == null:
		return fallback
	var w: AudioStreamWAV = one.duplicate()
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = int(w.get_length() * w.mix_rate)
	return w
