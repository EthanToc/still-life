class_name Cc0
extends RefCounted
## The CC0 models and textures in art/cc0 (sources: ASSET_SOURCES.md). Models
## are shapes only and wear the game's own materials (docs/art_style.md).

## The game's texel size (pixel_lit's texel_size 0.0625). docs/art_style.md.
const PX_PER_M := 16.0

# material name (Props.MATS): [texture in art/cc0/tex, turned a quarter]
const DETAIL := {
	"wood": ["wood", 0], "wood_dark": ["wood_dark", 1], "floor_wood": ["floor_boards", 0],
	"floor_tile": ["floor_tile", 0], "siding": ["siding", 0], "barn": ["planks", 1],
	"wall_attic": ["planks", 0], "wall_living": ["wallpaper", 0], "wall_bed": ["wallpaper", 0],
	"wall_hall": ["wallpaper", 0], "wall_casey": ["wallpaper", 0], "wall_kitchen": ["plaster", 0],
	"wall_bath": ["bath_tile", 0], "ceiling": ["ceiling", 0], "peel": ["plaster", 0],
	"roof": ["roof", 0], "brick": ["brick", 0], "concrete": ["concrete", 0], "gravel": ["gravel", 0],
	"soil": ["soil", 0], "grass": ["grass", 0], "hay": ["thatch", 0], "straw_floor": ["thatch", 0],
	"burlap": ["burlap", 0], "wicker": ["burlap", 0], "fabric_red": ["cloth", 0],
	"fabric_green": ["cloth", 0], "fabric_blue": ["cloth", 0], "coat": ["burlap", 0],
	"coat2": ["burlap", 0], "jacket": ["burlap", 0], "tarp": ["burlap", 0], "sheet": ["cloth", 0],
	"dust_sheet": ["cloth", 0], "shade": ["cloth", 0], "tablecloth": ["cloth", 0],
	"metal": ["metal", 0], "steel": ["metal", 0], "brass": ["metal", 0], "red_paint": ["metal", 0],
}

## Kenney furniture material -> game material, then any change for one model
const KENNEY := {
	"_defaultMat": "white", "carpetWhite": "white", "metal": "white", "metalLight": "white",
	"metalMedium": "steel", "metalDark": "steel", "glass": "white", "wood": "wood_dark",
	"woodDark": "wood_dark", "carpet": "fabric_green",
}
const KENNEY_FOR := {
	"chair": {"wood": "wood"},
	"table": {"wood": "wood"},
	"cabinetBedDrawer": {"_defaultMat": "wood", "metal": "brass"},
	"sideTable": {"_defaultMat": "wood"},
}

## Baked-in openable parts to cut out of a Kenney model: the game puts real
## PhysDrawers/PhysDoors there (FurnitureFill), so a static drawer or door
## left in the carcass showed up as a second copy behind the one you pull out
## (Ethan 2026-12-16).
const KENNEY_STRIP := {
	"cabinetBedDrawer": ["door", "drawer"],
}

static var _meshes := {}


## Give a game material its photo detail, if it has one.
static func detail(m: ShaderMaterial, mname: String) -> void:
	if not DETAIL.has(mname):
		return
	var d: Array = DETAIL[mname]
	var tex: Texture2D = load("res://art/cc0/tex/%s.png" % d[0])
	m.set_shader_parameter("detail", tex)
	m.set_shader_parameter("detail_m", tex.get_width() / PX_PER_M)
	m.set_shader_parameter("detail_turn", float(d[1]))


## A Poly Haven model stretched to fill the box `size` centred on `centre`
## (the box the old shapes filled), front towards +Z turned by `yaw`. Its
## materials are named after game materials (tools/asset_build/models.py).
static func model(parent: Node3D, mname: String, size: Vector3, centre: Vector3, yaw := 0.0, ctx = null) -> Node3D:
	var n := _fit(parent, "res://art/cc0/models/%s.glb" % mname, size, centre, yaw)
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, Props._m(mi.mesh.surface_get_material(i).resource_name, ctx))
	return n


## The same for a Kenney model.
static func kenney(parent: Node3D, mname: String, size: Vector3, centre: Vector3, ctx = null, yaw := 0.0) -> Node3D:
	var n := _fit(parent, "res://art/cc0/kenney/%s.glb" % mname, size, centre, yaw)
	var own: Dictionary = KENNEY_FOR.get(mname, {})
	for sn in KENNEY_STRIP.get(mname, []):
		for k in n.find_children(sn, "Node3D", true, false):
			k.get_parent().remove_child(k)
			k.queue_free()
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var from: String = mi.mesh.surface_get_material(i).resource_name
			mi.set_surface_override_material(i, Props._m(own.get(from, KENNEY.get(from, "white")), ctx))
	return n


## A small thing set down or hung: the model fills the box `size` about
## `centre`, then turns by `rot` there (so a flat or laid-down one is easy).
static func thing(parent: Node3D, mname: String, size: Vector3, centre: Vector3, rot := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = centre
	n.rotation = rot
	model(n, mname, size, Vector3.ZERO)
	return n


## A picture in its frame, `w` by `h`, hung flat with its face towards +Z.
static func frame(parent: Node3D, w: float, h: float) -> void:
	model(parent, "frame_a" if h >= w else "frame_b", Vector3(w, h, 0.035), Vector3.ZERO)


static func _fit(parent: Node3D, path: String, size: Vector3, centre: Vector3, yaw: float) -> Node3D:
	var outer := Node3D.new()
	var inner: Node3D = (load(path) as PackedScene).instantiate()
	outer.add_child(inner)
	inner.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO) * inner.transform
	if not _meshes.has([path, yaw]):
		var box := AABB()
		var first := true
		for mi: MeshInstance3D in inner.find_children("*", "MeshInstance3D", true, false):
			var t := mi.transform
			var up := mi.get_parent() as Node3D
			while up != outer:
				t = up.transform * t
				up = up.get_parent() as Node3D
			var b := t * mi.mesh.get_aabb()
			box = b if first else box.merge(b)
			first = false
		_meshes[[path, yaw]] = box
	var a: AABB = _meshes[[path, yaw]]
	outer.scale = size / a.size.max(Vector3.ONE * 0.001)
	outer.position = centre - a.get_center() * outer.scale
	parent.add_child(outer)
	return outer
