#!/usr/bin/env python3
"""Summarise playtest notes (user://playtest/session_*.jsonl, see scripts/playtest.gd).
  tools/playtest_report.py FILE_OR_FOLDER ...
On Windows the folder is %APPDATA%\\Godot\\app_userdata\\Still Life\\playtest."""
import glob, json, os, sys, collections

paths = []
for a in sys.argv[1:] or ["."]:
    paths += sorted(glob.glob(os.path.join(a, "session_*.jsonl"))) if os.path.isdir(a) else [a]
if not paths:
    sys.exit("no session files")
for p in paths:
    ev = [json.loads(l) for l in open(p) if l.strip()]
    if not ev:
        continue
    start = next((e for e in ev if e["e"] == "start"), {})
    played = max(e.get("ct", 0) for e in ev)
    print(f"== {os.path.basename(p)}: {played / 60:.1f} min of chapter time, {start.get('os', '?')}, {start.get('gpu', '?')}, "
          f"shadows {start.get('quality', '?')}, preset {start.get('preset', '?')}")
    prog = [e for e in ev if e["e"] == "progress"]
    last = 0.0
    for e in prog:
        print(f"   {e['ct'] / 60:5.1f} min  +{e['ct'] - last:5.0f}s  {e['flag']} = {e['value']}  [{e.get('where', '')}]")
        last = e["ct"]
    for e in ev:
        if e["e"] == "stall":
            print(f"   STALL at {e['ct'] / 60:.1f} min: goal '{e.get('goal')}' in {e.get('where')} carrying {e.get('pockets')}")
    deaths = [e for e in ev if e["e"] == "caught"]
    for e in deaths:
        print(f"   CAUGHT at {e['ct'] / 60:.1f} min ({e['scare']}, as {e['as']}) in {e['where']}")
    fps = [e for e in ev if e["e"] == "fps"]
    if fps:
        worst = min(fps, key=lambda e: e["worst"])
        print(f"   fps: average {sum(e['avg'] for e in fps) / len(fps):.0f}, worst moment {worst['worst']:.0f} fps in {worst.get('where')}")
        slow = collections.Counter(e.get("where", "?") for e in fps if e["avg"] < 30)
        for k, v in slow.most_common(5):
            print(f"   slow (<30 fps avg) x{v}: {k}")
    print(f"   chases {sum(1 for e in ev if e['e'] == 'chase')}, hunts {sum(1 for e in ev if e['e'] == 'hunt')}")
