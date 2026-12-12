#!/usr/bin/env python3
"""Summarise the JSON files tools/botruns.sh leaves in a folder."""
import glob, json, sys, collections
d = sys.argv[1] if len(sys.argv) > 1 else "build/botruns"
runs = [json.load(open(f)) for f in sorted(glob.glob(d + "/run*.json"))]
if not runs:
    sys.exit("no runs in " + d)
n = len(runs); mins = sum(r["minutes"] for r in runs)
catches = sum(r["catches"] for r in runs)
print(f"{n} runs, {mins:.0f} simulated minutes, bot wanders the whole property while the creature hunts it")
def episodes(r):
    n, last = 0, -999
    for c in r["catch_list"]:
        if c["t"] - last > 30: n += 1
        last = c["t"]
    return n
eps = sum(episodes(r) for r in runs)
print(f"catches: {eps} separate ({catches} grabs counting repeats within 30 s of each other) = {eps / mins * 10:.1f} per 10 min; runs with none: {sum(1 for r in runs if r['catches'] == 0)}/{n}")
def moving_eps(r):
    n, last = 0, -999
    for c in r["catch_list"]:
        if c.get("bot_moved_m", 0) > 2.0 and c["t"] - last > 30: n += 1
        if c.get("bot_moved_m", 0) > 2.0: last = c["t"]
    return n
me_ = sum(moving_eps(r) for r in runs)
print(f"catches while the bot was walking (moved over 2 m in the 6 s before): {me_} separate = {me_ / mins * 10:.1f} per 10 min  <- the fair measure; the rest hit a bot stuck at a door")
mfc = [min((c["t"] for c in r["catch_list"] if c.get("bot_moved_m", 0) > 2.0), default=-1) for r in runs]
mfc = [x for x in mfc if x >= 0]
if mfc: print(f"first catch while walking: median {sorted(mfc)[len(mfc)//2]:.0f}s")
fc = [r["first_catch"] for r in runs if r["first_catch"] >= 0]
if fc: print(f"first catch: median {sorted(fc)[len(fc)//2]:.0f}s, earliest {min(fc):.0f}s")
print(f"chases: {sum(r['chases'] for r in runs)}, hunts: {sum(r['hunts'] for r in runs)}")
st = collections.Counter()
for r in runs:
    for k, v in r["creature_state_secs"].items(): st[k] += v
tot = sum(st.values()) or 1
print("creature time by state: " + ", ".join(f"{k} {v/tot*100:.0f}%" for k, v in st.most_common()))
print(f"closest approach: {min(r['min_distance'] for r in runs):.1f} m; seen by bot {sum(r['seen_secs'] for r in runs)/n:.0f}s/run")
print(f"bot stuck: {sum(r['bot_stuck'] for r in runs)} times; rooms covered avg {sum(r['rooms_covered'] for r in runs)/n:.0f}/{runs[0]['rooms_total']}")
sr = collections.Counter()
for r in runs:
    for k, v in r["bot_stuck_rooms"].items(): sr[k] += v
for k, v in sr.most_common(6): print(f"  stuck x{v}: {k}")
so = collections.Counter()
for r in runs:
    for k, v in r.get("bot_stuck_on", {}).items(): so[k] += v
for k, v in so.most_common(6): print(f"  stuck against x{v}: {k}")
cw = collections.Counter(); ca = collections.Counter()
for r in runs:
    for c in r["catch_list"]: cw[c["where"]] += 1; ca[c["scare"] + " as " + c["as"]] += 1
for k, v in ca.most_common(5): print(f"  catch kind x{v}: {k}")
for k, v in cw.most_common(5): print(f"  catch place x{v}: {k}")
for r in runs:
    for e in r["creature_still_events"]: print(f"  CREATURE STUCK seed {r['seed']} at {e['t']}s: {e}")
