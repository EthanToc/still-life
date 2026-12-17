class_name WorldTells
extends Node
## The world gives the creature away (Ethan, 2026-12-16: "yes to all"): small
## reactions that are true. They only ever show what really happened, and
## only when it really did: nothing here is a random scare.
##
## - Corn and tall grass shake and part where the creature moves through them
##   (the grass shader's creature slot, plus a wider shiver you can see from
##   a distance).
## - Dust sifts out of the ceiling under its feet when it walks heavily on the
##   floor above you (careful soft steps shed none).
## - Curtains and cobwebs (Farm info.sway, built by FarmDress) sway when a door
##   swings or something moves close by: you, or it.
## - Footprints (scripts/footprints.gd): mud you track in until your boots are
##   clean, and its wet feet, dark and glossy, drying over a minute.
## - Floor dust puffs up when you crouch and when something heavy lands.
##
## Chapter adds one; `setup(chapter)` is called straight after.

const DUST_RANGE := 14.0     # nothing is spawned further than this from you

var c: Node3D
var player: Player
var _dust_mat: StandardMaterial3D
var _quad: QuadMesh
var _steps := {}             # Mimic -> footfalls last seen
var _prev := {}              # Mimic -> last position
var _speed := {}             # Mimic -> smoothed ground speed
var _was_crouched := false
var prints: Footprints
var _mud := 0.0              # how muddy your boots are, 0..1
var _seen_step := 0
var _wet := {}               # Mimic -> how wet its feet are, 0..1
var _foot_n := {}            # Mimic -> footfalls stamped (left, right)
var _movers: Array = []      # [position, ground speed] of everything stirring the air this frame
var _swish_t := 0.0
var _hedge_t := {}
var _dbg := OS.get_environment("WT_DEBUG") != ""
var _dbg_n := 0


func setup(chapter: Node3D) -> void:
	c = chapter
	player = chapter.player
	name = "WorldTells"
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.albedo_color = Color(0.8, 0.75, 0.64, 0.9)
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	_dust_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_dust_mat.roughness = 1.0
	_dust_mat.vertex_color_use_as_albedo = true
	if OS.get_environment("WT_DEBUG") != "":
		_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_dust_mat.albedo_color = Color(1, 0, 0, 1)
	_dust_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_quad = QuadMesh.new()
	_quad.size = Vector2(0.06, 0.06)
	_quad.material = _dust_mat
	player.made_sound.connect(_on_sound)
	prints = Footprints.new()
	c.add_child(prints)


func _process(delta: float) -> void:
	if c == null or player == null:
		return
	_movers.clear()
	_tick_creature(delta)
	_tick_player()
	_tick_sway(delta)


# ------------------------------------------------------------ the creature

func _tick_creature(delta: float) -> void:
	if c.hunt == null:
		Grass.push(1, Vector3(0, -100, 0), 0.0)
		return
	var best_push := 0.0
	var best_pos := Vector3(0, -100, 0)
	for m in c.hunt.mimics:
		var mim: Mimic = m
		if is_instance_valid(mim) and mim.in_run and String(mim._run.get("snd", "")) == "brush":
			_hedge_rustle(mim, delta)
		if not is_instance_valid(mim) or not mim.visible:
			continue
		var p := mim.global_position
		var v := 0.0
		var heading := Vector3.ZERO
		if _prev.has(mim):
			heading = p - (_prev[mim] as Vector3)
			v = heading.length() / maxf(delta, 0.001)
		_prev[mim] = p
		var s: float = lerpf(_speed.get(mim, 0.0), minf(v, 6.0), clampf(delta * 6.0, 0.0, 1.0))
		_speed[mim] = s
		_movers.append([p, s, 1.2])
		# grass and corn: bends where it goes, strength with how fast it goes.
		# Even crouched and still it presses the blades a little.
		var strength := clampf(s / 2.0, 0.0, 1.0)
		if strength < 0.12 and mim.global_position.y < 0.6 and c.hunt.in_grass(p):
			strength = 0.12
		if strength > best_push and c.hunt.in_grass(p):
			best_push = strength
			best_pos = p
		# and a soft swish of stalks from where it is, not constant
		if strength > 0.5 and c.hunt.in_grass(p):
			_swish_t -= delta
			if _swish_t <= 0.0:
				_swish_t = randf_range(0.7, 1.3)
				c.hunt.play_at(c.hunt.snd["brush"], p + Vector3(0, 0.8, 0), -17.0)
		# footfalls overhead
		var landed: int = mim.motion.landed if mim.motion != null else 0
		var last: int = _steps.get(mim, landed)
		_steps[mim] = landed
		if landed != last and s > 0.3:
			_creature_print(mim, p, heading, landed)
			if not mim.quiet and s > 0.9:
				var heavy := s > 2.6
				ceiling_dust(p, 1.0 if heavy else 0.4)
	Grass.push(1, best_pos, best_push)
	if _dbg and best_push > 0.0:
		_dbg_n += 1
		if _dbg_n % 60 == 1:
			print("WT grass push ", best_pos, " strength ", snappedf(best_push, 0.01))


## It is out on the far side of the hedgerow, squeezing along the foot of it
## (a hidden route, Farm._creature_ways): the top of the hedge sheds leaves
## over the yard side wherever it is, every little while. Out of sight, but
## you can see the hedge give it away.
func _hedge_rustle(mim: Mimic, delta: float) -> void:
	var t: float = _hedge_t.get(mim, 0.0) - delta
	if t > 0.0:
		_hedge_t[mim] = t
		return
	_hedge_t[mim] = randf_range(0.3, 0.55)
	var p := mim.global_position
	if p.distance_to(player.global_position) > 22.0:
		return
	# the hedge's inner face: a metre or two towards the middle of the farm
	var inward := Vector3(-p.x, 0.0, -20.0 - p.z).normalized()
	var at := Vector3(p.x, 3.3, p.z) + inward * 1.4
	_leaves(at)


func _leaves(at: Vector3) -> void:
	var pt := CPUParticles3D.new()
	pt.mesh = _leaf_quad()
	pt.amount = 16
	pt.lifetime = 2.4
	pt.one_shot = true
	pt.explosiveness = 0.6
	pt.local_coords = false
	pt.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	pt.emission_box_extents = Vector3(0.9, 0.3, 0.9)
	pt.direction = Vector3.DOWN
	pt.spread = 50.0
	pt.initial_velocity_min = 0.1
	pt.initial_velocity_max = 0.6
	pt.gravity = Vector3(0, -1.1, 0)
	pt.damping_min = 0.8
	pt.damping_max = 1.6
	pt.angular_velocity_min = -150.0
	pt.angular_velocity_max = 150.0
	pt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.add_child(pt)
	pt.global_position = at
	pt.emitting = true
	get_tree().create_timer(3.2).timeout.connect(pt.queue_free)


var _leaf: QuadMesh


func _leaf_quad() -> QuadMesh:
	if _leaf == null:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.34, 0.29, 0.14)
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 1.0
		_leaf = QuadMesh.new()
		_leaf.size = Vector2(0.13, 0.09)
		_leaf.material = m
	return _leaf


## A footfall of the creature: outdoors its feet get wet (more in rain);
## on a house floor each step leaves a print and the wet wears off.
func _creature_print(mim: Mimic, p: Vector3, heading: Vector3, landed: int) -> void:
	var r = c.hunt.room_at(p)
	var wet: float = _wet.get(mim, 0.0)
	if r == null or r.has("yard") or r.id in c.DIRT_ROOMS:
		var outside_wet := 1.0 if c.ambience.raining else 0.7
		_wet[mim] = maxf(wet, outside_wet)
		return
	if wet < 0.06:
		return
	var f := heading if heading.length() > 0.001 else Vector3(sin(mim.rotation.y), 0.0, cos(mim.rotation.y))
	prints.stamp(p, f, 1.0 if landed % 2 == 0 else -1.0, "foot", wet)
	_wet[mim] = wet - 0.035


## Dust shaken from the ceiling of the room under `at` (a foot on the floor
## above). Only when you're near enough to see it, and the floor it's on is
## above you, or at least not the one you're on.
func ceiling_dust(at: Vector3, amount: float) -> void:
	var pl := player.global_position
	var dy := at.y - pl.y
	if dy < 1.8 or dy > 3.6:
		return    # not a floor above you
	if Vector2(at.x - pl.x, at.z - pl.z).length() > 7.0:
		return
	# the ceiling of the storey below: just under the floor it stands on
	if _dbg:
		print("WT ceiling dust at ", at, " amount ", amount)
	_burst(Vector3(at.x, at.y - 0.18, at.z), int(10 + 14 * amount), 0.5 + 0.35 * amount, Vector3(0, -0.25, 0), 0.0, 2.8)


# ------------------------------------------------------------ curtains and cobwebs

## Each thing on a spring. Doors that are moving, you running past and the
## creature walking by push the air; the cloth and the strands swing away
## from the push, then settle over a second or two.
func _tick_sway(delta: float) -> void:
	var items: Array = c.info.get("sway", [])
	if items.is_empty():
		return
	var movers := _movers.duplicate()
	for d in PhysDoor.doors:
		if is_instance_valid(d) and absf(d.w) > 0.2:
			movers.append([d.tip(), minf(absf(d.w), 2.5) * 1.6, 2.2])
	var pv := Vector3(player.velocity.x, 0.0, player.velocity.z).length()
	if pv > 2.4:
		movers.append([player.global_position, pv, 0.5])
	for it in items:
		var node: Node3D = it.node
		if not is_instance_valid(node):
			continue
		var p := node.global_position
		var push := 0.0
		for mv in movers:
			var at: Vector3 = mv[0]
			var dy := p.y - at.y
			if dy < -2.8 or dy > 2.8:
				continue
			var off := Vector3(p.x - at.x, 0.0, p.z - at.z)
			var reach: float = 3.0 + float(mv[2])
			var dist := off.length()
			if dist > reach:
				continue
			var s: float = off.normalized().dot(it.n)
			push += s * (1.0 - dist / reach) * float(mv[1]) * float(mv[2])
		var vel: float = it.vel + push * float(it.gain) * delta * 3.0
		var ang: float = it.ang
		if absf(ang) < 0.0004 and absf(vel) < 0.002:
			if ang != 0.0:
				_set_sway(it, 0.0)
				it.ang = 0.0
			it.vel = 0.0
			continue
		vel += (-float(it.k) * ang - float(it.c) * vel) * delta
		ang = clampf(ang + vel * delta, -0.3, 0.3)
		it.vel = vel
		it.ang = ang
		_set_sway(it, ang)


func _set_sway(it: Dictionary, ang: float) -> void:
	var node: Node3D = it.node
	if it.kind == "curtain":
		if it.n.x != 0.0:
			node.rotation.z = ang
		else:
			node.rotation.x = -ang
	else:
		node.basis = Basis(Vector3(it.n).cross(Vector3.UP).normalized(), ang)


# ------------------------------------------------------------ you

func _tick_player() -> void:
	var p := player
	_tick_boots(p)
	var crouching: bool = p.crouched and not p.crawling
	if crouching and not _was_crouched and p.surface in ["wood", "dirt"]:
		# your knees and boots stir the floor
		var f := p.global_position + p.forward() * 0.25
		_burst(f + Vector3(0, 0.03, 0), 16, 0.25, Vector3(0, 0.0, 0), 0.35, 1.3)
	_was_crouched = crouching


## Mud on your boots from the yard or the cellar goes onto the boards as
## prints that thin out step by step.
func _tick_boots(p: Player) -> void:
	if not p.is_on_floor():
		return
	match p.surface:
		"mud":
			_mud = 1.0
		"grass":
			_mud = maxf(_mud, 0.55)
		"dirt":
			_mud = maxf(_mud, 0.65)
	if p._last_step != _seen_step:
		_seen_step = p._last_step
		if p.surface == "wood" and _mud > 0.08 and not p.crawling:
			var f := Vector3(p.velocity.x, 0.0, p.velocity.z)
			if f.length() < 0.1:
				f = p.forward()
			prints.stamp(p.global_position, f, 1.0 if _seen_step % 2 == 0 else -1.0, "boot", _mud)
			_mud = maxf(0.0, _mud - 0.055)


func _on_sound(pos: Vector3, reach: float, kind: String) -> void:
	if kind != "thud" and kind != "bang":
		return
	var pl := player.global_position
	if pos.distance_to(pl) > DUST_RANGE:
		return
	var dy := pos.y - pl.y
	if dy > 1.8 and dy < 3.6:
		ceiling_dust(pos, clampf(reach / 20.0, 0.3, 1.0))    # a bang overhead
	elif absf(dy) < 1.5:
		# a bang or thud on your floor: the boards throw a little up
		var floor_y := pos.y
		var from := Vector3(pos.x, minf(floor_y, player.global_position.y + 0.9), pos.z)
		from.y = _ground(from)
		_burst(from + Vector3(0, 0.03, 0), int(6 + minf(reach, 20.0) * 0.5), 0.25 + minf(reach, 20.0) * 0.012, Vector3.ZERO, 0.4 + minf(reach, 20.0) * 0.02, 1.4)


## y of the floor under `p`, found with a ray, or p.y when it misses.
func _ground(p: Vector3) -> float:
	var space := c.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.6, 0), p + Vector3(0, -1.5, 0))
	var hit := space.intersect_ray(q)
	return hit.position.y if not hit.is_empty() else p.y


# ------------------------------------------------------------ particles

## A one-shot puff of motes. `up` is how hard they're thrown up and out.
func _burst(at: Vector3, count: int, spread: float, gravity: Vector3, up: float, life: float) -> void:
	var pl := player.global_position
	if at.distance_to(pl) > DUST_RANGE:
		return
	var pt := CPUParticles3D.new()
	pt.mesh = _quad
	pt.amount = count
	pt.lifetime = life
	pt.one_shot = true
	pt.explosiveness = 0.15 if up <= 0.0 else 0.85
	pt.local_coords = false
	pt.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	pt.emission_sphere_radius = spread
	pt.direction = Vector3.UP
	pt.spread = 40.0 if up > 0.0 else 8.0
	pt.initial_velocity_min = up * 0.4
	pt.initial_velocity_max = up
	pt.gravity = gravity if up <= 0.0 else Vector3(0, -0.35, 0)
	pt.damping_min = 0.3
	pt.damping_max = 0.8
	pt.scale_amount_min = 0.5
	pt.scale_amount_max = 1.3
	pt.angular_velocity_min = -40.0
	pt.angular_velocity_max = 40.0
	pt.color = Color(1, 1, 1, 1)
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.15, 0.75, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.7), Color(1, 1, 1, 0)])
	pt.color_ramp = fade
	pt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.add_child(pt)
	pt.global_position = at
	pt.emitting = true
	get_tree().create_timer(life + 0.6).timeout.connect(pt.queue_free)
