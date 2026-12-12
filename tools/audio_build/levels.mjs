// Sets each recorded group to the loudness of the synth sound it replaces (measured once from the
// synth, dB RMS over its active part), so the volumes tuned in the game's code still hold.
// usage: node levels.mjs <project root>
import * as D from "./dsp.mjs";
import fs from "node:fs";
const root = process.argv[2];
const TARGET = {"growl": -15.8, "call": -13.9, "shriek": -16.3, "grab": -8.7, "cracks": -14.9, "tear": -16.3, "scream": -10.4,
  "breath": -21.2, "snuffle": -20.6, "click": -16.7, "hiss": -17.4, "step": -20.6, "run": -14.1, "drag": -24.8, "nails": -19,
  "creak": -17.1, "shift": -16.3, "house/cloth": -21.6, "house/door": -16.1, "house/bang": -15.2, "house/tick": -22.6,
  "house/knock": -13.7, "house/ambience": -25.3,
  // the player (synth: Sfx.step, scrape, click, burst, gasp; chase_fx breaths calm to ragged, heartbeat)
  "player/step_wood": -21.4, "player/step_grass": -21.4, "player/step_dirt": -21.4, "player/step_mud": -21.4, "player/crawl": -22.5,
  "player/breath_in_1": -26.1, "player/breath_in_2": -21.9, "player/breath_in_3": -18.4,
  "player/breath_out_1": -27.9, "player/breath_out_2": -23.4, "player/breath_out_3": -19.7,
  "player/gasp": -19.5, "player/heart": -13.9, "player/click": -21.7, "player/flare": -18.2, "player/fizz": -26,
  // lures (synth loops)
  "house/radio": -26.9, "house/kettle": -18.2, "house/alarm": -25.1, "house/dial": -18.6, "house/ring": -16.1,
  // background: no synth to match, set by ear against the house drone (-21.3)
  "ambience/house": -27, "ambience/farm": -24, "ambience/rain": -20, "ambience/rain_in": -24, "ambience/settle": -24,
  "ambience/pipes": -26, "ambience/tap": -26, "ambience/dog": -24, "ambience/owl": -24, "ambience/tin": -24, "ambience/thunder": -18};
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
