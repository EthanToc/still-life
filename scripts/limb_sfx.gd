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
##   pitch   x0.85 (slow) .. x1.2 (6 rad/s and up): quick moves sound tighter
##   length  follows the duration (0.08 .. 3 s): a short move cuts the creak off
##           with a fade, a long one chains its sustained middle with
##           crossfades; pops play as recorded

## Volume range relative to the `db` you pass: subtle and creepy, not loud.
const DB_MIN := -32.0
const DB_MAX := -10.0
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
		return {"phase": ("joint" if phase == "auto" else phase), "db": 0.0, "pitch": 1.0, "length": 0.0}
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
	return {"phase": ph, "db": db, "pitch": lerpf(0.85, 1.2, fast), "length": length}


## Plays it at `pos` under `parent`; the 3D players free themselves.
## Length is made at playback, so it works however the recordings are imported:
## a move shorter than the recording cuts the creak off with a short fade, a
## longer one chains the recording's sustained middle with crossfades.
static func play(parent: Node, phase: String, pos: Vector3, db := -6.0, speed := -1.0, amount := -1.0, duration := -1.0, unit := 4.0) -> void:
	if parent == null or not parent.is_inside_tree() or phase == "freeze":
		return
	var p := plan(phase, speed, amount, duration)
	var r = Sfx.creature_limb(p.phase)
	if r == null or r.streams_count == 0:
		return
	var src: AudioStream = r.get_stream(randi() % r.streams_count)
	var pitch: float = p.pitch * randf_range(0.97, 1.03)
	var base: float = db + p.db
	var slen := src.get_length()
	var real := slen / pitch
	var target: float = p.length
	if target <= 0.0 or absf(target - real) < 0.12 * real:
		_spawn(parent, src, pos, base, pitch, unit, 0.0, slen, 0.0, 0.0)
	elif target < real:
		_spawn(parent, src, pos, base, pitch, unit, 0.0, target * pitch, 0.0, minf(0.06, target * 0.5))
	else:
		# sustained middle of the recording, chained with crossfades
		var a := slen * 0.25
		var b := slen * 0.9
		var xf := minf(0.04, (b - a) / pitch / 3.0)
		_spawn(parent, src, pos, base, pitch, unit, 0.0, b, 0.0, xf)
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
				if is_instance_valid(parent) and parent.is_inside_tree():
					_spawn(parent, src, pos, base, pitch, unit, from, play_real * pitch, xf, minf(fade_out, play_real * 0.5)))
			t += seg - xf


## One player: plays `from_s`.. for `src_s` seconds of the recording (source
## time), fading in/out over the given real seconds, then frees itself.
static func _spawn(parent: Node, src: AudioStream, pos: Vector3, db: float, pitch: float, unit: float, from_s: float, src_s: float, fade_in: float, fade_out: float) -> void:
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
