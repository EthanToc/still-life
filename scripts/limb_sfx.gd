class_name LimbSfx
extends RefCounted
## Makes the creature's limb sounds follow the motion they go with: a small,
## slow move is a quiet short tick, a long slow one a long creak that lasts as
## long as the move, a fast snap a sharp pop. Never one big creak for a little
## movement.
##
## Describe the move with three numbers (any one may be left out):
##   speed     how fast the joint turns, rad/s (mean: amount / duration)
##   amount    the angle it sweeps, rad
##   duration  how long the move takes, s
## and `plan()` turns them into what to play. It is a pure function of those
## numbers, so the animation tools can lay a clip's sounds with the same mapping:
##
##   phase "auto" picks the sound from the move:
##     amount < 0.10 rad            "tick": a pop if fast (speed > 3), else a
##                                  short quiet joint creak, never longer than 0.12 s
##     speed > 5 and duration < 0.25  "pop"    (a snap)
##     speed > 3.5 and amount > 0.8   "skitter" (a fast scuttling sweep)
##     speed < 0.8 and duration <= 0.7  "settle" (a slow small give)
##     duration > 0.7 and speed < 1.5   "wood"  (a long slow groan)
##     otherwise                      "joint"
##   Pass a phase by name to keep the sound type and still scale it.
##   volume  -32 dB (tiny and slow) up to -10 dB (big and fast) relative to the
##           `db` you pass, from half the sweep (full at 1.2 rad) and half the
##           speed (full at 6 rad/s); very small, slow moves go a further 6 dB down
##   pitch   x0.92 (slow) .. x1.1 (6 rad/s and up): quick moves sound tighter
##   length  follows the duration (0.08 .. 3 s): a short move cuts the creak off
##           with a fade, a long one chains its sustained middle with
##           crossfades; pops play as recorded

## Volume range relative to the `db` you pass: subtle and creepy, not loud.
const DB_MIN := -32.0
const DB_MAX := -10.0
## One voice, one space: every creak is the same wooden recording cut in
## different places, with the same EQ and room, so the creature sounds like one
## body. The way to use it (mirrors the table animation's sound):
##   creak_start(parent, pos)      once: a continuous wood creak, silent
##   creak_set(p, body_speed)      each frame: its volume and pitch follow how fast
##                                 the body moves (silent when it stops)
##   tap(parent, pos, strength)    one soft joint tap per footfall
##   lock(parent, pos)             three ticks as the pose locks in at the end
## and `play()` below for a one-off move. Only one move sound plays at a time (a
## bigger move ducks a smaller one still sounding, a smaller one is dropped), and
## the pop and skitter accents are rationed to one every 1.5 s.
const ACCENT_GAP := 1.5
static var _last_accent := -100.0
static var _cur := {"end": 0.0, "energy": 0.0, "players": []}
const MAX_LEN := 3.0
const MIN_LEN := 0.08


static func plan(phase: String, speed := -1.0, amount := -1.0, duration := -1.0) -> Dictionary:
	if duration <= 0.0 and speed > 0.0 and amount > 0.0:
		duration = amount / speed
	if speed < 0.0 and amount >= 0.0 and duration > 0.0:
		speed = amount / duration
	var known := speed >= 0.0 and amount >= 0.0 and duration > 0.0
	if not known:
		# nothing to scale by: the recordings as they are
		return {"phase": ("joint" if phase == "auto" else phase), "db": 0.0, "pitch": 1.0, "length": 0.0, "energy": 0.5}
	var ph := phase
	if phase == "auto":
		if amount < 0.10:
			ph = "pop" if speed > 3.0 else "joint"
		elif speed > 5.0 and duration < 0.25:
			ph = "pop"
		elif speed > 3.5 and amount > 0.8:
			ph = "skitter"
		elif speed < 0.8 and duration <= 0.7:
			ph = "settle"
		elif duration > 0.7 and speed < 1.5:
			ph = "wood"
		else:
			ph = "joint"
	var big := clampf(amount / 1.2, 0.0, 1.0)
	var fast := clampf(speed / 6.0, 0.0, 1.0)
	var energy := 0.5 * big + 0.5 * fast
	var db := lerpf(DB_MIN, DB_MAX, pow(energy, 0.8))
	if amount < 0.05 and speed < 1.0:
		db -= 6.0
	var length := clampf(duration, MIN_LEN, MAX_LEN)
	if amount < 0.10 and ph != "pop":
		length = minf(length, 0.12)
	if ph == "pop":
		length = 0.0   # natural length
	return {"phase": ph, "db": db, "pitch": lerpf(0.92, 1.1, fast), "length": length, "energy": energy}


## Plays it at `pos` under `parent`; the 3D players free themselves.
## Length is made at playback, so it works however the recordings are imported:
## a move shorter than the recording cuts the creak off with a short fade, a
## longer one chains the recording's sustained middle with crossfades.
static func play(parent: Node, phase: String, pos: Vector3, db := -6.0, speed := -1.0, amount := -1.0, duration := -1.0, unit := 4.0) -> void:
	if parent == null or not parent.is_inside_tree() or phase == "freeze":
		return
	var p := plan(phase, speed, amount, duration)
	var now := Time.get_ticks_msec() / 1000.0
	# the accents (pop, skitter) are rare: one every ACCENT_GAP s, else a plain joint creak
	if (p.phase == "pop" or p.phase == "skitter") and now - _last_accent < ACCENT_GAP:
		p = plan("joint", speed, amount, duration)
	# one at a time: a bigger move ducks the one still sounding, a smaller one is dropped
	if now < _cur.end:
		if p.energy < _cur.energy * 0.7:
			return
		_duck(_cur)
	if p.phase == "pop" or p.phase == "skitter":
		_last_accent = now
	var r = Sfx.creature_limb(p.phase)
	if r == null or r.streams_count == 0:
		return
	var src: AudioStream = r.get_stream(randi() % r.streams_count)
	var pitch: float = p.pitch * randf_range(0.98, 1.02)
	var base: float = db + p.db
	var slen := src.get_length()
	var real := slen / pitch
	var target: float = p.length
	_cur = {"end": now + (target if target > 0.0 else real), "energy": p.energy, "players": [], "ducked": false}
	var grp := _cur
	if target <= 0.0 or absf(target - real) < 0.12 * real:
		_spawn(parent, src, pos, base, pitch, unit, 0.0, slen, 0.0, 0.0, grp)
	elif target < real:
		_spawn(parent, src, pos, base, pitch, unit, 0.0, target * pitch, 0.0, minf(0.06, target * 0.5), grp)
	else:
		# sustained middle of the recording, chained with crossfades
		var a := slen * 0.25
		var b := slen * 0.9
		var xf := minf(0.04, (b - a) / pitch / 3.0)
		_spawn(parent, src, pos, base, pitch, unit, 0.0, b, 0.0, xf, grp)
		var t := b / pitch - xf
		var guard := 0
		while t < target and guard < 40:
			guard += 1
			var seg := (b - a) / pitch
			var last := t + seg >= target
			var play_real := minf(seg, target - t) if last else seg
			var delay := t
			var fade_out := 0.06 if last else xf
			var from := a
			parent.get_tree().create_timer(delay).timeout.connect(func() -> void:
				if not grp.ducked and is_instance_valid(parent) and parent.is_inside_tree():
					_spawn(parent, src, pos, base, pitch, unit, from, play_real * pitch, xf, minf(fade_out, play_real * 0.5), grp))
			t += seg - xf


## One player: plays `from_s`.. for `src_s` seconds of the recording (source
## time), fading in/out over the given real seconds, then frees itself.
static func _spawn(parent: Node, src: AudioStream, pos: Vector3, db: float, pitch: float, unit: float, from_s: float, src_s: float, fade_in: float, fade_out: float, grp: Dictionary = {}) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = src
	a.volume_db = db - 40.0 if fade_in > 0.0 else db
	a.pitch_scale = pitch
	a.unit_size = unit
	parent.add_child(a)
	a.global_position = pos
	a.play(from_s)
	var real := src_s / pitch
	var tw := a.create_tween()
	if fade_in > 0.0:
		tw.tween_property(a, "volume_db", db, fade_in)
	if fade_out > 0.0:
		tw.tween_interval(maxf(real - fade_in - fade_out, 0.0))
		tw.tween_property(a, "volume_db", db - 40.0, fade_out)
	else:
		tw.tween_interval(maxf(real - fade_in, 0.0))
	tw.tween_callback(a.queue_free)
	a.finished.connect(a.queue_free)
	if grp.has("players"):
		grp.players.append(a)


## Fade out whatever a move is still sounding, in 60 ms.
static func _duck(grp: Dictionary) -> void:
	grp.ducked = true
	for a in grp.players:
		if is_instance_valid(a):
			var tw: Tween = a.create_tween()
			tw.tween_property(a, "volume_db", -60.0, 0.06)
			tw.tween_callback(a.queue_free)
	grp.end = 0.0


## The continuous creak a moving body makes: start it once, then feed it the
## body's speed each frame with creak_set. Returns the player.
static func creak_start(parent: Node3D, pos := Vector3.ZERO, unit := 4.0) -> AudioStreamPlayer3D:
	var st = Sfx.recorded_loop("creak_loop", null, "limb")
	if st == null:
		return null
	var a := AudioStreamPlayer3D.new()
	a.stream = st
	a.unit_size = unit
	a.volume_db = -80.0
	parent.add_child(a)
	a.position = pos
	return a


## body_speed in rad/s (or m/s, as long as the animation always uses the same
## unit): 0 is silent, ~4 is full. `db` is the overall level you want.
static func creak_set(a: AudioStreamPlayer3D, body_speed: float, db := 0.0) -> void:
	if a == null:
		return
	var k := clampf(body_speed / 4.0, 0.0, 1.0)
	if body_speed < 0.15:
		if a.playing:
			a.stop()
		return
	a.volume_db = db + lerpf(DB_MIN - 6.0, DB_MAX - 4.0, k)
	a.pitch_scale = lerpf(0.92, 1.08, k)
	if not a.playing:
		a.play(randf() * 1.5)


## One soft joint tap, a footfall of a limb. strength 0..1.
static func tap(parent: Node, pos: Vector3, strength := 0.6, db := 0.0, unit := 4.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var r = Sfx.creature_limb("tap")
	if r == null:
		return
	var a := AudioStreamPlayer3D.new()
	a.stream = r
	a.volume_db = db + lerpf(DB_MIN, DB_MAX - 4.0, clampf(strength, 0.0, 1.0))
	a.unit_size = unit
	parent.add_child(a)
	a.global_position = pos
	a.play()
	a.finished.connect(a.queue_free)


## Three ticks as the pose locks in, each a little softer: the creature
## settling its weight for good.
static func lock(parent: Node, pos: Vector3, db := 0.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	for i in 3:
		parent.get_tree().create_timer(0.11 * i).timeout.connect(func() -> void:
			if is_instance_valid(parent) and parent.is_inside_tree():
				tap(parent, pos, 0.55 - 0.15 * i, db))
