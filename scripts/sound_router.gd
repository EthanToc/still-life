class_name SoundRouter
extends Node
## Honest, located sound (sound design doc, 2026-12-07).
## - Every creature sound plays from where it really is. If there's a wall
##   between it and you, the sound comes out of the doorway it would leak
##   through, as far away as the route round is long, and muffled.
## - Each room has its own reverb (tiled rooms bright, bedrooms dead, the
##   hall in between).
## - Absence is the tell: the hall clock stops ticking while it's close to
##   the clock, and the house hum drops away as it closes in on you.

const ROUTED_CUTOFF := 1600.0   # through a doorway round a corner
const OPEN_CUTOFF := 5000.0      # same room / clear line
const CLOCK_HUSH := 4.5          # m from the clock where the tick stops
const DUCK_NEAR := 6.0           # m: the house hum starts to drop away
const REVERBS := {
	"Rev_Small_Hard": [0.25, 0.2, 0.25],
	"Rev_Soft": [0.3, 0.8, 0.12],
	"Rev_Hall": [0.5, 0.5, 0.2],
}
const ROOM_REVERB := {
	"kitchen": "Rev_Small_Hard", "bath": "Rev_Small_Hard",
	"living": "Rev_Soft", "bedroom": "Rev_Soft", "study": "Rev_Soft", "dining": "Rev_Soft",
	"hall": "Rev_Hall",
}

var game
var drone: AudioStreamPlayer
var _ray := PhysicsRayQueryParameters3D.new()


func setup(g, house_drone: AudioStreamPlayer) -> void:
	game = g
	drone = house_drone
	for n in REVERBS:
		_reverb_bus(n, REVERBS[n])
	for r in game.rooms:
		_room_area(r)


func _reverb_bus(n: String, v: Array) -> void:
	if AudioServer.get_bus_index(n) >= 0:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, n)
	AudioServer.set_bus_send(i, GameSettings.parent_bus())
	var rv := AudioEffectReverb.new()
	rv.room_size = v[0]
	rv.damping = v[1]
	rv.wet = v[2]
	rv.dry = 0.0
	AudioServer.add_bus_effect(i, rv)


func _room_area(r: Dictionary) -> void:
	var bus: String = ROOM_REVERB.get(r.id, "Rev_Soft")
	var rect: Rect2 = r.rect
	var a := Area3D.new()
	a.monitoring = false
	a.monitorable = false
	a.collision_layer = 1 << 9   # its own layer: never in the way of rays
	a.collision_mask = 0
	a.reverb_bus_enabled = true
	a.reverb_bus_name = bus
	a.reverb_bus_amount = 1.0
	a.reverb_bus_uniformity = 0.3
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(rect.size.x, 3.0, rect.size.y)
	cs.shape = box
	a.add_child(cs)
	game.add_child(a)
	a.global_position = Vector3(rect.get_center().x, 1.5, rect.get_center().y)


## Where a sound made at `pos` should play from for the player to hear it
## honestly, and how muffled: [position, cutoff Hz].
func route(pos: Vector3) -> Array:
	var p = game.player
	if p == null:
		return [pos, OPEN_CUTOFF, 1.0]
	var ear: Vector3 = p.camera.global_position
	var rs = game.room_at(pos)
	var rp = game.room_at(ear)
	if rs == rp or _clear(ear, pos):
		return [pos, OPEN_CUTOFF, 1.0]
	var pts: PackedVector3Array = game.path_between(pos, ear)
	if pts.size() < 2:
		return [pos, ROUTED_CUTOFF, 1.0]
	# walk the route back from you to the last point you can see (the
	# doorway it'll come through); the sound sits beyond it, toward where it
	# really is, as far off as the rest of the walk round
	var all := PackedVector3Array([Vector3(pos.x, 0, pos.z)])
	all.append_array(pts)
	var j := all.size() - 2
	while j > 0 and _clear(ear, all[j] + Vector3(0, 1.0, 0)):
		j -= 1
	var door := all[j + 1]
	var rest := 0.0
	for i in range(j + 1):
		rest += all[i].distance_to(all[i + 1])
	var dir := all[j] - door
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	# a little way into the gap; the rest of the walk comes off the volume
	var at := door + dir * minf(rest, 1.5) + Vector3(0, pos.y, 0)
	var placed := maxf(Vector3(ear.x, 0, ear.z).distance_to(Vector3(at.x, 0, at.z)), 0.5)
	var walk := placed + maxf(rest - 1.5, 0.0)
	return [at, ROUTED_CUTOFF, placed / walk]


func _clear(a: Vector3, b: Vector3) -> bool:
	_ray.from = a
	_ray.to = b
	_ray.collision_mask = 1
	return game.get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()


func _process(delta: float) -> void:
	if game == null or game.player == null:
		return
	var nearest := INF
	var near_clock := false
	for m in game.mimics:
		if not is_instance_valid(m) or m.state == Mimic.State.GONE:
			continue
		nearest = minf(nearest, game.flat_dist(m.global_position, game.player.global_position))
		if game.fx.has("clock") and game.flat_dist(m.global_position, game.fx.clock) < CLOCK_HUSH:
			near_clock = true
		var r := route(m.global_position + Vector3(0, 0.6, 0))
		for a in [m.steps, m.growl, m.voice]:
			if a == null:
				continue
			if not a.top_level:
				a.top_level = true
				a.max_polyphony = 2
			# the creature code sets unit_size by state: keep that as the base
			if not a.has_meta("unit") or not is_equal_approx(a.unit_size, a.get_meta("set", -1.0)):
				a.set_meta("unit", a.unit_size)
			a.global_position = r[0]
			a.attenuation_filter_cutoff_hz = r[1]
			a.unit_size = a.get_meta("unit") * r[2]
			a.set_meta("set", a.unit_size)
	# the clock stops while it's beside it, and starts again when it goes
	var tick: AudioStreamPlayer3D = game.loops.get("tick")
	if tick != null:
		var want := -80.0 if near_clock else 0.0
		tick.volume_db = move_toward(tick.volume_db, want, delta * (240.0 if near_clock else 40.0))
	# the house hum drops away as it closes in
	if drone != null:
		var k := clampf(1.0 - (nearest - 1.5) / (DUCK_NEAR - 1.5), 0.0, 1.0)
		drone.volume_db = move_toward(drone.volume_db, -12.0 - 10.0 * k, delta * 12.0)
