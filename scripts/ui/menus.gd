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
var _pause_buttons: VBoxContainer
var _load_button: Button
var _from := ""                # what settings / brightness go back to


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_title()
	title.visible = false  # show_title() opens it; dev runs and loads go straight into the game
	_build_pause()
	settings = SettingsMenu.new()
	add_child(settings)
	settings.visible = false
	settings.closed.connect(func(): _back())
	settings.brightness.connect(func():
		settings.visible = false
		_open_bright("settings"))
	bright = BrightnessCheck.new()
	add_child(bright)
	bright.visible = false
	bright.on_change = func(g): set_gamma.call(g)
	bright.done.connect(func(): _back())
	notes = NotesArchive.new()
	add_child(notes)
	notes.closed.connect(func(): _back())


## The title screen (brightness check first, the first time the game runs).
func show_title() -> void:
	game = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not GameSettings.calibrated:
		title.visible = false
		_open_bright("title")
		return
	_open_title()


func _open_title() -> void:
	title.visible = true
	_confirm.visible = false
	_title_buttons.visible = true
	for b in _title_buttons.get_children():
		if b.name == "Continue":
			b.visible = SaveGame.exists()
	for b in _title_buttons.get_children():
		if b.visible:
			b.grab_focus()
			break


func _build_title() -> void:
	title = Control.new()
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.theme = UIKit.dark()
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(title)
	UIKit.full_rect(title, Color.BLACK)
	var t := UIKit.label(title, "STILL LIFE", Vector2(0, 44), 16)
	t.size = Vector2(320, 20)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var s := UIKit.label(title, "Chapter one:  the Penner farm", Vector2(0, 66))
	s.size = Vector2(320, 10)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.add_theme_color_override("font_color", UIKit.DIM)
	_title_buttons = VBoxContainer.new()
	_title_buttons.position = Vector2(132, 96)
	_title_buttons.custom_minimum_size.x = 56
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
	UIKit.button(_title_buttons, "Quit", func(): get_tree().quit())
	for b in _title_buttons.get_children():
		(b as Button).alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm = VBoxContainer.new()
	_confirm.position = Vector2(40, 92)
	_confirm.custom_minimum_size.x = 240
	_confirm.add_theme_constant_override("separation", 1)
	_confirm.visible = false
	title.add_child(_confirm)
	var q := Label.new()
	q.text = "Start again from the gate? Your old save is\nwritten over the next time the game saves."
	q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	q.add_theme_color_override("font_color", UIKit.DIM)
	_confirm.add_child(q)
	UIKit.button(_confirm, "Start again", func(): _start(false))
	UIKit.button(_confirm, "Back", _open_title)
	for i in [1, 2]:
		var b: Button = _confirm.get_child(i)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER


func _start(from_save: bool) -> void:
	title.visible = false
	start_game.emit(from_save)


# ------------------------------------------------------------ pause

func _build_pause() -> void:
	pause = Control.new()
	pause.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause.theme = UIKit.dark()
	pause.mouse_filter = Control.MOUSE_FILTER_STOP
	pause.visible = false
	add_child(pause)
	UIKit.full_rect(pause, Color(0, 0, 0, 0.72))
	var t := UIKit.label(pause, "PAUSED", Vector2(0, 40))
	t.size = Vector2(320, 12)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_color", UIKit.DIM)
	_pause_buttons = VBoxContainer.new()
	_pause_buttons.position = Vector2(110, 60)
	_pause_buttons.custom_minimum_size.x = 100
	_pause_buttons.add_theme_constant_override("separation", 1)
	pause.add_child(_pause_buttons)
	UIKit.button(_pause_buttons, "Carry on", resume)
	UIKit.button(_pause_buttons, "Papers", func():
		pause.visible = false
		_from = "pause"
		notes.open(_papers()))
	UIKit.button(_pause_buttons, "Settings", func(): _open_settings("pause"))
	_load_button = UIKit.button(_pause_buttons, "Go back to your last save", func():
		get_tree().paused = false
		pause.visible = false
		game.load_game())
	UIKit.button(_pause_buttons, "Quit to the title", func():
		get_tree().paused = false
		get_tree().set_meta("show_menu", true)
		get_tree().change_scene_to_file("res://boot.tscn"))
	UIKit.button(_pause_buttons, "Quit the game", func(): get_tree().quit())
	for b in _pause_buttons.get_children():
		(b as Button).alignment = HORIZONTAL_ALIGNMENT_CENTER


func can_pause() -> bool:
	return game != null and is_instance_valid(game) and game.has_method("load_game") \
		and not get_tree().paused and not title.visible


func open_pause() -> void:
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pause.visible = true
	_load_button.visible = SaveGame.exists()
	_pause_buttons.get_child(0).grab_focus()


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


func _input(event: InputEvent) -> void:
	if pause.visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		resume()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and can_pause():
		get_viewport().set_input_as_handled()
		open_pause()
