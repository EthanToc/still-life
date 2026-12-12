class_name MimicTree
## The creature's brain as a Beehave behaviour tree. Built in code so the
## whole of its thinking reads top to bottom here; the work itself stays in
## mimic.gd (the bt_* methods). Ticked by Mimic._process once a frame.
## Open the Beehave tab in the editor's debugger while the game runs to watch
## which branch it is in.
##
## Each frame, the first branch whose state matches runs; within it the
## first child that says "done" ends the frame, the same order of checks the
## creature has always made (hunt wind-up before staring, staring before
## sneaking, being watched before anything that moves).


static func build(m: Node) -> BeehaveTree:
	var tree := BeehaveTree.new()
	tree.name = "Brain"
	tree.process_thread = BeehaveTree.ProcessThread.MANUAL
	tree.custom_monitor = false
	tree.actor = m
	tree.add_child(_sel("by state", [
		_seq("hiding", [_check(&"bt_is_hiding"), _sel("hiding: what now", [
			_seq("groan before a hunt", [_check(&"bt_hunt_winding"), _ask(&"bt_wind_hunt")]),
			_ask(&"bt_stare_down"),
			_seq("watched: hold still", [_check(&"bt_seen"), _ask(&"bt_hold_still")]),
			_ask(&"bt_close_in"),
			_seq("lost you: go and find you", [_check(&"bt_lost_you"), _ask(&"bt_relocate")]),
			_seq("time to move", [_check(&"bt_move_due"), _ask(&"bt_reset_move_timer"), _sel("move how", [
				_ask(&"bt_errand"),
				_ask(&"bt_go_watch"),
				_ask(&"bt_creep"),
			])]),
			_ask(&"bt_wait"),
		])]),
		_seq("charging", [_check(&"bt_is_charging"), _sel("charge", [
			_seq("caught in the light", [_check(&"bt_seen"), _ask(&"bt_freeze_in_light")]),
			_ask(&"bt_charge_on"),
		])]),
		_seq("crawling", [_check(&"bt_is_crawling"), _sel("crawl", [
			_seq("seen on an errand", [_check(&"bt_seen_on_errand"), _ask(&"bt_caught_out")]),
			_ask(&"bt_follow_path"),
		])]),
		_seq("caught out", [_check(&"bt_is_caught_out"), _ask(&"bt_frozen")]),
		_seq("refolding", [_check(&"bt_is_refolding"), _ask(&"bt_refold")]),
		_seq("chasing", [_check(&"bt_is_chasing"), _ask(&"bt_chase")]),
		_seq("hunting", [_check(&"bt_is_hunting"), _ask(&"bt_hunt")]),
		_seq("watching", [_check(&"bt_is_watching"), _ask(&"bt_watch")]),
	]))
	return tree


static func _sel(n: String, kids: Array) -> SelectorComposite:
	var s := SelectorComposite.new()
	s.name = n.replace(":", "")
	for k in kids:
		s.add_child(k)
	return s


static func _seq(n: String, kids: Array) -> SequenceComposite:
	var s := SequenceComposite.new()
	s.name = n.replace(":", "")
	for k in kids:
		s.add_child(k)
	return s


static func _check(fn: StringName) -> MimicCheck:
	return MimicCheck.make(fn)


static func _ask(fn: StringName) -> MimicAsk:
	return MimicAsk.make(fn)
