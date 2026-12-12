extends Node
## Dev only: a bot plays the hunt, no window needed (xvfb), and a summary of
## how it went is written as JSON. Many runs: tools/botruns.sh.
##   godot --rendering-driver opengl3 --audio-driver Dummy --fixed-fps 60 --path . \
##     -- --hunt --botrun --seed=3 --minutes=10 --out=/tmp/run3.json
## The creature is let in at once (--hunt), the power is cut, the bot walks
## room to room (scripts/dev_bot.gd: noise at doors, freezes and runs when it
## sees the creature) and grabs are counted but not fatal (god mode), so one
## run measures many catches. Reported: catches and when, chases, hunts, time
## the creature spent in each state, closest approach, how often the bot got
## stuck and where, a creature that stopped moving, rooms covered, frame rate.

var c
var g: FarmHunt
var bot
var out := "/tmp/botrun.json"
var minutes := 10.0
var seed_n := 1
var room := ""             # --room=ID: the bot only heads for that room (to chase a stall)
var t := 0.0
var _started := false
var _sample := 0.0
var _state_time := {}
var _min_dist := 999.0
var _seen_t := 0.0
var _rooms := {}
var _first_chase := -1.0
var _trail: Array = []     # [t, bot position] every 0.5 s
var _still_t := 0.0
var _still_pos := Vector3.ZERO
var _still_events: Array = []
var _frames := 0
var _wall0 := 0
var _last_print := -1


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a.begins_with("--minutes="):
			minutes = float(a.substr(10))
		if a.begins_with("--room="):
			room = a.substr(7)
		if a.begins_with("--seed="):
			seed_n = int(a.substr(7))
	_wall0 = Time.get_ticks_msec()


func _process(delta: float) -> void:
	if not _started:
		if Time.get_ticks_msec() - _wall0 > 20000 and _last_print == -1:
			_last_print = -2
			print("BOTRUN waiting: hunt=%s state=%s t=%.1f" % [c.hunt, c.hunt.state if c.hunt else -1, c.t])
		if c.hunt == null or c.hunt.state != FarmHunt.PLAYING or c.t < 3.0:
			return
		_started = true
		seed(seed_n)
		g = c.hunt
		g.god = true
		c.flags.gate_closed = true
		c._power_cut()
		c.player.drain = 0.0
		c.player.battery = 1.0
		c.ui.visible = false
		# nothing here needs a picture: switch the drawing off so a run costs only the simulation
		for v in _viewports(get_tree().root):
			v.disable_3d = true
			if v != get_tree().root:
				v.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if "--navcheck" in OS.get_cmdline_user_args():
			_navcheck()
			get_tree().quit()
			return
		bot = load("res://scripts/dev_bot.gd").new()
		g.add_child(bot)
		bot.force_room = room
		bot.setup(g)
		return
	t += delta
	_frames += 1
	_sample += delta
	if _sample < 0.5:
		return
	_sample = 0.0
	if int(t) % 20 == 0 and int(t) != _last_print:
		_last_print = int(t)
		print("BOTRUN t=%ds catches=%d wall=%ds  process %.1f ms physics %.1f ms nav %.1f ms objs %d draws %d" % [int(t), g.stats.catches.size(), (Time.get_ticks_msec() - _wall0) / 1000,
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_NAVIGATION_PROCESS) * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	var me: Vector3 = c.player.global_position
	_trail.append([t, me])
	var room = g.room_at(me)
	_rooms[room.id if room != null else "outside"] = true
	if not g.mimics.is_empty():
		var m: Mimic = g.mimics[0]
		var st: String = Mimic.State.keys()[m.state]
		_state_time[st] = float(_state_time.get(st, 0.0)) + 0.5
		_min_dist = minf(_min_dist, g.flat_dist(m.global_position, me))
		if m.state != Mimic.State.HIDING and g.is_mimic_seen(m):
			_seen_t += 0.5
		if m.state == Mimic.State.CHASING and _first_chase < 0.0:
			_first_chase = t
		# an awake creature that hasn't moved for 45 s
		if m.state != Mimic.State.HIDING and m.global_position.distance_to(_still_pos) < 0.3:
			_still_t += 0.5
			if _still_t == 45.0:
				_still_events.append({"t": snappedf(t, 1.0), "state": st, "where": g._where(m.global_position), "goal": m.goal_kind})
		else:
			_still_t = 0.0
			_still_pos = m.global_position
	if t >= minutes * 60.0:
		_finish()


func _viewports(n: Node) -> Array:
	var r := []
	if n is Viewport:
		r.append(n)
	for k in n.get_children():
		r.append_array(_viewports(k))
	return r


func _finish() -> void:
	var catches: Array = g.stats.catches
	var wall := (Time.get_ticks_msec() - _wall0) / 1000.0
	# was the bot walking when each grab came? (a bot stuck against a door is a sitting target)
	var moving := 0
	for ct in catches:
		var then: Vector3 = Vector3.ZERO
		var now: Vector3 = Vector3.ZERO
		for e in _trail:
			if e[0] <= ct.t - 6.0:
				then = e[1]
			if e[0] <= ct.t:
				now = e[1]
		ct["bot_moved_m"] = snappedf(then.distance_to(now), 0.1)
		if ct["bot_moved_m"] > 2.0:
			moving += 1
	var res := {
		"moving_catches": moving,
		"seed": seed_n, "minutes": minutes,
		"catches": catches.size(), "catch_list": catches,
		"first_catch": catches[0].t if not catches.is_empty() else -1.0,
		"chases": g.stats.chases, "hunts": g.stats.hunts, "first_chase": _first_chase,
		"creature_state_secs": _state_time, "min_distance": snappedf(_min_dist, 0.1),
		"seen_secs": _seen_t, "bot_stuck": bot.stuck_count, "bot_stuck_rooms": bot.stuck_rooms, "bot_stuck_on": bot.stuck_on,
		"creature_still_events": _still_events, "rooms_covered": _rooms.size(), "rooms_total": g.rooms.size(),
		"sim_secs_per_wall_sec": snappedf(t / maxf(wall, 0.001), 0.1),
	}
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(res, "  "))
	f.close()
	print("BOTRUN done ", out)
	get_tree().quit()


## `--navcheck`: every nav link, walked by a ray at knee and chest height. Prints
## the links something solid (not a door) stands across, with what it is.
func _navcheck() -> void:
	var pts: Dictionary = c.info.nav.points
	var space: PhysicsDirectSpaceState3D = c.player.get_world_3d().direct_space_state
	var n := 0
	for l in c.info.nav.links:
		if not (pts.has(l[0]) and pts.has(l[1])):
			continue
		var a: Vector3 = pts[l[0]]
		var b: Vector3 = pts[l[1]]
		if absf(a.y - b.y) > 1.0:
			continue   # stairs and drops: not a straight walk
		for h in [0.5, 1.4]:
			var q := PhysicsRayQueryParameters3D.create(a + Vector3(0, h, 0), b + Vector3(0, h, 0))
			q.exclude = [c.player.get_rid()]
			var hit: Dictionary = space.intersect_ray(q)
			if hit.is_empty():
				continue
			var col: Node = hit.collider
			if col.get_parent() is PhysDoor or col.get_parent().name.begins_with("Door"):
				continue
			print("NAVBLOCK %s -> %s (gate '%s') at y+%.1f hits %s/%s at %s" % [l[0], l[1], l[2] if l.size() > 2 else "", h, col.get_parent().name, col.name, hit.position.snapped(Vector3.ONE * 0.1)])
			n += 1
			break
	print("NAVCHECK done, %d blocked links of %d" % [n, c.info.nav.links.size()])
