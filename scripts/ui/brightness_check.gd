class_name BrightnessCheck
extends Control
## The brightness check: two marks on black, one a little darker than the
## other. Turn it up until the left one is only just visible and the right
## one still isn't. Shown on the first launch and from Settings. It goes
## through the film look like everything else, so what you set is what the
## game will look like. Left / right (or the slider) change it, Enter or E
## keeps it.

signal done

## How bright each mark is, before the setting. The left one should just
## show at the right setting; the right one sits under the darkest shade the
## game expects you to see.
const LEFT := 0.035
const RIGHT := 0.01

var on_change := Callable()   # (gamma) -> push it to the film shader
var _slider: HSlider
var _mark_l: Control
var _mark_r: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.typed()
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	UIKit.full_rect(self, Color.BLACK)
	var t := UIKit.label(self, "BRIGHTNESS", Vector2(0, 14))
	t.size = Vector2(320, 12)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var s := UIKit.label(self, "Turn it up until the mark on the left is only just there,\nand the one on the right is still lost in the dark.", Vector2(0, 28))
	s.size = Vector2(320, 24)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.add_theme_color_override("font_color", UIKit.DIM)
	_mark_l = _mark(Vector2(110, 86), LEFT)
	_mark_r = _mark(Vector2(210, 86), RIGHT)
	_slider = HSlider.new()
	_slider.min_value = 0.6
	_slider.max_value = 1.8
	_slider.step = 0.02
	_slider.position = Vector2(100, 128)
	_slider.size = Vector2(120, 9)
	_slider.focus_mode = Control.FOCUS_ALL
	add_child(_slider)
	_slider.value_changed.connect(_changed)
	var b := UIKit.button(self, "Keep it", _keep)
	b.position = Vector2(142, 146)
	var h := UIKit.label(self, "Left / right to change     Enter to keep", Vector2(0, 166))
	h.size = Vector2(320, 10)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_theme_color_override("font_color", Color(UIKit.DIM, 0.6))


func open() -> void:
	visible = true
	_slider.set_value_no_signal(GameSettings.brightness)
	_slider.grab_focus()


func _mark(at: Vector2, level: float) -> Control:
	var c := Control.new()
	c.position = at - Vector2(20, 20)
	c.size = Vector2(40, 40)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := Color(level, level, level)
	# a hand print, palm and five fingers: something that could be in the dark
	c.draw.connect(func():
		c.draw_circle(Vector2(20, 24), 7.0, col)
		var fingers := [[Vector2(12, 19), Vector2(8, 10)], [Vector2(16, 17), Vector2(14, 5)],
			[Vector2(20, 16), Vector2(20, 3)], [Vector2(24, 17), Vector2(26, 5)],
			[Vector2(27, 22), Vector2(33, 15)]]
		for f in fingers:
			c.draw_line(f[0], f[1], col, 3.0)
			c.draw_circle(f[1], 1.5, col))
	add_child(c)
	return c


func _changed(v: float) -> void:
	GameSettings.brightness = v
	if on_change.is_valid():
		on_change.call(v)


func _keep() -> void:
	GameSettings.calibrated = true
	GameSettings.save()
	visible = false
	done.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_A, JOY_BUTTON_START]:
		get_viewport().set_input_as_handled()
		_keep()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_E, KEY_ESCAPE, KEY_SPACE]:
			get_viewport().set_input_as_handled()
			_keep()
		elif event.keycode in [KEY_LEFT, KEY_A]:
			_slider.value -= _slider.step * 2.0
			get_viewport().set_input_as_handled()
		elif event.keycode in [KEY_RIGHT, KEY_D]:
			_slider.value += _slider.step * 2.0
			get_viewport().set_input_as_handled()
