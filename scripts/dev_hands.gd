extends Node
## Dev only: a scripted run through the hand interactions on the farm, for
## a video. Easing the front door open a crack and peeking, pushing it wide,
## sliding the kitchen drawer out and taking the crank, rummaging a coat,
## throwing a jar, slamming a door.
## `godot -- --hands [--part=door|drawer|coat|jar|slam] --write-movie x.avi --fixed-fps 30`

var c: Node
var p: Player
var h: Hands
var part := ""


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			part = a.substr(7)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _at(pos: Vector3, look: Vector3) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	var eye := pos + Vector3(0, 1.55, 0)
	var d := look - eye
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	await _frames(2)
	p._snap_flashlight()


## Turn the head smoothly to look at `look` over `n` frames.
func _turn(look: Vector3, n: int) -> void:
	var eye := p.camera.global_position
	var d := look - eye
	var y1 := atan2(-d.x, -d.z)
	var p1 := atan2(d.y, Vector2(d.x, d.z).length())
	var y0 := p.yaw
	var p0 := p.pitch
	for i in n:
		var k := smoothstep(0.0, 1.0, float(i + 1) / n)
		p.yaw = lerp_angle(y0, y1, k)
		p.pitch = lerpf(p0, p1, k)
		await get_tree().physics_frame


## Walk toward `to` (flat) over `n` frames.
## Walk toward `to` (flat) for `n` frames, colliding like the real walker:
## a door that isn't open far enough stops you.
func _walk(to: Vector3, n: int) -> void:
	for i in n:
		var d := to - p.global_position
		d.y = 0.0
		var v := d.normalized() * minf(Player.WALK, d.length() * 30.0) if d.length() > 0.02 else Vector3.ZERO
		p.velocity = Vector3(v.x, p.velocity.y, v.z)
		p.move_and_slide()
		p._lean_on_doors(v)
		p.bob_t += 0.12
		await get_tree().physics_frame


func _drag(rel: Vector2, n: int) -> void:
	for i in n:
		h.drag_mouse(rel)
		await get_tree().physics_frame


func _run() -> void:
	await get_tree().create_timer(7.5).timeout
	p = c.player
	h = c.hands
	h.sim = true
	h._hinted = {"door": 1, "drawer": 1, "pocket": 1, "carry": 1}
	c.ui.title_card("", "", 0.01)
	p.enabled = true
	p.light_on = true
	p.drain = 0.0
	p.battery = 1.0
	c.t = 140.0
	c.flags.gate_closed = true
	if part == "" or part == "door":
		await _door()
	if part == "glint":
		await _glint()
	if part == "use":
		await _use_and_throw()
	if part == "tells":
		await _tells()
	if part == "click":
		await _click()
	if part == "drawerlook":
		await _drawerlook()
	if part == "doordress":
		_door_dressing()
	if part.begins_with("puz"):
		await _puzzles(part)
	if part == "lean":
		await _lean()
	if part == "hide":
		await _hide()
	if part == "play" or part == "throw":
		await _play(part)
	if part == "lights":
		await _lights()
	if part == "wardrobe" or part == "reel":
		await _wardrobe("back_wardrobe")
	if part == "holdwalk":
		await _holdwalk()
	if part == "push":
		await _push()
	if part == "bar":
		await _bar()
	if part == "e":
		await _e()
	if part == "doors":
		await _doors_report()
	if part == "" or part == "drawer":
		await _drawer()
	if part == "" or part == "coat":
		await _coat()
	if part == "" or part == "jar":
		await _jar()
	if part == "" or part == "slam":
		await _slam()
	get_tree().quit()


func _door() -> void:
	# on the porch, the front door shut
	await _at(Vector3(0.15, 0.05, 1.8), Vector3(0.35, 1.1, 0.0))
	await _frames(20)
	await _walk(Vector3(0.2, 0, 0.5), 30)
	h._physics_process(0.0)
	print("door focus ", h.prompt_text())
	h.press()
	# ease it: a crack, and hold there
	await _drag(Vector2(0, -2.2), 40)
	await _drag(Vector2.ZERO, 10)
	h.release()
	await _turn(Vector3(-0.2, 1.4, -3.0), 25)
	await _frames(30)
	var front: PhysDoor = null
	for d in PhysDoor.doors:
		if d.global_position.distance_to(Vector3(-0.55, 0, 0)) < 0.3:
			front = d
	# push it the rest of the way, wide enough to walk through: take it by its
	# face where it stands now, a crack open (its edge is too thin to aim at)
	await _turn(front.global_position.lerp(front.tip(), 0.75) + Vector3(0, 1.0, 0), 15)
	h._physics_process(0.0)
	h.press()
	await _drag(Vector2(0, -7.0), 40)
	h.release()
	await _frames(20)
	print("front door open %.2f rad" % front.angle)
	await _walk(Vector3(0.3, 0, -1.8), 70)
	print("walked to ", p.global_position)
	await _frames(10)


## Looking down into an opened drawer up close, with and without glints.
func _drawerlook() -> void:
	for g in Grabbable.all:
		if g is PhysDrawer and g.label == "the kitchen drawer":
			g._auto = g.travel
			await _frames(40)
			for d in [0.45, 0.75]:
				await _at(g.hand_point() + Vector3(0.0, -g.hand_point().y + 0.05, d), g.global_position + Vector3(0, -0.1, 0.0))
				await _frames(20)
				get_viewport().get_texture().get_image().save_png("/tmp/dl_%d.png" % int(d * 100))
				for gl in Glint.all:
					if gl._mat.albedo_color.a > 0.01:
						print("glint ", gl.get_parent().name, " a %.2f" % gl._mat.albedo_color.a, " scale ", gl._m.global_basis.get_scale(), " dist %.2f" % gl.global_position.distance_to(p.camera.global_position))
				for gl in Glint.all:
					gl.visible = false
				await _frames(3)
				get_viewport().get_texture().get_image().save_png("/tmp/dl_%d_noglint.png" % int(d * 100))
				for gl in Glint.all:
					gl.visible = true


## A quick click does what E does; a click on a carryable keeps it in hand.
func _click() -> void:
	await _at(Vector3(0.15, 0.05, 1.8), Vector3(0.35, 1.1, 0.0))
	await _frames(20)
	await _walk(Vector3(0.2, 0, 0.5), 30)
	h._physics_process(0.0)
	print("door focus ", h.prompt_text())
	var front: PhysDoor = h.focus as PhysDoor
	h.press()
	await _frames(1)
	h.click_up()
	await _frames(45)
	print("tapped door: open %.2f rad (E opens fully)" % front.angle)
	var shoe: Carry = null
	for g in Grabbable.all:
		if g is Carry and g.label == "a horseshoe":
			shoe = g
	var sp: Vector3 = shoe.body.global_position
	await _at(Vector3(sp.x + 0.15, 0.05, sp.z + 0.45), sp)
	await _frames(10)
	await _turn(shoe.body.global_position, 5)
	h._physics_process(0.0)
	print("bench focus ", h.prompt_text())
	h.press()
	await _frames(1)
	h.click_up()
	await _frames(30)
	print("tapped carry: still held ", h.held != null and h.held is Carry, " sticky ", h._sticky)
	h.press()
	h.click_up()
	await _frames(5)
	print("clicked again: held ", h.held)


## Every door's swing, as far as the world lets it, against the meshes that
## have no collider (photos, frames, trim, clutter): what does a leaf pass
## through?
func _door_dressing() -> void:
	# FarmHands already fitted them at build; a fresh pass finds what's left
	for d in PhysDoor.doors:
		if d.max_open < 1.65:
			print("fitted: door at ", d.global_position, " max_open %.2f" % d.max_open)
	var found := PhysDoor.fit_to_dressing(get_tree().root)
	for f in found:
		print("DOOR at ", f[0].global_position, " meets ", f[2].get_path(), " at %.2f rad -> max_open %.2f" % [f[1], f[0].max_open])
	print("door/dressing hits: ", found.size())


## The world tells on each puzzle object (Tells): a still of each.
func _tells() -> void:
	var y: float = Farm.CELLAR
	var views := [
		["brick", Vector3(4.3, y + 0.05, -14.7), Vector3(5.9, y + 1.25, -14.9)],
		["brick_far", Vector3(3.2, y + 0.05, -14.0), Vector3(5.9, y + 0.9, -14.9)],
		["bin", Vector3(4.8, 0.05, -21.0), Vector3(3.2, 0.0, -23.0)],
		["bin_track", Vector3(1.0, 0.05, -23.9), Vector3(3.6, 0.0, -23.2)],
		["nest_floor", Vector3(-1.2, 0.05, -23.2), Vector3(-1.4, 0.0, -25.3)],
		["nest_up", Vector3(-1.4, 0.05, -23.6), Vector3(-1.5, 4.2, -25.5)],
		# the main chain (Ch1Tells)
		["pegboard", Vector3(16.0, 0.05, -5.0), Vector3(17.8, 1.45, -5.0)],
		["clock", Vector3(0.4, 0.05, -2.0), Vector3(-0.68, 1.5, -1.2)],
		["generator", Vector3(2.2, y + 0.05, -8.4), Vector3(2.0, y + 0.6, -10.4)],
		["panel", Vector3(4.4, y + 0.05, -10.5), Vector3(4.4, y + 1.45, -11.8)],
		["winch", Vector3(3.6, 0.05, -26.0), Vector3(2.3, 0.6, -27.6)],
		["gh_drag", Vector3(-9.6, 0.05, -5.4), Vector3(-11.0, 0.0, -7.8)],
		["trunk", Vector3(2.0, Farm.ATTIC + 0.05, -8.3), Vector3(2.0, Farm.ATTIC + 0.35, -9.8)],
		["albums", Vector3(-2.5, Farm.ATTIC + 0.05, -10.2), Vector3(-2.8, Farm.ATTIC + 0.9, -11.5)],
		["steel_door", Vector3(2.4, y + 0.05, -2.2), Vector3(2.4, y + 0.6, -0.2)],
	]
	for sw in Grabbable.all:
		if sw is SmashWindow:
			var inside: Vector3 = sw._centre - sw._normal * 1.4
			views.append(["win_%d_%d" % [int(sw._centre.x), int(sw._centre.z)], Vector3(inside.x, 0.05, inside.z), sw._centre])
			views.append(["win_%d_%d_b" % [int(sw._centre.x), int(sw._centre.z)], Vector3((sw._centre + sw._normal * 1.4).x, 0.05, (sw._centre + sw._normal * 1.4).z), sw._centre])
	for v in views:
		await _at(v[1], v[2])
		await _frames(12)
		h._physics_process(0.0)
		c._find_focus()
		print(v[0], ": '", c.ui.prompt.text, "'")
		get_viewport().get_texture().get_image().save_png("/tmp/tells_%s.png" % v[0])
		if v[0] == "bin_track":
			c.info.feed_bin.visible = false
			await _frames(3)
			get_viewport().get_texture().get_image().save_png("/tmp/tells_bin_hidden.png")
			c.info.feed_bin.visible = true


## No hands: walk into the shut front door and lean it open with your body.
## Attention cues: a battery glinting in the opened kitchen drawer, and the
## line you get looking up at the jackdaw's nest from the barn floor.
func _glint() -> void:
	var kd: PhysDrawer = null
	for g in Grabbable.all:
		if g is PhysDrawer and g.label == "the kitchen drawer":
			kd = g
	kd.quick(p.camera)
	await _at(Vector3(-3.4, 0.05, -10.5), Vector3(-3.3, 0.8, -11.0))
	await _frames(30)
	print("drawer out ", kd.x)
	for k in 40:
		await get_tree().physics_frame
		await RenderingServer.frame_post_draw
		var lit := 0
		for gl in Glint.all:
			if gl._mat.albedo_color.a > 0.7:
				lit += 1
		if lit > 0:
			get_viewport().get_texture().get_image().save_png("/tmp/glint_drawer.png")
			print("glinting: ", lit, " at frame ", k)
			break
	# through the wall from the next room: nothing
	var lit_wall := 0
	for spot in [Vector3(-3.3, 0.05, -13.2), Vector3(-0.6, 0.05, -11.0)]:
		await _at(spot, kd.global_position)
		for k in 40:
			await get_tree().physics_frame
			for gl in Glint.all:
				if gl._mat.albedo_color.a > 0.05 and gl.global_position.distance_to(kd.global_position) < 0.6:
					lit_wall += 1
	print("glint through the wall: ", lit_wall, " frames lit (want 0)")
	# shut the drawer: nothing
	kd.quick(p.camera)
	await _frames(40)
	await _at(Vector3(-3.4, 0.05, -10.5), kd.global_position)
	var lit_shut := 0
	for k in 40:
		await get_tree().physics_frame
		for gl in Glint.all:
			if gl._mat.albedo_color.a > 0.05 and gl.global_position.distance_to(kd.global_position) < 0.6:
				lit_shut += 1
	print("drawer shut (x %.2f): glint lit frames " % kd.x, lit_shut, " (want 0)")
	await _at(Vector3(-1.5, 0.05, -23.2), c.info.jackdaw.global_position + Vector3(0, 0.15, 0))
	await _frames(10)
	h._physics_process(0.0)
	c._find_focus()
	print("looking up at the nest: '", c.ui.prompt.text, "'")
	for k in 60:
		await get_tree().physics_frame
		await RenderingServer.frame_post_draw
		if c.info.jackdaw._glint._mat.albedo_color.a > 0.6:
			get_viewport().get_texture().get_image().save_png("/tmp/glint_nest.png")
			print("nest glint at frame ", k)
			break
	var y: float = Farm.CELLAR
	await _at(Vector3(3.6, y + 0.05, -14.9), Vector3(5.9, y + 1.25, -14.9))
	await _frames(10)
	h._physics_process(0.0)
	c._find_focus()
	print("looking at the coal room wall: '", c.ui.prompt.text, "'")


## The physical puzzles: --part=puz (all), puz_bird, puz_bin, puz_brick, puz_win
func _puzzles(which: String) -> void:
	var all := which == "puz"
	if all or which == "puz_bird":
		var j: Jackdaw = c.info.jackdaw
		await _at(Vector3(-1.5, 0.05, -22.75), Vector3(-1.5, 1.0, -22.5))
		await _frames(10)
		# a stone from by the door
		await _turn(Vector3(-1.95, 0.08, -22.6), 15)
		await _take_carry("a stone")
		var tries := 0
		while not j.gone and tries < 4 and h.held is Carry:
			await _turn(j.global_position + Vector3(0, 0.7 + tries * 0.35, 0.0), 20)
			await _frames(10)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("/tmp/puz_bird_aim.png")
			var st: Carry = h.held
			h.throw()
			for f in 30:
				await get_tree().physics_frame
				if f % 3 == 0:
					print("  stone ", st.body.global_position.snapped(Vector3.ONE * 0.01), " v ", st.body.linear_velocity.length())
			await _frames(15)
			tries += 1
			if not j.gone:
				await _take_carry("a stone")
		print("jackdaw gone=%s after %d throws" % [j.gone, tries])
		await _turn(j.global_position + Vector3(0, 0.2, 0), 8)
		await _frames(50)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/puz_bird_after.png")
		for g in Grabbable.all:
			if g is Pickup and g.label == "a small brass key":
				print("key at ", g.global_position)
				await _walk(g.global_position + Vector3(0, 0, 0.55), 40)
		print("me at ", p.global_position)
		Input.action_press("crouch")
		await _frames(20)
		await _take_near("a small brass key")
		Input.action_release("crouch")
		print("have glovebox key: ", c.has("glovebox_key"))
		c._use("truck")
		await _frames(10)
		print("glovebox open: ", c.flags.get("glovebox_open", false))
		c.ui.close_paper()
		p.enabled = true
	if all or which == "puz_bin":
		var bin: Barricade = c.info.feed_bin
		print("bin on trap: ", c._bin_on_trap())
		await _at(Vector3(3.55, 0.05, -22.85), Vector3(2.9, 0.75, -22.9))
		await _frames(10)
		h._physics_process(0.0)
		print("bin focus: ", h.prompt_text(), " ", h.press())
		var n := 0
		while bin.t > 0.02 and n < 600:
			# pull it toward you, stepping back as it comes
			h.drag_mouse(Vector2(0, 9))
			if p.global_position.x - bin.global_position.x < 1.0:
				p.velocity = Vector3(0.35, 0, 0)
				p.move_and_slide()
			await get_tree().physics_frame
			n += 1
		h.release()
		print("bin t=%.2f after %d frames; on trap: %s" % [bin.t, n, c._bin_on_trap()])
		await _frames(10)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/puz_bin.png")
		c._use("barn_trap")
		await _frames(40)
		print("after trapdoor: at ", p.global_position)
		p.enabled = true
	if all or which == "puz_brick":
		var y: float = Farm.CELLAR
		await _at(Vector3(5.25, y + 0.05, -14.9), Vector3(5.9, y + 1.25, -14.9))
		await _frames(10)
		h._physics_process(0.0)
		print("brick focus: ", h.prompt_text(), " ", h.press())
		var n := 0
		while h.held is LooseBrick and n < 300:
			h.drag_mouse(Vector2(18 if n % 8 < 4 else -18, 0))
			await get_tree().physics_frame
			n += 1
		h.release()
		print("brick out after %d frames" % n)
		await _frames(20)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/puz_brick.png")
		await _take_near("a folded note")
		print("casey note: ", c.has("casey_brick"))
		await _frames(75)
		c.ui.close_paper()
		p.enabled = true
	if all or which == "puz_win":
		# the hammer through the mudroom's west window, and climb out
		c._give("claw_hammer", "Claw hammer", "item")
		c.equip("claw_hammer")   # in your hand, not just a pocket (Chapter.equip)
		for spot in [[Vector3(-5.5, 0.05, -14.6), Vector3(-6.0, 1.45, -14.6)], [Vector3(5.5, 0.05, -7.0), Vector3(6.0, 1.45, -7.0)], [Vector3(3.6, 0.05, -0.8), Vector3(3.6, 1.45, 0.0)]]:
			await _at(spot[0], spot[1])
			await _frames(10)
			h._physics_process(0.0)
			var rq := PhysicsRayQueryParameters3D.create(p.camera.global_position, p.camera.global_position - p.camera.global_basis.z * 2.0, Hands.MASK)
			rq.exclude = [p.get_rid()]
			var hit := p.get_world_3d().direct_space_state.intersect_ray(rq)
			print("ray hits ", hit.get("position"), " ", hit.get("collider"), " grab=", hit.get("collider").has_meta("grab") if hit.has("collider") else "-", " cam ", p.camera.global_position)
			await _frames(25)
			print("window focus: ", h.prompt_text(), " ", h.press())
			h.release()
			await _frames(50)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("/tmp/puz_win_%d.png" % int(spot[0].x))
			h._physics_process(0.0)
			print("then: ", h.prompt_text(), " ", h.press())
			h.release()
			await _frames(130)
			print("climbed from ", spot[0], " to ", p.global_position)
			p.enabled = true
		# a thrown tin through the mudroom's north window
		var tin := Carry.make(c.world, p.global_position + Vector3(0, 1.0, -0.5), "a tin", Vector3(0.08, 0.1, 0.08), Props.mat("metal"))
		await _at(Vector3(-4.6, 0.05, -15.6), Vector3(-4.6, 1.5, -17.2))
		tin.body.global_position = p.camera.global_position + Vector3(0, -0.15, -0.5)
		await _frames(3)
		tin.grab(Vector3.ZERO, p.camera)
		await _frames(5)
		tin.throw(p.camera)
		await _frames(60)
		var broken := []
		for g in Grabbable.all:
			if g is SmashWindow:
				broken.append([g.win.c, (g.win.a + g.win.b) * 0.5, g.broken])
		print("windows: ", broken)


func _take_carry(label: String) -> void:
	var best: Carry = null
	for g in Grabbable.all:
		if g is Carry and g.label == label and not g.held and g.body.global_position.distance_to(p.global_position) < 3.0:
			if best == null or g.body.global_position.distance_to(p.global_position) < best.body.global_position.distance_to(p.global_position):
				best = g
	if best == null:
		print("no carry ", label)
		return
	# walk up to it and pick it up
	var to := best.body.global_position
	await _walk(Vector3(to.x, 0, to.z) + (p.global_position - to).normalized() * 0.5, 30)
	await _turn(best.body.global_position, 10)
	h._physics_process(0.0)
	if not (h.focus is Carry):
		best.grab(Vector3.ZERO, p.camera)
		h.held = best
	else:
		h.press()
	await _frames(10)


## Alt + A / D: lean out round the hall doorway, then into a wall.
func _lean() -> void:
	await _at(Vector3(0.0, 0.05, -1.0), Vector3(0.0, 1.5, -5.0))
	var alt := InputEventKey.new()
	alt.physical_keycode = KEY_ALT
	alt.keycode = KEY_ALT
	alt.pressed = true
	Input.parse_input_event(alt)
	for dirn in ["move_left", "move_right"]:
		Input.action_press(dirn)
		await _frames(25)
		print("lean %s: head x %.2f roll %.2f, moved to %s" % [dirn, p.head.position.x, p.head.rotation.z, p.global_position])
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/lean_%s.png" % dirn)
		Input.action_release(dirn)
		await _frames(20)
	alt.pressed = false
	Input.parse_input_event(alt)
	# into a wall: stand 0.35 m off the hall's side wall and lean at it
	await _at(Vector3(-0.85, 0.05, -1.0), Vector3(-0.85, 1.5, -5.0))
	Input.parse_input_event(alt)
	alt.pressed = true
	Input.parse_input_event(alt)
	Input.action_press("move_left")
	await _frames(25)
	print("lean into wall: head x %.2f" % p.head.position.x)
	Input.action_release("move_left")
	alt.pressed = false
	Input.parse_input_event(alt)


## Shut yourself in: the back bedroom wardrobe, then Casey's closet.
func _hide() -> void:
	for id in ["back_wardrobe", "casey_closet"]:
		var hw: Hideaway = null
		for x in Hideaway.all:
			if x.id == id:
				hw = x
		var out := hw.global_basis.z
		var front := hw.global_position
		await _at(front + out * 1.4 + Vector3(0, 0.05, 0), front + Vector3(0, 1.2, 0))
		await _frames(10)
		for dr in hw.doors:
			await _turn(dr.global_transform * Vector3(dr.width * 0.6, 1.05, 0), 12)
			h._physics_process(0.0)
			print(id, " E on: ", h.prompt_text(), " ", h.quick())
			await _frames(30)
		await _turn(front - out * 0.5 + Vector3(0, 1.3, 0), 10)
		await _walk(front - out * (hw.depth * 0.6), 50)
		print(id, " inside: ", hw.contains(p.global_position))
		for dr in hw.doors:
			await _turn(dr.global_transform * Vector3(dr.width * 0.45, 1.05, 0), 22)
			h._physics_process(0.0)
			print(id, " inside, hand on: ", h.prompt_text(), " ", h.press())
			for i in 50:
				if h.held != dr:
					break
				var v: Vector3 = dr.hand_point() - dr.global_position
				v.y = 0.0
				dr.drag(-(dr.swing * Vector3(v.z, 0, -v.x)).normalized() * 0.03, p.camera)
				await get_tree().physics_frame
			h.release()
		await _turn(front + out * 3.0 + Vector3(0, 1.4, 0), 15)
		await _frames(20)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/hide_%s.png" % id)
		print(id, " doors ", hw.doors.map(func(d): return snappedf(d.angle, 0.01)), " hidden=", p.hidden, " walk_in=", p.walk_in)


## Hand on the front door, then just walk: in, it swings open ahead of you;
## back, it follows you shut.
func _holdwalk() -> void:
	# Ethan: anywhere on the leaf will do, even up by the hinge
	await _at(Vector3(0.0, 0.05, 0.85), Vector3(-0.3, 1.75, 0.0))
	await _frames(15)
	h._physics_process(0.0)
	print("holdwalk focus (aiming high by the hinge): ", h.prompt_text(), " ", h.press())
	var door: PhysDoor = h.held
	await _walk(Vector3(0.15, 0, 0.2), 40)
	print("walked in holding it: angle %.2f held=%s" % [door.angle, door.held])
	await _walk(Vector3(0.15, 0, 1.6), 60)
	print("backed off holding it: angle %.2f held=%s" % [door.angle, door.held])
	h.release()
	await _frames(15)


func _push() -> void:
	await _at(Vector3(0.25, 0.05, 1.8), Vector3(0.25, 1.4, -2.0))
	await _frames(20)
	await _walk(Vector3(0.25, 0, -1.8), 110)
	print("pushed through to ", p.global_position)
	await _frames(20)


## Shut the living room door, drag the dresser across it, then try the door
## from the hall: it opens a finger's width and hits the furniture.
func _bar() -> void:
	var bc: Barricade = null
	for g in Grabbable.all:
		if g is Barricade and g.label == "the dresser":
			bc = g
	bc.door.angle = 0.0
	bc.door._apply()
	await _at(Vector3(2.6, 0.05, -1.7), bc.global_position + Vector3(0, 0.7, 0))
	await _frames(20)
	h._physics_process(0.0)
	print("bar focus ", h.prompt_text())
	if not h.press():
		bc.grab(bc.global_position + Vector3(0, 0.7, 0), p.camera)
	# push it along its track toward the doorway
	var axis := (bc.b - bc.a).normalized()
	for i in 220:
		bc.drag(axis * 0.02, p.camera)
		await get_tree().physics_frame
	h.release()
	print("dresser across: ", bc.across(), " t=%.2f" % bc.t)
	await _frames(20)
	# round to the hall and lean on the door
	await _at(Vector3(0.0, 0.05, -2.5), Vector3(1.2, 1.2, -2.5))
	await _frames(10)
	var told := []
	Grabbable.tell = func(t: String): told.append(t)
	await _walk(Vector3(1.6, 0, -2.5), 40)
	print("door angle after leaning on it: %.2f, you at %s" % [bc.door.angle, p.global_position])
	print("told when leaning: ", told)
	Grabbable._told_t.clear()
	await _turn(bc.door.global_transform * Vector3(0.6, 1.0, 0), 8)
	h._physics_process(0.0)
	print("E on: ", h.prompt_text(), " ", h.quick())
	await _frames(30)
	print("told: ", told)
	await _frames(20)


## E on things: the quick, noisy way.
func _e() -> void:
	var heard := []
	p.made_sound.connect(func(pos, reach, kind): heard.append("%s %.1f" % [kind, reach]))
	await _at(Vector3(0.2, 0.05, 1.0), Vector3(0.35, 1.1, 0.0))
	await _frames(10)
	h._physics_process(0.0)
	print("E on: ", h.prompt_text())
	h.quick()
	await _frames(90)
	var front: PhysDoor = h.focus if h.focus is PhysDoor else null
	for d in PhysDoor.doors:
		if d.global_position.distance_to(Vector3(-0.55, 0, 0)) < 0.3:
			front = d
	print("front door after E: %.2f rad; heard %s" % [front.angle, heard])
	heard.clear()
	await _at(Vector3(-3.4, 0.05, -10.62), Vector3(-3.4, 0.8, -11.28))
	await _frames(10)
	h._physics_process(0.0)
	print("E on: ", h.prompt_text())
	h.quick()
	await _frames(60)
	h._physics_process(0.0)
	print("after E: %s; heard %s" % [h.prompt_text(), heard])


## Every door: where it hangs, which way it swings, how far it can open
## before it hits something, and any two doors in the same gap.
func _doors_report() -> void:
	var ds: Array = PhysDoor.doors.filter(func(d): return not d.small)
	for i in ds.size():
		var d: PhysDoor = ds[i]
		var mid: Vector3 = d.global_position.lerp(d.global_transform * Vector3(d.width, 0, 0), 0.5)
		var twin := ""
		for j in ds.size():
			if j != i and (ds[j] as PhysDoor).global_position.distance_to(d.global_position) < 0.6:
				twin = " TWIN %s" % ds[j].name
		print("%s hinge %s mid %s w %.2f h %.2f swing %+d open %.2f max %.2f%s" % [d.name, d.global_position, mid, d.width, d.height, int(d.swing), d.angle, d.max_open, twin])
	# swing every door wide with E and see where each one stops
	for d in ds:
		d.angle = 0.0
		d.quick(null)
	await _frames(90)
	for d in ds:
		if d.angle < 0.7:
			for a in [0.05, 0.3, 0.8]:
				var q := PhysicsShapeQueryParameters3D.new()
				q.shape = d._slice
				q.collision_mask = 1
				q.exclude = [d.leaf.get_rid()]
				var b := Basis(Vector3.UP, d.yaw0 + d.swing * a)
				q.transform = Transform3D(b, d.global_position + b * Vector3(PhysDoor.SLICE_IN + (d.width - PhysDoor.SLICE_IN - PhysDoor.SLICE_OUT) * 0.5, d.height * 0.5, 0))
				for r in d.get_world_3d().direct_space_state.intersect_shape(q, 4):
					var o: Object = r.collider
					var cs: CollisionShape3D = (o as Node).get_child(r.shape) if (o as Node).get_child_count() > r.shape else null
					var info := ""
					if cs and cs.shape is BoxShape3D:
						info = "box %s at %s" % [cs.shape.size, cs.global_position]
					elif cs:
						info = "%s at %s" % [cs.shape, cs.global_position]
					print("  %s at %.2f hits %s" % [d.name, a, info])
		print("%s E-open stops at %.2f (wanted %.2f)" % [d.name, d.angle, d.max_open * 0.92])
	# anything drawn (even without a collider) that an open or start-angle leaf passes through?
	var meshes: Array = []
	for m in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		var bad := false
		var n: Node = m
		while n:
			if n is Grabbable:
				bad = true
				break
			n = n.get_parent()
		if bad or not (m as MeshInstance3D).is_visible_in_tree():
			continue
		var bb: AABB = (m as MeshInstance3D).global_transform * (m as MeshInstance3D).get_aabb()
		if bb.size.x < 2.5 and bb.size.z < 2.5 and bb.size.y < 2.5 and bb.size.length() > 0.15:
			meshes.append([m, bb])
	for d in ds:
		for ang in [d.angle]:
			var b := Basis(Vector3.UP, d.yaw0 + d.swing * ang)
			for m in meshes:
				var bb: AABB = m[1]
				var hit := false
				for i in range(2, 10):
					for y in [0.3, 0.9, 1.5]:
						var pt: Vector3 = d.global_position + b * Vector3(d.width * i / 10.0, y, 0)
						if bb.grow(-0.02).has_point(pt):
							hit = true
				if hit:
					print("  OVERLAP %s at %.2f with %s %s" % [d.name, ang, m[0].get_path(), bb])


func _drawer() -> void:
	await _at(Vector3(-3.4, 0.05, -10.85), Vector3(-3.4, 0.8, -11.28))
	await _frames(20)
	h._physics_process(0.0)
	print("drawer focus ", h.prompt_text())
	h.press()
	await _drag(Vector2(0, 3.0), 40)
	h.release()
	await _take_near("the brass crank")
	await _frames(25)
	await _take_near("a battery")
	await _frames(40)


func _take_near(label: String) -> void:
	var best: Pickup = null
	for g in Grabbable.all:
		if g is Pickup and g.label == label and g.global_position.distance_to(p.global_position) < 2.0:
			best = g
	if best == null:
		print("no pickup ", label)
		return
	var at := best.global_position + Vector3(0, 0.02, 0)
	await _turn(at, 15)
	# looking down you bend at the waist, so your eyes move: aim again
	for k in 24:
		await _frames(3)
		var cam0 := p.camera
		var d := (at - cam0.global_position).normalized()
		var f := -cam0.global_transform.basis.z
		# face it from where you stand (bending moves your eyes forward)
		p.yaw = atan2(-(at.x - p.global_position.x), -(at.z - p.global_position.z))
		p.pitch = clampf(p.pitch + asin(clampf(d.y, -1, 1)) - asin(clampf(f.y, -1, 1)), -1.35, 1.35)
	# fine-tune like a hand would: nudge the look until it's on the thing
	var p0 := p.pitch
	for dp in [0.0, -0.04, -0.08, -0.12, -0.16, -0.2, 0.04, 0.08, 0.12]:
		p.pitch = p0 + dp
		await _frames(2)
		h._physics_process(0.0)
		if h.focus is Pickup:
			break
	print("take focus ", h.prompt_text())
	h.press()
	h.release()


func _coat() -> void:
	await _at(Vector3(0.6, 0.05, -1.0), Vector3(0.75, 1.05, -0.52))
	await _frames(15)
	h._physics_process(0.0)
	print("coat focus ", h.prompt_text())
	h.press()
	for i in 80:
		h.drag_mouse(Vector2(sin(i * 0.7) * 9.0, cos(i * 0.9) * 7.0))
		await get_tree().physics_frame
	h.release()
	await _frames(50)


func _jar() -> void:
	await _at(Vector3(-2.6, 0.05, -11.1), Vector3(-2.6, 0.98, -11.62))
	await _frames(15)
	h._physics_process(0.0)
	h.press()
	await _frames(10)
	await _turn(Vector3(-4.0, 1.5, -7.0), 25)
	await _frames(10)
	var jar = h.held
	h.throw()
	await _frames(60)
	if jar is Carry:
		print("jar landed at ", jar.body.global_position)


func _slam() -> void:
	# a hall door: grab it and fling it shut
	var best: PhysDoor = null
	var bd := INF
	for d in PhysDoor.doors:
		if d.small or d.angle < 0.8:
			continue
		var dd: float = d.global_position.distance_to(Vector3(-1.2, 0, -3.0))
		if dd < bd:
			bd = dd
			best = d
	if best == null:
		return
	var tip := best.tip() + Vector3(0, 1.0, 0)
	var n := (tip - best.global_position)
	n.y = 0
	var side := Vector3(n.z, 0, -n.x).normalized() * best.swing
	var stand := tip - n.normalized() * 0.35 + side * 0.85
	await _at(Vector3(stand.x, 0.05, stand.z), tip)
	await _frames(15)
	best.grab(best.tip() + Vector3(0, 1.0, 0) - n.normalized() * 0.1, p.camera)
	await _frames(2)
	# fling it closed: a hard sweep of the hand toward the frame
	for i in 6:
		var v := best.hand_point() - best.global_position
		v.y = 0.0
		var tangent := best.swing * Vector3(v.z, 0, -v.x)
		best.drag(-tangent.normalized() * 0.09, p.camera)
		await get_tree().physics_frame
	best.release()
	print("slam w=", best.w, " angle=", best.angle)
	await _frames(70)
	print("after angle=", best.angle)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/use_%s.png" % name)


## --part=use: keys and tools taken out of the pockets and used at the
## thing (Chapter.equip), the knock-downs, and the throwables settling.
func _use_and_throw() -> void:
	# every throwable should have settled on something, not fallen through
	await _frames(90)
	var bad := 0
	for g in Grabbable.all:
		if g is Carry and not g.held:
			var dy: float = g.body.global_position.y - g.home.y
			if dy < -0.6 or g.body.global_position.y < -3.5 or g.body.global_position.y > 2.5:
				bad += 1
				print("FAIL  throwable ", g.label, " from ", g.home, " now ", g.body.global_position)
	print(("PASS" if bad == 0 else "FAIL") + "  throwables settled")
	# the crank in a pocket: the clock says take it out; in hand: "Use the crank"
	c.flags.power_cut = true
	c._give("crank", "Clock crank", "item")
	await _at(Vector3(0.3, 0.05, -1.2), Vector3(-0.7, 1.5, -1.2))
	c._find_focus()
	print("pocket: '", c.ui.prompt.text, "'  hint: ", c._need_hint("clock"))
	c.equip("crank")
	await _frames(20)
	c._find_focus()
	print(("PASS" if "Use the crank" in c.ui.prompt.text else "FAIL") + "  in hand: '", c.ui.prompt.text, "'")
	await _frames(20)
	await _shot("crank")
	c.equip("claw_hammer") if c.has("claw_hammer") else null
	c._give("claw_hammer", "Claw hammer", "item")
	c.equip("claw_hammer")
	await _frames(20)
	await _shot("hammer")
	c.equip("")
	# the pantry jar: throw a stone up at it
	# a few throws each, aiming higher each time (a throw drops), like you would
	for spot in [["pantry_jar", Vector3(4.2, 0.05, -14.3), Vector3(5.65, 2.3, -14.3)],
			["woodshed_tin", Vector3(11.9, 0.05, -23.4), Vector3(11.9, 2.08, -25.68)]]:
		var target: Carry = null
		for g in Grabbable.all:
			if g is Carry and g.label in ["the button jar", "the coffee tin"] and g.home.distance_to(spot[2]) < 0.3:
				target = g
		await _at(spot[1], spot[2])
		await _frames(10)
		await _shot(spot[0] + "_before")
		var tries := 0
		for up in [0.1, 0.25, 0.4, 0.55, 0.7]:
			if target.body.global_position.distance_to(target.home) > 0.1 or target.gone:
				break
			tries += 1
			await _at(spot[1], spot[2] + Vector3(0, up, 0))
			var stone := Carry.make(c.world, p.camera.global_position + Vector3(0, -0.15, -0.4), "a stone", Vector3(0.1, 0.08, 0.09), Props.mat("concrete"), false, "box")
			await _frames(2)
			stone.grab(Vector3.ZERO, p.camera)
			await _frames(4)
			stone.throw(p.camera)
			await _frames(100)
		print("  ", target.label, " after ", tries, " throws: at ", target.body.global_position, " gone ", target.gone, " spilled ", target.spilled)
		var bat: Pickup = null
		for g in Grabbable.all:
			if g is Carry and g.label in ["the button jar", "the coffee tin"]:
				print("  ", g.label, " at ", g.body.global_position, " gone ", g.gone, " spilled ", g.spilled)
			if g is Pickup and g.label == "a battery" and is_instance_valid(g) and g.global_position.distance_to(spot[2]) < 3.5:
				bat = g
		await _turn(bat.global_position if bat != null else spot[2], 12)
		await _shot(spot[0] + "_after")
		var n0: int = c.batteries
		if bat != null:
			bat._take()
		print(("PASS" if c.batteries == n0 + 1 and c.flags.has("bat_" + spot[0]) else "FAIL") + "  knock down the " + spot[0] + ": battery")


## Showcase take: open the wardrobe by E, walk in, shut it behind you from
## inside, wait, then ease a door open a crack to peek.
func _focus_door(dr: PhysDoor, frames := 12) -> void:
	await _turn(dr.global_transform * Vector3(dr.width * 0.5, 1.05, 0), frames)
	for i in 6:
		h._physics_process(0.0)
		await _frames(2)


func _wardrobe(id: String) -> void:
	var hw: Hideaway = null
	for x in Hideaway.all:
		if x.id == id:
			hw = x
	var out := hw.global_basis.z
	var front := hw.global_position
	await _at(front + out * 2.6 + Vector3(0, 0.05, 0), front + Vector3(0, 1.2, 0))
	await _frames(20)
	await _walk(front + out * 0.95, 55)
	for dr in hw.doors:
		await _focus_door(dr)
		print("open: ", h.prompt_text(), " ", h.quick())
		await _frames(45)
	print("angles ", hw.doors.map(func(d): return snappedf(d.angle, 0.01)))
	await _turn(front - out * 0.5 + Vector3(0, 1.3, 0), 15)
	await _walk(front - out * (hw.depth * 0.7), 70)
	await _turn(front + out * 3.0 + Vector3(0, 1.4, 0), 25)
	print("inside: ", hw.contains(p.global_position))
	await _frames(10)
	for dr in hw.doors:
		await _focus_door(dr)
		print("shut by hand: ", h.prompt_text(), " ", h.press())
		for k in 60:
			if h.held != dr:
				break
			var v: Vector3 = dr.hand_point() - dr.global_position
			v.y = 0.0
			dr.drag(-(dr.swing * Vector3(v.z, 0, -v.x)).normalized() * 0.03, p.camera)
			await get_tree().physics_frame
		h.release()
		await _frames(15)
	print("angles ", hw.doors.map(func(d): return snappedf(d.angle, 0.01)), " hidden=", p.hidden, " walk_in=", p.walk_in)
	await _frames(120)
	var dr: PhysDoor = hw.doors[0]
	await _focus_door(dr)
	if h.press():
		for i in 25:
			var v: Vector3 = dr.hand_point() - dr.global_position
			v.y = 0.0
			dr.drag((dr.swing * Vector3(v.z, 0, -v.x)).normalized() * 0.02, p.camera)
			await get_tree().physics_frame
		h.release()
	await _frames(90)


## Showcase take: the house lights go out, the torch goes off, eyes adjust to
## the moon grey; a flash of torch ruins it; the lights come back.
func _lights() -> void:
	var hw: Hideaway = null
	for x in Hideaway.all:
		if x.id == "back_wardrobe":
			hw = x
	await _at(hw.global_position + hw.global_basis.z * 2.4 + Vector3(0, 0.05, 0), hw.global_position + hw.global_basis.x * -3.0 + Vector3(0, 1.3, 0))
	p.light_on = false
	c.dark_adapt = 0.0
	c._set_power(true)
	await _frames(100)
	c._set_power(false)
	await _frames(240)
	p.light_on = true
	await _frames(60)
	p.light_on = false
	await _frames(150)
	c._set_power(true)
	await _frames(90)


## Showcase take: a flowing stretch of play. Up the yard in the dark with the
## torch, in through the front door, take the crank from your pocket, wind the
## hall clock's keyhole, then out to the pantry and knock the jar down.
func _play(which: String) -> void:
	c.flags.power_cut = true
	c._set_power(false)
	if which == "play":
		await _play_in()
		return
	await _play_throw()


func _play_in() -> void:
	await _at(Vector3(0.1, 0.05, 12.0), Vector3(-0.3, 1.4, 0.0))
	await _frames(20)
	await _walk(Vector3(0.1, 0, 3.0), 150)
	await _turn(Vector3(-0.3, 1.3, 0.0), 20)
	await _walk(Vector3(-0.3, 0, 1.0), 60)
	await _turn(Vector3(-0.3, 1.2, 0.0), 10)
	h._physics_process(0.0)
	print("door: ", h.prompt_text(), " ", h.quick())
	await _frames(50)
	await _walk(Vector3(0.2, 0, -1.2), 90)
	await _turn(Vector3(-0.7, 1.5, -1.2), 30)
	c._give("crank", "Clock crank", "item")
	await _frames(15)
	c.equip("crank")
	await _frames(30)
	await _frames(50)
	c.equip("")
	await _frames(20)


func _play_throw() -> void:
	var spot := [Vector3(4.2, 0.05, -14.3), Vector3(5.65, 2.3, -14.3)]
	var target: Carry = null
	for g in Grabbable.all:
		if g is Carry and g.label == "the button jar" and g.home.distance_to(spot[1]) < 0.3:
			target = g
	await _at(spot[0], spot[1])
	await _frames(40)
	for up in [0.1, 0.25, 0.4, 0.55, 0.7]:
		if target == null or target.body.global_position.distance_to(target.home) > 0.1 or target.gone:
			break
		await _turn(spot[1] + Vector3(0, up, 0), 15)
		var stone := Carry.make(c.world, p.camera.global_position + Vector3(0, -0.15, -0.4), "a stone", Vector3(0.1, 0.08, 0.09), Props.mat("concrete"), false, "box")
		await _frames(2)
		stone.grab(Vector3.ZERO, p.camera)
		await _frames(20)
		stone.throw(p.camera)
		await _frames(70)
	await _frames(60)
