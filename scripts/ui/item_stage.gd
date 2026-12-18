class_name ItemStage
extends TextureRect
## The thing you've picked in your pockets, in your hand under the torch: a
## small 3D model (ItemModels) turning slowly in its own little world, drawn
## at game resolution (chunky pixels, like the rest of the game) and shown
## on the sharp layer. show_item(id, photo) swaps the model.

const PX := Vector2i(96, 80)

var _vp: SubViewport
var _holder: Node3D
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	stretch_mode = TextureRect.STRETCH_SCALE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vp = SubViewport.new()
	_vp.size = PX
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.36, 0.45)
	env.ambient_light_energy = 0.25
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.position = Vector3(0, 0.02, 0.62)
	_vp.add_child(cam)
	# the torch, from your other hand, up and to the left
	var torch := SpotLight3D.new()
	torch.light_color = Color(1.0, 0.9, 0.75)
	torch.light_energy = 3.0
	torch.spot_range = 3.0
	torch.spot_angle = 30.0
	torch.position = Vector3(-0.35, 0.3, 0.5)
	_vp.add_child(torch)
	torch.look_at(Vector3.ZERO)
	var rim := OmniLight3D.new()
	rim.light_color = Color(0.5, 0.55, 0.75)
	rim.light_energy = 0.6
	rim.omni_range = 2.0
	rim.position = Vector3(0.4, 0.2, -0.4)
	_vp.add_child(rim)
	_holder = Node3D.new()
	_vp.add_child(_holder)
	texture = _vp.get_texture()


func show_item(id: String, photo: Texture2D = null) -> void:
	for ch in _holder.get_children():
		ch.queue_free()
	if id != "":
		_holder.add_child(ItemModels.build(id, photo))


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	# turning it over in your hand, not spinning it on a plate
	_holder.rotation = Vector3(sin(_t * 0.7) * 0.25, sin(_t * 0.45) * 0.9, sin(_t * 0.55) * 0.08)
