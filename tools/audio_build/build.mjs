// Builds every recorded layer for Still Life from licence-checked CC0 sources.
// usage: node build.mjs <project root>   (after node fetch.mjs; then node levels.mjs, node doc.mjs)
import * as D from "./dsp.mjs";
import fs from "node:fs";
const root = process.argv[2];
const C = `${root}/audio/creature`, H = `${root}/audio/house`;
fs.mkdirSync(C, {recursive: true}); fs.mkdirSync(H, {recursive: true});
const cache = {}, used = {};
async function src(id) { return cache[id] ??= await D.load(`raw/${id}.mp3`); }
// a cut from a source: [a,b] seconds, semitones, dB, fades
async function seg(id, a, b, semis = 0, db = 0, fin = 0.004, fout = 0.04, out) {
  (used[out] ??= new Set()).add(id);
  let s = D.cut(await src(id), a, b); if (semis) s = D.pitch(s, semis); s = D.fade(s, fin, fout);
  return D.gain(D.norm(s, 0), db);
}
let cur = "";
async function L(id, a, b, semis, db, fin, fout) { return seg(id, a, b, semis, db, fin, fout, cur); }
function out(dir, name, s, db = -1) { const f = `${dir}/${name}.wav`; D.save(f, D.trim(s, -50, 0.005), db); console.log(D.info(name, D.trim(s, -50, 0.005))); }
const len = s => s.length / D.SR;
function begin(n) { cur = n; }

// ---------- creature: growl (its voice when it drops the act) -----------
begin("growl");
{ const a = await L(449820, 0.31, 2.6, -3), b = D.lp(await L(844096, 1.75, 4.0, -2, -10), 3000), t = D.hp(await L(630030, 0.07, 0.6, 0, -8), 40);
  out(C, "growl_1", D.drive(D.mix(2.6, [[a, 0], [b, 0.05], [t, 0]]), 1.5)); }
{ const a = await L(188949, 0.19, 2.8, -3), w = await L(260640, 0.05, 2.43, -14, -12), t = D.hp(await L(630030, 0.07, 0.6, 0, -8), 40);
  out(C, "growl_2", D.drive(D.mix(2.7, [[a, 0], [w, 0.1], [t, 0]]), 1.5)); }
{ const a = await L(467461, 2.94, 4.5, -2), w = await L(435896, 3.37, 4.9, -3, -14);
  out(C, "growl_3", D.mix(1.7, [[a, 0], [w, 0]])); }

// ---------- creature: call (the hunt groan, a pitched-down animal scream) ---
begin("call");
{ const sq = await L(260640, 0.05, 2.43, -9), r = await L(320345, 2.98, 5.18, -3, -4), g = await L(449820, 0.31, 2.8, -4, -6), t = D.hp(await L(630030, 0.07, 0.6, 0, -6), 40);
  out(C, "call_1", D.drive(D.mix(3.0, [[sq, 0.05], [r, 0.15], [g, 0], [t, 0]]), 1.8)); }
{ const f = await L(634005, 5.56, 7.19, -10), g = await L(188949, 0.19, 2.2, -4, -5), t = D.hp(await L(630030, 0.07, 0.6, 0, -6), 40);
  out(C, "call_2", D.drive(D.mix(2.6, [[f, 0.05], [g, 0], [t, 0]]), 1.8)); }

// ---------- creature: shriek (it has seen you) ---------------------------
begin("shriek");
for (const [i, [a, b]] of [[5.56, 6.29], [6.56, 7.19], [11.3, 11.88]].entries()) {
  const f = await L(634005, a, b, 1), p = await L(344972, 3.12, 3.12 + (b - a), 3, -6), s = await L(169811, 0.35, 0.35 + (b - a), 4, -8);
  out(C, `shriek_${i + 1}`, D.drive(D.hp(D.mix(b - a + 0.05, [[f, 0], [p, 0.01], [s, 0.02]]), 500), 1.6));
}

// ---------- grab: the shriek at your face (shrill, ear-piercing) ----------
begin("grab");
{ const s = await L(169810, 0.35, 1.3, 3), f = await L(634005, 12.41, 13.04, 3, -2), p = await L(260640, 0.05, 1.0, 5, -4);
  out(C, "grab_1", D.drive(D.hp(D.mix(1.0, [[s, 0], [f, 0.02], [p, 0]]), 900), 2.5)); }
{ const s = await L(208893, 1.2, 2.04, 3), f = await L(634005, 14.36, 14.89, 3, -2), p = await L(344972, 4.52, 5.4, 4, -4);
  out(C, "grab_2", D.drive(D.hp(D.mix(0.9, [[s, 0], [f, 0.02], [p, 0]]), 900), 2.5)); }

// ---------- grab layers: bone cracks, skin tear, scream, thump -------------
begin("cracks");
{ const bits = [[621977, 0.0, 0.1], [621977, 0.21, 0.28], [621977, 0.48, 0.55], [621977, 0.8, 0.94], [621977, 0.99, 1.12],
    [574752, 0.6, 0.72], [574752, 1.24, 1.36], [574752, 5.51, 5.62], [574752, 7.04, 7.16], [147993, 0.2, 0.34], [574752, 2.5, 2.62]];
  for (let v = 0; v < 3; v++) {
    const L2 = []; for (let k = 0; k < 7; k++) { const [id, a, b] = bits[(k * 3 + v * 5) % bits.length]; L2.push([await L(id, a, b, -2 - v, -2 - (k % 3) * 2, 0.001, 0.02), (k * 0.055 + ((k * 7 + v * 3) % 5) * 0.012)]); }
    out(C, `cracks_${v + 1}`, D.mix(0.6, L2)); } }
begin("tear");
{ const r = await L(530919, 0, 0.65, -2), w = await L(30931, 0, 0.6, -3, -4);
  out(C, "tear_1", D.mix(0.7, [[r, 0], [w, 0.02]])); }
{ const r = await L(530919, 0.7, 1.4, -3), w = await L(30931, 0.2, 0.85, -1, -5);
  out(C, "tear_2", D.mix(0.75, [[r, 0], [w, 0.0]])); }
begin("scream");
{ const s = await L(208893, 1.2, 2.04, -5), p = await L(344972, 4.52, 5.4, -6, -6);
  out(C, "scream_1", D.drive(D.mix(0.95, [[s, 0], [p, 0.02]]), 2)); }
{ const s = await L(169810, 2.4, 3.58, -5), p = await L(260640, 3.85, 4.35, -6, -7);
  out(C, "scream_2", D.drive(D.mix(1.2, [[s, 0], [p, 0.05]]), 2)); }

// ---------- its breathing, snuffles, throat clicks, hiss ------------------
begin("breath");
{ const ev = [[0.75, 1.61], [1.75, 2.9], [2.9, 4.27], [4.82, 5.51]];
  for (const [i, [a, b]] of ev.entries()) out(C, `breath_${i + 1}`, D.lp(await L(844096, a, b, -3, 0, 0.02, 0.08), 4000)); }
begin("snuffle");
{ out(C, "snuffle_1", await L(547563, 0.23, 2.06, -4, 0, 0.01, 0.06)); out(C, "snuffle_2", await L(547563, 2.74, 4.26, -5, 0, 0.01, 0.06)); }
begin("click");
{ const ev = [[1.25, 1.4], [5.92, 6.05], [9.59, 9.78]]; for (const [i, [a, b]] of ev.entries()) out(C, `click_${i + 1}`, await L(688417, a, b, -2, 0, 0.001, 0.02)); }
begin("hiss");
{ const a = await L(485952, 0, 0.67, -5), b = await L(844096, 1.75, 2.5, -3, -10); out(C, "hiss_1", D.mix(0.8, [[a, 0], [b, 0]]));
  const c = await L(146963, 0.03, 1.2, -4), d = await L(844096, 2.9, 4.0, -4, -10); out(C, "hiss_2", D.mix(1.25, [[c, 0], [d, 0]])); }

// ---------- feet: quiet prowl, loud run -------------------------------------
begin("step");
{ const ev = [[0.79, 0.93], [1.5, 1.6], [2.24, 2.32], [4.3, 4.38], [5.72, 5.85]]; const wet = await L(435896, 3.37, 3.6, -2, -16, 0.002, 0.05);
  for (let i = 0; i < 4; i++) { const [a, b] = ev[i]; const s = await L(369641, a - 0.02, b + 0.18, -3, 0, 0.002, 0.08);
    const lay = [[s, 0], [wet, 0.01]]; if (i % 2) lay.push([await L(656038, 0.42, 0.8, -3, -14, 0.01, 0.1), 0.03]);
    out(C, `step_${i + 1}`, D.mix(len(s) + 0.1, lay)); } }
begin("run");
{ const ev = [[735343, 3.79, 4.14], [735343, 4.41, 4.84], [523273, 6.85, 7.2], [523273, 7.97, 8.3]];
  for (const [i, [id, a, b]] of ev.entries()) { const s = await L(id, a - 0.01, b + 0.1, -3); const t = D.lp(await L(630030, 0.07, 0.5, 1, -9), 200);
    out(C, `run_${i + 1}`, D.mix(len(s) + 0.1, [[s, 0], [t, 0]])); } }

// ---------- hands: scrape along walls, nails on wood -----------------------
begin("drag");
{ const h = await L(446727, 0.05, 0.78, -2), n = await L(521697, 0.83, 1.5, -3, -7); out(C, "drag_1", D.mix(0.8, [[h, 0], [n, 0.05]]));
  const n2 = await L(521697, 6.03, 6.7, -2), h2 = await L(446727, 0.1, 0.7, -4, -4); out(C, "drag_2", D.mix(0.75, [[n2, 0], [h2, 0.02]])); }
begin("nails");
{ const ev = [[830466, 0.53, 1.06], [830466, 3.4, 3.92], [830466, 4.93, 5.69], [786915, 1.85, 2.58]];
  for (const [i, [id, a, b]] of ev.entries()) out(C, `nails_${i + 1}`, await L(id, a, b, -2, 0, 0.01, 0.06)); }

// ---------- props it hides in: creaks, settling -----------------------------
begin("creak");
{ const ev = [[276473, 0.76, 1.11, -3], [276473, 4.76, 5.17, -3], [455324, 0.02, 1.2, -2], [683416, 0.28, 1.56, -1]];
  for (const [i, [id, a, b, p]] of ev.entries()) out(C, `creak_${i + 1}`, await L(id, a, b, p, 0, 0.01, 0.08)); }
begin("shift");
{ const ev = [[0.08, 0.75], [3.39, 4.1], [8.03, 8.7]];
  for (const [i, [a, b]] of ev.entries()) { const r = await L(435830, a, b, -4, 0, 0.05, 0.1), c = await L(276473, 1.71, 1.95, -4, -9), t = D.hp(await L(630030, 0.07, 0.5, 0, -8), 40);
    out(C, `shift_${i + 1}`, D.mix(0.95, [[r, 0], [c, 0.25], [t, b - a - 0.05]])); } }

// ---------- house ----------------------------------------------------------
begin("cloth");
{ const ev = [[0.12, 0.47], [0.66, 1.13], [1.45, 1.94]]; for (const [i, [a, b]] of ev.entries()) out(H, `cloth_${i + 1}`, await L(435290, a, b, 0, 0, 0.01, 0.06)); }
begin("door");
{ out(H, "door_1", await L(455324, 0.02, 3.32, 0, 0, 0.01, 0.15)); out(H, "door_2", await L(125957, 1.25, 1.97, -1, 0, 0.01, 0.1)); }
begin("bang");
{ out(H, "bang_1", await L(571797, 0.95, 2.2, -1, 0, 0.002, 0.3)); out(H, "bang_2", await L(462665, 2.33, 3.6, -1, 0, 0.002, 0.3)); out(H, "bang_3", await L(406635, 0.45, 1.5, -2, 0, 0.002, 0.3)); }
// loops: exact lengths so they keep the synth's timing
begin("tick");
{ const a = await L(412751, 0.25, 0.36, 0, 0, 0.001, 0.03), b = await L(412751, 0.5, 0.6, 0, -2.5, 0.001, 0.03); D.save(`${H}/tick.wav`, D.mix(2.0, [[a, 0], [b, 1.0]]), -1); console.log("tick loop 2.0s"); }
begin("knock");
{ const k = [[0.3, 0.45], [0.53, 0.66], [0.76, 0.92]]; const L3 = []; for (const [i, [a, b]] of k.entries()) L3.push([await L(494569, a, b, -1, 0, 0.001, 0.05), i * 0.35]);
  D.save(`${H}/knock.wav`, D.mix(3.0, L3), -1); console.log("knock loop 3.0s"); }
begin("ambience");
{ // 16 s room tone with wind behind it; end crossfaded into its start so it loops seamlessly
  const N = 16, X = 2; const rt = D.cut(await src(656629), 6, 6 + N + X), wd = D.lp(D.cut(await src(623604), 2, 2 + N + X), 1800);
  (used.ambience ??= new Set()).add(656629).add(623604);
  const m = D.mix(N + X, [[D.norm(rt, 0), 0, 0], [D.norm(wd, 0), 0, -6]]); const o = m.slice(0, N * D.SR), xs = X * D.SR;
  for (let i = 0; i < xs; i++) { const k = i / xs; o[i] = o[i] * k + m[N * D.SR + i] * (1 - k); }
  D.save(`${H}/ambience.wav`, o, -6); console.log("ambience loop 16s"); }

fs.writeFileSync("raw/used.json", JSON.stringify(Object.fromEntries(Object.entries(used).map(([k, v]) => [k, [...v]])), null, 1));
