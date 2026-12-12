class_name MimicAsk
extends ActionLeaf
## A step of the creature's thinking: calls one method on the Mimic by name.
## The method returns true when this frame's thinking is done (SUCCESS) and
## false to let the tree try the next branch (FAILURE). Never RUNNING: the
## creature's own state carries what it is in the middle of, so the tree is
## re-read from the top every frame.

var fn: StringName


static func make(fn_: StringName) -> MimicAsk:
	var a := MimicAsk.new()
	a.fn = fn_
	a.name = String(fn_).trim_prefix("bt_")
	return a


func tick(actor: Node, _blackboard: Blackboard) -> int:
	return SUCCESS if actor.call(fn) else FAILURE
