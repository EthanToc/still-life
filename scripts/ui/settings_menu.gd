class_name SettingsMenu
extends Control
## Settings, typed on a sheet of paper: look, picture, sound and keys.
## Changes take effect at once and are saved when you leave (Esc or Back).
## Brightness opens the brightness check again (signal `brightness`).

signal closed
signal brightness

var _rows: VBoxContainer
var _scroll: ScrollContainer
var _note: Label
var _key_buttons := {}     # action -> Button
var _waiting := ""         # action waiting for a key press
var _first: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.paper()
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	UIKit.full_rect(self, Color(0, 0, 0, 0.6))
	var sheet := ColorRect.new()
	sheet.color = UIKit.PAPER
	sheet.position = Vector2(24, 6)
	sheet.size = Vector2(272, 168)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sheet)
	# centred: the film look softens and darkens the corners
	var head := UIKit.label(sheet, "SETTINGS", Vector2(0, 4))
	head.size = Vector2(272, 10)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(8, 16)
	_scroll.size = Vector2(258, 126)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	sheet.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.custom_minimum_size.x = 250
	_rows.add_theme_constant_override("separation", 0)
	_scroll.add_child(_rows)

	_head("Look")
	_first = _slider("Mouse sensitivity", 0.2, 3.0, 0.05, GameSettings.sensitivity,
		func(v): GameSettings.sensitivity = v, func(v): return "%.2f" % v)
	_toggle("Invert mouse up / down", func(): return GameSettings.invert_y,
		func(on): GameSettings.invert_y = on)
	_toggle("Turn my view toward big moments", func(): return GameSettings.nudge,
		func(on): GameSettings.nudge = on)
	_slider("Field of view", 60.0, 95.0, 1.0, GameSettings.fov,
		func(v): GameSettings.fov = v, func(v): return "%d" % int(v))
	_head("Picture")
	var br := _row("Brightness")
	UIKit.button(br, "Check brightness...", func(): brightness.emit())
	_head("Sound")
	for b in [["Master", "Everything"], ["Effects", "Sound effects"], ["Ambience", "Night and weather"]]:
		var bus: String = b[0]
		_slider(b[1], 0.0, 1.0, 0.05, GameSettings.volume[bus],
			func(v): GameSettings.volume[bus] = v; GameSettings.apply_audio(),
			func(v): return "%d%%" % roundi(v * 100.0))
	_head("Keys  (click one, then press the new key)")
	for k in GameSettings.KEYS:
		var a: String = k[0]
		var r := _row(k[1])
		var b := UIKit.button(r, GameSettings.key_text(a), func(): _wait_for(a))
		b.custom_minimum_size.x = 90
		_key_buttons[a] = b
	var fixed := _row("Grab / drag, throw")
	UIKit.label(fixed, "Left / right mouse").modulate = Color(1, 1, 1, 0.6)

	var foot := HBoxContainer.new()
	foot.position = Vector2(8, 152)
	foot.size = Vector2(258, 12)
	foot.add_theme_constant_override("separation", 10)
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	sheet.add_child(foot)
	UIKit.button(foot, "Back", close)
	UIKit.button(foot, "Default keys", func():
		GameSettings.reset_keys()
		_refresh_keys()
		_note.text = "Keys back to how they came.")
	_note = UIKit.label(sheet, "", Vector2(0, 143))
	_note.size = Vector2(272, 10)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.add_theme_color_override("font_color", UIKit.INK_DIM)


func open() -> void:
	visible = true
	_waiting = ""
	_note.text = ""
	_refresh_keys()
	_scroll.scroll_vertical = 0
	_first.grab_focus()


func close() -> void:
	if _waiting != "":
		_cancel_wait()
		return
	GameSettings.save()
	visible = false
	closed.emit()


func _head(text: String) -> void:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_color_override("font_color", UIKit.INK_DIM)
	l.custom_minimum_size.y = 13
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_rows.add_child(l)


func _row(text: String) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 4)
	r.custom_minimum_size.y = 10
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.x = 122
	l.clip_text = true
	r.add_child(l)
	_rows.add_child(r)
	return r


func _slider(text: String, lo: float, hi: float, step: float, value: float,
		on_change: Callable, show: Callable) -> HSlider:
	var r := _row(text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(90, 9)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_ALL
	s.mouse_entered.connect(func(): s.grab_focus())
	r.add_child(s)
	var v := Label.new()
	v.text = show.call(value)
	r.add_child(v)
	s.value_changed.connect(func(x):
		on_change.call(x)
		v.text = show.call(x))
	return s


func _toggle(text: String, get_on: Callable, set_on: Callable) -> void:
	var r := _row(text)
	var b: Button
	b = UIKit.button(r, "On" if get_on.call() else "Off", func():
		set_on.call(not get_on.call())
		b.text = "On" if get_on.call() else "Off")


func _wait_for(action: String) -> void:
	_cancel_wait()
	_waiting = action
	_key_buttons[action].text = "press a key..."
	_note.text = "Esc to keep the old key."


func _cancel_wait() -> void:
	_waiting = ""
	_refresh_keys()


func _refresh_keys() -> void:
	for a in _key_buttons:
		_key_buttons[a].text = GameSettings.key_text(a)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _waiting != "" and event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if code == KEY_ESCAPE:
			_note.text = ""
			_cancel_wait()
			return
		if code in GameSettings.RESERVED:
			_note.text = "That key's taken by the game."
			return
		var a := _waiting
		_waiting = ""
		var swapped := GameSettings.bind(a, code)
		_refresh_keys()
		_note.text = ("Swapped with \"%s\"." % swapped) if swapped != "" else ""
		_key_buttons[a].grab_focus()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()
