class_name UIKit
## The look of the menus at 320x180: plain words on black or on old paper,
## like a typed card. No boxes or bevels; the one you're on is a shade
## brighter with a thin rule under it. Shared by every menu in scripts/ui/.

const CREAM := Color(0.9, 0.86, 0.74)
const DIM := Color(0.62, 0.58, 0.5)
const PAPER := Color(0.83, 0.79, 0.68)
const INK := Color(0.13, 0.11, 0.09)
const INK_DIM := Color(0.13, 0.11, 0.09, 0.55)

static var _dark: Theme
static var _paper: Theme
static var _journal: Theme


## Menus on black (title, pause): cream words.
static func dark() -> Theme:
	if _dark == null:
		_dark = _make(CREAM, DIM, Color(1, 0.97, 0.88), Color(0.9, 0.86, 0.74, 0.1))
	return _dark


## On paper (settings, papers): ink.
static func paper() -> Theme:
	if _paper == null:
		_paper = _make(INK, Color(0.13, 0.11, 0.09, 0.7), Color(0.02, 0.015, 0.01), Color(0.13, 0.11, 0.09, 0.12))
	return _paper


## Written in Casey's journal: handwriting in blue-black ink; the one you're
## on is pressed darker with a pencil line under it.
static func journal() -> Theme:
	if _journal == null:
		_journal = _make(PaperArt.BLUE_INK, Color(0.16, 0.19, 0.38, 0.85), Color(0.05, 0.05, 0.14),
			Color(0, 0, 0, 0.0), PaperArt.font("hand"), 11)
	return _journal


## Typed, cream on black (the title).
static func typed() -> Theme:
	var t := _make(CREAM, DIM, Color(1, 0.97, 0.88), Color(0.9, 0.86, 0.74, 0.08), PaperArt.font("typed"), 8)
	return t


static func _make(text: Color, idle: Color, hot: Color, hot_bg: Color, font: Font = null, font_size := 8) -> Theme:
	var t := Theme.new()
	t.default_font_size = font_size
	if font != null:
		t.default_font = font
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 2
	empty.content_margin_right = 2
	empty.content_margin_top = 0
	empty.content_margin_bottom = 1
	var hot_box := StyleBoxFlat.new()
	hot_box.bg_color = hot_bg
	hot_box.border_color = Color(hot.r, hot.g, hot.b, 0.6) if font == null or font_size < 10 else Color(0.3, 0.3, 0.3, 0.7)
	hot_box.border_width_bottom = 1
	hot_box.content_margin_left = 2
	hot_box.content_margin_right = 2
	hot_box.content_margin_top = 0
	hot_box.content_margin_bottom = 1
	for st in ["normal", "disabled"]:
		t.set_stylebox(st, "Button", empty)
	for st in ["hover", "pressed", "focus", "hover_pressed"]:
		t.set_stylebox(st, "Button", hot_box)
	t.set_color("font_color", "Button", idle)
	t.set_color("font_hover_color", "Button", hot)
	t.set_color("font_focus_color", "Button", hot)
	t.set_color("font_pressed_color", "Button", hot)
	t.set_color("font_hover_pressed_color", "Button", hot)
	t.set_color("font_disabled_color", "Button", Color(idle.r, idle.g, idle.b, 0.35))
	t.set_constant("h_separation", "Button", 2)
	t.set_color("font_color", "Label", text)
	t.set_constant("line_spacing", "Label", -2)
	# thin sliders with a small notch for a grabber
	var line := StyleBoxFlat.new()
	line.bg_color = Color(idle.r, idle.g, idle.b, 0.45)
	line.content_margin_top = 0.5
	line.content_margin_bottom = 0.5
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(text.r, text.g, text.b, 0.85)
	fill.content_margin_top = 0.5
	fill.content_margin_bottom = 0.5
	t.set_stylebox("slider", "HSlider", line)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0, 0, 0, 0)
	focus.border_color = Color(hot.r, hot.g, hot.b, 0.5)
	focus.set_border_width_all(0)
	focus.border_width_bottom = 1
	t.set_stylebox("focus", "HSlider", focus)
	var notch := _notch(text)
	t.set_icon("grabber", "HSlider", notch)
	t.set_icon("grabber_highlight", "HSlider", _notch(hot))
	t.set_icon("grabber_disabled", "HSlider", notch)
	t.set_constant("center_grabber", "HSlider", 1)
	# a hairline scroll bar
	var bar := StyleBoxFlat.new()
	bar.bg_color = Color(idle.r, idle.g, idle.b, 0.15)
	bar.content_margin_left = 1
	bar.content_margin_right = 1
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(idle.r, idle.g, idle.b, 0.6)
	grab.content_margin_left = 1
	grab.content_margin_right = 1
	t.set_stylebox("scroll", "VScrollBar", bar)
	t.set_stylebox("scroll_focus", "VScrollBar", bar)
	for st in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(st, "VScrollBar", grab)
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	t.set_stylebox("focus", "ScrollContainer", StyleBoxEmpty.new())
	return t


static func _notch(c: Color) -> ImageTexture:
	var img := Image.create(3, 7, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return ImageTexture.create_from_image(img)


static func label(parent: Node, text: String, pos := Vector2.ZERO, size := 8) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if size != 8:
		l.add_theme_font_size_override("font_size", size)
	parent.add_child(l)
	return l


static func button(parent: Node, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(on_press)
	# the pointer sitting on a button moves the keyboard focus there too, so
	# there is only ever one lit
	b.mouse_entered.connect(func():
		if b.is_visible_in_tree() and not b.disabled:
			b.grab_focus())
	parent.add_child(b)
	return b


static func full_rect(parent: Node, c: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = c
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r
