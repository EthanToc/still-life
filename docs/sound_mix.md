# Sound mix

Reference: the night ambience is about -27 dB RMS in the house and -35 outdoors
(farm bed at -11 dB, scripts/ambience.gd). Everything else sits against that.
Recordings are levelled by tools/audio_build/levels.mjs (to the synth sound each
replaced); the in-game trims are in scripts/mix.gd and are added to each call's
own dB so relative loudness inside a kind is kept.

| Kind | Trim | Effective level at 1 m (file RMS + call + trim) |
|------|------|--------------------------------------------------|
| Chapter one-shots (click, tick, cloth, knock, creak, thud) | Mix.ONE_SHOT -6 | about -24 to -32, big events (gate thud, clock) -14 to -20 |
| Things moved by hand (doors, drawers, lids, barricades, carried things) | Mix.HANDS -4 | latch/clink -32..-36, bumps -24..-30, door slams -14..-18 |
| Window smash, jar shatter | none (window call lowered by 5 dB) | about -17 |
| Chain cut (bolt cutters), garage door, barn leaves | none, chain_cut -2 | about -19 |
| Footsteps | Mix.FOOTSTEP -3 (crouch a further -14) | walk -24, crouch -38 |
| Phone ring | Mix.PHONE -6, OccludedAudio unit 1.5 | -22 at 1 m, falls about 14 dB by 12 m |
| Generator | Mix.GENERATOR -8, OccludedAudio unit 3 | -23 |
| Opening car engine / truck leaving | -22 / -18 | -38 / -34 |
| Limb sounds | LimbSfx -32..-10 | -53 to -31 |
| Creature voice, grabs, scares, truck horn | none, on purpose | -8 to -16 |
