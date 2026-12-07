"""Make a copy of build/web that a static host with a strict file-type list can serve.

The .wasm (35 MB) and .pck are gzipped and base64-encoded into .txt files, and a
small script in index.html unpacks them in the browser. Output: build/web-artifact/
"""
import base64, gzip, pathlib, shutil, sys

root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "build")
src, dst = root / "web", root / "web-artifact"
shutil.rmtree(dst, ignore_errors=True)
dst.mkdir(parents=True)
for f in src.iterdir():
    if f.suffix in (".wasm", ".pck"):
        packed = base64.b64encode(gzip.compress(f.read_bytes(), 9))
        (dst / (f.name + ".gz.b64.txt")).write_bytes(packed)
    elif f.suffix in (".html", ".js", ".png"):
        shutil.copy(f, dst / f.name)

SHIM = """<script>(function(){var f=window.fetch;window.fetch=function(u,o){var s=typeof u==="string"?u:(u&&u.url)||"";var m=s.match(/\\.(wasm|pck)(\\?.*)?$/);if(!m)return f(u,o);var t=s.slice(0,s.length-(m[2]||"").length)+".gz.b64.txt";return f(t,o).then(function(r){if(!r.ok)throw new Error("missing "+t);return r.text();}).then(function(b){var bin=atob(b.trim()),a=new Uint8Array(bin.length);for(var i=0;i<bin.length;i++)a[i]=bin.charCodeAt(i);var st=new Blob([a]).stream().pipeThrough(new DecompressionStream("gzip"));return new Response(st,{status:200,headers:{"Content-Type":m[1]==="wasm"?"application/wasm":"application/octet-stream"}});});};})();</script>"""
html = dst / "index.html"
html.write_text(html.read_text().replace("<head>", "<head>\n" + SHIM, 1))
print("packed ->", dst)
