import {MPEGDecoder} from "mpg123-decoder";
import fs from "node:fs";
export const SR = 44100;
export async function load(path) {
  if (!path.endsWith(".mp3")) path = path.replace(/.[a-z0-9]+$/, ".mp3");
  const d = new MPEGDecoder(); await d.ready;
  const r = d.decode(new Uint8Array(fs.readFileSync(path))); d.free();
  const ch = r.channelData.length, n = r.samplesDecoded, src = new Float32Array(n);
  for (let c = 0; c < ch; c++) { const x = r.channelData[c]; for (let i = 0; i < n; i++) src[i] += x[i] / ch; }
  return r.sampleRate === SR ? src : resample(src, r.sampleRate / SR);
}
// rate>1 = faster/higher. Returns new buffer.
export function resample(s, rate) {
  const n = Math.floor(s.length / rate), o = new Float32Array(n);
  for (let i = 0; i < n; i++) { const x = i * rate, j = Math.floor(x), f = x - j; o[i] = (s[j] ?? 0) * (1 - f) + (s[j + 1] ?? 0) * f; }
  return o;
}
export const pitch = (s, semis) => resample(s, Math.pow(2, semis / 12));
function biquad(s, type, f0, q = 0.707) {
  const w = 2 * Math.PI * f0 / SR, a = Math.sin(w) / (2 * q), c = Math.cos(w);
  let b0, b1, b2; if (type === "lp") { b0 = (1 - c) / 2; b1 = 1 - c; b2 = b0; } else { b0 = (1 + c) / 2; b1 = -(1 + c); b2 = b0; }
  const a0 = 1 + a, a1 = -2 * c, a2 = 1 - a; const o = new Float32Array(s.length);
  let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
  for (let i = 0; i < s.length; i++) { const x = s[i]; const y = (b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0; x2 = x1; x1 = x; y2 = y1; y1 = y; o[i] = y; }
  return o;
}
export const hp = (s, f) => biquad(s, "hp", f), lp = (s, f) => biquad(s, "lp", f);
export const gain = (s, db) => s.map(v => v * Math.pow(10, db / 20));
export function cut(s, t0, t1) { return s.slice(Math.floor(t0 * SR), t1 == null ? s.length : Math.floor(t1 * SR)); }
export function fade(s, fin = 0.005, fout = 0.05) {
  const o = Float32Array.from(s), a = Math.floor(fin * SR), b = Math.floor(fout * SR);
  for (let i = 0; i < a && i < o.length; i++) o[i] *= i / a;
  for (let i = 0; i < b && i < o.length; i++) o[o.length - 1 - i] *= i / b;
  return o;
}
export const reverse = s => Float32Array.from(s).reverse();
export function mix(len, layers) { // layers: [buf, offsetSec, db]
  const o = new Float32Array(Math.floor(len * SR));
  for (const [b, off, db = 0] of layers) { const k = Math.pow(10, db / 20), st = Math.floor(off * SR); for (let i = 0; i < b.length && st + i < o.length; i++) o[st + i] += b[i] * k; }
  return o;
}
export function peak(s) { let p = 0; for (const v of s) p = Math.max(p, Math.abs(v)); return p; }
export function rms(s) { let a = 0; for (const v of s) a += v * v; return Math.sqrt(a / Math.max(1, s.length)); }
export const norm = (s, db = -1) => { const p = peak(s) || 1; const k = Math.pow(10, db / 20) / p; return s.map(v => v * k); };
// trim leading/trailing quiet below thresh dB relative to peak
export function trim(s, db = -40, pad = 0.01) {
  const th = peak(s) * Math.pow(10, db / 20); let a = 0, b = s.length - 1;
  while (a < s.length && Math.abs(s[a]) < th) a++; while (b > a && Math.abs(s[b]) < th) b--;
  return s.slice(Math.max(0, a - pad * SR), Math.min(s.length, b + pad * SR));
}
// soft saturation for grit
export const drive = (s, k = 2) => s.map(v => Math.tanh(v * k) / Math.tanh(k));
// envelope in 10 ms frames (dB rel peak)
export function env(s, frame = 0.01) { const n = Math.floor(frame * SR), o = []; for (let i = 0; i + n <= s.length; i += n) o.push(rms(s.subarray(i, i + n))); return o; }
// events: regions where 10ms rms exceeds th dB below loudest frame
export function events(s, db = -24, minGap = 0.08, minLen = 0.03) {
  const e = env(s), mx = Math.max(...e), th = mx * Math.pow(10, db / 20), out = []; let st = -1, last = -1;
  e.forEach((v, i) => { if (v > th) { if (st < 0 || (i - last) * 0.01 > minGap) { if (st >= 0) out.push([st * 0.01, (last + 1) * 0.01]); st = i; } last = i; } });
  if (st >= 0) out.push([st * 0.01, (last + 1) * 0.01]);
  return out.filter(([a, b]) => b - a >= minLen);
}
// spectral centroid (Hz) of loudest 4096 window, plus low/high energy ratio
export function centroid(s) {
  const N = 2048; let best = 0, bi = 0;
  for (let i = 0; i + N <= s.length; i += N / 2) { const r = rms(s.subarray(i, i + N)); if (r > best) { best = r; bi = i; } }
  const w = s.subarray(bi, bi + N); let num = 0, den = 0;
  for (let k = 1; k < N / 2; k += 2) { let re = 0, im = 0; for (let n = 0; n < w.length; n++) { const a = 2 * Math.PI * k * n / N; re += w[n] * Math.cos(a); im -= w[n] * Math.sin(a); } const m = Math.hypot(re, im); num += m * k * SR / N; den += m; }
  return den ? num / den : 0;
}
export function save(path, s, db = -1) {
  const x = db == null ? s : norm(s, db); const b = Buffer.alloc(44 + x.length * 2);
  b.write("RIFF", 0); b.writeUInt32LE(36 + x.length * 2, 4); b.write("WAVEfmt ", 8); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(1, 22);
  b.writeUInt32LE(SR, 24); b.writeUInt32LE(SR * 2, 28); b.writeUInt16LE(2, 32); b.writeUInt16LE(16, 34); b.write("data", 36); b.writeUInt32LE(x.length * 2, 40);
  for (let i = 0; i < x.length; i++) b.writeInt16LE(Math.round(Math.max(-1, Math.min(1, x[i])) * 32767), 44 + i * 2);
  fs.writeFileSync(path, b);
}
export function info(name, s) { return `${name}: ${(s.length / SR).toFixed(2)}s peak ${(20 * Math.log10(peak(s))).toFixed(1)}dB rms ${(20 * Math.log10(rms(s))).toFixed(1)}dB centroid ${centroid(s).toFixed(0)}Hz events ${JSON.stringify(events(s).slice(0, 12).map(e => e.map(v => +v.toFixed(2))))}`; }
