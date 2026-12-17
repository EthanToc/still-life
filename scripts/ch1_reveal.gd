extends Node
## Chapter 1's first clear sighting (Ethan approved, 2026-12-08). A second
## tall lamp has stood by the living room door since the power went out.
## When the hall clock strikes (or, failing that, when you turn your back on
## it in the hall), it starts to unfold while you aren't looking: colour
## draining, organs first, then the body. Turn round and you catch it half
## out of the shape, in your torch beam. It holds dead still for a moment,
## the head comes round to you, and then it bolts through the living room
## door and is gone. The real lamp is still in the corner of the living room.
##
## Scripted on purpose: no AI, nothing that can catch you. Ch1Story adds it
## and frees it after. Dev: `-- --ch1reveal --out=DIR` films it.

signal done

const UNFOLD_SECS := 2.4
const HOLD_SECS := 0.7
const RUN_SPEED := 3.6
## Where it goes: a lurch toward you, then sideways through the dining room
## door, across the dining room and through into the kitchen, gone.
const PATH := [Vector3(-0.45, 0, -3.15), Vector3(-1.7, 0, -3.0), Vector3(-2.6, 0, -4.4), Vector3(-3.0, 0, -5.4),
	Vector3(-3.0, 0, -6.8), Vector3(-4.4, 0, -8.6)]
## Doors on the way (doorway centres): it throws each open ahead of it.
const DOORS := [Vector3(-1.2, 0.0, -3.0), Vector3(-3.0, 0.0, -6.0)]

var c: Node
var body: CreatureBody
var state := "lamp"   # lamp, wait (chime struck), unfold, held, turn, run, gone
var _t := 0.0
var _u := 0.0          # how far out of the lamp it is, 0..1
var _delay := 0.0
var _from := {}
var _phase := 0.0
var _walked := 0.0
var _yaw := 0.0
var _seen_t := 0.0
var _sfx_t := 0.0
var _snd := {}
var _banged := []
var _nudged := false


func setup(chapter: Node, at: Vector3) -> void:
	c = chapter
	body = CreatureBody.new()
	c.world.add_child(body)
	body.global_position = at
	# its front looks across the hall
	_yaw = PI * 0.5
	body.rotation.y = _yaw
	body.set_skin(Poses.skin("lamp"))
	body.set_disguise("lamp")
	body.apply(Poses.lamp())
	body.eyes_open = false
	for m in body.all_mats():
		m.set_shader_parameter("flesh_cut", -1000.0)
		m.set_shader_parameter("mimic_origin", body.global_position)
		m.set_shader_parameter("mimic_face", Vector3(1, 0, 0))
	body.set_flesh_mix(0.0)
	_snd = {"cracks": Sfx.recorded("cracks", Sfx.creak()), "creak": Sfx.recorded("creak", Sfx.creak()),
		"breath": Sfx.recorded("breath", Sfx.hiss()), "run": Sfx.recorded("run", Sfx.step()),
		"click": Sfx.recorded("click", Sfx.click()), "hiss": Sfx.recorded("hiss", Sfx.hiss()),
		"shriek": Sfx.recorded("shriek", Sfx.shriek())}
	var col := Props.collider(body, Vector3(0.45, 1.8, 0.45), Vector3(0, 0.9, 0), Props.LAYER_MIMIC)
	col.set_meta("hit", self)


func started() -> bool:
	return state != "lamp"


## Begin (after `delay` seconds: the chime's first strike covers the first
## crack of its joints).
func start(delay := 0.0) -> void:
	if state != "lamp":
		return
	state = "wait"
	_delay = delay
	_from = Poses.lamp()


## Can you see it: in front of you, lit (your beam, or the house lights
## back on), close enough, and nothing in the way.
func seen() -> bool:
	var p: Player = c.player
	var eye := p.camera.global_position
	var at := body.global_position + Vector3(0, 1.1, 0)
	var to := at - eye
	var d := to.length()
	if d > 11.0:
		return false
	var dot := p.forward().dot(to / d)
	var lit: bool = (p.beam_on() and dot > cos(deg_to_rad(26.0))) or (c.dark_adapt > 0.7 and d < 3.5 and dot > 0.75)
	if not lit:
		return false
	var q := PhysicsRayQueryParameters3D.create(eye, at)
	q.collision_mask = 1
	return c.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _process(delta: float) -> void:
	if body == null:
		return
	_t += delta
	var look := seen()
	match state:
		"wait":
			_delay -= delta
			if _delay <= 0.0:
				state = "unfold"
				_play("cracks", -2.0)
		"unfold":
			# only while your back is turned; if you look, it stops dead
			if look:
				if _u > 0.08:
					_caught()
			else:
				_u = minf(_u + delta / UNFOLD_SECS, 1.0)
				body.set_flesh_mix(smoothstep(0.0, 0.35, _u))
				body.apply(CreatureBody.blend_bones(_from, Poses.listen(0.0, 0.1), _u, CreatureBody.UNFOLD))
				_sfx_t -= delta
				if _sfx_t <= 0.0:
					_sfx_t = randf_range(0.35, 0.7)
					_play("cracks" if randf() < 0.6 else "creak", -8.0)
				# half out: the house creaks behind you and your eyes go to it
				if _u > 0.45 and not _nudged:
					_nudged = true
					c.player.nudge_to(body.global_position + Vector3(0, 1.3, 0), 1.0)
				if _u >= 1.0:
					# all the way out and you still haven't turned: it waits,
					# facing your back, breathing
					_play("breath", -6.0)
					state = "out"
		"out":
			body.apply(Poses.listen(sin(_t * 0.7) * 0.15, 0.1))
			if look:
				_caught()
			elif c.player.global_position.distance_to(body.global_position) > 9.0 or _t > 40.0:
				_go()   # you left without looking: the lamp is simply gone
		"held":
			# caught: frozen half out of the shape. Then the head comes round.
			_seen_t += delta
			if _seen_t > HOLD_SECS:
				state = "turn"
				_seen_t = 0.0
				_play("hiss", -2.0)
		"turn":
			_seen_t += delta
			var u := minf(_seen_t / 0.45, 1.0)
			body.apply(CreatureBody.blend_bones(_from, Poses.walk(0.0, 0.4, 0.45, 0.0, 0.0), u))
			body.set_flesh_mix(maxf(body_flesh(), u))
			_turn_to(PATH[0], 0.2)
			if u >= 1.0:
				state = "run"
				c.player.made_sound.emit(body.global_position, 1.0, "creature")
		"run":
			_walked += RUN_SPEED * delta
			var r := _along(_walked)
			body.global_position = r[0]
			_yaw = lerp_angle(_yaw, r[1], 0.3)
			body.rotation.y = _yaw
			_phase += RUN_SPEED * delta / (0.42 * 4.0) * TAU * Poses.hitch(_phase)
			body.apply(Poses.walk(_phase, 0.42, 0.55, 0.0, 0.0))
			_sfx_t -= delta
			if _sfx_t <= 0.0:
				_sfx_t = 0.22
				_play("run", -4.0)
			for dp in DOORS:
				if not (dp in _banged) and body.global_position.distance_to(dp) < 1.7:
					_banged.append(dp)
					var d = FarmHands._door_near(dp + Vector3(0, 0.005, 0))
					if d != null:
						d.ease_to(1.6, 9.0)
						d.opened_by_it = true
					_play("creak", 0.0)
			if r[2]:
				_go()


## You were looking at the clock: the lamp is simply not there when you
## turn round. No bolt, no sound but a soft shift. (Ethan, 2026-12-10)
func vanish() -> void:
	if state == "gone" or body == null:
		return
	_play("creak", -14.0)
	var b := body
	state = "gone"
	body = null
	get_tree().create_timer(2.0).timeout.connect(b.queue_free)
	b.visible = false
	get_tree().create_timer(3.0).timeout.connect(queue_free)


## Something thrown at the second lamp before it has moved (Ethan,
## 2026-12-16): it's the monster. It shrieks, tears out of the shape and
## bolts, the reveal happening right there in front of you.
func hit_by(thing: Node, speed: float) -> void:
	if body == null or not (state in ["lamp", "wait", "unfold", "out"]) or speed < 2.5 or not (thing is Carry and thing._thrown):
		return
	_play("shriek", 4.0)
	c.player.shake = maxf(c.player.shake, 0.5)
	c.flags.reveal_seen = true
	body.eyes_open = true
	_from = CreatureBody.blend_bones(Poses.lamp(), Poses.listen(0.0, 0.1), maxf(_u, 0.3), CreatureBody.UNFOLD)
	_u = 1.0
	state = "turn"
	_seen_t = 0.0


func body_flesh() -> float:
	return smoothstep(0.0, 0.35, _u)


func _caught() -> void:
	state = "held"
	c.flags.reveal_seen = true
	Stinger.scripted_first(c, self)
	_seen_t = 0.0
	_from = CreatureBody.blend_bones(Poses.lamp(), Poses.listen(0.0, 0.1), _u, CreatureBody.UNFOLD)
	body.eyes_open = true
	_play("click", 0.0)


func _turn_to(p: Vector3, k: float) -> void:
	var d := p - body.global_position
	_yaw = lerp_angle(_yaw, atan2(d.x, d.z), k)
	body.rotation.y = _yaw


func _along(dist: float) -> Array:
	var pts: Array = [body.global_position if _walked <= 0.0 else _start()]
	pts.append_array(PATH)
	var d := dist
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var seg := a.distance_to(b)
		if d <= seg:
			return [a.lerp(b, d / seg), atan2(b.x - a.x, b.z - a.z), false]
		d -= seg
	var n := pts.size()
	return [pts[n - 1], 0.0, true]


var _origin := Vector3.INF
func _start() -> Vector3:
	if _origin == Vector3.INF:
		_origin = body.global_position
	return _origin


func _go() -> void:
	state = "gone"
	body.queue_free()
	body = null
	done.emit()


func _play(k: String, db: float) -> void:
	if not _snd.has(k) or _snd[k] == null:
		return
	var a := AudioStreamPlayer3D.new()
	a.stream = _snd[k]
	a.volume_db = db
	a.unit_size = 5.0
	add_child(a)
	a.global_position = body.global_position + Vector3(0, 1.0, 0)
	a.play()
	get_tree().create_timer(4.0).timeout.connect(a.queue_free)
