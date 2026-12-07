# Audio sources

Every sound file in the project, where it came from and its licence. Add a row
when you add a file. Only CC0, CC BY (with credit below), Sonniss GDC
(royalty free) or your own recordings. Never NC, GPL or share-alike.

Creature layers go in `audio/creature/` as `<name>_<n>.ogg` or `.wav`
(n = 1..8). Names the game picks up: `shift`, `creak`, `step`, `growl`,
`shriek`. With none there, the game uses its synthesized sounds (scripts/sfx.gd).
Recipe per sound: body (house sound) + wrongness (wet layer 8-12 dB under) +
weight (low thump, high-passed ~40 Hz) + air (breath/cloth tail).

| File | Source (URL or "own recording") | Licence | Credit line |
|------|---------------------------------|---------|-------------|
