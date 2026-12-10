// Builds audio/limb/: the creature's limb sounds for the disguise folds (it moves one limb at a
// time, jointed like an insect or a marionette): joint creaks, knuckle pops, chitin skitters, wood
// creaks and wood settling. The skitters are cut from CC0 insect recordings (node fetch.mjs
// first); the rest is re-cut from recordings already in the project. Nothing is synthesized.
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
const TARGET = {joint: -19, pop: -16, skitter: -21, wood: -19, settle: -23};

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

// ---- joint: a jointed limb taking weight, a short dry creak with a little give at the end ----
cur = "joint";
shot("joint", 1, D.mix(0.6, [[L("creature/creak_1", 0, 0.42, -3, 0, 0.01, 0.1), 0], [L("creature/pop_1", 0, 0.1, -3, -12), 0.34]]));
shot("joint", 2, D.mix(0.7, [[L("creature/creak_2", 0, 0.49, -2, 0, 0.01, 0.1), 0], [L("creature/creak_1", 0.05, 0.3, 2, -9, 0.01, 0.08), 0.3]]));
shot("joint", 3, D.hp(L("creature/creak_4", 0.0, 0.55, -2, 0, 0.005, 0.1), 200));
shot("joint", 4, D.mix(0.8, [[L("creature/creak_4", 0.6, 1.2, 1, 0, 0.01, 0.12), 0], [L("creature/cracks_2", 0.0, 0.1, -3, -10), 0.52]]));
shot("joint", 5, D.mix(0.55, [[L("creature/creak_2", 0.1, 0.45, 1, 0, 0.005, 0.08), 0], [L("creature/creak_2", 0.0, 0.3, -4, -6, 0.005, 0.08), 0.04]]));

// ---- pop: a knuckle or a joint seating, one hard click with the wet crack behind it ----
cur = "pop";
shot("pop", 1, D.mix(0.3, [[L("creature/pop_1", 0, 0.11, 0, 0, 0.001, 0.03), 0], [L("creature/cracks_1", 0.0, 0.1, -3, -8, 0.001, 0.04), 0.012]]));
shot("pop", 2, D.mix(0.3, [[L("creature/pop_1", 0, 0.11, -3, 0, 0.001, 0.03), 0], [L("creature/cracks_2", 0.0, 0.12, -4, -6, 0.001, 0.04), 0.01]]));
shot("pop", 3, D.mix(0.35, [[L("creature/cracks_3", 0.03, 0.2, -2, 0, 0.001, 0.05), 0], [L("creature/pop_1", 0, 0.11, -5, -8, 0.001, 0.03), 0.09]]));
shot("pop", 4, D.mix(0.4, [[L("creature/pop_1", 0, 0.11, 2, -2, 0.001, 0.03), 0], [L("creature/cracks_1", 0.1, 0.22, -2, -5, 0.001, 0.04), 0.11], [L("creature/pop_1", 0, 0.11, -4, -6, 0.001, 0.03), 0.2]]));

// ---- skitter: real insect feet (CC0, see sources.tsv; node fetch.mjs first), a short
// burst that swells as it goes and stops dead ----
cur = "skitter";
for (const l of fs.readFileSync(new URL("sources.tsv", import.meta.url), "utf8").trim().split(/\r?\n/)) {
  const [id, url, , title] = l.split("\t"), m = title.match(/^Freesound - (.*) by (.*)$/);
  if (m) cells["raw/" + id] = `[${m[1]}](${url}) by ${m[2]}`; }
async function R(id) { (used[cur] ??= new Set()).add("raw/" + id); return files[id] ??= D.hp(await D.load(fileURLToPath(new URL(`raw/${id}.mp3`, import.meta.url))), 700); }
// `at` seconds into recording `id`, `n` seconds long
async function burst(id, at, n, semis = 0) { let c = D.cut(await R(id), at, at + n); if (semis) c = D.pitch(c, semis);
  c = D.norm(D.fade(c, 0.004, 0.008), 0); return c.map((v, i) => v * (0.55 + 0.45 * i / c.length)); }
shot("skitter", 1, await burst(828623, 15.3, 0.55));
shot("skitter", 2, await burst(828623, 13.3, 0.45, 2));
shot("skitter", 3, await burst(767054, 6.5, 0.6));
shot("skitter", 4, await burst(828623, 10.9, 0.4, -2));
shot("skitter", 5, D.mix(0.55, [[await burst(828623, 3.4, 0.5), 0], [await burst(380769, 29.0, 0.5, -3), 0.03, -8]]));

// ---- wood: the long wooden creak of a limb, a heavy door's groan and the chair's strain, taken down ----
cur = "wood";
shot("wood", 1, D.lp(L("house/door_1", 0.3, 1.2, -3, 0, 0.06, 0.2), 3500));
shot("wood", 2, D.lp(L("creature/creak_3", 0.0, 1.0, -3, 0, 0.05, 0.2), 3000));
shot("wood", 3, D.lp(D.mix(1.2, [[L("house/door_1", 1.4, 2.3, -2, 0, 0.08, 0.25), 0], [L("creature/creak_4", 0.1, 0.9, -5, -9, 0.05, 0.2), 0.15]]), 3200));
shot("wood", 4, D.lp(L("creature/creak_3", 0.45, 1.3, -5, 0, 0.05, 0.25), 2600));

// ---- settle: wood letting go of the weight, a short groan and a tick ----
cur = "settle";
shot("settle", 1, D.lp(L("ambience/settle_2", 0, 0.54, -3, 0, 0.01, 0.15), 2800));
shot("settle", 2, D.lp(D.mix(0.8, [[L("ambience/settle_4", 0, 0.56, -2, 0, 0.01, 0.15), 0], [L("hands/bump_2", 0, 0.18, 2, -14), 0.32]]), 2800));
shot("settle", 3, D.lp(L("ambience/settle_3", 0, 0.43, -4, 0, 0.01, 0.12), 3000));

// ---- licence rows: audio/limb/*, everything else in the table kept ----
const rows = fs.readdirSync(OUT).filter(f => f.endsWith(".wav")).sort().map(f => { const ph = f.replace(/_\d\.wav$/, "");
  const links = new Map(), thanks = new Set();
  for (const k of used[ph]) { for (const part of cells[k].split("; ")) { const m = part.match(/ by ([^ ;]+)$/); links.set(part, 1); if (m) thanks.add(m[1]); } }
  return `| audio/limb/${f} | ${[...links.keys()].join("; ")} | CC0 1.0 | none needed (thanks: ${[...thanks].join(", ")}) |`; });
const out = raw.split("\n").filter(l => !l.startsWith("| audio/limb/")).join("\n").replace(/\n*$/, "\n");
fs.writeFileSync(docPath, out + rows.join("\n") + "\n");
console.log(rows.length, "limb rows");
