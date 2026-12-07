## Playtest viewer: look at the creature in chapter 1. No AI, it never
## moves toward you, so you can walk round it with the torch.
##   F3        put it down ~3 m in front of you, facing you (again: remove)
##   F4        next form, folding/unfolding into it the way it really does
##   Shift+F4  previous form
## Forms: standing, walking on the spot, listening, rearing, then each
## disguise in its skin (lamp, plant, coat rack, armchair, laundry, hay
## bale, feed sack, covered table). Folding in, watch the bladders swell.
extends Node

var c
var body: CreatureBody
var i := 0
var from := {}
var to := {}
var blend := 1.0
var stagger := {}
var clock := 0.0
var phase := 0.0
const FORMS := ["standing", "walking", "listening", "rearing", "lamp", "plant", "coat_rack", "armchair", "laundry", "hay_bale", "feed_sack", "covered_table"]
const DISGUISES := ["lamp", "plant", "coat_rack", "armchair", "laundry", "hay_bale", "feed_sack", "covered_table"]


func _ready() -> void:
	c = get_parent()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_F3:
		if body != null:
			body.queue_free()
			body = null
			c.ui.say("Creature removed.", 1.5)
		else:
			_spawn()
	elif event.keycode == KEY_F4:
		if body == null:
			_spawn()
			return
		var nxt := (i + (FORMS.size() - 1 if event.shift_pressed else 1)) % FORMS.size()
		_go(nxt)


func _spawn() -> void:
	body = CreatureBody.new()
	c.world.add_child(body)
	var p: Player = c.player
	var f: Vector3 = p.forward()
	f.y = 0.0
	f = f.normalized()
	var at: Vector3 = p.global_position + f * 3.0
	at.y = p.global_position.y - 0.05
	body.global_position = at
	body.rotation.y = atan2(-f.x, -f.z)
	i = 0
	_skin("standing")
	to = _pose("standing")
	from = to
	blend = 1.0
	body.apply(to)
	c.ui.say("F4 next form, Shift+F4 back, F3 remove. Walk round it.", 3.5)


func _go(n: int) -> void:
	var was: String = FORMS[i]
	var now: String = FORMS[n]
	from = body.pose
	to = _pose(now)
	# into a disguise: body first, organs last. Out of one: organs first.
	stagger = CreatureBody.FOLD if now in DISGUISES else (CreatureBody.UNFOLD if was in DISGUISES else {})
	blend = 0.0
	i = n
	# the skin changes as it settles (to flesh at once when it comes out)
	if not (now in DISGUISES):
		_skin(now)
	c.ui.say(now.replace("_", " "), 1.5)


func _skin(form: String) -> void:
	if form in DISGUISES:
		body.set_skin(Poses.skin(form))
	else:
		body.set_skin({})
	for m in body.all_mats():
		m.set_shader_parameter("flesh_cut", -1000.0)


func _pose(form: String) -> Dictionary:
	match form:
		"standing": return Poses.stand()
		"walking": return Poses.walk(phase, 0.3, 0.0, 0.0, 0.0)
		"listening": return Poses.listen(0.6, 0.3)
		"rearing": return Poses.rear()
	return Poses.get_pose(form)


func _process(delta: float) -> void:
	if body == null:
		return
	clock += delta
	var form: String = FORMS[i]
	if form == "walking":
		phase += delta * 1.1 / 1.2 * TAU * Poses.hitch(phase)
		var l := Poses.life(clock)
		to = Poses.walk(phase, 0.3, 0.0, l.x * 0.6, l.y * 0.5)
	if blend < 1.0:
		var was_disguise := false
		blend = minf(blend + delta / (4.0 if form in DISGUISES else 2.2), 1.0)
		body.apply(CreatureBody.blend_bones(from, to, blend, stagger))
		if blend >= 1.0 and form in DISGUISES:
			_skin(form)
			body.apply(to)
	elif form == "walking":
		body.apply(to)
	elif form in DISGUISES:
		# the tell: the blown-up bladder under the skin still breathes
		var q := to.duplicate()
		var rs: Array = (q.sac_r as Array).duplicate()
		var k := 1.0 + 0.025 * sin(clock * 1.3)
		for j in rs.size():
			rs[j] = (rs[j] as Vector3) * Vector3(k, 1.0 + (k - 1.0) * 1.5, k)
		q.sac_r = rs
		body.apply(q)
