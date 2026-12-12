class_name Ambience
extends Node
## The world's background sound (recordings in res://audio/ambience/, see
## docs/audio_sources.md). Two night beds that crossfade as you go in and out:
## the house (fridge hum, room tone, wind against the walls) and the farm
## (insects, wind in the trees). Now and then something small and far off:
## inside, the house settling, a pipe knocking, a branch at a window; outside,
## a dog a long way off, an owl, loose tin. Set `raining` and the rain comes in
## (on the roof and windows when you're inside), with thunder.
## The house bed's fridge and wiring hum only belongs where the lights are on:
## in a dark room (or once the power's cut) it is filtered out of the bed and
## only the room tone and the wind are left. Set `lit` to say whether the room
## you're in has a light on.
## Without the recordings it stays silent: the synth drone carries the house.

const FADE := 1.5          # seconds to cross from one bed to the other
const GAP := Vector2(7.0, 20.0)       # seconds between distant one-shots
const THUNDER_GAP := Vector2(18.0, 45.0)
const HUM_FADE := 1.2      # seconds for the hum to come or go
const HUM_CUT := 380.0     # high-pass (Hz) on the house bed in the dark: the hum's gone
const BUS := "AmbienceHouse"
const FARM_BUS := "AmbienceFarm"
const FARM_DB := -11.0     # the crickets and wind outside sit this far under the recording's own level
const FARM_CUT_IN := 450.0 # low-pass (Hz) on the farm bed once you're indoors: through the walls it's a rumble

var player: Node3D
var outdoors: Callable = func() -> bool: return false
var lit: Callable = func() -> bool: return true
var raining := false
var auto_thunder := true   # Rain turns this off and plays thunder after its own lightning

var _beds := {}           # name -> AudioStreamPlayer
var _shots := {}          # name -> AudioStream (randomizer)
var _one: AudioStreamPlayer3D
var _thunder: AudioStreamPlayer
var _out := 0.0           # 0 inside .. 1 outside
var _wet := 0.0           # 0 dry .. 1 raining
var _shot_t := 5.0
var _thunder_t := 10.0
var _hum := 1.0           # 0 dark room .. 1 lit room
var _hp: AudioEffectHighPassFilter
var _lp_farm: AudioEffectLowPassFilter


func _house_bus() -> String:
	var i := AudioServer.get_bus_index(BUS)
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, BUS)
		AudioServer.set_bus_send(i, "Ambience" if AudioServer.get_bus_index("Ambience") >= 0 else "Master")
	if AudioServer.get_bus_effect_count(i) == 0:
		AudioServer.add_bus_effect(i, AudioEffectHighPassFilter.new())
	_hp = AudioServer.get_bus_effect(i, 0)
	return BUS


## The farm bed (crickets, wind in the trees) gets its own bus with a low-pass
## that closes as you go indoors, so through the walls it is only a faint rumble.
func _farm_bus() -> String:
	var i := AudioServer.get_bus_index(FARM_BUS)
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, FARM_BUS)
		AudioServer.set_bus_send(i, "Ambience" if AudioServer.get_bus_index("Ambience") >= 0 else "Master")
	if AudioServer.get_bus_effect_count(i) == 0:
		AudioServer.add_bus_effect(i, AudioEffectLowPassFilter.new())
	_lp_farm = AudioServer.get_bus_effect(i, 0)
	return FARM_BUS


func setup(p: Node3D, is_outdoors: Callable = Callable(), is_lit: Callable = Callable()) -> void:
	player = p
	if is_outdoors.is_valid():
		outdoors = is_outdoors
	if is_lit.is_valid():
		lit = is_lit
	for b in ["house", "farm", "rain", "rain_in"]:
		var s: AudioStream = Sfx.recorded_loop(b, null, "ambience")
		if s == null:
			continue
		var a := AudioStreamPlayer.new()
		a.stream = s
		a.volume_db = -80.0
		a.bus = &"Ambience" if AudioServer.get_bus_index("Ambience") >= 0 else &"Master"
		if b == "house":
			a.bus = _house_bus()
		elif b == "farm":
			a.bus = _farm_bus()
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
	_thunder = AudioStreamPlayer.new()
	if AudioServer.get_bus_index("Ambience") >= 0:
		_one.bus = &"Ambience"
		_thunder.bus = &"Ambience"
	add_child(_one)
	add_child(_thunder)
	_out = 1.0 if outdoors.call() else 0.0
	_hum = 1.0 if lit.call() else 0.0
	_set_hum()
	_set_farm()


func _process(delta: float) -> void:
	if player == null:
		return
	_out = move_toward(_out, 1.0 if outdoors.call() else 0.0, delta / FADE)
	_wet = move_toward(_wet, 1.0 if raining else 0.0, delta / 4.0)
	_hum = move_toward(_hum, 1.0 if lit.call() else 0.0, delta / HUM_FADE)
	_set_hum()
	_set_farm()
	_bed("house", 1.0 - _out)
	# squared: the crickets are gone well before you've shut the door behind you
	_bed("farm", _out * _out * (1.0 - _wet * 0.6) * db_to_linear(FARM_DB))
	_bed("rain", _out * _wet)
	_bed("rain_in", (1.0 - _out) * _wet)
	_shot_t -= delta
	if _shot_t <= 0.0:
		_shot_t = randf_range(GAP.x, GAP.y)
		_distant()
	if auto_thunder and _wet > 0.5 and _shots.has("thunder"):
		_thunder_t -= delta
		if _thunder_t <= 0.0:
			_thunder_t = randf_range(THUNDER_GAP.x, THUNDER_GAP.y)
			_thunder.stream = _shots.thunder
			# muffled by the walls when you're in
			_thunder.volume_db = lerpf(-8.0, 0.0, _out) + randf_range(-3.0, 1.0)
			_thunder.play()


## The hum fades by sliding the house bed's high-pass up past it; _bed takes
## a touch of level off too, since the fridge was part of what you heard.
func _set_hum() -> void:
	if _hp == null:
		return
	_hp.cutoff_hz = lerpf(HUM_CUT, 10.0, _hum)


func _set_farm() -> void:
	if _lp_farm == null:
		return
	_lp_farm.cutoff_hz = lerpf(FARM_CUT_IN, 20000.0, _out * _out)


func _bed(n: String, k: float) -> void:
	if not _beds.has(n):
		return
	if n == "house":
		k *= lerpf(0.35, 1.0, _hum)   # dark: only faint room tone, no static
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
