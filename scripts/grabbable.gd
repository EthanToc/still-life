class_name Grabbable
extends Node3D
## Anything you take hold of with your hand, Amnesia-style: hold the left
## mouse button on it and move the mouse the way you want your hand to go.
## Doors, drawers, cupboards, coat pockets, things you can carry. `Hands`
## finds them (their colliders carry a "grab" meta pointing here) and feeds
## them the mouse while you hold on.

## Colliders that are only for your hand (drawers, pockets, small things):
## the walker passes through them, the hand ray finds them.
const LAYER_GRAB := 16

signal let_go          # it pulled out of your hand (a door shoved open)

static var all: Array = []

var label := "it"      # "the door", "the drawer"...
var verb := "Grab"
var held := false
## (pos: Vector3, reach: float, kind: String): a sound the creature can hear
var noise := Callable()
## Mouse look keeps working while held (carried things follow your eyes).
var looks_while_held := false


func _enter_tree() -> void:
	all.append(self)


func _exit_tree() -> void:
	all.erase(self)


func tag(o: CollisionObject3D) -> void:
	o.set_meta("grab", self)


func prompt() -> String:
	return verb + " " + label


## Taken hold of at world point `at`.
func grab(_at: Vector3, _cam: Camera3D) -> void:
	held = true


## The mouse moved while you hold it: `move` is where your hand wants to go,
## in world space (screen right = camera right, mouse up = away from you).
func drag(_move: Vector3, _cam: Camera3D) -> void:
	pass


func release() -> void:
	held = false


## E instead of the mouse: one quick, rougher action (louder than by hand).
func quick(_cam: Camera3D) -> void:
	pass


## Where your hand is on it now, in the world (Hands lets go if you walk off).
func hand_point() -> Vector3:
	return global_position


func make_noise(pos: Vector3, reach: float, kind: String) -> void:
	if noise.is_valid():
		noise.call(pos, reach, kind)
