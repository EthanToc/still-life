extends SceneTree
## Dev: your first-person arms in each of their states, against a lit wall,
## and a check that every bone lands where it was put.
##   godot --path . --script res://tools/arms_shots.gd -- --out=<dir>
## Writes <dir>/arms_<state>.png; prints the worst bone error.

var out := "user://arms"


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	Props.solid(world, Vector3(6, 0.1, 6), Vector3(0, -0.05, 0), Props.mat("floor_wood"))
	Props.solid(world, Vector3(6, 3, 0.1), Vector3(0, 1.5, -1.2), Props.mat("wall_living"))
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.6, 2.2, 0.3)
	lamp.omni_range = 6.0
	lamp.light_energy = 1.2
	world.add_child(lamp)
	var p := Player.new()
	world.add_child(p)
	p.reset(Vector3(0, 0, 0), 0.0)
	var h := Hands.new(p)
	world.add_child(h)
	await process_frame
	var arms: FPArms = p.camera.get_node("FPArms")
	var worst := 0.0
	for st in ["rest", "ready", "door", "pocket", "carry", "throw", "grabbed"]:
		arms.demo = st
		for i in 40:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/arms_%s.png" % [out, st])
		for nm in arms.last_want:
			var b: Dictionary = arms._bones[nm]
			var g: Transform3D = arms._rel * arms._skel.get_bone_global_pose(b.i)
			var e := g.origin.distance_to(arms.last_want[nm][0])
			var ang := rad_to_deg(g.basis.y.angle_to(arms.last_want[nm][1]))
			worst = maxf(worst, e)
			if e > 0.003 or ang > 3.0:
				print("%s %s: %.1f mm, %.1f deg" % [st, nm, e * 1000.0, ang])
	print("ARMS worst bone %.2f mm" % (worst * 1000.0))
	quit()
