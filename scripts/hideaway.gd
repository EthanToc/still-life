class_name Hideaway
extends Node3D
## A wardrobe or closet you can walk into and pull shut behind you
## (Amnesia-style). Open its doors by hand (or E), step in, turn round,
## pull them to. You're hidden while you're inside and every door is shut:
## the crack between the leaves is all you see out through.
##
## The node sits on the floor at the middle of the front opening; local +z
## points out into the room, the back is at z = -depth.
##
## When the creature searches it, it eases a door open a hand's width and
## reaches in (`creature_peek`). Hold your breath and it may let it fall
## shut again; hold the door shut against it and it feels you pulling.

static var all: Array = []

signal entered
signal left

var id := ""
var width := 1.2
var depth := 0.9
var height := 2.1
var doors: Array = []
var player: Node3D = null
var hiding := false
var frozen := false          # a hand on the door: don't re-judge while it's there


func _enter_tree() -> void:
	all.append(self)


func _exit_tree() -> void:
	all.erase(self)


## A free-standing two-door wardrobe.
static func wardrobe(parent: Node3D, front: Vector3, facing: Vector3, id_: String, w := 1.2, d := 0.9, h := 2.1) -> Hideaway:
	var hw := _make(parent, front, facing, id_, w, d, h)
	hw._shell(true)
	var leaf := w * 0.5 - 0.03          # a 3 cm crack between the leaves
	var right := hw.global_basis.x
	var m := Props.mat("wood")
	hw.doors.append(hw._door(hw.to_global(Vector3(-w * 0.5 + 0.015, 0.06, 0.0)), right, leaf, h - 0.12, -1.0, m, "the wardrobe door"))
	hw.doors.append(hw._door(hw.to_global(Vector3(w * 0.5 - 0.015, 0.06, 0.0)), -right, leaf, h - 0.12, 1.0, m, "the wardrobe door"))
	return hw


## A closet: one door, hung a little short so a crack stays at the latch
## side. `framed`: build its own sides and back (false when set into walls).
static func closet(parent: Node3D, front: Vector3, facing: Vector3, id_: String, w := 0.9, d := 0.9, h := 2.05, framed := true) -> Hideaway:
	var hw := _make(parent, front, facing, id_, w, d, h)
	if framed:
		hw._shell(false)
	var right := hw.global_basis.x
	hw.doors.append(hw._door(hw.to_global(Vector3(-w * 0.5 + 0.01, 0.0, 0.0)), right, w - 0.045, h - 0.03, -1.0, Props.mat("wood"), "the closet door"))
	return hw


static func _make(parent: Node3D, front: Vector3, facing: Vector3, id_: String, w: float, d: float, h: float) -> Hideaway:
	var hw := Hideaway.new()
	hw.id = id_
	hw.width = w
	hw.depth = d
	hw.height = h
	parent.add_child(hw)
	hw.global_position = front
	hw.rotation.y = atan2(facing.x, facing.z)
	return hw


func _door(hinge: Vector3, along: Vector3, w: float, h: float, swing: float, mat: Material, name_: String) -> PhysDoor:
	# hung on our parent: PhysDoor sets its own yaw, which a turned parent would double
	var dr := PhysDoor.make(get_parent(), hinge, along, w, h, swing, mat, 0.0)
	dr.label = name_
	dr.max_open = 1.75
	return dr


func _shell(wardrobe_: bool) -> void:
	var m := Props.mat("wood_dark")
	var w := width
	var d := depth
	var h := height
	var t := 0.04
	Props.box(self, Vector3(w + 2 * t, h, t), Vector3(0, h * 0.5, -d - t * 0.5), m)               # back
	for s in [-1.0, 1.0]:
		Props.box(self, Vector3(t, h, d), Vector3(s * (w * 0.5 + t * 0.5), h * 0.5, -d * 0.5), m)   # sides
		Props.collider(self, Vector3(t, h, d), Vector3(s * (w * 0.5 + t * 0.5), h * 0.5, -d * 0.5))
	Props.collider(self, Vector3(w + 2 * t, h, t), Vector3(0, h * 0.5, -d - t * 0.5))
	Props.box(self, Vector3(w + 2 * t, 0.06, d + 0.02), Vector3(0, h + 0.03, -d * 0.5), m)          # top
	if wardrobe_:
		# a cornice, a rail with two old coats on it, a shelf you duck under
		Props.box(self, Vector3(w + 0.14, 0.07, 0.06), Vector3(0, h + 0.07, 0.0), m)
		Props.box(self, Vector3(w - 0.04, 0.03, 0.04), Vector3(0, 0.03, -0.02), m)                  # sill (no collider: you step over it)
		Props.cyl(self, 0.012, 0.012, w, Vector3(0, h - 0.22, -d * 0.55), Props.mat("metal"), 6).rotation.z = PI / 2
		var cloth := Props.mat("fabric_red") if randf() < 0.5 else Props.mat("wood_dark")
		Props.box(self, Vector3(0.04, 1.0, 0.5), Vector3(w * 0.5 - 0.12, h - 0.75, -d * 0.55), cloth)
		Props.box(self, Vector3(0.04, 0.9, 0.46), Vector3(w * 0.5 - 0.2, h - 0.7, -d * 0.55), Props.mat("wood_dark"))


## Is the player standing inside (by their feet)?
func contains(p: Vector3) -> bool:
	var l := to_local(p)
	return absf(l.x) < width * 0.5 and l.z < -0.05 and l.z > -depth and l.y > -0.5 and l.y < height


func shut() -> bool:
	for d in doors:
		if (d as PhysDoor).angle > 0.12:
			return false
	return true


## You've got a hand on a door from inside, holding it to.
func held_shut() -> bool:
	for d in doors:
		if (d as PhysDoor).held:
			return true
	return false


func _physics_process(_delta: float) -> void:
	if player == null or frozen:
		return
	var now := contains(player.global_position) and shut()
	if now != hiding:
		hiding = now
		if hiding:
			entered.emit()
		else:
			left.emit()


## Where its hand goes: the crack, at chest height, and which way is out.
func feel_point() -> Vector3:
	return to_global(Vector3(0.0 if doors.size() > 1 else width * 0.45, 1.3, 0.06))


func feel_normal() -> Vector3:
	return global_basis.z


func check_point() -> Vector3:
	return to_global(Vector3(0, 0, 0.75))


## It eases the door nearest `from` open a hand's width and feels in.
func creature_peek(from: Vector3) -> PhysDoor:
	frozen = true
	var best: PhysDoor = null
	for d in doors:
		if best == null or (d as PhysDoor).tip().distance_to(from) < best.tip().distance_to(from):
			best = d
	best.ease_to(0.32, 0.35)
	best.opened_by_it = true
	return best


## Nothing there. It lets the door drift back to, and moves on.
func creature_release() -> void:
	for d in doors:
		(d as PhysDoor).ease_to(0.0, 0.5)
	await get_tree().create_timer(1.2).timeout
	frozen = false


## Found: it tears the doors open.
func burst_open() -> void:
	frozen = false
	for d in doors:
		(d as PhysDoor).bash()
