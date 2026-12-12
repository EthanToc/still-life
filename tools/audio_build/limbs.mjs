// Builds audio/limb/: the creature's limb sounds for the disguise folds (it moves one limb at a
// time, jointed like an insect or a marionette): joint creaks, knuckle pops, chitin skitters, wood
// creaks and wood settling. Everything is re-cut and layered from recordings already in the project
// (all CC0 Freesound), except the skitters, which are
// CC0 insect recordings (node fetch.mjs first). Nothing is synthesized: cut, pitch, filter, layer.
// usage: node limbs.mjs <project root>   (writes audio/limb/<phase>_<n>.wav and their rows in docs/audio_sources.md)
// Phases (Sfx.creature_limb): joint, pop, skitter, wood, settle. "freeze" is a silence beat, no file.
import * as D from "./dsp.mjs";
import fs from "node:fs";
import {fileURLToPath} from "node:url";
const root = process.argv[2];
const A = `${root}/audio`, OUT = `${A}/limb`;
fs.mkdirSync(OUT, {recursive: true});

function readWav(p) { const b = fs.readFileSync(p); let o = 12, fmt, data;
  while (o < b.length) { const id = b.toString("ascii", o, o + 4), n = b.readUInt32LE(o + 4); if (id === "fmt ") fmt = {ch: b.readUInt16LE(o + 10), sr: b.readUInt32LE(o + 12)}; if (id === "data") data = b.subarray(o + 8, o + 8 + n); o += 8 + n + (n & 1); }
  const n = data.length / 2 / fmt.ch, s = new Float32Array(n); for (let i = 0; i < n; i++) s[i] = data.readInt16LE(i * fmt.ch * 2) / 32768; return fmt.sr === D.SR ? s : D.resample(s, fmt.sr / D.SR); }
const loudDb = s => { const e = D.env(s), mx = Math.max(...e), act = e.filter(v => v > mx * 0.03); return 20 * Math.log10(Math.sqrt(act.reduce((a, v) => a + v * v, 0) / act.length)); };

// loudness of each phase (dB RMS over the active part), set against the creature's creaks (-17) and cracks (-15)
const TARGET = {joint: -21, pop: -19, skitter: -25, wood: -21, settle: -24, tap: -26, creak_loop: -23};

// licence cells of the files used, read from docs/audio_sources.md
const docPath = `${root}/docs/audio_sources.md`;
const raw = fs.readFileSync(docPath, "utf8"), doc = raw.replace(/\r/g, ""); // stray CRs inside some rows
const cells = {};
for (const l of doc.split("\n")) { const m = l.match(/^\| (audio\/[^ ]+\.wav) \| (.*) \| CC0 1\.0 \| /); if (m) cells[m[1]] = m[2]; }
const used = {}; let cur = "";
const files = {};
function F(name) { const k = `audio/${name}.wav`; if (!cells[k]) throw new Error("no licence row for " + k); (used[cur] ??= new Set()).add(k); return files[name] ??= readWav(`${A}/${name}.wav`); }
// a cut: [a,b] seconds, semitones, fades; peak-normalised so layers are mixed by their dB
function L(name, a, b, semis = 0, db = 0, fin = 0.003, fout = 0.03) { let s = D.cut(F(name), a, b); if (semis) s = D.pitch(s, semis); return D.gain(D.norm(D.fade(s, fin, fout), 0), db); }
function level(phase, s) { const k = Math.pow(10, (TARGET[phase] - loudDb(s)) / 20); s = s.map(v => v * k); const pk = D.peak(s);
  return pk > 0.97 ? s.map(v => Math.tanh(v / pk * 1.4) / Math.tanh(1.4) * 0.97) : s; }
function shot(phase, n, s) { cur = phase; s = level(phase, D.trim(s, -50, 0.004)); D.save(`${OUT}/${phase}_${n}.wav`, s, null); console.log(D.info(`${phase}_${n}`, s)); }
const len = s => s.length / D.SR;

// One voice: every creak is the same recording (the heavy wooden door, rambler52's 455324), cut at
// different places, so the whole creature sounds like one material, one body. The knuckle pop is the
// bony accent, insect feet the rare chitin accent. Everything gets the same small-room EQ and
// early reflections so it all sits in one space; variation is only a semitone of pitch or a different cut.
function voice(s) { // same EQ, same room for all
  s = D.lp(D.hp(s, 120), 3800);
  const taps = [[0, 0], [0.017, -9], [0.041, -14], [0.083, -19]];
  return D.mix(len(s) + 0.12, taps.map(([t, db]) => [t === 0 ? s : D.lp(s, 2200), t, db]));
}
const door = (a, b, semis = 0, db = 0, fin = 0.02, fout = 0.08) => L("house/door_1", a, b, semis, db, fin, fout);

// ---- joint: a short creak of the door's wood: one limb taking weight ----
cur = "joint";
[[0.2, 0.65, 0], [0.9, 1.3, -1], [1.6, 2.1, 1], [2.1, 2.45, 0], [2.6, 3.1, -1]].forEach(([a, b, p], i) => shot("joint", i + 1, voice(door(a, b, p, 0, 0.015, 0.09))));

// ---- pop: the bony accent, one knuckle seating, kept in the same room ----
cur = "pop";
[-3, -1, 0, 1].forEach((p, i) => shot("pop", i + 1, voice(L("creature/pop_1", 0, 0.11, p, 0, 0.001, 0.03))));

// ---- skitter: the rare chitin accent, real insect feet (CC0, see sources.tsv), a short burst
// that swells as it goes and stops dead; same EQ and room as the rest ----
cur = "skitter";
for (const l of fs.readFileSync(new URL("sources.tsv", import.meta.url), "utf8").trim().split(/\r?\n/)) {
  const [id, url, , title] = l.split("\t"), m = title.match(/^Freesound - (.*) by (.*)$/);
  if (m) cells["raw/" + id] = `[${m[1]}](${url}) by ${m[2]}`; }
async function R(id) { (used[cur] ??= new Set()).add("raw/" + id);
  return files[id] ??= await D.load(fileURLToPath(new URL(`raw/${id}.mp3`, import.meta.url))); }
// `n` seconds of recording `id` from `at`
async function burst(id, at, n, semis = 0) { let c = D.cut(await R(id), at, at + n); if (semis) c = D.pitch(c, semis);
  c = D.norm(D.fade(D.hp(c, 700), 0.004, 0.008), 0); return c.map((v, i) => v * (0.55 + 0.45 * i / c.length)); }
shot("skitter", 1, voice(await burst(828623, 15.3, 0.55)));
shot("skitter", 2, voice(await burst(828623, 13.3, 0.45, 1)));
shot("skitter", 3, voice(await burst(767054, 6.5, 0.6)));
shot("skitter", 4, voice(await burst(828623, 10.9, 0.4, -1)));
shot("skitter", 5, voice(D.mix(0.55, [[await burst(828623, 3.4, 0.5), 0], [await burst(380769, 29.0, 0.5, -3), 0.03, -8]])));

// ---- wood: the long groan of the same door, slow moves ----
cur = "wood";
[[0.1, 1.3, 0], [1.0, 2.3, -1], [1.8, 3.0, -2], [0.6, 2.0, 0]].forEach(([a, b, p], i) => shot("wood", i + 1, voice(door(a, b, p, 0, 0.06, 0.2))));

// ---- settle: the door's last low creak letting go ----
cur = "settle";
[[2.7, 3.25, -2], [2.2, 2.75, -3], [0.0, 0.5, -3]].forEach(([a, b, p], i) => shot("settle", i + 1, voice(door(a, b, p, 0, 0.03, 0.15))));

// ---- tap: one soft joint tap, a footfall of the limb (the door's wood in a very short cut) ----
cur = "tap";
[[0.5, 0.6, 0], [1.4, 1.5, -1], [2.0, 2.1, 1], [2.9, 3.0, 0]].forEach(([a, b, p], i) => shot("tap", i + 1, voice(door(a, b, p, 0, 0.004, 0.05))));

// ---- creak_loop: the continuous creak a moving body makes, exactly 2 s, volume follows body speed in game ----
cur = "creak_loop";
{ const n = 2.0, x = 0.5, N = Math.floor(n * D.SR), X = Math.floor(x * D.SR); F("house/door_1");
  const m = D.cut(files["house/door_1"], 0.2, 0.2 + n + x), o = m.slice(0, N);
  for (let i = 0; i < X; i++) { const k = i / X; o[i] = o[i] * k + m[N + i] * (1 - k); }
  const v = level("creak_loop", voice(o).slice(0, N)); D.save(`${OUT}/creak_loop.wav`, v, null); console.log(D.info("creak_loop", v)); }

// ---- licence rows: audio/limb/*, everything else in the table kept ----
const rows = fs.readdirSync(OUT).filter(f => f.endsWith(".wav")).sort().map(f => { const ph = f.replace(/\.wav$/, "").replace(/_\d$/, "");
  const links = new Map(), thanks = new Set();
  for (const k of used[ph]) { for (const part of cells[k].split("; ")) { const m = part.match(/ by ([^ ;]+)$/); links.set(part, 1); if (m) thanks.add(m[1]); } }
  return `| audio/limb/${f} | ${[...links.keys()].join("; ")} | CC0 1.0 | none needed (thanks: ${[...thanks].join(", ")}) |`; });
const out = raw.split("\n").filter(l => !l.startsWith("| audio/limb/")).join("\n").replace(/\n*$/, "\n");
fs.writeFileSync(docPath, out + rows.join("\n") + "\n");
console.log(rows.length, "limb rows");
