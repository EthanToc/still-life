class_name Hud
extends CanvasLayer
## Screen overlay. The game renders at 320x180, so sizes here are tiny.

var clock: Label
var film: Label
var chores: Label
var prompt: Label
var message: Label
var crosshair: ColorRect
var viewfinder: Control
var photo: TextureRect
var white: ColorRect
var red: ColorRect
var screen: ColorRect
var title: Label
var subtitle: Label

var flicker := 0.0
var zoom_text := ""
var _msg_t := 0.0
var _photo_t := 0.0


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	viewfinder = Control.new()
	viewfinder.set_anchors_preset(Control.PRESET_FULL_RECT)
	viewfinder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewfinder.draw.connect(_draw_viewfinder)
	viewfinder.visible = false
	root.add_child(viewfinder)

	clock = _label(root, 8, Vector2(6, 4))
	film = _label(root, 8, Vector2(250, 4))
	film.size = Vector2(64, 12)
	film.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	chores = _label(root, 8, Vector2(6, 16))
	chores.modulate = Color(1, 0.75, 0.6)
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
	root.add_child(crosshair)

	photo = TextureRect.new()
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_SCALE
	photo.visible = false
	root.add_child(photo)

	white = _rect(root, Color(1, 1, 1, 0))
	red = _rect(root, Color(0.5, 0, 0, 0))

	screen = _rect(root, Color(0, 0, 0, 0.88))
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


func say(text: String, secs := 3.5) -> void:
	message.text = text
	_msg_t = secs
	message.modulate.a = 1.0


func show_photo(tex: Texture2D) -> void:
	photo.texture = tex
	photo.visible = true
	_photo_t = 2.2


func _process(delta: float) -> void:
	_msg_t -= delta
	message.modulate.a = clampf(_msg_t, 0.0, 1.0)
	white.color.a = maxf(white.color.a - delta * 3.0, 0.0)
	if photo.visible:
		_photo_t -= delta
		# big in the middle first, then it slides to the corner and fades
		var k := clampf((2.2 - _photo_t - 1.3) / 0.5, 0.0, 1.0)
		var big := Rect2(60, 22, 200, 112)
		var small := Rect2(236, 120, 76, 43)
		photo.position = big.position.lerp(small.position, k)
		photo.size = big.size.lerp(small.size, k)
		photo.modulate.a = clampf(_photo_t / 0.4, 0.0, 1.0)
		if _photo_t <= 0.0:
			photo.visible = false
	if viewfinder.visible:
		viewfinder.queue_redraw()


func _draw_viewfinder() -> void:
	var c := Color(1, 1, 1, 0.75)
	var l := 14.0
	for corner in [Vector2(24, 16), Vector2(296, 16), Vector2(24, 164), Vector2(296, 164)]:
		var sx := 1.0 if corner.x < 160 else -1.0
		var sy := 1.0 if corner.y < 90 else -1.0
		viewfinder.draw_line(corner, corner + Vector2(l * sx, 0), c, 1.0)
		viewfinder.draw_line(corner, corner + Vector2(0, l * sy), c, 1.0)
	viewfinder.draw_rect(Rect2(156, 89, 9, 1), Color(1, 1, 1, 0.4))
	viewfinder.draw_rect(Rect2(160, 85, 1, 9), Color(1, 1, 1, 0.4))
	viewfinder.draw_string(ThemeDB.fallback_font, Vector2(30, 160), zoom_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, c)
	# faint interference when a sitter is in frame. Just a hint, never proof.
	if flicker > 0.01:
		var n := int(flicker * 40.0)
		for i in n:
			var y := randf_range(16, 164)
			viewfinder.draw_rect(Rect2(randf_range(24, 280), y, randf_range(4, 30), 1),
				Color(1, 1, 1, randf_range(0.05, 0.25) * flicker))
		if randf() < flicker * 0.3:
			viewfinder.draw_rect(Rect2(24, randf_range(16, 164), 272, 1), Color(1, 1, 1, 0.15))
