class_name PaperView
extends Control
## A note held up to read: the real thing (PaperArt.NOTE_LOOK) on the dimmed
## game, a little tilted, in its own hand, with what it is written small
## above it like a label on an evidence bag. A postcard gets its stamp and
## address, a Polaroid its picture. Used by the paper reader (ChapterUI.read)
## and the papers archive.

var _dim: ColorRect
var _layer: Control
var _caption: Label
var _foot: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim = UIKit.full_rect(self, Color(0, 0, 0, 0.62))
	_layer = Control.new()
	_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)
	_caption = UIKit.label(self, "", Vector2(0, 3))
	_caption.size = Vector2(320, 10)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.add_theme_font_override("font", PaperArt.font("typed"))
	_caption.add_theme_font_size_override("font_size", 7)
	_caption.add_theme_color_override("font_color", UIKit.DIM)
	_foot = UIKit.label(self, "", Vector2(0, 170))
	_foot.size = Vector2(320, 10)
	_foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_foot.add_theme_font_override("font", PaperArt.font("typed"))
	_foot.add_theme_font_size_override("font_size", 6)
	_foot.add_theme_color_override("font_color", Color(UIKit.DIM, 0.7))


func show_note(id: String, title: String, text: String, foot: String, photo: Texture2D = null) -> void:
	for ch in _layer.get_children():
		ch.queue_free()
	_caption.text = title.to_upper()
	_foot.text = foot
	var look: Dictionary = PaperArt.NOTE_LOOK.get(id, _guess(title))
	var sz := Vector2(float(look.get("w", 230)), float(look.get("h", 150)))
	var seed := float(absi(id.hash()) % 997) * 0.37
	var paper := PaperArt.sheet(_layer, String(look.get("paper", "bond")), sz, Vector2(160, 91),
		float(look.get("tilt", 0.0)), bool(look.get("tape", false)), seed)
	var hand_kind := String(look.get("hand", "typed"))
	var pad := 12.0 if hand_kind != "typed" else 14.0
	if look.get("photo", false):
		# a Polaroid: the picture in its white frame, the writing beneath
		var pic := TextureRect.new()
		pic.position = Vector2(9, 9)
		pic.size = Vector2(sz.x - 18, sz.x - 18)
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.texture = photo
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if photo == null:
			var blank := ColorRect.new()
			blank.color = Color(0.16, 0.14, 0.12)
			blank.position = pic.position
			blank.size = pic.size
			paper.add_child(blank)
		paper.add_child(pic)
		var top := 9.0 + pic.size.y + 2.0
		PaperArt.write(paper, _unquote(text), hand_kind, Vector2(8, top), Vector2(sz.x - 16, sz.y - top - 2),
			HORIZONTAL_ALIGNMENT_CENTER)
	elif look.get("stamp", false):
		# a postcard: message on the left, stamp and address on the right
		var line := ColorRect.new()
		line.color = Color(0.4, 0.36, 0.3, 0.5)
		line.position = Vector2(sz.x * 0.6, 12)
		line.size = Vector2(0.6, sz.y - 24)
		paper.add_child(line)
		var stamp := ColorRect.new()
		stamp.color = Color(0.55, 0.22, 0.2, 0.85)
		stamp.position = Vector2(sz.x - 30, 8)
		stamp.size = Vector2(20, 24)
		paper.add_child(stamp)
		var mark := Label.new()
		mark.text = "HARLOW\nDEC"
		mark.position = Vector2(sz.x - 50, 14)
		mark.add_theme_font_override("font", PaperArt.font("typed"))
		mark.add_theme_font_size_override("font_size", 5)
		mark.add_theme_color_override("font_color", Color(0.15, 0.13, 0.2, 0.55))
		mark.rotation_degrees = -14.0
		paper.add_child(mark)
		for i in 3:
			var r := ColorRect.new()
			r.color = Color(0.4, 0.36, 0.3, 0.45)
			r.position = Vector2(sz.x * 0.64, 60 + i * 16)
			r.size = Vector2(sz.x * 0.32, 0.6)
			paper.add_child(r)
		PaperArt.write(paper, text, hand_kind, Vector2(8, 6), Vector2(sz.x * 0.6 - 12, sz.y - 10))
	else:
		var top := pad if hand_kind == "typed" or hand_kind == "carbon" else 8.0
		PaperArt.write(paper, text, hand_kind, Vector2(pad, top), Vector2(sz.x - pad * 2.0, sz.y - top - 8.0))


## A note this file doesn't know: a guess from what it's called.
func _guess(title: String) -> Dictionary:
	var t := title.to_lower()
	if "typed" in t or "carbon" in t or "card" in t:
		return {"paper": "card", "hand": "typed"}
	if "letter" in t:
		return {"paper": "letter", "hand": "hand"}
	if "casey" in t or "note" in t:
		return {"paper": "notebook", "hand": "hand"}
	return {"paper": "bond", "hand": "typed"}


func _unquote(s: String) -> String:
	return s.trim_prefix("\"").trim_suffix("\"")
