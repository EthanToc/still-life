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

// ================= player =================================================
const P = root + "/audio/player", A = root + "/audio/ambience";
fs.mkdirSync(P, {recursive: true}); fs.mkdirSync(A, {recursive: true});
// a seamless loop of exactly n seconds from a continuous source (end crossfaded into the start)
async function loopOf(id, at, n, x = 1.0, f = s => s) {
  (used[cur] ??= new Set()).add(id); const m = f(D.cut(await src(id), at, at + n + x)); const o = m.slice(0, Math.floor(n * D.SR)), xs = Math.floor(x * D.SR);
  for (let i = 0; i < xs; i++) { const k = i / xs; o[i] = o[i] * k + m[Math.floor(n * D.SR) + i] * (1 - k); }
  return D.norm(o, 0);
}
const surfaces = {
  wood: [582202, [[1.58, 1.69], [2.69, 2.77], [3.74, 3.84], [4.83, 4.92], [5.95, 6.04]]],
  grass: [521587, [[0.1, 0.33], [0.8, 0.98], [2.28, 2.34], [3.06, 3.22]]],
  dirt: [813621, [[0.03, 0.21], [0.72, 0.95], [1.46, 1.77], [2.24, 2.45]]],
  mud: [548384, [[1.01, 1.16], [2.11, 2.25], [3.08, 3.35], [4.24, 4.44]]]};
for (const [surf, [id, ev]] of Object.entries(surfaces)) { begin("player/step_" + surf);
  for (const [i, [a, b]] of ev.entries()) { const st = await L(id, a - 0.02, b + 0.2, 0, 0, 0.002, 0.08); const lay = [[st, 0]];
    if (surf === "wood" && i % 2 === 0) { const c = [[0.21, 0.66], [4.15, 4.51], [4.73, 5.2]][i / 2]; lay.push([await L(477959, c[0], c[1], -1, -12, 0.01, 0.1), 0.02]); }
    if (surf === "mud") { const q = [[0.09, 0.6], [0.76, 1.39], [2.76, 3.21], [3.44, 4.17]][i]; lay.push([await L(840086, q[0], q[1], 0, -6, 0.005, 0.1), 0.01]); }
    out(P, "step_" + surf + "_" + (i + 1), D.mix(len(st) + 0.4, lay)); } }
begin("player/crawl");
for (const [i, [a, b]] of [[0.85, 1.4], [3.73, 4.3], [4.43, 5.0]].entries()) out(P, "crawl_" + (i + 1), await L(389794, a, b, -1, 0, 0.01, 0.08));
begin("player/breath");
{ const ins = [[554906, 0.09, 0.69], [554307, 1.13, 1.45], [456037, 1.97, 2.6]], outs = [[554906, 1.08, 1.58], [554307, 1.64, 2.39], [456037, 4.91, 5.72]];
  for (let i = 0; i < 3; i++) { out(P, "breath_in_" + (i + 1), await L(ins[i][0], ins[i][1], ins[i][2], 0, 0, 0.03, 0.08)); out(P, "breath_out_" + (i + 1), await L(outs[i][0], outs[i][1], outs[i][2], 0, 0, 0.03, 0.1)); } }
begin("player/gasp");
{ out(P, "gasp_1", await L(389996, 1.08, 1.95, 0, 0, 0.005, 0.1)); out(P, "gasp_2", await L(389996, 1.08, 1.95, -1.5, 0, 0.005, 0.1)); }
begin("player/heart");
out(P, "heart_1", D.lp(await L(22440, 0, 0.6, -1, 0, 0.002, 0.08), 500));
begin("player/click");
{ out(P, "click_1", await L(502506, 0, 0.13, 0, 0, 0.001, 0.02)); out(P, "click_2", await L(187335, 0.04, 0.16, 0, 0, 0.001, 0.03)); }
begin("player/flare");
{ const c = await L(456988, 0, 1.15, 0), z = await L(136542, 0, 0.75, -2, -3); out(P, "flare_1", D.mix(1.2, [[c, 0], [z, 0.02]])); }
begin("player/fizz");
{ out(P, "fizz_1", await L(871465, 3.0, 3.6, 0, 0, 0.01, 0.1)); out(P, "fizz_2", await L(871465, 11.0, 11.5, 0, 0, 0.01, 0.1)); }

// ================= lures: loops at the synth loop lengths ====================
begin("house/radio"); D.save(H + "/radio.wav", await loopOf(684896, 0.5, 4.0, 1.0), -1);
begin("house/kettle"); D.save(H + "/kettle.wav", await loopOf(515154, 15.0, 2.0, 0.5), -1);
begin("house/alarm"); D.save(H + "/alarm.wav", await loopOf(743963, 5.0, 1.0, 0.25), -1);
begin("house/dial"); D.save(H + "/dial.wav", await loopOf(80355, 1.0, 1.0, 0.25), -1);
begin("house/ring"); D.save(H + "/ring.wav", D.mix(3.0, [[await L(275163, 0.08, 1.2, 0, 0, 0.005, 0.1), 0]]), -1);

// ================= background =================================================
begin("ambience/house");
{ const f = await loopOf(753296, 2, 20, 2, s => D.lp(s, 900)), r = await loopOf(656629, 20, 20, 2), w = await loopOf(408266, 2, 20, 2, s => D.lp(s, 500));
  D.save(A + "/house.wav", D.mix(20, [[f, 0, -8], [r, 0, 0], [w, 0, -6]]), -1); }
begin("ambience/farm");
{ const c = await loopOf(574431, 10, 20, 2), w = await loopOf(408266, 2, 20, 2, s => D.lp(s, 3000));
  D.save(A + "/farm.wav", D.mix(20, [[c, 0, -4], [w, 0, 0]]), -1); }
begin("ambience/rain"); D.save(A + "/rain.wav", await loopOf(200272, 10, 20, 2), -1);
begin("ambience/rain_in"); D.save(A + "/rain_in.wav", await loopOf(243781, 10, 20, 2, s => D.lp(s, 2500)), -1);
begin("ambience/settle");
{ out(A, "settle_1", await L(590169, 0.08, 1.04, -2, 0, 0.01, 0.1)); for (const [i, [a, b]] of [[0.21, 0.66], [4.15, 4.51], [4.73, 5.2]].entries()) out(A, "settle_" + (i + 2), await L(477959, a, b, -3, 0, 0.01, 0.1)); }
begin("ambience/pipes");
{ for (const [i, a] of [4.8, 6.68].entries()) { const h = D.lp(await L(530216, a, a + 0.6, -12, 0, 0.002, 0.3), 1200); out(A, "pipes_" + (i + 1), D.mix(1.2, [[h, 0], [h, 0.27, -5], [h, 0.6, -10]])); } }
begin("ambience/tap");
{ const t = [[3.36, 3.5], [4.18, 4.3], [5.05, 5.2]]; for (let v = 0; v < 2; v++) { const L3 = []; for (let k = 0; k < 3; k++) { const [a, b] = t[(k + v) % 3]; L3.push([D.lp(await L(339002, a, b, -5, -k * 2, 0.001, 0.05), 3000), k * (0.32 + v * 0.15)]); }
  out(A, "tap_" + (v + 1), D.mix(1.4, L3)); } }
begin("ambience/dog");
for (const [i, [a, b]] of [[2.66, 3.08], [5.43, 6.02], [13.31, 14.16]].entries()) out(A, "dog_" + (i + 1), D.lp(await L(820267, a, b + 0.3, 0, 0, 0.01, 0.2), 3000));
begin("ambience/owl");
{ out(A, "owl_1", await L(157870, 0, 3.0, 0, 0, 0.05, 0.3)); out(A, "owl_2", await L(157870, 3.0, 6.0, -1, 0, 0.05, 0.3)); }
begin("ambience/tin");
{ out(A, "tin_1", await L(61313, 0.03, 1.2, -2, 0, 0.005, 0.2)); out(A, "tin_2", await L(61313, 2.3, 3.8, -2, 0, 0.005, 0.2)); }
begin("ambience/thunder");
{ out(A, "thunder_1", await L(238743, 10.0, 14.5, 0, 0, 0.3, 1.0)); out(A, "thunder_2", await L(478073, 7.7, 12.2, -2, 0, 0.3, 1.0)); }

fs.writeFileSync("raw/used.json", JSON.stringify(Object.fromEntries(Object.entries(used).map(([k, v]) => [k, [...v]])), null, 1));
