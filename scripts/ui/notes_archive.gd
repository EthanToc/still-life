class_name NotesArchive
extends Control
## Every paper you've found, listed in the back of Casey's journal in the
## order you found it (the left page, then the right): pick one and the paper
## itself comes up (PaperView). Opened with J in play (the night goes on
## while you read, like the papers you pick up) or from the pause menu
## (paused). open(papers) takes [{id, title, text}] (Chapter.papers()).

signal closed

const LEFT_ROWS := 8   # the left page also holds what I'm thinking

var thought := ""              # what the character is thinking now (Ch1Story.goal())
var photo_for := Callable()   # (id) -> Texture2D or null, for Polaroids
var _book: Control
var _pages: Array = []
var _buttons: Array = []
var _view: PaperView
var _papers: Array = []
var _reading := -1
var _last := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.journal()
	mouse_filter = Control.MOUSE_FILTER_STOP
	_book = Control.new()
	_book.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_book)
	UIKit.full_rect(_book, Color(0, 0, 0, 0.55))
	_pages = PaperArt.journal(_book)
	_view = PaperView.new()
	add_child(_view)
	_view.visible = false
	visible = false


func open(papers: Array, now := "") -> void:
	_papers = papers
	thought = now
	visible = true
	_show_list()


func close() -> void:
	visible = false
	_reading = -1
	closed.emit()


func _show_list() -> void:
	_reading = -1
	_view.visible = false
	_book.visible = true
	for b in _buttons:
		b.queue_free()
	_buttons.clear()
	for p in _pages:
		for ch in p.get_children():
			ch.queue_free()
	var head := Label.new()
	head.text = "What I'm thinking"
	head.position = Vector2(12, 4)
	head.add_theme_font_override("font", PaperArt.font("scrawl"))
	head.add_theme_font_size_override("font_size", 14)
	head.add_theme_color_override("font_color", PaperArt.INK)
	_pages[0].add_child(head)
	var foot := Label.new()
	foot.text = "%s or click to read.   Esc to shut it." % GameSettings.key_text("interact")
	foot.position = Vector2(14, 146)
	foot.add_theme_font_override("font", PaperArt.font("typed"))
	foot.add_theme_font_size_override("font_size", 6)
	foot.add_theme_color_override("font_color", Color(PaperArt.INK, 0.55))
	_pages[1].add_child(foot)
	var t := Label.new()
	t.text = thought if thought != "" else "Find Casey."
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.position = Vector2(14, 18)
	t.size = Vector2(124, 44)
	t.add_theme_font_override("font", PaperArt.font("hand"))
	t.add_theme_font_size_override("font_size", 12)
	t.add_theme_constant_override("line_spacing", -3)
	t.add_theme_color_override("font_color", PaperArt.INK)
	_pages[0].add_child(t)
	var sub := Label.new()
	sub.text = "Papers I've found"
	sub.position = Vector2(14, 62)
	sub.add_theme_font_override("font", PaperArt.font("scrawl"))
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", PaperArt.INK)
	_pages[0].add_child(sub)
	if _papers.is_empty():
		var l := Label.new()
		l.text = "Nothing yet. Notes, letters, cards: anything I find goes in here."
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.position = Vector2(16, 76)
		l.size = Vector2(120, 40)
		_pages[0].add_child(l)
		return
	for i in _papers.size():
		var idx := i
		var page: Control = _pages[0] if i < LEFT_ROWS else _pages[1]
		var row := i if i < LEFT_ROWS else i - LEFT_ROWS
		var b := UIKit.button(page, "%d.  %s" % [i + 1, _papers[i].title], func(): _show_paper(idx))
		b.position = Vector2(14, (74 if page == _pages[0] else 8) + row * 10.5)
		b.size = Vector2(124, 10)
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 10)
		_buttons.append(b)
	_buttons[clampi(_last, 0, _buttons.size() - 1)].grab_focus.call_deferred()


func _show_paper(i: int) -> void:
	_reading = i
	_last = i
	_book.visible = false
	var p: Dictionary = _papers[i]
	var tex: Texture2D = photo_for.call(p.id) if photo_for.is_valid() else null
	_view.show_note(p.id, p.title, p.text, "%s / Esc back to the journal" % GameSettings.key_text("interact"), tex)
	_view.visible = true


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if (event is InputEventKey or event is InputEventJoypadButton) and event.pressed and not (event is InputEventKey and event.echo):
		var back: bool = GameSettings.is_back(event) or event.is_action("notes") \
			or (_reading >= 0 and (event.is_action("interact") or (event is InputEventKey and event.keycode == KEY_BACKSPACE)))
		if back:
			get_viewport().set_input_as_handled()
			if _reading >= 0:
				_show_list()
			else:
				close()
	elif event is InputEventMouseButton and event.pressed and _reading >= 0 \
			and event.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_LEFT]:
		get_viewport().set_input_as_handled()
		_show_list()
