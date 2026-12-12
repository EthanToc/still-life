class_name ItemModels
## Small 3D models of the things you carry, for the pockets view (ItemStage):
## built from simple shapes and materials, about a hand's size, centred on
## the origin. build(id) picks one by item id; anything unknown gets a
## parcel wrapped in cloth. Photographs get their own picture.

static func build(id: String, photo: Texture2D = null) -> Node3D:
	var n := Node3D.new()
	match id:
		"cellar_key":
			_key(n, _mat(Color(0.25, 0.24, 0.23), 0.5, 0.7), 1.0)
		"glovebox_key":
			_key(n, _mat(Color(0.72, 0.56, 0.24), 0.7, 0.35), 0.55)
		"crank":
			var brass := _mat(Color(0.7, 0.55, 0.25), 0.8, 0.3)
			_cyl(n, 0.05, 0.05, 0.012, Vector3.ZERO, brass, Vector3(PI * 0.5, 0, 0))
			for k in 10:
				var a := TAU * k / 10.0
				_box(n, Vector3(0.022, 0.014, 0.012), Vector3(cos(a) * 0.056, sin(a) * 0.056, 0), brass, Vector3(0, 0, a))
			_cyl(n, 0.012, 0.012, 0.03, Vector3.ZERO, _mat(Color(0.18, 0.1, 0.06), 0.0, 0.6), Vector3(PI * 0.5, 0, 0))
		"claw_hammer":
			_cyl(n, 0.014, 0.017, 0.26, Vector3(0, -0.02, 0), _mat(Color(0.45, 0.3, 0.17), 0.0, 0.7))
			var steel := _mat(Color(0.32, 0.32, 0.33), 0.8, 0.4)
			_box(n, Vector3(0.11, 0.028, 0.028), Vector3(0.02, 0.12, 0), steel)
			_cyl(n, 0.018, 0.018, 0.03, Vector3(0.075, 0.12, 0), steel, Vector3(0, 0, PI * 0.5))
			for dz in [-0.008, 0.008]:
				_box(n, Vector3(0.05, 0.01, 0.006), Vector3(-0.055, 0.11, dz), steel, Vector3(0, 0, -0.5))
			n.rotation.z = 0.5
		"bolt_cutters":
			var red := _mat(Color(0.5, 0.08, 0.06), 0.1, 0.6)
			var steel := _mat(Color(0.3, 0.3, 0.32), 0.8, 0.45)
			for s in [-1.0, 1.0]:
				_cyl(n, 0.008, 0.008, 0.3, Vector3(s * 0.025, -0.06, 0), steel, Vector3(0, 0, s * 0.08))
				_cyl(n, 0.012, 0.012, 0.11, Vector3(s * 0.035, -0.17, 0), red, Vector3(0, 0, s * 0.08))
				_box(n, Vector3(0.016, 0.06, 0.012), Vector3(s * 0.008, 0.12, 0), steel, Vector3(0, 0, -s * 0.15))
			n.scale = Vector3.ONE * 0.85
			n.rotation.z = 0.6
		"fuel_can":
			var red := _mat(Color(0.45, 0.1, 0.07), 0.3, 0.55)
			_box(n, Vector3(0.16, 0.2, 0.07), Vector3(0, -0.02, 0), red)
			_box(n, Vector3(0.1, 0.02, 0.02), Vector3(-0.02, 0.095, 0), red)
			_cyl(n, 0.012, 0.012, 0.05, Vector3(0.06, 0.1, 0), _mat(Color(0.3, 0.3, 0.3), 0.8, 0.4), Vector3(0, 0, -0.5))
		"spark_plug":
			_cyl(n, 0.012, 0.012, 0.05, Vector3(0, 0.03, 0), _mat(Color(0.9, 0.88, 0.82), 0.0, 0.25))
			_cyl(n, 0.016, 0.016, 0.016, Vector3(0, -0.005, 0), _mat(Color(0.55, 0.55, 0.56), 0.8, 0.3), Vector3.ZERO, 6)
			_cyl(n, 0.009, 0.009, 0.03, Vector3(0, -0.03, 0), _mat(Color(0.45, 0.45, 0.46), 0.8, 0.4))
			_cyl(n, 0.005, 0.005, 0.015, Vector3(0, 0.06, 0), _mat(Color(0.5, 0.5, 0.5), 0.8, 0.4))
			n.scale = Vector3.ONE * 1.8
			n.rotation.z = 0.7
		"breaker_handle":
			var bak := _mat(Color(0.08, 0.06, 0.05), 0.0, 0.25)
			_box(n, Vector3(0.03, 0.12, 0.025), Vector3(0, 0.02, 0), bak)
			_cyl(n, 0.022, 0.022, 0.03, Vector3(0, -0.05, 0), bak, Vector3(PI * 0.5, 0, 0))
			_box(n, Vector3(0.012, 0.03, 0.012), Vector3(0, -0.08, 0), _mat(Color(0.6, 0.5, 0.3), 0.8, 0.3))
			n.scale = Vector3.ONE * 1.4
			n.rotation.z = 0.4
		"journal":
			var leather := _mat(Color(0.27, 0.15, 0.09), 0.0, 0.75)
			_box(n, Vector3(0.15, 0.21, 0.03), Vector3.ZERO, leather)
			_box(n, Vector3(0.14, 0.2, 0.024), Vector3(0.006, 0, 0), _mat(Color(0.82, 0.78, 0.66), 0.0, 0.9))
			_box(n, Vector3(0.01, 0.212, 0.032), Vector3(-0.074, 0, 0), leather)
			_box(n, Vector3(0.006, 0.02, 0.034), Vector3(0.0, 0.0, 0), _mat(Color(0.12, 0.06, 0.04), 0.0, 0.8))
			n.rotation = Vector3(0.35, 0, 0.1)
		"batteries":
			for i in 2:
				var x := -0.025 + i * 0.05
				_cyl(n, 0.017, 0.017, 0.06, Vector3(x, 0, 0), _mat(Color(0.12, 0.12, 0.13), 0.4, 0.4))
				_cyl(n, 0.017, 0.017, 0.012, Vector3(x, 0.024, 0), _mat(Color(0.75, 0.6, 0.18), 0.6, 0.4))
				_cyl(n, 0.005, 0.005, 0.006, Vector3(x, 0.033, 0), _mat(Color(0.6, 0.6, 0.6), 0.8, 0.3))
			n.scale = Vector3.ONE * 1.9
			n.rotation.x = 0.4
		_:
			if photo != null:
				# a photograph: the picture on card, curled a touch
				_box(n, Vector3(0.12, 0.14, 0.003), Vector3.ZERO, _mat(Color(0.92, 0.91, 0.87), 0.0, 0.8))
				var pic := MeshInstance3D.new()
				var q := QuadMesh.new()
				q.size = Vector2(0.104, 0.104 * 0.75 if photo.get_width() > photo.get_height() else 0.104)
				pic.mesh = q
				var pm := StandardMaterial3D.new()
				pm.albedo_texture = photo
				pm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
				pm.roughness = 0.4
				pic.material_override = pm
				pic.position = Vector3(0, 0.012, 0.002)
				n.add_child(pic)
				n.rotation = Vector3(0.15, 0, -0.06)
			else:
				var cloth := _mat(Color(0.4, 0.36, 0.3), 0.0, 0.95)
				_box(n, Vector3(0.12, 0.08, 0.08), Vector3.ZERO, cloth, Vector3(0.1, 0.3, 0.05))
				_cyl(n, 0.004, 0.004, 0.13, Vector3(0, 0, 0), _mat(Color(0.5, 0.42, 0.3), 0.0, 0.9), Vector3(0, 0.3, PI * 0.5))
	return n


static func _key(n: Node3D, m: Material, s: float) -> void:
	var bow := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.022 * s
	t.outer_radius = 0.034 * s
	bow.mesh = t
	bow.material_override = m
	bow.rotation.x = PI * 0.5
	bow.position = Vector3(-0.07 * s, 0, 0)
	n.add_child(bow)
	_cyl(n, 0.007 * s, 0.007 * s, 0.12 * s, Vector3(0.02 * s, 0, 0), m, Vector3(0, 0, PI * 0.5))
	_box(n, Vector3(0.012 * s, 0.03 * s, 0.006 * s), Vector3(0.07 * s, -0.016 * s, 0), m)
	_box(n, Vector3(0.008 * s, 0.018 * s, 0.006 * s), Vector3(0.05 * s, -0.012 * s, 0), m)
	n.rotation.z = 0.35
	n.scale = Vector3.ONE * (1.0 / maxf(s, 0.6)) * 0.9


static func _mat(c: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	m.metallic_specular = 0.6
	return m


static func _box(n: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	n.add_child(mi)
	return mi


static func _cyl(n: Node3D, top: float, bottom: float, h: float, pos: Vector3, m: Material,
		rot := Vector3.ZERO, sides := 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	mi.mesh = c
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	n.add_child(mi)
	return mi
