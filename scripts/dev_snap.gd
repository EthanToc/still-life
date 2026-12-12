extends Node
## Dev only: `-- --snap="x,y,z,yawdeg,pitchdeg;..." --out=DIR [--lit]` saves one screenshot per
## viewpoint (feet position, yaw 0 = looking -z). Under xvfb with --rendering-driver opengl3.

var c: Node


func _ready() -> void:
	c = get_parent()
	_run()


func _run() -> void:
	var out := "/tmp/snap"
	var spec := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--snap="):
			spec = a.substr(7)
	DirAccess.make_dir_recursive_absolute(out)
	await get_tree().create_timer(6.0).timeout
	var p: Player = c.player
	p.enabled = false
	p.drain = 0.0
	p.battery = 1.0
	p.light_on = true
	if "--lit" in OS.get_cmdline_user_args():
		c.night = 0.0
		c.flags.power_cut = false
	var i := 0
	for v in spec.split(";", false):
		var f := v.split(",")
		GameSettings.tight_torch = not (f.size() > 5 and f[5] == "wide")
		GameSettings.apply()
		if not ("--lit" in OS.get_cmdline_user_args()):
			c.night = 1.0
			c.t = maxf(c.t, 130.0)
		p.global_position = Vector3(float(f[0]), float(f[1]), float(f[2]))
		p.velocity = Vector3.ZERO
		p.yaw = deg_to_rad(float(f[3]))
		p.pitch = deg_to_rad(float(f[4]))
		for k in 4:
			await get_tree().physics_frame
		await get_tree().create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png("%s/snap_%02d.png" % [out, i])
		i += 1
	get_tree().quit()
