extends SceneTree
## Dev only: checks the recorded sounds in res://audio/.
##   godot --headless --path . --script res://tools/sound_check.gd
## - every sound the game asks for by name finds its recorded layers
## - hand sounds (doors, drawers, pockets, barricades) load from audio/hands
## - the loops (tick, knock, ambience) load as loops of the synth's length
## - the chase/grab voice swaps its synth for the recordings
## - every file in res://audio/ has a row in docs/audio_sources.md
## Exits 1 on any problem.

const CREATURE := ["growl", "call", "shriek", "grab", "cracks", "tear", "scream", "breath", "snuffle",
	"click", "hiss", "step", "run", "drag", "nails", "creak", "shift"]
const HOUSE := ["cloth", "door", "bang"]
const PLAYER := ["step_wood", "step_grass", "step_dirt", "step_mud", "crawl", "gasp", "click", "flare", "fizz"]
const PLAYER_ONE := ["breath_in_1", "breath_in_2", "breath_in_3", "breath_out_1", "breath_out_2", "breath_out_3", "heart_1"]
const HANDS := ["latch", "slam", "bump", "thud", "clink", "shove"]
const HAND_LOOPS := {"creak_loop": 1.6, "slide_loop": 1.2, "rummage_loop": 1.4, "scrape_loop": 2.0}
const LIMB := ["joint", "pop", "skitter", "wood", "settle", "tap"]
const SHOTS := ["settle", "pipes", "tap", "dog", "owl", "tin", "thunder"]
## loops and the length the game's timing needs (s)
const LOOPS := {"house/tick": 2.0, "house/knock": 3.0, "house/ambience": 16.0, "house/ring": 3.0, "house/radio": 4.0,
	"house/kettle": 2.0, "house/alarm": 1.0, "house/dial": 1.0, "ambience/house": 20.0, "ambience/farm": 20.0,
	"ambience/rain": 20.0, "ambience/rain_in": 20.0}

var bad := 0


func _initialize() -> void:
	for n in CREATURE:
		_layers(n, "creature")
	for n in HOUSE:
		_layers(n, "house")
	for n in PLAYER:
		_layers(n, "player")
	for n in SHOTS:
		_layers(n, "ambience")
	for n in LIMB:
		if not (Sfx.creature_limb(n) is AudioStreamRandomizer):
			_fail("no recorded limb sounds for %s" % n)
	if Sfx.creature_limb("freeze") != null:
		_fail("freeze should be silence")
	for n in HANDS:
		_layers(n, "hands")
		if not (HandSfx.get_sound(n) is AudioStreamRandomizer):
			_fail("HandSfx %s still synth" % n)
	for n in HAND_LOOPS:
		var h = HandSfx.get_sound(n)
		if not (h is AudioStreamWAV) or h.loop_mode != AudioStreamWAV.LOOP_FORWARD or h.mix_rate == Sfx.RATE:
			_fail("HandSfx %s is not the recorded loop" % n)
		elif absf(h.get_length() - HAND_LOOPS[n]) > 0.02:
			_fail("HandSfx %s is %.2f s, wants %.2f s" % [n, h.get_length(), HAND_LOOPS[n]])
	for n in PLAYER_ONE:
		if Sfx.recorded_one(n, null) == null:
			_fail("no player/%s.wav" % n)
	for k in LOOPS:
		var w = Sfx.recorded_loop(k.get_file(), null, k.get_base_dir())
		if not (w is AudioStreamWAV) or w.loop_mode != AudioStreamWAV.LOOP_FORWARD:
			_fail("loop %s did not load as a loop" % k)
		elif absf(w.get_length() - LOOPS[k]) > 0.02:
			_fail("loop %s is %.2f s, wants %.2f s" % [k, w.get_length(), LOOPS[k]])
	var fx = load("res://scripts/chase_fx.gd").new()
	fx._synth()
	for k in fx.RECORDED:
		if not (fx.v[k] is AudioStreamRandomizer):
			_fail("chase voice %s still synth" % k)
	if not (fx.s_drag is AudioStreamRandomizer) or not (fx.s_step[0] is AudioStreamRandomizer) \
			or not (fx.s_bang[0] is AudioStreamRandomizer):
		_fail("chase steps / drag / bangs still synth")
	fx.free()
	var doc := FileAccess.get_file_as_string("res://docs/audio_sources.md")
	for k in ["house/hum", "house/drone", "house/generator", "creature/dread", "creature/bowed",
			"truck/crank", "truck/run", "truck/horn"]:
		if Sfx.recorded_loop(k.get_file(), null, k.get_base_dir()) == null:
			_fail("no recorded loop " + k)
	for dir in ["creature", "house", "player", "ambience", "hands", "truck"]:
		for f in DirAccess.get_files_at("res://audio/" + dir):
			if f.ends_with(".wav") or f.ends_with(".ogg"):
				if not ("audio/%s/%s" % [dir, f]) in doc:
					_fail("audio/%s/%s has no row in docs/audio_sources.md" % [dir, f])
	print("sound_check: ", "OK" if bad == 0 else "%d problems" % bad)
	quit(1 if bad else 0)


func _layers(n: String, folder: String) -> void:
	var r = Sfx.recorded(n, null, folder)
	if r == null:
		_fail("no recorded layers for %s/%s" % [folder, n])


func _fail(msg: String) -> void:
	bad += 1
	print("FAIL ", msg)
