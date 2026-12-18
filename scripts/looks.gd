extends Node
## Visual extras that sit on top of the game: the torch's beam pattern (fed to
## pixel_lit.gdshader through global uniforms), a faint haze along it, and moonlight through the windows (a pale pane and a
## patch on the floor, mullion cross and all) once night falls.
## Added by chapter.gd (and main.gd); reads the parent's `player` and `info`.

const TORCH_SPEC := 0.37      # marks the torch's SpotLight3D for the shader
const HAZE_LEN := 6.5
const MOON_TINT := Color(0.55, 0.64, 0.85)

var player: Player
var info: Dictionary
var _haze: MeshInstance3D
var _detail_applied := 0.0
var _moon_level := 0.0
var _glints := {}   # CreatureBody -> [MeshInstance3D x3]
var _glint_mat: ShaderMaterial
var _shadow_t := 0.0
var shadowed_lights := 2   # 3 with the hiding clutter (more cast shadows)
var _dress: Node3D
const EYE_CLOSE := 3.5     # matching skin: a disguised creature opens its eyes only this close
const SHADOW_TRIM := 0.85


func _ready() -> void:
	process_priority = 70
	var p := get_parent()
	player = p.player
	info = p.info if "info" in p and p.info is Dictionary else {}
	player.flashlight.light_specular = TORCH_SPEC
	# generous bias: on some GPUs the torch shadowed the very wall it lit in
	# diagonal bands that slid as the beam moved (shadow acne, Ethan
	# 2026-12-07). Nothing in the house is thin enough to leak at this bias.
	player.flashlight.shadow_bias = 0.15
	player.flashlight.shadow_normal_bias = 3.0
	_make_haze()
	if info.has("windows"):
		_make_windows()


func _process(_delta: float) -> void:
	var fl := player.flashlight
	var on := player.beam_on() and fl.visible and fl.light_energy > 0.01
	var b := fl.global_transform.basis
	RenderingServer.global_shader_parameter_set("flash_pos", fl.global_position if on else Vector3(0, -1000, 0))
	RenderingServer.global_shader_parameter_set("flash_dir", -b.z.normalized())
	RenderingServer.global_shader_parameter_set("flash_up", b.y.normalized())
	_haze.visible = on and GameSettings.haze
	var p := get_parent()
	var night: float = p.night if "night" in p else 1.0
	_moon_level = smoothstep(0.35, 0.95, night)
	RenderingServer.global_shader_parameter_set("moon", _moon_level * (1.0 - (p.rain.blind if "rain" in p and p.rain else 0.0)))
	_options(fl)
	_eyeshine(on)
	_fade_shadows(_delta)
	_shadow_t -= _delta
	if _shadow_t <= 0.0:
		_shadow_t = 0.25
		_pick_shadows()
		_apply_detail_range()


# ------------------------------------------------------------ options to try
# Ways to hide the creature again (GameSettings: ps1, tight_torch, clutter,
# skin_match; edge_dither and the shaders' side live in pixel_lit/film).

func _options(fl: SpotLight3D) -> void:
	if GameSettings.tight_torch:
		# a narrow beam (the player's own flare/widen still scales it) that
		# runs out a few metres off; the shader fades the light to match
		fl.spot_angle *= 19.0 / 27.0
		fl.spot_range = 25.0   # was 5, then 15, then 25 (Ethan 2026-12-17: further again)
	else:
		fl.spot_range = 32.0
	# a preset's own count wins over an old saved one (older saves stored 2)
	var sl: int = GameSettings.PRESETS[GameSettings.preset].shadow_lights if GameSettings.PRESETS.has(GameSettings.preset) else GameSettings.shadow_lights
	shadowed_lights = sl + (1 if GameSettings.clutter else 0)
	if GameSettings.clutter and _dress == null and info.has("spots"):
		_dress = load("res://scripts/hiding_clutter.gd").build(get_parent(), info.spots)
	elif not GameSettings.clutter and _dress != null:
		_dress.queue_free()
		_dress = null
	if GameSettings.skin_match:
		# a disguised creature keeps its eyes shut until you are close
		for b in get_tree().get_nodes_in_group("creature_bodies"):
			var body := b as CreatureBody
			if body != null and body.disguise != "" and body.global_position.distance_to(player.global_position) > EYE_CLOSE:
				body.eyes_open = false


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
	// smooth: no dither (Ethan 2026-12-12; a leftover dither here read as
	// streaky lines shifting across walls and tables in the beam, 2026-12-16)
	ALBEDO = vec3(1.0, 0.9, 0.72) * a;
}
"""


func _make_haze() -> void:
	var cone := CylinderMesh.new()
	cone.height = HAZE_LEN
	cone.bottom_radius = 0.03
	cone.top_radius = tan(deg_to_rad(25.0)) * HAZE_LEN
	cone.radial_segments = 48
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
		# (none through an inside window, like the kitchen's into the mudroom)
		if _in_room(centre - inside * 0.6, w.floor):
			continue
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


func _in_room(p: Vector3, floor_y: float) -> bool:
	for r in info.get("rooms", []):
		if r.rect.has_point(Vector2(p.x, p.z)) and absf(r.y0 - floor_y) < 0.3:
			return true
	return false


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


# ------------------------------------------------------------ eyeshine

## Ethan's tell (2026-12-07): like a cat's, its eyes throw the torch back.
## Strongest in the beam's spill just outside the bright cone, so while the
## rest of it is still dark you catch two or three pale points in a corner.
## Needs its eyes open (true form) and uncovered, and its head facing you.
## Each glint is drawn at the eye's real position, about a game pixel big.
const GLINT_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
uniform float glow = 0.0;
void vertex() {
	// face the camera
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
uniform float threshold = 0.3;
void fragment() {
	// one game pixel, faint. Each eye has its own threshold in the dither,
	// so as the light's angle changes the eyes come and go one by one and
	// seem to shift, rather than flicker
	if (glow < threshold) discard;
	// a bright pinpoint: the film's bloom gives it a soft halo
	ALBEDO = vec3(1.0, 1.0, 0.85);
}
"""


func _eyeshine(torch_on: bool) -> void:
	var cam := player.camera
	var bodies := get_tree().get_nodes_in_group("creature_bodies")
	for b in _glints.keys():
		if not is_instance_valid(b) or not (b in bodies):
			for g in _glints[b]:
				if is_instance_valid(g):
					g.queue_free()
			_glints.erase(b)
	var fl := player.flashlight
	var fpos := fl.global_position
	var fdir := -fl.global_transform.basis.z.normalized()
	var px_m := 2.0 * tan(deg_to_rad(cam.fov * 0.5)) / 180.0   # metres per game pixel at 1 m
	for b in bodies:
		var body := b as CreatureBody
		if body == null:
			continue
		if not _glints.has(body):
			_glints[body] = _make_glints()
		var gl: Array = _glints[body]
		var pts: Array = body.eye_points()
		var show: bool = torch_on and body.is_visible_in_tree() and body.eyes_open and not body.eyes_covered
		for i in gl.size():
			var g: MeshInstance3D = gl[i]
			if not show or i >= pts.size():
				g.visible = false
				continue
			var e: Vector3 = pts[i]
			var to_cam := cam.global_position - e
			var dist := to_cam.length()
			var d := e - fpos
			var r := acos(clampf(d.normalized().dot(fdir), -1.0, 1.0)) / deg_to_rad(27.0)
			# the faint spill reaches well past the beam's rim, out to the
			# dark edges of the screen; straight in the beam it's weaker
			var reach := smoothstep(3.4, 2.6, r)
			var direct := 1.0 - 0.25 * smoothstep(1.0, 0.6, r)
			var facing := smoothstep(0.0, 0.6, body.eye_fwd.dot(to_cam / maxf(dist, 0.001)))
			var rng := 1.0 - smoothstep(10.0, 18.0, dist)
			var near := smoothstep(0.5, 1.2, dist)   # right in your face you just see the eye
			var glow := reach * direct * facing * rng * near
			g.visible = glow > 0.1
			if not g.visible:
				continue
			(g.material_override as ShaderMaterial).set_shader_parameter("glow", glow)
			# a little toward you so the brow doesn't hide it; about one game
			# pixel big whatever the distance
			g.global_position = e + to_cam / dist * 0.06
			var sz := maxf(dist * px_m * 1.0, 0.01)
			g.scale = Vector3(sz, sz, 1.0)


func _make_glints() -> Array:
	if _glint_mat == null:
		var sh := Shader.new()
		sh.code = GLINT_SHADER
		_glint_mat = ShaderMaterial.new()
		_glint_mat.shader = sh
	var out := []
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	for i in 3:
		var g := MeshInstance3D.new()
		g.mesh = q
		var gm: ShaderMaterial = _glint_mat.duplicate()
		gm.set_shader_parameter("threshold", [0.22, 0.42, 0.32][i])
		g.material_override = gm
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.visible = false
		get_parent().add_child(g)
		out.append(g)
	return out


# ------------------------------------------------------------ room lights

## Room lights without shadows shine straight through walls into the next
## room. Every shadowed omni light is another set of render passes, so only
## the couple of lamps nearest you (on your floor) cast shadows.
## Low graphics preset: small props (books, cups, tools) stop being drawn past
## GameSettings.detail_range. Walks the world only when the setting changes.
func _apply_detail_range() -> void:
	if is_equal_approx(GameSettings.detail_range, _detail_applied):
		return
	_detail_applied = GameSettings.detail_range
	var world: Node = get_parent().get("world")
	if world == null:
		return
	var stack: Array = [world]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var small := mi.get_aabb().get_longest_axis_size() * maxf(mi.global_transform.basis.get_scale().x, 0.01) < 0.5
		mi.visibility_range_end = GameSettings.detail_range if (small and GameSettings.detail_range > 0.0) else 0.0
		mi.visibility_range_end_margin = 1.5
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


var _fade := {}   # lamp -> how much of its shadow is showing, 0..1
var _want := {}   # lamp -> true while it should have shadows
const SHADOW_FADE := 1.0   # seconds for a lamp's shadows to come in or go out


## Which lamps cast shadows depends on the ROOM you are in (its own lamps, then
## the lamps of the rooms that open off it), not on where in the room you
## stand or look, so nothing changes while you stay put. Outside the house it
## falls back to the nearest lamps. A lamp gaining or losing shadows fades its
## shadow over SHADOW_FADE seconds instead of popping.
func _pick_shadows() -> void:
	if not info.has("lights"):
		return
	var eye := player.camera.global_position
	var ls: Array = []
	for l in info.lights:
		var n: Light3D = l.node
		if is_instance_valid(n):
			ls.append(n)
	var chosen: Array = _room_lamps(ls, eye)
	if chosen.is_empty():
		var fwd := -player.camera.global_transform.basis.z
		ls.sort_custom(func(a, b): return _light_cost(a, eye, fwd) < _light_cost(b, eye, fwd))
		chosen = ls.slice(0, shadowed_lights)
	_want.clear()
	for n in chosen:
		if n.is_visible_in_tree():
			_want[n] = true
	for n in ls:
		if _want.has(n) and not _fade.has(n):
			_fade[n] = 0.0


func _room_of(p: Vector3) -> Dictionary:
	for r in info.get("rooms", []):
		if r.rect.has_point(Vector2(p.x, p.z)) and p.y > r.y0 - 0.5 and p.y < r.y1:
			return r
	return {}


func _room_lamps(ls: Array, eye: Vector3) -> Array:
	var here := _room_of(eye)
	if here.is_empty() or here.id == "crawlspace":
		return []
	var grown: Rect2 = here.rect.grow(0.6)
	var out: Array = []
	var near: Array = []
	for n in ls:
		var r := _room_of(n.global_position - Vector3(0, 0.3, 0))
		if r.is_empty() or absf(r.y0 - here.y0) > 1.0:
			continue
		if r.id == here.id:
			out.append(n)
		elif grown.intersects(r.rect.grow(0.6)):
			near.append(n)
	var c: Vector2 = here.rect.get_center()
	near.sort_custom(func(a, b): return Vector2(a.global_position.x, a.global_position.z).distance_to(c) < Vector2(b.global_position.x, b.global_position.z).distance_to(c))
	out.append_array(near)
	return out.slice(0, shadowed_lights)


func _fade_shadows(delta: float) -> void:
	for n in _fade.keys():
		if not is_instance_valid(n):
			_fade.erase(n)
			continue
		var f: float = move_toward(_fade[n], 1.0 if _want.has(n) else 0.0, delta / SHADOW_FADE)
		_fade[n] = f
		var mine: float = n.get_meta("looks_energy", -1.0)
		var base: float = n.get_meta("looks_base", n.light_energy)
		if mine >= 0.0 and not is_equal_approx(n.light_energy, mine):
			base = n.light_energy   # someone else set the energy: start from theirs
		# shadowed lamps come out ~15% brighter in Compatibility: trim by the
		# same fade so a lamp doesn't pop as its shadow comes in
		var e := base * lerpf(1.0, SHADOW_TRIM, f)
		n.set_meta("looks_base", base)
		n.set_meta("looks_energy", e)
		n.light_energy = e
		n.shadow_opacity = f
		n.shadow_enabled = f > 0.001
		if f <= 0.0 and not _want.has(n):
			_fade.erase(n)


func _light_cost(l: Light3D, eye: Vector3, fwd: Vector3) -> float:
	var d := l.global_position - eye
	# another floor counts as much further away
	var cost := Vector2(d.x, d.z).length() + absf(d.y) * 4.0
	# What you are looking at counts as much as where you stand: a lamp over
	# the room ahead of you gets shadows too, so the table across the room
	# looks the same from the doorway as from beside it (Ethan 2026-12-17: the
	# lighting and shadows changed with where he stood).
	var flat := Vector3(fwd.x, 0.0, fwd.z).normalized() * 4.0
	var df := l.global_position - (eye + flat)
	cost = minf(cost, Vector2(df.x, df.z).length() + absf(df.y) * 4.0)
	# stickiness: a lamp already casting shadows stays unless clearly beaten,
	# so lamps don't swap back and forth at the boundary
	if l.shadow_enabled:
		cost *= 0.75
	return cost
