extends Node
## Dev only: fixed room and yard views for before/after comparisons of the
## furnishing and dressing pass. `godot -- --dress --out=DIR [--night]`

var c: Node
var out := "user://dress"

const UP := 2.8
# name, eye position (floor under the feet), yaw, pitch
const VIEWS := [
	["hall", Vector3(0.1, 0.05, -0.3), 0.0, 0.0],
	["dining", Vector3(-1.6, 0.05, -5.4), 2.6, -0.05],
	["kitchen", Vector3(-2.6, 0.05, -6.3), 0.42, -0.05],
	["living", Vector3(5.6, 0.05, -0.4), 0.70, -0.05],
	["study", Vector3(5.6, 0.05, -5.4), 0.70, -0.05],
	["bath", Vector3(5.6, 0.05, -9.3), 0.75, -0.05],
	["casey", Vector3(-1.5, UP + 0.05, -5.5), 1.0, -0.05],
	["orla", Vector3(-1.5, UP + 0.05, -6.5), 0.65, -0.05],
	["sewing", Vector3(5.6, UP + 0.05, -0.4), 0.70, -0.05],
	["garage", Vector3(10.6, 0.05, -2.2), -1.2, -0.05],
	["garage2", Vector3(17.0, 0.05, -2.6), 1.7, -0.05],
	["barn", Vector3(0.0, 0.05, -47.0), 0.0, -0.05],
	["barn2", Vector3(3.0, 0.05, -49.0), 1.9, -0.05],
	["greenhouse", Vector3(-8.0, 0.05, -5.0), 1.2, -0.05],
	["greenhouse2", Vector3(-8.0, 0.05, -11.0), 1.9, -0.05],
	["mudroom", Vector3(-2.0, 0.05, -12.6), 0.9, -0.05],
	["pantry", Vector3(2.2, 0.05, -12.8), -0.4, -0.05],
	["backbed", Vector3(-2.0, UP + 0.05, -12.8), 0.7, -0.05],
	["eaves", Vector3(5.4, UP + 0.05, -13.0), 0.7, -0.05],
	["yard_front", Vector3(0.0, 0.05, 11.0), 0.0, 0.08],
	["yard_side", Vector3(-9.0, 0.05, 5.0), -0.6, 0.05],
	["yard_north", Vector3(0.0, 0.05, -20.0), 0.0, 0.12],
	["corn", Vector3(-1.0, 0.05, -26.0), 0.0, 0.05],
	["yard_sky", Vector3(0.0, 0.05, 6.0), 3.14, 0.1],
]


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _run() -> void:
	await get_tree().create_timer(5.0).timeout
	var p: Player = c.player
	c.ui.visible = false
	p.light_on = true
	for v in VIEWS:
		p.global_position = v[1]
		p.velocity = Vector3.ZERO
		p.yaw = v[2]
		p.pitch = v[3]
		for i in 6:
			await get_tree().physics_frame
		p._snap_flashlight()
		await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png("%s/%s.png" % [out, v[0]])
	get_tree().quit()
