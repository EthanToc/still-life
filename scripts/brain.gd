class_name Brain
extends RefCounted
## What the sitter has learned about you. It watches how you play each night,
## and between nights it unlocks counters to your habits, a bit like a skill
## tree built from your behaviour. It is saved to disk, so it remembers you
## between sessions too (Backspace on the title screen makes it forget).
##
## Disguises: every one you walk up and inspect gets used less; every one
## that fools you (you light it from a distance and move on) gets used more.
##
## Counters it can unlock:
##   dark    you keep the light on      -> it gets bold when your battery is low or the light is off
##   sides   you keep checking behind   -> it stops creeping up behind you and comes from the sides
##   flare   you lean on overcharges    -> a flare only sends it a short way, and it's back sooner
##   route   you keep to Mrs Penner's list -> it waits along the way to your next task
##   switches you rely on the room lights -> it goes and puts them out more often

const PATH := "user://still_life_brain.json"
const KINDS := ["lamp", "plant", "coat_rack", "armchair", "laundry"]
const UNLOCK_TEXT := {
	"dark": "It has learned that your light runs out.",
	"sides": "It has learned that you check behind you.",
	"flare": "It's getting used to the flare.",
	"route": "It knows where you'll be going.",
	"switches": "It has learned you feel safe with the lights on.",
}

var weights := {}
var unlocks: Array = []
var night := {}


func _init() -> void:
	for k in KINDS:
		weights[k] = 1.0
	_load()
	reset_night()


func has(u: String) -> bool:
	return u in unlocks


func reset_night() -> void:
	night = {"time": 0.0, "light": 0.0, "lit_room": 0.0, "turns": 0, "bursts": 0, "tasks": 0, "inspected": {}, "fooled": {}}


func observe(delta: float, light_on: bool, in_lit_room := false) -> void:
	night.time += delta
	if light_on:
		night.light += delta
	if in_lit_room:
		night.lit_room += delta


func on_quick_turn() -> void:
	night.turns += 1


func on_burst() -> void:
	night.bursts += 1


func on_task_done() -> void:
	night.tasks += 1


## You walked up and studied it: it'll use that disguise less.
func on_inspected(kind: String) -> void:
	weights[kind] = maxf(0.15, weights.get(kind, 1.0) * 0.6)
	night.inspected[kind] = night.inspected.get(kind, 0) + 1


## You looked right at it from across the room and moved on.
func on_fooled(kind: String) -> void:
	weights[kind] = minf(3.0, weights.get(kind, 1.0) * 1.2)
	night.fooled[kind] = night.fooled.get(kind, 0) + 1


func pick_kind(kinds: Array) -> String:
	var total := 0.0
	for k in kinds:
		total += weights.get(k, 1.0)
	var r := randf() * total
	for k in kinds:
		r -= weights.get(k, 1.0)
		if r <= 0.0:
			return k
	return kinds.back()


## Called at 6 AM. Returns the lines to show on the morning screen.
func end_night() -> Array:
	var lines := []
	var t: float = maxf(night.time, 1.0)
	_try("dark", night.light / t > 0.75, lines)
	_try("sides", night.turns >= 10, lines)
	_try("flare", night.bursts >= 2, lines)
	_try("route", night.tasks >= 3, lines)
	_try("switches", night.lit_room / t > 0.4, lines)
	for k in night.inspected.keys():
		if night.inspected[k] >= 1:
			lines.append("It saw you check the %s." % String(k).replace("_", " "))
	save()
	return lines


func _try(u: String, cond: bool, lines: Array) -> void:
	if cond and not has(u):
		unlocks.append(u)
		lines.append(UNLOCK_TEXT[u])


func forget() -> void:
	for k in KINDS:
		weights[k] = 1.0
	unlocks = []
	save()


func save() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"weights": weights, "unlocks": unlocks}))


func _load() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if data is Dictionary:
		for k in data.get("weights", {}).keys():
			weights[k] = float(data.weights[k])
		unlocks = data.get("unlocks", [])
