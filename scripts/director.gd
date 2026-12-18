class_name Director
extends Node
## Tension director (pacing doc, 2026-12-07). Sits above the creature AI
## and decides WHEN it may act, not how: Left 4 Dead's build / peak / fade /
## relax loop plus Alien: Isolation's menace gauge.
##
## - intensity 0..1 rises with what you sense of it (heard nearby, seen,
##   hunted, chased, bursts, your own loud actions) and decays slowly, but
##   never while a hunt or chase runs.
## - BUILD: hunts and watching allowed. PEAK: intensity > 0.8, held 3-5 s.
##   FADE: no new hunts until intensity < 0.4. RELAX: at least 90 s with no
##   hunts, and it withdraws to a far disguise; soft shifts still happen.
## - menace rises while it's within ~8 m and you can hear or see it; at the
##   top it breaks off and goes "backstage" (a far disguise).
## - struggling (3 deaths in 5 min, or 8 min without progress): relax 1.4x
##   as long, a quarter of hunts skipped, until the next bit of progress.
## F11 shows the overlay. Intensity is logged once a second to
## user://tension_log.csv for charting against the plan.

enum Phase { BUILD, PEAK, FADE, RELAX }
const PHASE_NAMES := ["BUILD", "PEAK", "FADE", "RELAX"]
const RELAX_SECS := 50.0   # Ethan 2026-12-12: more aggressive (was 90)
const MENACE_RANGE := 8.0
const MENACE_TOP := 1.0

var game
var phase := Phase.BUILD
var intensity := 0.0
var menace := 0.0
var phase_t := 0.0
var relax_len := RELAX_SECS
var last_block := ""
var _deaths: Array = []          # times of recent deaths
var _since_progress := 0.0
var _log_t := 0.0
var _clock := 0.0
var _log: FileAccess
var _overlay: Label


func setup(g) -> void:
	game = g
	_log = FileAccess.open("user://tension_log.csv", FileAccess.WRITE)
	if _log != null:
		_log.store_line("t,intensity,menace,phase")
	var layer := CanvasLayer.new()
	layer.layer = 50
	# window resolution, outside the 320x180 game SubViewport: a layer on the
	# root window itself (a custom_viewport layer inside the game corrupted
	# memory at quit)
	get_tree().root.add_child.call_deferred(layer)
	tree_exiting.connect(layer.queue_free)
	_overlay = Label.new()
	_overlay.position = Vector2(8, 120)
	_overlay.add_theme_font_size_override("font_size", 12)
	_overlay.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6))
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.visible = false
	layer.add_child(_overlay)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		_overlay.visible = not _overlay.visible


# ------------------------------------------------------------ what you sense

## Bump intensity: something happened you'd feel.
func add(amount: float) -> void:
	intensity = clampf(intensity + amount, 0.0, 1.0)


func on_progress() -> void:
	_since_progress = 0.0
	if relax_len > RELAX_SECS:
		relax_len = RELAX_SECS


func on_death() -> void:
	_deaths.append(_clock)


func struggling() -> bool:
	var recent := _deaths.filter(func(t): return _clock - t < 300.0)
	return recent.size() >= 3 or _since_progress > 480.0


## A scripted beat (or anything that must end in a breather) is over.
func force_relax() -> void:
	_set_phase(Phase.RELAX)


# ------------------------------------------------------------ gates

## May a systemic hunt start now? Sets last_block when not.
func can_hunt() -> bool:
	if phase != Phase.BUILD:
		last_block = "phase " + PHASE_NAMES[phase]
		return false
	if struggling() and randf() < 0.25:
		last_block = "easing off (struggling)"
		return false
	last_block = ""
	return true


## May it go and stand watching you?
func can_watch() -> bool:
	return phase == Phase.BUILD


func _set_phase(p: int) -> void:
	phase = p
	phase_t = 0.0
	if p == Phase.RELAX:
		relax_len = RELAX_SECS * (1.4 if struggling() else 1.0)
		_withdraw_all()


func _withdraw_all() -> void:
	for m in game.mimics:
		if is_instance_valid(m) and m.has_method("withdraw"):
			m.withdraw()


# ------------------------------------------------------------ tick

func _process(delta: float) -> void:
	if game == null or game.player == null or game.state != game.PLAYING:
		return
	_clock += delta
	_since_progress += delta
	phase_t += delta
	var active := false
	var near := false
	for m in game.mimics:
		if not is_instance_valid(m):
			continue
		if m.state in [Mimic.State.HUNTING, Mimic.State.CHASING]:
			active = true
		if m.state == Mimic.State.CHASING:
			add(delta * 0.25)
		elif m.state == Mimic.State.HUNTING:
			add(delta * 0.03)
		var d: float = game.flat_dist(m.global_position, game.player.global_position)
		if d < MENACE_RANGE and m.moving():
			# out of disguise near you: can you hear or see it?
			var seen: bool = game.is_mimic_seen(m)
			var heard: bool = game.router != null and game.router.route(m.global_position)[2] > 0.5 and m.state != Mimic.State.WATCHING
			if seen or heard:
				near = true
				add(delta * (0.12 if seen else 0.04))
	if near:
		menace = minf(menace + delta / 40.0, MENACE_TOP)
	else:
		menace = maxf(menace - delta / 40.0, 0.0)
	if menace >= MENACE_TOP and phase != Phase.RELAX:
		# it's been on top of you long enough: it backs off for a while
		menace = 0.5
		_set_phase(Phase.RELAX)
	if not active:
		intensity = maxf(intensity - delta / 60.0, 0.0)
	match phase:
		Phase.BUILD:
			if intensity > 0.8:
				_set_phase(Phase.PEAK)
		Phase.PEAK:
			if phase_t > 4.0 and not active:
				_set_phase(Phase.FADE)
		Phase.FADE:
			if intensity < 0.5 and not active:
				_set_phase(Phase.RELAX)
		Phase.RELAX:
			if phase_t > relax_len and not active:
				_set_phase(Phase.BUILD)
	_log_t -= delta
	if _log_t <= 0.0:
		_log_t = 1.0
		if _log != null:
			_log.store_line("%.0f,%.3f,%.3f,%s" % [_clock, intensity, menace, PHASE_NAMES[phase]])
	if _overlay.visible:
		_overlay.text = "TENSION %s  %.0fs\nintensity %.2f  menace %.2f\nrelax %.0fs  struggling %s\nhunt blocked: %s" % [
			PHASE_NAMES[phase], phase_t, intensity, menace, relax_len, struggling(), last_block if last_block != "" else "-"]
