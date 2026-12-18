// usage: node search.mjs "query" [sort]  -> CC0-only Freesound results
const q = process.argv[2]; const sort = process.argv[3] || "downloads_desc";
const url = `https://freesound.org/search/?q=${encodeURIComponent(q)}&f=license:%22Creative+Commons+0%22&s=${sort}`;
const html = await (await fetch(url, {headers: {"User-Agent": "Mozilla/5.0"}})).text();
const re = /data-sound-id="(\d+)"[\s\S]*?data-username="([^"]*)"[\s\S]*?data-ogg="([^"]*)"[\s\S]*?data-title="([^"]*)"\s+data-duration="([\d.]+)"[\s\S]*?data-num-downloads="(\d+)"/g;
let m; while ((m = re.exec(html))) console.log([m[1], m[2], (+m[5]).toFixed(1)+"s", m[6]+"dl", m[4]].join(" | "));
