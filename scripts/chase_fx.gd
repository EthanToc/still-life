## Playtest mock of the chase "adrenaline" effects (sound + screen), so each
## one can be judged on its own before the real chase uses them. No AI: a
## fake pursuer follows your own path behind you and closes in.
##   F7        start a fake chase / press again to lose it (the release).
##             Stop running once it's close and it catches you: a sharp
##             shriek, a half-second lunge, then the grab (cut to black).
##   Shift+F7  fake HUNT: it prowls openly behind you, keeps its distance
##   Ctrl+F7   fake STALK: it creeps up behind you almost silently
##   F9        creature voice for the F3/F4 viewer creature: auto (follows
##             the form) / stalk / disguised / hunt / chase / off
##   F8   show or hide the toggle list; while it's up, keys 1-9, 0, -, =,
##        Backspace, \, [, ], ; and ' switch single effects on and off
## Its voice follows what it's doing: quiet when it's close and dangerous,
## loud only once you already know where it is.
## Everything here is placeholder synth audio made in code.
extends Node

const FX := [
	["steps", "1", "Its footsteps, from where it is, speeding up"],
	["breath", "2", "Your breathing gets ragged"],
	["heart", "3", "Heartbeat, faster the closer it is"],
	["ambience", "4", "House sound cuts out the moment it starts"],
	["drone", "5", "Low drone + scrape building underneath"],
	["bangs", "6", "Doors and furniture banging off it"],
	["release", "7", "Losing it: dead stop, then breathing settles"],
	["tear", "8", "Tape tracking tears"],
	["jitter", "9", "Slight sideways picture jitter"],
	["close", "0", "Dark edges closing in"],
	["torch", "-", "Torch beam shakes"],
	["stutter", "=", "Frame stutter when you look back at it"],
	["smear", "BKSP", "Smear on fast turns"],
	["body", "\\", "Show the creature behind you"],
	["v_stalk", "[", "Voice, stalking: rare wet click / joint pop / exhale, close only"],
	["v_disguise", "]", "Voice, disguised: one tiny tell right next to it"],
	["v_hunt", ";", "Voice, hunting: breath, snuffles, listening clicks, rib scrape"],
	["v_chase", "'", "Voice, chasing: roar on spotting, rasping, jaw clacks"],
	["grab_shriek", "/", "Sharp shriek just before it grabs you"],
]
const VOICE_MODES := ["auto", "stalk", "disguised", "hunt", "chase", "off"]
const KEYS := {KEY_1: "steps", KEY_2: "breath", KEY_3: "heart", KEY_4: "ambience",
	KEY_5: "drone", KEY_6: "bangs", KEY_7: "release", KEY_8: "tear", KEY_9: "jitter",
	KEY_0: "close", KEY_MINUS: "torch", KEY_EQUAL: "stutter", KEY_BACKSPACE: "smear",
	KEY_BACKSLASH: "body", KEY_BRACKETLEFT: "v_stalk", KEY_BRACKETRIGHT: "v_disguise",
	KEY_SEMICOLON: "v_hunt", KEY_APOSTROPHE: "v_chase", KEY_SLASH: "grab_shriek"}
const RATE := 22050
const FAR := 16.0
const NEAR := 2.2

var c          # the chapter
var p: Player
var boot       # the boot screen (holds the film material and the game viewport)
var on := {}
var armed := false
var state := "idle"   # idle / chase / lunge / grabbed / lost
var _slow_t := 0.0    # how long you've not been running while it's close
var _lunge_from := 0.0
var black: ColorRect
var mode := "chase"   # what the fake pursuer is doing: chase / hunt / stalk
var st := 0.0         # time in this state
var dist := FAR       # fake pursuer distance along your path
var level := 0.0      # how close it is, 0..1
var arousal := 0.0    # your body: up fast, settles slowly
var trail: Array = [] # where you've been, newest last
var _back0 := Vector3.BACK
var stalk_time := 25.0
var _trail_t := 0.0

var bus_world := -1
var bus_chase := -1
var ambience: AudioStreamPlayer
var step3d: AudioStreamPlayer3D
var drag3d: AudioStreamPlayer3D
var bang3d: AudioStreamPlayer3D
var breath: AudioStreamPlayer
var heart: AudioStreamPlayer
var drone: AudioStreamPlayer
var scrape: AudioStreamPlayer
var s_step: Array = []
var s_drag: AudioStream
var s_bang: Array = []
var s_in: Array = []
var s_out: Array = []
var s_heart: AudioStream
var _step_t := 0.0
var _step_i := 0
var _bang_t := 3.0
var _breath_t := 0.0
var _breath_in := true
var _heart_t := 0.0
var _world_db := 0.0
var _tear_t := 2.0
var _tear_left := 0.0
var _jit_left := 0
var _yaw_prev := 0.0
var _stutter_cd := 0.0
var _frozen := 0
var _smear := 0.0
var _drone_db := -80.0

var body: CreatureBody
var _spd := 0.0
var _last_spot := Vector3.INF
## The same body motion the real creature runs on (Mimic._animate_gait):
## springs, planted feet, hands on walls, ducking through doorways.
var motion: CreatureMotion

var viewer          # the F3/F4 creature viewer, if it's in the scene
var voice_pick := 0 # index into VOICE_MODES for the viewer creature
var voice: AudioStreamPlayer3D    # its breathing
var voice2: AudioStreamPlayer3D   # one-off noises
var v := {}                       # voice samples by name
## Voice samples that take recorded layers: v key -> file name in res://audio/creature/
const RECORDED := {"grab": "grab", "shriek": "shriek", "cracks": "cracks", "tear": "tear", "scream": "scream",
	"hunt_in": "breath", "hunt_out": "breath", "snuffle": "snuffle", "click": "click", "ribs": "nails",
	"creak": "creak", "pop": "pop", "exhale": "exhale", "held": "held", "rev_short": "rev_short",
	"rev_long": "rev_long", "sub": "sub", "cluster": "cluster", "cluster_low": "cluster_low",
	"whisper": "whisper", "rasp_in": "rasp_in", "rasp_out": "rasp_out", "jaw": "jaw", "listen": "click"}
var _voice_was := ""
var _vt := 1.0
var _vt2 := 2.0
var _vin := true

var panel: CanvasLayer
var panel_label: Label
var demo := false
var voice_demo := false
var grab_demo := false
var demo_t := 0.0
var demo_out := ""


func _ready() -> void:
	c = get_parent()
	p = c.player
	process_priority = 50   # after the player, so the torch shake sits on top
	boot = get_tree().current_scene
	if boot == null or not ("mat" in boot):
		boot = null
	for f in FX:
		on[f[0]] = true
	_yaw_prev = p.yaw
	for n in c.get_children():
		if n.get_script() == load("res://scripts/creature_viewer.gd"):
			viewer = n
	for a in OS.get_cmdline_user_args():
		if a == "--chasedemo":
			demo = true
		elif a.begins_with("--voicewavs="):
			_synth()
			var dir := a.substr(12)
			DirAccess.make_dir_recursive_absolute(dir)
			for k in v:
				if v[k] is AudioStreamWAV:
					v[k].save_to_wav(dir.path_join(k + ".wav"))
			get_tree().quit()
		elif a == "--grabdemo":
			demo = true
			grab_demo = true
		elif a == "--voicedemo":
			demo = true
			voice_demo = true
			stalk_time = 9.0
		elif a.begins_with("--out="):
			demo_out = a.substr(6)
	if demo:
		_arm()


# ------------------------------------------------------------ setup

func _arm() -> void:
	if armed:
		return
	armed = true
	bus_world = _make_bus("ChaseWorld")
	bus_chase = _make_bus("ChaseFx")
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = 700.0
	AudioServer.add_bus_effect(bus_world, lp)
	AudioServer.set_bus_effect_enabled(bus_world, 0, false)
	# the scares stack many loud layers: keep them from clipping
	if AudioServer.get_bus_effect_count(bus_chase) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -0.5
		AudioServer.add_bus_effect(bus_chase, lim)
	# every game sound already playing or made later goes through the world
	# bus, so the chase can silence the house without silencing itself
	_route(get_tree().root)
	get_tree().node_added.connect(_on_node_added)
	_synth()
	_slow_t = 0.0
	ambience = _player2d(Sfx.recorded_loop("ambience", _ambience_bed()), "ChaseWorld", -14.0)
	ambience.play()
	breath = _player2d(null, "ChaseFx", -8.0)
	heart = _player2d(null, "ChaseFx", -30.0)
	drone = _player2d(Sfx.recorded_loop("dread", _drone_loop(), "creature"), "ChaseFx", -80.0)
	scrape = _player2d(Sfx.recorded_loop("bowed", _scrape_loop(), "creature"), "ChaseFx", -80.0)
	step3d = _player3d()
	drag3d = _player3d()
	bang3d = _player3d()
	bang3d.unit_size = 9.0
	voice = _player3d()
	voice2 = _player3d()
	body = CreatureBody.new()
	body.visible = false
	c.world.add_child(body)
	body.set_skin({})
	motion = CreatureMotion.new(body)
	for m in body.all_mats():
		m.set_shader_parameter("flesh_cut", -10.0)


func _make_bus(n: String) -> int:
	var i := AudioServer.get_bus_index(n)
	if i >= 0:
		return i
	AudioServer.add_bus()
	i = AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, n)
	AudioServer.set_bus_send(i, GameSettings.parent_bus())
	return i


func _route_id(id: int) -> void:
	var n := instance_from_id(id) as Node
	if n != null and is_instance_valid(n):
		_route(n)


func _route(n: Node) -> void:
	if _is_mine(n):
		return
	if (n is AudioStreamPlayer or n is AudioStreamPlayer3D or n is AudioStreamPlayer2D) and n.bus in [&"Master", &"Effects"]:
		n.bus = &"ChaseWorld"
	for ch in n.get_children():
		_route(ch)


func _on_node_added(n: Node) -> void:
	if n is AudioStreamPlayer or n is AudioStreamPlayer3D or n is AudioStreamPlayer2D:
		_route_id.call_deferred(n.get_instance_id())   # by id: the node may be freed before the deferred call


func _is_mine(n: Node) -> bool:
	return n == self or is_ancestor_of(n)


func _player2d(s: AudioStream, b: String, db: float) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	a.stream = s
	a.bus = b
	a.volume_db = db
	add_child(a)
	return a


func _player3d() -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.bus = &"ChaseFx"
	a.unit_size = 5.0
	a.max_db = 4.0
	a.attenuation_filter_cutoff_hz = 2500.0
	a.attenuation_filter_db = -18.0
	add_child(a)
	return a


# ------------------------------------------------------------ input

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_F7:
		_arm()
		if state in ["lunge", "grabbed"]:
			return
		if state == "chase":
			_lose()
		else:
			_start("stalk" if event.ctrl_pressed else ("hunt" if event.shift_pressed else "chase"))
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_F9:
		_arm()
		voice_pick = (voice_pick + 1) % VOICE_MODES.size()
		c.ui.say("Creature voice: " + VOICE_MODES[voice_pick], 1.5)
		if panel != null and panel.visible:
			_refresh_panel()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_F8:
		_arm()
		_toggle_panel()
		get_viewport().set_input_as_handled()
	elif panel != null and panel.visible and KEYS.has(event.keycode):
		var k: String = KEYS[event.keycode]
		on[k] = not on[k]
		_refresh_panel()
		get_viewport().set_input_as_handled()


func _start(m := "chase") -> void:
	mode = m
	state = "chase"
	_back0 = -p.forward()
	_back0.y = 0.0
	_back0 = _back0.normalized()
	st = 0.0
	dist = FAR if mode == "chase" else (13.0 if mode == "hunt" else 12.0)
	trail.clear()
	_trail_t = 0.0
	_step_t = 0.0
	_bang_t = randf_range(2.0, 4.0)
	_tear_t = randf_range(0.6, 1.4)
	# the house goes quiet first: that's how you know
	if on.ambience and mode == "chase":
		_world_db = -42.0
		AudioServer.set_bus_effect_enabled(bus_world, 0, true)


## How far it really is from you (straight line, not along your trail).
func _reach() -> float:
	var at: Vector3 = _behind(dist)[0]
	return Vector2(at.x - p.global_position.x, at.z - p.global_position.z).length()


## Is it in front of you (within ~70 degrees of where you're looking)?
func _in_front() -> bool:
	var to: Vector3 = _behind(dist)[0] - p.global_position
	to.y = 0.0
	var f := p.forward()
	f.y = 0.0
	return to.length() > 0.01 and to.normalized().dot(f.normalized()) > 0.35


func _lunge() -> void:
	var grab = null
	for n in c.get_children():
		if n.get_script() == load("res://scripts/grab_scare.gd"):
			grab = n
	if grab != null and grab.kind == "":
		# the real grab: yanked round to its face (it plays its own shriek)
		state = "grabbed"
		st = 0.0
		for a in [step3d, drag3d, bang3d, voice, voice2]:
			a.stop()
		_drone_db = -80.0
		drone.volume_db = -80.0
		scrape.volume_db = -80.0
		body.visible = false
		grab.play("chase_front" if _in_front() else "chase", _grab_done)
		return
	state = "lunge"
	st = 0.0
	_lunge_from = dist
	if on.grab_shriek:
		_one(voice2, v.grab, 6.0, 30.0, 6.0)


func _grab_done() -> void:
	state = "idle"
	arousal = 0.0
	_world_db = 0.0
	AudioServer.set_bus_effect_enabled(bus_world, 0, false)


## Caught: everything cuts to black and silence (stand-in for the death).
func _grabbed() -> void:
	state = "grabbed"
	st = 0.0
	if black == null:
		var layer := CanvasLayer.new()
		layer.layer = 80
		c.add_child(layer)
		black = ColorRect.new()
		black.set_anchors_preset(Control.PRESET_FULL_RECT)
		black.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(black)
	black.color = Color(0, 0, 0, 1)
	black.visible = true
	p.enabled = false
	for a in [step3d, drag3d, bang3d, voice, voice2, breath, heart]:
		a.stop()
	_drone_db = -80.0
	drone.volume_db = -80.0
	scrape.volume_db = -80.0
	_world_db = -80.0
	arousal = 0.0
	body.visible = false


func _lose() -> void:
	state = "lost"
	st = 0.0
	if on.release:
		# everything stops dead; only you are left
		_drone_db = -80.0
		drone.volume_db = -80.0
		scrape.volume_db = -80.0
	body.visible = false


# ------------------------------------------------------------ per frame

func _process(delta: float) -> void:
	if demo:
		_demo(delta)
	if not armed:
		return
	st += delta
	_track(delta)
	var running := p.noise() >= 2.0
	match (state + ":" + mode) if state == "chase" else state:
		"chase:hunt":
			# prowling openly: it keeps 6-11 m behind, drifting in and out
			var target := 8.5 + sin(st * 0.35) * 2.5
			dist = move_toward(dist, target, delta * 1.2)
			level = clampf((FAR - dist) / (FAR - NEAR), 0.0, 1.0) * 0.4
			arousal = move_toward(arousal, 0.35, delta * 0.15)
		"chase:stalk":
			# creeping: closes from 12 m to arm's length over ~25 s, and you
			# hear almost nothing (your body doesn't know yet)
			dist = move_toward(dist, lerpf(12.0, 1.3, clampf(st / stalk_time, 0.0, 1.0)), delta * 1.0)
			level = 0.0
			arousal = move_toward(arousal, 0.0, delta * 0.3)
		"chase:chase":
			# it closes in over ~7 s, then surges and drops back a little
			var ramp := clampf(st / 7.0, 0.0, 1.0)
			var target := lerpf(FAR, NEAR, ramp) + (sin(st * 0.9) * 0.5 + 0.5) * 2.2 * ramp
			if running:
				target += 0.8
			# stop running while it's on you and it catches up
			if ramp >= 1.0 and not running:
				_slow_t += delta
			else:
				_slow_t = maxf(_slow_t - delta * 2.0, 0.0)
			if _slow_t > 0.6:
				target = 0.0
			dist = move_toward(dist, target, delta * 4.0)
			level = clampf((FAR - dist) / (FAR - NEAR), 0.0, 1.0)
			arousal = move_toward(arousal, maxf(level, 0.35), delta * 0.6)
			# grabbing range is real distance, whichever side it's on: if you
			# turn and run back at it, it doesn't wait to get round behind you
			if dist < 1.6 or _reach() < 1.6:
				_lunge()
		"lunge":
			# half a second: it lunges the last metre and a half
			dist = lerpf(_lunge_from, 0.35, clampf(st / 0.5, 0.0, 1.0))
			level = 1.0
			arousal = 1.0
			if st >= 0.5:
				_grabbed()
		"grabbed":
			level = 0.0
			arousal = 0.0
			if black == null:
				pass
			elif st > 2.2:
				black.color.a = clampf(1.0 - (st - 2.2) / 0.8, 0.0, 1.0)
			if st > 3.0 and black != null:
				black.visible = false
				p.enabled = true
				state = "idle"
				arousal = 0.0
				_world_db = 0.0
				AudioServer.set_bus_effect_enabled(bus_world, 0, false)
		"lost":
			level = 0.0
			var settle := 0.06 if on.release else 0.5
			if on.release and st < 1.6:
				settle = 0.0   # a held moment of nothing
			arousal = move_toward(arousal, 0.0, delta * settle)
			if st > (2.0 if on.release else 0.0):
				_world_db = 0.0
				AudioServer.set_bus_effect_enabled(bus_world, 0, false)
			if arousal <= 0.0 and st > 4.0:
				state = "idle"
		_:
			level = 0.0
			arousal = move_toward(arousal, 0.0, delta * 0.3)
	if running and state != "idle":
		arousal = minf(arousal + delta * 0.05, 1.0)
	_audio(delta)
	_voice(delta)
	_screen(delta)
	_creature(delta)
	if panel != null and panel.visible:
		_refresh_panel()


## Remember where you've been, so the pursuer follows your path round corners.
func _track(delta: float) -> void:
	if state != "chase":
		return
	_trail_t -= delta
	var here := p.global_position
	if trail.is_empty() or _trail_t <= 0.0:
		_trail_t = 0.1
		if trail.is_empty() or here.distance_to(trail[-1]) > 0.15:
			trail.append(here)
		if trail.size() > 400:
			trail.pop_front()


## A point d metres back along your trail (or straight behind you when the
## trail is still short), and the way it's heading.
func _behind(d: float) -> Array:
	var cur := p.global_position
	var left := d
	for i in range(trail.size() - 1, -1, -1):
		var q: Vector3 = trail[i]
		var seg := cur.distance_to(q)
		if seg >= left:
			var at := cur.lerp(q, left / maxf(seg, 0.001))
			return [at, (cur - q).normalized()]
		left -= seg
		cur = q
	var back := _back0
	if trail.size() > 1:
		back = (trail[0] - trail[1])
		back.y = 0.0
	back = back.normalized() if back.length() > 0.01 else Vector3.BACK
	return [cur + back * left, -back]


func _audio(delta: float) -> void:
	var chasing := (state == "chase" and mode == "chase") or state == "lunge"
	var hunting := state == "chase" and mode == "hunt"
	var spot: Array = _behind(dist)
	var at: Vector3 = spot[0] + Vector3(0, 0.3, 0)
	step3d.global_position = at
	drag3d.global_position = at
	bang3d.global_position = at + Vector3(0, 0.8, 0)

	# house ambience (and every other game sound) cut or back
	var wdb := _world_db if on.ambience else 0.0
	var cur := AudioServer.get_bus_volume_db(bus_world)
	var speed := 400.0 if wdb < cur else 7.0   # cut instantly, return slowly
	AudioServer.set_bus_volume_db(bus_world, move_toward(cur, wdb, delta * speed))
	if not on.ambience:
		AudioServer.set_bus_effect_enabled(bus_world, 0, false)

	# its footsteps: heavy, uneven (long-short), faster the closer it is.
	# Hunting: a slow, careful walk, soft and only near (Ethan: it's looking
	# for you, only loud when it runs). Stalking: none.
	if (chasing or hunting) and on.steps:
		_step_t -= delta
		if _step_t <= 0.0:
			_step_i += 1
			var base := lerpf(0.78, 0.3, level) if chasing else 1.2
			_step_t = base * (1.25 if _step_i % 2 == 0 else 0.75) * randf_range(0.9, 1.12)
			step3d.stream = s_step[randi() % s_step.size()]
			step3d.pitch_scale = randf_range(0.82, 1.0) if chasing else randf_range(1.05, 1.2)
			step3d.volume_db = lerpf(-4.0, 6.0, level) if chasing else -22.0
			step3d.play()
			if chasing and _step_i % 2 == 1 and randf() < 0.7:
				drag3d.stream = s_drag
				drag3d.pitch_scale = randf_range(0.85, 1.1)
				drag3d.volume_db = lerpf(-8.0, 2.0, level)
				drag3d.play()

	# doors and furniture knocked about as it barges through
	if chasing and on.bangs and level > 0.25:
		_bang_t -= delta
		if _bang_t <= 0.0:
			_bang_t = randf_range(2.5, 5.5) * lerpf(1.3, 0.7, level)
			bang3d.stream = s_bang[randi() % s_bang.size()]
			bang3d.pitch_scale = randf_range(0.85, 1.1)
			bang3d.volume_db = 2.0
			bang3d.play()

	# your breathing: rate and loudness follow your body, not the monster
	if on.breath and arousal > 0.05:
		_breath_t -= delta
		if _breath_t <= 0.0:
			var period := lerpf(2.4, 0.55, arousal)
			var pick: Array = s_in if _breath_in else s_out
			var idx := clampi(int(arousal * pick.size() + randf() * 0.6), 0, pick.size() - 1)
			breath.stream = pick[idx]
			breath.pitch_scale = lerpf(0.95, 1.12, arousal) * randf_range(0.95, 1.05)
			breath.volume_db = lerpf(-22.0, -5.0, arousal)
			breath.play()
			# ragged: uneven gaps, the odd catch
			_breath_t = period * (0.42 if _breath_in else 0.58) * randf_range(0.8, 1.25)
			if arousal > 0.6 and randf() < 0.15:
				_breath_t *= 0.4
			_breath_in = not _breath_in

	# heartbeat: faster and louder the closer it is
	if on.heart and arousal > 0.05:
		_heart_t -= delta
		if _heart_t <= 0.0:
			var bpm := lerpf(72.0, 158.0, maxf(level, arousal * 0.8))
			_heart_t = 60.0 / bpm
			heart.stream = s_heart
			heart.volume_db = lerpf(-26.0, -3.0, maxf(level, arousal * 0.7))
			heart.play()

	# the drone builds underneath (no music)
	var want := -80.0
	if chasing and on.drone:
		want = lerpf(-24.0, -4.0, level)
	if state == "lost" and not on.release:
		want = -80.0
		_drone_db = move_toward(_drone_db, want, delta * 25.0)
	elif state == "lost":
		_drone_db = -80.0
	else:
		_drone_db = move_toward(_drone_db, want, delta * 30.0)
	if on.drone or state != "chase":
		if _drone_db > -79.0 and not drone.playing:
			drone.play()
			scrape.play()
		drone.volume_db = _drone_db
		scrape.volume_db = _drone_db - 6.0 + level * 4.0
		drone.pitch_scale = lerpf(0.85, 1.08, level)
		scrape.pitch_scale = lerpf(0.8, 1.3, level)
	else:
		drone.volume_db = -80.0
		scrape.volume_db = -80.0
	if _drone_db <= -79.0 and drone.playing:
		drone.stop()
		scrape.stop()


func _screen(delta: float) -> void:
	var m: ShaderMaterial = boot.mat if boot != null else null
	var lv := level
	# tape tracking tears: brief, more often and bigger the closer it is
	var tear := 0.0
	var chasing := (state == "chase" and mode == "chase") or state == "lunge"
	if chasing and on.tear and lv > 0.1:
		_tear_t -= delta
		if _tear_left > 0.0:
			_tear_left -= delta
			tear = lerpf(3.0, 12.0, lv)
		elif _tear_t <= 0.0:
			_tear_t = lerpf(3.5, 0.7, lv) * randf_range(0.6, 1.4)
			_tear_left = randf_range(0.08, 0.3)
			if m:
				m.set_shader_parameter("tear_y", randf_range(0.1, 0.95))
				m.set_shader_parameter("tear_h", randf_range(0.04, 0.16))
	else:
		_tear_left = 0.0
	# jitter: the whole picture hops a game pixel for a frame or two
	var jit := 0.0
	if chasing and on.jitter:
		if _jit_left > 0:
			_jit_left -= 1
			jit = 1.0
		elif randf() < delta * lerpf(0.5, 6.0, lv):
			_jit_left = randi_range(1, 3)
			jit = 1.0 if randf() < 0.5 else -1.0
		if jit != 0.0:
			jit = signf(jit) * (2.0 if lv > 0.8 and randf() < 0.3 else 1.0)
	# closing in
	var close := 0.0
	if on.close:
		close = maxf(lv, arousal * 0.35) if state != "idle" else arousal * 0.35
	# turns: smear and look-back stutter
	var dyaw := angle_difference(_yaw_prev, p.yaw)
	_yaw_prev = p.yaw
	var rate := dyaw / maxf(delta, 0.001)
	var sm := 0.0
	if on.smear and state != "idle" and absf(rate) > 2.5:
		sm = clampf(rate * 0.9, -6.0, 6.0) * maxf(arousal, 0.4)
	_smear = lerpf(_smear, sm, minf(delta * 20.0, 1.0))
	_stutter_cd = maxf(_stutter_cd - delta, 0.0)
	if _frozen > 0:
		_frozen -= 1
		if _frozen == 0 and boot != null:
			boot.sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	elif chasing and on.stutter and absf(rate) > 4.0 and _stutter_cd <= 0.0 and lv > 0.25:
		# only when the turn brings it into view
		var to: Vector3 = _behind(dist)[0] - p.global_position
		to.y = 0.0
		var f := p.forward()
		f.y = 0.0
		if to.normalized().dot(f.normalized()) > 0.5 and boot != null:
			_frozen = 3
			_stutter_cd = 1.2
			boot.sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if m:
		m.set_shader_parameter("tear_amt", tear)
		m.set_shader_parameter("jitter_px", jit)
		m.set_shader_parameter("close_in", close)
		m.set_shader_parameter("smear", _smear if absf(_smear) > 0.5 else 0.0)
	# the torch shakes in your hand, worse when you run
	p.torch_shake = Basis()
	if on.torch and state != "idle" and arousal > 0.05:
		var a := (0.012 + 0.03 * lv) * (1.8 if p.noise() >= 2.0 else 1.0) * maxf(arousal, lv)
		var t := Time.get_ticks_msec() * 0.001
		var rx := (sin(t * 23.0) * 0.6 + sin(t * 37.0 + 1.3) * 0.4) * a
		var ry := (sin(t * 19.0 + 0.7) * 0.6 + sin(t * 31.0) * 0.4) * a
		# the hand carries it: FpArms turns the beam by this
		p.torch_shake = Basis.from_euler(Vector3(rx, ry, 0.0))


func _creature(delta: float) -> void:
	if not (state in ["chase", "lunge"] and on.body):
		if body.visible:
			motion.snap(Poses.stand())   # next time it appears, it starts fresh
			_last_spot = Vector3.INF
		body.visible = false
		return
	var spot: Array = _behind(dist)
	body.visible = true
	var at: Vector3 = spot[0]
	at.y = p.global_position.y - 0.05
	body.global_position = at
	var h: Vector3 = spot[1]
	if h.length() > 0.01:
		body.rotation.y = atan2(h.x, h.z)
	var l := Poses.life(st)
	# the game's own gait (CreatureMotion.walk_pose: the stride and forward
	# lean for its speed) through the creature's springs, as Mimic runs.
	# Here it rides your trail and closes the gap, so it can move faster than
	# planted feet can step: the gait clock runs off how fast it's really
	# going instead, so the legs always keep up with the ground.
	var moved: float = (spot[0] - _last_spot).length() / maxf(delta, 0.001) if _last_spot != Vector3.INF else 0.0
	_last_spot = spot[0]
	var want := 1.2 if mode == "hunt" else (0.7 if mode == "stalk" else Mimic.CHASE_SPEED + level * 1.5)
	_spd = lerpf(_spd, clampf(maxf(moved, want * 0.6), 0.0, 7.0), minf(delta * 4.0, 1.0))
	var stride := CreatureMotion.stride_for(_spd)
	motion.phase += delta * _spd / (stride * 4.0) * TAU * Poses.hitch(motion.phase)
	var look: float = l.x * (1.0 if mode == "hunt" else 0.4)
	motion.drive(delta, motion.walk_pose(_spd, look, l.y), 0.0, CreatureMotion.GAIT)


# ------------------------------------------------------------ its voice

## What its voice should be doing now, and where it is: the fake pursuer
## while one is running, otherwise the F3/F4 viewer creature.
func _voice_mode() -> Array:
	if state in ["lunge", "grabbed"]:
		return ["grab", _behind(dist)[0]]
	if state == "chase":
		return [mode, _behind(dist)[0]]
	if viewer != null and viewer.body != null:
		var vm: String = VOICE_MODES[voice_pick]
		if vm == "auto":
			var form: String = viewer.FORMS[viewer.i]
			match form:
				"standing", "walking": vm = "stalk"
				"listening": vm = "hunt"
				"rearing": vm = "chase"
				_: vm = "disguised"
		if vm == "off":
			vm = ""
		return [vm, viewer.body.global_position]
	return ["", Vector3.ZERO]


func _one(a: AudioStreamPlayer3D, s: AudioStream, unit: float, maxd: float, db: float) -> void:
	a.stream = s
	a.unit_size = unit
	a.max_distance = maxd
	a.volume_db = db
	a.pitch_scale = randf_range(0.94, 1.06)
	a.play()


func _voice(delta: float) -> void:
	var r := _voice_mode()
	var vm: String = r[0]
	var at: Vector3 = r[1] + Vector3(0, 1.6, 0)
	voice.global_position = at
	voice2.global_position = at
	if vm != _voice_was:
		_voice_was = vm
		voice.stop()
		if vm != "grab":
			voice2.stop()
		_vt = randf_range(0.4, 1.2)
		_vt2 = randf_range(1.0, 2.5)
		if vm == "chase" and on.v_chase:
			# it has seen you: a strained shriek, once
			_one(voice2, v.shriek, 8.0, 40.0, 4.0)
			_vt2 = 1.6
			_vt = 1.0
	if vm == "" or vm == "grab":
		return
	var near := p.global_position.distance_to(r[1])
	_vt -= delta
	_vt2 -= delta
	match vm:
		"stalk":
			# rare small mistakes, audible only within a few metres
			if on.v_stalk and _vt <= 0.0:
				_vt = randf_range(3.5, 8.0)
				var pick: Array = [v.click, v.click, v.pop, v.exhale]
				_one(voice2, pick[randi() % pick.size()], 0.8, 5.0, -2.0)
		"disguised":
			# silent, unless you are right up against it
			if on.v_disguise and near < 1.8 and _vt <= 0.0:
				_vt = randf_range(5.0, 10.0)
				_one(voice2, v.held if randf() < 0.6 else v.creak, 0.4, 2.2, -4.0)
		"hunt":
			if on.v_hunt:
				if _vt <= 0.0:
					_one(voice, v.hunt_in if _vin else v.hunt_out, 3.0, 20.0, -4.0)
					_vt = (1.4 if _vin else 1.9) * randf_range(0.85, 1.2)
					_vin = not _vin
				if _vt2 <= 0.0:
					_vt2 = randf_range(2.5, 5.0)
					var k := randf()
					var sfx: AudioStream = v.listen if k < 0.45 else (v.snuffle if k < 0.8 else v.ribs)
					_one(voice2, sfx, 4.0, 22.0, -1.0)
		"chase":
			if on.v_chase:
				if _vt <= 0.0:
					_one(voice, v.rasp_in if _vin else v.rasp_out, 6.0, 35.0, 1.0)
					_vt = lerpf(0.8, 0.45, clampf((10.0 - near) / 8.0, 0.0, 1.0)) * randf_range(0.85, 1.2)
					_vin = not _vin
				# jaw clacks as it closes in
				if _vt2 <= 0.0 and near < 6.0:
					_vt2 = randf_range(0.9, 2.0)
					_one(voice2, v.jaw, 5.0, 25.0, 2.0)


# ------------------------------------------------------------ panel

func _toggle_panel() -> void:
	if panel == null:
		panel = CanvasLayer.new()
		panel.layer = 90
		get_tree().root.add_child(panel)
		var bg := ColorRect.new()
		bg.color = Color(0, 0, 0, 0.72)
		bg.position = Vector2(12, 12)
		bg.size = Vector2(600, 470)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(bg)
		panel_label = Label.new()
		panel_label.position = Vector2(24, 20)
		panel_label.add_theme_font_size_override("font_size", 15)
		panel_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(panel_label)
		panel.visible = false
	panel.visible = not panel.visible
	_refresh_panel()


func _refresh_panel() -> void:
	var t := "CHASE MOCK   F7 %s  (Shift hunt, Ctrl stalk)   F8 hide\n" % ("lose it" if state == "chase" else "chase")
	t += "state: %s %s   closeness %.2f   your body %.2f\n" % [state, mode if state == "chase" else "", level, arousal]
	t += "F9 viewer voice: %s   now: %s\n\n" % [VOICE_MODES[voice_pick], _voice_was if _voice_was != "" else "-"]
	for f in FX:
		t += "%-5s [%s] %s\n" % [f[1], "x" if on[f[0]] else " ", f[2]]
	panel_label.text = t


# ------------------------------------------------------------ demo capture

## `--chasedemo`: a scripted run for recording (walk, chase, two look-backs,
## lose it, settle).
func _demo(delta: float) -> void:
	if voice_demo:
		_demo_voice(delta)
		return
	if grab_demo:
		_demo_grab(delta)
		return
	demo_t += delta
	var t := demo_t
	if t > 1.0 and t - delta <= 1.0:
		p.light_on = true
	if t > 3.0 and t - delta <= 3.0:
		Input.action_press("move_forward")
	if t > 6.0 and t - delta <= 6.0:
		_start()
		Input.action_press("sprint")
	# a gentle curve while running
	if t > 6.0 and t < 19.0:
		p.yaw += delta * 0.12 * sin(t * 0.5)
	for lb: float in [11.0, 15.5]:
		if t > lb and t < lb + 1.2:
			var k := t - lb
			var off := PI * 0.92 * clampf(k / 0.22, 0.0, 1.0)
			if k > 0.85:
				off = PI * 0.92 * (1.0 - clampf((k - 0.85) / 0.22, 0.0, 1.0))
			var prev_k := k - delta
			var prev_off := PI * 0.92 * clampf(prev_k / 0.22, 0.0, 1.0)
			if prev_k > 0.85:
				prev_off = PI * 0.92 * (1.0 - clampf((prev_k - 0.85) / 0.22, 0.0, 1.0))
			if prev_k < 0.0:
				prev_off = 0.0
			p.yaw += off - prev_off
	if t > 19.0 and t - delta <= 19.0:
		Input.action_release("sprint")
		Input.action_release("move_forward")
		_lose()
	# afterwards: a slow look round in the quiet
	if t > 21.5 and t < 27.0:
		p.yaw += delta * 0.6
	if t > 31.0:
		get_tree().quit()


# ------------------------------------------------------------ synth (placeholder)

func _synth() -> void:
	for i in 3:
		s_step.append(_heavy_step(i))
	s_drag = _drag()
	for i in 2:
		s_bang.append(_bang(i))
	# breaths from calm to ragged
	for i in 3:
		s_in.append(_breath_sample(true, float(i) / 2.0))
		s_out.append(_breath_sample(false, float(i) / 2.0))
	s_heart = _heartbeat()
	v = {"click": _wet_click(), "pop": _joint_pop(), "exhale": _slow_exhale(), "held": _held_breath(),
		"creak": _sinew_creak(), "hunt_in": _hunt_breath(true), "hunt_out": _hunt_breath(false),
		"snuffle": _snuffle(), "listen": _listen_clicks(), "ribs": _rib_scrape(),
		"grab": _grab_shriek(), "rasp_in": _rasp(true),
		"rev_short": _rev_inhale(0.28), "rev_long": _rev_inhale(0.6), "sub": _sub_hit(),
		"cluster": _cluster(1.5, 1.0), "cluster_low": _cluster(1.6, 0.5), "cracks": _bone_cracks(0.45, 7),
		"tear": _skin_tear(0.6), "scream": _almost_scream(), "whisper": _whisper(), "rasp_out": _rasp(false), "shriek": _shriek(), "jaw": _jaw_clack()}
	# recorded layers where res://audio/ has them (docs/audio_sources.md)
	for k in RECORDED:
		v[k] = Sfx.recorded(RECORDED[k], v[k])
	s_step = _recorded_or("run", s_step)
	s_bang = _recorded_or("bang", s_bang, "house")
	s_drag = Sfx.recorded("drag", s_drag)
	# your breathing, calm to ragged, and your heart (res://audio/player/)
	for i in 3:
		s_in[i] = Sfx.recorded_one("breath_in_%d" % (i + 1), s_in[i])
		s_out[i] = Sfx.recorded_one("breath_out_%d" % (i + 1), s_out[i])
	s_heart = Sfx.recorded_one("heart_1", s_heart)


func _recorded_or(name: String, synth: Array, folder := "creature") -> Array:
	var r := Sfx.recorded(name, null, folder)
	return [r] if r != null else synth


static func _wav(s: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	var b := PackedByteArray()
	b.resize(s.size() * 2)
	for i in s.size():
		b.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	w.data = b
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = s.size()
	return w


static func _buf(sec: float) -> PackedFloat32Array:
	var s := PackedFloat32Array()
	s.resize(int(sec * RATE))
	return s


## Fold the tail over the head so a noisy loop has no click.
static func _loopify(s: PackedFloat32Array, fade_sec: float) -> PackedFloat32Array:
	var n := int(fade_sec * RATE)
	var out := s.slice(0, s.size() - n)
	for i in n:
		var k := float(i) / n
		out[i] = out[i] * k + s[s.size() - n + i] * (1.0 - k)
	return out


## A heavy, bare, too-long foot: a low body thud, a wet slap and the floor.
static func _heavy_step(v: int) -> AudioStreamWAV:
	var s := _buf(0.45)
	var y := 0.0
	var y2 := 0.0
	var f0 := 52.0 + v * 7.0
	for i in s.size():
		var t := float(i) / RATE
		y += 0.06 * ((randf() * 2.0 - 1.0) - y)
		y2 += 0.45 * ((randf() * 2.0 - 1.0) - y2)
		var thud := sin(TAU * (f0 + 30.0 * exp(-t * 30.0)) * t) * exp(-t * 11.0)
		var slap := y2 * exp(-t * 70.0) * 0.6
		var board := (sin(TAU * (140.0 + v * 23.0) * t) * 0.25 + y * 2.0) * exp(-t * 16.0)
		s[i] = (thud * 0.9 + slap + board) * 0.8
	return _wav(s)


## Claws or a dragged foot scraping the boards.
static func _drag() -> AudioStreamWAV:
	var s := _buf(0.38)
	var y := 0.0
	for i in s.size():
		var t := float(i) / RATE
		y += 0.35 * ((randf() * 2.0 - 1.0) - y)
		var grit := 0.5 + 0.5 * sin(TAU * 38.0 * t + sin(TAU * 7.0 * t) * 2.0)
		s[i] = y * grit * sin(PI * t / 0.38) * 0.5
	return _wav(s)


## A door or chair knocked out of the way.
static func _bang(v: int) -> AudioStreamWAV:
	var s := _buf(1.1)
	var y := 0.0
	var modes := [96.0, 173.0, 241.0, 389.0] if v == 0 else [120.0, 205.0, 317.0, 452.0]
	for i in s.size():
		var t := float(i) / RATE
		y += 0.2 * ((randf() * 2.0 - 1.0) - y)
		var ring := 0.0
		for k in modes.size():
			ring += sin(TAU * modes[k] * t) * exp(-t * (9.0 + k * 5.0)) / (1.0 + k * 0.6)
		var hit := y * 2.5 * exp(-t * 25.0)
		# a second knock as it settles / the door hits the wall
		var t2 := t - (0.16 if v == 0 else 0.27)
		var hit2 := 0.0
		if t2 > 0.0:
			hit2 = (y * 1.5 + sin(TAU * modes[0] * 1.3 * t2)) * exp(-t2 * 30.0) * 0.6
		s[i] = (ring * 0.6 + hit + hit2) * 0.7
	return _wav(s)


## One breath. rag 0 = calm and soft, 1 = gasping through the mouth with
## catches in it.
static func _breath_sample(inhale: bool, rag: float) -> AudioStreamWAV:
	var dur := lerpf(1.0, 0.42, rag) * (0.9 if inhale else 1.1)
	var s := _buf(dur)
	var lo := 0.0
	var lo2 := 0.0
	var catch_at := randf_range(0.3, 0.6)
	var form := (1800.0 if inhale else 1100.0) + rag * 600.0
	var a := 1.0 - exp(-TAU * form / RATE)
	var a2 := 1.0 - exp(-TAU * (form * 0.35) / RATE)
	for i in s.size():
		var t := float(i) / RATE
		var k := t / dur
		var n := randf() * 2.0 - 1.0
		lo += a * (n - lo)
		lo2 += a2 * (n - lo2)
		var band := (lo - lo2) * 1.6     # breathy band between the two cutoffs
		var env: float
		if inhale:
			env = pow(sin(PI * clampf(k, 0.0, 1.0)), 0.7) * (0.6 + 0.4 * k)
		else:
			env = pow(sin(PI * clampf(k, 0.0, 1.0)), 0.5) * (1.0 - 0.5 * k)
		# ragged breaths stutter: a catch in the throat
		if rag > 0.3 and absf(k - catch_at) < 0.05:
			env *= 0.25
		# a hint of voice on hard exhales
		var voice := 0.0
		if not inhale and rag > 0.5:
			voice = sin(TAU * 150.0 * t + sin(TAU * 5.0 * t)) * 0.05 * rag * env
		s[i] = band * env * lerpf(0.35, 0.8, rag) + voice
	return _wav(s)


static func _heartbeat() -> AudioStreamWAV:
	var s := _buf(0.5)
	for i in s.size():
		var t := float(i) / RATE
		var v := 0.0
		for b in [[0.0, 1.0, 55.0], [0.17, 0.7, 48.0]]:
			var tt: float = t - b[0]
			if tt >= 0.0:
				v += sin(TAU * (b[2] + 25.0 * exp(-tt * 40.0)) * tt) * exp(-tt * 22.0) * b[1]
		s[i] = v * 0.9
	return _wav(s)


## Low beating drone, loops on whole-cycle frequencies.
static func _drone_loop() -> AudioStreamWAV:
	var s := _buf(4.0)
	var y := 0.0
	for i in s.size():
		var t := float(i) / RATE
		var saw := 0.0
		for f in [41.0, 41.5, 61.75, 82.25]:
			saw += (fmod(t * f, 1.0) * 2.0 - 1.0) * (0.35 if f < 70.0 else 0.18)
		y += 0.04 * (saw - y)   # dull it right down
		s[i] = y * 1.4 * (0.8 + 0.2 * sin(TAU * 0.5 * t))
	return _wav(s, true)


## A bowed-metal scrape that sits on top of the drone and rises with it.
static func _scrape_loop() -> AudioStreamWAV:
	var loop_len := 4.0
	var s := _buf(loop_len + 0.3)
	var y := 0.0
	for i in s.size():
		var t := float(i) / RATE
		y += 0.3 * ((randf() * 2.0 - 1.0) - y)
		var bow := 0.0
		for f in [311.0, 467.25, 733.5, 1021.75]:
			bow += sin(TAU * f * t + 0.8 * sin(TAU * 3.25 * t)) / (1.0 + f / 400.0)
		var am := 0.55 + 0.45 * sin(TAU * 0.75 * t) * sin(TAU * 0.25 * t)
		s[i] = (bow * 0.12 + y * 0.18) * am
	return _wav(_loopify(s, 0.3), true)


## Quiet night ambience for the house: wind leaning on the walls and the odd
## tick of the building settling. The chase cuts this (and every other game
## sound) when it starts.
static func _ambience_bed() -> AudioStreamWAV:
	var loop_len := 8.0
	var s := _buf(loop_len + 0.5)
	var y := 0.0
	var y2 := 0.0
	for i in s.size():
		var t := float(i) / RATE
		var n := randf() * 2.0 - 1.0
		y += 0.015 * (n - y)
		y2 += 0.08 * (n - y2)
		var gust := 0.55 + 0.45 * sin(TAU * 0.125 * t + sin(TAU * 0.37 * t))
		var wind := (y * 3.0 + y2 * 0.25 * gust) * gust
		var tick := 0.0
		for k in [1.3, 4.7, 6.1]:
			var tt: float = t - k
			if tt >= 0.0 and tt < 0.05:
				tick += (randf() * 2.0 - 1.0) * exp(-tt * 120.0) * 0.4
		s[i] = wind * 0.5 + tick
	return _wav(_loopify(s, 0.5), true)


# ------------------------------------------------------------ voice synth

## Resonant ping: a decaying sine at f.
static func _ping(t: float, f: float, decay: float) -> float:
	return sin(TAU * f * t) * exp(-t * decay) if t >= 0.0 else 0.0


## Noise filtered to a band between two one-pole cutoffs. state: [lo, lo2]
static func _band(st: Array, lo_hz: float, hi_hz: float) -> float:
	var n := randf() * 2.0 - 1.0
	st[0] += (1.0 - exp(-TAU * hi_hz / RATE)) * (n - st[0])
	st[1] += (1.0 - exp(-TAU * lo_hz / RATE)) * (n - st[1])
	return st[0] - st[1]


## A wet tongue/mouth click.
static func _wet_click() -> AudioStreamWAV:
	var s := _buf(0.16)
	var b := [0.0, 0.0]
	for i in s.size():
		var t := float(i) / RATE
		var x := _ping(t, 2600.0, 90.0) * 0.6 + _ping(t, 900.0, 60.0) * 0.4
		x += _ping(t - 0.035, 2100.0, 120.0) * 0.3
		x += _band(b, 600.0, 3000.0) * exp(-t * 50.0) * 1.2
		s[i] = x * 0.8
	return _wav(s)


## A knuckle or joint popping.
static func _joint_pop() -> AudioStreamWAV:
	var s := _buf(0.3)
	var b := [0.0, 0.0]
	for i in s.size():
		var t := float(i) / RATE
		var grind := _band(b, 200.0, 1500.0) * 0.6 * (1.0 if t < 0.06 else 0.0)
		var crack := 0.0
		var tc := t - 0.06
		if tc >= 0.0:
			crack = (randf() * 2.0 - 1.0) * exp(-tc * 220.0) + _ping(tc, 190.0, 35.0) * 0.6
		s[i] = (grind + crack) * 0.7
	return _wav(s)


## A long, slow, wet exhale through teeth.
static func _slow_exhale() -> AudioStreamWAV:
	var s := _buf(2.0)
	var b := [0.0, 0.0]
	var h := [0.0, 0.0]
	for i in s.size():
		var t := float(i) / RATE
		var env := pow(sin(PI * t / 2.0), 1.5)
		var air := _band(b, 250.0, 1200.0) * 0.8 + _band(h, 2500.0, 5000.0) * 0.4
		var flutter := 0.7 + 0.3 * sin(TAU * 11.0 * t)
		s[i] = air * env * flutter * 0.6
	return _wav(s)


## Breath held, then let slip: the tell when you're right next to it.
static func _held_breath() -> AudioStreamWAV:
	var s := _buf(0.6)
	var b := [0.0, 0.0]
	for i in s.size():
		var t := float(i) / RATE
		var env := clampf(t / 0.3, 0.0, 1.0) * (1.0 if t < 0.34 else 0.0)
		s[i] = _band(b, 700.0, 2000.0) * env * 0.5 + _ping(t - 0.34, 1500.0, 140.0) * 0.25
	return _wav(s)


## Sinew creaking under strain (stick-slip pulses).
static func _sinew_creak() -> AudioStreamWAV:
	var s := _buf(0.7)
	var ph := 0.0
	var last := -1.0
	for i in s.size():
		var t := float(i) / RATE
		ph += (35.0 + 25.0 * sin(TAU * 1.3 * t)) / RATE
		if ph >= 1.0:
			ph -= 1.0
			last = t
		var x := _ping(t - last, 720.0, 160.0) if last >= 0.0 else 0.0
		s[i] = x * sin(PI * t / 0.7) * 0.6
	return _wav(s)


## Hunting breath: low, slow and wet, a growl rumbling in it.
static func _hunt_breath(inhale: bool) -> AudioStreamWAV:
	var dur := 1.1 if inhale else 1.5
	var env := func(t: float) -> float:
		var k := t / dur
		return pow(sin(PI * k), 0.8) * (0.5 + 0.5 * k if inhale else 1.0 - 0.4 * k)
	var f0 := func(_t: float) -> float: return 52.0 if inhale else 60.0
	var out := _throat(dur, f0, env, 0.12 if inhale else 0.3, 0.8, 0.0, 1.4)
	for i in out.size():
		out[i] = clampf(out[i] * 2.4, -1.0, 1.0)
	return _wav(out)


## Quick sniffs, like it's tasting the air.
static func _snuffle() -> AudioStreamWAV:
	var s := _buf(1.0)
	var b := [0.0, 0.0]
	var hits := [0.0, 0.14, 0.26, 0.47, 0.58]
	for i in s.size():
		var t := float(i) / RATE
		var env := 0.0
		for h in hits:
			var tt: float = t - h
			if tt >= 0.0 and tt < 0.1:
				env += sin(PI * tt / 0.1) * (0.6 + 0.4 * randf())
		s[i] = _band(b, 1200.0, 3500.0) * env * 0.9
	return _wav(s)


## A pattern of clicks, like it's listening for the echo.
static func _listen_clicks() -> AudioStreamWAV:
	var s := _buf(1.2)
	var at := [0.0, 0.11, 0.22, 0.7, 0.8]
	for i in s.size():
		var t := float(i) / RATE
		var x := 0.0
		for a in at:
			var tt: float = t - a
			if tt >= 0.0:
				x += _ping(tt, 1850.0, 110.0) * 0.6 + _ping(tt, 620.0, 70.0) * 0.4
		s[i] = x * 0.7
	return _wav(s)


## Bone ribs dragged along a doorframe.
static func _rib_scrape() -> AudioStreamWAV:
	var s := _buf(1.3)
	var ph := 0.0
	var last := -1.0
	var b := [0.0, 0.0]
	for i in s.size():
		var t := float(i) / RATE
		ph += (90.0 + 110.0 * sin(TAU * 0.6 * t) * sin(TAU * 2.3 * t)) / RATE
		if ph >= 1.0:
			ph -= 1.0
			last = t
		var x := 0.0
		if last >= 0.0:
			x = _ping(t - last, 1100.0, 220.0) * 0.6 + _ping(t - last, 2300.0, 300.0) * 0.3
		x += _band(b, 800.0, 4000.0) * 0.25
		s[i] = x * pow(sin(PI * t / 1.3), 0.6) * 0.7
	return _wav(s)


## Loud ragged rasping through a big, wet throat: noisy air through the
## same vocal tract as the roar, with a growl rumbling underneath.
static func _rasp(inhale: bool) -> AudioStreamWAV:
	var dur := 0.55 if inhale else 0.75
	var env := func(t: float) -> float: return pow(sin(PI * t / dur), 0.6)
	var f0 := func(t: float) -> float: return (58.0 if inhale else 66.0) - 8.0 * t
	var out := _throat(dur, f0, env, 0.35 if inhale else 0.6, 0.9, 0.0, 2.0)
	for i in out.size():
		out[i] = clampf(out[i] * 2.2, -1.0, 1.0)
	return _wav(out)


## The moment it sees you: a roar from a chest much bigger than a person's.
## Low, throaty and torn, with a little strained screech riding on top.
static func _shriek() -> AudioStreamWAV:
	var dur := 1.9
	var env := func(t: float) -> float:
		return minf(t / 0.09, 1.0) * (1.0 if t < 1.1 else exp(-(t - 1.1) * 3.5))
	var f0 := func(t: float) -> float:
		# swells up, holds, then sags as it runs out of breath
		if t < 0.25:
			return lerpf(70.0, 118.0, t / 0.25)
		return lerpf(118.0, 78.0, clampf((t - 0.25) / 1.6, 0.0, 1.0))
	return _wav(_throat(dur, f0, env, 1.0, 0.55, 0.22, 3.2))


## Right before the grab: a sharp, torn screech at full stretch, with the
## big throat still roaring under it. Short and ugly, not a cry.
static func _grab_shriek() -> AudioStreamWAV:
	var dur := 0.8
	var env := func(t: float) -> float:
		return minf(t / 0.015, 1.0) * (1.0 if t < 0.5 else exp(-(t - 0.5) * 9.0))
	# shrill: high, pinched and strained, sliding up as it lunges
	var hi_f0 := func(t: float) -> float: return lerpf(700.0, 1250.0, minf(t / 0.1, 1.0)) - 150.0 * t
	var lo_f0 := func(t: float) -> float: return lerpf(95.0, 140.0, minf(t / 0.1, 1.0))
	var top := _throat(dur, hi_f0, env, 0.8, 0.9, 0.9, 5.0, 3.6)
	var body := _throat(dur, lo_f0, env, 1.0, 0.6, 0.0, 3.5)
	var pierce := _pierce(dur, env)
	var peak := 0.001
	for i in top.size():
		top[i] = top[i] * 1.0 + body[i] * 0.3 + pierce[i] * 1.1
		peak = maxf(peak, absf(top[i]))
	# loud but not clipped: soft-limit, then set the peak just under full
	for i in top.size():
		top[i] = tanh(top[i] / peak * 1.3) / tanh(1.3) * 0.92
	return _wav(top)


## What makes it hurt rather than just be loud: energy piled where the ear
## is most sensitive (2.5 to 4.5 kHz), as partials that don't agree with
## each other (they beat and grind), chopped at ~70 Hz so it sounds rough
## and torn, with a hiss band on top, all sliding up as it lunges. Like a
## nail on slate, a feedback squeal and a scream at once.
static func _pierce(dur: float, env: Callable) -> PackedFloat32Array:
	var s := _buf(dur)
	var parts := [[2650.0, 1.0], [2730.0, 0.8], [3480.0, 0.7], [3610.0, 0.55], [4420.0, 0.4]]
	var ph := [0.0, 0.0, 0.0, 0.0, 0.0]
	var c := _bp_coeffs(3300.0, 900.0) + [0.0, 0.0, 0.0, 0.0]
	var wob := 0.0
	for i in s.size():
		var t := float(i) / RATE
		wob += 0.002 * ((randf() * 2.0 - 1.0) - wob)
		var slide := 1.0 + 0.12 * minf(t / 0.35, 1.0) + wob * 0.6
		var x := 0.0
		for j in parts.size():
			ph[j] += parts[j][0] * slide / RATE
			x += sin(TAU * ph[j]) * parts[j][1]
		# rough: chopped at a rate the ear hears as grating, not as a pitch
		var rough := 0.55 + 0.45 * absf(sin(TAU * 71.0 * t + sin(TAU * 13.0 * t) * 2.0))
		var hiss := _bp_run(c, randf() * 2.0 - 1.0) * 2.2
		# it comes in a hair after the hit, so the attack stays a bite
		var e: float = env.call(t) * minf(maxf(t - 0.02, 0.0) / 0.05, 1.0)
		s[i] = tanh((x * 0.35 * rough + hiss) * 1.8) * e
	return s


## A voice through a vocal tract. f0(t) the pitch, env(t) the loudness;
## voiced 0..1 how much is vocal folds (vs breath), breath the air noise,
## screech the strained high layer, drive the throat distortion.
static func _throat(dur: float, f0: Callable, env: Callable, voiced: float, breath: float,
		screech: float, drive: float, fscale := 1.0) -> PackedFloat32Array:
	var s := _buf(dur)
	# formants of a huge open throat ("aah", stretched low), gains
	var forms := [[280.0, 110.0, 1.0], [690.0, 160.0, 1.0], [1650.0, 260.0, 0.6], [2700.0, 420.0, 0.3]]
	var bq: Array = []
	for f in forms:
		bq.append(_bp_coeffs(f[0] * fscale, f[1] * fscale) + [0.0, 0.0, 0.0, 0.0])
	var hi: Array = _bp_coeffs(2300.0, 500.0) + [0.0, 0.0, 0.0, 0.0]
	var ph := 0.0
	var ph2 := 0.0
	var period := 0
	var jit := 0.0
	var rough := 0.0
	var lp := 0.0
	for i in s.size():
		var t := float(i) / RATE
		# pitch wobble and roughness (slow random, plus a ~30 Hz flutter)
		jit += 0.002 * ((randf() * 2.0 - 1.0) - jit)
		rough += 0.01 * ((randf() * 2.0 - 1.0) - rough)
		var f: float = f0.call(t) * (1.0 + jit * 2.5)
		ph += f / RATE
		if ph >= 1.0:
			ph -= 1.0
			period += 1
		# glottal pulse, every other period weaker: the torn, doubled sound
		# Rosenberg-style: slow opening, sharp closing (rich, buzzy harmonics)
		var g := 0.0
		if ph < 0.4:
			g = 0.5 * (1.0 - cos(PI * ph / 0.4))
		elif ph < 0.55:
			g = cos(PI * 0.5 * (ph - 0.4) / 0.15)
		g = (g - 0.28) * (1.0 if period % 2 == 0 else 0.55 + rough * 0.6)
		g *= 0.7 + 0.3 * sin(TAU * 31.0 * t + rough * 8.0)
		var n := randf() * 2.0 - 1.0
		var air := n * (breath + 0.6 * voiced * maxf(g, 0.0))   # breath gets through on each pulse
		var src := g * voiced * 1.4 + air * 0.6
		var y := 0.0
		for k in bq.size():
			y += _bp_run(bq[k], src) * forms[k][2]
		# a thin, strained screech above it (kept low: no cartoon cry)
		if screech > 0.0:
			ph2 += f * 6.3 / RATE
			var sc: float = (fmod(ph2, 1.0) * 2.0 - 1.0) * 0.4 + n * 0.6
			y += _bp_run(hi, sc) * screech
		var e: float = env.call(t)
		var x := tanh(y * drive * e) * 0.75
		lp += 0.55 * (x - lp)   # take the fizz off the top
		s[i] = lp
	return s


## RBJ band-pass (0 dB peak): returns [b0, b2, a1, a2] (b1 is 0).
static func _bp_coeffs(fc: float, bw: float) -> Array:
	var w := TAU * fc / RATE
	var q := fc / bw
	var alpha := sin(w) / (2.0 * q)
	var a0 := 1.0 + alpha
	return [alpha / a0, -alpha / a0, -2.0 * cos(w) / a0, (1.0 - alpha) / a0]


## One sample through a band-pass made by _bp_coeffs (+ 4 state slots).
static func _bp_run(c: Array, x: float) -> float:
	var y: float = c[0] * x + c[1] * c[5] - c[2] * c[6] - c[3] * c[7]
	c[5] = c[4]
	c[4] = x
	c[7] = c[6]
	c[6] = y
	return y


## Teeth clacking together.
static func _jaw_clack() -> AudioStreamWAV:
	var s := _buf(0.35)
	for i in s.size():
		var t := float(i) / RATE
		var x := 0.0
		for a in [0.0, 0.09]:
			var tt: float = t - a
			if tt >= 0.0:
				x += (randf() * 2.0 - 1.0) * exp(-tt * 300.0) + _ping(tt, 2100.0, 140.0) * 0.5 + _ping(tt, 3400.0, 200.0) * 0.3
		s[i] = x * 0.7
	return _wav(s)



## `--voicedemo`: stalk (stand still, it creeps up, turn round), hunt (walk
## on while it prowls behind), chase (it sees you, run, lose it).
func _demo_voice(delta: float) -> void:
	demo_t += delta
	var t := demo_t
	var was := t - delta
	if t > 1.0 and was <= 1.0:
		p.light_on = true
	if t > 2.0 and was <= 2.0:
		_start("stalk")
	_demo_turn(t, delta, 11.5, 1.6)
	if t > 14.0 and was <= 14.0:
		_lose()
		_start("hunt")
		Input.action_press("move_forward")
	_demo_turn(t, delta, 20.5, 1.4)
	if t > 25.0 and was <= 25.0:
		_lose()
		_start("chase")
		Input.action_press("sprint")
	_demo_turn(t, delta, 30.0, 1.0)
	if t > 34.0 and was <= 34.0:
		Input.action_release("sprint")
		Input.action_release("move_forward")
		_lose()
	if t > 39.0:
		get_tree().quit()


## Look over your shoulder at `at` for `hold` seconds, then back.
func _demo_turn(t: float, delta: float, at: float, hold: float) -> void:
	var f := func(k: float) -> float:
		if k <= 0.0:
			return 0.0
		var o := PI * 0.95 * clampf(k / 0.3, 0.0, 1.0)
		if k > hold:
			o = PI * 0.95 * (1.0 - clampf((k - hold) / 0.3, 0.0, 1.0))
		return o
	if t > at and t - delta < at + hold + 0.4:
		p.yaw += f.call(t - at) - f.call(t - delta - at)



## `--grabdemo`: it chases you, you stop and turn round, it gets you.
func _demo_grab(delta: float) -> void:
	demo_t += delta
	var t := demo_t
	var was := t - delta
	if t > 1.0 and was <= 1.0:
		p.light_on = true
	if t > 2.0 and was <= 2.0:
		Input.action_press("move_forward")
		Input.action_press("sprint")
		_start("chase")
	if t > 10.0 and was <= 10.0:
		Input.action_release("sprint")
		Input.action_release("move_forward")
	_demo_turn(t, delta, 10.3, 30.0)
	if t > 17.0:
		get_tree().quit()



# ------------------------------------------------------------ scare layers

## A gasp played backwards: it swells out of nothing and stops dead, the
## breath before the hit.
static func _rev_inhale(dur: float) -> AudioStreamWAV:
	var s := _buf(dur)
	var b := [0.0, 0.0]
	var b2 := [0.0, 0.0]
	for i in s.size():
		var t := float(i) / RATE
		# a gasp with a ringing room tail, written forwards...
		var gasp := _band(b, 700.0, 3200.0) * exp(-t * 9.0)
		var ring := (sin(TAU * 233.0 * t) + sin(TAU * 247.0 * t) * 0.8 + _band(b2, 200.0, 900.0) * 2.0) * exp(-t * 4.0) * 0.25
		s[i] = (gasp + ring) * 0.8
	# ...then reversed, with a hard stop
	s.reverse()
	var n := s.size()
	for i in 40:
		s[n - 1 - i] *= float(i) / 40.0
	return _wav(s)


## The contact: a sub-bass drop you feel more than hear, with a hard click.
static func _sub_hit() -> AudioStreamWAV:
	var s := _buf(1.3)
	var ph := 0.0
	for i in s.size():
		var t := float(i) / RATE
		ph += (30.0 + 45.0 * exp(-t * 7.0)) / RATE
		var x := sin(TAU * ph) * exp(-t * 2.2)
		x += (randf() * 2.0 - 1.0) * exp(-t * 300.0) * 0.8
		s[i] = tanh(x * 1.8) * 0.9
	return _wav(s)


## Dissonant pitches stacked a semitone and a tritone apart, beating against
## each other and sagging flat, with a thin glassy pair high above.
## `hi` 0..1 how much of the high layer.
static func _cluster(dur: float, hi: float) -> AudioStreamWAV:
	var s := _buf(dur)
	var tones := [116.5, 123.5, 174.6, 233.1, 246.9, 349.2, 370.0]
	var ph: Array = []
	ph.resize(tones.size())
	ph.fill(0.0)
	var lp := 0.0
	for i in s.size():
		var t := float(i) / RATE
		var sag := 1.0 - 0.09 * (t / dur)
		var x := 0.0
		for k in tones.size():
			ph[k] += tones[k] * sag * (1.0 + 0.004 * sin(TAU * (0.7 + k * 0.37) * t)) / RATE
			x += (fmod(ph[k], 1.0) * 2.0 - 1.0) * (0.22 if k < 3 else 0.15)
		lp += 0.12 * (x - lp)
		var glass := (sin(TAU * 1760.0 * t) + sin(TAU * 1797.0 * t) + sin(TAU * 2489.0 * t) * 0.6) * 0.1 * hi
		var env := minf(t / 0.02, 1.0) * (1.0 - smoothstep(dur * 0.6, dur, t))
		s[i] = tanh((lp * 1.6 + glass) * env * 1.5) * 0.75
	return _wav(s)


## Bones cracking and wet joints giving as the ribs fling out.
static func _bone_cracks(dur: float, n: int) -> AudioStreamWAV:
	var s := _buf(dur)
	var at := []
	for k in n:
		at.append(randf() * dur * 0.75)
	at.sort()
	var b := [0.0, 0.0]
	for i in s.size():
		var t := float(i) / RATE
		var x := 0.0
		for k in n:
			var tt: float = t - at[k]
			if tt >= 0.0 and tt < 0.15:
				var f := 1.0 + 0.25 * (k % 3)
				x += (randf() * 2.0 - 1.0) * exp(-tt * 500.0) * 1.2
				x += _ping(tt, 1450.0 * f, 160.0) * 0.4 + _ping(tt, 2700.0 * f, 240.0) * 0.3 + _ping(tt, 190.0, 45.0) * 0.6
				# wet give after each crack
				x += _band(b, 150.0, 900.0) * exp(-absf(tt - 0.03) * 60.0) * 1.2
		s[i] = tanh(x) * 0.85
	return _wav(s)


## Skin tearing off a surface: a crackling rip that speeds up, sticky.
static func _skin_tear(dur: float) -> AudioStreamWAV:
	var s := _buf(dur)
	var b := [0.0, 0.0]
	var lo := 0.0
	var last := -1.0
	for i in s.size():
		var t := float(i) / RATE
		var dens := lerpf(60.0, 900.0, t / dur)
		if randf() < dens / RATE:
			last = t
		var x := 0.0
		if last >= 0.0:
			x += _band(b, 1000.0, 4500.0) * exp(-(t - last) * 900.0) * 2.0
		lo += 0.05 * ((randf() * 2.0 - 1.0) - lo)
		x += lo * 2.0 * (0.5 + 0.5 * sin(TAU * 23.0 * t))
		s[i] = tanh(x * sin(PI * minf(t / dur, 1.0)) * 1.4) * 0.7
	return _wav(s)


## Something trying to scream like a person and not getting it right: a
## strained voice dragged from "ah" to "ee", pitch wandering, breaking.
static func _almost_scream() -> AudioStreamWAV:
	var dur := 1.0
	var s := _buf(dur)
	var c1: Array = []
	var c2: Array = []
	var c3: Array = []
	var ph := 0.0
	var jit := 0.0
	var lp := 0.0
	for i in s.size():
		var t := float(i) / RATE
		var k := t / dur
		if i % 64 == 0:
			# the vowel slides, and the formant states carry over
			var st1 := [0.0, 0.0, 0.0, 0.0] if c1.is_empty() else c1.slice(4)
			var st2 := [0.0, 0.0, 0.0, 0.0] if c2.is_empty() else c2.slice(4)
			var st3 := [0.0, 0.0, 0.0, 0.0] if c3.is_empty() else c3.slice(4)
			c1 = _bp_coeffs(lerpf(820.0, 330.0, k), 120.0) + st1
			c2 = _bp_coeffs(lerpf(1250.0, 2350.0, k), 180.0) + st2
			c3 = _bp_coeffs(lerpf(2600.0, 3000.0, k), 260.0) + st3
		jit += 0.003 * ((randf() * 2.0 - 1.0) - jit)
		var f := lerpf(330.0, 470.0, minf(k * 2.5, 1.0)) * (1.0 + jit * 4.0)
		if k > 0.55 and k < 0.62:
			f *= 0.62   # the voice breaks
		ph += f / RATE
		var g := fmod(ph, 1.0)
		var src := (1.0 - g * 2.0) * 0.8 + (randf() * 2.0 - 1.0) * 0.5
		var y := _bp_run(c1, src) * 1.0 + _bp_run(c2, src) * 0.9 + _bp_run(c3, src) * 0.5
		var env := minf(t / 0.04, 1.0) * (1.0 if k < 0.7 else exp(-(k - 0.7) * 10.0))
		var x := tanh(y * 3.5 * env)
		lp += 0.6 * (x - lp)
		s[i] = lp * 0.7
	return _wav(s)


## Breath shaped like a word, right in your ear. Not a word you know.
static func _whisper() -> AudioStreamWAV:
	var dur := 1.1
	var s := _buf(dur)
	var c1: Array = []
	var c2: Array = []
	for i in s.size():
		var t := float(i) / RATE
		var k := t / dur
		if i % 64 == 0:
			var st1 := [0.0, 0.0, 0.0, 0.0] if c1.is_empty() else c1.slice(4)
			var st2 := [0.0, 0.0, 0.0, 0.0] if c2.is_empty() else c2.slice(4)
			# two "syllables": oo-ah, then ee-uh
			var f1 := lerpf(350.0, 750.0, k * 2.0) if k < 0.5 else lerpf(300.0, 600.0, (k - 0.5) * 2.0)
			var f2 := lerpf(800.0, 1250.0, k * 2.0) if k < 0.5 else lerpf(2300.0, 1300.0, (k - 0.5) * 2.0)
			c1 = _bp_coeffs(f1, 140.0) + st1
			c2 = _bp_coeffs(f2, 200.0) + st2
		var n := randf() * 2.0 - 1.0
		var syl := pow(sin(PI * fmod(k * 2.0, 1.0)), 0.7)
		var hiss := n * 0.15 * (1.0 if fmod(k * 2.0, 1.0) < 0.12 else 0.0)
		s[i] = (_bp_run(c1, n) * 1.2 + _bp_run(c2, n) * 1.0) * syl * 0.9 + hiss
	return _wav(s)
