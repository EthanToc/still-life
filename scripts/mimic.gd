class_name Mimic
extends Node3D
## A sitter: one creature that poses as furniture. It can only move while
## nobody is looking at it. Each move it slips into an empty spot closer to
## the player, posing as whatever fits there. Close enough and unwatched, it
## charges (you hear it), and if you still don't look, it gets you.
## Its disguise only holds from the front; its back is hide and eyes.

enum State { HIDING, CHARGING, POUNCING, GONE }

var game: Node
var kind := ""
var spot := -1
var state := State.HIDING
var mats := {}
var body: Node3D
var tick := 0.0
var charge_t := 0.0
var close_unseen := 0.0
var t := 0.0
var growl: AudioStreamPlayer3D
var voice: AudioStreamPlayer3D

const MAX_HOP := 5.5  # it creeps prop by prop, never across the whole house


func setup(g: Node) -> void:
	game = g
	t = randf() * 10.0
	growl = AudioStreamPlayer3D.new()
	growl.stream = game.snd["growl"]
	growl.unit_size = 3.0
	growl.position.y = 0.8
	add_child(growl)
	voice = AudioStreamPlayer3D.new()
	voice.unit_size = 4.0
	voice.position.y = 0.8
	add_child(voice)
	tick = game.move_interval * randf_range(1.0, 1.5)


func height() -> float:
	return Props.HEIGHT.get(kind, 1.0)


func _set_kind(k: String) -> void:
	if k == kind and body != null:
		return
	if body != null:
		body.queue_free()
	kind = k
	mats = {}
	body = Props.build(kind, mats, Props.LAYER_MIMIC)
	Props.eyes(body, kind)
	add_child(body)
	for m in mats.values():
		m.set_shader_parameter("is_mimic", 1.0)
		m.set_shader_parameter("texel_size", 0.04)
		m.set_shader_parameter("flesh_cut", Props.FLESH_CUT.get(kind, -0.1))


func place_at(i: int, k := "") -> void:
	if spot >= 0 and game.spot_owner.get(spot) == self:
		game.spot_owner.erase(spot)
	spot = i
	game.spot_owner[i] = self
	var s: Dictionary = game.spots[i]
	if k == "":
		k = s.kinds.pick_random()
	_set_kind(k)
	global_position = s.pos
	var d: Vector3 = s.view - s.pos
	d.y = 0.0
	rotation.y = atan2(d.x, d.z)
	for m in mats.values():
		m.set_shader_parameter("mimic_origin", global_position)
		m.set_shader_parameter("mimic_face", d.normalized())


func set_exposed(v: float) -> void:
	for m in mats.values():
		m.set_shader_parameter("flesh_all", v)


func _process(delta: float) -> void:
	t += delta
	if body != null and state != State.POUNCING:
		# barely-there breathing: a tell if you stare long enough
		body.scale = Vector3(1.0, 1.0 + 0.006 * sin(t * 1.8), 1.0)
		for m in mats.values():
			m.set_shader_parameter("pulse", 0.5 + 0.5 * sin(t * 1.8))
	if game.state != game.PLAYING:
		return
	var seen: bool = game.is_mimic_seen(self)
	var dist: float = game.flat_dist(global_position, game.player.global_position)
	# walk right up to it, or bump into it, and it takes you, watched or not
	if (state == State.HIDING or state == State.CHARGING) and dist < game.touch_range:
		game.on_pounce(self)
		return
	match state:
		State.HIDING:
			if seen:
				close_unseen = 0.0
				return
			tick -= delta * game.agitation
			if dist < game.pounce_range:
				close_unseen += delta
				if close_unseen > game.close_grace:
					_start_charge()
					return
			else:
				close_unseen = 0.0
			if tick <= 0.0:
				tick = game.move_interval * randf_range(0.75, 1.25)
				creep()
		State.CHARGING:
			if seen:
				# caught in the light: it freezes again
				growl.stop()
				state = State.HIDING
				close_unseen = -1.5
				tick = game.move_interval
				return
			charge_t -= delta
			if charge_t <= 0.0:
				game.on_pounce(self)


func _start_charge() -> void:
	state = State.CHARGING
	charge_t = game.charge_time
	growl.play()


## Slip into a free, unwatched spot. It stalks smartly: it heads for where
## you will have to go (the next task on the list) as much as for you, and likes spots
## behind your back. When it leaves, the "prop" it was simply isn't there
## any more, and the only clue is a soft shift where it used to be.
func creep() -> void:
	if not _creep(MAX_HOP, 0.5):
		_creep(MAX_HOP * 1.7, -0.5, 4.0)  # boxed in: take a longer way round


func _creep(max_hop: float, min_gain: float, min_dist := 1.4) -> bool:
	var me: Vector3 = global_position
	var you: Vector3 = game.player.global_position
	var lure: Vector3 = game.lure_point()
	var here_you: float = game.flat_dist(me, you)
	var here_lure: float = game.flat_dist(me, lure)
	var facing: Vector3 = game.player.forward()
	var best := -1
	var best_cost := INF
	for i in game.spots.size():
		if game.spot_owner.has(i):
			continue
		var s: Dictionary = game.spots[i]
		var pd: float = game.flat_dist(s.pos, you)
		var ld: float = game.flat_dist(s.pos, lure)
		if pd < min_dist or s.pos.distance_to(me) > max_hop:
			continue
		if pd >= here_you - min_gain and ld >= here_lure - min_gain:
			continue
		if game.is_spot_seen(s.pos):
			continue
		var cost: float = s.pos.distance_to(me) * 0.5 + ld * 0.8 + pd * 0.4 + randf() * 1.5
		var to: Vector3 = s.pos - you
		to.y = 0.0
		if to.normalized().dot(Vector3(facing.x, 0, facing.z).normalized()) < 0.0:
			cost -= 1.5
		if cost < best_cost:
			best_cost = cost
			best = i
	if best >= 0:
		game.play_at(game.snd["shift"], me + Vector3(0, 0.5, 0), -3.0)
		place_at(best)
		return true
	return false


## Hit by the camera flash: it shrieks and flees somewhere far and dark.
func repel() -> void:
	if state == State.POUNCING or state == State.GONE:
		return
	growl.stop()
	state = State.HIDING
	close_unseen = 0.0
	tick = game.move_interval * 1.5
	var far := []
	for i in game.spots.size():
		if game.spot_owner.has(i):
			continue
		var s: Dictionary = game.spots[i]
		if game.flat_dist(s.pos, game.player.global_position) > 7.0 and not game.is_spot_seen(s.pos):
			far.append(i)
	game.play_at(game.snd["shriek"], global_position + Vector3(0, 0.8, 0))
	if not far.is_empty():
		place_at(far.pick_random())


func pounce_at(cam: Camera3D) -> void:
	state = State.POUNCING
	growl.stop()
	set_exposed(1.0)
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var start := cam.global_position + fwd * 2.2
	start.y = 0.0
	global_position = start
	look_at(Vector3(cam.global_position.x, 0, cam.global_position.z), Vector3.UP, true)
	var end := cam.global_position + fwd * 0.55
	end.y = cam.global_position.y - height() * 0.85
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "global_position", end, 0.18).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "scale", Vector3(1.5, 1.5, 1.5), 0.18)
