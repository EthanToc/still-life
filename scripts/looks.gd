extends Node
## Visual extras that sit on top of the game: the torch's beam pattern (fed to
## pixel_lit.gdshader through global uniforms), dust drifting in the beam, a
## faint haze along it, and moonlight through the windows (a pale pane and a
## patch on the floor, mullion cross and all) once night falls.
## Added by chapter.gd (and main.gd); reads the parent's `player` and `info`.

const TORCH_SPEC := 0.37      # marks the torch's SpotLight3D for the shader
const HAZE_LEN := 6.5
const MOON_TINT := Color(0.55, 0.64, 0.85)

var player: Player
var info: Dictionary
var _haze: MeshInstance3D
var _dust: CPUParticles3D
var _moon_level := 0.0


func _ready() -> void:
	var p := get_parent()
	player = p.player
	info = p.info if "info" in p and p.info is Dictionary else {}
	player.flashlight.light_specular = TORCH_SPEC
	_make_haze()
	_make_dust()
	if info.has("windows"):
		_make_windows()


func _process(_delta: float) -> void:
	var fl := player.flashlight
	var on := player.beam_on() and fl.visible and fl.light_energy > 0.01
	var b := fl.global_transform.basis
	RenderingServer.global_shader_parameter_set("flash_pos", fl.global_position if on else Vector3(0, -1000, 0))
	RenderingServer.global_shader_parameter_set("flash_dir", -b.z.normalized())
	RenderingServer.global_shader_parameter_set("flash_up", b.y.normalized())
	_haze.visible = on
	_dust.global_position = player.camera.global_position
	var p := get_parent()
	var night: float = p.night if "night" in p else 1.0
	_moon_level = smoothstep(0.35, 0.95, night)
	RenderingServer.global_shader_parameter_set("moon", _moon_level)


# ------------------------------------------------------------ the beam

const HAZE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
global uniform vec3 flash_pos;
global uniform vec3 flash_dir;
uniform float strength = 0.08;
uniform float len = 6.5;
varying vec3 wp;
const float B[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float t = clamp(dot(wp - flash_pos, flash_dir) / len, 0.0, 1.0);
	// thin near the lens, thickest a metre or two out, gone by the end
	float a = smoothstep(0.0, 0.18, t) * pow(1.0 - t, 1.7);
	// the cone's own surface seen edge-on is the beam's edge: soften it
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	a *= mix(0.35, 1.0, ndv);
	a *= strength;
	// dithered on world-pinned cells (10 cm), not on the screen
	vec3 wc = floor(wp / 0.1);
	float th = fract(sin(dot(wc, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	a = floor(a * 40.0 + th) / 40.0;
	ALBEDO = vec3(1.0, 0.9, 0.72) * a;
}
"""


func _make_haze() -> void:
	var cone := CylinderMesh.new()
	cone.height = HAZE_LEN
	cone.bottom_radius = 0.03
	cone.top_radius = tan(deg_to_rad(25.0)) * HAZE_LEN
	cone.radial_segments = 24
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	var sh := Shader.new()
	sh.code = HAZE_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("len", HAZE_LEN)
	_haze = MeshInstance3D.new()
	_haze.mesh = cone
	_haze.material_override = m
	_haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# cylinder runs along +Y: turn it so the wide end points down the beam
	_haze.rotation.x = -PI * 0.5
	_haze.position = Vector3(0, 0, -HAZE_LEN * 0.5)
	player.flashlight.add_child(_haze)


const DUST_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
global uniform vec3 flash_pos;
global uniform vec3 flash_dir;
varying float lit;
void vertex() {
	vec3 p = MODEL_MATRIX[3].xyz;
	vec3 d = p - flash_pos;
	float dist = length(d);
	float ca = dot(d / max(dist, 1e-3), flash_dir);
	float r = acos(clamp(ca, -1.0, 1.0)) / radians(26.0);
	lit = (1.0 - smoothstep(0.75, 1.0, r)) * smoothstep(0.25, 0.6, dist) * (1.0 - smoothstep(1.5, 4.5, dist));
	lit *= 0.6 + 0.6 * exp(-r * r / 0.05);
}
void fragment() {
	if (lit < 0.03) discard;
	ALBEDO = vec3(1.0, 0.92, 0.78) * lit * 1.3;
}
"""


func _make_dust() -> void:
	_dust = CPUParticles3D.new()
	_dust.amount = 260
	_dust.lifetime = 9.0
	_dust.preprocess = 9.0
	_dust.local_coords = false
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(3.0, 1.6, 3.0)
	_dust.direction = Vector3(0, 1, 0)
	_dust.spread = 180.0
	_dust.initial_velocity_min = 0.01
	_dust.initial_velocity_max = 0.05
	_dust.gravity = Vector3(0, -0.004, 0)
	_dust.damping_min = 0.0
	_dust.damping_max = 0.01
	var q := BoxMesh.new()
	q.size = Vector3.ONE * 0.009
	var sh := Shader.new()
	sh.code = DUST_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	q.material = m
	_dust.mesh = q
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dust)


# ------------------------------------------------------------ moonlight

const PANE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_add, depth_draw_never;
global uniform float moon;
uniform vec3 tint : source_color;
uniform vec2 size = vec2(1.0);
const float B[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
void fragment() {
	// in the glass's own texels (16 per metre), dithered like everything
	vec2 t = UV * size / 0.0625;
	vec2 fw = fwidth(t);
	float lod = exp2(ceil(log2(max(max(fw.x, fw.y), 0.25))));
	vec2 cell = floor(t / lod) * lod;
	vec2 uv = cell * 0.0625 / size;
	// paler towards the top of the glass, with a faint mottle of old glass
	float g = mix(0.55, 1.0, 1.0 - uv.y);
	float wob = 0.9 + 0.1 * sin(uv.x * 23.0 + uv.y * 7.0) * sin(uv.y * 17.0);
	float a = moon * 0.16 * g * wob;
	ivec2 q = ivec2(mod(floor(t / lod), 4.0));
	a = floor(a * 40.0 + (B[q.x + q.y * 4] + 0.5) / 16.0) / 40.0;
	ALBEDO = tint * a;
}
"""

const PATCH_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_add, depth_draw_never;
global uniform float moon;
uniform vec3 tint : source_color;
const float B[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 uv = UV;
	// the window frame and its cross of glazing bars throw dark lines
	float bar = 0.045;
	float mull = step(abs(uv.x - 0.5), bar * 0.6) + step(abs(uv.y - 0.5), bar * 0.8);
	float frame = 1.0 - step(bar, uv.x) * step(uv.x, 1.0 - bar) * step(bar, uv.y) * step(uv.y, 1.0 - bar);
	float a = (1.0 - clamp(mull + frame, 0.0, 1.0));
	// soft penumbra at the far edge, brightest near the window
	a *= mix(1.0, 0.65, uv.y) * smoothstep(0.0, 0.08, min(uv.x, 1.0 - uv.x) + 0.04);
	a *= moon * 0.2;
	// dithered in world-pinned texels (16 per metre, like every surface),
	// coarser far away so a cell is never smaller than a screen pixel
	vec2 t = wp.xz / 0.0625;
	vec2 fw = fwidth(t);
	float lod = exp2(ceil(log2(max(max(fw.x, fw.y), 0.25))));
	ivec2 q = ivec2(mod(floor(t / lod), 4.0));
	float th = (B[q.x + q.y * 4] + 0.5) / 16.0;
	a = floor(a * 8.0 + th) / 8.0;
	ALBEDO = tint * a;
}
"""


func _make_windows() -> void:
	var pane_sh := Shader.new()
	pane_sh.code = PANE_SHADER
	var pane_m := ShaderMaterial.new()
	pane_m.shader = pane_sh
	pane_m.set_shader_parameter("tint", MOON_TINT)
	var patch_sh := Shader.new()
	patch_sh.code = PATCH_SHADER
	var patch_m := ShaderMaterial.new()
	patch_m.shader = patch_sh
	patch_m.set_shader_parameter("tint", MOON_TINT)
	var root := Node3D.new()
	root.name = "Moonlight"
	get_parent().add_child(root)
	var frame_m := Props.mat("wood_dark")
	for w in info.windows:
		var along := Vector3.RIGHT if w.axis == "x" else Vector3.BACK
		var nrm := Vector3.BACK if w.axis == "x" else Vector3.RIGHT
		var a: float = w.a
		var b: float = w.b
		var y0: float = w.y0
		var y1: float = w.y1
		var c: float = w.c
		var mid_a := (a + b) * 0.5
		var mid_y := (y0 + y1) * 0.5
		var centre := Vector3(mid_a, mid_y, c) if w.axis == "x" else Vector3(c, mid_y, mid_a)
		var wid := b - a
		var hgt := y1 - y0
		# the glass
		var q := QuadMesh.new()
		q.size = Vector2(wid, hgt)
		var pane := MeshInstance3D.new()
		pane.mesh = q
		var pm: ShaderMaterial = pane_m.duplicate()
		pm.set_shader_parameter("size", Vector2(wid, hgt))
		pane.material_override = pm
		pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(pane)
		pane.global_position = centre
		if w.axis == "z":
			pane.rotation.y = PI * 0.5
		# frame and glazing bars, the full depth of the wall
		var d := 0.22
		var fb := 0.05
		_bar(root, centre + Vector3.UP * (hgt * 0.5 - fb * 0.5), along, wid, fb, d, frame_m)
		_bar(root, centre - Vector3.UP * (hgt * 0.5 - fb * 0.5), along, wid, fb, d, frame_m)
		_bar(root, centre + along * (wid * 0.5 - fb * 0.5), along, fb, hgt, d, frame_m)
		_bar(root, centre - along * (wid * 0.5 - fb * 0.5), along, fb, hgt, d, frame_m)
		_bar(root, centre, along, wid, 0.03, 0.06, frame_m)
		_bar(root, centre, along, 0.03, hgt, 0.06, frame_m)
		# a sill on the inside
		var inside := _inside(centre, nrm, w.floor)
		if inside == Vector3.ZERO:
			continue
		_bar(root, centre - Vector3.UP * (hgt * 0.5 + 0.02) + inside * 0.13, along, wid + 0.12, 0.04, 0.1, frame_m)
		# the moon's light on the floor: the window projected down and in
		var lat := along * 0.18
		var dirh := inside * 0.55 + lat
		var fy: float = w.floor + 0.015
		var corners := []
		for v in [[0.0, 0.0], [1.0, 0.0], [1.0, 1.0], [0.0, 1.0]]:
			var pa: float = lerpf(a, b, v[0])
			var py: float = lerpf(y0, y1, v[1])
			var p := Vector3(pa, py, c) if w.axis == "x" else Vector3(c, py, pa)
			var drop: float = py - w.floor
			var f := Vector3(p.x, fy, p.z) + dirh * drop
			corners.append(f)
		var am := _quad(corners)
		var patch := MeshInstance3D.new()
		patch.mesh = am
		patch.material_override = patch_m
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(patch)


## The unit normal pointing into a room from a window in an outside wall,
## or ZERO if neither side is a room (barn, sheds).
func _inside(centre: Vector3, nrm: Vector3, floor_y: float) -> Vector3:
	for s in [1.0, -1.0]:
		var p: Vector3 = centre + nrm * s * 0.6
		for r in info.get("rooms", []):
			if r.rect.has_point(Vector2(p.x, p.z)) and absf(r.y0 - floor_y) < 0.3:
				return nrm * s
	return Vector3.ZERO


func _bar(parent: Node3D, pos: Vector3, along: Vector3, l: float, h: float, d: float, m: Material) -> void:
	var size := Vector3(l, h, d) if along == Vector3.RIGHT else Vector3(d, h, l)
	Props.box(parent, size, pos, m)


## Floor quad from four world corners (window bottom-left, bottom-right,
## top-right, top-left projected), UV x across, y away from the wall.
func _quad(c: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_normal(Vector3.UP)
		st.set_uv(uvs[i])
		st.add_vertex(c[i])
	return st.commit()
