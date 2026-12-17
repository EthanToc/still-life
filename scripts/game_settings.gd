class_name GameSettings
## The player's settings, kept in user://settings.cfg and shared by every
## scene (all static, no autoload, so tools run with -s still compile):
##   look        mouse sensitivity (x the old fixed speed), invert Y, FOV
##   brightness  gamma on the finished picture (shaders/film.gdshader), set
##               on the first launch by the brightness check
##   sound       Master, Effects and Ambience bus volumes
##   keys        one or more keys per rebindable action (KEYS below)
## The menus (scripts/ui/) change the values, then call save() and apply().

const PATH := "user://settings.cfg"

## Rebindable actions, in the order the settings screen lists them.
const KEYS := [
	["move_forward", "Walk forward"],
	["move_back", "Walk back"],
	["move_left", "Step left"],
	["move_right", "Step right"],
	["sprint", "Run"],
	["crouch", "Crouch, hold breath"],
	["lean", "Lean"],
	["interact", "Use, open, take"],
	["flashlight", "Torch on / off"],
	["burst", "Torch burst"],
	["reload", "New battery"],
	["inventory", "Pockets"],
	["notes", "Papers"],
]
## Keys you can't bind: Escape opens the pause menu, F-keys are dev tools.
const RESERVED := [KEY_ESCAPE, KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6,
	KEY_F7, KEY_F8, KEY_F9, KEY_F10, KEY_F11, KEY_F12]

## Gamepad buttons you can change, with their usual (Xbox-style) buttons. The
## sticks, triggers and Start are fixed: left stick walks, right stick looks,
## right trigger grabs and drags (the left mouse button), left trigger throws
## (the right one), Start pauses, B goes back in menus.
const PAD_KEYS := ["sprint", "crouch", "lean", "interact", "flashlight", "burst", "reload", "inventory", "notes"]
const PAD_DEFAULTS := {
	"interact": JOY_BUTTON_A, "crouch": JOY_BUTTON_B, "flashlight": JOY_BUTTON_X, "inventory": JOY_BUTTON_Y,
	"sprint": JOY_BUTTON_LEFT_STICK, "lean": JOY_BUTTON_LEFT_SHOULDER, "burst": JOY_BUTTON_RIGHT_SHOULDER,
	"reload": JOY_BUTTON_DPAD_DOWN, "notes": JOY_BUTTON_BACK,
}
const PAD_NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_BACK: "Back",
	JOY_BUTTON_START: "Start", JOY_BUTTON_LEFT_STICK: "Stick press", JOY_BUTTON_RIGHT_STICK: "R press",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_DPAD_UP: "D-pad up",
	JOY_BUTTON_DPAD_DOWN: "D-pad down", JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right",
	JOY_BUTTON_GUIDE: "Guide", JOY_BUTTON_MISC1: "Share",
}
## Graphics presets (Settings > Graphics). Low is for a Steam Deck or an old
## laptop: hard shadows, one shadowed house lamp at a time, no beam haze.
const PRESET_ORDER := ["low", "medium", "high"]
const PRESETS := {
	"low": {"quality": 0, "shadow_lights": 1, "haze": false, "detail_range": 14.0, "fog": 70},
	"medium": {"quality": 1, "shadow_lights": 2, "haze": true, "detail_range": 0.0, "fog": 160},
	"high": {"quality": 2, "shadow_lights": 2, "haze": true, "detail_range": 0.0, "fog": 280},
}
const STICK_PX := 1300.0   # look speed at full right-stick push, in mouse pixels per second

const SENS_BASE := 0.0022   # radians per mouse pixel at sensitivity 1.0

static var sensitivity := 1.0     # 0.2 .. 3.0
static var invert_y := false
static var nudge := true          # big moments ease your view toward them
static var fov := 72.0            # 60 .. 95
static var brightness := 1.0      # gamma, 0.6 .. 1.8
static var fullscreen := true     # borderless full screen (Alt+Enter toggles)
static var smooth_light := true   # torch/lamp light shades smoothly, no dither (shaders read the global)
static var smooth_night := false  # true: the no-torch night vision loses its dither too
## Looks to try (Ethan, 2026-12-10): ways to hide the creature again now the
## light is smooth and the disguises truer. Tight torch and edge dither on by default (Ethan, 2026-12-10), the rest off; scripts/looks.gd
## and scripts/screen.gd read them every frame.
static var ps1 := false           # PS1 look: low res, vertex snap, affine warp, colour depth, short sight
static var tight_torch := true   # narrow beam, light gone past ~14 m
static var edge_dither := false   # dither only where light gives out and on the creature's dim parts
static var clutter := false       # clutter and extra shadows round the hiding spots
static var skin_match := false    # the creature's hide matches what it copies, tells only up close
static var lens := false          # stronger grain and vignette, off-centre lens blur
static var bob := 1.0             # head bob strength, 0 = still (comfort)
static var shake_amt := 1.0       # camera shake strength, 0 = none (comfort)
static var grain_amt := 1.0       # film grain strength, 0 .. 1.5
static var fear_fx := true         # fear: heartbeat pulse, narrowing sight and a shaking torch hand while it hunts you (scripts/immersion.gd)
static var reduce_flicker := false  # dying torch dims steadily instead of flickering
static var torch_hold := false    # torch is on only while the key is held
static var sprint_toggle := false # run key toggles instead of hold
static var quality := 2           # shadow detail: 0 low, 1 medium, 2 high
static var vsync := true
static var fps_cap := 0           # 0 = no cap
static var playtest_log := true   # keep the quiet playtest notes in user://playtest/ (scripts/playtest.gd)
static var preset := "high"       # graphics preset last picked: low, medium, high, or custom once a piece is changed (PRESETS)
static var shadow_lights := 2     # how many house lamps cast shadows at once (scripts/looks.gd)
static var detail_range := 0.0      # metres past which small props (under half a metre) aren't drawn; 0 = always (scripts/looks.gd)
static var haze := true           # the torch's hazy beam
static var fog_puffs := 280       # soft fog puffs drawn in the open farm (scripts/farm_fog.gd); follows the preset
## One switch for the whole lighting style (Ethan, 2026-12-11). Dither: smooth
## where the torch is bright, ordered dither where light is dim, on the
## creature's dim parts and in the no-torch night vision. Smooth: no dither
## anywhere. Live; F-less quick key `;` and a button in the ` debug menu.
static var dither := false   # Ethan 2026-12-12: no dithered lighting in the game; always smooth
static var calibrated := false    # the brightness check has been done
static var volume := {"Master": 1.0, "Effects": 1.0, "Ambience": 1.0}
static var keys := {}             # action -> [physical keycodes]; empty = project defaults
static var pad := {}              # action -> [gamepad button indexes] you changed; others use PAD_DEFAULTS
static var pad_sens := 1.0        # right stick look speed, 0.3 .. 3.0
static var pad_active := false    # the last thing you pressed was on a gamepad: prompts show its buttons

static var _loaded := false
static var _defaults := {}
static var _ui_defaults := {}     # ui_* action -> its built-in events        # action -> [physical keycodes] from project.godot


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	for k in KEYS:
		_defaults[k[0]] = _keys_of(k[0])
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		sensitivity = clampf(float(cf.get_value("look", "sensitivity", sensitivity)), 0.2, 3.0)
		invert_y = bool(cf.get_value("look", "invert_y", invert_y))
		nudge = bool(cf.get_value("look", "nudge", nudge))
		fov = clampf(float(cf.get_value("look", "fov", fov)), 60.0, 95.0)
		brightness = clampf(float(cf.get_value("picture", "brightness", brightness)), 0.6, 1.8)
		calibrated = bool(cf.get_value("picture", "calibrated", false))
		fullscreen = bool(cf.get_value("picture", "fullscreen", fullscreen))
		smooth_light = bool(cf.get_value("picture", "smooth_light", smooth_light))
		smooth_night = bool(cf.get_value("picture", "smooth_night", smooth_night))
		ps1 = bool(cf.get_value("looks", "ps1", ps1))
		tight_torch = bool(cf.get_value("looks", "tight_torch", tight_torch))
		clutter = bool(cf.get_value("looks", "clutter", clutter))
		skin_match = bool(cf.get_value("looks", "skin_match", skin_match))
		lens = bool(cf.get_value("looks", "lens", lens))
		bob = clampf(float(cf.get_value("comfort", "bob", bob)), 0.0, 1.0)
		shake_amt = clampf(float(cf.get_value("comfort", "shake", shake_amt)), 0.0, 1.0)
		grain_amt = clampf(float(cf.get_value("comfort", "grain", grain_amt)), 0.0, 1.5)
		fear_fx = bool(cf.get_value("comfort", "fear_fx", fear_fx))
		reduce_flicker = bool(cf.get_value("comfort", "reduce_flicker", reduce_flicker))
		torch_hold = bool(cf.get_value("comfort", "torch_hold", torch_hold))
		sprint_toggle = bool(cf.get_value("comfort", "sprint_toggle", sprint_toggle))
		vsync = bool(cf.get_value("picture", "vsync", vsync))
		quality = clampi(int(cf.get_value("picture", "quality", quality)), 0, 2)
		fps_cap = int(cf.get_value("picture", "fps_cap", fps_cap))
		playtest_log = bool(cf.get_value("picture", "playtest_log", playtest_log))
		preset = str(cf.get_value("picture", "preset", preset))
		if PRESETS.has(preset):
			fog_puffs = PRESETS[preset].fog
		shadow_lights = clampi(int(cf.get_value("picture", "shadow_lights", shadow_lights)), 0, 3)
		haze = bool(cf.get_value("picture", "haze", haze))
		detail_range = clampf(float(cf.get_value("picture", "detail_range", detail_range)), 0.0, 60.0)
		for b in volume:
			volume[b] = clampf(float(cf.get_value("sound", b, 1.0)), 0.0, 1.0)
		pad_sens = clampf(float(cf.get_value("look", "pad_sens", pad_sens)), 0.3, 3.0)
		for a in PAD_KEYS:
			var pv = cf.get_value("pad", a, []) if cf.has_section_key("pad", a) else []
			if pv is Array and not pv.is_empty():
				pad[a] = (pv as Array).map(func(e): return int(e))
		for k in KEYS:
			var v = cf.get_value("keys", k[0], []) if cf.has_section_key("keys", k[0]) else []
			if v is Array and not v.is_empty():
				keys[k[0]] = (v as Array).map(func(e): return int(e))
	apply()


static func save() -> void:
	var cf := ConfigFile.new()
	cf.set_value("look", "sensitivity", sensitivity)
	cf.set_value("look", "invert_y", invert_y)
	cf.set_value("look", "nudge", nudge)
	cf.set_value("look", "fov", fov)
	cf.set_value("picture", "brightness", brightness)
	cf.set_value("picture", "calibrated", calibrated)
	cf.set_value("picture", "fullscreen", fullscreen)
	cf.set_value("picture", "smooth_light", smooth_light)
	cf.set_value("picture", "smooth_night", smooth_night)
	cf.set_value("picture", "dither", dither)
	cf.set_value("looks", "ps1", ps1)
	cf.set_value("looks", "tight_torch", tight_torch)
	cf.set_value("looks", "edge_dither", edge_dither)
	cf.set_value("looks", "clutter", clutter)
	cf.set_value("looks", "skin_match", skin_match)
	cf.set_value("looks", "lens", lens)
	cf.set_value("comfort", "bob", bob)
	cf.set_value("comfort", "shake", shake_amt)
	cf.set_value("comfort", "grain", grain_amt)
	cf.set_value("comfort", "fear_fx", fear_fx)
	cf.set_value("comfort", "reduce_flicker", reduce_flicker)
	cf.set_value("comfort", "torch_hold", torch_hold)
	cf.set_value("comfort", "sprint_toggle", sprint_toggle)
	cf.set_value("picture", "vsync", vsync)
	cf.set_value("picture", "quality", quality)
	cf.set_value("picture", "fps_cap", fps_cap)
	cf.set_value("picture", "playtest_log", playtest_log)
	cf.set_value("picture", "preset", preset)
	cf.set_value("picture", "shadow_lights", shadow_lights)
	cf.set_value("picture", "haze", haze)
	cf.set_value("picture", "detail_range", detail_range)
	for b in volume:
		cf.set_value("sound", b, volume[b])
	cf.set_value("look", "pad_sens", pad_sens)
	for a in keys:
		cf.set_value("keys", a, keys[a])
	for a in pad:
		cf.set_value("pad", a, pad[a])
	cf.save(PATH)


static func set_preset(name: String) -> void:
	if not PRESETS.has(name):
		return
	preset = name
	quality = PRESETS[name].quality
	shadow_lights = PRESETS[name].shadow_lights
	haze = PRESETS[name].haze
	fog_puffs = PRESETS[name].fog
	detail_range = PRESETS[name].detail_range
	apply()


static func apply() -> void:
	# the master switch decides both: the old two toggles are no longer in the menu
	smooth_light = true
	smooth_night = true
	dither = false
	edge_dither = false
	RenderingServer.global_shader_parameter_set("smooth_light", 1.0)
	RenderingServer.global_shader_parameter_set("smooth_night", 1.0 if smooth_night else 0.0)
	var g := RenderingServer.global_shader_parameter_set
	g.call("ps1", 1.0 if ps1 else 0.0)
	g.call("ps1_snap", 1.0)
	g.call("ps1_affine", 0.6)
	g.call("fog_end", 11.0 if ps1 else 0.0)
	g.call("torch_cone", 19.0 if tight_torch else 27.0)
	g.call("torch_fall", 14.0 if tight_torch else 0.0)
	g.call("edge_dither", 0.0)
	g.call("skin_match", 1.0 if skin_match else 0.0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = fps_cap
	var q: RenderingServer.ShadowQuality = [RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][quality]
	RenderingServer.positional_soft_shadow_filter_set_quality(q)
	RenderingServer.directional_soft_shadow_filter_set_quality(q)
	apply_audio()
	apply_keys()


## Full screen or a plain window. Godot's fullscreen mode is borderless at
## the desktop size on Windows, which keeps the mouse capture and alt-tab
## happy; screen.gd rescales the picture to the largest whole number.
static func apply_display() -> void:
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() == mode:
		return
	DisplayServer.window_set_mode(mode)
	if not fullscreen:
		DisplayServer.window_set_size(Vector2i(1280, 720))
		var scr := DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
		DisplayServer.window_set_position((scr - Vector2i(1280, 720)) / 2)


static func toggle_fullscreen() -> void:
	fullscreen = not fullscreen
	apply_display()
	save()


## Radians of turn per pixel of mouse travel.
static func look_speed() -> float:
	ensure_loaded()
	return SENS_BASE * sensitivity


# ------------------------------------------------------------ sound

## Buses: Effects and Ambience both feed Master. Game sounds land on Effects
## (route() moves anything left on Master there); the chase and room-reverb
## buses feed Effects too (parent_bus()); ambience beds play on Ambience.
static func apply_audio() -> void:
	_bus("Effects")
	_bus("Ambience")
	for b in volume:
		var i := AudioServer.get_bus_index(b)
		if i >= 0:
			var v: float = volume[b]
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
			AudioServer.set_bus_mute(i, v <= 0.001)


static func _bus(n: String) -> int:
	var i := AudioServer.get_bus_index(n)
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, n)
		AudioServer.set_bus_send(i, "Master")
	return i


## The bus a new game bus should send to (instead of Master).
static func parent_bus() -> String:
	return "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"


## A sound player was just added somewhere: game sounds still on Master go
## to Effects. screen.gd calls this for every node added.
static func route(n: Node) -> void:
	if not is_instance_valid(n) or n.has_meta("ui_sound"):
		return
	if (n is AudioStreamPlayer or n is AudioStreamPlayer3D or n is AudioStreamPlayer2D) and n.bus == &"Master":
		n.bus = &"Effects"


# ------------------------------------------------------------ keys

static func apply_keys() -> void:
	for k in KEYS:
		var a: String = k[0]
		if not InputMap.has_action(a):
			InputMap.add_action(a, 0.5)
		var want: Array = keys.get(a, _defaults.get(a, []))
		InputMap.action_erase_events(a)
		for code in want:
			var ev := InputEventKey.new()
			ev.physical_keycode = code
			InputMap.action_add_event(a, ev)
	_pad_actions()
	_menu_keys()


## Gamepad: the stick axes join the walk actions, buttons join the rest, and
## look / grab / throw actions exist for the sticks and triggers.
static func _pad_actions() -> void:
	for pair in [["move_left", JOY_AXIS_LEFT_X, -1.0], ["move_right", JOY_AXIS_LEFT_X, 1.0],
			["move_forward", JOY_AXIS_LEFT_Y, -1.0], ["move_back", JOY_AXIS_LEFT_Y, 1.0],
			["look_left", JOY_AXIS_RIGHT_X, -1.0], ["look_right", JOY_AXIS_RIGHT_X, 1.0],
			["look_up", JOY_AXIS_RIGHT_Y, -1.0], ["look_down", JOY_AXIS_RIGHT_Y, 1.0],
			["grab", JOY_AXIS_TRIGGER_RIGHT, 1.0], ["throw", JOY_AXIS_TRIGGER_LEFT, 1.0]]:
		var a: String = pair[0]
		if not InputMap.has_action(a):
			InputMap.add_action(a, 0.5)
		elif a.begins_with("look_") or a in ["grab", "throw"]:
			InputMap.action_erase_events(a)
		if a.begins_with("look_"):
			InputMap.action_set_deadzone(a, 0.2)
		elif a.begins_with("move_"):
			InputMap.action_set_deadzone(a, 0.25)
		var ev := InputEventJoypadMotion.new()
		ev.axis = pair[1]
		ev.axis_value = pair[2]
		InputMap.action_add_event(a, ev)
	for a in PAD_KEYS:
		for b in pad_for(a):
			var ev := InputEventJoypadButton.new()
			ev.button_index = b
			InputMap.action_add_event(a, ev)


static func pad_for(action: String) -> Array:
	if pad.has(action):
		return pad[action]
	return [PAD_DEFAULTS[action]] if PAD_DEFAULTS.has(action) else []


static func pad_name(b: int) -> String:
	return PAD_NAMES.get(b, "Button %d" % b)


## Rebind a gamepad button; another action using it gets this one's old button (a swap).
static func bind_pad(action: String, button: int) -> String:
	var old: Array = pad_for(action).duplicate()
	var swapped := ""
	for a in PAD_KEYS:
		if a != action and button in pad_for(a):
			var theirs: Array = pad_for(a).duplicate()
			theirs.erase(button)
			if theirs.is_empty() and not old.is_empty() and old[0] != button:
				theirs.append(old[0])
			pad[a] = theirs
			for k in KEYS:
				if k[0] == a:
					swapped = k[1]
	pad[action] = [button]
	apply_keys()
	return swapped


static func reset_pad() -> void:
	pad.clear()
	apply_keys()


## Escape, or Start on a pad: the pause menu. Back also takes B.
static func is_pause(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo and event.keycode == KEY_ESCAPE
	return event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START


static func is_back(event: InputEvent) -> bool:
	return is_pause(event) or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B)


## Called with every input event (screen.gd) so prompts name the right buttons.
static func note_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.6):
		pad_active = true
	elif event is InputEventKey or (event is InputEventMouseButton and event.pressed):
		pad_active = false


## Menus move with the same keys you walk with (W/S up and down, A/D change
## a value) and pick with the use key, on top of the arrows, Enter and Space.
static func _menu_keys() -> void:
	for pair in [["ui_up", "move_forward"], ["ui_down", "move_back"], ["ui_left", "move_left"],
			["ui_right", "move_right"], ["ui_accept", "interact"]]:
		var ui: String = pair[0]
		if not _ui_defaults.has(ui):
			_ui_defaults[ui] = InputMap.action_get_events(ui).duplicate()
		InputMap.action_erase_events(ui)
		for e in _ui_defaults[ui]:
			InputMap.action_add_event(ui, e)
		for code in keys.get(pair[1], _defaults.get(pair[1], [])):
			var ev := InputEventKey.new()
			ev.physical_keycode = code
			InputMap.action_add_event(ui, ev)


static func keys_for(action: String) -> Array:
	ensure_loaded()
	return keys.get(action, _defaults.get(action, []))


## "C / Ctrl"
static func key_text(action: String, keyboard_only := false) -> String:
	if pad_active and not keyboard_only:
		if action.begins_with("move_"):
			return "L stick"
		if action in PAD_KEYS:
			var pn := []
			for b in pad_for(action):
				pn.append(pad_name(b))
			if not pn.is_empty():
				return " / ".join(pn)
	var names := []
	for code in keys_for(action):
		names.append(key_name(code))
	return " / ".join(names) if not names.is_empty() else "(none)"


static func key_name(code: int) -> String:
	var s := ""
	if DisplayServer.get_name() != "headless":   # a headless run has no keyboard layout
		s = OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(code))
	if s == "":
		s = OS.get_keycode_string(code)
	return s if s != "" else "?"


## Bind `code` as the action's only key. Another action using that key gets
## this action's old main key in its place (a swap), so nothing is left
## without a key. Returns the label of the action that was swapped, or "".
static func bind(action: String, code: int) -> String:
	ensure_loaded()
	var old: Array = keys_for(action).duplicate()
	var swapped := ""
	for k in KEYS:
		var other: String = k[0]
		if other == action:
			continue
		var theirs: Array = keys_for(other).duplicate()
		if code in theirs:
			theirs.erase(code)
			if theirs.is_empty() and not old.is_empty() and old[0] != code:
				theirs.append(old[0])
			keys[other] = theirs
			swapped = k[1]
	keys[action] = [code]
	apply_keys()
	return swapped


static func reset_keys() -> void:
	keys.clear()
	apply_keys()


static func _keys_of(action: String) -> Array:
	var out := []
	if InputMap.has_action(action):
		for e in InputMap.action_get_events(action):
			if e is InputEventKey:
				out.append(e.physical_keycode if e.physical_keycode != 0 else e.keycode)
	return out
