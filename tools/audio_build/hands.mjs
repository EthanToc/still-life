// Builds audio/hands/ (doors, drawers, pockets, carried things, barricades) by re-cutting
// recordings already in the project, so it needs no downloads: every layer traces back to a
// CC0 Freesound source in sources.tsv. Each file is levelled to the synth sound it replaces
// in scripts/hand_sfx.gd, so the volumes tuned in the game's code still hold.
// usage: node hands.mjs <project root>     (writes audio/hands/*.wav and their rows in docs/audio_sources.md)
// Loops are one file each, exactly the synth loop's length: creak_loop 1.6 s, slide_loop 1.2 s,
// rummage_loop 1.4 s, scrape_loop 2.0 s. One-shots are <name>_<n>.wav, played as a randomizer.
import * as D from "./dsp.mjs";
import fs from "node:fs";
const root = process.argv[2];
const A = `${root}/audio`, OUT = `${A}/hands`;
fs.mkdirSync(OUT, {recursive: true});

function readWav(p) { const b = fs.readFileSync(p); let o = 12, fmt, data;
  while (o < b.length) { const id = b.toString("ascii", o, o + 4), n = b.readUInt32LE(o + 4); if (id === "fmt ") fmt = {ch: b.readUInt16LE(o + 10), sr: b.readUInt32LE(o + 12)}; if (id === "data") data = b.subarray(o + 8, o + 8 + n); o += 8 + n + (n & 1); }
  const n = data.length / 2 / fmt.ch, s = new Float32Array(n); for (let i = 0; i < n; i++) s[i] = data.readInt16LE(i * fmt.ch * 2) / 32768; return fmt.sr === D.SR ? s : D.resample(s, fmt.sr / D.SR); }
const loudDb = s => { const e = D.env(s), mx = Math.max(...e), act = e.filter(v => v > mx * 0.03); return 20 * Math.log10(Math.sqrt(act.reduce((a, v) => a + v * v, 0) / act.length)); };

// the Freesound ids behind each project file used here (see build.mjs)
const SRC = {"house/door_1": [455324], "house/bang_1": [571797], "house/bang_2": [462665], "house/bang_3": [406635],
  "house/knock": [494569], "house/cloth_1": [435290], "house/cloth_2": [435290], "house/cloth_3": [435290],
  "player/click_1": [502506], "player/click_2": [187335], "creature/drag_1": [446727, 521697], "creature/drag_2": [521697, 446727],
  "creature/shift_1": [435830, 276473, 630030], "creature/shift_2": [435830, 276473, 630030], "ambience/tin_1": [61313]};
// loudness (dB RMS over the active part) of each synth sound, measured once from HandSfx
const TARGET = {creak_loop: -19.7, latch: -22.5, slam: -15.7, slide_loop: -18.8, bump: -16.2, rummage_loop: -21.1,
  thud: -16.5, clink: -28.0, shove: -14.6, scrape_loop: -17.0};

const used = {}; let cur = "";
const files = {};
function F(name) { (used[cur] ??= new Set()); for (const id of SRC[name]) used[cur].add(id); return files[name] ??= readWav(`${A}/${name}.wav`); }
// a cut of a project file: [a,b] seconds, semitones, fades
function L(name, a, b, semis = 0, fin = 0.003, fout = 0.03) { let s = D.cut(F(name), a, b); if (semis) s = D.pitch(s, semis); return D.norm(D.fade(s, fin, fout), 0); }
function level(name, s) { const k = Math.pow(10, (TARGET[name] - loudDb(s)) / 20); s = s.map(v => v * k); const pk = D.peak(s);
  return pk > 0.97 ? s.map(v => Math.tanh(v / pk * 1.4) / Math.tanh(1.4) * 0.97) : s; }
function shot(name, n, s) { s = level(name, D.trim(s, -50, 0.004)); D.save(`${OUT}/${name}_${n}.wav`, s, null); console.log(D.info(`${name}_${n}`, s)); }
// a seamless loop of exactly n seconds: the tail past n crossfaded into the start
function loop(name, m, n, x) { const N = Math.floor(n * D.SR), X = Math.floor(x * D.SR), o = m.slice(0, N);
  for (let i = 0; i < X; i++) { const k = i / X; o[i] = o[i] * k + (m[N + i] ?? 0) * (1 - k); }
  const s = level(name, o); D.save(`${OUT}/${name}.wav`, s, null); console.log(D.info(name, s)); }
// strings cuts end to end, each overlapping the last by `ov` seconds
function chain(parts, ov) { let len = 0; const lay = []; for (const p of parts) { lay.push([p, Math.max(0, len - ov)]); len = Math.max(0, len - ov) + p.length / D.SR; } return D.mix(len, lay); }

// door hinge, looped: the long middle of the heavy door's creak, volume follows the door's speed
cur = "creak_loop";
loop("creak_loop", D.hp(L("house/door_1", 0.75, 2.75, -1, 0.05, 0.05), 120), 1.6, 0.4);

// latch: a metal click with the wood of the frame behind it
cur = "latch";
{ const w = D.hp(L("house/knock", 0.0, 0.09, 3, 0.001, 0.03), 700);
  shot("latch", 1, D.mix(0.2, [[L("player/click_1", 0, 0.12, -1, 0.001, 0.02), 0], [w, 0.004, -9]]));
  shot("latch", 2, D.mix(0.2, [[L("player/click_2", 0, 0.1, -2, 0.001, 0.02), 0], [w, 0.002, -11]]));
  shot("latch", 3, D.mix(0.2, [[L("player/click_1", 0, 0.12, 1, 0.001, 0.02), 0], [D.hp(L("house/knock", 0.36, 0.44, 2, 0.001, 0.03), 700), 0.006, -10]])); }

// a door slammed into its frame: the house's own door slams
cur = "slam";
shot("slam", 1, L("house/bang_1", 0, 0.77, 0, 0.001, 0.2)); shot("slam", 2, L("house/bang_2", 0, 1.1, 0, 0.001, 0.3)); shot("slam", 3, L("house/bang_3", 0, 0.5, 0, 0.001, 0.15));

// drawer runners: dry wood rubbing, looped
cur = "slide_loop";
loop("slide_loop", D.hp(chain([L("creature/drag_1", 0.1, 0.72, -2, 0.03, 0.06), L("creature/drag_2", 0.08, 0.7, -3, 0.06, 0.06), L("creature/drag_1", 0.15, 0.6, -4, 0.06, 0.06)], 0.06), 150), 1.2, 0.25);

// heavy furniture dragged across boards (barricades), looped: the sofa rub and chair creak taken down, plus the wall scrape
cur = "scrape_loop";
{ const body = chain([L("creature/shift_1", 0.05, 0.85, -5, 0.05, 0.08), L("creature/shift_2", 0.05, 0.85, -6, 0.08, 0.08), L("creature/shift_1", 0.3, 0.85, -7, 0.08, 0.08)], 0.08);
  const grit = chain([L("creature/drag_2", 0.05, 0.7, -6, 0.05, 0.05), L("creature/drag_1", 0.05, 0.75, -7, 0.05, 0.05), L("creature/drag_2", 0.1, 0.7, -8, 0.05, 0.05), L("creature/drag_1", 0.1, 0.7, -6, 0.05, 0.05)], 0.05);
  loop("scrape_loop", D.mix(2.5, [[D.lp(body, 3500), 0], [D.lp(grit, 2500), 0, -5]]), 2.0, 0.45); }

// a drawer hitting the end of its runners: one knuckle of the knock, lower and duller
cur = "bump";
shot("bump", 1, D.lp(L("house/knock", 0.0, 0.25, -4, 0.001, 0.08), 2500)); shot("bump", 2, D.lp(L("house/knock", 0.35, 0.6, -5, 0.001, 0.08), 2500));
shot("bump", 3, D.lp(L("house/knock", 0.7, 0.95, -3, 0.001, 0.08), 2200));

// hands in a coat pocket, looped
cur = "rummage_loop";
loop("rummage_loop", chain([L("house/cloth_1", 0, 0.35, 0, 0.02, 0.04), L("house/cloth_3", 0, 0.49, -1, 0.02, 0.04), L("house/cloth_2", 0, 0.47, 1, 0.02, 0.04), L("house/cloth_1", 0, 0.35, -2, 0.02, 0.04)], 0.03), 1.4, 0.2);

// something solid set down or landing: a slam taken right down, short
cur = "thud";
shot("thud", 1, D.lp(L("house/bang_3", 0.03, 0.33, -6, 0.001, 0.1), 1800)); shot("thud", 2, D.lp(L("house/bang_1", 0.03, 0.3, -7, 0.001, 0.1), 1800));
shot("thud", 3, D.lp(L("house/knock", 0.0, 0.3, -9, 0.001, 0.1), 1500));

// a jar knocking down: the loose sign's single rattles, high and small
cur = "clink";
shot("clink", 1, D.hp(L("ambience/tin_1", 0.46, 0.63, 7, 0.001, 0.08), 1200)); shot("clink", 2, D.hp(L("ambience/tin_1", 0.71, 0.87, 8, 0.001, 0.08), 1200));
shot("clink", 3, D.hp(L("ambience/tin_1", 0.97, 1.21, 6, 0.001, 0.1), 1200));

// something heavy shoving a held door: a slam with the crack taken off
cur = "shove";
shot("shove", 1, D.lp(L("house/bang_2", 0.03, 0.6, -5, 0.005, 0.15), 1400)); shot("shove", 2, D.lp(L("house/bang_3", 0.03, 0.4, -6, 0.005, 0.12), 1200));
shot("shove", 3, D.lp(L("house/bang_1", 0.04, 0.45, -6, 0.005, 0.12), 1300));

// licence rows: rebuilt for audio/hands, everything else in the table kept
const meta = Object.fromEntries(fs.readFileSync(new URL("./sources.tsv", import.meta.url), "utf8").trim().split("\n").map(l => { const [id, url, , t] = l.split("\t"); const m = t.match(/^Freesound - (.*) by ([^ ]+)$/); return [id, {url, title: m[1], user: m[2]}]; }));
const rows = fs.readdirSync(OUT).filter(f => f.endsWith(".wav")).sort().map(f => { const ids = [...used[f.replace(/(_\d)?\.wav$/, "")]];
  return `| audio/hands/${f} | ${ids.map(i => `[${meta[i].title.replace(/\|/g, "/")}](${meta[i].url}) by ${meta[i].user}`).join("; ")} | CC0 1.0 | none needed (thanks: ${[...new Set(ids.map(i => meta[i].user))].join(", ")}) |`; });
const docPath = `${root}/docs/audio_sources.md`;
const doc = fs.readFileSync(docPath, "utf8").replace(/\r\n/g, "\n").split("\n").filter(l => !l.startsWith("| audio/hands/")).join("\n").replace(/\n*$/, "\n");
fs.writeFileSync(docPath, doc + rows.join("\n") + "\n");
console.log(rows.length, "hands rows");
