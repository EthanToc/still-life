extends Node
class_name Ch1Light
## The second scare beat (Ethan, 2026-12-10). Some time after you've wound
## the hall clock, a light comes on in the sitting room by itself, with the
## power out: seen from the yard through the east window, or as a glow
## under the door. It is the creature as a lit lamp (Poses.lamp_lit: its
## throat is the bulb). It does nothing until you walk into the room. Then it
## stands up out of the lamp, 2.4 s, with the light swelling in its throat,
## and turns its head to you (a held beat). Then the real creature takes over
## (FarmHunt.ambush) but does not chase: it goes looking for where you went,
## then goes quiet and re-hides somewhere unknown. Hiding is the answer.
##
## Dev: `-- --ch1chain` plays it.

signal handed_over

const LAMP_AT := Vector3(5.4, 0.0, -2.95)   # right behind the sitting room's east window
const UNFOLD_SECS := 2.4
const TURN_SECS := 1.1
## Left alone this long, it gets up on its own and starts roaming (Ethan, 2026-12-16).
const ROAM_AFTER := 160.0     # it stands there, head round to you, before it moves

var c: Node
var body: CreatureBody
var state := "lit"        # lit, unfold, turn, done
var _u := 0.0
var _t := 0.0
var _nudged := false
var _from := {}
var _snd := {}
var _angry := false


func setup(chapter: Node, announce: bool) -> void:
	c = chapter
	body = CreatureBody.new()
	c.world.add_child(body)
	body.global_position = LAMP_AT
	body.rotation.y = PI * 0.5
	body.set_skin(Poses.skin("lamp"))
	body.set_disguise("lamp")
	_from = Poses.lamp_lit()
	body.apply(_from)
	body.eyes_open = false
	for m in body.all_mats():
		m.set_shader_parameter("flesh_cut", -1000.0)
		m.set_shader_parameter("mimic_origin", body.global_position)
		m.set_shader_parameter("mimic_face", Vector3(-1, 0, 0))
	body.set_flesh_mix(0.0)
	_snd = {"cracks": Sfx.recorded("cracks", Sfx.creak()), "creak": Sfx.recorded("creak", Sfx.creak()),
		"hiss": Sfx.recorded("hiss", Sfx.hiss()), "click": Sfx.recorded("click", Sfx.click()),
		"shriek": Sfx.recorded("shriek", Sfx.shriek())}
	# solid, and something you can throw a thing at (Carry._on_hit)
	var col := Props.collider(body, Vector3(0.45, 1.8, 0.45), Vector3(0, 0.9, 0), Props.LAYER_MIMIC)
	col.set_meta("hit", self)
	_play("click", 0.0)


func _process(delta: float) -> void:
	if body == null:
		return
	_t += delta
	match state:
		"lit":
			var near: bool = c.player.global_position.distance_to(body.global_position) < 3.5
			if (c._room_id() == "living" and c.player.global_position.y < 1.0) or near or _t > ROAM_AFTER:
				state = "unfold"
				_play("creak", 0.0)
		"unfold":
			# hit by a throw: out of the lamp in a fraction of the time
			_u = minf(_u + delta / (0.45 if _angry else UNFOLD_SECS), 1.0)
			body.set_flesh_mix(smoothstep(0.0, 0.35, _u))
			body.apply(CreatureBody.blend_bones(_from, Poses.listen(0.0, 0.1), _u, CreatureBody.UNFOLD))
			if randf() < delta * 2.5:
				_play("cracks" if randf() < 0.6 else "creak", -6.0)
			if _u > 0.35 and not _nudged:
				_nudged = true
				body.eyes_open = true
				c.player.nudge_to(body.global_position + Vector3(0, 1.3, 0), 0.9)
			if _u >= 1.0:
				state = "turn"
				_t = 0.0
				_play("hiss", 0.0)
		"turn":
			var to: Vector3 = c.player.global_position - body.global_position
			body.rotation.y = lerp_angle(body.rotation.y, atan2(to.x, to.z), minf(delta * 6.0, 1.0))
			body.apply(Poses.listen(sin(_t * 1.5) * 0.15, 0.1))
			if _t > (0.25 if _angry else TURN_SECS):
				_hand_over()


## It's loose: the real creature starts where this one stands, already
## coming for you.
func _hand_over() -> void:
	state = "done"
	var at := body.global_position
	var yaw := body.rotation.y
	var yaw_to := Vector3(c.player.global_position.x - at.x, 0, c.player.global_position.z - at.z)
	if c.hunt != null:
		c.hunt.ambush(at, atan2(yaw_to.x, yaw_to.z), _angry)
	body.queue_free()
	body = null
	handed_over.emit()
	queue_free()


## Something thrown at the lit lamp (Ethan, 2026-12-16): it's the monster,
## and now it's angry. The bulb in its throat flares, it shrieks and tears
## out of the shape, and it comes straight for you.
func hit_by(thing: Node, speed: float) -> void:
	if _angry or body == null or state == "done" or speed < 2.5 or not (thing is Carry and thing._thrown):
		return
	_angry = true
	_play("shriek", 4.0)
	c.player.shake = maxf(c.player.shake, 0.5)
	body.eyes_open = true
	if state == "lit":
		state = "unfold"
	elif state == "turn":
		_t = 0.0


func _play(k: String, db: float) -> void:
	if not _snd.has(k) or _snd[k] == null or body == null:
		return
	var a := AudioStreamPlayer3D.new()
	a.stream = _snd[k]
	a.volume_db = db
	a.unit_size = 5.0
	add_child(a)
	a.global_position = body.global_position + Vector3(0, 1.0, 0)
	a.play()
	get_tree().create_timer(4.0).timeout.connect(a.queue_free)
