extends Node
## Dev only: walks a route through the rear wing and its shortcuts along the
## creature's nav points and saves a frame every step, for a walkthrough GIF.
## `godot -- --ch1walk --open --out=DIR`

var c: Node
var out := "/tmp/walk"
const ROUTE := [
	["porch", "hall_s", "hall_dd", "hall_sd", "hall_n", "hall_back", "back_strip", "back_up_bot", "back_up_top",
		"back_land", "back_hall_up", "back_strip_up", "eaves_door", "eaves"],
	["back_bed", "bb_door", "back_strip_up", "back_hall_up", "back_land"],
	["back_strip", "mud_door", "mudroom", "back_in", "back_out", "yard_n", "storm_top", "storm_bot", "root", "root_door",
		"back_cellar_bot", "foot_n", "foot_m", "coal_door", "coal", "tunnel_s", "tunnel_n"],
	["barn", "barn_door", "yard_n", "yard_ne2", "yard_ne", "breeze", "garage"],
]
const SPEED := 2.6
const STEP := 0.1


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _run() -> void:
	await get_tree().create_timer(6.0).timeout
	c.flags.gate_closed = true
	c.player.light_on = true
	c.player.drain = 0.0
	c.player.battery = 1.0
	c.player.enabled = false
	var pts: Dictionary = c.info.nav.points
	var n := 0
	var yaw := PI
	for leg in ROUTE:
		var path: Array = []
		for id in leg:
			path.append(pts[id])
		var pos: Vector3 = path[0]
		for i in range(1, path.size()):
			var b: Vector3 = path[i]
			var d := pos.distance_to(b)
			var steps := maxi(int(d / (SPEED * STEP)), 1)
			var a := pos
			for k in steps:
				var p := a.lerp(b, float(k + 1) / steps)
				var fl := Vector3(b.x - a.x, 0, b.z - a.z)
				if fl.length() > 0.05:
					var want := atan2(-fl.x, -fl.z)
					yaw = lerp_angle(yaw, want, 0.35)
				c.player.global_position = p + Vector3(0, 0.05, 0)
				c.player.velocity = Vector3.ZERO
				c.player.yaw = yaw
				c.player.pitch = -0.08
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/f_%04d.png" % [out, n])
				n += 1
			pos = b
		# a beat of black between legs (the climbs and the trapdoor)
		for k in 3:
			var img := Image.create(320, 180, false, Image.FORMAT_RGB8)
			img.save_png("%s/f_%04d.png" % [out, n])
			n += 1
	print("walk frames: ", n)
	get_tree().quit()
