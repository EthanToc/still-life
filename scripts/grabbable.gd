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
## (text): tell the player what their hand feels ("Blocked from the other
## side"). Set by the chapter to its passing-message line.
static var tell := Callable()
static var _told_t := {}


## Say `text` once in a while (not every frame you keep pushing).
func feel(text: String, every := 3.0) -> void:
	if not tell.is_valid():
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_told_t.get(text, -99.0)) < every:
		return
	_told_t[text] = now
	tell.call(text)

var label := "it"      # "the door", "the drawer"...
var verb := "Grab"
var held := false
## (pos: Vector3, reach: float, kind: String): a sound the creature can hear
var noise := Callable()
## Mouse look keeps working while held (carried things follow your eyes).
var looks_while_held := false


func _enter_tree() -> void:
	all.append(self)
	_note_key.call_deferred()


func _exit_tree() -> void:
	all.erase(self)


func tag(o: CollisionObject3D) -> void:
	o.set_meta("grab", self)


## Saving (SaveGame): a key that finds the same thing again in a freshly
## built house (where it stands, what it is), and its state.
## Taken from where it was built, before anything moved it (a drawer you
## opened carries what's in it).
var _key := ""


func persist_key() -> String:
	if _key == "":
		_note_key()
	return _key


func _note_key() -> void:
	if _key == "" and is_inside_tree():
		var p := global_position.snapped(Vector3.ONE * 0.05)
		_key = "%s@%.2f,%.2f,%.2f" % [label, p.x, p.y, p.z]


func save_state() -> Dictionary:
	return {}


func load_state(_d: Dictionary) -> void:
	pass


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
