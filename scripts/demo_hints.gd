class_name DemoHints
## Plain "where to look next" lines for the demo (Ethan, 2026-12-10): said
## when you inspect a puzzle object that still wants something. This one
## table is the whole thing: set `on = false` (or edit TABLE) to go back
## to nudge-only text.

static var on := true

## id -> the line, or (state -> line) via text() below for the ones that depend on what you hold.
const TABLE := {
	"garage_door": "The key is in the money box in Orla's room. The code is on the kitchen calendar.",
	"barn_door": "Bolt cutters, on the garage pegboard.",
	"gh_ring": "A spade, in the eaves storage upstairs.",
	"gen_fuel": "Petrol is in the barn loft.",
	"gen_plug": "A spare plug is in the garage drill drawer.",
	"panel_handle": "The handle is buried in the greenhouse, in the ring by the bench.",
	"panel_power": "Start the generator in the cellar first.",
	"steel_door": "Start the generator, then throw the fifth switch at the panel.",
	"clock_crank": "There's a crank in the kitchen drawer.",
	"clock_wind": "Fit the crank and turn it by hand.",
	"safe": "Four numbers. The code is on the kitchen calendar.",
	"attic_hatch": "Look for a ceiling panel at the back of the upstairs.",
}


## " Hint." to tack on after a line, or "" when hints are off.
static func add(id: String) -> String:
	if not on or not TABLE.has(id):
		return ""
	return " " + TABLE[id]
