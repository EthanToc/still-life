// Builds audio/sting/: the horror stingers for sighting the creature. Nothing is synthesized: every
// layer is cut, pitched, filtered and layered from recordings already in the project (CC0 Freesound).
// usage: node sting.mjs <project root>   (writes audio/sting/<kind>_<n>.wav and their rows in docs/audio_sources.md)
// Kinds (scripts/stinger.gd): first (the first time you ever see it: a swell into a hit), catch
// (caught mid-move: short, sharp), sight (a later sighting: a low quiet swell), tell (it gives itself away).
// Never touches other rows of the table (same pattern as limbs.mjs).
import * as D from "./dsp.mjs";
import fs from "node:fs";
const root = process.argv[2], A = `${root}/audio`, OUT = `${A}/sting`;
fs.mkdirSync(OUT, {recursive: true});
function readWav(p) { const b = fs.readFileSync(p); let o = 12, fmt, data;
  while (o < b.length) { const id = b.toString("ascii", o, o + 4), n = b.readUInt32LE(o + 4); if (id === "fmt ") fmt = {ch: b.readUInt16LE(o + 10), sr: b.readUInt32LE(o + 12)}; if (id === "data") data = b.subarray(o + 8, o + 8 + n); o += 8 + n + (n & 1); }
  const n = data.length / 2 / fmt.ch, s = new Float32Array(n); for (let i = 0; i < n; i++) s[i] = data.readInt16LE(i * fmt.ch * 2) / 32768; return fmt.sr === D.SR ? s : D.resample(s, fmt.sr / D.SR); }
const loudDb = s => { const e = D.env(s), mx = Math.max(...e), act = e.filter(v => v > mx * 0.03); return 20 * Math.log10(Math.sqrt(act.reduce((a, v) => a + v * v, 0) / act.length)); };

const docPath = `${root}/docs/audio_sources.md`;
const raw = fs.readFileSync(docPath, "utf8").replace(/\r/g, "");
const cells = {};
for (const l of raw.split("\n")) { const m = l.match(/^\| (audio\/[^ ]+\.wav) \| (.*) \| CC0 1\.0 \| /); if (m) cells[m[1]] = m[2]; }
const used = {}; let cur = "";
const files = {};
function F(name) { const k = `audio/${name}.wav`; if (!cells[k]) throw new Error("no licence row for " + k); (used[cur] ??= new Set()).add(k); return files[name] ??= readWav(`${A}/${name}.wav`); }
// a cut [a,b] s, pitched by semis, low-passed at lpf, peak-normalised so layers mix by their dB
function L(name, a, b, semis = 0, lpf = 0, fin = 0.003, fout = 0.03, rev = false) {
  let s = D.cut(F(name), a, b); if (semis) s = D.pitch(s, semis); if (lpf) s = D.lp(s, lpf);
  if (rev) s = D.reverse(s);
  return D.norm(D.fade(s, fin, fout), 0);
}
// the same material swelling in over `up` seconds
const swell = (s, up) => { const n = Math.floor(up * D.SR), o = Float32Array.from(s); for (let i = 0; i < o.length; i++) o[i] *= Math.pow(Math.min(1, i / n), 2); return o; };
// quiet-to-loud target, dB RMS over the active part; the hit is what's measured, so swells sit under it
const TARGET = {first: -17, catch: -16, sight: -27, tell: -26};
function level(kind, s) { const k = Math.pow(10, (TARGET[kind] - loudDb(s)) / 20); s = s.map(v => v * k); const pk = D.peak(s);
  return pk > 0.97 ? s.map(v => Math.tanh(v / pk * 1.4) / Math.tanh(1.4) * 0.97) : s; }
function save(kind, n, s) { cur = kind; s = level(kind, s); D.save(`${OUT}/${kind}_${n}.wav`, s, null); console.log(D.info(`${kind}_${n}`, s)); }

// FIRST: the room holds its breath, the dread bed and a reversed breath swell for ~2 s, then
// the hit (sub thump + dissonant cluster + a bone pop), and a long low tail.
for (const [n, at, semi] of [[1, 2.0, -3], [2, 6.0, -5]]) {
  cur = "first";
  const bed = swell(L("creature/dread", at, at + 3.2, semi - 2, 1100, 0.01, 0.05), 2.0);
  const air = swell(L("creature/breath_" + (n + 1), 0, 1.0, -6, 900, 0.01, 0.05, true), 1.6);
  const sub = L("creature/sub_1", 0, 0.79, semi - 4, 700, 0.002, 0.15);
  const clu = L("creature/cluster_low_1", 0, 1.6, semi, 2600, 0.004, 0.6);
  const pop = L("creature/pop_1", 0, 0.1, -5, 3000, 0.001, 0.02);
  const tail = D.fade(L("creature/exhale_1", 0, 1.1, -7, 700, 0.05, 0.4), 0.05, 0.4);
  save("first", n, D.mix(4.6, [[bed, 0, -6], [air, 0.4, -10], [sub, 2.2, 0], [clu, 2.2, -5], [pop, 2.24, -9], [tail, 2.6, -14]]));
}
// CATCH: caught in the middle of a move. Short and dry: nothing to swell.
for (const [n, semi] of [[1, 0], [2, -3]]) {
  cur = "catch";
  const hit = L("creature/sub_1", 0, 0.7, semi - 2, 900, 0.001, 0.1);
  const clu = L("creature/cluster_1", 0, 1.0, semi, 3500, 0.002, 0.35);
  const pop = L("creature/pop_1", 0, 0.1, semi - 3, 3500, 0.001, 0.02);
  const hs = L("creature/hiss_1", 0, 0.8, semi - 5, 2500, 0.02, 0.25);
  save("catch", n, D.mix(1.5, [[hit, 0, 0], [clu, 0, -8], [pop, 0.01, -8], [hs, 0.08, -14]]));
}
// SIGHT: a later sighting. A low swell and a soft thud, easy to miss.
for (const [n, at, semi] of [[1, 9, -6], [2, 12.5, -8], [3, 4, -7]]) {
  cur = "sight";
  const bed = swell(L("creature/dread", at, at + 2.4, semi, 700, 0.01, 0.05), 1.5);
  const sub = L("creature/sub_1", 0, 0.79, semi - 4, 500, 0.004, 0.2);
  save("sight", n, D.mix(3.2, [[bed, 0, -4], [sub, 1.6, -6]]));
}
// TELL: it gives itself away under a stare. A long held note and a knuckle seating.
for (const [n, at] of [[1, 1.0], [2, 5.0]]) {
  cur = "tell";
  const note = swell(L("creature/bowed", at, at + 2.4, -5, 1300, 0.01, 0.1), 1.6);
  const pop = L("creature/pop_1", 0, 0.1, -6 - n, 2500, 0.001, 0.02);
  const hold = L("creature/held_1", 0, 0.88, -8, 1800, 0.01, 0.3);
  save("tell", n, D.mix(3.0, [[note, 0, -2], [hold, 0.5, -10], [pop, 1.7, -4]]));
}

// ---- licence rows: audio/sting/*, everything else in the table kept ----
const rows = fs.readdirSync(OUT).filter(f => f.endsWith(".wav")).sort().map(f => { const kind = f.replace(/\.wav$/, "").replace(/_\d$/, "");
  const links = new Map(), thanks = new Set();
  for (const k of used[kind]) { for (const part of cells[k].split("; ")) { const m = part.match(/ by ([^ ;]+)$/); links.set(part, 1); if (m) thanks.add(m[1]); } }
  return `| audio/sting/${f} | ${[...links.keys()].join("; ")} | CC0 1.0 | none needed (thanks: ${[...thanks].join(", ")}) |`; });
const out = raw.split("\n").filter(l => !l.startsWith("| audio/sting/")).join("\n").replace(/\n*$/, "\n");
fs.writeFileSync(docPath, out + rows.join("\n") + "\n");
console.log(rows.length, "sting rows");
