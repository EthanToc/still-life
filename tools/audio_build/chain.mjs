// Builds audio/hands/chain_cut_<n>.wav: the bolt cutters snapping a chain and the links dropping, cut and
// layered from recordings already in the project (hands latch/bump/clink/thud, all CC0), nothing synthesized.
// usage: node chain.mjs <project root>   (adds its rows to docs/audio_sources.md; leaves every other row alone)
import * as D from "./dsp.mjs";
import fs from "node:fs";
const root = process.argv[2], A = `${root}/audio`, OUT = `${A}/hands`;
function readWav(p) { const b = fs.readFileSync(p); let o = 12, fmt, data;
  while (o < b.length) { const id = b.toString("ascii", o, o + 4), n = b.readUInt32LE(o + 4); if (id === "fmt ") fmt = {ch: b.readUInt16LE(o + 10), sr: b.readUInt32LE(o + 12)}; if (id === "data") data = b.subarray(o + 8, o + 8 + n); o += 8 + n + (n & 1); }
  const n = data.length / 2 / fmt.ch, s = new Float32Array(n); for (let i = 0; i < n; i++) s[i] = data.readInt16LE(i * fmt.ch * 2) / 32768; return fmt.sr === D.SR ? s : D.resample(s, fmt.sr / D.SR); }
const loudDb = s => { const e = D.env(s), mx = Math.max(...e), act = e.filter(v => v > mx * 0.03); return 20 * Math.log10(Math.sqrt(act.reduce((a, v) => a + v * v, 0) / act.length)); };
const raw = fs.readFileSync(`${root}/docs/audio_sources.md`, "utf8"), doc = raw.replace(/\r/g, "");
const cells = {}; for (const l of doc.split("\n")) { const m = l.match(/^\| (audio\/[^ ]+\.wav) \| (.*) \| CC0 1\.0 \| /); if (m) cells[m[1]] = m[2]; }
const used = new Set();
const L = (name, semis = 0, db = 0, fin = 0.001, fout = 0.04) => { const k = `audio/${name}.wav`; if (!cells[k]) throw new Error("no licence row for " + k); used.add(k);
  let s = readWav(`${A}/${name}.wav`); if (semis) s = D.pitch(s, semis); return D.gain(D.norm(D.fade(s, fin, fout), 0), db); };
// the snap, the links sliding off and the heap landing
const take = (n, snip, snipSemis, links, thud) => {
  const lay = [[L(snip, snipSemis, 0), 0], [L("hands/bump_1", -8, -9), 0.02]];
  links.forEach(([f, semis, db, t]) => lay.push([L(f, semis, db), t]));
  lay.push([L(thud[0], thud[1], thud[2]), thud[3]]);
  let s = D.mix(1.2, lay); s = D.lp(D.hp(s, 80), 6000);
  s = D.trim(s, -50, 0.004); const k = Math.pow(10, (-17 - loudDb(s)) / 20); s = s.map(v => v * k); const pk = D.peak(s); if (pk > 0.97) s = s.map(v => v * 0.97 / pk);
  D.save(`${OUT}/chain_cut_${n}.wav`, s, null); console.log(D.info(`chain_cut_${n}`, s)); };
take(1, "hands/latch_1", -7, [["hands/clink_1", -5, -4, 0.16], ["hands/clink_2", -4, -7, 0.27], ["hands/clink_3", -6, -6, 0.36], ["hands/clink_1", -3, -10, 0.43]], ["hands/thud_2", -2, -6, 0.5]);
take(2, "hands/latch_2", -5, [["hands/clink_2", -6, -5, 0.14], ["hands/clink_3", -4, -6, 0.25], ["hands/clink_1", -7, -8, 0.33], ["hands/clink_2", -3, -11, 0.45]], ["hands/thud_3", -3, -7, 0.52]);
const cell = [...used].map(k => cells[k]).join("; ").split("; ");
const uniq = [...new Set(cell)];
const thanks = [...new Set(uniq.map(p => (p.match(/ by ([^ ;]+)$/) || [])[1]).filter(Boolean))];
const rows = [1, 2].map(n => `| audio/hands/chain_cut_${n}.wav | ${uniq.join("; ")} | CC0 1.0 | none needed (thanks: ${thanks.join(", ")}) |`);
const out = raw.split("\n").filter(l => !l.startsWith("| audio/hands/chain_cut_")).join("\n").replace(/\n*$/, "\n");
fs.writeFileSync(`${root}/docs/audio_sources.md`, out + rows.join("\n") + "\n");
console.log("chain rows added");
