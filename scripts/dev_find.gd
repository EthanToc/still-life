extends Node
## Dev: how long does the creature take to find you when it starts far away?
## `-- --hunt --findtest [--secs=N] [--trials=N] [--cap=S] [--speed=K] [--seed=N]`
##
## Each trial puts you somewhere on the farm (torch on, standing about and
## looking round every few seconds, never walking, so it gets no footsteps)
## and folds the creature into a spot well away from you, out of your sight.
## The trial ends when it finds you (it sees you, or gets within 3 m on your
## floor) or after `--cap` seconds. Catches are off (touch range 0) so one
## trial can't end the run. Prints FIND lines per trial, every relocation /
## shortcut it takes (from the creature log), and a summary.

var c
var trials := 10
var cap := 150.0
var speed := 3.0
var seed_n := 7
var _i := -1
var _t := 0.0
var _look_t := 0.0
var _home := Vector3.ZERO
var _times: Array = []
var _found := 0
var _ready_go := false
var _log_from := 0
var _last_dbg := -1
const PLACES := ["attic_m", "barn", "back_bed", "greenhouse", "garage", "casey", "root", "coop", "pantry", "sewing", "woodshed", "living"]


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--trials="):
			trials = int(a.substr(9))
		if a.begins_with("--cap="):
			cap = float(a.substr(6))
		if a.begins_with("--speed="):
			speed = float(a.substr(8))
		if a.begins_with("--seed="):
			seed_n = int(a.substr(7))
	seed(seed_n)
	await get_tree().create_timer(2.0).timeout
	c.ui.visible = false
	c.flags.power_cut = true
	c.flags.reveal_done = true
	var p: Player = c.player
	p.light_on = true
	p.battery = 1.0
	p.drain = 0.0
	p.global_position = c.info.nav.points["barn"] + Vector3(0, 0.05, 0)
	Engine.time_scale = speed
	_ready_go = true


func _process(delta: float) -> void:
	if not _ready_go or c.hunt == null:
		return
	var h: FarmHunt = c.hunt
	if h.mimics.is_empty():
		return
	var m: Mimic = h.mimics[0]
	h.touch_range = 0.0
	c.player.battery = 1.0
	h.director.on_progress()   # each trial is a fresh stretch: no easing off
	if _i < 0:
		_next(h, m)
		return
	_t += delta
	_look_t -= delta
	if _look_t <= 0.0:
		# look round, shuffle a step: you're busy, not running
		_look_t = randf_range(3.0, 6.0)
		c.player.yaw = randf() * TAU
		c.player.pitch = -0.05
	var you: Vector3 = c.player.global_position
	var d := h.flat_dist(m.global_position, you)
	var found := h.mimic_sees_player(m) or m.state in [Mimic.State.CHASING, Mimic.State.CHARGING, Mimic.State.POUNCING] \
		or (d < 8.0 and absf(m.global_position.y - you.y) < 2.0 and m.visible)
	if found or _t >= cap:
		_times.append(_t)
		if found:
			_found += 1
		print("FIND trial %2d  at %-10s  %s after %5.1f s  (it was %s, %s)" % [_i, PLACES[_i % PLACES.size()],
			"NEAR" if found else "no", _t, Mimic.State.keys()[m.state], m.errand])
		_dump_log()
		if _i + 1 >= trials:
			_summary()
			get_tree().quit()
			return
		_next(h, m)


func _next(h: FarmHunt, m: Mimic) -> void:
	_i += 1
	_t = 0.0
	var place: String = PLACES[_i % PLACES.size()]
	_home = c.info.nav.points[place] + Vector3(0, 0.05, 0)
	c.player.global_position = _home
	c.player.velocity = Vector3.ZERO
	c.player.yaw = randf() * TAU
	# fresh knowledge each trial: no habits from the last place you stood
	FarmBelief.habit.clear()
	FarmBelief.trans.clear()
	for id in h.belief.ids:
		h.belief.belief[id] = 1.0 / h.belief.ids.size()
	if "recent" in h.belief:
		h.belief.recent.clear()
	h.director.phase = Director.Phase.BUILD
	h.director.intensity = 0.0
	h.hunt_cd = 45.0
	h.since_hunt = 0.0
	h.anger = 0.0
	if "far_t" in h:
		h.far_t = 0.0
	# the creature folded up far from you, out of sight
	var far := []
	for k in h.spots.size():
		var sp: Dictionary = h.spots[k]
		if h.spot_owner.has(k) and h.spot_owner[k] != m:
			continue
		if h.flat_dist(sp.pos, _home) > 24.0 and not h.is_spot_seen(sp.pos):
			far.append(k)
	var k: int = far.pick_random() if not far.is_empty() else 0
	if m.has_method("abort_run"):
		m.abort_run()
	m.growl.stop()
	m.voice.stop()
	m.hunt_wind = 0.0
	m.quiet = false
	m.errand = ""
	m.goal_kind = ""
	m._probe = {}
	m._strike_t = -1.0
	m.path = PackedVector3Array()
	m.path_i = 0
	m.visible = true
	m.place_at(k)
	m.state = Mimic.State.HIDING
	m.tick = h.move_interval
	h._note("FINDTEST trial %d: you at %s, it at %s" % [_i, place, h._where(m.global_position)])
	print("FIND trial %2d  start: you at %s, it at %s (%.0f m)" % [_i, place, h._where(m.global_position), h.flat_dist(m.global_position, _home)])


## Relocations and shortcuts from the creature log since the last trial.
func _dump_log() -> void:
	var f := FileAccess.open(FarmHunt.LOG_PATH, FileAccess.READ)
	if f == null:
		return
	var lines := f.get_as_text().split("\n")
	for l in lines.slice(_log_from):
		if "RELOCATE" in l or "SHORTCUT" in l or "LEASH" in l or "hunt starts" in l:
			print("   log: ", l.strip_edges())
	_log_from = lines.size() - 1


func _summary() -> void:
	var s := _times.duplicate()
	s.sort()
	var tot := 0.0
	for x in s:
		tot += x
	print("FIND SUMMARY  trials %d  found %d  mean %.1f s  median %.1f s  (cap %.0f s counts as %.0f)" % [s.size(), _found,
		tot / maxf(s.size(), 1), s[s.size() / 2], cap, cap])
