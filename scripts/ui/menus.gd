class_name Menus
extends CanvasLayer
## The title menu, the pause menu (Esc in play) and the screens they open:
## settings, the brightness check and the papers. Lives inside the game's
## 320x180 picture (screen.gd), so it gets the film look too. The game is
## paused while the pause menu is up.
##
## Title: Continue (the last journal save or checkpoint, see SaveGame),
## New game, Settings, Quit. The brightness check comes first on the very
## first launch.

signal start_game(from_save: bool)

var game: Node                 # the running chapter, or null on the title
var set_gamma := Callable()    # (gamma) -> the film shader
var title: Control
var pause: Control
var settings: SettingsMenu
var bright: BrightnessCheck
var notes: NotesArchive
var _title_buttons: VBoxContainer
var _confirm: VBoxContainer
var _del_title: VBoxContainer
var _del_pause: VBoxContainer
var _del_title_all: CheckBox
var _del_pause_all: CheckBox
var _pause_buttons: VBoxContainer
var _load_button: Button
var _entries: Label
var _from := ""                # what settings / brightness go back to
var music: MenuMusic


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	music = MenuMusic.new()
	add_child(music)
	_build_title()
	title.visible = false  # show_title() opens it; dev runs and loads go straight into the game
	_build_pause()
	settings = SettingsMenu.new()
	add_child(settings)
	settings.visible = false
	settings.closed.connect(func(): _back())
	settings.on_apply = func():
		set_gamma.call(GameSettings.brightness)
		_apply_to_game()
		GameSettings.save()
	settings.brightness.connect(func():
		settings.visible = false
		_open_bright("settings"))
	bright = BrightnessCheck.new()
	add_child(bright)
	bright.visible = false
	bright.on_change = func(g): set_gamma.call(g)
	bright.done.connect(func(): _back())
	notes = NotesArchive.new()
	notes.photo_for = func(id):
		var ph = game.get("photos") if game != null else null
		return ph[id].tex if ph != null and ph.has(id) else null
	add_child(notes)
	notes.closed.connect(func(): _back())


## The title screen (brightness check first, the first time the game runs).
func show_title() -> void:
	game = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not GameSettings.calibrated:
		title.visible = false
		music.fade_in()  # the song starts under the first-run brightness check too
		_open_bright("title")
		return
	_open_title()


func _open_title() -> void:
	title.visible = true
	music.fade_in()
	_confirm.visible = false
	_title_buttons.visible = true
	for b in _title_buttons.get_children():
		if b.name == "Continue" or b.name == "Delete":
			b.visible = SaveGame.exists()
	_del_title.visible = false
	for b in _title_buttons.get_children():
		if b.visible:
			b.grab_focus()
			break


func _build_title() -> void:
	# over the farm at dusk (TitleScene): typed, like the card at the start
	# of an old film
	title = Control.new()
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.theme = UIKit.typed()
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(title)
	# darker behind the words, fading out to the right
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0.6))
	grad.set_color(1, Color(0, 0, 0, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_to = Vector2(1, 0)
	gt.width = 64
	gt.height = 4
	var shade := TextureRect.new()
	shade.texture = gt
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.size = Vector2(170, 180)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_child(shade)
	var t := UIKit.label(title, "STILL LIFE", Vector2(18, 54), 20)
	t.add_theme_color_override("font_color", Color(0.93, 0.89, 0.78))
	var s := UIKit.label(title, "Harlow County.  December.", Vector2(20, 78))
	s.add_theme_font_size_override("font_size", 7)
	s.add_theme_color_override("font_color", UIKit.DIM)
	var cr := UIKit.label(title, "Music: \"Lightless Dawn\" by Kevin MacLeod (incompetech.com), CC BY 4.0", Vector2(20, 168))
	cr.add_theme_font_size_override("font_size", 6)
	cr.add_theme_color_override("font_color", UIKit.DIM)
	_title_buttons = VBoxContainer.new()
	_title_buttons.position = Vector2(18, 100)
	_title_buttons.custom_minimum_size.x = 80
	_title_buttons.add_theme_constant_override("separation", 1)
	title.add_child(_title_buttons)
	UIKit.button(_title_buttons, "Continue", func(): _start(true)).name = "Continue"
	UIKit.button(_title_buttons, "New game", func():
		if SaveGame.exists():
			_title_buttons.visible = false
			_confirm.visible = true
			_confirm.get_child(1).grab_focus()
		else:
			_start(false))
	UIKit.button(_title_buttons, "Settings", func(): _open_settings("title"))
	UIKit.button(_title_buttons, "Delete save", func():
		_title_buttons.visible = false
		_del_title.visible = true
		_del_title_all.button_pressed = false
		_del_title.get_child(2).grab_focus()).name = "Delete"
	UIKit.button(_title_buttons, "Quit", func(): _quit())
	_del_title = _delete_panel(title, Vector2(16, 90), func(all):
		SaveGame.delete(all)
		_open_title(),
		func(): _open_title())
	_del_title_all = _del_title.get_meta("all")
	_confirm = VBoxContainer.new()
	_confirm.position = Vector2(16, 96)
	_confirm.custom_minimum_size.x = 110
	_confirm.add_theme_constant_override("separation", 1)
	_confirm.visible = false
	title.add_child(_confirm)
	var q := Label.new()
	q.text = "Start again from the gate?\nYour old save is written\nover the next time you save."
	q.add_theme_font_size_override("font_size", 7)
	q.add_theme_color_override("font_color", UIKit.DIM)
	_confirm.add_child(q)
	UIKit.button(_confirm, "Start again", func(): _start(false))
	UIKit.button(_confirm, "Back", _open_title)


func _start(from_save: bool) -> void:
	title.visible = false
	music.fade_out()
	start_game.emit(from_save)


# ------------------------------------------------------------ pause

func _build_pause() -> void:
	# Casey's journal, open: what's been written so far on the left, what to
	# do on the right
	pause = Control.new()
	pause.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause.theme = UIKit.journal()
	pause.mouse_filter = Control.MOUSE_FILTER_STOP
	pause.visible = false
	add_child(pause)
	UIKit.full_rect(pause, Color(0, 0, 0, 0.6))
	var pages := PaperArt.journal(pause)
	_entries = Label.new()
	_entries.position = Vector2(14, 6)
	_entries.size = Vector2(122, 146)
	_entries.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_entries.add_theme_font_size_override("font_size", 10)
	_entries.add_theme_constant_override("line_spacing", -3)
	_entries.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pages[0].add_child(_entries)
	_pause_buttons = VBoxContainer.new()
	_pause_buttons.position = Vector2(20, 30)
	_pause_buttons.custom_minimum_size.x = 104
	_pause_buttons.add_theme_constant_override("separation", 2)
	pages[1].add_child(_pause_buttons)
	UIKit.button(_pause_buttons, "Carry on", resume)
	UIKit.button(_pause_buttons, "Journal: thoughts and papers", func():
		pause.visible = false
		_from = "pause"
		notes.open(_papers(), game.story.goal() if game != null and game.get("story") != null else ""))
	UIKit.button(_pause_buttons, "Settings", func(): _open_settings("pause"))
	UIKit.button(_pause_buttons, "Delete my save", func():
		_pause_buttons.visible = false
		_del_pause.visible = true
		_del_pause_all.button_pressed = false
		_del_pause.get_child(2).grab_focus()).name = "Delete"
	_load_button = UIKit.button(_pause_buttons, "Go back to my last save", func():
		get_tree().paused = false
		pause.visible = false
		game.load_game())
	UIKit.button(_pause_buttons, "Back to the title", func():
		get_tree().paused = false
		get_tree().set_meta("show_menu", true)
		get_tree().change_scene_to_file("res://boot.tscn"))
	UIKit.button(_pause_buttons, "Quit the game", func(): _quit())
	for b in _pause_buttons.get_children():
		b.add_theme_font_size_override("font_size", 12)
	_del_pause = _delete_panel(pages[1], Vector2(14, 24), func(all):
		var br = game.get("brain") if game != null else null
		SaveGame.delete(all, br)
		_show_pause_buttons(),
		func(): _show_pause_buttons())
	_del_pause_all = _del_pause.get_meta("all")
	_del_pause.visible = false


func _show_pause_buttons() -> void:
	_del_pause.visible = false
	_pause_buttons.visible = true
	_load_button.visible = SaveGame.exists()
	_pause_buttons.get_node("Delete").visible = SaveGame.exists()
	_pause_buttons.get_child(0).grab_focus()


## "Delete the save?" with a tick box for also forgetting what the creature
## learned and what you found. on_yes(everything: bool), on_no().
func _delete_panel(parent: Control, at: Vector2, on_yes: Callable, on_no: Callable) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.position = at
	v.custom_minimum_size.x = 118
	v.add_theme_constant_override("separation", 1)
	v.visible = false
	parent.add_child(v)
	var q := Label.new()
	q.text = "Delete your save?\nChapter progress and\ncheckpoints, gone."
	q.add_theme_font_size_override("font_size", 8 if parent == title else 10)
	v.add_child(q)
	var cb := CheckBox.new()
	cb.text = "Also forget what it\nlearned and what I found"
	cb.add_theme_font_size_override("font_size", 8)
	v.add_child(cb)
	v.set_meta("all", cb)
	UIKit.button(v, "Delete it", func(): on_yes.call(cb.button_pressed))
	UIKit.button(v, "Back", on_no)
	return v


## What's written in the journal so far (SavePoints.LINES, one per save).
func _journal_text() -> String:
	var sp = game.get("save_points") if game != null else null
	if sp == null or not is_instance_valid(sp):
		return ""
	var out := []
	for i in mini(int(sp.get("_lines")), SavePoints.LINES.size()):
		out.append(SavePoints.LINES[i])
	if out.is_empty():
		return "Casey's journal. Half full, in her hand.\n\nNothing of mine in it yet."
	return "\n\n".join(out)


func can_pause() -> bool:
	return game != null and is_instance_valid(game) and game.has_method("load_game") \
		and not get_tree().paused and not title.visible


func open_pause() -> void:
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pause.visible = true
	_entries.text = _journal_text()
	_show_pause_buttons()


func resume() -> void:
	pause.visible = false
	get_tree().paused = false
	_apply_to_game()
	if game.has_method("_grab_mouse"):
		game._grab_mouse()


func _apply_to_game() -> void:
	var p = game.get("player") if game != null else null
	if p != null and is_instance_valid(p) and p.camera != null:
		p.camera.fov = GameSettings.fov


func _papers() -> Array:
	return game.papers() if game != null and game.has_method("papers") else []


# ------------------------------------------------------------ sub-screens

func _open_settings(from: String) -> void:
	_from = from
	title.visible = false
	pause.visible = false
	settings.open()


func _open_bright(from: String) -> void:
	_from = from
	title.visible = false
	pause.visible = false
	bright.open()


func _back() -> void:
	match _from:
		"title":
			_open_title()
		"pause":
			_apply_to_game()
			pause.visible = true
			_pause_buttons.get_child(0).grab_focus()
		"settings":
			_from = "title" if game == null else "pause"
			settings.open()


func _quit() -> void:
	var pt = game.get_node_or_null("Playtest") if game != null else null
	if pt != null:
		pt.quit_note()
	get_tree().quit()


func _input(event: InputEvent) -> void:
	if pause.visible and GameSettings.is_back(event):
		get_viewport().set_input_as_handled()
		resume()


## screen.gd: an event neither layer used (Esc pauses).
func unhandled(event: InputEvent) -> void:
	if GameSettings.is_pause(event) and can_pause():
		get_viewport().set_input_as_handled()
		open_pause()
