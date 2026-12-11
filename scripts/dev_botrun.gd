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
	var res := {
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
