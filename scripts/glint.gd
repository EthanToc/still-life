class_name Glint
extends Node3D
## A key item catching your torch: a tiny point of light pinned to the thing
## (not a screen effect), that only shows while your beam is on it, with a
## line of sight, and flashes now and then rather than glowing. A key in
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


## A small, crisp catch of light: a hard little disc, no rays and no halo.
static func _star() -> ImageTexture:
	if _tex != null:
		return _tex
	var n := 16
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := (n - 1) * 0.5
	for y in n:
		for x in n:
			var r := Vector2(x - c, y - c).length() / c
			img.set_pixel(x, y, Color(0.9, 0.93, 0.95, clampf((1.0 - r) * 3.0, 0.0, 1.0)))
	_tex = ImageTexture.create_from_image(img)
	return _tex


## The edge sheen that goes with the dot (Ethan 2026-12-10: Amnesia-style, no
## glow, the same subtle highlight on everything you can pick up): a faint
## cool rim on the object, only where your beam falls (and a trace up close
## in the dark), never pulsing.
const RIM_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
global uniform vec3 flash_pos;
global uniform vec3 flash_dir;
uniform float on = 1.0;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 v = CAMERA_POSITION_WORLD - wp;
	float cd = length(v);
	float rim = pow(1.0 - clamp(dot(normalize(wn), v / cd), 0.0, 1.0), 2.2);
	vec3 d = wp - flash_pos;
	float fd = length(d);
	float beam = smoothstep(0.84, 0.92, dot(d / max(fd, 0.001), flash_dir)) * (1.0 - smoothstep(5.0, 9.0, fd));
	float near = 0.2 * (1.0 - smoothstep(1.2, 3.0, cd));
	// Ethan 2026-12-16 (Amnesia: The Dark Descent): pickups carry a cool blue
	// tint that reads in the dark, mostly on their edges. They don't emit
	// light, so nothing round them is lit; the beam and a close look add the
	// usual pale sheen on top.
	// a slow swell and fade (about every 2.5 s) so the eye catches it
	float pulse = 0.55 + 0.45 * sin(TIME * 2.5 + wp.x * 2.0 + wp.z * 3.0);
	// Ethan 2026-12-17: still too visible in the dark: about a third as strong,
	// and fading out with distance so it only shows once you are close
	float tint = (0.02 + 0.1 * rim) * (0.6 + 0.5 * pulse) * (1.0 - 0.85 * smoothstep(1.5, 5.0, cd));
	vec3 sheen = vec3(0.62, 0.68, 0.74) * (0.3 + rim * 1.3) * (beam * 1.4 + near);
	ALBEDO = (sheen + vec3(0.12, 0.3, 0.9) * tint) * on;
}
"""
## The faint always-on glow for a carried object (a Carry) that has no Glint
## of its own: the same rim overlay on its small meshes.
static func glow(root: Node) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		if m3.mesh != null and m3.mesh.get_aabb().get_longest_axis_size() < 0.9 and m3.material_overlay == null:
			m3.material_overlay = _rim_mat()


static var _rim: ShaderMaterial
var _rimmed: Array = []


static func _rim_mat() -> ShaderMaterial:
	if _rim == null:
		var sh := Shader.new()
		sh.code = RIM_SHADER
		_rim = ShaderMaterial.new()
		_rim.shader = sh
	return _rim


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
	# without this a billboard ignores its scale and every glint was a 30 cm
	# square (Ethan: "way too bright", and it poked out past drawer fronts)
	_mat.billboard_keep_scale = true
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.albedo_texture = _star()
	_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	# depth-tested (Ethan saw them through walls and shut drawers): the quad
	# is pulled a few cm toward your eye so the thing it sits on doesn't hide
	# it, but a wall, a drawer front or a lid does
	_mat.render_priority = 10
	_mat.albedo_color = Color(1.0, 0.95, 0.8, 0.0)
	_m.material_override = _mat
	_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_m)
	# the same rim on whatever small thing this is part of
	if get_parent() is Grabbable:
		for mi in get_parent().find_children("*", "MeshInstance3D", true, false):
			var m3 := mi as MeshInstance3D
			if m3 != _m and m3.mesh != null and m3.mesh.get_aabb().get_longest_axis_size() < 0.9:
				m3.material_overlay = _rim_mat()
				_rimmed.append(m3)


func _process(delta: float) -> void:
	_phase += delta * _rate * TAU
	var a := 0.0
	var flare := 0.0
	if on and player != null and is_instance_valid(player) and player.beam_on():
		var cam: Camera3D = player.camera
		var to := global_position - cam.global_position
		var d := to.length()
		var f: Vector3 = -player.flashlight.global_basis.z
		var cosang: float = f.dot(to / maxf(d, 0.001))
		var cone: float = cos(deg_to_rad(player.flashlight.spot_angle))
		if d < RANGE and cosang > cone and not _shut_away() and _clear(cam.global_position):
			# a steady little shimmer while the beam is on it, and a bright
			# flare every second or so
			var centre := clampf((cosang - cone) / (1.0 - cone), 0.0, 1.0)
			var near := clampf(1.3 - d / RANGE, 0.3, 1.0)
			a = 0.5 * (0.6 + 0.4 * centre) * near
			# a bright flare every second or so: the "shine" that tells you
			# there's something here (Ethan 2026-12-16)
			flare = pow(maxf(sin(_phase), 0.0), 10.0)
			a *= 1.0 + 2.2 * flare
			# a few screen pixels at any distance: small right up close so you
			# can still see the thing (Ethan), never a blob
			var size := clampf(d * 0.03, 0.014, 0.085) * (1.0 + 1.4 * flare)
			_m.scale = Vector3.ONE * size / 0.3
			_m.rotation.z = _phase * 0.05
			_m.global_position = global_position - to / maxf(d, 0.001) * minf(0.05, d * 0.3)
	elif on and player != null and is_instance_valid(player) and not player.beam_on() and _lure():
		# no torch: a rare faint wink at a thing you're facing, close by, so
		# the eye is drawn over to it
		var wink := pow(maxf(sin(_phase * 0.5), 0.0), 24.0)
		var to2 := global_position - player.camera.global_position
		a = 0.26 * wink
		_m.scale = Vector3.ONE * clampf(to2.length() * 0.02, 0.01, 0.045) / 0.3
		_m.global_position = global_position - to2.normalized() * 0.03
	_mat.albedo_color.a = a
	for m3 in _rimmed:
		if is_instance_valid(m3):
			(m3 as MeshInstance3D).material_overlay = _rim_mat() if on else null


## For the torchless wink: close, in front of you, in the clear.
func _lure() -> bool:
	var cam: Camera3D = player.camera
	var to := global_position - cam.global_position
	var d := to.length()
	if d > 6.0 or player.forward().dot(to / maxf(d, 0.001)) < 0.8:
		return false
	return not _shut_away() and _clear(cam.global_position)


## In a drawer that's shut (or nearly), or behind a door that's shut: nothing
## to see, whatever the depth buffer thinks.
func _shut_away() -> bool:
	var n := get_parent()
	while n != null:
		if n is PhysDrawer:
			return (n as PhysDrawer).x < 0.08
		n = n.get_parent()
	return false


func _clear(from: Vector3) -> bool:
	# walls and anything solid, and the hand-only things (drawer fronts,
	# cupboard doors): what it sits on, or is part of, doesn't count
	var q := PhysicsRayQueryParameters3D.create(from, global_position, 1 | Grabbable.LAYER_GRAB)
	var ex := [player.get_rid()]
	var n := get_parent()
	while n != null and ex.size() < 8:
		if n is CollisionObject3D:
			ex.append((n as CollisionObject3D).get_rid())
		for ch in n.get_children():
			if ch is CollisionObject3D and ch != n:
				ex.append((ch as CollisionObject3D).get_rid())
		if n is Grabbable:
			break
		n = n.get_parent()
	q.exclude = ex
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or (hit.position as Vector3).distance_to(global_position) < 0.05
