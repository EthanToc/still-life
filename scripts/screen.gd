## Boot scene: runs the game inside a 320x180 SubViewport and draws it to the
## window at a whole-number scale through the old-film shader (grain, grade,
## vignette, soft edges). The film look is the game's look: there is no CRT
## any more (Ethan, 2026-12-07). Pick the scene: chapter 1 by default, the
## night demo with --night (dev modes --shots / --motion= also go to the night
## demo). Dev: --nofilm shows the raw game image.
extends Control

const RES := Vector2i(320, 180)

var sub: SubViewport
## Menus, papers and prompts: drawn at the window's own resolution (laid out
## in the same 320x180 coordinates) so paper and handwriting stay sharp, then
## laid over the game inside the film shader so they get the same grain.
var ui_sub: SubViewport
var screen: TextureRect
var mat: ShaderMaterial
var film := true
var menus: Menus
var game_path := "res://chapter1.tscn"
var game: Node
var title_scene: Node3D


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
	ui_sub = SubViewport.new()
	ui_sub.size = RES
	ui_sub.transparent_bg = true
	ui_sub.size_2d_override = RES
	ui_sub.size_2d_override_stretch = true
	ui_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	ui_sub.disable_3d = true
	ui_sub.audio_listener_enable_2d = false
	add_child(ui_sub)
	get_tree().set_meta("ui_host", ui_sub)
	screen = TextureRect.new()
	screen.texture = sub.get_texture()
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.stretch_mode = TextureRect.STRETCH_SCALE
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/film.gdshader")
	screen.material = mat
	mat.set_shader_parameter("ui_tex", ui_sub.get_texture())
	add_child(screen)
	if "--nofilm" in OS.get_cmdline_user_args():
		film = false
	if "--freezefilm" in OS.get_cmdline_user_args():
		mat.set_shader_parameter("frame_lock", 3.0)
	get_tree().root.size_changed.connect(_layout)
	_layout()
	# settings first: keys, volumes, brightness (scripts/game_settings.gd)
	GameSettings.ensure_loaded()
	if OS.get_cmdline_user_args().is_empty():   # dev runs keep their window
		GameSettings.apply_display()
	set_gamma(GameSettings.brightness)
	get_tree().node_added.connect(_route_sound, CONNECT_DEFERRED)
	# the menus sit on the sharp layer; the game sees Esc before they do (to
	# put down a paper) and only an Esc nobody used pauses (_input)
	process_mode = Node.PROCESS_MODE_ALWAYS
	menus = Menus.new()
	menus.set_gamma = set_gamma
	menus.start_game.connect(_start)
	ui_sub.add_child(menus)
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
		_show_title()
	else:
		_start(get_tree().has_meta("load_save"))
	for a in args:
		if a.begins_with("--screenshot="):
			# dev: save what the window shows (film look included)
			await get_tree().create_timer(7.0).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(a.substr(13))
			get_tree().quit()


## The title: the farm at dusk from your car, under the title menu.
func _show_title() -> void:
	title_scene = TitleScene.new()
	sub.add_child(title_scene)
	menus.show_title()


## Start (or continue) the game under the menus.
func _start(from_save: bool) -> void:
	if title_scene != null and is_instance_valid(title_scene):
		title_scene.queue_free()
		title_scene = null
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


const PS1_RES := Vector2i(256, 144)


## Looks to try (GameSettings): the PS1 look draws the game smaller (nearest
## upscale, 256x144, colour depth 32 levels per channel) and the heavy lens
## raises grain, vignette and the soft edges. Everything else is in the shaders.
func _process(_d: float) -> void:
	var atlas: int = [1024, 2048, 4096][GameSettings.quality]
	if sub.positional_shadow_atlas_size != atlas:
		sub.positional_shadow_atlas_size = atlas
	var want := PS1_RES if GameSettings.ps1 else RES
	if sub.size != want:
		sub.size = want
	mat.set_shader_parameter("color_levels", 32.0 if GameSettings.ps1 else 0.0)
	mat.set_shader_parameter("grain", (0.16 if GameSettings.lens else 0.1) * GameSettings.grain_amt)
	mat.set_shader_parameter("vignette", 0.6 if GameSettings.lens else 0.42)
	mat.set_shader_parameter("edge_blur", 1.6 if GameSettings.lens else 1.0)
	mat.set_shader_parameter("lens_radius", 2.6 if GameSettings.lens else 1.0)


func set_gamma(g: float) -> void:
	mat.set_shader_parameter("gamma", g)


func _route_sound(n) -> void:
	# deferred: the node may already be freed (a save loading tears nodes down in the same frame)
	if is_instance_valid(n):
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
	ui_sub.size = Vector2i(sz.floor())


func _input(event: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	GameSettings.note_input(event)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER] and event.alt_pressed:
		GameSettings.toggle_fullscreen()
		menus.settings.refresh_display()
		return
	# the sharp layer first (menus, papers): its own pixels
	var ui_ev := event
	if event is InputEventMouse:
		ui_ev = event.duplicate()
		# in the layer's own 320x180 layout units: a stretched SubViewport
		# doesn't scale pushed input back down for its controls
		ui_ev.position = (event.position - screen.position) / (screen.size.x / RES.x)
		ui_ev.global_position = ui_ev.position
	ui_sub.push_input(ui_ev, true)
	if ui_sub.is_input_handled():
		return
	# then the game, with mouse positions in game pixels
	var ev := event
	if event is InputEventMouse:
		ev = event.duplicate()
		var s := screen.size.x / RES.x
		ev.position = (event.position - screen.position) / s
		ev.global_position = ev.position
	sub.push_input(ev, true)
	if sub.is_input_handled():
		return
	# an Esc nothing in the game wanted pauses
	menus.unhandled(event)
