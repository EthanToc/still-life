class_name Ambience
extends Node
## The world's background sound (recordings in res://audio/ambience/, see
## docs/audio_sources.md). Two night beds that crossfade as you go in and out:
## the house (fridge hum, room tone, wind against the walls) and the farm
## (insects, wind in the trees). Now and then something small and far off:
## inside, the house settling, a pipe knocking, a branch at a window; outside,
## a dog a long way off, an owl, loose tin. Set `raining` and the rain comes in
## (on the roof and windows when you're inside), with thunder.
## Without the recordings it stays silent: the synth drone carries the house.

const FADE := 1.5          # seconds to cross from one bed to the other
const GAP := Vector2(7.0, 20.0)       # seconds between distant one-shots
const THUNDER_GAP := Vector2(18.0, 45.0)

var player: Node3D
var outdoors: Callable = func() -> bool: return false
var raining := false

var _beds := {}           # name -> AudioStreamPlayer
var _shots := {}          # name -> AudioStream (randomizer)
var _one: AudioStreamPlayer3D
var _thunder: AudioStreamPlayer
var _out := 0.0           # 0 inside .. 1 outside
var _wet := 0.0           # 0 dry .. 1 raining
var _shot_t := 5.0
var _thunder_t := 10.0


func setup(p: Node3D, is_outdoors: Callable = Callable()) -> void:
	player = p
	if is_outdoors.is_valid():
		outdoors = is_outdoors
	for b in ["house", "farm", "rain", "rain_in"]:
		var s: AudioStream = Sfx.recorded_loop(b, null, "ambience")
		if s == null:
			continue
		var a := AudioStreamPlayer.new()
		a.stream = s
		a.volume_db = -80.0
		add_child(a)
		a.play(randf() * s.get_length())
		_beds[b] = a
	for n in ["settle", "pipes", "tap", "dog", "owl", "tin", "thunder"]:
		var r = Sfx.recorded(n, null, "ambience")
		if r != null:
			_shots[n] = r
	_one = AudioStreamPlayer3D.new()
	_one.unit_size = 6.0
	_one.max_db = 0.0
	add_child(_one)
	_thunder = AudioStreamPlayer.new()
	add_child(_thunder)
	_out = 1.0 if outdoors.call() else 0.0


func _process(delta: float) -> void:
	if player == null:
		return
	_out = move_toward(_out, 1.0 if outdoors.call() else 0.0, delta / FADE)
	_wet = move_toward(_wet, 1.0 if raining else 0.0, delta / 4.0)
	_bed("house", 1.0 - _out)
	_bed("farm", _out * (1.0 - _wet * 0.6))
	_bed("rain", _out * _wet)
	_bed("rain_in", (1.0 - _out) * _wet)
	_shot_t -= delta
	if _shot_t <= 0.0:
		_shot_t = randf_range(GAP.x, GAP.y)
		_distant()
	if _wet > 0.5 and _shots.has("thunder"):
		_thunder_t -= delta
		if _thunder_t <= 0.0:
			_thunder_t = randf_range(THUNDER_GAP.x, THUNDER_GAP.y)
			_thunder.stream = _shots.thunder
			# muffled by the walls when you're in
			_thunder.volume_db = lerpf(-8.0, 0.0, _out) + randf_range(-3.0, 1.0)
			_thunder.play()


func _bed(n: String, k: float) -> void:
	if not _beds.has(n):
		return
	_beds[n].volume_db = linear_to_db(maxf(k, 0.0001))


## Something small, somewhere you can't see: the house when you're in, the
## farm when you're out. Placed off to one side, never right on top of you.
func _distant() -> void:
	var pick: Array = ["dog", "owl", "tin"] if _out > 0.5 else ["settle", "settle", "pipes", "tap"]
	if _out > 0.5 and _wet > 0.5:
		pick = ["tin", "tin", "dog"]  # nothing sings in the rain
	pick = pick.filter(func(n): return _shots.has(n))
	if pick.is_empty():
		return
	var n: String = pick[randi() % pick.size()]
	var far := randf_range(14.0, 30.0) if _out > 0.5 else randf_range(3.0, 8.0)
	var ang := randf() * TAU
	_one.global_position = player.global_position + Vector3(cos(ang) * far, randf_range(0.5, 2.5), sin(ang) * far)
	_one.stream = _shots[n]
	_one.volume_db = -4.0 if _out > 0.5 else -8.0
	_one.play()
