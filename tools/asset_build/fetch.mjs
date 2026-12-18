// Downloads the CC0 Poly Haven textures and models listed in assets.json.
// usage: node fetch.mjs <download folder>   (outside the project)
import fs from "node:fs";
import path from "node:path";
const out = process.argv[2];
if (!out) throw new Error("usage: node fetch.mjs <download folder>");
const list = JSON.parse(fs.readFileSync(new URL("assets.json", import.meta.url)));
const head = { "User-Agent": "asset-fetch/1.0" };
const get = async url => {
  if (!url.startsWith("https://dl.polyhaven.org/") && !url.startsWith("https://api.polyhaven.com/")) throw new Error("unexpected host " + url);
  const r = await fetch(url, { headers: head });
  if (!r.ok) throw new Error(r.status + " " + url);
  return Buffer.from(await r.arrayBuffer());
};
const save = async (url, file) => {
  if (fs.existsSync(file)) return;
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, await get(url));
};
const files = async id => JSON.parse(await get(`https://api.polyhaven.com/files/${id}`));
for (const [name, t] of Object.entries(list.textures)) {
  const f = await files(t.id);
  const d = f.Diffuse ?? f.col_01 ?? f.col_1;
  if (!d) { console.log("NO DIFFUSE", t.id, Object.keys(f)); continue; }
  await save(d["1k"].jpg.url, path.join(out, "tex", name + ".jpg"));
  console.log("tex", name, t.id);
}
for (const [name, m] of Object.entries(list.models)) {
  const g = (await files(m.id)).gltf["1k"].gltf;
  const dir = path.join(out, "model", name);
  await save(g.url, path.join(dir, name + ".gltf"));
  for (const [rel, inc] of Object.entries(g.include)) {
    if (rel.includes("..") || path.isAbsolute(rel)) throw new Error("bad path " + rel);
    if (/_(nor_gl|nor_dx|arm|rough|metal|ao|disp)_1k\./i.test(rel)) continue;   // only colour is used
    await save(inc.url, path.join(dir, rel));
  }
  console.log("model", name, m.id);
}
