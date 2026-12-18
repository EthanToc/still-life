## Playtest: the grab (death) scares, one for each way it can get you.
## Each ends the same way: its face filling the screen, jaw wide, the bare
## ribs flaring round you, then a hard cut to black and silence.
##   F10        play the next variant (Shift+F10: previous)
##   chase      grabbed mid-run from behind, yanked round to its face
##   chase_front  it reaches you head on: the last stride, then on you
##   ambush     a real prop in the room near you bursts at you: no warning,
##              your view is whipped round onto it as it comes
##   stalk      silence, then a long webbed hand over your eyes from
##              behind; it turns you round to look at it
##   hiding     found in a wardrobe: the door eases open, it peers in,
##              then pulls you out
##   wall       the nearest real wall peels off at you, same whip-round
##   wall_walk  you walk on with it flat on a wall in plain view, not
##              noticing; then the same hit, no warning
## Preview only: afterwards you get your view back where you stood.
## Run `-- --grabreel` to play all five in a row (for recording).
extends Node

const KINDS := ["chase", "chase_front", "ambush", "stalk", "hiding", "wall", "wall_walk"]
## Each variant's sound, [time, layer, dB, at its face?]. "hush" = every
## other sound in the game drops out (the half-second of nothing before).
const SCORE := {
	"chase": [[0.22, "hush", 0, false], [0.22, "rev_short", 0, false], [0.5, "sub", 4, false],
		[0.5, "grab", 4, true], [0.5, "cluster", -2, false], [0.52, "cracks", 0, true],
		[0.68, "scream", -3, true], [1.0, "rasp_out", 0, true]],
	"chase_front": [[0.12, "hush", 0, false], [0.12, "rev_short", 0, false], [0.38, "sub", 4, false],
		[0.38, "grab", 4, true], [0.38, "cluster", -2, false], [0.4, "cracks", 0, true],
		[0.55, "scream", -3, true], [0.9, "rasp_out", 0, true]],
	"ambush": [[0.0, "hush", 0, false], [0.0, "sub", 4, false], [0.0, "tear", 0, true], [0.0, "cracks", 2, true],
		[0.02, "grab", 2, true], [0.03, "cluster", -2, false], [0.22, "scream", -2, true]],
	"stalk": [[0.0, "hush", 0, false], [1.3, "click", -6, true], [1.6, "whisper", -2, true],
		[2.45, "rev_long", -2, false], [3.05, "sub", 4, false], [3.05, "jaw", 4, true],
		[3.05, "cluster_low", 0, false], [3.08, "cracks", 0, true], [3.3, "exhale", 0, true]],
	"hiding": [[0.6, "click", -8, true], [1.25, "click", -8, true], [1.9, "click", -8, true],
		[2.8, "creak", -2, true], [3.9, "snuffle", -4, true], [4.1, "hush", 0, false],
		[4.0, "rev_long", 0, false], [4.6, "sub", 4, false], [4.6, "grab", 4, true],
		[4.6, "cluster", -2, false], [4.63, "cracks", 0, true], [4.8, "scream", -3, true]],
	"wall": [[0.0, "hush", 0, false], [0.0, "sub", 4, false], [0.0, "tear", 2, true], [0.0, "cracks", 2, true],
		[0.02, "grab", 2, true], [0.03, "cluster", -2, false], [0.22, "scream", -2, true]],
	"wall_walk": [[1.9, "hush", 0, false], [1.9, "sub", 4, false], [1.9, "tear", 2, true], [1.9, "cracks", 2, true],
		[1.92, "grab", 2, true], [1.93, "cluster", -2, false], [2.12, "scream", -2, true]],
}

const FACE := 0.62         # how close its face ends up (m): close enough to
                           # fill the screen, far enough to see jaw, hands
                           # and the ribs round it

var c
var p: Player
var fx              # chase_fx, for its voice samples and buses
var pick := -1
var kind := ""
var t := 0.0
var body: CreatureBody
var set_nodes: Array = []   # temporary props for this scare
var black: ColorRect
var cut_at := 99.0
var snd: AudioStreamPlayer3D
var snd2: AudioStreamPlayer3D
var pool: Array = []       # face-positioned players for the score
var pool2d: Array = []     # plain players (sub, cluster, breath)
var _cue := 0

# where you were, to give it back afterwards
var _pos0: Vector3
var _yaw0 := 0.0
var _pitch0 := 0.0
var _light0 := false
# the camera at the start of the scare
var cam0: Transform3D
var fwd0: Vector3
var right0: Vector3
var _from := {}
var _face_from := Vector3.ZERO
var _played := {}
var reel := false
var reel_kinds: Array = KINDS
var _reel_i := 0
var _reel_wait := 0.0
var _door: Node3D
var _door_side := Vector3.RIGHT
var _light: OmniLight3D
var done_cb: Callable


func _ready() -> void:
	c = get_parent()
	p = c.player
	for n in c.get_children():
		if n.get_script() == load("res://scripts/chase_fx.gd"):
			fx = n
	var reel_only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--grabreel="):
			reel_only = a.substr(11)
	if "--grabreel" in OS.get_cmdline_user_args() or reel_only != "":
		reel = true
		_reel_wait = 5.0
		if reel_only != "":
			reel_kinds = [reel_only]
		# in the dining room, looking across it
		p.global_position = Vector3(-2.6, 0.05, -2.1)
		p.yaw = atan2(2.3, 2.2)
		if reel_only == "wall_walk":
			# down the hall from the front door, nothing in the way
			p.global_position = Vector3(0.5, 0.05, -1.4)
			p.yaw = 0.0
		if reel_only == "ambush":
			# in the living room, the armchair off to your right
			p.global_position = Vector3(3.4, 0.05, -3.0)
			p.yaw = 0.0
		p.light_on = true
	else:
		warm()


## Being caught used to freeze for about a second before the scare started:
## the first creature body of a session loads its model, rebuilds the sculpt
## and compiles its shaders on the spot. So build one early, draw it for a
## couple of frames (tiny, right in front of the camera, where nobody can
## see it) and throw it away; the model and shaders stay cached.
func warm() -> void:
	# the other half of that pause: the scare's sounds (about thirty
	# synthesized layers) were built on the first catch. Build them while the
	# chapter's title card is up.
	await get_tree().create_timer(0.8).timeout
	if fx != null and not fx.armed:
		fx._arm()
	await get_tree().create_timer(1.0).timeout
	if kind != "" or not is_inside_tree():
		return
	var wb := CreatureBody.new()
	c.world.add_child(wb)
	wb.set_skin({})
	wb.apply(grab_pose(1.0))
	var cam := p.camera
	wb.global_position = cam.global_position - cam.global_transform.basis.z * 1.0
	wb.scale = Vector3.ONE * 0.02
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	wb.queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_F10 and kind == "":
		pick = (pick + (KINDS.size() - 1 if event.shift_pressed else 1)) % KINDS.size()
		play(KINDS[pick])
		get_viewport().set_input_as_handled()


## Start a grab scare. `cb` is called when it's over and you can move.
func play(k: String, cb := Callable()) -> void:
	if kind != "":
		return
	if fx != null:
		fx._arm()
	done_cb = cb
	kind = k
	t = 0.0
	_played = {}
	cut_at = 99.0
	_pos0 = p.global_position
	_yaw0 = p.yaw
	_pitch0 = p.pitch
	_light0 = p.light_on
	p.enabled = false
	p.velocity = Vector3.ZERO
	cam0 = p.camera.global_transform
	fwd0 = -cam0.basis.z
	fwd0.y = 0.0
	fwd0 = fwd0.normalized()
	right0 = fwd0.cross(Vector3.UP).normalized()
	p.pitch = 0.0
	body = CreatureBody.new()
	c.world.add_child(body)
	body.set_skin({})
	_mats(-10.0, 0.0)
	snd = _player()
	snd2 = _player()
	_cue = 0
	if pool.is_empty():
		for i in 6:
			pool.append(_player())
			var a := AudioStreamPlayer.new()
			a.bus = snd.bus
			add_child(a)
			pool2d.append(a)
	match kind:
		"chase": _setup_chase()
		"chase_front": _setup_chase_front()
		"ambush": _setup_ambush()
		"stalk": _setup_stalk()
		"hiding": _setup_hiding()
		"wall": _setup_wall()
		"wall_walk": _setup_wall(WALK_ANGLES, 9.0)


func _player() -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.bus = &"ChaseFx" if AudioServer.get_bus_index("ChaseFx") >= 0 else &"Master"
	a.unit_size = 6.0
	a.max_db = 6.0
	add_child(a)
	return a


func _say(a: AudioStreamPlayer3D, name: String, db := 0.0) -> void:
	if fx == null or not fx.v.has(name):
		return
	a.stream = fx.v[name]
	a.volume_db = db
	a.pitch_scale = randf_range(0.95, 1.05)
	a.play()


## Do something once at time `at`.
func _at(at: float) -> bool:
	if t >= at and not _played.has(at):
		_played[at] = true
		return true
	return false


func _mats(cut: float, flesh_mix: float) -> void:
	for m in body.all_mats():
		m.set_shader_parameter("flesh_cut", cut)
		m.set_shader_parameter("flesh_mix", flesh_mix)
		m.set_shader_parameter("mimic_origin", body.global_position)
		m.set_shader_parameter("mimic_face", body.global_transform.basis.z)


# ------------------------------------------------------------ the end pose

## Its strike: bent right down into your face, jaw wide, both hands reaching
## past your head with every finger spread and webbed, the bare ribs off its
## back arching forward round you like a closing hand. `open` 0..1 how far
## the ribs have come round.
static func grab_pose(open := 1.0) -> Dictionary:
	var p := Poses.rear()
	p.jaw = 1.0
	p.head_dir = Vector3(0.05, -0.05, 1)
	p.head_up = Vector3(0.35, 1, 0).normalized()
	var chest: Vector3 = p.spine[3]
	var arms := []
	for s in [-1.0, 1.0]:
		var sh := chest + Vector3(s * 0.21, 0.04, -0.06)
		var reach := Vector3(s * 0.42, 0.18 + (0.1 if s > 0 else -0.05), 0.95)
		arms.append(Poses.arm(sh, sh + reach, Vector3(s * 1.0, 0.2, -0.4), Vector3(-s * 0.6, 0.1, 1)))
	p.arms = arms
	p.spread = [1.7, 1.5]
	p.curl = [0.2, 0.35]
	p.hand_web = [1.0, 1.0]
	var cl := []
	for i in 6:
		var a := PI * (-0.12 + 1.24 * i / 5.0)
		cl.append(Vector3(cos(a) * 1.15, sin(a) * 0.95 + 0.25, lerpf(-0.2, 0.95, open)))
	p.cloak = cl
	p.cloak_len = 1.4
	p.rib_curl = lerpf(0.5, 1.2, open)
	p.web_reach = 0.28
	p.web_sag = 0.35
	p.mane = 1.0
	p.mane_ang = 1.55
	p.mane_len = 0.38
	p.quills = 1.0
	p.quill_up = 0.9
	return p


## Where the front of its face is, in the body's own space.
static func face_local(pose: Dictionary) -> Vector3:
	var hb := CreatureBody._frame(pose.head_dir, pose.head_up)
	var nk: Array = pose.neck
	return (nk[2] as Vector3) + hb.z * 0.2 + hb.y * 0.05


## Put the body so its face is at `at`, the body facing along `facing`.
func _place_face(pose: Dictionary, at: Vector3, facing: Vector3) -> void:
	var b := Basis(Vector3.UP, atan2(facing.x, facing.z))
	body.global_transform = Transform3D(b, at - b * face_local(pose))


func _cam() -> Transform3D:
	return p.camera.global_transform


static func _ez(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


static func _snap(x: float) -> float:
	# fast out, a little overshoot, settle
	x = clampf(x, 0.0, 1.0)
	return 1.0 + 1.6 * pow(x - 1.0, 3.0) + 0.6 * pow(x - 1.0, 2.0)


# ------------------------------------------------------------ per frame

func _process(delta: float) -> void:
	if reel and kind == "":
		_reel_wait -= delta
		if _reel_wait <= 0.0:
			if _reel_i >= reel_kinds.size():
				get_tree().quit()
				return
			play(reel_kinds[_reel_i])
			_reel_i += 1
			_reel_wait = 2.0
	if kind == "":
		return
	t += delta
	if t < cut_at:
		_run_score()
		match kind:
			"chase": _chase(delta)
			"chase_front": _chase_front(delta)
			"ambush": _ambush(delta)
			"stalk": _stalk(delta)
			"hiding": _hiding(delta)
			"wall": _wall(delta)
			"wall_walk": _wall_walk(delta)
		for a in [snd, snd2] + pool:
			if body != null:
				a.global_position = body.global_transform * face_local(body.pose) if not body.pose.is_empty() else body.global_position
	else:
		_after(t - cut_at)


func _run_score() -> void:
	var sc: Array = SCORE.get(kind, [])
	while _cue < sc.size() and t >= sc[_cue][0]:
		var c: Array = sc[_cue]
		_cue += 1
		if c[1] == "hush":
			_hush()
			continue
		if fx == null or not fx.v.has(c[1]):
			continue
		var list: Array = pool if c[3] else pool2d
		var a = list[0]
		for x in list:
			if not x.playing:
				a = x
				break
		a.stream = fx.v[c[1]]
		a.volume_db = c[2]
		a.pitch_scale = randf_range(0.97, 1.03)
		a.play()


## Every other sound drops away: the house, its steps, your breathing.
func _hush() -> void:
	if fx != null and fx.bus_world >= 0:
		AudioServer.set_bus_volume_db(fx.bus_world, -80.0)
	if fx != null and fx.armed:
		for a in [fx.step3d, fx.drag3d, fx.bang3d, fx.voice, fx.voice2, fx.breath, fx.heart, fx.drone, fx.scrape]:
			a.stop()
		fx._drone_db = -80.0


## The cut: black and silence at once, then (preview only) you're back.
func _cut() -> void:
	cut_at = t
	if black == null:
		var layer := CanvasLayer.new()
		layer.layer = 85
		c.add_child(layer)
		black = ColorRect.new()
		black.set_anchors_preset(Control.PRESET_FULL_RECT)
		black.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(black)
	black.color = Color(0, 0, 0, 1)
	black.visible = true
	AudioServer.set_bus_mute(0, true)
	snd.stop()
	snd2.stop()
	for a in pool + pool2d:
		a.stop()


func _after(k: float) -> void:
	if k > 1.4 and AudioServer.is_bus_mute(0):
		AudioServer.set_bus_mute(0, false)
	if k > 1.6 and body != null:
		_clear()
	if k > 1.6:
		black.color.a = clampf(1.0 - (k - 1.6) / 0.5, 0.0, 1.0)
	if k > 2.1:
		black.visible = false
		kind = ""
		p.enabled = true
		if done_cb.is_valid():
			done_cb.call()


func _clear() -> void:
	body.queue_free()
	body = null
	for n in set_nodes:
		n.queue_free()
	set_nodes.clear()
	_door = null
	_light = null
	if _hidden_prop != null:
		# preview only: the real prop is back where it was
		_hidden_prop.visible = true
		_hidden_prop = null
	if fx != null and fx.bus_world >= 0:
		AudioServer.set_bus_volume_db(fx.bus_world, 0.0)
	p.camera.rotation.z = 0.0
	p.camera.fov = GameSettings.fov
	p.camera.position = Vector3.ZERO
	p.global_position = _pos0
	p.yaw = _yaw0
	p.pitch = _pitch0
	p.light_on = _light0
	p.shake = 0.0
	snd.queue_free()
	snd2.queue_free()


## The last beat every variant shares: face at FACE in front of the camera,
## pushing in a little, jaw working, ribs closing round; then the cut.
func _final(k: float, from_pose: Dictionary, from_face: Vector3, blend_t: float, hold: float) -> void:
	var cam := _cam()
	var fwd := -cam.basis.z
	var u := _ez(k / blend_t)
	var target := cam.origin + fwd * lerpf(FACE + 0.05, FACE - 0.06, clampf((k - blend_t) / hold, 0.0, 1.0))
	var pose := grab_pose(lerpf(0.3, 1.0, _ez(k / (blend_t + hold * 0.6))))
	pose.jaw = 0.8 + 0.2 * sin(k * 30.0)
	var pz := CreatureBody.blend_bones(from_pose, pose, u, CreatureBody.UNFOLD) if u < 1.0 else pose
	body.apply(pz)
	var facing := -fwd
	facing.y = 0.0
	_place_face(pz, from_face.lerp(target, _snap(k / blend_t)), facing)
	if k >= blend_t + hold:
		_cut()


# ------------------------------------------------------------ 1. chase

func _setup_chase() -> void:
	var pose := Poses.walk(0.0, 0.42, 0.35)
	body.apply(pose)
	var at := cam0.origin - fwd0 * 1.4 + Vector3(0, -0.15, 0)
	_place_face(pose, at, fwd0)
	_from = pose


func _chase(delta: float) -> void:
	var cam := _cam()
	if t < 0.5:
		# still running: you, and it right behind you
		p.global_position += fwd0 * 3.6 * delta
		p.head.position.y = 1.55 + sin(t * 18.0) * 0.03
		var ph := t * 11.0
		var pose := Poses.walk(ph, 0.42, 0.35)
		body.apply(pose)
		_place_face(pose, cam.origin - fwd0 * lerpf(1.2, 0.7, t / 0.5) + Vector3(0, -0.15, 0), fwd0)
		if _at(0.05) or _at(0.32):
			_say(snd2, "jaw", 2.0)
		_from = pose
		_face_from = body.global_transform * face_local(pose)
		return
	var k := t - 0.5
	if _at(0.5):
		p.shake = 0.4
	# yanked back by the shoulders and spun round
	var spin := _snap(k / 0.3)
	p.yaw = _yaw0 + PI * 0.97 * spin
	p.pitch = -0.25 * sin(clampf(k / 0.4, 0.0, 1.0) * PI) + 0.05
	p.camera.rotation.z = 0.35 * sin(clampf(k / 0.45, 0.0, 1.0) * PI)
	p.camera.fov = lerpf(GameSettings.fov, 60.0, _ez(k / 0.4))
	if k < 0.4:
		p.global_position -= fwd0 * 1.4 * delta
	_final(k, _from, _face_from, 0.3, 0.8)


# ------------------------------------------------------------ 1b. chase, head on

## It reached you from the front: no spin, the last stride and it's on you.
func _setup_chase_front() -> void:
	var pose := Poses.walk(0.0, 0.42, 0.35)
	body.apply(pose)
	_place_face(pose, cam0.origin + fwd0 * 2.0 + Vector3(0, -0.15, 0), -fwd0)
	_from = pose


func _chase_front(delta: float) -> void:
	if t < 0.38:
		# its last running stride at you
		var ph := t * 11.0
		var pose := Poses.walk(ph, 0.42, 0.45)
		body.apply(pose)
		_place_face(pose, _cam().origin + fwd0 * lerpf(2.0, 1.0, t / 0.38) + Vector3(0, -0.15, 0), -fwd0)
		if _at(0.05):
			_say(snd2, "jaw", 2.0)
		_from = pose
		_face_from = body.global_transform * face_local(pose)
		return
	var k := t - 0.38
	if _at(0.38):
		p.shake = 0.5
	# knocked back on your heels, head snapped up
	p.pitch = 0.18 * sin(clampf(k / 0.35, 0.0, 1.0) * PI)
	p.camera.rotation.z = -0.2 * sin(clampf(k / 0.4, 0.0, 1.0) * PI)
	p.camera.fov = lerpf(GameSettings.fov, 60.0, _ez(k / 0.4))
	if k < 0.3:
		p.global_position -= fwd0 * 1.2 * delta
	_final(k, _from, _face_from, 0.25, 0.8)


# ------------------------------------------------------------ 2. ambush

const PROP_KINDS := ["lamp", "plant", "coat_rack", "armchair"]
var _hidden_prop: Node3D
var _yaw_from := 0.0
var _pitch_from := 0.0


## The nearest real piece of furniture it could have been, within reach.
func _near_prop() -> Node3D:
	var best: Node3D = null
	var bd := 4.5
	var stack: Array = [c.world]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if not (n is Node3D) or not (n as Node3D).visible:
			continue
		for k in PROP_KINDS:
			if String(n.name).begins_with(k):
				var d := (n as Node3D).global_position.distance_to(p.global_position)
				if d < bd and absf((n as Node3D).global_position.y - p.global_position.y) < 1.0:
					bd = d
					best = n
	return best


func _setup_ambush() -> void:
	var prop := _near_prop()
	var k := "lamp"
	var xf: Transform3D
	if prop != null:
		for pk in PROP_KINDS:
			if String(prop.name).begins_with(pk):
				k = pk
		xf = prop.global_transform
		prop.visible = false
		_hidden_prop = prop
	else:
		# nothing near: a lamp just off to your side
		var side := right0 * (1.0 if randf() < 0.5 else -1.0)
		var base := Vector3(cam0.origin.x, p.global_position.y, cam0.origin.z) + side * 1.3 + fwd0 * 0.4
		xf = Transform3D(Basis(Vector3.UP, atan2(-side.x, -side.z)), base)
	body.set_skin(Poses.skin(k))
	var pose := Poses.get_pose(k)
	body.apply(pose)
	body.global_transform = xf
	_mats(Props.FLESH_CUT.get(k, -0.1), 0.0)
	_from = pose
	_face_from = body.global_transform * face_local(pose)
	_start_whip()


## Your head is yanked round onto it, very fast, a little past and back.
func _start_whip() -> void:
	_yaw_from = p.yaw
	_pitch_from = p.pitch


func _whip(k: float) -> void:
	var to := _face_from - _cam().origin
	var yaw_to := atan2(-to.x, -to.z)
	var pitch_to := atan2(to.y, Vector2(to.x, to.z).length())
	var u := _snap(k / 0.16)
	p.yaw = _yaw_from + angle_difference(_yaw_from, yaw_to) * u
	p.pitch = lerpf(_pitch_from, pitch_to, u)


func _ambush(delta: float) -> void:
	# no lead-in at all: the first frame is the hit
	if _at(0.0):
		p.shake = 0.6
	_whip(t)
	_mats(lerpf(-0.1, 1.5, _ez(t / 0.35)), _ez(t / 0.3))
	if t < 0.2:
		p.global_position -= fwd0 * 0.5 * delta   # you flinch back
	_final(t, _from, _face_from, 0.28, 0.8)


# ------------------------------------------------------------ 3. stalk

const STALK_AT := Vector3(0, 0.25, -0.42)   # its face: up, back from your eyes


func _stalk_face() -> Vector3:
	return cam0.origin - fwd0 * -STALK_AT.z + Vector3(0, STALK_AT.y, 0)


func _setup_stalk() -> void:
	var pose := _stalk_pose(0.0, Vector3.ZERO)
	body.apply(pose)
	_place_face(pose, _stalk_face(), fwd0)
	_from = pose


## Standing right behind you, stooped over your head; `cover` 0..1 brings its
## right hand over your eyes from above.
func _stalk_pose(cover: float, over: Vector3) -> Dictionary:
	var pose := Poses.stand(0.0)
	pose.head_dir = Vector3(0, -0.35, 1).normalized()
	pose.head_up = Vector3(0.2, 1, 0.3).normalized()
	pose.jaw = 0.2
	var chest: Vector3 = pose.spine[3]
	var sh := chest + Vector3(0.2, 0.1, -0.08)
	var arms: Array = (pose.arms as Array).duplicate()
	# from hanging at its side up and over your shoulder, then the hand
	# hangs down over your face, palm to you
	var hang: Vector3 = (arms[1] as Array)[2]
	var wrist := hang.lerp(over, _ez(cover)) if cover > 0.0 else hang
	arms[1] = Poses.arm(sh, wrist, Vector3(1.0, 0.4, -0.3), Vector3(-0.15, -1.0, 0.25 * (1.0 - cover)).lerp(Vector3(-0.05, -1, 0.02), cover))
	pose.arms = arms
	pose.spread = [0.5, lerpf(0.4, 1.6, cover)]
	pose.curl = [0.2, lerpf(0.5, 0.1, cover)]
	pose.hand_web = [0.0, cover]
	return pose


func _stalk(delta: float) -> void:
	var cam := _cam()
	if t < 2.5:
		var cover := _ez((t - 1.4) / 0.5)
		# where your eyes are, in its own space: the hand comes down there
		var eyes := body.global_transform.affine_inverse() * (cam0.origin + fwd0 * 0.14 + Vector3(0, 0.27, 0))
		var pose := _stalk_pose(cover, eyes)
		body.apply(pose)
		_place_face(pose, _stalk_face(), fwd0)
		# you stand there looking at nothing
		p.yaw = _yaw0 + sin(t * 0.7) * 0.03
		if t > 1.9:
			# its hand tips your head back
			p.pitch = lerpf(0.0, 0.18, _ez((t - 1.9) / 0.5))
		_from = pose
		_face_from = body.global_transform * face_local(pose)
		return
	var k := t - 2.5
	# it turns you round to look at it
	p.yaw = _yaw0 + PI * 0.96 * _ez(k / 0.55)
	p.pitch = lerpf(0.18, 0.1, _ez(k / 0.55))
	p.camera.rotation.z = -0.15 * sin(clampf(k / 0.55, 0.0, 1.0) * PI)
	if k < 0.55:
		# the hand slides off as you come round
		var eyes := body.global_transform.affine_inverse() * (cam0.origin + fwd0 * 0.14 + Vector3(0, 0.27, 0))
		var pose := _stalk_pose(1.0 - _ez(k / 0.4), eyes)
		body.apply(pose)
		_place_face(pose, _face_from, fwd0)
		_from = pose
		return
	_final(k - 0.55, _from, _face_from, 0.2, 0.75)


# ------------------------------------------------------------ 4. hiding

func _setup_hiding() -> void:
	# a wardrobe round you: you're pressed to its back, looking out through
	# the crack between the doors
	var root := Node3D.new()
	c.world.add_child(root)
	set_nodes.append(root)
	var floor_y := p.global_position.y
	var b := Basis(Vector3.UP, atan2(fwd0.x, fwd0.z))   # +Z = out of the wardrobe
	root.global_transform = Transform3D(b, Vector3(cam0.origin.x, floor_y, cam0.origin.z))
	_door_side = b.x   # the hinged door's side, in the world
	var mat: Material = Props.mat("wood_dark")
	_box(root, Vector3(0, 1.0, -0.25), Vector3(1.0, 2.0, 0.04), mat)    # back
	_box(root, Vector3(-0.5, 1.0, 0.05), Vector3(0.04, 2.0, 0.64), mat)  # sides
	_box(root, Vector3(0.5, 1.0, 0.05), Vector3(0.04, 2.0, 0.64), mat)
	_box(root, Vector3(0, 2.0, 0.05), Vector3(1.0, 0.04, 0.64), mat)     # top
	_box(root, Vector3(-0.27, 1.0, 0.37), Vector3(0.46, 2.0, 0.03), mat) # left door (a crack to look through)
	# right door on a hinge at its outer edge
	_door = Node3D.new()
	root.add_child(_door)
	_door.position = Vector3(0.49, 0.0, 0.37)
	_box(_door, Vector3(-0.245, 1.0, 0.0), Vector3(0.47, 2.0, 0.03), mat)
	# the room outside, lit a little, so it shows through the crack
	_light = OmniLight3D.new()
	root.add_child(_light)
	_light.position = Vector3(0.3, 2.0, 1.5)
	_light.light_color = Color(0.65, 0.7, 0.9)
	_light.light_energy = 3.0
	_light.omni_range = 7.0
	p.light_on = false
	var pose := Poses.walk(0.0, 0.3)
	body.apply(pose)
	_from = pose


func _box(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	parent.add_child(mi)
	mi.position = at


func _hiding(delta: float) -> void:
	var out := cam0.origin + fwd0 * 1.7
	if t < 2.2:
		# it walks past the crack, slowly, then stops
		var u := clampf((t - 0.3) / 1.9, 0.0, 1.0)
		var ph := t * 3.2
		var pose := Poses.walk(ph, 0.3, 0.05, 0.6 * u)
		body.apply(pose)
		var at := out + _door_side * lerpf(-1.6, 0.3, u)
		at.y = p.global_position.y
		var b := Basis(Vector3.UP, atan2(_door_side.x, _door_side.z))
		body.global_transform = Transform3D(b, at)
		if _at(0.6) or _at(1.25) or _at(1.9):
			_say(snd2, "click", -8.0)
		_from = pose
		return
	if t < 4.6:
		# it turns to the wardrobe; the door eases open; it bends and peers in
		var u := _ez((t - 2.2) / 0.6)
		var open := _ez((t - 2.8) / 1.2)
		_door.rotation.y = -1.25 * open
		var peer := _ez((t - 3.4) / 0.7)
		var pose := Poses.stand(0.0)
		pose.head_dir = Vector3(0, -0.15, 1).normalized()
		pose.head_up = Vector3(lerpf(0.0, 0.8, peer) + 0.1 * sin(t * 2.0), 1, 0).normalized()  # head tilts, sideways
		pose.jaw = 0.25
		body.apply(CreatureBody.blend_bones(_from, pose, u))
		var facing := -fwd0
		var face_at := (out + _door_side * 0.3 + Vector3(0, 1.75 - cam0.origin.y + p.global_position.y, 0)).lerp(cam0.origin + fwd0 * 0.6 + _door_side * 0.2, peer)
		_place_face(body.pose, face_at, facing)
		_face_from = face_at
		return
	var k := t - 4.6
	if _at(4.6):
		p.shake = 0.7
	# dragged out by the head
	if k < 0.3:
		p.global_position += fwd0 * 3.0 * delta
	p.pitch = -0.2 * sin(clampf(k / 0.35, 0.0, 1.0) * PI)
	p.camera.rotation.z = 0.25 * sin(clampf(k / 0.4, 0.0, 1.0) * PI)
	_final(k, body.pose, _face_from, 0.25, 0.8)


# ------------------------------------------------------------ 5. wall

## The nearest real wall round you (sides first, then ahead).
const WALL_ANGLES := [PI * 0.5, -PI * 0.5, PI * 0.25, -PI * 0.25, PI * 0.75, -PI * 0.75, 0.0]
## The wall you are walking up to, a little off where you look.
const WALK_ANGLES := [0.1, -0.1, 0.0, 0.18, -0.18]


func _near_wall(angles: Array = WALL_ANGLES, reach := 2.6) -> Dictionary:
	var space := p.get_world_3d().direct_space_state
	var eye := cam0.origin
	var best := {}
	var bd := reach
	for a in angles:
		var d: Vector3 = fwd0.rotated(Vector3.UP, a)
		var q := PhysicsRayQueryParameters3D.create(eye, eye + d * reach)
		q.exclude = [p.get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty() or absf((hit.normal as Vector3).y) > 0.3:
			continue
		var dist := eye.distance_to(hit.position)
		# a real stretch of wall: the same flat surface half a metre either
		# side too, not a door frame or the end of a partition
		var nrm: Vector3 = hit.normal
		var along := nrm.cross(Vector3.UP).normalized()
		var flat := true
		for off in [-0.45, 0.45]:
			var from: Vector3 = (hit.position as Vector3) + nrm * 0.5 + along * off
			var q2 := PhysicsRayQueryParameters3D.create(from, from - nrm * 0.8)
			q2.exclude = [p.get_rid()]
			var h2 := space.intersect_ray(q2)
			if h2.is_empty() or (h2.normal as Vector3).dot(nrm) < 0.95 or absf(((h2.position as Vector3) - (hit.position as Vector3)).dot(nrm)) > 0.05:
				flat = false
		if not flat:
			continue
		# rather a wall to the side than one dead ahead
		var score := dist + (0.6 if absf(a) < 0.1 and angles == WALL_ANGLES else 0.0)
		if dist > 0.7 and score < bd:
			bd = score
			best = hit
	return best


## What the wall is made of: the mesh beside its collider that the hit
## point is actually on.
func _wall_mat(collider: Object, at: Vector3) -> ShaderMaterial:
	if collider is Node:
		var par: Node = (collider as Node).get_parent()
		if par != null:
			var best: ShaderMaterial = null
			var bd := 0.25
			for ch in par.get_children():
				if ch is MeshInstance3D and not String(ch.name).begins_with("Static_") and (ch as MeshInstance3D).material_override is ShaderMaterial:
					var mi := ch as MeshInstance3D
					var box: AABB = mi.global_transform * mi.get_aabb()
					var d := (box.get_center() - at).abs() - box.size * 0.5
					var out := Vector3(maxf(d.x, 0.0), maxf(d.y, 0.0), maxf(d.z, 0.0)).length()
					if out < bd:
						bd = out
						best = mi.material_override
			if best != null:
				return best
	# the house's walls are baked into big merged meshes: ask the list kept for that
	var wb = c.info.get("wall_boxes", []) if "info" in c else []
	var bd2 := 0.25
	var found := ""
	for w in wb:
		var box: AABB = w.aabb
		var d := (box.get_center() - at).abs() - box.size * 0.5
		var out := Vector3(maxf(d.x, 0.0), maxf(d.y, 0.0), maxf(d.z, 0.0)).length()
		if out < bd2:
			bd2 = out
			found = w.mat
	return Props.mat(found) if found != "" else null


func _setup_wall(angles: Array = WALL_ANGLES, reach := 2.6) -> void:
	var floor_y := p.global_position.y
	var hit := _near_wall(angles, reach)
	var b: Basis
	var wall_at: Vector3
	var mat: ShaderMaterial = null
	if not hit.is_empty():
		var nrm: Vector3 = hit.normal
		nrm.y = 0.0
		nrm = nrm.normalized()
		b = Basis(Vector3.UP, atan2(nrm.x, nrm.z))   # +Z = out of the wall
		wall_at = Vector3(hit.position.x, floor_y, hit.position.z) + nrm * 0.02
		mat = _wall_mat(hit.collider, hit.position)
	else:
		# no wall near: one just off to your side
		var side := right0 * (1.0 if randf() < 0.5 else -1.0)
		wall_at = Vector3(cam0.origin.x, floor_y, cam0.origin.z) + side * 1.6
		b = Basis(Vector3.UP, atan2(-side.x, -side.z))
		var root := Node3D.new()
		c.world.add_child(root)
		set_nodes.append(root)
		root.global_transform = Transform3D(b, wall_at)
		_box(root, Vector3(0, 1.25, -0.06), Vector3(3.2, 2.5, 0.12), Props.mat("wall_living"))
	var skin := {}
	for r in body.parts.keys():
		skin[r] = "wall_living"
	body.set_skin(skin)
	for m in body.all_mats():
		if mat != null:
			for prm in ["base_color", "alt_color", "pattern", "texel_size"]:
				m.set_shader_parameter(prm, mat.get_shader_parameter(prm))
		m.set_shader_parameter("world_tex", 1.0)
		if mat == null:
			m.set_shader_parameter("texel_size", 0.0625)
	var pose := Poses.wall_flat()
	body.apply(pose)
	body.global_transform = Transform3D(b, wall_at)
	_mats(-10.0, 0.0)
	_from = pose
	_face_from = body.global_transform * face_local(pose)
	_start_whip()


const WALK := 1.9


## You walk on, looking ahead; it's flat on the wall in plain view the whole
## time, perfectly still. Then, with nothing first, it's off the wall at you.
func _wall_walk(delta: float) -> void:
	if t < WALK:
		p.global_position += fwd0 * 0.9 * delta
		p.head.position.y = 1.55 + sin(t * 9.0) * 0.015
		_start_whip()
		return
	var k := t - WALK
	if _at(WALK):
		p.shake = 0.6
	_whip(k)
	_mats(-10.0, _ez(k / 0.35))
	if k < 0.2:
		p.global_position -= fwd0 * 0.5 * delta
	_final(k, _from, _face_from, 0.28, 0.8)


func _wall(delta: float) -> void:
	# no lead-in: the wall is already coming off at you
	if _at(0.0):
		p.shake = 0.6
	_whip(t)
	_mats(-10.0, _ez(t / 0.35))
	if t < 0.2:
		p.global_position -= fwd0 * 0.5 * delta
	_final(t, _from, _face_from, 0.28, 0.8)
