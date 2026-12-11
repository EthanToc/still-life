class_name SettingsMenu
extends Control
## Settings, written into the back of Casey's journal. One spread, three
## short groups: Controls and View on the left, Sound on the right, Back at
## the foot. "Keys: change..." turns the page to the keys (a key per line
## over both pages). Mouse or keys: W/S or arrows move, A/D or arrows change
## a value, E or Enter picks, Esc goes back. Changes apply at once and are
## saved when you leave. Brightness opens the brightness check (signal).

signal closed
signal brightness

## (what changed) -> push live settings into the running game: the film
## shader's brightness and the camera's field of view. Set by Menus.
var on_apply := Callable()

const ROW := 14.0
const LABEL_W := 64.0

var _main: Control          # the settings spread
var _keys: Control          # the keys spread
var _looks: Control         # looks to try (hiding the creature)
var _looks_first: Control
var _main_first: Control
var _keys_first: Control
var _note: Label
var _key_buttons := {}      # action -> Button
var _display: Button
var _cap_btn: Button
var _quality_btn: Button
var _waiting := ""          # action waiting for a key press
var _pad_mode := false      # the keys page shows and changes gamepad buttons
var _pad_btn: Button
var _gfx: Control           # graphics: preset, shadows, vsync, frame cap
var _gfx_first: Control
var _preset_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.journal()
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	UIKit.full_rect(self, Color(0, 0, 0, 0.55))
	_build_main()
	_build_keys()
	_keys.visible = false
	_build_looks()
	_looks.visible = false
	_build_gfx()
	_gfx.visible = false


func _build_main() -> void:
	_main = _spread()
	var pages := PaperArt.journal(_main)
	var left := _column(pages[0])
	var right := _column(pages[1])
	_head(left, "Controls")
	_main_first = _slider(left, "Mouse speed", 0.2, 3.0, 0.1, GameSettings.sensitivity,
		func(v): GameSettings.sensitivity = v, func(v): return "%.1f" % v)
	_toggle(left, "Invert mouse", func(): return GameSettings.invert_y,
		func(on): GameSettings.invert_y = on)
	_action(left, "Keys", "change...", func(): _show_keys())
	_action(left, "Looks, comfort", "change...", func(): _show_looks())
	_head(left, "View")
	_slider(left, "Field of view", 60.0, 95.0, 1.0, GameSettings.fov,
		func(v): GameSettings.fov = v, func(v): return "%d" % int(v))
	_slider(left, "Brightness", 0.6, 1.8, 0.1, GameSettings.brightness,
		func(v): GameSettings.brightness = v; GameSettings.calibrated = true,
		func(v): return "%d" % roundi((v - 0.6) / 1.2 * 10.0))
	_toggle(left, "Smooth light", func(): return GameSettings.smooth_light,
		func(on): GameSettings.smooth_light = on; GameSettings.apply())
	_toggle(left, "Smooth night sight", func(): return GameSettings.smooth_night,
		func(on): GameSettings.smooth_night = on; GameSettings.apply())
	_toggle(left, "Guide my eyes", func(): return GameSettings.nudge,
		func(on): GameSettings.nudge = on)
	_head(right, "Sound")
	for b in [["Master", "Everything"], ["Effects", "Sounds"], ["Ambience", "Night, weather"]]:
		var bus: String = b[0]
		_slider(right, b[1], 0.0, 1.0, 0.1, GameSettings.volume[bus],
			func(v): GameSettings.volume[bus] = v; GameSettings.apply_audio(),
			func(v): return "%d" % roundi(v * 10.0))
	_head(right, "Display")
	_display = _action(right, "Screen", _display_text(), func():
		GameSettings.fullscreen = not GameSettings.fullscreen
		GameSettings.apply_display()
		refresh_display())
	_action(right, "Graphics", "change...", func(): _show_gfx())
	var back := UIKit.button(pages[1], "Back", close)
	back.position = Vector2(96, 134)
	back.add_theme_font_size_override("font_size", 13)


func _display_text() -> String:
	return "full screen" if GameSettings.fullscreen else "window"


func refresh_display() -> void:
	if _display != null:
		_display.text = _display_text()


## Looks to try (Ethan, 2026-12-10): ways to hide the creature. Each its own
## switch so they can be compared; all off by default.
func _build_looks() -> void:
	_looks = _spread()
	var pages := PaperArt.journal(_looks)
	var left := _column(pages[0])
	var right := _column(pages[1])
	_head(left, "Looks to try")
	_looks_first = _toggle(left, "PS1 look", func(): return GameSettings.ps1,
		func(on): GameSettings.ps1 = on; GameSettings.apply())
	_toggle(left, "Tight torch", func(): return GameSettings.tight_torch,
		func(on): GameSettings.tight_torch = on; GameSettings.apply())
	_toggle(left, "Edge dither", func(): return GameSettings.edge_dither,
		func(on): GameSettings.edge_dither = on; GameSettings.apply())
	_toggle(left, "Clutter", func(): return GameSettings.clutter,
		func(on): GameSettings.clutter = on; GameSettings.apply())
	_toggle(left, "Matching skin", func(): return GameSettings.skin_match,
		func(on): GameSettings.skin_match = on; GameSettings.apply())
	_toggle(left, "Heavy lens", func(): return GameSettings.lens,
		func(on): GameSettings.lens = on; GameSettings.apply())
	_head(right, "Comfort")
	_slider(right, "Head bob", 0.0, 1.0, 0.1, GameSettings.bob,
		func(v): GameSettings.bob = v, func(v): return "%d" % roundi(v * 10.0))
	_slider(right, "Shake", 0.0, 1.0, 0.1, GameSettings.shake_amt,
		func(v): GameSettings.shake_amt = v, func(v): return "%d" % roundi(v * 10.0))
	_slider(right, "Film grain", 0.0, 1.5, 0.1, GameSettings.grain_amt,
		func(v): GameSettings.grain_amt = v, func(v): return "%d" % roundi(v / 1.5 * 10.0))
	_toggle(right, "Steady torch", func(): return GameSettings.reduce_flicker,
		func(on): GameSettings.reduce_flicker = on)
	_toggle(right, "Hold for torch", func(): return GameSettings.torch_hold,
		func(on): GameSettings.torch_hold = on)
	_toggle(right, "Toggle run", func(): return GameSettings.sprint_toggle,
		func(on): GameSettings.sprint_toggle = on)
	_slider(right, "Stick speed", 0.3, 3.0, 0.1, GameSettings.pad_sens,
		func(v): GameSettings.pad_sens = v, func(v): return "%.1f" % v)
	var back := UIKit.button(pages[1], "Back", func(): _show_main())
	back.position = Vector2(96, 134)
	back.add_theme_font_size_override("font_size", 13)


## Graphics: a preset (low suits a Steam Deck or an old laptop), then the
## pieces it sets, each still changeable.
func _build_gfx() -> void:
	_gfx = _spread()
	var pages := PaperArt.journal(_gfx)
	var left := _column(pages[0])
	var right := _column(pages[1])
	_head(left, "Graphics")
	_preset_btn = _action(left, "Preset", GameSettings.preset, func():
		var order := GameSettings.PRESET_ORDER
		var i := order.find(GameSettings.preset)
		GameSettings.set_preset(order[(i + 1) % order.size()])
		_refresh_gfx())
	_gfx_first = _preset_btn
	_quality_btn = _action(left, "Shadows", ["low", "medium", "high"][GameSettings.quality], func():
		GameSettings.quality = (GameSettings.quality + 1) % 3
		GameSettings.preset = "custom"
		GameSettings.apply()
		_refresh_gfx())
	_toggle(left, "Vsync", func(): return GameSettings.vsync,
		func(on): GameSettings.vsync = on; GameSettings.apply())
	_cap_btn = _action(left, "Frame cap", "off" if GameSettings.fps_cap == 0 else str(GameSettings.fps_cap), func():
		var caps := [0, 30, 60, 120]
		GameSettings.fps_cap = caps[(caps.find(GameSettings.fps_cap) + 1) % caps.size()]
		GameSettings.apply()
		_refresh_gfx())
	_head(right, "Playtest")
	_toggle(right, "Play notes", func(): return GameSettings.playtest_log,
		func(on): GameSettings.playtest_log = on)
	var note := Label.new()
	note.text = "A small file of what happened (deaths, where you got stuck, slow spots) is kept on this PC. It is never sent."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(120, 40)
	note.add_theme_font_size_override("font_size", 9)
	note.modulate = Color(1, 1, 1, 0.7)
	right.add_child(note)
	var back := UIKit.button(pages[1], "Back", func(): _show_main())
	back.position = Vector2(96, 134)
	back.add_theme_font_size_override("font_size", 13)


func _refresh_gfx() -> void:
	_preset_btn.text = GameSettings.preset
	_quality_btn.text = ["low", "medium", "high"][GameSettings.quality]
	_cap_btn.text = "off" if GameSettings.fps_cap == 0 else str(GameSettings.fps_cap)


func _build_keys() -> void:
	_keys = _spread()
	var pages := PaperArt.journal(_keys)
	var cols := [_column(pages[0]), _column(pages[1])]
	_head(cols[0], "Keys")
	_head(cols[1], "")
	var half := ceili(GameSettings.KEYS.size() / 2.0)
	for i in GameSettings.KEYS.size():
		var k: Array = GameSettings.KEYS[i]
		var a: String = k[0]
		var b := _action(cols[0 if i < half else 1], k[1], GameSettings.key_text(a, true), func(): _wait_for(a), 76.0)
		b.add_theme_font_override("font", PaperArt.font("typed"))
		b.add_theme_font_size_override("font_size", 8)
		_key_buttons[a] = b
		if i == 0:
			_keys_first = b
	var mouse := _row(cols[1], "Grab, throw", 72.0)
	var m := Label.new()
	m.text = "mouse L / R"
	m.add_theme_font_override("font", PaperArt.font("typed"))
	m.add_theme_font_size_override("font_size", 8)
	m.modulate = Color(1, 1, 1, 0.6)
	mouse.add_child(m)
	var foot := HBoxContainer.new()
	foot.position = Vector2(14, 134)
	foot.add_theme_constant_override("separation", 14)
	pages[0].add_child(foot)
	UIKit.button(foot, "Back", func(): _show_main()).add_theme_font_size_override("font_size", 13)
	UIKit.button(foot, "Usual keys", func():
		if _pad_mode:
			GameSettings.reset_pad()
		else:
			GameSettings.reset_keys()
		_refresh_keys()
		_note.text = "Back how they were.").add_theme_font_size_override("font_size", 13)
	_pad_btn = UIKit.button(foot, "Pad", func():
		_pad_mode = not _pad_mode
		_cancel_wait()
		_note.text = "Gamepad buttons. Sticks and triggers are fixed." if _pad_mode else "Keyboard keys.")
	_pad_btn.add_theme_font_size_override("font_size", 13)
	_note = Label.new()
	_note.position = Vector2(14, 136)
	_note.size = Vector2(126, 12)
	_note.add_theme_font_override("font", PaperArt.font("scrawl"))
	_note.add_theme_font_size_override("font_size", 11)
	_note.add_theme_color_override("font_color", Color(0.45, 0.12, 0.1))
	pages[1].add_child(_note)


func open() -> void:
	visible = true
	_show_main()


func close() -> void:
	if _waiting != "":
		_cancel_wait()
		return
	if _keys.visible or _looks.visible or _gfx.visible:
		_show_main()
		return
	GameSettings.save()
	visible = false
	closed.emit()


func _show_main() -> void:
	_cancel_wait()
	_keys.visible = false
	_looks.visible = false
	_gfx.visible = false
	_main.visible = true
	_main_first.grab_focus()


func _show_looks() -> void:
	_main.visible = false
	_looks.visible = true
	if _looks_first != null:
		_looks_first.grab_focus()


func _show_gfx() -> void:
	_main.visible = false
	_gfx.visible = true
	_refresh_gfx()
	_gfx_first.grab_focus()


func _show_keys() -> void:
	_main.visible = false
	_keys.visible = true
	_note.text = "Pick one, then press the new key."
	_refresh_keys()
	_keys_first.grab_focus()


# ------------------------------------------------------------ layout

func _spread() -> Control:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


func _column(page: Control) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.position = Vector2(14, 6)
	v.size = Vector2(124, 120)
	v.add_theme_constant_override("separation", 0)
	page.add_child(v)
	return v


func _head(col: VBoxContainer, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.y = 17
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	l.add_theme_font_override("font", PaperArt.font("scrawl"))
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", PaperArt.INK)
	col.add_child(l)


func _row(col: VBoxContainer, text: String, label_w := LABEL_W) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.custom_minimum_size.y = ROW
	r.add_theme_constant_override("separation", 4)
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.x = label_w
	l.clip_text = true
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 11)
	r.add_child(l)
	col.add_child(r)
	return r


func _slider(col: VBoxContainer, text: String, lo: float, hi: float, step: float, value: float,
		on_change: Callable, show: Callable) -> HSlider:
	var r := _row(col, text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(42, 8)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_ALL
	s.mouse_entered.connect(func(): s.grab_focus())
	r.add_child(s)
	var v := Label.new()
	v.text = show.call(value)
	v.custom_minimum_size.x = 14
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_theme_font_size_override("font_size", 11)
	r.add_child(v)
	s.value_changed.connect(func(x):
		on_change.call(x)
		if on_apply.is_valid():
			on_apply.call()
		v.text = show.call(x))
	return s


func _toggle(col: VBoxContainer, text: String, get_on: Callable, set_on: Callable) -> Button:
	var b: Button
	b = _action(col, text, "yes" if get_on.call() else "no", func():
		set_on.call(not get_on.call())
		b.text = "yes" if get_on.call() else "no")
	return b


func _action(col: VBoxContainer, text: String, button_text: String, on_press: Callable,
		label_w := LABEL_W) -> Button:
	var r := _row(col, text, label_w)
	var b := UIKit.button(r, button_text, on_press)
	b.custom_minimum_size.x = 50
	b.add_theme_font_size_override("font_size", 11)
	return b


# ------------------------------------------------------------ keys

func _wait_for(action: String) -> void:
	_cancel_wait()
	if _pad_mode and action not in GameSettings.PAD_KEYS:
		_note.text = "That one is the left stick."
		return
	_waiting = action
	_key_buttons[action].text = "press a button" if _pad_mode else "press a key"
	_note.text = "Esc to keep the old one."


func _cancel_wait() -> void:
	_waiting = ""
	_refresh_keys()


func _refresh_keys() -> void:
	for a in _key_buttons:
		if _pad_mode:
			var names := []
			for b in GameSettings.pad_for(a):
				names.append(GameSettings.pad_name(b))
			_key_buttons[a].text = " / ".join(names) if not names.is_empty() else ("L stick" if a.begins_with("move_") else "-")
		else:
			_key_buttons[a].text = GameSettings.key_text(a, true)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _waiting != "" and _pad_mode and event is InputEventJoypadButton and event.pressed:
		get_viewport().set_input_as_handled()
		var pa := _waiting
		_waiting = ""
		var psw := GameSettings.bind_pad(pa, event.button_index)
		_refresh_keys()
		_note.text = ("Swapped with \"%s\"." % psw) if psw != "" else "Done."
		_key_buttons[pa].grab_focus()
		return
	if _waiting != "" and _pad_mode and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_cancel_wait()
		return
	if _waiting != "" and not _pad_mode and event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if code == KEY_ESCAPE:
			_note.text = ""
			_cancel_wait()
			return
		if code in GameSettings.RESERVED:
			_note.text = "The game needs that one."
			return
		var a := _waiting
		_waiting = ""
		var swapped := GameSettings.bind(a, code)
		_refresh_keys()
		_note.text = ("Swapped with \"%s\"." % swapped) if swapped != "" else "Done."
		_key_buttons[a].grab_focus()
		return
	if GameSettings.is_back(event):
		get_viewport().set_input_as_handled()
		close()
