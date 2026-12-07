// Sets each recorded group to the loudness of the synth sound it replaces (measured once from the
// synth, dB RMS over its active part), so the volumes tuned in the game's code still hold.
// usage: node levels.mjs <project root>
import * as D from "./dsp.mjs";
import fs from "node:fs";
const root = process.argv[2];
const TARGET = {"growl": -15.8, "call": -13.9, "shriek": -16.3, "grab": -8.7, "cracks": -14.9, "tear": -16.3, "scream": -10.4,
  "breath": -21.2, "snuffle": -20.6, "click": -16.7, "hiss": -17.4, "step": -20.6, "run": -14.1, "drag": -24.8, "nails": -19,
  "creak": -17.1, "shift": -16.3, "house/cloth": -21.6, "house/door": -16.1, "house/bang": -15.2, "house/tick": -22.6,
  "house/knock": -13.7, "house/ambience": -25.3};
export function readWav(p) { const b = fs.readFileSync(p); let o = 12, fmt, data;
  while (o < b.length) { const id = b.toString("ascii", o, o + 4), n = b.readUInt32LE(o + 4); if (id === "fmt ") fmt = {ch: b.readUInt16LE(o + 10), sr: b.readUInt32LE(o + 12)}; if (id === "data") data = b.subarray(o + 8, o + 8 + n); o += 8 + n + (n & 1); }
  const n = data.length / 2 / fmt.ch, s = new Float32Array(n); for (let i = 0; i < n; i++) s[i] = data.readInt16LE(i * fmt.ch * 2) / 32768; return fmt.sr === D.SR ? s : D.resample(s, fmt.sr / D.SR); }
const loud = s => { const e = D.env(s), mx = Math.max(...e), act = e.filter(v => v > mx * 0.03); return Math.sqrt(act.reduce((a, v) => a + v * v, 0) / act.length); };
for (const [g, tdb] of Object.entries(TARGET)) {
  const [dir, name] = g.includes("/") ? g.split("/") : ["creature", g];
  const files = fs.readdirSync(`${root}/audio/${dir}`).filter(f => f === `${name}.wav` || (f.startsWith(name + "_") && /^_[0-9][.]wav$/.test(f.slice(name.length))));
  for (const f of files) { const p = `${root}/audio/${dir}/${f}`; let s = readWav(p); const k = Math.pow(10, tdb / 20) / loud(s); s = s.map(v => v * k);
    const pk = D.peak(s); if (pk > 0.97) s = s.map(v => Math.tanh(v / pk * 1.4) / Math.tanh(1.4) * 0.97); // soft-limit what would clip
    D.save(p, s, null); }
  console.log(g, files.length, "files at", tdb, "dB");
}
