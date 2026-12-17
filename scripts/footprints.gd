class_name Footprints
extends Node3D
## Prints on the floor (scripts/world_tells.gd decides when to leave one).
## Yours: mud tracked in from outside, a little less with every step until
## your boots are clean. Its: long splayed feet, wet and dark and glossy in
## the torch while they're fresh, drying to nothing over about a minute, so
## a trail tells you it has just been through and which way it went.
## Procedural stamps, no art assets; lit, so only the torch shows them.

const POOL := 90
const WET_FOR := 22.0        # its prints stay wet and dark this long (s)
const GONE_BY := 80.0        # ...and are gone by this age (s)

var _items: Array = []       # ring of {node, mat, age, base, kind}
var _next := 0
var _boot: ImageTexture
var _foot: ImageTexture
var _space: PhysicsDirectSpaceState3D


func _ready() -> void:
	_boot = _stamp_boot()
	_foot = _stamp_foot()
	for i in POOL:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.orientation = PlaneMesh.FACE_Y
		mi.mesh = q
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_items.append({"node": mi, "mat": mat, "age": 0.0, "base": 0.0, "kind": ""})


## Leave a print at `pos` (floor level, any height: found by ray), toes
## pointing along `fwd` (flat), `side` -1/+1 the left or right foot.
## kind "boot" (you, mud) or "foot" (it, wet). strength 0..1.
func stamp(pos: Vector3, fwd: Vector3, side: float, kind: String, strength: float) -> void:
	if strength < 0.05:
		return
	if _space == null:
		_space = get_world_3d().direct_space_state
	var flat := Vector3(fwd.x, 0.0, fwd.z)
	if flat.length() < 0.01:
		return
	flat = flat.normalized()
	var across := Vector3(-flat.z, 0.0, flat.x)
	var at := pos + across * side * (0.1 if kind == "boot" else 0.16)
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.5, 0), at + Vector3(0, -0.9, 0))
	var hit := _space.intersect_ray(q)
	if hit.is_empty() or (hit.normal as Vector3).y < 0.9 or not (hit.collider is StaticBody3D):
		return    # stairs, edges, nothing underfoot, or a body in the way
	var it: Dictionary = _items[_next]
	_next = (_next + 1) % POOL
	var node: MeshInstance3D = it.node
	var mat: StandardMaterial3D = it.mat
	var boot := kind == "boot"
	(node.mesh as QuadMesh).size = Vector2(0.13, 0.3) if boot else Vector2(0.17, 0.42)
	mat.albedo_texture = _boot if boot else _foot
	mat.roughness = 0.9 if boot else 0.18
	mat.metallic_specular = 0.2 if boot else 0.9
	mat.albedo_color = Color(0.2, 0.13, 0.07, 1.0) if boot else Color(0.07, 0.06, 0.06, 1.0)
	node.visible = true
	node.global_position = hit.position + Vector3(0, 0.03, 0)
	node.rotation = Vector3(0, atan2(-flat.x, -flat.z), 0)
	it.age = 0.0
	it.base = clampf(strength, 0.0, 1.0) * (0.85 if boot else 0.95)
	it.kind = kind
	mat.albedo_color.a = it.base


func _process(delta: float) -> void:
	for it in _items:
		var node: MeshInstance3D = it.node
		if not node.visible:
			continue
		it.age += delta
		if it.kind == "foot":
			var dry := smoothstep(WET_FOR, GONE_BY, it.age)
			var mat: StandardMaterial3D = it.mat
			mat.albedo_color.a = it.base * (1.0 - dry)
			mat.roughness = lerpf(0.18, 0.95, smoothstep(WET_FOR * 0.4, WET_FOR * 1.4, it.age))
			if dry >= 1.0:
				node.visible = false


## 16 x 32 sole: heel, arch gap, ball and a bar for the front, with a notch.
func _stamp_boot() -> ImageTexture:
	var img := Image.create(16, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for y in 32:
		for x in 16:
			var u := (x - 7.5) / 7.5
			var v := (y - 15.5) / 15.5
			var on := false
			if y >= 21:                     # heel (bottom of the image)
				on = (u * u) / 0.5 + pow((v - 0.72) / 0.25, 2.0) < 1.0
			elif y <= 17:                   # ball and toes
				on = (u * u) / 0.95 + pow((v + 0.32) / 0.62, 2.0) < 1.0
			if on and rng.randf() < 0.9 and not ((y == 6 or y == 12) and x > 3 and x < 12 and rng.randf() < 0.6):
				img.set_pixel(x, y, Color(1, 1, 1, 0.95))
	return ImageTexture.create_from_image(img)


## 16 x 40 long foot: a narrow heel and sole, then four long toes spread out.
func _stamp_foot() -> ImageTexture:
	var img := Image.create(16, 40, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	for y in 40:
		for x in 16:
			var u := (x - 7.5) / 7.5
			var on := false
			if y >= 26:                     # heel and sole
				var v := (y - 33.0) / 7.0
				on = (u * u) / 0.22 + v * v < 1.0
			elif y >= 12:                   # the ball widening into the toes' roots
				var w := lerpf(0.55, 0.85, (26.0 - y) / 14.0)
				on = absf(u) < w * 0.9 and y >= 14
			# four long toes, splayed
			for tx in [2, 6, 9, 13]:
				var lean: float = (tx - 7.5) * 0.5
				var x0: float = tx + lean * (14.0 - y) / 14.0
				if y < 15 and y > 1 and absf(x - x0) < 1.0 and y > 3 + absf(tx - 7.5) * 0.4:
					on = true
			if on:
				img.set_pixel(x, y, Color(1, 1, 1, 0.95))
	return ImageTexture.create_from_image(img)
