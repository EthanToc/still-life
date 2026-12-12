class_name Playtest
extends Node
## A quiet playtest log. Every launch writes one line-per-event JSON file in
## user://playtest/ (newest 20 kept) that a tester can send back:
##   start     machine, renderer, settings
##   progress  a puzzle/story flag changed (chapter time, where you were, goal)
##   stall     3 minutes with no progress (once per stretch): goal + position
##   caught    the creature got you (how, as what, where)
##   chase / hunt  started
##   fps       every 30 s: average and worst frame rate, so slow rooms show up
##   quit      time played
## Nothing leaves the machine; the file is only for the tester to hand over.
## Settings > Looks > Playtest notes turns it off. Tools: tools/playtest_report.py.
## Add other events from anywhere with Playtest.event("kind", {data}).

const DIR := "user://playtest"
const KEEP := 20
const STALL_AFTER := 180.0
const FPS_EVERY := 30.0

static var _f: FileAccess
static var _t0 := 0
static var _chapter_t := 0.0
static var _dev := false       # dev runs (any -- option) don't write notes, unless --playtestlog

var c                          # the chapter
var _flags := {}
var _last_progress := 0.0
var _stalled := false
var _goal := ""
var _poll_t := 0.0
var _fps_t := 0.0
var _frames := 0
var _worst := 0.0
var _sum := 0.0
var _seen_hunt := {"chases": 0, "hunts": 0}


static func event(kind: String, data := {}) -> void:
	if not GameSettings.playtest_log or _dev:
		return
	if _f == null:
		_open()
	if _f == null:
		return
	var line := {"ms": Time.get_ticks_msec() - _t0, "ct": snappedf(_chapter_t, 0.1), "e": kind}
	line.merge(data)
	_f.store_line(JSON.stringify(line))
	_f.flush()


static func _open() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var names := []
	for n in DirAccess.get_files_at(DIR):
		if n.begins_with("session_"):
			names.append(n)
	names.sort()
	while names.size() >= KEEP:
		DirAccess.remove_absolute(DIR + "/" + names.pop_front())
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	_f = FileAccess.open("%s/session_%s.jsonl" % [DIR, stamp], FileAccess.WRITE)
	_t0 = Time.get_ticks_msec()


func setup(chapter) -> void:
	c = chapter
	GameSettings.ensure_loaded()
	var args := OS.get_cmdline_user_args()
	_dev = not args.is_empty() and not "--playtestlog" in args
	event("start", {"version": ProjectSettings.get_setting("application/config/version", "dev"),
		"os": OS.get_name(), "gpu": RenderingServer.get_video_adapter_name(),
		"screen": DisplayServer.window_get_size(), "cpus": OS.get_processor_count(),
		"quality": GameSettings.quality, "preset": GameSettings.preset, "args": OS.get_cmdline_user_args()})
	_goal = _goal_now()
	_last_progress = 0.0


func _goal_now() -> String:
	return c.story.goal() if c != null and c.story != null else ""


func _where() -> String:
	if c.hunt != null and c.player != null:
		return c.hunt._where(c.player.global_position)
	return ""


func _process(delta: float) -> void:
	if c == null:
		return
	_chapter_t = c.t
	# frame rate
	_frames += 1
	_sum += delta
	_worst = maxf(_worst, delta)
	_fps_t += delta
	if _fps_t >= FPS_EVERY:
		event("fps", {"avg": snappedf(_frames / _sum, 0.1), "worst": snappedf(1.0 / maxf(_worst, 0.0001), 0.1), "where": _where()})
		_fps_t = 0.0
		_frames = 0
		_sum = 0.0
		_worst = 0.0
	_poll_t -= delta
	if _poll_t > 0.0:
		return
	_poll_t = 0.5
	# progress: any flag that changed, or a new goal
	for k in c.flags:
		var v = c.flags[k]
		if v is Callable or k == "open":
			continue
		if not _flags.has(k) or _flags[k] != v:
			_flags[k] = v
			event("progress", {"flag": k, "value": str(v), "where": _where()})
			_mark_progress()
	var g := _goal_now()
	if g != _goal:
		_goal = g
		event("goal", {"goal": g})
	if c.hunt != null:
		var st: Dictionary = c.hunt.stats
		if st.chases > _seen_hunt.chases:
			event("chase", {"where": _where()})
		if st.hunts > _seen_hunt.hunts:
			event("hunt", {"where": _where()})
		_seen_hunt.chases = st.chases
		_seen_hunt.hunts = st.hunts
	if not _stalled and c.t - _last_progress > STALL_AFTER and not get_tree().paused:
		_stalled = true
		event("stall", {"goal": g, "where": _where(), "pockets": c.items.map(func(it): return it.id)})


func _mark_progress() -> void:
	_last_progress = c.t
	_stalled = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_note()


## Menus' Quit buttons and the window close both land here.
func quit_note() -> void:
	if is_instance_valid(c):
		event("quit", {"played": snappedf(c.t, 1.0), "goal": _goal})
