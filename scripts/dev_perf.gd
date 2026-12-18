extends Node
## Dev only: where the frame time goes. `-- --perf --out=/tmp/perf.txt`
##   Part 1 (script cost): with drawing switched off, every node that has a
##   script and runs _process/_physics_process is stopped in turn and the
##   frame time compared, so the heavy ones stand out.
##   Part 2 (drawing cost): with drawing on, walks to a spot in each room and
##   records draw calls, objects and triangles, and how many lights cast
##   shadows, so the busiest rooms and the cheap fixes show up. Then
##   repeats on the low preset to show what it saves.

var c
var out := "/tmp/perf.txt"
var lines: PackedStringArray = []


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	_run()


func _say(s: String) -> void:
	lines.append(s)
	print(s)


func _frame_ms(n := 8) -> float:
	var sum := 0.0
	for i in n:
		await get_tree().process_frame
		sum += Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	return sum / n * 1000.0


func _run() -> void:
	while c.hunt == null or c.t < 3.0:
		await get_tree().process_frame
	c.ui.visible = false
	var mode := "--perfdraw" if "--perfdraw" in OS.get_cmdline_user_args() else "--perfscript"
	if "--perfscript" in OS.get_cmdline_user_args() or mode == "--perfscript":
		await _script_cost()
	if "--perfdraw" in OS.get_cmdline_user_args():
		await _draw_cost()
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _script_cost() -> void:
	for v in _viewports(get_tree().root):
		v.disable_3d = true
		if v != get_tree().root:
			v.render_target_update_mode = SubViewport.UPDATE_DISABLED
	await get_tree().create_timer(15.0).timeout   # let the load and first frames settle
	var base := await _frame_ms(30)
	_say("SCRIPT baseline frame %.1f ms (drawing off)" % base)
	var rows := []
	var groups := {}
	for n in _nodes(get_tree().root):
		if not is_instance_valid(n) or n == self or n.get_script() == null or not (n.is_processing() or n.is_physics_processing()):
			continue
		var key: String = str(n.get_script().resource_path)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(n)
	for key in groups:
		var list: Array = groups[key]
		var before := await _frame_ms(12)
		var st := []
		for n in list:
			st.append([is_instance_valid(n) and n.is_processing(), is_instance_valid(n) and n.is_physics_processing()])
			if is_instance_valid(n):
				n.set_process(false)
				n.set_physics_process(false)
		var ms := await _frame_ms(12)
		for i in list.size():
			if is_instance_valid(list[i]):
				list[i].set_process(st[i][0])
				list[i].set_physics_process(st[i][1])
		rows.append([before - ms, "%s x%d" % [key, list.size()]])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	for r in rows.slice(0, 25):
		_say("  saves %5.1f ms  %s" % [r[0], r[1]])


func _draw_cost() -> void:
	var rooms: Array = c.info.rooms
	_say("DRAW per room (objects / draw calls / thousand triangles / shadow lights on screen)")
	var tot := 0
	for r in rooms:
		var rc: Rect2 = r.rect
		var pos := Vector3(rc.get_center().x, float(r.get("y0", 0.0)) + 0.1, rc.get_center().y)
		c.player.global_position = pos
		c.player.velocity = Vector3.ZERO
		c.player.light_on = true
		for i in 6:
			await RenderingServer.frame_post_draw
		var objs := Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		var prims := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		_say("  %-14s %5d %5d %6.1f" % [r.id, objs, draws, prims / 1000.0])
		tot += int(draws)
	_say("  total draw calls over %d rooms: %d" % [rooms.size(), tot])
	var lights := 0
	var shadowed := 0
	for n in _nodes(get_tree().root):
		if n is Light3D:
			lights += 1
			if n.shadow_enabled:
				shadowed += 1
	_say("PRESETS (draw calls / thousand triangles) in four rooms")
	for name in ["high", "medium", "low"]:
		GameSettings.set_preset(name)
		var row := "  %-7s" % name
		for rid in ["hall", "living", "cellar", "kitchen"]:
			for r in rooms:
				if r.id == rid:
					var rc: Rect2 = r.rect
					c.player.global_position = Vector3(rc.get_center().x, float(r.get("y0", 0.0)) + 0.1, rc.get_center().y)
					c.player.velocity = Vector3.ZERO
			await get_tree().create_timer(0.6).timeout
			for i in 4:
				await RenderingServer.frame_post_draw
			row += "  %s %d/%.0fk" % [rid, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0]
		_say(row)
	GameSettings.set_preset("low")
	GameSettings.detail_range = 0.0   # the low preset without the small-prop cut, to see what that part saves
	var row2 := "  low, no small-prop cut:"
	for rid in ["hall", "living", "cellar", "kitchen"]:
		for r in rooms:
			if r.id == rid:
				var rc: Rect2 = r.rect
				c.player.global_position = Vector3(rc.get_center().x, float(r.get("y0", 0.0)) + 0.1, rc.get_center().y)
		await get_tree().create_timer(0.6).timeout
		for i in 4:
			await RenderingServer.frame_post_draw
		row2 += "  %s %d" % [rid, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)]
	_say(row2)
	GameSettings.set_preset("high")
	for torch_shadow in [true, false]:
		c.player.flashlight.shadow_enabled = torch_shadow
		await get_tree().create_timer(0.3).timeout
		for i in 4:
			await RenderingServer.frame_post_draw
		_say("  torch shadow %s: %d draw calls (last room)" % [torch_shadow, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	c.player.flashlight.shadow_enabled = true
	_say("LIGHTS in scene: %d, casting shadows: %d" % [lights, shadowed])


func _nodes(n: Node) -> Array:
	var r := [n]
	for k in n.get_children():
		r.append_array(_nodes(k))
	return r


func _viewports(n: Node) -> Array:
	var r := []
	if n is Viewport:
		r.append(n)
	for k in n.get_children():
		r.append_array(_viewports(k))
	return r
