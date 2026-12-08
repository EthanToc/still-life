class_name Glint
extends Node3D
## A key item catching your torch: a tiny point of light pinned to the thing
## (not a screen effect), that only shows while your beam is on it, with a
## line of sight, and flashes now and then rather than glowing. A battery in
## an opened drawer, a key in a nest, something in a coat pocket.
##
## The creature can use this: a coat on a rack that glints may be bait.

static var all: Array = []
static var player: Player = null   # set by the chapter / night demo

const RANGE := 8.0
var _m: MeshInstance3D
var _mat: StandardMaterial3D
var _phase := 0.0
var _rate := 0.6
var on := true                     # switch off once found/taken


static func attach(parent: Node3D, offset := Vector3.ZERO) -> Glint:
	var g := Glint.new()
	parent.add_child(g)
	g.position = offset
	return g


func _enter_tree() -> void:
	all.append(self)


func _exit_tree() -> void:
	all.erase(self)


static var _tex: ImageTexture


## A four-pointed sparkle with a bright core, white fading to warm.
static func _star() -> ImageTexture:
	if _tex != null:
		return _tex
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := (n - 1) * 0.5
	for y in n:
		for x in n:
			var dx := absf(x - c) / c
			var dy := absf(y - c) / c
			var core := clampf(1.0 - sqrt(dx * dx + dy * dy) * 1.8, 0.0, 1.0)
			var ray := maxf(clampf(1.0 - dx, 0.0, 1.0) * clampf(1.0 - dy * 6.0, 0.0, 1.0), clampf(1.0 - dy, 0.0, 1.0) * clampf(1.0 - dx * 6.0, 0.0, 1.0))
			var a := clampf(core + ray * 0.9, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 0.96, 0.85, a))
	_tex = ImageTexture.create_from_image(img)
	return _tex


func _ready() -> void:
	_phase = randf() * TAU
	_rate = randf_range(0.5, 0.8)
	var q := QuadMesh.new()
	q.size = Vector2(0.3, 0.3)
	_m = MeshInstance3D.new()
	_m.mesh = q
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.albedo_texture = _star()
	_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	# drawn over what it sits in (a drawer bottom, the nest twigs): whether
	# you can see it at all is the line-of-sight check below
	_mat.no_depth_test = true
	_mat.render_priority = 10
	_mat.albedo_color = Color(1.0, 0.95, 0.8, 0.0)
	_m.material_override = _mat
	_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_m)


func _process(delta: float) -> void:
	_phase += delta * _rate * TAU
	var a := 0.0
	if on and player != null and is_instance_valid(player) and player.beam_on():
		var cam: Camera3D = player.camera
		var to := global_position - cam.global_position
		var d := to.length()
		var f: Vector3 = -player.flashlight.global_basis.z
		var cosang: float = f.dot(to / maxf(d, 0.001))
		var cone: float = cos(deg_to_rad(player.flashlight.spot_angle))
		if d < RANGE and cosang > cone and _clear(cam.global_position):
			# a steady little shimmer while the beam is on it, and a bright
			# flare every second or so
			var flare := pow(maxf(sin(_phase), 0.0), 6.0)
			var centre := clampf((cosang - cone) / (1.0 - cone), 0.0, 1.0)
			var near := clampf(1.3 - d / RANGE, 0.3, 1.0)
			a = (0.35 + 0.65 * flare) * (0.5 + 0.5 * centre) * near * clampf(player.battery * 2.0, 0.3, 1.0)
			# keep it a few pixels wide however far away it is
			_m.scale = Vector3.ONE * (0.5 + flare * 0.8) * (0.6 + d * 0.45)
			_m.rotation.z = _phase * 0.05
	_mat.albedo_color.a = a


func _clear(from: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, global_position, 1)
	q.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or (hit.position as Vector3).distance_to(global_position) < 0.12
