class_name House
extends RefCounted
## Builds the house: hallway down the middle, living room + kitchen west,
## bedroom + bathroom east. Returns hide spots, task fixtures and the start.
##
##   z=-8 +----------+---+----------+
##        | living   | h | bedroom  |
##        |        door a        door
##        |          | l |          |
##   z=0  +--pass----+ l |          |
##        | kitchen  | w +----------+ z=2
##        |        door a        door  bath
##   z=8  +----------+---+----------+
##       x=-8      -1   1          8

const H := 2.6   # ceiling height
const T := 0.16  # wall thickness
const GAP := 1.2 # doorway width


static func build(root: Node3D) -> Dictionary:
	_floors(root)
	_walls(root)
	_furniture(root)
	return {
		"spots": _spots(),
		"stations": _stations(root),
		"start_pos": Vector3(0, 0.05, 5.4),
		"start_yaw": 0.0,
	}


static func _floors(root: Node3D) -> void:
	var rooms := [
		[Rect2(-8, -8, 7, 8), "floor_wood"],   # living
		[Rect2(-8, 0, 7, 8), "floor_tile"],    # kitchen
		[Rect2(-1, -8, 2, 16), "floor_wood"],  # hall
		[Rect2(1, -8, 7, 10), "floor_wood"],   # bedroom
		[Rect2(1, 2, 7, 6), "floor_tile"],     # bath
	]
	for r in rooms:
		var rect: Rect2 = r[0]
		var c := rect.get_center()
		Props.box(root, Vector3(rect.size.x, 0.1, rect.size.y), Vector3(c.x, -0.05, c.y), Props.mat(r[1]))
	Props.collider(root, Vector3(16, 0.2, 16), Vector3(0, -0.1, 0))
	Props.box(root, Vector3(16, 0.1, 16), Vector3(0, H + 0.05, 0), Props.mat("ceiling"))


# Wall running along Z at fixed x. Two half-thickness skins so each room gets
# its own wallpaper: neg = the room on the -x side, pos = the +x side.
static func _wall_z(root: Node3D, x: float, z0: float, z1: float, gaps: Array, neg, pos) -> void:
	var cuts := [z0]
	for g in gaps:
		cuts.append(g - GAP * 0.5)
		cuts.append(g + GAP * 0.5)
	cuts.append(z1)
	for i in range(0, cuts.size(), 2):
		var a: float = cuts[i]
		var b: float = cuts[i + 1]
		var mid := (a + b) * 0.5
		var length := b - a
		if neg != null:
			Props.box(root, Vector3(T * 0.5, H, length), Vector3(x - T * 0.25, H * 0.5, mid), Props.mat(neg))
		if pos != null:
			Props.box(root, Vector3(T * 0.5, H, length), Vector3(x + T * 0.25, H * 0.5, mid), Props.mat(pos))
		Props.collider(root, Vector3(T, H, length), Vector3(x, H * 0.5, mid))
	for g in gaps:
		var lh := H - 2.1
		Props.box(root, Vector3(T, lh, GAP), Vector3(x, 2.1 + lh * 0.5, g), Props.mat("wood_dark"))


# Wall running along X at fixed z. neg = room on the -z side, pos = +z side.
static func _wall_x(root: Node3D, z: float, x0: float, x1: float, gaps: Array, neg, pos) -> void:
	var cuts := [x0]
	for g in gaps:
		cuts.append(g - GAP * 0.5)
		cuts.append(g + GAP * 0.5)
	cuts.append(x1)
	for i in range(0, cuts.size(), 2):
		var a: float = cuts[i]
		var b: float = cuts[i + 1]
		var mid := (a + b) * 0.5
		var length := b - a
		if neg != null:
			Props.box(root, Vector3(length, H, T * 0.5), Vector3(mid, H * 0.5, z - T * 0.25), Props.mat(neg))
		if pos != null:
			Props.box(root, Vector3(length, H, T * 0.5), Vector3(mid, H * 0.5, z + T * 0.25), Props.mat(pos))
		Props.collider(root, Vector3(length, H, T), Vector3(mid, H * 0.5, z))
	for g in gaps:
		var lh := H - 2.1
		Props.box(root, Vector3(GAP, lh, T), Vector3(g, 2.1 + lh * 0.5, z), Props.mat("wood_dark"))


static func _walls(root: Node3D) -> void:
	# outer walls
	_wall_z(root, -8, -8, 0, [], null, "wall_living")
	_wall_z(root, -8, 0, 8, [], null, "wall_kitchen")
	_wall_z(root, 8, -8, 2, [], "wall_bed", null)
	_wall_z(root, 8, 2, 8, [], "wall_bath", null)
	_wall_x(root, -8, -8, -1, [], null, "wall_living")
	_wall_x(root, -8, -1, 1, [], null, "wall_hall")
	_wall_x(root, -8, 1, 8, [], null, "wall_bed")
	_wall_x(root, 8, -8, -1, [], "wall_kitchen", null)
	_wall_x(root, 8, -1, 1, [], "wall_hall", null)
	_wall_x(root, 8, 1, 8, [], "wall_bath", null)
	# interior
	_wall_z(root, -1, -8, 0, [-4.0], "wall_living", "wall_hall")
	_wall_z(root, -1, 0, 8, [4.0], "wall_kitchen", "wall_hall")
	_wall_z(root, 1, -8, 2, [-3.0], "wall_hall", "wall_bed")
	_wall_z(root, 1, 2, 8, [5.0], "wall_hall", "wall_bath")
	_wall_x(root, 0, -8, -1, [-6.5], "wall_living", "wall_kitchen")
	_wall_x(root, 2, 1, 8, [], "wall_bed", "wall_bath")
	# front door at the south end of the hall
	Props.box(root, Vector3(1.0, 2.1, 0.06), Vector3(0, 1.05, 7.88), Props.mat("wood_dark"))
	Props.box(root, Vector3(0.06, 0.06, 0.08), Vector3(0.36, 1.0, 7.82), Props.mat("brass"))


static func _place(root: Node3D, type: String, x: float, z: float, face := Vector3(0, 0, 1)) -> Node3D:
	var p := Props.build(type)
	p.position = Vector3(x, 0, z)
	p.rotation.y = atan2(face.x, face.z)
	root.add_child(p)
	return p


static func _furniture(root: Node3D) -> void:
	# living room
	_place(root, "sofa", -4.5, -7.45)
	_place(root, "coffee_table", -4.5, -6.1)
	_place(root, "armchair", -7.3, -5.2, Vector3(1, 0, 0))
	_place(root, "lamp", -7.4, -7.4)
	_place(root, "tv", -3.6, -0.45, Vector3(0, 0, -1))
	_place(root, "plant", -1.6, -7.4)
	# kitchen
	Props.solid(root, Vector3(0.7, 0.9, 4.5), Vector3(-7.6, 0.45, 3.75), Props.mat("counter"))
	Props.box(root, Vector3(0.72, 0.04, 4.52), Vector3(-7.6, 0.92, 3.75), Props.mat("wood"))
	_place(root, "fridge", -7.5, 7.1, Vector3(1, 0, 0))
	_place(root, "table", -4.2, 4.6, Vector3(1, 0, 0))
	_place(root, "plant", -1.6, 7.4)
	# hall
	_place(root, "coat_rack", 0.6, 7.4)
	_place(root, "phone_table", -0.7, 0.8, Vector3(1, 0, 0))
	# bedroom
	_place(root, "bed", 6.6, -6.85)
	_place(root, "dresser", 7.65, -2.5, Vector3(-1, 0, 0))
	_place(root, "lamp", 4.9, -7.5)
	_place(root, "laundry", 4.6, -4.9, Vector3(1, 0, 0))
	_place(root, "armchair", 7.2, 1.2, Vector3(-1, 0, -1))
	# bathroom
	Props.solid(root, Vector3(0.8, 0.6, 1.9), Vector3(7.5, 0.3, 5.0), Props.mat("white"))
	Props.box(root, Vector3(0.6, 0.02, 1.7), Vector3(7.5, 0.61, 5.0), Props.mat("black"))
	_place(root, "toilet", 4.2, 7.6, Vector3(0, 0, -1))
	_place(root, "laundry", 3.4, 3.0, Vector3(0, 0, 1))
	_place(root, "sink", 2.3, 7.65, Vector3(0, 0, -1))


# Empty places a mimic can sit. `view` is where a player usually looks from:
# the disguise faces that way and only holds up from roughly there.
static func _spots() -> Array:
	var raw := [
		# living
		[-7.4, -2.8, ["lamp", "plant", "armchair", "laundry"], -1.5, -4.0],
		[-1.6, -1.0, ["plant", "lamp", "coat_rack", "laundry"], -5.0, -4.0],
		[-2.7, -7.5, ["lamp", "plant", "laundry"], -1.5, -4.0],
		[-7.4, -1.0, ["lamp", "coat_rack", "plant"], -1.5, -4.0],
		[-6.0, -7.5, ["lamp", "plant"], -2.0, -4.0],
		# kitchen
		[-5.2, 7.5, ["laundry", "plant", "lamp", "coat_rack"], -1.5, 4.0],
		[-1.6, 0.6, ["plant", "laundry", "lamp"], -5.0, 4.0],
		[-6.7, 5.4, ["laundry"], -1.5, 4.0],
		[-3.2, 7.5, ["lamp", "armchair", "plant"], -1.5, 4.0],
		[-4.5, 0.6, ["armchair", "laundry", "plant"], -4.0, 5.0],
		# hall
		[0.6, -7.4, ["coat_rack", "lamp", "plant"], 0.0, 4.0],
		[-0.6, -7.4, ["plant", "laundry"], 0.0, 4.0],
		[0.65, 0.5, ["coat_rack", "lamp", "plant"], 0.0, 6.0],
		[-0.65, -1.6, ["lamp", "coat_rack", "laundry"], 0.0, 5.0],
		[-0.65, 6.2, ["laundry", "plant"], 0.0, -4.0],
		# bedroom
		[1.6, -7.4, ["lamp", "coat_rack", "plant"], 2.0, -2.0],
		[3.6, -7.5, ["plant", "laundry"], 2.0, -3.0],
		[7.4, -4.2, ["armchair", "laundry", "lamp"], 1.5, -3.0],
		[4.5, 1.4, ["plant", "lamp", "coat_rack", "laundry"], 4.0, -4.0],
		[1.6, 1.4, ["coat_rack", "lamp", "plant"], 5.0, -3.0],
		# bathroom
		[1.6, 2.6, ["laundry", "plant", "coat_rack"], 5.0, 5.0],
		[5.6, 2.6, ["laundry", "plant", "lamp"], 1.5, 5.0],
		[7.4, 7.5, ["plant", "laundry"], 1.5, 5.0],
		[6.0, 7.6, ["laundry", "lamp"], 2.0, 4.0],
	]
	var out := []
	for r in raw:
		out.append({
			"pos": Vector3(r[0], 0, r[1]),
			"kinds": r[2],
			"view": Vector3(r[3], 0, r[4]),
		})
	return out


static func _stations(root: Node3D) -> Dictionary:
	# grandfather clock at the north end of the hall
	var clock := Node3D.new()
	clock.position = Vector3(0, 0, -7.7)
	root.add_child(clock)
	Props.box(clock, Vector3(0.5, 1.95, 0.3), Vector3(0, 0.975, 0), Props.mat("wood_dark"))
	Props.cyl(clock, 0.17, 0.17, 0.02, Vector3(0, 1.62, 0.16), Props.mat("white"), 12).rotation.x = PI / 2
	Props.box(clock, Vector3(0.03, 0.12, 0.01), Vector3(0, 1.66, 0.175), Props.mat("black"))
	Props.box(clock, Vector3(0.28, 0.8, 0.02), Vector3(0, 0.85, 0.16), Props.mat("brass"))
	Props.collider(clock, Vector3(0.5, 1.95, 0.3), Vector3(0, 0.975, 0))
	# breaker box on the bedroom's south wall
	Props.box(root, Vector3(0.4, 0.55, 0.1), Vector3(3.0, 1.4, 1.87), Props.mat("metal"))
	Props.box(root, Vector3(0.04, 0.12, 0.04), Vector3(3.1, 1.4, 1.8), Props.mat("black"))
	# porch light fixture over the front door (shines into the hall)
	Props.box(root, Vector3(0.22, 0.12, 0.12), Vector3(0, 2.3, 7.85), Props.mat("brass"))
	return {
		"phone": Vector3(-0.7, 0.9, 0.8),
		"clock": Vector3(0, 1.4, -7.45),
		"breaker": Vector3(3.0, 1.4, 1.8),
		"porch": Vector3(0, 2.2, 7.6),
		"door": Vector3(0, 1.1, 7.8),
		# the four chairs Mrs Penner owns
		"chairs": [Vector3(-7.3, 0.6, -5.2), Vector3(7.2, 0.6, 1.2),
			Vector3(-3.48, 0.6, 4.6), Vector3(-4.92, 0.6, 4.6)],
	}
