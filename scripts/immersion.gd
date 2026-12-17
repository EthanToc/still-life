class_name Immersion
extends Node
## The world answers you (Ethan, 2026-12-16): four small things that make the
## farm feel lived in and you feel hunted.
##
##   breath  your breath smokes outdoors, lit by the torch, and comes quick
##           and big when you run or it is after you. Crouch (hold breath)
##           and it stops. Indoors it doesn't show.
##   moths   a few moths flit round every lit yard bulb and scatter when you
##           come close or run past, then drift back.
##   glass   in the rain, drops and streaks run down every window pane and
##           blur what's behind them (the yard, a shape standing in it).
##   fear    while the creature is actually after you (chasing, charging or
##           openly hunting): a heartbeat pulse in the edges of the picture,
##           the edges narrowing, and the hand holding the torch shaking.
##           Off with Settings > Fear effects.
##
## Fear never comes from how close a disguised creature is: only from its own
## state (Mimic.State), so a hiding disguise gives nothing away.
##
## Dev: `-- --immersion --part=breath|moths|glass|fear --out=DIR` films stills
## (scripts/dev_immersion.gd).

const MOTHS_PER_LAMP := 5
const MOTH_RANGE := 28.0        # only lamps this close to you are animated
const GLASS_RANGE := 16.0

const GLASS_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float wet = 0.0;
uniform vec2 size = vec2(1.0, 1.0);

float rnd(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec2 p = UV * size;                  // metres across the glass
	float cw = 0.075;                    // a column of drops every 7.5 cm
	float cx = p.x / cw;
	float col = floor(cx);
	float r = rnd(vec2(col, 3.1));
	float r2 = rnd(vec2(col, 8.7));
	float fx = fract(cx) - 0.5;
	// one fat drop per column slides down in fits: stops, then runs
	float cyc = TIME * (0.05 + 0.07 * r) + r2 * 9.0;
	float slide = fract(cyc);
	float yd = (slide + 0.35 * sin(cyc * 12.0 + r * 6.0) * 0.05) * (size.y + 0.4) - 0.2;
	float wob = sin(p.y * 7.0 + r * 20.0) * 0.07 * (0.4 + r);
	float dx = fx + wob;
	float dy = (p.y - yd) / cw;
	float head = smoothstep(0.30, 0.10, length(vec2(dx * 1.0, dy * 0.7)));
	// the trail: thin, above the drop, thinner the further up, gone after a bit
	float len = 1.4 + 3.0 * r2;
	float above = clamp(-dy / len, 0.0, 1.0);
	float trail = step(0.0, -dy) * (1.0 - above) * smoothstep(0.075 * (0.5 + 0.5 * (1.0 - above)), 0.0, abs(dx));
	trail *= 0.7 * step(0.25, r);        // a few columns have no drop at all
	// beads that stay put
	vec2 bp = p / 0.055;
	vec2 bc = floor(bp);
	float br = rnd(bc + 11.0);
	vec2 bo = vec2(rnd(bc + 2.0), rnd(bc + 5.0)) * 0.6 + 0.2;
	float bead = step(0.55, br) * smoothstep(0.26 * (0.4 + br * 0.6), 0.1, length(fract(bp) - bo));
	float mask = clamp(head + trail + bead, 0.0, 1.0);
	// a drop is a little lens: it shows the yard shifted and sharper; the
	// rest of the glass is wet and blurs it
	vec2 bend = vec2(dx * 0.02, -0.012) * (head + bead);
	vec3 sharp = textureLod(screen_tex, SCREEN_UV + bend, 0.0).rgb;
	vec3 soft = textureLod(screen_tex, SCREEN_UV, 1.6).rgb * 0.9;
	vec3 c = mix(soft, sharp * 1.18, mask);
	// the edge of each drop catches a little light
	c += vec3(0.5, 0.55, 0.65) * (head * smoothstep(0.1, 0.3, length(vec2(dx, dy * 0.7))) * 0.06 + bead * 0.04);
	ALBEDO = c;
	ALPHA = clamp(wet, 0.0, 1.0);
}
"""

var c                          # the chapter
var p: Player
var fear := 0.0                # 0..1, how hunted you are right now
var force_fear := -1.0         # dev: >= 0 overrides
var _beat := 0.0               # heartbeat clock, in beats
var _pulse := 0.0

# breath
var _breath: CPUParticles3D
var _breath_t := 2.0

# moths
var _lamps: Array = []         # [{node, moths: [{n, goal, at, vel, flee, hold}], }]
var _moth_mesh: QuadMesh
var _moth_mat: StandardMaterial3D        # pale: a moth out in the dark, caught by the light
var _moth_dark: StandardMaterial3D       # dark: one against the bulb's glow

# glass
var _panes: Array = []         # [{node, centre}]
var _glass_wet := 0.0


func setup(chapter) -> void:
	c = chapter
	p = c.player
	_build_breath()
	_build_moths()
	_build_glass()


# ------------------------------------------------------------------ breath

func _build_breath() -> void:
	_breath = CPUParticles3D.new()
	_breath.top_level = true
	_breath.amount = 9
	_breath.lifetime = 1.5
	_breath.one_shot = true
	_breath.explosiveness = 0.8
	_breath.randomness = 0.5
	_breath.emitting = false
	_breath.local_coords = false
	_breath.direction = Vector3(0, 0.12, -1)
	_breath.spread = 14.0
	_breath.initial_velocity_min = 0.35
	_breath.initial_velocity_max = 0.8
	_breath.gravity = Vector3(0, 0.07, 0)
	_breath.damping_min = 0.5
	_breath.damping_max = 0.9
	_breath.scale_amount_min = 0.55
	_breath.scale_amount_max = 0.95
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 1.5))
	_breath.scale_amount_curve = grow
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.18, Color(1, 1, 1, 0.4))
	_breath.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(0.2, 0.2)
	var m := StandardMaterial3D.new()
	var t := GradientTexture2D.new()
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	var gg := Gradient.new()
	gg.set_color(0, Color(1, 1, 1, 1))
	gg.set_color(1, Color(1, 1, 1, 0))
	t.gradient = gg
	m.albedo_texture = t
	m.albedo_color = Color(0.82, 0.88, 0.95)
	# lit alone it goes black in the dark: a pale glow of its own keeps it a
	# faint white mist, and the torch lights it up on top
	m.emission_enabled = true
	m.emission = Color(0.5, 0.55, 0.64)
	m.emission_energy_multiplier = 1.0
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	q.material = m
	_breath.mesh = q
	add_child(_breath)


func _breath_step(delta: float) -> void:
	var outdoors: bool = not c._sheltered()
	var holding: bool = p.crouched and p.velocity.length() < 0.3
	if not outdoors or holding or p.hidden != "" or p.crawling:
		_breath_t = maxf(_breath_t, 0.8)
		return
	var running: bool = p.velocity.length() > 3.4
	var effort := clampf(maxf(fear, 1.0 if running else 0.0), 0.0, 1.0)
	_breath_t -= delta
	if _breath_t > 0.0:
		return
	_breath_t = lerpf(3.1, 0.62, effort) * randf_range(0.9, 1.1)
	var cam: Camera3D = p.camera
	var f := -cam.global_transform.basis.z
	_breath.global_position = cam.global_position + f * 0.2 + Vector3(0, -0.13, 0)
	_breath.global_basis = Basis.looking_at(f, Vector3.UP)
	_breath.amount = 8 + int(effort * 8.0)
	_breath.initial_velocity_max = lerpf(0.7, 1.5, effort)
	_breath.scale_amount_max = lerpf(0.9, 1.3, effort)
	_breath.restart()
	_breath.emitting = true


# ------------------------------------------------------------------- moths

func _build_moths() -> void:
	_moth_mesh = QuadMesh.new()
	_moth_mesh.size = Vector2(0.075, 0.05)
	_moth_mat = StandardMaterial3D.new()
	_moth_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_moth_mat.albedo_color = Color(1.0, 0.95, 0.8)
	_moth_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_moth_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_moth_dark = _moth_mat.duplicate()
	_moth_dark.albedo_color = Color(0.05, 0.04, 0.035)
	for l in c.info.get("yard_lights", []):
		var lamp := {"node": l.node, "moths": []}
		for i in MOTHS_PER_LAMP:
			var mi := MeshInstance3D.new()
			mi.mesh = _moth_mesh
			mi.material_override = _moth_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.top_level = true
			mi.visible = false
			add_child(mi)
			lamp.moths.append({"n": mi, "goal": Vector3.ZERO, "at": randf() * 0.3, "vel": Vector3.ZERO,
				"flee": 0.0, "phase": randf() * TAU})
		_lamps.append(lamp)


func _moth_step(delta: float) -> void:
	var raining: bool = c.rain != null and c.rain.wet > 0.4
	var pp: Vector3 = p.global_position
	var fast: bool = p.velocity.length() > 3.2
	for lamp in _lamps:
		var node: Node3D = lamp.node
		var on: bool = is_instance_valid(node) and node.is_visible_in_tree() and not raining
		var centre: Vector3 = node.global_position if is_instance_valid(node) else Vector3.ZERO
		var near: bool = on and centre.distance_to(pp) < MOTH_RANGE
		for m in lamp.moths:
			var mi: MeshInstance3D = m.n
			if not near:
				mi.visible = false
				continue
			if not mi.visible:
				mi.visible = true
				mi.global_position = centre + Vector3(randf_range(-0.4, 0.4), randf_range(-0.3, 0.3), randf_range(-0.4, 0.4))
			var pos: Vector3 = mi.global_position
			var dp := pos.distance_to(pp)
			# you come close, or run past: they scatter
			if m.flee <= 0.0 and (dp < 1.7 or (fast and dp < 4.0)):
				m.flee = randf_range(4.0, 7.5)
				var away := (pos - pp)
				away.y = 0.0
				if away.length() < 0.1:
					away = Vector3(randf() - 0.5, 0, randf() - 0.5)
				m.vel = (away.normalized() + Vector3(0, randf_range(0.1, 0.5), 0)).normalized() * randf_range(2.2, 3.4)
			if m.flee > 0.0:
				m.flee -= delta
				# fly off, then flutter back to the light
				var back := clampf(1.0 - m.flee / 3.0, 0.0, 1.0)
				var to: Vector3 = (centre - pos).normalized() * 1.1
				m.vel = m.vel.lerp(to, delta * (0.4 + 2.0 * back))
				pos += m.vel * delta + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.02
			else:
				m.at -= delta
				if m.at <= 0.0:
					m.at = randf_range(0.08, 0.35)
					m.goal = centre + Vector3(randf_range(-1, 1), randf_range(-0.7, 0.7), randf_range(-1, 1)).normalized() * randf_range(0.12, 0.5)
				var d: Vector3 = m.goal - pos
				m.vel = m.vel.lerp(d.normalized() * 1.1, minf(delta * 7.0, 1.0))
				pos += m.vel * delta
			m.phase += delta * 55.0
			mi.global_position = pos
			# wings: the quad flaps wide and narrow
			mi.scale = Vector3(0.7 + 0.5 * absf(sin(m.phase)), 1.0, 1.0)
			# against the glow a moth is a dark flick; out in the dark, a pale one
			mi.material_override = _moth_dark if pos.distance_to(centre) < 0.4 else _moth_mat


# ------------------------------------------------------------------- glass

func _build_glass() -> void:
	var sh := Shader.new()
	sh.code = GLASS_SHADER
	var root := Node3D.new()
	root.name = "RainGlass"
	add_child(root)
	for w in c.info.get("windows", []):
		var nrm := Vector3.BACK if w.axis == "x" else Vector3.RIGHT
		var mid_a: float = (float(w.a) + float(w.b)) * 0.5
		var mid_y: float = (float(w.y0) + float(w.y1)) * 0.5
		var centre := Vector3(mid_a, mid_y, w.c) if w.axis == "x" else Vector3(w.c, mid_y, mid_a)
		var inside := _inside(centre, nrm, w.floor)
		# the drops sit on the outside of the glass
		var out_n: Vector3 = -inside if inside != Vector3.ZERO else nrm
		var q := QuadMesh.new()
		q.size = Vector2(float(w.b) - float(w.a), float(w.y1) - float(w.y0))
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("size", q.size)
		mat.render_priority = 3
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		root.add_child(mi)
		mi.global_position = centre + out_n * 0.012
		if w.axis == "z":
			mi.rotation.y = PI * 0.5
		_panes.append({"node": mi, "mat": mat, "centre": centre})


func _inside(centre: Vector3, nrm: Vector3, floor_y: float) -> Vector3:
	for s in [1.0, -1.0]:
		var q: Vector3 = centre + nrm * s * 0.6
		for r in c.info.get("rooms", []):
			if r.rect.has_point(Vector2(q.x, q.z)) and absf(r.y0 - floor_y) < 0.3:
				return nrm * s
	return Vector3.ZERO


func _glass_step(delta: float) -> void:
	var want: float = c.rain.wet if (c.rain != null and c.rain.on) else 0.0
	_glass_wet = move_toward(_glass_wet, want, delta * 0.25)
	var pp := p.global_position
	for pn in _panes:
		var mi: MeshInstance3D = pn.node
		var show: bool = _glass_wet > 0.03 and (pn.centre as Vector3).distance_to(pp) < GLASS_RANGE
		mi.visible = show
		if show:
			(pn.mat as ShaderMaterial).set_shader_parameter("wet", _glass_wet)


# -------------------------------------------------------------------- fear

## How hunted you are, from the creature's own state: chasing, about to
## strike, or openly hunting. A disguise that is merely sitting there gives
## nothing, wherever it is.
func _fear_target() -> float:
	if force_fear >= 0.0:
		return force_fear
	var hunt = c.get("hunt")
	if hunt == null:
		return 0.0
	var t := 0.0
	for m in hunt.mimics:
		if not is_instance_valid(m):
			continue
		match m.state:
			Mimic.State.CHARGING, Mimic.State.POUNCING:
				t = maxf(t, 1.0)
			Mimic.State.CHASING:
				var d: float = m.global_position.distance_to(p.global_position)
				t = maxf(t, 0.75 + 0.25 * clampf(1.0 - d / 20.0, 0.0, 1.0))
			Mimic.State.HUNTING:
				t = maxf(t, 0.4)
	return t


func _fear_step(delta: float) -> void:
	var t := _fear_target() if GameSettings.fear_fx else 0.0
	fear = move_toward(fear, t, delta * (0.9 if t > fear else 0.12))
	var amp := smoothstep(0.08, 0.5, fear)
	var bpm := lerpf(66.0, 132.0, fear)
	_beat = fmod(_beat + delta * bpm / 60.0, 1.0)
	# lub... dub
	var dub := maxf(_beat - 0.3, 0.0)
	var pulse := exp(-_beat * 13.0) + 0.7 * (exp(-dub * 13.0) if _beat >= 0.3 else 0.0)
	_pulse = pulse * amp
	var mat = _film()
	if mat != null:
		mat.set_shader_parameter("fear_pulse", _pulse)
		mat.set_shader_parameter("fear_narrow", fear * 0.8 if GameSettings.fear_fx else 0.0)
	# the hand shakes, a little more with every beat
	p.fear_shake = Basis()
	if GameSettings.fear_fx and fear > 0.12:
		var a := (0.004 + 0.016 * fear) * (1.0 + _pulse * 0.6) * GameSettings.shake_amt
		var tt := Time.get_ticks_msec() * 0.001
		var rx := (sin(tt * 21.0) * 0.6 + sin(tt * 34.0 + 1.1) * 0.4) * a
		var ry := (sin(tt * 17.0 + 0.4) * 0.6 + sin(tt * 29.0) * 0.4) * a
		p.fear_shake = Basis.from_euler(Vector3(rx, ry, 0.0))


func _film() -> ShaderMaterial:
	var b = get_tree().current_scene
	if b != null and "mat" in b:
		return b.mat
	return null


func _process(delta: float) -> void:
	if c == null or p == null:
		return
	_breath_step(delta)
	_moth_step(delta)
	_glass_step(delta)
	_fear_step(delta)
