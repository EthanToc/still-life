extends Node
## Dev: the creature loose on the farm (`-- --hunt --hunttest --out=DIR`).
## You stand in the yard; it arrives, stalks, is made to hunt, and you're
## left in its path. Logs its state every second (HUNTLOG lines), takes a
## screenshot every few seconds (a one-frame glance its way) and stops after the grab scare restarts
## the chapter or after `--secs=N` (default 120). Add `--rain` for the rain.

var c
var out := "/tmp"
var secs := 120.0
var start := Vector3(-2.0, 0.05, -19.0)
var t := 0.0
var _shot_t := 0.0
var _n := 0
var _last := ""
var _commute := 0.0
var _ci := 0
const COMMUTE := [Vector3(0.4, 0.05, -6.0), Vector3(-3.5, 0.05, -8.0), Vector3(0.4, 0.05, -6.0), Vector3(3.5, 0.05, -8.0), Vector3(0.4, 0.05, -6.0), Vector3(3.5, 0.05, -2.0)]


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a.begins_with("--secs="):
			secs = float(a.substr(7))
		if a.begins_with("--at="):
			var v := a.substr(5).split_floats(",")
			start = Vector3(v[0], v[1], v[2])
	DirAccess.make_dir_recursive_absolute(out)
	await get_tree().create_timer(2.0).timeout
	if "--rainlook" in OS.get_cmdline_user_args():
		await _rain_look()
		get_tree().quit()
		return
	c.ui.visible = false
	c.flags.power_cut = true
	var p: Player = c.player
	p.global_position = start   # the back yard between house and barn, or --at=x,y,z
	p.yaw = PI
	p.light_on = true
	p.battery = 1.0
	p.drain = 0.0


func _process(delta: float) -> void:
	if c == null or c.hunt == null:
		return
	t += delta
	var h: FarmHunt = c.hunt
	if t > secs:
		print("HUNTLOG end at %.0f s, state %d" % [t, h.state])
		get_tree().quit()
		return
	if "--overlay" in OS.get_cmdline_user_args():
		h._overlay.visible = true
		h._xray.visible = true
	if "--commute" in OS.get_cmdline_user_args():
		# you walk the same loop again and again (teleports): it should learn the loop
		_commute -= delta
		if _commute <= 0.0:
			_commute = 5.0
			c.player.global_position = COMMUTE[_ci % COMMUTE.size()]
			_ci += 1
			print("BELIEF %5.1f  you: %s | thinks: %s | expects next: %s" % [t, h.room_at(c.player.global_position).id, h.belief.top(3), h.belief.likely_next(h.room_at(c.player.global_position).id).slice(0, 1)])
	if h.mimics.is_empty():
		return
	var m: Mimic = h.mimics[0]
	# hurry it along: a hunt a little after it arrives
	if t > 12.0 and t < 14.0:
		h.hunt_cd = 0.0
		h.since_hunt = 99.0
	if "--tail" in OS.get_cmdline_user_args() and m.state == Mimic.State.HUNTING:
		# pretend it keeps hearing you: exercises the follow-from-behind branch
		m.alert = maxf(m.alert, 1.0)
		m._last_ear = c.player.global_position
	var line := "%s %s %s goal=%s alert=%.1f" % [Mimic.State.keys()[m.state], m.kind, m.errand, m.goal_kind, m.alert]
	_shot_t -= delta
	if line != _last or _shot_t <= 0.0:
		print("HUNTLOG %5.1f  %-10s at %s  you %s  d %.1f" % [t, line, m.global_position.snapped(Vector3.ONE * 0.1),
			c.player.global_position.snapped(Vector3.ONE * 0.1), h.flat_dist(m.global_position, c.player.global_position)])
		_last = line
	if _shot_t <= 0.0:
		_shot_t = 3.0
		# a one-frame glance at it, through your own eyes
		var pl: Player = c.player
		var yaw0 := pl.yaw
		var to: Vector3 = m.global_position - pl.global_position
		pl.yaw = atan2(-to.x, -to.z)
		pl.pitch = -0.1
		await get_tree().physics_frame
		await get_tree().physics_frame
		pl._snap_flashlight()
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png("%s/hunt_%03d.png" % [out, _n])
		_n += 1
		pl.yaw = yaw0


## `--rainlook`: the creature standing in the open yard in the rain, 7 m off:
## torch on, torch off, and in a lightning flash.
func _rain_look() -> void:
	c.ui.visible = false
	c.t = 200.0          # full night
	c.rain.start()
	var p: Player = c.player
	var me := Vector3(8.0, 0.05, -9.5)
	var body := CreatureBody.new()
	c.world.add_child(body)
	body.set_skin({})
	body.global_position = Vector3(8.3, 0.0, -16.5)
	body.rotation.y = 0.0
	body.apply(Poses.stand())
	body.eyes_open = true
	p.global_position = me
	p.yaw = 0.0
	p.pitch = 0.05
	p.battery = 1.0
	p.drain = 0.0
	await get_tree().create_timer(6.0).timeout
	for k in [["torch", true], ["dark", false]]:
		p.light_on = k[1]
		await get_tree().create_timer(4.0 if not k[1] else 1.0).timeout
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png("%s/rain_%s.png" % [out, k[0]])
	c.rain._next = 99.0
	c.rain._strike()
	c.rain._flash_t = 0.9   # (slow test renderer: hold the first flicker for the shot)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	print("FLASH bg ", c.env.background_color, " fog ", c.env.fog_light_color, " sun ", c.sun.light_energy, " ft ", c.rain._flash_t)
	get_tree().root.get_texture().get_image().save_png("%s/rain_flash.png" % out)
