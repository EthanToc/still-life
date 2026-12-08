class_name Tells
## Small bits of set dressing that say "this one is different" without a
## word on screen (Ethan, 2026-12-08: interactables should read in the world,
## e.g. the loose brick an off colour). Each puzzle object gets a few: a
## colour that doesn't match its neighbours, wear where hands and feet have
## been, debris under it. All decals sit a few mm off the surface and have
## no colliders.

static var _mats := {}


## A one-off material in the house shader: `a` lit, `b` its pattern colour.
static func mat(key: String, a: Color, b: Color, pattern := 0) -> ShaderMaterial:
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = Props.SHADER
		m.set_shader_parameter("base_color", a)
		m.set_shader_parameter("alt_color", b)
		m.set_shader_parameter("pattern", pattern)
		_mats[key] = m
	return _mats[key]


static func pale() -> ShaderMaterial:      # scuffed bare boards / scraped concrete
	return mat("scuff", Color(0.74, 0.66, 0.5), Color(0.64, 0.57, 0.43))


static func crumb() -> ShaderMaterial:     # mortar dust, plaster grit
	return mat("crumb", Color(0.66, 0.62, 0.54), Color(0.56, 0.53, 0.46))


static func white() -> ShaderMaterial:     # bird lime
	return mat("lime", Color(0.95, 0.94, 0.88), Color(0.85, 0.84, 0.78))


static func crack() -> ShaderMaterial:     # dark hairline in glass or plaster
	return mat("crack", Color(0.03, 0.03, 0.035), Color(0.05, 0.05, 0.05))


## Scrape marks on a floor at `y`, from `a` to `b` (x/z), in `lanes` lines
## `gap` apart across the direction of travel. Pale and a little ragged.
static func scrapes(parent: Node3D, a: Vector3, b: Vector3, y: float, lanes: Array, seed_ := 1) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var d := Vector3(b.x - a.x, 0, b.z - a.z)
	var along := d.normalized()
	var side := Vector3(-along.z, 0, along.x)
	var yaw := atan2(along.x, along.z)
	for off in lanes:
		# each lane is a few overlapping strokes, so the mark isn't a ruler line
		for k in 3:
			var l := d.length() * rng.randf_range(0.55, 0.95)
			var s := rng.randf_range(0.0, d.length() - l)
			var w := rng.randf_range(0.03, 0.06)
			var mid := a + along * (s + l * 0.5) + side * (float(off) + rng.randf_range(-0.015, 0.015))
			Props.box(parent, Vector3(w, 0.003, l), Vector3(mid.x, y + 0.003 + k * 0.0005, mid.z), pale(), Vector3(0, yaw + rng.randf_range(-0.02, 0.02), 0))


## A spill of grit on the floor at `at` (y = floor), spread `r`.
static func crumbs(parent: Node3D, at: Vector3, r: float, n := 9, m: Material = null, seed_ := 2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var mm: Material = m if m != null else crumb()
	for i in n:
		var p := at + Vector3(rng.randf_range(-r, r), 0, rng.randf_range(-r, r) * 0.6)
		var s := rng.randf_range(0.02, 0.05)
		Props.box(parent, Vector3(s, s * 0.6, s * rng.randf_range(0.7, 1.3)), p + Vector3(0, s * 0.3, 0), mm, Vector3(0, rng.randf() * TAU, 0))


## White splashes on a floor (or beam top) around `at`.
static func splats(parent: Node3D, at: Vector3, r: float, n := 7, seed_ := 3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	for i in n:
		var p := at + Vector3(rng.randf_range(-r, r), 0.002, rng.randf_range(-r, r))
		var s := rng.randf_range(0.07, 0.16)
		Props.box(parent, Vector3(s, 0.003, s * rng.randf_range(0.6, 1.4)), p, white(), Vector3(0, rng.randf() * TAU, 0))


## A spider of cracks in a pane: lines out from `at` across a plane whose
## normal is `n` (world), `r` long. Lives just in front of the glass.
static func glass_cracks(parent: Node3D, at: Vector3, n: Vector3, r: float, legs := 7, seed_ := 4) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = at
	root.look_at(at + n, Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT)
	for k in legs:
		var ang := TAU * k / legs + rng.randf_range(-0.3, 0.3)
		var pos := Vector2.ZERO
		var len := r * rng.randf_range(0.5, 1.0)
		var segs := 3
		for s in segs:
			var l := len / segs
			var a2 := ang + rng.randf_range(-0.35, 0.35)
			var dir := Vector2(cos(a2), sin(a2))
			var c := pos + dir * l * 0.5
			Props.box(root, Vector3(l, 0.006, 0.002), Vector3(c.x, c.y, 0), crack(), Vector3(0, 0, a2))
			pos += dir * l
	# a ring or two joining the legs, as cracked glass does
	for ring: float in [r * 0.3, r * 0.6]:
		for k in legs:
			if rng.randf() < 0.5:
				continue
			var a1 := TAU * (k + 0.5) / legs
			var c: Vector2 = Vector2(cos(a1), sin(a1)) * ring
			Props.box(root, Vector3(ring * TAU / legs * 0.9, 0.005, 0.002), Vector3(c.x, c.y, 0), crack(), Vector3(0, 0, a1 + PI * 0.5))
	return root
