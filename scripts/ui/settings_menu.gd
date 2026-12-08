class_name SettingsMenu
extends Control
## Settings, written into the back pages of Casey's journal: look, picture
## and sound on the left page, the keys on the right. Changes take effect at
## once and are saved when you leave (Esc or Back). Brightness opens the
## brightness check again (signal `brightness`).

signal closed
signal brightness

const ROW := 10.5

var _left: Control
var _right: Control
var _note: Label
var _key_buttons := {}     # action -> Button
var _waiting := ""         # action waiting for a key press
var _first: Control
var _y := {}               # page -> next row y


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.journal()
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	UIKit.full_rect(self, Color(0, 0, 0, 0.55))
	var pages := PaperArt.journal(self)
	_left = pages[0]
	_right = pages[1]
	_y[_left] = 6.0
	_y[_right] = 6.0

	_head(_left, "Look")
	_first = _slider(_left, "Mouse speed", 0.2, 3.0, 0.05, GameSettings.sensitivity,
		func(v): GameSettings.sensitivity = v, func(v): return "%.1f" % v)
	_toggle(_left, "Invert mouse", func(): return GameSettings.invert_y,
		func(on): GameSettings.invert_y = on)
	_toggle(_left, "Guide my eyes", func(): return GameSettings.nudge,
		func(on): GameSettings.nudge = on)
	_slider(_left, "How wide I see", 60.0, 95.0, 1.0, GameSettings.fov,
		func(v): GameSettings.fov = v, func(v): return "%d" % int(v))
	_head(_left, "Picture")
	var br := _row(_left, "Brightness")
	UIKit.button(br, "check it...", func(): brightness.emit())
	_head(_left, "Sound")
	for b in [["Master", "Everything"], ["Effects", "Sounds"], ["Ambience", "Night, weather"]]:
		var bus: String = b[0]
		_slider(_left, b[1], 0.0, 1.0, 0.05, GameSettings.volume[bus],
			func(v): GameSettings.volume[bus] = v; GameSettings.apply_audio(),
			func(v): return "%d" % roundi(v * 10.0))

	_head(_right, "Keys")
	for k in GameSettings.KEYS:
		var a: String = k[0]
		var r := _row(_right, k[1], 76.0, 9.4)
		var b := UIKit.button(r, GameSettings.key_text(a), func(): _wait_for(a))
		b.custom_minimum_size.x = 44
		b.add_theme_font_override("font", PaperArt.font("typed"))
		b.add_theme_font_size_override("font_size", 7)
		_key_buttons[a] = b
	var fixed := _row(_right, "Grab, throw", 76.0, 9.4)
	var mouse := UIKit.label(fixed, "mouse L / R")
	mouse.add_theme_font_override("font", PaperArt.font("typed"))
	mouse.add_theme_font_size_override("font_size", 7)
	mouse.modulate = Color(1, 1, 1, 0.7)

	var foot := HBoxContainer.new()
	foot.position = Vector2(14, 141)
	foot.size = Vector2(124, 12)
	foot.add_theme_constant_override("separation", 10)
	_left.add_child(foot)
	UIKit.button(foot, "Back", close)
	UIKit.button(foot, "Usual keys", func():
		GameSettings.reset_keys()
		_refresh_keys()
		_note.text = "Keys back how they were.")
	_note = UIKit.label(_left, "", Vector2(16, 128))
	_note.size = Vector2(124, 10)
	_note.add_theme_font_override("font", PaperArt.font("scrawl"))
	_note.add_theme_font_size_override("font_size", 10)
	_note.add_theme_color_override("font_color", Color(0.45, 0.12, 0.1))


func open() -> void:
	visible = true
	_waiting = ""
	_note.text = ""
	_refresh_keys()
	_first.grab_focus()


func close() -> void:
	if _waiting != "":
		_cancel_wait()
		return
	GameSettings.save()
	visible = false
	closed.emit()


func _head(page: Control, text: String) -> void:
	if _y[page] > 10.0:
		_y[page] += 3.0
	var l := Label.new()
	l.text = text
	l.position = Vector2(12, _y[page])
	l.add_theme_font_override("font", PaperArt.font("scrawl"))
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", PaperArt.INK)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(l)
	_y[page] += 13.5


func _row(page: Control, text: String, label_w := 62.0, h := ROW) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 3)
	r.position = Vector2(16 if page == _left else 14, _y[page])
	r.size = Vector2(124, h)
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.x = label_w
	l.clip_text = true
	l.add_theme_font_size_override("font_size", 10)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r.add_child(l)
	page.add_child(r)
	_y[page] += h
	return r


func _slider(page: Control, text: String, lo: float, hi: float, step: float, value: float,
		on_change: Callable, show: Callable) -> HSlider:
	var r := _row(page, text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(46, 8)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_ALL
	s.mouse_entered.connect(func(): s.grab_focus())
	r.add_child(s)
	var v := Label.new()
	v.text = show.call(value)
	v.add_theme_font_size_override("font_size", 10)
	r.add_child(v)
	s.value_changed.connect(func(x):
		on_change.call(x)
		v.text = show.call(x))
	return s


func _toggle(page: Control, text: String, get_on: Callable, set_on: Callable) -> void:
	var r := _row(page, text)
	var b: Button
	b = UIKit.button(r, "yes" if get_on.call() else "no", func():
		set_on.call(not get_on.call())
		b.text = "yes" if get_on.call() else "no")


func _wait_for(action: String) -> void:
	_cancel_wait()
	_waiting = action
	_key_buttons[action].text = "press a key"
	_note.text = "Esc to keep the old one."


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
			_note.text = "The game needs that one."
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
