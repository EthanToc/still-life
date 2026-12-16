extends SceneTree
## Three views of a modelled prop with the game's own colours, for checking a model without the game.
##   xvfb-run -a godot --rendering-driver opengl3 --path . --script res://tools/prop_shots.gd -- glb=res://art/props/tractor.glb out=/tmp/pv [focus=0,1,0 dist=5]
var _n := 0
var _views := []
var _out := "/tmp/prop_shots"
var _cam: Camera3D
var _vp: SubViewport

func _initialize() -> void:
	var glb := "res://art/props/tractor.glb"
	var focus := Vector3(0, 1, 0)
	var dist := 5.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("glb="): glb = a.substr(4)
		elif a.begins_with("out="): _out = a.substr(4)
		elif a.begins_with("focus="):
			var p := a.substr(6).split(",")
			focus = Vector3(float(p[0]), float(p[1]), float(p[2]))
		elif a.begins_with("dist="): dist = float(a.substr(5))
	DirAccess.make_dir_recursive_absolute(_out)
	_vp = SubViewport.new()
	_vp.size = Vector2i(960, 720)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(_vp)
	var root := Node3D.new()
	_vp.add_child(root)
	var inst: Node3D = (load(glb) as PackedScene).instantiate()
	root.add_child(inst)
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		for i in mesh.get_surface_count():
			var nm := mesh.surface_get_material(i).resource_name
			var m := StandardMaterial3D.new()
			m.albedo_color = Props.MATS[nm][0] if Props.MATS.has(nm) else Color(1, 0, 1)
			m.roughness = 0.9
			(mi as MeshInstance3D).set_surface_override_material(i, m)
	var floor := MeshInstance3D.new()
	var pl := PlaneMesh.new(); pl.size = Vector2(14, 14)
	floor.mesh = pl
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color(0.2, 0.26, 0.15)
	floor.material_override = fm
	root.add_child(floor)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.5, 0.55)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	root.add_child(env)
	_cam = Camera3D.new()
	root.add_child(_cam)
	_cam.current = true
	for d in [Vector3(1, 0.55, -1), Vector3(1, 0.3, 0.0), Vector3(-1, 0.55, 1), Vector3(0, 0.25, -1)]:
		_views.append([focus + d.normalized() * dist, focus])

func _process(_dt: float) -> bool:
	if _n > 0:
		var img := _vp.get_texture().get_image()
		img.save_png("%s/view%d.png" % [_out, _n - 1])
	if _n >= _views.size():
		quit()
		return true
	var v: Array = _views[_n]
	_cam.global_position = v[0]
	_cam.look_at(v[1])
	_n += 1
	return false
