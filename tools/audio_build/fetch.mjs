// Downloads the Freesound HQ preview (mp3) of each sound into raw/<id>.mp3, refusing any that is not CC0.
// usage: node fetch.mjs            -> every id in sources.tsv (to rebuild)
//        node fetch.mjs id...      -> add new sounds: checks the licence, appends a row to sources.tsv
import fs from "node:fs";
fs.mkdirSync("raw", {recursive: true});
const known = new Set(fs.readFileSync("sources.tsv", "utf8").trim().split("\n").map(l => l.split("\t")[0]));
const ids = process.argv.length > 2 ? process.argv.slice(2) : [...known];
for (const id of ids) {
  if (fs.existsSync(`raw/${id}.mp3`)) continue;
  const page = await (await fetch(`https://freesound.org/s/${id}/`, {headers: {"User-Agent": "Mozilla/5.0"}})).text();
  const lic = (page.match(/creativecommons\.org\/(publicdomain\/zero|licenses\/[a-z-]+)\/[\d.]+/) || ["?"])[0];
  const mp3 = (page.match(/https:\/\/cdn\.freesound\.org\/previews\/[^"]*-hq\.mp3/) || [null])[0];
  const title = (page.match(/<title>([^<]*)<\/title>/) || ["", "?"])[1].replace(/\s+/g, " ").trim();
  const url = "https://freesound.org" + ((page.match(new RegExp(`/people/[^/"]+/sounds/${id}/`)) || [`/s/${id}/`])[0]);
  if (!lic.includes("publicdomain/zero")) { console.log(id, "NOT CC0, skipped:", lic, title); continue; }
  if (!mp3) { console.log(id, "no preview"); continue; }
  fs.writeFileSync(`raw/${id}.mp3`, Buffer.from(await (await fetch(mp3)).arrayBuffer()));
  if (!known.has(id)) fs.appendFileSync("sources.tsv", [id, url, lic, title].join("\t") + "\n");
  console.log(id, "ok", title);
}
