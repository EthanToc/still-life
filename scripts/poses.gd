class_name Poses
extends RefCounted
## How the sitter folds its one body into each piece of furniture.
## Front = +Z (the side that faces the room). Everything that would give it
## away (head, eyes, the curl of the spine) is tucked toward the back.
##
## Bone lengths are the same in every pose (checked by `report()`):
##   spine segments ~0.45, upper/lower limb ~0.48, ribs 0.34.

const SPINE_SEG := 0.45
const LIMB_SEG := 0.48
const RIB := 0.34


static func _ring(n: int, y: float, out: float, start := 0.0) -> Array:
	var r := []
	for i in n:
		var a := start + TAU * float(i) / n
		r.append(Vector3(cos(a) * out, y, sin(a) * out))
	return r


## Walk a chain from `start` along directions, each step a fixed length.
static func _chain(start: Vector3, dirs: Array, seg: float) -> Array:
	var pts := [start]
	var p := start
	for d in dirs:
		p = p + (d as Vector3).normalized() * seg
		pts.append(p)
	return pts


static func _limb(shoulder: Vector3, d1: Vector3, d2: Vector3) -> Array:
	return _chain(shoulder, [d1, d2], LIMB_SEG)


static func get_pose(kind: String) -> Dictionary:
	match kind:
		"lamp": return lamp()
		"plant": return plant()
		"coat_rack": return coat_rack()
		"armchair": return armchair()
		"laundry": return laundry()
	return lamp()


static func skin(kind: String) -> Dictionary:
	match kind:
		"lamp":
			return {"torso": "brass", "spine": "brass", "limbs": "brass", "hands": "brass",
				"head": "shade", "ribs": "shade", "web": "shade"}
		"plant":
			return {"torso": "pot", "spine": "leaf", "limbs": "leaf", "hands": "leaf",
				"head": "leaf", "ribs": "leaf", "web": "leaf"}
		"coat_rack":
			return {"torso": "coat", "spine": "wood_dark", "limbs": "coat2", "hands": "coat2",
				"head": "wood_dark", "ribs": "wood_dark", "web": "wood_dark"}
		"armchair":
			return {"torso": "dust_sheet", "spine": "dust_sheet", "limbs": "dust_sheet",
				"hands": "dust_sheet", "head": "dust_sheet", "ribs": "dust_sheet", "web": "dust_sheet"}
		"laundry":
			return {"torso": "sheet", "spine": "fabric_blue", "limbs": "fabric_red", "hands": "fabric_red",
				"head": "sheet", "ribs": "sheet", "web": "sheet"}
	return {}


## Floor lamp: the torso squashes into the round base, the spine is the pole
## (with all four arms wrapped tight around it), the hood is the shade.
static func lamp() -> Dictionary:
	var spine := _chain(Vector3(0, 0.16, 0), [Vector3.UP, Vector3.UP, Vector3(0, 1, -0.02)], SPINE_SEG)
	var ribs := []
	for v in _ring(6, -0.62, 0.8):
		ribs.append(v)
	var limbs := []
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		var o := Vector3(cos(a), 0, sin(a))
		limbs.append(_limb(Vector3(0, 0.2, 0) + o * 0.07, Vector3(0, 1, 0) - o * 0.07, Vector3(0, 1, 0)))
	return {
		"torso_c": Vector3(0, 0.09, 0), "torso_r": Vector3(0.26, 0.1, 0.26),
		"spine": spine, "spine_r": 0.03,
		"head_r": Vector3(0.12, 0.06, 0.12), "ribs": ribs, "rib_len": RIB, "rib_r": 0.012, "web_sag": 0.05,
		"limbs": limbs, "limb_r": 0.016, "hand_r": Vector3(0.026, 0.04, 0.026),
	}


## Big floor plant: the torso stretches into the pot, the hands spread into
## leaf clusters, the hood is the crown. The head hides in the back of the crown.
static func plant() -> Dictionary:
	# spine rises through the middle of the foliage and curls back on itself,
	# so the head sits at the back of the crown
	var spine := _chain(Vector3(0, 0.52, 0), [Vector3(0, 1, 0.05), Vector3(0, 1, -0.15), Vector3(0, -0.2, -1)], SPINE_SEG)
	var ribs := []
	for v in _ring(6, 0.9, 1.0, 0.3):
		ribs.append(v + Vector3(0, 0, 0.45))
	# arms bend out and back in, so the hands bunch into the bush
	var limbs := []
	var outs := [Vector3(-1, 0, 0.6), Vector3(1, 0, 0.5), Vector3(-0.8, 0, -0.6), Vector3(0.9, 0, -0.5)]
	var ups := [0.75, 0.95, 1.15, 0.85]
	for j in 4:
		var o: Vector3 = (outs[j] as Vector3).normalized()
		var sh := Vector3(0, 0.5, 0) + o * 0.1
		var elbow := sh + (o * 0.55 + Vector3(0, 1, 0)).normalized() * LIMB_SEG
		var hand_target := Vector3(0, ups[j], 0) + o * 0.2
		limbs.append([sh, elbow, elbow + (hand_target - elbow).normalized() * LIMB_SEG])
	return {
		"torso_c": Vector3(0, 0.27, 0), "torso_r": Vector3(0.24, 0.27, 0.24),
		"spine": spine, "spine_r": 0.04,
		"head_r": Vector3(0.17, 0.15, 0.13), "ribs": ribs, "rib_len": RIB, "rib_r": 0.03, "web_sag": 0.3,
		"limbs": limbs, "limb_r": 0.03, "hand_r": Vector3(0.27, 0.22, 0.25),
	}


## Coat rack: the torso hangs high as the heavy coat, the spine runs down to
## the floor as the pole, the hood splays flat into the rack's feet, two arms
## reach up into the top knob and two hang as a second coat.
static func coat_rack() -> Dictionary:
	var spine := _chain(Vector3(0, 1.4, -0.02), [Vector3.DOWN, Vector3(0, -1, 0.01), Vector3(0, -1, -0.01)], SPINE_SEG)
	var ribs := []
	for v in _ring(6, -0.02, 1.0, 0.5):
		ribs.append(v)
	var limbs := [
		_limb(Vector3(-0.04, 1.6, -0.02), Vector3(0, 1, 0), Vector3(0.6, 0.2, 0.1)),
		_limb(Vector3(0.04, 1.6, -0.02), Vector3(0, 1, 0), Vector3(-0.6, 0.2, -0.2)),
		_limb(Vector3(0.14, 1.55, 0.02), Vector3(0.1, -1, 0.02), Vector3(-0.05, -1, 0.05)),
		_limb(Vector3(-0.14, 1.55, 0.02), Vector3(-0.08, -1, 0.0), Vector3(0.05, -1, 0.05)),
	]
	return {
		"torso_c": Vector3(-0.02, 1.28, 0.04), "torso_r": Vector3(0.19, 0.36, 0.15),
		"spine": spine, "spine_r": 0.032,
		"head_r": Vector3(0.12, 0.05, 0.12), "ribs": ribs, "rib_len": 0.3, "rib_r": 0.02, "web_sag": 0.2,
		"limbs": limbs, "limb_r": 0.055, "hand_r": Vector3(0.07, 0.09, 0.07),
	}


## Armchair: the torso flattens into the seat, the hood fans up behind it as
## the backrest (the spine arches over behind), the front arms become the
## armrests and front legs, the back arms fold under the seat.
static func armchair() -> Dictionary:
	# spine coils in an S under the seat; the head ends up under the seat's back
	var spine := [Vector3(0, 0.35, -0.2), Vector3(0.3, 0.08, -0.05), Vector3(-0.12, 0.1, 0.12), Vector3(0, 0.34, -0.2)]
	spine[3] = spine[2] + (spine[3] - spine[2]).normalized() * SPINE_SEG
	var ribs := []
	for i in 6:
		var a := deg_to_rad(-12.0 + i * 40.8)
		ribs.append(Vector3(cos(a), 0.04, sin(a)))
	var limbs := [
		_limb(Vector3(-0.4, 0.56, -0.25), Vector3(0, 0.06, 1), Vector3(0.0, -1, 0.1)),
		_limb(Vector3(0.4, 0.56, -0.25), Vector3(0, 0.06, 1), Vector3(0.0, -1, 0.1)),
		_limb(Vector3(-0.3, 0.42, -0.3), Vector3(0, -0.55, 1), Vector3(0, -0.3, -1)),
		_limb(Vector3(0.3, 0.42, -0.3), Vector3(0, -0.55, 1), Vector3(0, -0.3, -1)),
	]
	return {
		"torso_c": Vector3(0, 0.62, -0.27), "torso_r": Vector3(0.43, 0.36, 0.11),
		"spine": spine, "spine_r": 0.05,
		"head_r": Vector3(0.13, 0.08, 0.1), "ribs": ribs, "rib_len": 0.44, "rib_r": 0.035, "web_sag": 0.0,
		"limbs": limbs, "limb_r": 0.075, "hand_r": Vector3(0.06, 0.04, 0.06),
	}


## Laundry pile: the torso slumps into the heap, the hood drapes over it like
## a sheet, the arms flop out like sleeves and trouser legs.
static func laundry() -> Dictionary:
	var spine := _chain(Vector3(0, 0.34, -0.1), [Vector3(1, 0.05, 0.5), Vector3(-0.6, 0.05, 1), Vector3(-1, -0.2, -0.7)], SPINE_SEG)
	var ribs := []
	for v in _ring(6, -0.5, 1.0, 0.2):
		ribs.append(v)
	# arms go out and fold straight back over the heap, like dropped sleeves
	var limbs := []
	var outs := [Vector3(-1, 0, 0.4), Vector3(1, 0, 0.2), Vector3(0.6, 0, -0.8), Vector3(-0.3, 0, 1)]
	for j in 4:
		var o: Vector3 = (outs[j] as Vector3).normalized()
		var sh := Vector3(0, 0.3, 0) + o * 0.15
		var elbow := sh + (o + Vector3(0, -0.45, 0)).normalized() * LIMB_SEG
		var back := (-o + Vector3(0.35 * (j - 1.5), 0.45, 0.2)).normalized()
		limbs.append([sh, elbow, elbow + back * LIMB_SEG])
	return {
		"torso_c": Vector3(0, 0.2, 0), "torso_r": Vector3(0.38, 0.2, 0.32),
		"spine": spine, "spine_r": 0.06,
		"head_r": Vector3(0.13, 0.1, 0.12), "ribs": ribs, "rib_len": RIB, "rib_r": 0.025, "web_sag": 0.15,
		"limbs": limbs, "limb_r": 0.07, "hand_r": Vector3(0.1, 0.06, 0.12),
	}


## Its own shape, moving: low on four arms, spine stretched forward with
## the head leading, hood folded shut along its back. `phase` drives the gait.
static func crawl(phase: float, stride := 0.22, lift := 0.16) -> Dictionary:
	var spine := _chain(Vector3(0, 0.42, 0.22), [Vector3(0, 0.25, 1), Vector3(0, 0.05, 1), Vector3(0, -0.25, 1)], SPINE_SEG)
	var ribs := []
	for i in 6:
		var a := (i - 2.5) * 0.12
		ribs.append(Vector3(sin(a), 0.35, -1.0))
	var limbs := []
	var feet := [Vector3(-1, 0, 1), Vector3(1, 0, 1), Vector3(-1, 0, -1), Vector3(1, 0, -1)]
	for j in 4:
		var f: Vector3 = feet[j]
		var sh := Vector3(f.x * 0.24, 0.42, f.z * 0.22)
		var ph := phase + (PI if j == 1 or j == 2 else 0.0)
		var step := Vector3(0, maxf(sin(ph), 0.0) * lift, cos(ph) * stride)
		var foot := Vector3(f.x * 0.75, 0.02, f.z * 0.45) + step
		# knee/elbow sits up and out, like a spider's
		var elbow := sh + ((sh + foot) * 0.5 + Vector3(f.x * 0.25, 0.45, 0) - sh).normalized() * LIMB_SEG
		limbs.append([sh, elbow, elbow + (foot - elbow).normalized() * LIMB_SEG])
	return {
		"torso_c": Vector3(0, 0.42, 0), "torso_r": Vector3(0.28, 0.2, 0.36),
		"spine": spine, "spine_r": 0.06,
		"head_r": Vector3(0.14, 0.12, 0.14), "ribs": ribs, "rib_len": RIB, "rib_r": 0.025, "web_sag": 0.3,
		"limbs": limbs, "limb_r": 0.05, "hand_r": Vector3(0.08, 0.04, 0.1),
	}


## Reared up to strike: everything opens toward you.
static func rear() -> Dictionary:
	var spine := _chain(Vector3(0, 0.9, 0.0), [Vector3(0, 1, 0.3), Vector3(0, 0.4, 1), Vector3(0, -0.15, 1)], SPINE_SEG)
	var ribs := []
	for i in 6:
		var a := TAU * i / 6.0
		ribs.append(Vector3(cos(a) * 1.2, sin(a) * 1.2, 0.5))
	var limbs := [
		_limb(Vector3(-0.25, 1.1, 0.1), Vector3(-0.6, 0.4, 1), Vector3(0.3, 0.1, 1)),
		_limb(Vector3(0.25, 1.1, 0.1), Vector3(0.6, 0.4, 1), Vector3(-0.3, 0.1, 1)),
		_limb(Vector3(-0.22, 0.6, 0), Vector3(-0.4, -0.6, 0.2), Vector3(0, -1, 0.1)),
		_limb(Vector3(0.22, 0.6, 0), Vector3(0.4, -0.6, 0.2), Vector3(0, -1, 0.1)),
	]
	return {
		"torso_c": Vector3(0, 0.85, 0), "torso_r": Vector3(0.3, 0.4, 0.24),
		"spine": spine, "spine_r": 0.06,
		"head_r": Vector3(0.16, 0.13, 0.15), "ribs": ribs, "rib_len": 0.5, "rib_r": 0.03, "web_sag": 0.25,
		"limbs": limbs, "limb_r": 0.06, "hand_r": Vector3(0.1, 0.06, 0.12),
	}


## Flattened against a wall (wall behind it, room in front = +Z). The torso
## presses into a thin slab, the spine runs up and sideways into the corner
## (head tucked in, eyes to the wall), hood and limbs splay flat on the paper.
static func wall_flat() -> Dictionary:
	var z := 0.06
	var spine := _chain(Vector3(0, 1.38, z), [Vector3(-0.5, 1, 0), Vector3(-1, 0.3, 0), Vector3(-1, -0.4, 0)], SPINE_SEG)
	var ribs := []
	for i in 6:
		var a := deg_to_rad(80.0 + i * 36.0)
		ribs.append(Vector3(cos(a), sin(a), 0.0))
	var limbs := [
		_limb(Vector3(-0.22, 1.25, z), Vector3(-1, 0.7, 0), Vector3(-0.2, 1, 0)),
		_limb(Vector3(0.22, 1.25, z), Vector3(1, 0.5, 0), Vector3(0.4, 1, 0)),
		_limb(Vector3(-0.2, 0.85, z), Vector3(-0.8, -0.6, 0), Vector3(0.1, -1, 0)),
		_limb(Vector3(0.2, 0.85, z), Vector3(0.9, -0.5, 0), Vector3(0.1, -1, 0)),
	]
	return {
		"torso_c": Vector3(0, 1.05, z), "torso_r": Vector3(0.42, 0.44, 0.06),
		"spine": spine, "spine_r": 0.045,
		"head_r": Vector3(0.15, 0.12, 0.05), "ribs": ribs, "rib_len": RIB, "rib_r": 0.025, "web_sag": 0.1,
		"limbs": limbs, "limb_r": 0.045, "hand_r": Vector3(0.11, 0.12, 0.03),
	}


## Prints bone lengths per pose, to keep the body honest.
static func report() -> void:
	for k in ["lamp", "plant", "coat_rack", "armchair", "laundry"]:
		var p := get_pose(k)
		var s := []
		for i in 3:
			s.append("%.2f" % (p.spine[i] as Vector3).distance_to(p.spine[i + 1]))
		var l := []
		for limb in p.limbs:
			l.append("%.2f/%.2f" % [(limb[0] as Vector3).distance_to(limb[1]), (limb[1] as Vector3).distance_to(limb[2])])
		var r: Vector3 = p.torso_r
		print("%s: spine %s limbs %s torso vol %.3f" % [k, s, l, r.x * r.y * r.z])


## Collision footprint per disguise: [size, centre].
const FOOTPRINT := {
	"lamp": [Vector3(0.45, 1.8, 0.45), Vector3(0, 0.9, 0)],
	"plant": [Vector3(0.8, 1.6, 0.8), Vector3(0, 0.8, 0)],
	"coat_rack": [Vector3(0.6, 1.85, 0.5), Vector3(0, 0.92, 0)],
	"armchair": [Vector3(0.95, 1.0, 0.85), Vector3(0, 0.5, -0.05)],
	"laundry": [Vector3(0.9, 0.5, 0.8), Vector3(0, 0.25, 0)],
}
