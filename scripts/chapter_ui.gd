class_name ChapterUI
extends CanvasLayer
## Chapter 1 overlay at 320x180: the use prompt, passing messages, a title
## card, the paper reader, the inventory and a held-up photograph.

var prompt: Label
var inv_goal: Label
var goal := ""
var message: Label
var fade: ColorRect
var card: ColorRect
var card_title: Label
var card_sub: Label
var paper: ColorRect
var paper_title: Label
var paper_text: Label
var paper_foot: Label
var inv: ColorRect
var inv_lines: Label
var inv_desc: Label
var inv_papers: Label
var inv_foot: Label
var archive: NotesArchive      # every paper found (J), scripts/ui/notes_archive.gd
var photo: TextureRect
var photo_frame: ColorRect
var photo_cap: Label
var dot: ColorRect

var reading := false
var inv_open := false
var holding := ""
var inv_sel := 0
var _msg_t := 0.0


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	photo_frame = ColorRect.new()
	photo_frame.color = Color(0.92, 0.9, 0.84, 0.5)
	photo_frame.position = Vector2(52, 10)
	photo_frame.size = Vector2(216, 172)
	photo_frame.visible = false
	root.add_child(photo_frame)
	photo = TextureRect.new()
	photo.position = Vector2(8, 8)
	photo.size = Vector2(200, 150)
	photo.stretch_mode = TextureRect.STRETCH_SCALE
	photo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	photo_frame.add_child(photo)
	photo_cap = _label(photo_frame, 8, Vector2(8, 157))
	photo_cap.size = Vector2(200, 12)
	photo_cap.add_theme_color_override("font_color", Color(0.15, 0.13, 0.1))
	photo_cap.remove_theme_color_override("font_shadow_color")

	dot = ColorRect.new()
	dot.color = Color(1, 1, 1, 0.45)
	dot.size = Vector2(1, 1)
	dot.position = Vector2(160, 90)
	# the captured mouse sits right on this pixel; a STOP filter here ate
	# every mouse-look motion
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dot)

	prompt = _label(root, 8, Vector2(0, 164))
	prompt.size = Vector2(320, 12)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.modulate = Color(0.9, 0.86, 0.74)
	message = _label(root, 8, Vector2(10, 136))
	message.size = Vector2(300, 26)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	paper = ColorRect.new()
	paper.color = Color(0.83, 0.79, 0.68)
	paper.position = Vector2(36, 8)
	paper.size = Vector2(248, 164)
	paper.visible = false
	root.add_child(paper)
	paper_title = _ink(paper, Vector2(10, 6), Vector2(228, 12))
	paper_text = _ink(paper, Vector2(10, 20), Vector2(228, 130))
	paper_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	paper_foot = _ink(paper, Vector2(10, 151), Vector2(228, 10))
	paper_foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	paper_foot.modulate = Color(1, 1, 1, 0.55)

	inv = ColorRect.new()
	inv.color = Color(0.05, 0.045, 0.04, 0.92)
	inv.position = Vector2(50, 8)
	inv.size = Vector2(220, 158)
	inv.visible = false
	root.add_child(inv)
	var it := _label(inv, 8, Vector2(8, 4))
	it.text = "POCKETS"
	it.modulate = Color(0.85, 0.8, 0.65)
	inv_papers = _label(inv, 8, Vector2(110, 4))
	inv_papers.size = Vector2(102, 10)
	inv_papers.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	inv_papers.modulate = Color(1, 1, 1, 0.5)
	inv_lines = _label(inv, 8, Vector2(8, 17))
	inv_lines.size = Vector2(204, 64)
	inv_lines.clip_text = true
	var rule := ColorRect.new()
	rule.color = Color(0.85, 0.8, 0.65, 0.25)
	rule.position = Vector2(8, 83)
	rule.size = Vector2(204, 1)
	inv.add_child(rule)
	# a line about the chosen thing
	inv_desc = _label(inv, 8, Vector2(8, 86))
	inv_desc.size = Vector2(204, 26)
	inv_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inv_desc.modulate = Color(0.85, 0.8, 0.7)
	# what you'd be thinking about now (Ch1Story.goal), so nobody is stuck
	inv_goal = _label(inv, 8, Vector2(8, 114))
	inv_goal.size = Vector2(204, 26)
	inv_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inv_goal.modulate = Color(0.85, 0.8, 0.65, 0.6)
	inv_foot = _label(inv, 8, Vector2(8, 143))
	inv_foot.modulate = Color(1, 1, 1, 0.5)

	archive = NotesArchive.new()
	add_child(archive)
	archive.closed.connect(func():
		var c := get_parent()
		if c != null and c.get("player") != null:
			c.player.enabled = true)

	fade = _rect(root, Color(0, 0, 0, 0))
	for r in [photo_frame, photo, paper, inv]:
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card = _rect(root, Color(0, 0, 0, 0))
	card_title = _label(card, 16, Vector2(0, 58))
	card_title.size = Vector2(320, 24)
	card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_sub = _label(card, 8, Vector2(30, 86))
	card_sub.size = Vector2(260, 60)
	card_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _label(parent: Control, size: int, pos: Vector2) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 1))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.add_theme_constant_override("line_spacing", -2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _ink(parent: Control, pos: Vector2, size: Vector2) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = size
	l.add_theme_font_size_override("font_size", 8)
	l.add_theme_color_override("font_color", Color(0.13, 0.11, 0.09))
	l.add_theme_constant_override("line_spacing", -2)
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


func say(text: String, secs := 3.5) -> void:
	message.text = text
	_msg_t = secs


func set_prompt(text: String) -> void:
	prompt.text = (GameSettings.key_text("interact") + "  " + text) if text != "" else ""
	prompt.modulate = Color(0.9, 0.86, 0.74)


## Something worth a closer look, out of reach: no key, fainter.
func set_notice(text: String) -> void:
	prompt.text = text
	prompt.modulate = Color(0.75, 0.72, 0.64, 0.8)


func read(title: String, text: String) -> void:
	paper_title.text = title
	paper_text.text = text
	paper_foot.text = GameSettings.key_text("interact") + "  put it down"
	paper.visible = true
	reading = true
	prompt.text = ""


func close_paper() -> void:
	paper.visible = false
	reading = false


func show_inventory(items: Array) -> void:
	inv_open = true
	inv.visible = true
	inv_sel = clampi(inv_sel, 0, maxi(items.size() - 1, 0))
	refresh_inventory(items)


func refresh_inventory(items: Array) -> void:
	inv_goal.text = goal
	var lines := []
	# keep the chosen one in view: at most 6 lines
	var first := clampi(inv_sel - 5, 0, maxi(items.size() - 6, 0))
	for i in range(first, mini(first + 6, items.size())):
		lines.append(("> " if i == inv_sel else "   ") + String(items[i].name))
	if items.is_empty():
		lines.append("   (nothing)")
	inv_lines.text = "\n".join(lines)
	var c := get_parent()
	var n: int = c.papers().size() if c != null and c.has_method("papers") else 0
	inv_papers.text = ("%d paper%s  (%s)" % [n, "" if n == 1 else "s", GameSettings.key_text("notes")]) if n > 0 else ""
	var use := GameSettings.key_text("interact")
	var what := ""
	var verb := ""
	if not items.is_empty():
		var it: Dictionary = items[clampi(inv_sel, 0, items.size() - 1)]
		match String(it.kind):
			"photo":
				what = "A photograph. Hold it up and line it up with the room it was taken in."
				verb = "hold up"
			"battery":
				what = "Spares for the torch. %s swaps one in." % GameSettings.key_text("reload")
				verb = "swap in"
			_:
				what = String(it.get("desc", ""))
				if what == "":
					what = String(it.name)
				verb = "look"
	inv_desc.text = what
	inv_foot.text = "%s/%s choose   %s %s   %s close" % [GameSettings.key_text("move_forward"),
		GameSettings.key_text("move_back"), use, verb if verb != "" else "use", GameSettings.key_text("inventory")]


func hide_inventory() -> void:
	inv_open = false
	inv.visible = false


func hold_photo(id: String, tex: Texture2D, caption: String) -> void:
	holding = id
	photo.texture = tex
	photo_cap.text = caption
	photo_frame.visible = true


func lower_photo() -> void:
	holding = ""
	photo_frame.visible = false


## Title card: fades in black, shows the words, fades back out.
func title_card(t: String, sub: String, secs := 4.0) -> void:
	card_title.text = t
	card_sub.text = sub
	card.color.a = 1.0
	card_title.modulate.a = 1.0
	card_sub.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(secs)
	tw.tween_property(card, "color:a", 0.0, 1.5)
	tw.parallel().tween_property(card_title, "modulate:a", 0.0, 1.0)
	tw.parallel().tween_property(card_sub, "modulate:a", 0.0, 1.0)


func _process(delta: float) -> void:
	_msg_t -= delta
	message.modulate.a = clampf(_msg_t, 0.0, 1.0)
	# the photo is see-through when you hold it up, so you can line it up
	photo_frame.modulate.a = 0.78
