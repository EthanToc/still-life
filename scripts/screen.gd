## Boot scene: runs the game inside a 320x180 SubViewport and draws it to the
## window at a whole-number scale through the old-film shader (grain, grade,
## vignette, soft edges). The film look is the game's look: there is no CRT
## any more (Ethan, 2026-12-07). Pick the scene: chapter 1 by default, the
## night demo with --night (dev modes --shots / --motion= also go to the night
## demo). Dev: --nofilm shows the raw game image.
extends Control

const RES := Vector2i(320, 180)

var sub: SubViewport
var screen: TextureRect
var mat: ShaderMaterial
var film := true
var menus: Menus
var game_path := "res://chapter1.tscn"
var game: Node


func _ready() -> void:
	# the window itself is no longer stretched; we scale the game ourselves
	get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	sub = SubViewport.new()
	sub.size = RES
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sub.audio_listener_enable_3d = true
	sub.physics_object_picking = false
	add_child(sub)
	screen = TextureRect.new()
	screen.texture = sub.get_texture()
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.stretch_mode = TextureRect.STRETCH_SCALE
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/film.gdshader")
	screen.material = mat
	add_child(screen)
	if "--nofilm" in OS.get_cmdline_user_args():
		film = false
	get_tree().root.size_changed.connect(_layout)
	_layout()
	# settings first: keys, volumes, brightness (scripts/game_settings.gd)
	GameSettings.ensure_loaded()
	set_gamma(GameSettings.brightness)
	get_tree().node_added.connect(_route_sound, CONNECT_DEFERRED)
	# the menus sit in the game picture, under the game in the tree so the
	# game sees Esc first (to put down a paper) before it pauses
	process_mode = Node.PROCESS_MODE_ALWAYS
	menus = Menus.new()
	menus.set_gamma = set_gamma
	menus.start_game.connect(_start)
	sub.add_child(menus)
	var args := OS.get_cmdline_user_args()
	game_path = get_tree().get_meta("boot_scene", "res://chapter1.tscn")
	for a in args:
		if a == "--shots" or a.begins_with("--motion=") or a == "--night":
			game_path = "res://main.tscn"
	# straight into the game: dev runs (any option but --nofilm), and coming
	# back from a load; --menu forces the title
	var dev := false
	for a in args:
		if a != "--nofilm" and a != "--menu" and a != "--brightness":
			dev = true
	var to_title: bool = get_tree().get_meta("show_menu", false) or "--menu" in args or not dev
	if get_tree().has_meta("load_save"):
		to_title = false
	if get_tree().has_meta("show_menu"):
		get_tree().remove_meta("show_menu")
	if "--brightness" in args:
		GameSettings.calibrated = false
	if "--uitest" in args:
		add_child(load("res://scripts/dev_ui.gd").new())
	elif to_title:
		menus.show_title()
	else:
		_start(get_tree().has_meta("load_save"))
	for a in args:
		if a.begins_with("--screenshot="):
			# dev: save what the window shows (film look included)
			await get_tree().create_timer(7.0).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(a.substr(13))
			get_tree().quit()


## Start (or continue) the game under the menus.
func _start(from_save: bool) -> void:
	if from_save and SaveGame.exists():
		get_tree().set_meta("load_save", true)
	elif get_tree().has_meta("load_save"):
		get_tree().remove_meta("load_save")
	# straight in (dev runs, loading a save): the title is built visible
	menus.title.visible = false
	game = load(game_path).instantiate()
	game.process_mode = Node.PROCESS_MODE_PAUSABLE
	sub.add_child(game)
	menus.game = game


func set_gamma(g: float) -> void:
	mat.set_shader_parameter("gamma", g)


func _route_sound(n: Node) -> void:
	GameSettings.route(n)


func _layout() -> void:
	var win := Vector2(get_tree().root.size)
	# whole-number scale so every game pixel is the same size
	var s := maxf(floorf(minf(win.x / RES.x, win.y / RES.y)), 1.0)
	var sz := Vector2(RES) * s
	screen.position = ((win - sz) * 0.5).floor()
	screen.size = sz.floor()
	mat.set_shader_parameter("out_px", screen.size)
	mat.set_shader_parameter("strength", 1.0 if film else 0.0)
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _input(event: InputEvent) -> void:
	# hand everything to the game, with mouse positions in game pixels
	var ev := event
	if event is InputEventMouse:
		ev = event.duplicate()
		var s := screen.size.x / RES.x
		ev.position = (event.position - screen.position) / s
		ev.global_position = ev.position
	sub.push_input(ev, true)
	get_viewport().set_input_as_handled()
