class_name NotesArchive
extends Control
## Every paper you've found, in the order you found it: pick one to read it
## again. Opened with J in play (the night goes on while you read, like the
## papers you pick up) or from the pause menu (paused).
## open(papers) takes [{id, title, text}] (Chapter.papers()).

signal closed

var _sheet: ColorRect
var _title: Label
var _list_scroll: ScrollContainer
var _list: VBoxContainer
var _read_scroll: ScrollContainer
var _text: Label
var _foot: Label
var _papers: Array = []
var _reading := -1
var _last := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.paper()
	mouse_filter = Control.MOUSE_FILTER_STOP
	_sheet = ColorRect.new()
	_sheet.color = UIKit.PAPER
	_sheet.position = Vector2(36, 8)
	_sheet.size = Vector2(248, 164)
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sheet)
	_title = UIKit.label(_sheet, "", Vector2(10, 5))
	_title.size = Vector2(228, 12)
	_title.clip_text = true
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_list_scroll = ScrollContainer.new()
	_list_scroll.position = Vector2(8, 19)
	_list_scroll.size = Vector2(232, 130)
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_scroll.follow_focus = true
	_sheet.add_child(_list_scroll)
	_list = VBoxContainer.new()
	_list.custom_minimum_size.x = 226
	_list.add_theme_constant_override("separation", 0)
	_list_scroll.add_child(_list)
	_read_scroll = ScrollContainer.new()
	_read_scroll.position = Vector2(10, 19)
	_read_scroll.size = Vector2(230, 130)
	_read_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_read_scroll.focus_mode = Control.FOCUS_ALL
	_sheet.add_child(_read_scroll)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = 222
	_read_scroll.add_child(_text)
	_foot = UIKit.label(_sheet, "", Vector2(10, 151))
	_foot.size = Vector2(228, 10)
	_foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_foot.add_theme_color_override("font_color", UIKit.INK_DIM)
	visible = false


func open(papers: Array) -> void:
	_papers = papers
	visible = true
	_show_list()


func close() -> void:
	visible = false
	_reading = -1
	closed.emit()


func _show_list() -> void:
	_reading = -1
	_read_scroll.visible = false
	_list_scroll.visible = true
	_title.text = "PAPERS  (%d)" % _papers.size()
	_foot.text = "%s / click to read     Esc close" % GameSettings.key_text("interact")
	for ch in _list.get_children():
		_list.remove_child(ch)
		ch.queue_free()
	if _papers.is_empty():
		var l := Label.new()
		l.text = "Nothing yet. Notes, letters and cards you find are kept here."
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 220
		_list.add_child(l)
		return
	var first: Button = null
	for i in _papers.size():
		var idx := i
		var b := UIKit.button(_list, String(_papers[i].title), func(): _show_paper(idx))
		b.clip_text = true
		b.custom_minimum_size.x = 224
		if i == clampi(_last, 0, _papers.size() - 1):
			first = b
	if first != null:
		first.grab_focus.call_deferred()


func _show_paper(i: int) -> void:
	_reading = i
	_last = i
	_list_scroll.visible = false
	_read_scroll.visible = true
	_title.text = String(_papers[i].title)
	_text.text = String(_papers[i].text)
	_read_scroll.scroll_vertical = 0
	_read_scroll.grab_focus()
	_foot.text = "%s / Esc back" % GameSettings.key_text("interact")


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var back: bool = event.keycode == KEY_ESCAPE or event.is_action("notes") \
			or (_reading >= 0 and (event.is_action("interact") or event.keycode == KEY_BACKSPACE))
		if back:
			get_viewport().set_input_as_handled()
			if _reading >= 0:
				_show_list()
			else:
				close()
		elif _reading >= 0 and (event.is_action("move_back") or event.keycode == KEY_DOWN):
			_read_scroll.scroll_vertical += 10
			get_viewport().set_input_as_handled()
		elif _reading >= 0 and (event.is_action("move_forward") or event.keycode == KEY_UP):
			_read_scroll.scroll_vertical -= 10
			get_viewport().set_input_as_handled()
		elif _reading < 0 and (event.is_action("move_back") or event.is_action("move_forward")):
			var f := get_viewport().gui_get_focus_owner()
			if f != null and _list.is_ancestor_of(f):
				var n := f.get_index() + (1 if event.is_action("move_back") else -1)
				if n >= 0 and n < _list.get_child_count():
					(_list.get_child(n) as Control).grab_focus()
			get_viewport().set_input_as_handled()
		elif _reading < 0 and event.is_action("interact"):
			var f := get_viewport().gui_get_focus_owner()
			if f is Button and _list.is_ancestor_of(f):
				get_viewport().set_input_as_handled()
				(f as Button).pressed.emit()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and _reading >= 0:
		get_viewport().set_input_as_handled()
		_show_list()
