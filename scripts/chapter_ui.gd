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
var paper: PaperView          # the note you're reading, as the real thing (scripts/ui/paper_view.gd)
var inv: ColorRect
var inv_stage: ItemStage
var inv_lines: Label
var inv_desc: Label
var inv_papers: Label
var inv_foot: Label
var chapter: Node             # the chapter this belongs to
var archive: NotesArchive      # every paper found (J), scripts/ui/notes_archive.gd
var photo: TextureRect
var photo_frame: ColorRect
var photo_cap: Label
var dot: ColorRect
var hand_icon: Control          # replaces the dot over something you can take hold of
var item_label: Label           # the name of what you just took out, fading
var save_icon: Control          # a floppy disk that fades in at saves
var _item_t := 0.0
var _save_t := 0.0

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
	dot.visible = false      # only there while you're looking at something to use
	hand_icon = HandIcon.new()
	hand_icon.position = Vector2(156, 85)
	hand_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hand_icon.visible = false
	root.add_child(hand_icon)
	item_label = _label(root, 8, Vector2(0, 120))
	item_label.size = Vector2(320, 12)
	item_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item_label.add_theme_font_override("font", PaperArt.font("typed"))
	item_label.modulate = Color(0.9, 0.86, 0.74, 0)
	save_icon = JournalIcon.new()
	save_icon.position = Vector2(303, 164)
	save_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	save_icon.modulate.a = 0.0
	root.add_child(save_icon)

	prompt = _label(root, 8, Vector2(0, 164))
	prompt.size = Vector2(320, 12)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.modulate = Color(0.9, 0.86, 0.74)
	prompt.add_theme_font_override("font", PaperArt.font("typed"))
	message = _label(root, 8, Vector2(10, 136))
	message.add_theme_font_override("font", PaperArt.font("typed"))
	message.size = Vector2(300, 26)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	paper = PaperView.new()
	paper.visible = false
	root.add_child(paper)

	# your pockets: the coat's dark lining spread out, the list on the left,
	# the thing you've picked turning in your hand under the torch on the right
	inv = ColorRect.new()
	inv.color = Color(0, 0, 0, 0.55)
	inv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inv.visible = false
	root.add_child(inv)
	var lining := PaperArt.sheet(inv, "bond", Vector2(240, 156), Vector2(160, 90), -0.4, false, 21.0)
	var lm: ShaderMaterial = lining.material
	lm.set_shader_parameter("base", Color(0.13, 0.11, 0.1))
	lm.set_shader_parameter("fibre", 3.0)
	lm.set_shader_parameter("age", 0.2)
	lm.set_shader_parameter("foxing", 0.0)
	var typed := PaperArt.font("typed")
	var it := _label(lining, 8, Vector2(10, 6))
	it.text = "POCKETS"
	it.add_theme_font_override("font", typed)
	it.modulate = Color(0.85, 0.8, 0.65)
	inv_papers = _label(lining, 7, Vector2(120, 7))
	inv_papers.size = Vector2(110, 10)
	inv_papers.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	inv_papers.add_theme_font_override("font", typed)
	inv_papers.modulate = Color(1, 1, 1, 0.5)
	inv_lines = _label(lining, 8, Vector2(10, 20))
	inv_lines.size = Vector2(108, 76)
	inv_lines.clip_text = true
	inv_lines.add_theme_font_override("font", typed)
	inv_lines.add_theme_constant_override("line_spacing", 1)
	inv_stage = ItemStage.new()
	inv_stage.position = Vector2(124, 16)
	inv_stage.size = Vector2(108, 90)
	lining.add_child(inv_stage)
	# a line about the chosen thing
	inv_desc = _label(lining, 7, Vector2(126, 104))
	inv_desc.size = Vector2(106, 28)
	inv_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inv_desc.add_theme_font_override("font", typed)
	inv_desc.modulate = Color(0.85, 0.8, 0.7)
	# what you'd be thinking about now (Ch1Story.goal), so nobody is stuck
	inv_goal = _label(lining, 11, Vector2(10, 100))
	inv_goal.size = Vector2(108, 36)
	inv_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inv_goal.add_theme_font_override("font", PaperArt.font("hand"))
	inv_goal.add_theme_constant_override("line_spacing", -4)
	inv_goal.modulate = Color(0.85, 0.8, 0.65, 0.75)
	inv_foot = _label(lining, 6, Vector2(0, 142))
	inv_foot.size = Vector2(240, 10)
	inv_foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	inv_foot.add_theme_font_override("font", typed)
	inv_foot.modulate = Color(1, 1, 1, 0.5)
	for l in [it, inv_papers, inv_lines, inv_desc, inv_goal, inv_foot]:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
		l.add_theme_constant_override("shadow_offset_x", 0)

	archive = NotesArchive.new()
	archive.photo_for = func(id):
		return chapter.photos[id].tex if chapter != null and chapter.photos.has(id) else null
	add_child(archive)
	archive.closed.connect(func():
		var c := chapter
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


## The name of what's now in your hand, faint and brief.
func show_item(text: String, secs := 2.2) -> void:
	item_label.text = text
	_item_t = secs


## A small floppy disk fades in: the game has just been saved.
func flash_save() -> void:
	_save_t = 2.4


func say(text: String, secs := 3.5) -> void:
	message.text = text
	_msg_t = secs


func set_prompt(text: String, grab := false) -> void:
	# the crosshair is a dot only while there's something to use, a hand if you can grab it
	var show := text != "" and not text.begins_with("Click to look")
	dot.visible = show and not grab
	hand_icon.visible = show and grab
	# E or a click both do it (Ethan)
	if text.begins_with("Hold and drag"):
		prompt.text = text      # drawers: hand-drag only, no E / click
	else:
		prompt.text = (GameSettings.key_text("interact") + " / Click  " + text) if text != "" else ""
	prompt.modulate = Color(0.9, 0.86, 0.74)


## Something worth a closer look, out of reach: no key, fainter.
func set_notice(text: String) -> void:
	dot.visible = text != ""
	hand_icon.visible = false
	prompt.text = text
	prompt.modulate = Color(0.75, 0.72, 0.64, 0.8)


func read(title: String, text: String, id := "") -> void:
	var tex: Texture2D = null
	if chapter != null and chapter.get("photos") != null and chapter.photos.has(id):
		tex = chapter.photos[id].tex
	paper.show_note(id, title, text, GameSettings.key_text("interact") + "  put it down", tex)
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
	# keep the chosen one in view: at most 7 lines
	var first := clampi(inv_sel - 6, 0, maxi(items.size() - 7, 0))
	for i in range(first, mini(first + 7, items.size())):
		var in_hand: bool = chapter != null and chapter.get("equipped") == items[i].id
		lines.append(("> " if i == inv_sel else "  ") + String(items[i].name) + ("  (in hand)" if in_hand else ""))
	if items.is_empty():
		lines.append("   (nothing)")
	inv_lines.text = "\n".join(lines)
	var c := chapter
	var n: int = c.papers().size() if c != null and c.has_method("papers") else 0
	inv_papers.text = ("%d paper%s  (%s)" % [n, "" if n == 1 else "s", GameSettings.key_text("notes")]) if n > 0 else ""
	var use := GameSettings.key_text("interact")
	var what := ""
	var verb := ""
	if items.is_empty():
		inv_stage.show_item("")
	else:
		var it: Dictionary = items[clampi(inv_sel, 0, items.size() - 1)]
		var tex: Texture2D = chapter.photos[it.id].tex if chapter != null and chapter.photos.has(it.id) else null
		inv_stage.show_item(String(it.id), tex)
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
				# keys and tools: take it out, then go and use it on the thing
				if chapter != null and chapter.TOOL_NAMES.has(it.id):
					verb = "put away" if chapter.equipped == it.id else "take out"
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
	_item_t -= delta
	item_label.modulate.a = clampf(_item_t, 0.0, 1.0) * 0.85
	_save_t -= delta
	save_icon.modulate.a = clampf(minf(_save_t, 2.4 - _save_t) * 2.0, 0.0, 1.0) * 0.7
	# the photo is see-through when you hold it up, so you can line it up
	photo_frame.modulate.a = 0.78


## A tiny open hand, drawn in pixels (the screen is 320x180).
class HandIcon extends Control:
	func _draw() -> void:
		var c := Color(1, 1, 1, 0.75)
		var sh := Color(0, 0, 0, 0.6)
		for pass_i in 2:
			var o := Vector2(1, 1) if pass_i == 0 else Vector2.ZERO
			var col := sh if pass_i == 0 else c
			draw_rect(Rect2(Vector2(1, 3) + o, Vector2(1, 4)), col)   # fingers
			draw_rect(Rect2(Vector2(3, 1) + o, Vector2(1, 5)), col)
			draw_rect(Rect2(Vector2(5, 0) + o, Vector2(1, 6)), col)
			draw_rect(Rect2(Vector2(7, 1) + o, Vector2(1, 5)), col)
			draw_rect(Rect2(Vector2(1, 6) + o, Vector2(7, 3)), col)   # palm
			draw_rect(Rect2(Vector2(0, 5) + o, Vector2(1, 2)), col)   # thumb


## A tiny 3.5-inch floppy disk: the game has saved.
class JournalIcon extends Control:
	func _draw() -> void:
		draw_rect(Rect2(1, 1, 11, 11), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(0, 0, 11, 11), Color(0.22, 0.24, 0.3))             # body
		draw_rect(Rect2(2, 0, 7, 4), Color(0.75, 0.76, 0.78))              # metal shutter
		draw_rect(Rect2(6, 1, 2, 2), Color(0.22, 0.24, 0.3))               # shutter slot
		draw_rect(Rect2(2, 6, 7, 5), Color(0.88, 0.86, 0.78))              # label
		draw_rect(Rect2(3, 8, 5, 1), Color(0.45, 0.4, 0.35))
