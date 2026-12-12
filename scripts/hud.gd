class_name Hud
extends CanvasLayer
## Screen overlay. The game renders at 320x180, so sizes here are tiny.

var clock: Label
var charges: Label
var list_lines: Label
var prompt: Label
var message: Label
var crosshair: ColorRect
var battery: Label
var list_title: Label
var white: ColorRect
var red: ColorRect
var screen: ColorRect
var title: Label
var subtitle: Label

var _msg_t := 0.0


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	clock = _label(root, 8, Vector2(6, 4))
	battery = _label(root, 8, Vector2(214, 4))
	battery.size = Vector2(100, 12)
	battery.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	charges = _label(root, 8, Vector2(214, 15))
	charges.size = Vector2(100, 12)
	charges.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	list_title = _label(root, 8, Vector2(6, 18))
	list_title.text = "Mrs Penner's list (Tab)"
	list_title.modulate = Color(0.85, 0.8, 0.65)
	list_lines = _label(root, 8, Vector2(6, 29))
	list_lines.modulate = Color(0.85, 0.8, 0.65)
	prompt = _label(root, 8, Vector2(0, 162))
	prompt.size = Vector2(320, 12)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message = _label(root, 8, Vector2(0, 138))
	message.size = Vector2(320, 24)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	crosshair = ColorRect.new()
	crosshair.color = Color(1, 1, 1, 0.5)
	crosshair.size = Vector2(1, 1)
	crosshair.position = Vector2(160, 90)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(crosshair)

	white = _rect(root, Color(1, 1, 1, 0))
	red = _rect(root, Color(0.5, 0, 0, 0))

	screen = _rect(root, Color(0, 0, 0, 0.96))
	title = _label(screen, 16, Vector2(0, 26))
	title.size = Vector2(320, 24)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle = _label(screen, 8, Vector2(10, 56))
	subtitle.size = Vector2(300, 120)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _label(parent: Control, size: int, pos: Vector2) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 1))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _rect(parent: Control, c: Color) -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.color = c
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


func show_screen(t: String, sub: String) -> void:
	screen.visible = true
	title.text = t
	subtitle.text = sub


func hide_screen() -> void:
	screen.visible = false


## What you see from inside a hiding place: wardrobe slats or the bed frame.
var hide_view: Control

func set_hiding(look: String) -> void:
	if hide_view != null:
		hide_view.queue_free()
		hide_view = null
	if look == "":
		return
	hide_view = Control.new()
	hide_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	hide_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_child(0).add_child(hide_view)
	get_child(0).move_child(hide_view, 0)
	if look == "bed":
		var top := ColorRect.new()
		top.color = Color(0.02, 0.015, 0.01)
		top.size = Vector2(320, 58)
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hide_view.add_child(top)


func say(text: String, secs := 3.5) -> void:
	message.text = text
	_msg_t = secs
	message.modulate.a = 1.0


func _process(delta: float) -> void:
	_msg_t -= delta
	message.modulate.a = clampf(_msg_t, 0.0, 1.0)
