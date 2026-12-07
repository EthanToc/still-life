## Playtest mock of the chase "adrenaline" effects (sound + screen), so each
## one can be judged on its own before the real chase uses them. No AI: a
## fake pursuer follows your own path behind you and closes in.
##   F7   start a fake chase / press again to lose it (the release)
##   F8   show or hide the toggle list; while it's up, keys 1-9, 0, -, =
##        and Backspace switch single effects on and off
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
]
const KEYS := {KEY_1: "steps", KEY_2: "breath", KEY_3: "heart", KEY_4: "ambience",
	KEY_5: "drone", KEY_6: "bangs", KEY_7: "release", KEY_8: "tear", KEY_9: "jitter",
	KEY_0: "close", KEY_MINUS: "torch", KEY_EQUAL: "stutter", KEY_BACKSPACE: "smear",
	KEY_BACKSLASH: "body"}
const RATE := 22050
const FAR := 16.0
const NEAR := 2.2

var c          # the chapter
var p: Player
var boot       # the boot screen (holds the CRT material and the game viewport)
var on := {}
var armed := false
var state := "idle"   # idle / chase / lost
var st := 0.0         # time in this state
var dist := FAR       # fake pursuer distance along your path
var level := 0.0      # how close it is, 0..1
var arousal := 0.0    # your body: up fast, settles slowly
var trail: Array = [] # where you've been, newest last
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
var s_drag: AudioStreamWAV
var s_bang: Array = []
var s_in: Array = []
var s_out: Array = []
var s_heart: AudioStreamWAV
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
var _gait := 0.0

var panel: CanvasLayer
var panel_label: Label
var demo := false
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
	for a in OS.get_cmdline_user_args():
		if a == "--chasedemo":
			demo = true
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
	# every game sound already playing or made later goes through the world
	# bus, so the chase can silence the house without silencing itself
	_route(get_tree().root)
	get_tree().node_added.connect(_on_node_added)
	_synth()
	ambience = _player2d(_ambience_bed(), "ChaseWorld", -14.0)
	ambience.play()
	breath = _player2d(null, "ChaseFx", -8.0)
	heart = _player2d(null, "ChaseFx", -30.0)
	drone = _player2d(_drone_loop(), "ChaseFx", -80.0)
	scrape = _player2d(_scrape_loop(), "ChaseFx", -80.0)
	step3d = _player3d()
	drag3d = _player3d()
	bang3d = _player3d()
	bang3d.unit_size = 9.0
	body = CreatureBody.new()
	body.visible = false
	c.world.add_child(body)
	body.set_skin({})
	for m in body.all_mats():
		m.set_shader_parameter("flesh_cut", -10.0)


func _make_bus(n: String) -> int:
	var i := AudioServer.get_bus_index(n)
	if i >= 0:
		return i
	AudioServer.add_bus()
	i = AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, n)
	AudioServer.set_bus_send(i, "Master")
	return i


func _route(n: Node) -> void:
	if _is_mine(n):
		return
	if (n is AudioStreamPlayer or n is AudioStreamPlayer3D or n is AudioStreamPlayer2D) and n.bus == &"Master":
		n.bus = &"ChaseWorld"
	for ch in n.get_children():
		_route(ch)


func _on_node_added(n: Node) -> void:
	if n is AudioStreamPlayer or n is AudioStreamPlayer3D or n is AudioStreamPlayer2D:
		_route.call_deferred(n)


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
		if state == "chase":
			_lose()
		else:
			_start()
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


func _start() -> void:
	state = "chase"
	st = 0.0
	dist = FAR
	trail.clear()
	_trail_t = 0.0
	_step_t = 0.0
	_bang_t = randf_range(2.0, 4.0)
	_tear_t = randf_range(0.6, 1.4)
	# the house goes quiet first: that's how you know
	if on.ambience:
		_world_db = -42.0
		AudioServer.set_bus_effect_enabled(bus_world, 0, true)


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
	match state:
		"chase":
			# it closes in over ~7 s, then surges and drops back a little
			var ramp := clampf(st / 7.0, 0.0, 1.0)
			var target := lerpf(FAR, NEAR, ramp) + (sin(st * 0.9) * 0.5 + 0.5) * 2.2 * ramp
			if running:
				target += 0.8
			dist = move_toward(dist, target, delta * 4.0)
			level = clampf((FAR - dist) / (FAR - NEAR), 0.0, 1.0)
			arousal = move_toward(arousal, maxf(level, 0.35), delta * 0.6)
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
	var back := -p.forward()
	back.y = 0.0
	if trail.size() > 1:
		back = (trail[0] - trail[1])
		back.y = 0.0
	back = back.normalized() if back.length() > 0.01 else Vector3.BACK
	return [cur + back * left, -back]


func _audio(delta: float) -> void:
	var chasing := state == "chase"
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

	# its footsteps: heavy, uneven (long-short), faster the closer it is
	if chasing and on.steps:
		_step_t -= delta
		if _step_t <= 0.0:
			_step_i += 1
			var base := lerpf(0.78, 0.3, level)
			_step_t = base * (1.25 if _step_i % 2 == 0 else 0.75) * randf_range(0.9, 1.12)
			step3d.stream = s_step[randi() % s_step.size()]
			step3d.pitch_scale = randf_range(0.82, 1.0)
			step3d.volume_db = lerpf(-4.0, 6.0, level)
			step3d.play()
			if _step_i % 2 == 1 and randf() < 0.7:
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
	if state == "chase" and on.tear and lv > 0.1:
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
	if state == "chase" and on.jitter:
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
	elif state == "chase" and on.stutter and absf(rate) > 4.0 and _stutter_cd <= 0.0 and lv > 0.25:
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
	if on.torch and state != "idle":
		var a := (0.012 + 0.03 * lv) * (1.8 if p.noise() >= 2.0 else 1.0) * maxf(arousal, lv)
		var t := Time.get_ticks_msec() * 0.001
		var rx := (sin(t * 23.0) * 0.6 + sin(t * 37.0 + 1.3) * 0.4) * a
		var ry := (sin(t * 19.0 + 0.7) * 0.6 + sin(t * 31.0) * 0.4) * a
		var fl := p.flashlight
		fl.global_transform = fl.global_transform * Transform3D(Basis.from_euler(Vector3(rx, ry, 0.0)), Vector3.ZERO)


func _creature(delta: float) -> void:
	if not (state == "chase" and on.body):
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
	var spd := 2.6 + level * 1.5
	_gait += delta * spd / (0.42 * 4.0) * TAU * Poses.hitch(_gait)
	var l := Poses.life(st)
	body.apply(Poses.walk(_gait, 0.42, 0.35, l.x * 0.4, l.y * 0.8))


# ------------------------------------------------------------ panel

func _toggle_panel() -> void:
	if panel == null:
		panel = CanvasLayer.new()
		panel.layer = 90
		get_tree().root.add_child(panel)
		var bg := ColorRect.new()
		bg.color = Color(0, 0, 0, 0.72)
		bg.position = Vector2(12, 12)
		bg.size = Vector2(470, 380)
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
	var t := "CHASE MOCK   F7 %s   F8 hide\n" % ("lose it" if state == "chase" else "start chase")
	t += "state: %s   closeness %.2f   your body %.2f\n\n" % [state, level, arousal]
	for f in FX:
		t += "%-5s [%s] %s\n" % [f[1], "x" if on[f[0]] else " ", f[2]]
	panel_label.text = t


# ------------------------------------------------------------ demo capture

## `--chasedemo`: a scripted run for recording (walk, chase, two look-backs,
## lose it, settle).
func _demo(delta: float) -> void:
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
