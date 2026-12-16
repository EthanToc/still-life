extends SceneTree
## Dev: daylight views of the yard's outbuildings for judging models.
##   xvfb-run -a godot --rendering-driver opengl3 --path . --script res://tools/yard_shots.gd -- out=/tmp/yard
## Views are "name:x,y,z>tx,ty,tz" args (view=...); defaults cover barn, garage, greenhouse, gate.
var out := "/tmp/yard"
var views := [
	"barn:-14,2.5,-36>0,2,-56", "garage:20,2.2,6>12,1.5,-4", "greenhouse:-3,2,-2>-13,1,-8",
	"gate:6,2,24>0,1.5,35", "well:-6,2,12>-10,1,18"]

func _initialize() -> void:
	var vs := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="): out = a.substr(4)
		elif a.begins_with("view="): vs.append(a.substr(5))
	if vs.size(): views = vs
	_run.call_deferred()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	var world := Node3D.new()
	root.add_child(world)
	var info: Dictionary = Farm.build(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -35, 0)
	world.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.5, 0.55)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.55, 0.55)
	world.add_child(env)
	var cam := Camera3D.new()
	cam.far = 200
	world.add_child(cam)
	cam.current = true
	root.size = Vector2i(960, 540)
	for v in views:
		var parts: PackedStringArray = v.split(":")
		var pt: PackedStringArray = parts[1].split(">")
		var p := pt[0].split(",")
		var t := pt[1].split(",")
		cam.position = Vector3(float(p[0]), float(p[1]), float(p[2]))
		cam.look_at(Vector3(float(t[0]), float(t[1]), float(t[2])))
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [out, parts[0]])
	quit()
