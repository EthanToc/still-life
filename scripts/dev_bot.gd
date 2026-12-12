extends Node
## Dev: a player that plays by itself (creature test menu, "Bot player"), so
## you can watch the creature hunt something that behaves like a person. It
## walks room to room along the creature's own nav map, makes the noise a
## person makes at doors and drawers, looks around, now and then runs or
## crouches still, and when it sees the creature it freezes for a beat, then
## runs for a far room. It drives the real Player body, so every sense the
## creature has works on it as on you.

var g: FarmHunt
var c
var p: Player
var goal := Vector3.ZERO
var goal_room := ""
var path: PackedVector3Array = PackedVector3Array()
var pi := 0
var dwell := 0.0
var look_t := 0.0
var look_yaw := 0.0
var mode := "walk"        # walk, dwell, freeze, flee, still
var mode_t := 0.0
var stuck_t := 0.0
var _last_pos := Vector3.ZERO
var _was_door := false
var _visited: Dictionary = {}
var says := ""
var _door_t := {}
var _clock := 0.0
var stuck_count := 0     # times it gave up on a route (a stall in the nav or the doors)
var stuck_rooms := {}
var stuck_on := {}       # what it was walking into when it stuck: "Node name (script)" -> count
var force_room := ""     # dev: always head for this room id (--room= in dev_botrun.gd)


func setup(game: FarmHunt) -> void:
	g = game
	c = game.c
	p = c.player
	p.bot_on = true
	p.light_on = true
	_pick_goal()


func stop() -> void:
	p.bot_on = false
	p.bot_input = Vector2.ZERO
	p.bot_run = false
	p.crouch_on = false
	queue_free()


func _say(t: String) -> void:
	says = t
	g._note("BOT: " + t)


func _pick_goal() -> void:
	var best = null
	var best_s := -INF
	for r in g.rooms:
		var rc: Rect2 = r.rect
		var tgt := Vector3(rc.get_center().x, float(r.y), rc.get_center().y)
		var s := randf() * 3.0 - float(_visited.get(r.id, 0)) * 1.5
		if g.flat_dist(tgt, p.global_position) < 4.0:
			s -= 5.0
		if s > best_s:
			best_s = s
			best = r
	if force_room != "":
		for r in g.rooms:
			if r.id == force_room:
				best = r
	var rc: Rect2 = best.rect
	goal = Vector3(rc.get_center().x, float(best.y), rc.get_center().y)
	goal_room = best.id
	path = g.path_between(p.global_position, goal)
	pi = 0
	mode = "walk"
	stuck_t = 0.0
	_say("heading for " + goal_room)


func _physics_process(delta: float) -> void:
	if g.state != FarmHunt.PLAYING:
		return
	mode_t -= delta
	_clock += delta
	var me := p.global_position
	# the creature in view: freeze, then run
	var seen_it := false
	var cm: Mimic = null
	for m in g.mimics:
		if m.state != Mimic.State.HIDING and g.is_mimic_seen(m):
			seen_it = true
			cm = m
	if seen_it and mode not in ["freeze", "flee"]:
		mode = "freeze"
		mode_t = 0.7
		_say("saw the creature (%s)" % Mimic.State.keys()[cm.state])
	if mode == "freeze":
		p.bot_input = Vector2.ZERO
		p.bot_run = false
		if cm != null:
			_face(Vector3(cm.global_position - me), delta, 8.0)
		if mode_t <= 0.0:
			mode = "flee"
			mode_t = 7.0
			_flee_goal(cm)
		return
	if mode == "flee":
		p.bot_run = true
		if mode_t <= 0.0 or pi >= path.size():
			mode = "still" if randf() < 0.4 else "walk"
			mode_t = 6.0
			p.bot_run = false
			if mode == "walk":
				_pick_goal()
			else:
				p.crouch_on = true
				_say("crouching still, listening")
		_follow(delta, 1.0)
		return
	if mode == "wait":
		p.bot_input = Vector2.ZERO
		p.bot_run = false
		if mode_t <= 0.0:
			mode = "walk"
		return
	if mode == "still":
		p.bot_input = Vector2.ZERO
		p.bot_run = false
		look_t -= delta
		if look_t <= 0.0:
			look_t = randf_range(1.0, 2.5)
			look_yaw = p.yaw + randf_range(-1.2, 1.2)
		p.yaw = lerp_angle(p.yaw, look_yaw, minf(delta * 2.0, 1.0))
		if mode_t <= 0.0:
			p.crouch_on = false
			_pick_goal()
		return
	if mode == "dwell":
		p.bot_input = Vector2.ZERO
		p.bot_run = false
		look_t -= delta
		if look_t <= 0.0:
			look_t = randf_range(0.8, 1.8)
			look_yaw = p.yaw + randf_range(-1.6, 1.6)
		p.yaw = lerp_angle(p.yaw, look_yaw, minf(delta * 3.0, 1.0))
		dwell -= delta
		if dwell <= 0.0:
			_pick_goal()
		return
	# walking
	p.bot_run = false
	_follow(delta, 1.0)
	# a person runs sometimes
	if randf() < delta * 0.02:
		mode_t = 3.0
	if pi >= path.size() or g.flat_dist(me, goal) < 1.2:
		_visited[goal_room] = int(_visited.get(goal_room, 0)) + 1
		mode = "dwell"
		dwell = randf_range(3.0, 7.0)
		if randf() < 0.6:
			p.made_sound.emit(me, 5.0, "drawer")
			_say("rummaging in %s" % goal_room)


func _follow(delta: float, _k: float) -> void:
	var me := p.global_position
	# noise a person makes at a door
	var d: bool = g.doorway_near(me, 0.8)
	if d and not _was_door:
		p.made_sound.emit(me, 5.0, "door")
	_was_door = d
	# open a shut door in the way, as E does (noisy)
	for dr in PhysDoor.doors:
		if is_instance_valid(dr) and dr.is_inside_tree() and not dr.small and dr.is_shut() and not dr.barred():
			var mid: Vector3 = (dr.global_position + dr.tip()) * 0.5
			if g.flat_dist(mid, me) < 1.7 and absf(mid.y + 1.0 - me.y) < 2.0 and _door_t.get(dr, -9.0) < _clock - 4.0:
				_door_t[dr] = _clock
				dr.quick(p.camera)
				_say("opens a door")
	if pi >= path.size():
		p.bot_input = Vector2.ZERO
		return
	var tgt: Vector3 = path[pi]
	var to := tgt - me
	to.y = 0.0
	if to.length() < 0.55 and absf(tgt.y - me.y) < 1.4:
		pi += 1
		return
	_face(to, delta, 6.0)
	p.bot_input = Vector2(0, -1)
	# stuck against something (checked over 3 s windows, not frame to frame)
	stuck_t += delta
	if stuck_t > 3.0:
		stuck_t = 0.0
		if me.distance_to(_last_pos) < 0.6:
			stuck_count += 1
			stuck_rooms[g._where(me)] = int(stuck_rooms.get(g._where(me), 0)) + 1
			var q := PhysicsRayQueryParameters3D.create(me + Vector3(0, 0.6, 0), me + Vector3(0, 0.6, 0) + Vector3(to.x, 0, to.z).normalized() * 1.2)
			q.exclude = [p.get_rid()]
			var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
			if not hit.is_empty():
				var col: Node = hit.collider
				var what := "%s/%s %s at (%.1f, %.1f, %.1f) in %s" % [col.get_parent().name, col.name, col.get_script().resource_path.get_file() if col.get_script() != null else col.get_class(), hit.position.x, hit.position.y, hit.position.z, g._where(me)]
				stuck_on[what] = int(stuck_on.get(what, 0)) + 1
			_say("stuck, picking another way")
			_pick_goal()
		_last_pos = me


func _face(to: Vector3, delta: float, rate: float) -> void:
	if to.length() < 0.01:
		return
	var want := atan2(-to.x, -to.z)
	p.yaw = lerp_angle(p.yaw, want, minf(delta * rate, 1.0))
	p.pitch = lerpf(p.pitch, 0.0, minf(delta * 3.0, 1.0))


## Away from the creature: the room furthest from it that we can walk to.
func _flee_goal(m: Mimic) -> void:
	var best = null
	var best_d := -1.0
	var from: Vector3 = m.global_position if m != null else p.global_position
	for r in g.rooms:
		var rc: Rect2 = r.rect
		var tgt := Vector3(rc.get_center().x, float(r.y), rc.get_center().y)
		var d := g.flat_dist(tgt, from)
		if d > best_d and g.flat_dist(tgt, p.global_position) > 6.0 and g.flat_dist(tgt, p.global_position) < 22.0:
			best = tgt
			best_d = d
	if best == null:
		best = p.global_position + (p.global_position - from).normalized() * 10.0
	goal = best
	goal_room = "away"
	path = g.path_between(p.global_position, goal)
	pi = 0
	_say("running away from it")
