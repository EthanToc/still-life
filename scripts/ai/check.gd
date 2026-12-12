class_name MimicCheck
extends ConditionLeaf
## A question about the creature or what it senses: calls one method on the
## Mimic by name and passes if it returns true. No side effects.

var fn: StringName


static func make(fn_: StringName) -> MimicCheck:
	var c := MimicCheck.new()
	c.fn = fn_
	c.name = String(fn_).trim_prefix("bt_")
	return c


func tick(actor: Node, _blackboard: Blackboard) -> int:
	return SUCCESS if actor.call(fn) else FAILURE
