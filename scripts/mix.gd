class_name Mix
extends RefCounted
## The game's mix: where each kind of sound sits against the night ambience
## (about -27 dB RMS in the house, -35 outdoors; everything the recordings are
## levelled to is in tools/audio_build/levels.mjs). Trims here are added to
## whatever the call site asks for, so each call keeps its own relative
## loudness (a light door bump vs a slam) and the whole kind moves together.
## Scares, the creature's voice and the truck horn are deliberately not trimmed.

## The chapter's one-shots (clicks, knocks, creaks, cloth, thuds, the clock):
## the world's small noises sit just above the ambience, not on top of it.
const ONE_SHOT := -6.0
## Things moved by hand (doors, drawers, lids, carried things, barricades).
const HANDS := -4.0
## Your own footsteps, on top of the crouch/walk values in Player.
const FOOTSTEP := -3.0
## The phone ringing in the hall: easy to follow, not a siren.
const PHONE := -6.0
## The generator in the cellar: a steady engine you hear through the floor.
const GENERATOR := -8.0
