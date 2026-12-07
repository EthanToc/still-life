## Dev: `-- --ch1creature --out=DIR` puts the creature on the farm at night
## and saves what the window shows (CRT included): true form in the yard and
## hall, lit and unlit, near and far; disguises beside the real props.
extends Node

var c
var out := "/tmp/creature"
var body: CreatureBody
var fold_kind := "hay_bale"
var fold_only := false
var kit_only: Array = []


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--kit="):
			kit_only = Array(a.substr(6).split(","))
		elif a.begins_with("--fold="):
			fold_kind = a.substr(7)
			fold_only = true
	DirAccess.make_dir_recursive_absolute(out)
	await get_tree().create_timer(9.0).timeout
	c.flags.open = true
	c.flags.gate_closed = true
	c.flags.power_cut = true
	c._set_power(false)
	c.night = 1.0
	c.t = 999.0
	body = CreatureBody.new()
	c.world.add_child(body)
	_flesh()
	if not kit_only.is_empty():
		c._set_power(true)
		await _kit(kit_only)
		get_tree().quit()
		return
	if fold_only:
		c._set_power(true)
		await _fold_frames()
		get_tree().quit()
		return
	# --- true form in the yard, by the yard lamp's pool and beyond it
	body.apply(Poses.stand())
	await _place(Vector3(0, 0, 12.0), 0.0)
	await _view(Vector3(0, 0.05, 15.0), "01_yard_3m_torch", true)
	await _view(Vector3(2.6, 0.05, 13.6), "01b_yard_3m_side_torch", true)
	await _view(Vector3(0, 0.05, 15.0), "02_yard_3m_torch_off", false, 5.0)
	await _view(Vector3(0, 0.05, 22.0), "03_yard_10m_torch", true)
	body.apply(Poses.rear())
	await _place(Vector3(0, 0, 12.0), 0.0)
	await _view(Vector3(0, 0.05, 14.2), "04_yard_rearing_2m_torch", true, 0.3)
	body.apply(Poses.listen(0.4, 0.25))
	await _place(Vector3(0.2, 0, 12.0), 0.0)
	await _view(Vector3(0, 0.05, 16.0), "05_yard_stalking_4m_torch", true)
	# --- in the dark hall, half round the stair
	body.apply(Poses.stand(-0.5))
	await _place(Vector3(0.3, 0, -6.5), 0.0)
	await _view(Vector3(0, 0.05, -1.5), "06_hall_5m_torch", true)
	await _view(Vector3(0, 0.05, -4.5), "07_hall_2m_torch_off", false, 5.0)
	# --- disguises next to the real thing, living room
	_skin("lamp")
	body.apply(Poses.lamp())
	await _place(Vector3(4.3, 0, -0.5), PI)
	await _view(Vector3(3.6, 0.05, -4.2), "08_lamp_disguise_beside_real_lamp", true, 0.3, PI - 0.05)
	await _view(Vector3(1.8, 0.05, -1.0), "09_lamp_disguise_from_the_side", true, 0.3, -PI * 0.5 + 0.1)
	_skin("plant")
	body.apply(Poses.plant())
	await _place(Vector3(-0.6, 0, -11.0), 0.0)
	await _view(Vector3(0.7, 0.05, -7.0), "10_plant_disguise_end_of_hall", true)
	# --- the kit: every disguise in the lit living room, torch on
	c._set_power(true)
	await _kit(["lamp", "plant", "coat_rack", "armchair", "laundry", "hay_bale", "feed_sack", "covered_table"])
	await _fold_frames()
	get_tree().quit()


func _kit(kinds: Array) -> void:
	for k in kinds:
		_skin(k)
		body.apply(Poses.get_pose(k))
		# facing the sofa side of the room; front view and three-quarter
		var yaw := 0.0
		await _place(Vector3(1.5, 0, -32.0), yaw)
		var f := Vector3(sin(yaw), 0, cos(yaw))
		var sd := Vector3(cos(yaw), 0, -sin(yaw))
		var low: bool = k in ["hay_bale", "feed_sack", "laundry", "covered_table", "armchair"]
		var h := 0.45 if low else 1.25
		var dist := 1.9 if low else 2.8
		await _view(body.global_position + f * dist + Vector3(0, 0.05, 0), "kit_front_" + k, true, 0.2, null, h)
		await _view(body.global_position + (f + sd).normalized() * dist + Vector3(0, 0.05, 0), "kit_34_" + k, true, 0.2, null, h)


## The slow fold into a disguise, on the barn floor under the lamp, seen
## from the front three-quarter (frames for a GIF): crouch, curl, the
## bladders swell, the ribs and hands drag the skin over, the hide changes.
func _fold_frames() -> void:
	_flesh()
	await _place(Vector3(1.5, 0, -32.0), 0.0)
	var a := Poses.stand()
	var b := Poses.get_pose(fold_kind)
	var g := Poses.gather_for(fold_kind)
	_skin(fold_kind)
	body.set_flesh_mix(1.0)
	var cam := body.global_position + Vector3(1.2, 0.05, 1.6)
	for f in 84:
		var u := f / 76.0
		body.apply(CreatureBody.fold(a, b, minf(u, 1.0), g))
		body.set_flesh_mix(1.0 - smoothstep(0.72, 1.0, u))
		await _view(cam, "fold_%02d" % f, true, 0.0, null, 0.35)


func _flesh() -> void:
	body.set_skin({})
	for m in body.all_mats():
		m.set_shader_parameter("flesh_cut", -1000.0)


func _skin(kind: String) -> void:
	body.set_skin(Poses.skin(kind))
	for m in body.all_mats():
		m.set_shader_parameter("flesh_cut", -1000.0)


func _place(pos: Vector3, yaw: float) -> void:
	body.global_position = pos
	body.rotation.y = yaw
	await get_tree().process_frame


## stand the player at `pos` looking at the creature, torch on or off
func _view(pos: Vector3, name: String, torch: bool, wait := 0.3, yaw = null, aim := 1.0) -> void:
	var p: Player = c.player
	p.global_position = pos
	p.velocity = Vector3.ZERO
	var to := body.global_position + Vector3(0, aim, 0) - (pos + Vector3(0, 1.6, 0))
	p.yaw = yaw if yaw != null else atan2(-to.x, -to.z)
	p.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	p.light_on = torch
	p.battery = 1.0
	c.dark_adapt = 0.0 if torch else 1.0
	for i in 4:
		await get_tree().physics_frame
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
