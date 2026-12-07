## Boot scene: runs the game inside a 320x180 SubViewport and draws it to the
## window through the CRT shader at full resolution. F2 toggles the CRT
## (remembered). Pick the scene: chapter 1 by default, the night demo with
## --night (dev modes --shots / --motion= also go to the night demo).
extends Control

const RES := Vector2i(320, 180)
const SETTINGS := "user://settings.cfg"

var sub: SubViewport
var screen: TextureRect
var mat: ShaderMaterial
var crt := false  # off for now (Ethan, 2026-12-07); F2 still turns it on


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
	mat.shader = load("res://shaders/crt.gdshader")
	screen.material = mat
	add_child(screen)
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		pass  # the saved CRT choice is ignored while it is off by default
	if "--nocrt" in OS.get_cmdline_user_args():
		crt = false
	get_tree().root.size_changed.connect(_layout)
	_layout()
	var args := OS.get_cmdline_user_args()
	var path: String = get_tree().get_meta("boot_scene", "res://chapter1.tscn")
	for a in args:
		if a == "--shots" or a.begins_with("--motion=") or a == "--night":
			path = "res://main.tscn"
	sub.add_child(load(path).instantiate())
	for a in args:
		if a.begins_with("--crtshot="):
			# dev: save what the window shows (CRT included)
			await get_tree().create_timer(7.0).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(a.substr(10))
			get_tree().quit()


func _layout() -> void:
	var win := Vector2(get_tree().root.size)
	# whole-number scale so each game row is exactly N screen rows and the
	# scanlines sit still
	var s := maxf(floorf(minf(win.x / RES.x, win.y / RES.y)), 1.0)
	var sz := Vector2(RES) * s
	screen.position = ((win - sz) * 0.5).floor()
	screen.size = sz.floor()
	mat.set_shader_parameter("out_px", screen.size)
	mat.set_shader_parameter("out_top", screen.position.y)
	mat.set_shader_parameter("enabled", 1.0 if crt else 0.0)
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if crt else CanvasItem.TEXTURE_FILTER_NEAREST


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F2:
		crt = not crt
		var cfg := ConfigFile.new()
		cfg.load(SETTINGS)
		cfg.set_value("video", "crt", crt)
		cfg.save(SETTINGS)
		_layout()
		get_viewport().set_input_as_handled()
		return
	# hand everything to the game, with mouse positions in game pixels
	var ev := event
	if event is InputEventMouse:
		ev = event.duplicate()
		var s := screen.size.x / RES.x
		ev.position = (event.position - screen.position) / s
		ev.global_position = ev.position
	sub.push_input(ev, true)
	get_viewport().set_input_as_handled()
