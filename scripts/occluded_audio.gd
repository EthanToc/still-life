class_name OccludedAudio
extends AudioStreamPlayer3D
## A world sound that is heard from where it really is: it pans to its
## direction, falls off with distance (a small `unit_size` so you can walk
## towards it by ear) and is muffled and quieter through walls and floors, the
## same cutoffs the creature's sounds use (Mimic._tick_audio). Use it for
## anything in the world that should be followable: the phone, the generator,
## the truck's horn, the gate.
##
##   var a := OccludedAudio.make(self, stream, Vector3(0.8, 0.9, -10.0), 1.5, 35.0)
##   a.play()

const CUTOFF := [20500.0, 2400.0, 1000.0, 600.0]   # by walls in the way
const WALL_DB := [0.0, -4.0, -8.0, -12.0]
const EVERY := 0.15
const MASK := 1      # the world's walls and floors

var _t := 0.0
var _walls := 0
var _applied := 0.0   # dB this node has added to volume_db for walls so far


static func make(parent: Node, s: AudioStream, pos: Vector3, unit := 2.0, max_dist := 40.0, db := 0.0) -> OccludedAudio:
	var a := OccludedAudio.new()
	a.stream = s
	a.unit_size = unit
	a.max_distance = max_dist
	a.volume_db = db
	parent.add_child(a)
	a.global_position = pos
	return a


func _ready() -> void:
	panning_strength = 1.5
	attenuation_filter_cutoff_hz = CUTOFF[0]
	attenuation_filter_db = -24.0


func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = EVERY
		_walls = _count_walls()
	var k := clampi(_walls, 0, 3)
	var target_db: float = WALL_DB[k]
	var cutoff: float = CUTOFF[k]
	# glide, so stepping through a doorway opens the sound up instead of snapping it
	var next_applied := move_toward(_applied, target_db, delta * 24.0)
	volume_db += next_applied - _applied
	_applied = next_applied
	attenuation_filter_cutoff_hz = move_toward(attenuation_filter_cutoff_hz, cutoff, delta * 40000.0)
	attenuation_filter_db = -12.0 if k > 0 else -24.0


func _count_walls() -> int:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not is_inside_tree():
		return 0
	var ear := cam.global_position
	var at := global_position + Vector3(0, 0.2, 0)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(ear, at, MASK)
	var n := 0
	var ex: Array[RID] = []
	while n < 3:
		q.exclude = ex
		var h := space.intersect_ray(q)
		if h.is_empty():
			break
		n += 1
		ex.append(h.rid)
	if absf(global_position.y - ear.y) > 2.2:
		n = maxi(n, 1)
	return n
