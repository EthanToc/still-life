extends CanvasLayer
## Optional on-screen controls for phones and tablets (autoload "TouchControls").
## On by default on touch screens; the small "touch" tab at the top toggles them.
##   left thumb: stick to walk (push far to run)
##   right side: drag to look, buttons for LIGHT (F), USE (E), FLARE (Q), LIST (Tab)
## Works without changing game code: it drives the input actions and the
## Player's public fields/signals directly.

const STICK_C := Vector2(40, 136)
const STICK_R := 24.0
const RUN_AT := 0.92
const LOOK_SENS := 0.0085   # radians per viewport pixel (viewport is 320x180)
const BTN_R := 13.0
const BUTTONS := [
	{"id": "light", "label": "LIGHT", "pos": Vector2(290, 150)},
	{"id": "use", "label": "USE", "pos": Vector2(260, 128)},
	{"id": "flare", "label": "FLARE", "pos": Vector2(292, 116)},
	{"id": "list", "label": "LIST", "pos": Vector2(228, 152)},
]
const TOGGLE := Rect2(136, 0, 48, 10)

var enabled := false
var _view: Control
var _stick_id := -1
var _stick_v := Vector2.ZERO
var _look_id := -1
var _held := {}            # touch index -> button id
var _list_down := false


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	enabled = DisplayServer.is_touchscreen_available()
	_view = Control.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.draw.connect(_draw_view)
	add_child(_view)


func _player() -> Node:
	var s := get_tree().current_scene
	if s and "player" in s and s.player:
		return s.player
	return null


func _playing() -> bool:
	var p := _player()
	return p != null and p.enabled


func _process(_delta: float) -> void:
	if not _playing() and _stick_id != -1:
		_release_all()
	_view.visible = DisplayServer.is_touchscreen_available() or enabled
	_view.queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var pos := _to_view(event.position)
		if event.pressed:
			if TOGGLE.grow(4).has_point(pos):
				enabled = not enabled
				if not enabled:
					_release_all()
				get_viewport().set_input_as_handled()
				return
			if not enabled or not _playing():
				return
			var b := _button_at(pos)
			if b != "":
				_held[event.index] = b
				_press_button(b)
			elif pos.x < 160:
				if _stick_id == -1:
					_stick_id = event.index
					_set_stick(pos)
			elif _look_id == -1:
				_look_id = event.index
			get_viewport().set_input_as_handled()
		else:
			if event.index == _stick_id:
				_stick_id = -1
				_set_stick(STICK_C)
			if event.index == _look_id:
				_look_id = -1
			if _held.has(event.index):
				_release_button(_held[event.index])
				_held.erase(event.index)
			if enabled and _playing():
				get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and enabled and _playing():
		if event.index == _stick_id:
			_set_stick(_to_view(event.position))
		elif event.index == _look_id:
			_look(event.relative)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and enabled and _playing() and DisplayServer.is_touchscreen_available():
		# a tap also arrives as an emulated mouse click: don't let it fire the flare
		get_viewport().set_input_as_handled()


func _to_view(p: Vector2) -> Vector2:
	return p  # events already arrive in the 320x180 viewport space


func _button_at(pos: Vector2) -> String:
	for b in BUTTONS:
		if pos.distance_to(b.pos) <= BTN_R + 3.0:
			return b.id
	return ""


func _set_stick(pos: Vector2) -> void:
	var d := (pos - STICK_C) / STICK_R
	if d.length() > 1.0:
		d = d.normalized()
	_stick_v = d
	_axis("move_left", "move_right", d.x)
	_axis("move_forward", "move_back", d.y)
	if d.length() >= RUN_AT:
		Input.action_press("sprint")
	else:
		Input.action_release("sprint")


func _axis(neg: String, pos: String, v: float) -> void:
	if v < -0.15:
		Input.action_press(neg, -v)
		Input.action_release(pos)
	elif v > 0.15:
		Input.action_press(pos, v)
		Input.action_release(neg)
	else:
		Input.action_release(neg)
		Input.action_release(pos)


func _look(rel: Vector2) -> void:
	var p := _player()
	if p == null:
		return
	p.yaw -= rel.x * LOOK_SENS
	p.pitch = clampf(p.pitch - rel.y * LOOK_SENS, -1.35, 1.35)
	if p.hidden != "":
		p.yaw = p._hide_yaw + clampf(angle_difference(p._hide_yaw, p.yaw), -0.9, 0.9)
		p.pitch = clampf(p.pitch, -0.5, 0.4)


func _press_button(id: String) -> void:
	var p := _player()
	match id:
		"light":
			if p:
				p.light_on = not p.light_on
				p.click_player.play()
		"use":
			if p:
				p.interact_requested.emit()
		"flare":
			if p:
				p.burst_requested.emit()
		"list":
			_key(KEY_TAB, true)


func _release_button(id: String) -> void:
	if id == "list":
		_key(KEY_TAB, false)


func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func _release_all() -> void:
	_stick_id = -1
	_look_id = -1
	_set_stick(STICK_C)
	for i in _held:
		_release_button(_held[i])
	_held.clear()


func _draw_view() -> void:
	var font := ThemeDB.fallback_font
	var dim := Color(1, 1, 1, 0.18)
	var lit := Color(1, 1, 1, 0.45)
	_view.draw_rect(TOGGLE, Color(0, 0, 0, 0.35))
	var t := "touch " + ("on" if enabled else "off")
	_view.draw_string(font, TOGGLE.position + Vector2(2, 8), t, HORIZONTAL_ALIGNMENT_CENTER, TOGGLE.size.x - 4, 7, lit)
	if not enabled or not _playing():
		return
	_view.draw_arc(STICK_C, STICK_R, 0, TAU, 32, dim, 1.0)
	_view.draw_circle(STICK_C + _stick_v * STICK_R, 8.0, lit if _stick_id != -1 else dim)
	var held_ids := _held.values()
	for b in BUTTONS:
		var on: bool = b.id in held_ids
		_view.draw_circle(b.pos, BTN_R, Color(1, 1, 1, 0.22) if on else Color(0, 0, 0, 0.3))
		_view.draw_arc(b.pos, BTN_R, 0, TAU, 24, lit, 1.0)
		_view.draw_string(font, b.pos + Vector2(-BTN_R, 2.5), b.label, HORIZONTAL_ALIGNMENT_CENTER, BTN_R * 2, 7, lit)
