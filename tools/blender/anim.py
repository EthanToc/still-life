# Hand-timed clips for the sitter, built the way the animation study asks:
# key poses held dead still, each part driven to the next key by its own
# spring (quick out of a hold, a small overshoot, a settle), parts lagging
# from the hips to the fingertips, then every bone put back to its exact
# length so the rig rule holds. Baked at 60 fps into the game's own joint
# data (scripts/poses.gd format) and into Blender keys on the new rig.
#
# A clip is a list of keys. Each key starts at `t` (seconds) and moves the
# target to its pose over `dur` (0 = snap) with an ease-out; the springs do
# the rest. A key can swap spring settings for some parts (`springs`),
# scale the lag (`lag`), delay single paths (`delay`) and move the root.

import json, math
import numpy as np

FPS = 60
SPINE, NECK = 0.24, 0.15
LIMB = {"legs": [0.62, 0.6, 0.24], "arms": [0.56, 0.56, 0.2]}
ROOT_REACH = {"hip": 0.25, "shoulder": 0.33, "mantle": 0.29}
RANGES = {
    "jaw": (0.0, 1.0), "cloak_len": (0.28, 1.45), "rib_curl": (-0.7, 1.0),
    "web_reach": (0.0, 1.0), "web_sag": (0.0, 0.6), "sheet": (0.0, 1.0),
    "mane": (0.0, 1.15), "mane_len": (0.1, 0.4), "quills": (0.0, 1.1), "quill_len": (0.1, 0.4),
    "sac_box": (0.0, 1.0), "sheet_drop": (0.8, 3.0), "sheet_ragged": (0.0, 1.0),
    "spread": (0.0, 1.6), "curl": (0.0, 1.2), "hand_web": (0.0, 1.0), "web_mask": (0.0, 1.0),
}
SAC_MAX_R = [0.56, 0.56, 0.36, 0.36, 0.36]

# (f Hz, zeta, r) per part, from the study (P2)
SPRING = {
    "root": (1.8, 0.85, 0.0),
    "pelvis": (1.6, 0.9, 0.0),
    "spine": (2.0, 0.75, 0.5),
    "neck": (3.5, 0.55, 1.4),
    "head": (3.5, 0.55, 1.4),
    "arms": (2.4, 0.6, 0.8),
    "legs": (2.6, 0.8, 0.3),
    "fingers": (5.0, 0.45, 2.0),
    "ribs": (2.8, 0.5, 1.0),
    "sacs": (1.2, 0.45, 0.0),
    "jaw": (6.0, 0.35, 1.0),
    "frill": (3.0, 0.5, 1.0),
    "other": (3.0, 0.7, 0.5),
}


def part_of(path):
    k = path[0]
    if k == "root":
        return "root"
    if k == "spine":
        return "pelvis" if path[1] == 0 else "spine"
    if k == "neck":
        return "neck"
    if k in ("head_dir", "head_up"):
        return "head"
    if k in ("arms", "legs"):
        return k
    if k in ("spread", "curl", "hand_web"):
        return "fingers"
    if k in ("cloak", "cloak_o", "cloak_len", "rib_curl", "web_reach", "web_sag", "web_mask"):
        return "ribs"
    if k in ("sac_r", "sac_off", "sac_box"):
        return "sacs"
    if k == "jaw":
        return "jaw"
    if k.startswith("mane") or k.startswith("quill"):
        return "frill"
    if k in ("chest_fwd", "chest_r", "belly_r"):
        return "spine"
    return "other"


def lag_of(path):
    """Seconds this path trails the hips: overlap from root to tip."""
    k = path[0]
    if k == "spine":
        return 0.04 * path[1]
    if k == "neck":
        return 0.12 + 0.03 * path[1]
    if k in ("head_dir", "head_up"):
        return 0.2
    if k == "arms":
        return 0.1 + 0.05 * path[2]
    if k == "legs":
        return 0.02 * path[2]
    if k in ("spread", "curl", "hand_web"):
        return 0.3
    if k == "cloak":
        return 0.12 + 0.03 * path[1]
    if k in ("cloak_o", "cloak_len", "rib_curl", "web_reach", "web_sag", "web_mask"):
        return 0.15
    if k.startswith("sac"):
        return 0.25
    if k == "jaw":
        return 0.15
    if k.startswith("mane") or k.startswith("quill"):
        return 0.3
    return 0.0


# ---------------------------------------------------------------- pose <-> flat

def flatten(p, prefix=()):
    """Pose dict -> {path: np.array}; vectors stay whole."""
    out = {}
    if isinstance(p, dict):
        for k, v in p.items():
            out.update(flatten(v, prefix + (k,)))
    elif isinstance(p, (list, tuple)) and len(p) == 3 and all(isinstance(c, (int, float)) for c in p) and prefix and prefix[0] not in ("spread", "curl", "hand_web", "web_mask"):
        out[prefix] = np.array(p, dtype=float)
    elif isinstance(p, (list, tuple)):
        for i, v in enumerate(p):
            out.update(flatten(v, prefix + (i,)))
    elif isinstance(p, bool):
        pass
    elif isinstance(p, (int, float)):
        out[prefix] = np.array([float(p)])
    return out


def unflatten(flat, like):
    """Rebuild a pose shaped like `like` from flat values."""
    def build(v, prefix):
        if isinstance(v, dict):
            return {k: build(x, prefix + (k,)) for k, x in v.items()}
        if prefix in flat:
            a = flat[prefix]
            return [float(c) for c in a] if a.size == 3 else float(a[0])
        if isinstance(v, (list, tuple)):
            return [build(x, prefix + (i,)) for i, x in enumerate(v)]
        return v
    return build(like, ())


# ---------------------------------------------------------------- springs

class Spring:
    """Second-order dynamics (t3ssel8r): f speed, z damping (<1 overshoots), r response."""

    def __init__(self, x0, f, z, r):
        self.set(f, z, r)
        self.xp = x0.copy()
        self.y = x0.copy()
        self.yd = np.zeros_like(x0)

    def set(self, f, z, r):
        self.k1 = z / (math.pi * f)
        self.k2 = 1.0 / ((2 * math.pi * f) ** 2)
        self.k3 = r * z / (2 * math.pi * f)

    def step(self, dt, x):
        xd = (x - self.xp) / dt
        self.xp = x.copy()
        k2s = max(self.k2, dt * dt / 2 + dt * self.k1 / 2, dt * self.k1)
        self.y = self.y + dt * self.yd
        self.yd = self.yd + dt * (x + self.k3 * xd - self.y - self.k1 * self.yd) / k2s
        return self.y


def ease_out(u):
    u = min(max(u, 0.0), 1.0)
    return 1.0 - (1.0 - u) ** 3


# ---------------------------------------------------------------- the rig rule

def _norm(v):
    n = np.linalg.norm(v)
    return v / n if n > 1e-9 else v


def enforce(flat):
    """Exact bone lengths, limbs and mantle kept on the trunk, scalars in range."""
    def chain(key, lens, root=None):
        i = 0
        if root is not None:
            flat[key + (0,)] = root
        while key + (i + 1,) in flat:
            a = flat[key + (i,)]
            b = flat[key + (i + 1,)]
            flat[key + (i + 1,)] = a + _norm(b - a) * lens[i]
            i += 1

    chain(("spine",), [SPINE] * 3)
    pelvis, chest = flat[("spine", 0)], flat[("spine", 3)]
    chain(("neck",), [NECK] * 2, root=chest.copy())
    for s in (0, 1):
        for key, anchor, reach in (("legs", pelvis, ROOT_REACH["hip"]), ("arms", chest, ROOT_REACH["shoulder"])):
            r0 = flat[(key, s, 0)]
            d = r0 - anchor
            if np.linalg.norm(d) > reach:
                r0 = anchor + _norm(d) * reach
            chain((key, s), LIMB[key], root=r0)
    if ("cloak_o",) in flat:
        d = flat[("cloak_o",)] - chest
        if np.linalg.norm(d) > ROOT_REACH["mantle"]:
            flat[("cloak_o",)] = chest + _norm(d) * ROOT_REACH["mantle"]
    for path, v in flat.items():
        rg = RANGES.get(path[0])
        if rg and v.size == 1:
            flat[path] = np.clip(v, rg[0], rg[1])
        if path[0] == "sac_r":
            flat[path] = np.clip(v, 0.005, SAC_MAX_R[path[1]])
    for k in ("head_dir", "head_up", "chest_fwd"):
        if (k,) in flat:
            flat[(k,)] = _norm(flat[(k,)])
    return flat


# ---------------------------------------------------------------- chains as directions
# Springing joint positions one by one lets an elbow swing through the
# shoulder and flip. So every chain is sprung as its root plus one
# direction per bone, and rebuilt at exact lengths afterwards.

CHAINS = [("spine",), ("neck",), ("arms", 0), ("arms", 1), ("legs", 0), ("legs", 1)]


def to_dirs(flat):
    out = dict(flat)
    for key in CHAINS:
        i = 1
        while key + (i,) in flat:
            out[key + (i,)] = _norm(flat[key + (i,)] - flat[key + (i - 1,)])
            i += 1
    return out


def from_dirs(flat):
    out = dict(flat)
    for key in CHAINS:
        lens = [SPINE] * 3 if key[0] == "spine" else [NECK] * 2 if key[0] == "neck" else LIMB[key[0]]
        i = 1
        while key + (i,) in flat:
            out[key + (i,)] = out[key + (i - 1,)] + _norm(flat[key + (i,)]) * lens[i - 1]
            i += 1
    return out


MAX_STEP = 0.092   # the rig rule allows 0.1 m a frame (6 m/s): its muscles can't go faster


def limit_speed(flat, prev):
    """No joint outruns its muscles: pull any that moved too far this frame back."""
    for _ in range(3):
        moved = False
        for key in CHAINS:
            i = 0
            while key + (i,) in flat:
                d = flat[key + (i,)] - prev[key + (i,)]
                n = np.linalg.norm(d)
                if n > MAX_STEP:
                    flat[key + (i,)] = prev[key + (i,)] + d * (MAX_STEP / n)
                    moved = True
                i += 1
        flat = enforce(flat)
        if not moved:
            break
    return flat


# ---------------------------------------------------------------- baking

def bake(keys, length):
    """keys: [{t, dur, pose, root: [x, y, z], yaw, springs: {part: (f, z, r)}, lag, delay: {path_head: s}}].
    Returns frames: [{"pose": pose dict, "root": [x, y, z], "yaw": rad}] at FPS."""
    like = keys[0]["pose"]
    flats = []
    for k in keys:
        fl = to_dirs(flatten(k["pose"]))
        fl[("root",)] = np.array(k.get("root", keys[0].get("root", [0, 0, 0])), dtype=float)
        fl[("yaw",)] = np.array([k.get("yaw", keys[0].get("yaw", 0.0))])
        flats.append(fl)
    paths = list(flats[0].keys())

    def target(path, t):
        """Where the path is being driven at time t (its own lag already taken off)."""
        cur = flats[0][path]
        for i, k in enumerate(keys[1:], 1):
            lag = lag_of(path) * k.get("lag", 1.0) + k.get("delay", {}).get(path[0], 0.0)
            if path[0] in ("arms", "legs", "spread", "curl", "hand_web") and len(path) > 1:
                lag += k.get("delay", {}).get("%s.%d" % (path[0], path[1]), 0.0)
            t0 = k["t"] + lag
            if t < t0:
                break
            nxt = flats[i].get(path, cur)
            u = 1.0 if k.get("dur", 0.0) <= 0 else ease_out((t - t0) / k["dur"])
            cur = cur + (nxt - cur) * u
        return cur

    def params(path, t):
        part = "root" if path[0] == "yaw" else part_of(path)
        p = SPRING[part]
        for k in keys:
            if k["t"] > t:
                break
            if part in k.get("springs", {}):
                p = k["springs"][part]
            elif k.get("reset_springs"):
                p = SPRING[part]
        return p

    springs = {pa: Spring(target(pa, 0.0), *params(pa, 0.0)) for pa in paths}
    dt = 1.0 / FPS
    frames = []
    prev = None
    n = int(round(length * FPS)) + 1
    for fi in range(n):
        t = fi * dt
        flat = {}
        for pa in paths:
            sp = springs[pa]
            sp.set(*params(pa, t))
            flat[pa] = sp.step(dt, target(pa, t)) if fi > 0 else sp.y.copy()
        root = flat.pop(("root",))
        yaw = float(flat.pop(("yaw",))[0])
        flat = enforce(from_dirs(flat))
        if prev is not None:
            flat = limit_speed(flat, prev)
        prev = {k: v.copy() for k, v in flat.items()}
        frames.append({"pose": unflatten(flat, like), "root": [float(c) for c in root], "yaw": yaw})
    return frames


def save(frames, path, name):
    with open(path, "w") as f:
        json.dump({"name": name, "fps": FPS, "frames": frames}, f)
