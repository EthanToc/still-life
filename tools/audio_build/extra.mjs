// The recordings that replaced the last synthesised sounds (chase stingers,
// breaths, the truck, the generator, lamps, the jackdaw, breaking glass), each
// at the loudness of the synth it replaces. Adds its own rows to
// docs/audio_sources.md.
// usage: node extra.mjs <project root>   (after node fetch.mjs)
import * as D from "./dsp.mjs";
import fs from "node:fs";
const root = process.argv[2];
const used = [];
let ids = new Set();
const cache = {};
const src = async id => { ids.add(id); return cache[id] ??= await D.load(`raw/${id}.mp3`); };
// a cut [a, b] seconds, pitched by `semis`
async function seg(id, a, b, semis = 0, fin = 0.004, fout = 0.04) {
  let s = D.cut(await src(id), a, b); if (semis) s = D.pitch(s, semis);
  return D.norm(D.fade(s, fin, fout), 0);
}
// a seamless loop of n seconds starting at `at` (the end crossfaded into the start)
async function loop(id, at, n, x) {
  const m = D.cut(await src(id), at, at + n + x), N = Math.floor(n * D.SR), X = Math.floor(x * D.SR), o = m.slice(0, N);
  for (let i = 0; i < X; i++) { const k = i / X; o[i] = o[i] * k + (m[N + i] ?? 0) * (1 - k); }
  return o;
}
const loud = s => { const e = D.env(s), mx = Math.max(...e), act = e.filter(v => v > mx * 0.03); return Math.sqrt(act.reduce((a, v) => a + v * v, 0) / act.length); };
function out(path, s, db) {
  const k = Math.pow(10, db / 20) / loud(s); s = s.map(v => v * k);
  const pk = D.peak(s); if (pk > 0.97) s = s.map(v => Math.tanh(v / pk * 1.4) / Math.tanh(1.4) * 0.97);
  fs.mkdirSync(`${root}/audio/${path.split("/")[0]}`, {recursive: true});
  D.save(`${root}/audio/${path}.wav`, s, null);
  used.push([`audio/${path}.wav`, [...ids]]); ids = new Set();
  console.log(path, (s.length / D.SR).toFixed(2), "s at", db);
}
const trimmed = async (id, semis = 0) => D.fade(D.trim(D.norm(D.pitch(await src(id), semis), 0), -40, 0.005), 0.002, 0.03);

// lamps, the fuse box, the gate and the chase
out("house/switch_1", await trimmed(348224), -19.6);
out("house/fuse_1", await trimmed(512471), -18.5);
out("house/hum", await loop(383657, 3, 4, 0.5), -12);
out("house/drone", await loop(865550, 20, 20, 3), -21.3);
out("creature/dread", await loop(865550, 60, 20, 3), -11);
out("creature/bowed", await loop(436678, 20, 16, 2), -26.2);
// the truck and the generator
out("truck/crank", await loop(203162, 13.6, 1.4, 0.1), -15.7);
out("truck/run", await loop(438085, 20, 6, 0.5), -15.9);
out("truck/horn", await loop(615566, 0.12, 0.34, 0.05), -13.7);
out("house/generator", await loop(182329, 1, 4, 0.4), -15.1);
// chase voice and stingers
out("creature/pop_1", await trimmed(477640), -19);
out("creature/exhale_1", await seg(710369, 3.9, 4.75, -5, 0.05, 0.15), -25);
out("creature/held_1", await seg(147078, 0.4, 1.1, -4, 0.04, 0.12), -25.4);
out("creature/rev_short_1", await seg(877966, 1.95, 2.23, 0, 0.02, 0.01), -16.7);
out("creature/rev_long_1", await seg(877966, 1.63, 2.23, 0, 0.05, 0.01), -19.7);
out("creature/sub_1", await trimmed(59538), -9);
{ const a = await seg(528076, 0, 0.95, 0, 0.002, 0.2), b = await seg(528076, 0, 0.95, 1, 0.002, 0.2), c = await seg(528076, 0, 0.95, -6, 0.002, 0.3);
  out("creature/cluster_1", D.mix(1.4, [[a, 0], [b, 0.02], [c, 0, -3]]), -10.1); }
{ const a = await seg(528076, 0, 0.95, -12, 0.002, 0.3), b = await seg(528076, 0, 0.95, -11, 0.002, 0.3);
  out("creature/cluster_low_1", D.mix(1.6, [[a, 0], [b, 0.03]]), -10.2); }
out("creature/whisper_1", await seg(234044, 0.8, 1.9, -2, 0.05, 0.2), -20.4);
out("creature/rasp_in_1", await seg(788055, 0.8, 1.6, -3, 0.05, 0.15), -15.1);
out("creature/rasp_out_1", await seg(788055, 2.9, 3.85, -3, 0.05, 0.2), -14.5);
out("creature/jaw_1", await trimmed(691908, -4), -17.9);
// the jackdaw and breaking glass
out("hands/caw_1", await trimmed(361470), -12.1);
out("hands/caw_2", await trimmed(860982), -12.1);
out("hands/caw_3", await trimmed(509103), -12.1);
{ const a = await trimmed(509103, 4), b = await trimmed(860982, 5), c = await trimmed(361470, 6);
  out("hands/screech_1", D.mix(1.8, [[a, 0], [b, 0.28], [c, 0.55], [a, 0.85, -3], [b, 1.2, -6]]), -12.9); }
out("hands/shatter_1", await trimmed(221528), -18);

const meta = Object.fromEntries(fs.readFileSync("sources.tsv", "utf8").trim().split("\n").map(l => { const [id, url, , t] = l.split("\t"); const m = (t ?? "").match(/^Freesound - (.*) by ([^ ]+)$/); return [id, m ? {url, title: m[1].replace(/\|/g, "/").replace(/&#x27;/g, "'"), user: m[2]} : null]; }));
let doc = fs.readFileSync(`${root}/docs/audio_sources.md`, "utf8").replace(/\r\n/g, "\n").trimEnd().split("\n").filter(l => !used.some(([f]) => l.startsWith(`| ${f} |`)));
for (const [f, from] of used)
  doc.push(`| ${f} | ${from.map(i => `[${meta[i].title}](${meta[i].url}) by ${meta[i].user}`).join("; ")} | CC0 1.0 | none needed (thanks: ${[...new Set(from.map(i => meta[i].user))].join(", ")}) |`);
fs.writeFileSync(`${root}/docs/audio_sources.md`, doc.join("\n") + "\n");
