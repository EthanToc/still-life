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
	var things := _furniture(root)
	return {
		"things": things,
		"usables": _usables(root),
		"hides": _hides(root),
		"spots": _spots(),
		"stations": _stations(root),
		"rooms": _rooms(root),
		"nav": _nav(),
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


## Returns the real props you can change: dust sheets to pull off, laundry
## to pick up.
static func _furniture(root: Node3D) -> Dictionary:
	var things := {}
	# living room
	_place(root, "sofa", -4.5, -7.45)
	_place(root, "coffee_table", -4.5, -6.1)
	things["sheet_living"] = _place(root, "armchair", -7.3, -5.2, Vector3(1, 0, 0))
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
	things["laundry_bedroom"] = _place(root, "laundry", 4.6, -4.9, Vector3(1, 0, 0))
	things["sheet_bedroom"] = _place(root, "armchair", 7.2, 1.2, Vector3(-1, 0, -1))
	_wardrobe(root)
	# bathroom
	Props.solid(root, Vector3(0.8, 0.6, 1.9), Vector3(7.5, 0.3, 5.0), Props.mat("white"))
	Props.box(root, Vector3(0.6, 0.02, 1.7), Vector3(7.5, 0.61, 5.0), Props.mat("black"))
	_place(root, "toilet", 4.2, 7.6, Vector3(0, 0, -1))
	things["laundry_bath"] = _place(root, "laundry", 3.4, 3.0, Vector3(0, 0, 1))
	_place(root, "sink", 2.3, 7.65, Vector3(0, 0, -1))
	return things


## A tall wardrobe against the bedroom's west wall, with a slatted door you
## can see out through when you hide inside.
static func _wardrobe(root: Node3D) -> void:
	var w := Node3D.new()
	w.position = Vector3(1.45, 0, -6.3)
	root.add_child(w)
	var m := Props.mat("wood_dark")
	Props.box(w, Vector3(0.04, 2.1, 1.2), Vector3(-0.33, 1.05, 0), m)       # back
	Props.box(w, Vector3(0.7, 2.1, 0.04), Vector3(0, 1.05, -0.6), m)        # sides
	Props.box(w, Vector3(0.7, 2.1, 0.04), Vector3(0, 1.05, 0.6), m)
	Props.box(w, Vector3(0.7, 0.06, 1.2), Vector3(0, 2.08, 0), m)          # top
	Props.box(w, Vector3(0.7, 0.06, 1.2), Vector3(0, 0.03, 0), m)
	var slat := Props.mat("wood")
	var y := 0.1
	while y < 2.0:
		Props.box(w, Vector3(0.02, 0.045, 1.16), Vector3(0.33, y, 0), slat)
		y += 0.15
	Props.collider(w, Vector3(0.7, 2.1, 1.2), Vector3(0, 1.05, 0))


## Things you can switch on to make a noise somewhere else.
static func _usables(root: Node3D) -> Array:
	# a radio on the coffee table, a kettle on the kitchen counter, a wind-up
	# alarm clock on the bedroom dresser
	Props.box(root, Vector3(0.3, 0.16, 0.14), Vector3(-4.2, 0.53, -6.1), Props.mat("wood"))
	Props.box(root, Vector3(0.12, 0.1, 0.01), Vector3(-4.25, 0.54, -6.03), Props.mat("fabric_red"))
	Props.cyl(root, 0.09, 0.11, 0.18, Vector3(-7.6, 1.03, 2.2), Props.mat("metal"), 10)
	Props.cyl(root, 0.06, 0.06, 0.04, Vector3(7.6, 1.06, -2.3), Props.mat("brass"), 10).rotation.z = PI / 2
	return [
		{"id": "radio", "kind": "lure", "pos": Vector3(-4.2, 0.55, -6.1), "prompt": "[E] turn the radio on"},
		{"id": "kettle", "kind": "lure", "pos": Vector3(-7.6, 1.05, 2.2), "prompt": "[E] put the kettle on"},
		{"id": "alarm", "kind": "lure", "pos": Vector3(7.6, 1.06, -2.3), "prompt": "[E] set the alarm clock off"},
		{"id": "phone", "kind": "lure", "pos": Vector3(-0.7, 0.9, 0.8), "prompt": "[E] leave the phone off the hook"},
		{"id": "sheet_living", "kind": "sheet", "pos": Vector3(-7.3, 0.6, -5.2), "room": "living", "prompt": "[E] pull the dust sheet off"},
		{"id": "sheet_bedroom", "kind": "sheet", "pos": Vector3(7.2, 0.6, 1.2), "room": "bedroom", "prompt": "[E] pull the dust sheet off"},
		{"id": "laundry_bath", "kind": "laundry", "pos": Vector3(3.4, 0.3, 3.0), "room": "bath", "prompt": "[E] pick up the laundry"},
		{"id": "laundry_bedroom", "kind": "laundry", "pos": Vector3(4.6, 0.3, -4.9), "room": "bedroom", "prompt": "[E] pick up the laundry"},
	]


## Places you can hide while it hunts. `eye` and `yaw` are where you look
## out from; `check` is where it stands to look in.
static func _hides(root: Node3D) -> Array:
	return [
		{"id": "wardrobe", "room": "bedroom", "enter": Vector3(2.15, 0, -6.3), "eye": Vector3(1.42, 1.5, -6.3),
			"yaw": -PI / 2, "check": Vector3(2.2, 0, -6.3), "prompt": "[E] hide in the wardrobe", "look": "slats",
			# where it runs a hand over it when it searches (outward normal)
			"feel": Vector3(1.82, 1.3, -6.3), "feel_n": Vector3(1, 0, 0)},
		{"id": "bed", "room": "bedroom", "enter": Vector3(6.6, 0, -5.3), "eye": Vector3(6.6, 0.15, -6.0),
			"yaw": PI, "check": Vector3(6.6, 0, -5.4), "prompt": "[E] crawl under the bed", "look": "bed",
			"feel": Vector3(6.55, 0.6, -5.82), "feel_n": Vector3(0, 0, 1)},
	]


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
		[2.4, -7.5, ["lamp", "coat_rack", "plant"], 2.0, -2.0],
		[3.6, -7.5, ["plant", "laundry"], 2.0, -3.0],
		[7.4, -4.2, ["armchair", "laundry", "lamp"], 1.5, -3.0],
		[4.5, 1.4, ["plant", "lamp", "coat_rack", "laundry"], 4.0, -4.0],
		[1.6, 1.4, ["coat_rack", "lamp", "plant"], 5.0, -3.0],
		# bathroom
		[1.6, 2.6, ["laundry", "plant", "coat_rack"], 5.0, 5.0],
		[5.6, 2.6, ["laundry", "plant", "lamp"], 1.5, 5.0],
		[7.4, 7.5, ["plant", "laundry"], 1.5, 5.0],
		[6.0, 7.6, ["laundry", "lamp"], 2.0, 4.0],
		# not disguises: just hiding, in its own skin, where you didn't look.
		# Just inside a doorway, in the corner you only see once you turn.
		[-1.45, -5.25, ["hide_corner"], -5.0, -5.25],
		[-1.45, 5.2, ["hide_corner"], -5.0, 5.2],
		# flat to the wall beside the bedroom and bathroom doors, a hand
		# round the frame
		[1.45, -2.05, ["hide_door"], 5.0, -2.05],
		[1.45, 5.95, ["hide_door"], 5.0, 5.95],
		# under the bed, fingers out the end
		[6.6, -6.85, ["hide_under"], 6.6, -3.0],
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


# Rooms: footprint, ceiling light, wall switch just inside the door.
static func _rooms(root: Node3D) -> Array:
	var rooms := [
		{"id": "living", "rect": Rect2(-8, -8, 7, 8), "light": Vector3(-4.5, 2.4, -4), "switch": Vector3(-1.1, 1.2, -3.0)},
		{"id": "kitchen", "rect": Rect2(-8, 0, 7, 8), "light": Vector3(-4.5, 2.4, 4), "switch": Vector3(-1.1, 1.2, 2.9)},
		{"id": "hall", "rect": Rect2(-1, -8, 2, 16), "light": Vector3(0, 2.4, -1.5), "switch": Vector3(0.9, 1.2, 6.6)},
		{"id": "bedroom", "rect": Rect2(1, -8, 7, 10), "light": Vector3(4.5, 2.4, -3), "switch": Vector3(1.1, 1.2, -1.9)},
		{"id": "bath", "rect": Rect2(1, 2, 7, 6), "light": Vector3(4.5, 2.4, 5), "switch": Vector3(1.1, 1.2, 3.9)},
	]
	for r in rooms:
		# a plain shade on the ceiling and a switch plate on the wall
		Props.cyl(root, 0.12, 0.2, 0.12, r.light + Vector3(0, 0.1, 0), Props.mat("shade"), 10)
		var sw: Vector3 = r.switch
		var face := Vector3(0.07, 0.11, 0.02)
		if absf(sw.x) > 0.95 and absf(sw.x) < 1.2:
			face = Vector3(0.02, 0.11, 0.07)
		Props.box(root, face, sw, Props.mat("white"))
	return rooms


# Waypoints the creature crawls along when it has somewhere to be.
# Each room is open enough to cross in a straight line; doors link rooms.
static func _nav() -> Dictionary:
	var pts := {
		"living": Vector3(-4.5, 0, -3.0), "living_door": Vector3(-1.7, 0, -4.0),
		"kitchen": Vector3(-4.5, 0, 2.0), "kitchen_door": Vector3(-1.7, 0, 4.0),
		"pass_l": Vector3(-6.5, 0, -0.8), "pass_k": Vector3(-6.5, 0, 0.8),
		"hall_n": Vector3(0, 0, -6.0), "hall_ld": Vector3(0, 0, -4.0), "hall_bd": Vector3(0, 0, -3.0),
		"hall_c": Vector3(0, 0, 0.5), "hall_kd": Vector3(0, 0, 4.0), "hall_bad": Vector3(0, 0, 5.0), "hall_s": Vector3(0, 0, 6.5),
		"bed_door": Vector3(1.7, 0, -3.0), "bedroom": Vector3(4.0, 0, -3.5), "bed_s": Vector3(3.5, 0, 1.0),
		"bath_door": Vector3(1.7, 0, 5.0), "bath": Vector3(4.5, 0, 5.0),
	}
	var links := [
		["living", "living_door"], ["living_door", "hall_ld"], ["living", "pass_l"], ["pass_l", "pass_k"],
		["pass_k", "kitchen"], ["kitchen", "kitchen_door"], ["kitchen_door", "hall_kd"],
		["hall_n", "hall_ld"], ["hall_ld", "hall_bd"], ["hall_bd", "hall_c"], ["hall_c", "hall_kd"],
		["hall_kd", "hall_bad"], ["hall_bad", "hall_s"], ["hall_bd", "bed_door"], ["bed_door", "bedroom"],
		["bedroom", "bed_s"], ["hall_bad", "bath_door"], ["bath_door", "bath"],
	]
	return {"points": pts, "links": links}
