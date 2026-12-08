import fs from "node:fs";
const root = process.argv[2];
const meta = Object.fromEntries(fs.readFileSync("sources.tsv", "utf8").trim().split("\n").map(l => { const [id, url, , t] = l.split("\t"); const m = t.match(/^Freesound - (.*) by ([^ ]+)$/); return [id, {url, title: m[1], user: m[2]}]; }));
const used = JSON.parse(fs.readFileSync("raw/used.json", "utf8"));
const rows = [];
for (const dir of ["creature", "house", "player", "ambience"]) for (const f of fs.readdirSync(`${root}/audio/${dir}`).filter(f => f.endsWith(".wav")).sort()) {
  const g = f.replace(/(_\d)?\.wav$/, ""); const ids = used[`${dir}/${g}`] ?? used[`${dir}/${g.replace(/_(in|out)$/, "")}`] ?? used[g]; if (!ids) throw new Error("no sources for " + f);
  rows.push(`| audio/${dir}/${f} | ${ids.map(i => `[${meta[i].title.replace(/\|/g, "/")}](${meta[i].url}) by ${meta[i].user}`).join("; ")} | CC0 1.0 | none needed (thanks: ${[...new Set(ids.map(i => meta[i].user))].join(", ")}) |`);
}
let doc = fs.readFileSync(`${root}/docs/audio_sources.md`, "utf8").replace(/\r\n/g, "\n");
const hands = doc.split("\n").filter(l => l.startsWith("| audio/hands/")); // made by hands.mjs, kept as they are
rows.push(...hands);
doc = doc.replace(/\| File \|[^\n]*\n\|[-| ]*\|\n[\s\S]*$/, "") + "| File | Source (URL or \"own recording\") | Licence | Credit line |\n|------|---------------------------------|---------|-------------|\n" + rows.join("\n") + "\n";
fs.writeFileSync(`${root}/docs/audio_sources.md`, doc);
console.log(rows.length, "rows");
