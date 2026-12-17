extends Node
## Dev only: stills of the immersion effects (scripts/immersion.gd).
## `godot --rendering-driver opengl3 --fixed-fps 30 -- --immersion --part=breath|moths|glass|fear --out=DIR`

var c: Node
var p: Player
var im: Immersion
var out := "/tmp/imm"
var part := "breath"
var n := 0


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a.begins_with("--part="):
			part = a.substr(7)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(k: int, every := 0) -> void:
	for i in k:
		await get_tree().physics_frame
		if every > 0 and i % every == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%04d.png" % [out, part, n])
			n += 1


func _at(pos: Vector3, look: Vector3) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	var d := look - (pos + Vector3(0, 1.55, 0))
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	await _frames(3)
	p._snap_flashlight()


func _run() -> void:
	await get_tree().create_timer(7.5).timeout
	p = c.player
	im = c.get_node("Immersion")
	c.ui.title_card("", "", 0.01)
	p.enabled = true
	p.light_on = true
	p.drain = 0.0
	p.battery = 1.0
	c.t = 140.0
	c.flags.gate_closed = true
	match part:
		"breath":
			await _at(Vector3(0.0, 0.05, 9.0), Vector3(0.0, 1.3, 2.0))
			await _frames(30)
			im._breath_t = 0.0
			await _frames(60, 4)
			im.force_fear = 1.0
			im._breath_t = 0.0
			await _frames(70, 5)
		"moths":
			for l in c.info.yard_lights:
				l.node.visible = true
			await _at(Vector3(2.4, 0.05, 12.5), Vector3(2.4, 3.6, 6.8))
			await _frames(40, 8)
			var vis := 0
			for lamp in im._lamps:
				for m in lamp.moths:
					if m.n.visible:
						vis += 1
			print("MOTHS lamps=", im._lamps.size(), " visible=", vis, " first=", im._lamps[0].moths[0].n.global_position if not im._lamps.is_empty() else "-")
			await _at(Vector3(2.4, 0.05, 8.6), Vector3(2.4, 3.6, 6.8))
			await _frames(20, 5)
		"glass":
			c.story.open_all()
			c.rain.start()
			c.rain.wet = 1.0
			c.rain._flash_t = 0.0
			var w = null
			for ww in c.info.windows:
				var nrm := Vector3.BACK if ww.axis == "x" else Vector3.RIGHT
				var mid_a: float = (float(ww.a) + float(ww.b)) * 0.5
				var cen := Vector3(mid_a, (float(ww.y0) + float(ww.y1)) * 0.5, ww.c) if ww.axis == "x" else Vector3(ww.c, (float(ww.y0) + float(ww.y1)) * 0.5, mid_a)
				var ins: Vector3 = im._inside(cen, nrm, ww.floor)
				if ins != Vector3.ZERO and absf(ww.floor) < 0.1:
					w = [cen, ins, ww.floor]
					break
			if w == null:
				print("GLASS no window; count ", c.info.windows.size(), " ", c.info.windows[0] if c.info.windows.size() > 0 else "")
			print("GLASS window ", w)
			await _at(Vector3(w[0].x, w[2] + 0.05, w[0].z) + w[1] * 1.8, w[0])
			c.rain.wet = 1.0
			im._glass_wet = 1.0
			for l in c.info.yard_lights:
				l.node.visible = true
			p.light_on = false
			for i in 40:
				c.rain._flash_t = 0.3
				await _frames(1, 10 if i > 20 else 0)
		"fear":
			im.force_fear = 1.0
			await _at(Vector3(0.0, 0.05, 6.0), Vector3(0.0, 1.3, 0.0))
			await _frames(30)
			await _frames(40, 3)
	print("IMM done ", part, " frames=", n)
	get_tree().quit()
