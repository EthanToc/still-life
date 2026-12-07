extends SceneTree
## Dev only: checks the recorded sounds in res://audio/.
##   godot --headless --path . --script res://tools/sound_check.gd
## - every sound the game asks for by name finds its recorded layers
## - the loops (tick, knock, ambience) load as loops of the synth's length
## - the chase/grab voice swaps its synth for the recordings
## - every file in res://audio/ has a row in docs/audio_sources.md
## Exits 1 on any problem.

const CREATURE := ["growl", "call", "shriek", "grab", "cracks", "tear", "scream", "breath", "snuffle",
	"click", "hiss", "step", "run", "drag", "nails", "creak", "shift"]
const HOUSE := ["cloth", "door", "bang"]
const LOOPS := {"tick": 2.0, "knock": 3.0, "ambience": 16.0}

var bad := 0


func _initialize() -> void:
	for n in CREATURE:
		_layers(n, "creature")
	for n in HOUSE:
		_layers(n, "house")
	for n in LOOPS:
		var w = Sfx.recorded_loop(n, null)
		if not (w is AudioStreamWAV) or w.loop_mode != AudioStreamWAV.LOOP_FORWARD:
			_fail("loop %s did not load as a loop" % n)
		elif absf(w.get_length() - LOOPS[n]) > 0.02:
			_fail("loop %s is %.2f s, wants %.2f s" % [n, w.get_length(), LOOPS[n]])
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
	for dir in ["creature", "house"]:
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
