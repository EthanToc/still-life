# Builds the sitter's sculpted body in Blender from the same bones the game
# uses (scripts/poses.gd), skins it to a matching armature and exports a .glb.
#   blender -b --factory-startup --python tools/blender/build_creature.py -- --out=<dir>
# Writes <dir>/creature_body.glb, <dir>/creature_body.blend and <dir>/rig.json
# (bone names, rest joints, which game chain each bone follows).
#
# Everything is built in Godot space (Y up, front = +Z) and converted to
# Blender space (Z up, front = -Y) at the end: (x, y, z) -> (x, -z, y).

import bpy, bmesh, json, math, os, sys
from mathutils import Vector, Matrix, Quaternion

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = next((a[6:] for a in ARGS if a.startswith("--out=")), os.path.join(os.getcwd(), "creature_out"))
VOXEL = float(next((a[8:] for a in ARGS if a.startswith("--voxel=")), "0.0026"))
TRIS = int(next((a[7:] for a in ARGS if a.startswith("--tris=")), "26000"))
os.makedirs(OUT, exist_ok=True)

# ---------------------------------------------------------------- bones
SPINE, NECK = 0.24, 0.15
THIGH, SHIN, FOOT = 0.62, 0.6, 0.24
UPPER, FORE, HAND = 0.56, 0.56, 0.2
UP = Vector((0, 1, 0))
G_FORWARD = Vector((0, 0, -1))  # Godot's Vector3.FORWARD


def gb(v):
    """Godot space -> Blender space."""
    return Vector((v.x, -v.z, v.y))


def chain(start, dirs, seg):
    pts = [start.copy()]
    p = start.copy()
    for d in dirs:
        p = p + Vector(d).normalized() * seg
        pts.append(p)
    return pts


def frame(fwd, up):
    """Columns x, y, z with z along fwd and y as near up as it can be."""
    z = fwd.normalized()
    x = up.cross(z)
    if x.length < 0.01:
        x = Vector((1, 0, 0))
    x.normalize()
    y = z.cross(x).normalized()
    return x, y, z


def rot(v, axis, ang):
    return Quaternion(axis.normalized(), ang) @ v


def fingers(s, arm, spread, curl):
    """Port of CreatureBody._fingers: five fingers, joints [base, k, k2, end]."""
    wrist, tip = arm[2], arm[3]
    d = (tip - wrist).normalized()
    side = d.cross(UP)
    if side.length < 0.1:
        side = d.cross(G_FORWARD)
    side.normalize()
    bend = side.cross(d).normalized()
    LEN = [0.7, 0.95, 1.0, 0.9, 0.6]
    out = []
    for f in range(5):
        a = (f - 2) * spread * 0.22
        dr = rot(d, bend, a)
        base = tip + side * (f - 2) * 0.012 * (1.0 if s == 0 else -1.0)
        l = LEN[f]
        k = base + dr * 0.14 * l
        dr2 = rot(dr, side, curl * (0.8 + 0.1 * f))
        k2 = k + dr2 * 0.12 * l
        dr3 = rot(dr2, side, curl * 0.9)
        e = k2 + dr3 * 0.09 * l
        out.append([base, k, k2, e])
    return out, side, bend


def rest_pose():
    """A relaxed A-pose with the game's exact bone lengths (Godot space)."""
    sp0 = Vector((0, 1.12, 0))
    spine = chain(sp0, [(0, 1, 0.04), (0, 1, 0.1), (0, 1, 0.22)], SPINE)
    chest = spine[3]
    neck = chain(chest, [(0, 0.75, 0.66), (0, 0.35, 0.94)], NECK)
    p = {"spine": spine, "neck": neck, "head_dir": Vector((0, -0.08, 1)).normalized(),
         "head_up": Vector((0, 1, 0.08)).normalized(), "jaw": 0.0,
         "chest_fwd": Vector((0, 0, 1)), "chest_r": Vector((0.17, 0.22, 0.12)),
         "belly_r": Vector((0.12, 0.1, 0.09)), "spread": [1.0, 1.0], "curl": [0.15, 0.15]}
    p["cloak_o"] = chest + Vector((0, -0.05, -0.12))
    arms, legs = [], []
    for s in (-1.0, 1.0):
        sh = chest + Vector((s * 0.2, 0.02, -0.06))
        a = [sh]
        for d, l in (((s * 0.42, -0.9, 0.0), UPPER), ((s * 0.3, -0.94, 0.14), FORE), ((s * 0.18, -0.97, 0.16), HAND)):
            a.append(a[-1] + Vector(d).normalized() * l)
        arms.append(a)
        hip = sp0 + Vector((s * 0.13, -0.03, 0))
        g = [hip]
        for d, l in (((s * 0.1, -1, 0.07), THIGH), ((s * 0.04, -1, -0.08), SHIN), ((s * 0.1, -0.3, 1), FOOT)):
            g.append(g[-1] + Vector(d).normalized() * l)
        legs.append(g)
    p["arms"], p["legs"] = arms, legs
    # the six back ribs fanned wide (Poses.ribs_mode "mane"), so each is
    # modelled and skinned on its own; folded, they would fuse together
    p["cloak"] = [Vector((math.cos(math.pi * (0.08 + 0.84 * i / 5)) * 1.2, math.sin(math.pi * (0.08 + 0.84 * i / 5)) + 0.25, -0.25)) for i in range(6)]
    p["cloak_len"], p["rib_curl"] = 1.0, 0.05
    return p


def rib_joints(p):
    """Root, middle and tip of each back rib, as CreatureBody.apply places them."""
    mo = p["cloak_o"]
    ln = p.get("cloak_len", 0.75)
    curl = p.get("rib_curl", 0.0)
    cf = frame(p["chest_fwd"], UP)[2]
    out = []
    for i in range(6):
        d = Vector(p["cloak"][i]).normalized()
        mid = mo + d * ln * 0.6
        hook = (d + (cf - d * d.dot(cf)) * curl * 1.4 + Vector((0, -1, 0)) * curl * 0.5).normalized()
        out.append((mo, mid, mid + hook * ln * 0.45))
    return out


def head_frame(p):
    """Skull centre, its frame, and the jaw hinge, as CreatureBody.apply places them."""
    hx, hy, hz = frame(p["head_dir"], p["head_up"])
    hc = p["neck"][2] + hz * 0.05 + hy * 0.04
    hinge = hc - hy * 0.07
    return hc, (hx, hy, hz), hinge


def jaw_frame(hb, jaw):
    hx, hy, hz = hb
    a = math.radians(8.0 + 50.0 * jaw)
    return hx, rot(hy, hx, a), rot(hz, hx, a)


SIDE = {0: ".R", 1: ".L"}  # arms[0]/legs[0] are at -x: the creature's right


def bone_list(p):
    """(name, head, tail, parent, roll_up, radius, region) in Godot space."""
    sp, nk = p["spine"], p["neck"]
    hc, hb, hinge = head_frame(p)
    jb = jaw_frame(hb, p.get("jaw", 0.0))
    B = []
    B.append(("spine_0", sp[0], sp[1], None, p["chest_fwd"], 0.13, "torso"))
    B.append(("spine_1", sp[1], sp[2], "spine_0", p["chest_fwd"], 0.13, "torso"))
    B.append(("spine_2", sp[2], sp[3], "spine_1", p["chest_fwd"], 0.15, "torso"))
    B.append(("neck_0", nk[0], nk[1], "spine_2", UP, 0.05, "spine"))
    B.append(("neck_1", nk[1], nk[2], "neck_0", UP, 0.05, "spine"))
    B.append(("head", nk[2], nk[2] + hb[2] * 0.22, "neck_1", hb[1], 0.12, "head"))
    B.append(("jaw", hinge, hinge + jb[2] * 0.16, "head", jb[1], 0.06, "head"))
    for i in (0, 1):
        sfx = SIDE[i]
        a, g = p["arms"][i], p["legs"][i]
        B.append(("clavicle" + sfx, sp[3], a[0], "spine_2", UP, 0.07, "torso"))
        B.append(("upperarm" + sfx, a[0], a[1], "spine_2", p["chest_fwd"], 0.045, "limbs"))
        B.append(("forearm" + sfx, a[1], a[2], "upperarm" + sfx, p["chest_fwd"], 0.033, "limbs"))
        B.append(("hand" + sfx, a[2], a[3], "forearm" + sfx, p["chest_fwd"], 0.03, "hands"))
        fp, side, bend = fingers(i, a, p["spread"][i], p["curl"][i])
        for f in range(5):
            par = "hand" + sfx
            for k in range(3):
                n = "finger_%d_%d%s" % (f, k, sfx)
                B.append((n, fp[f][k], fp[f][k + 1], par, bend, 0.011, "hands"))
                par = n
        B.append(("hip" + sfx, sp[0], g[0], "spine_0", p["chest_fwd"], 0.08, "torso"))
        B.append(("thigh" + sfx, g[0], g[1], "spine_0", p["chest_fwd"], 0.066, "limbs"))
        B.append(("shin" + sfx, g[1], g[2], "thigh" + sfx, p["chest_fwd"], 0.042, "limbs"))
        B.append(("foot" + sfx, g[2], g[3], "shin" + sfx, UP, 0.038, "hands"))
    for i, (mo, mid, tip) in enumerate(rib_joints(p)):
        B.append(("rib_%d_0" % i, mo, mid, "spine_2", p["chest_fwd"], 0.03, "ribs"))
        B.append(("rib_%d_1" % i, mid, tip, "spine_2", p["chest_fwd"], 0.02, "ribs"))
    return B


def rib_shapes(p):
    """The six grafted back ribs, one Sculpt each: knuckled at the bend,
    thinning to a hooked point."""
    out = []
    for mo, mid, tip in rib_joints(p):
        S = Sculpt()
        root = mo + (mid - mo).normalized() * 0.03
        S.tube([root, root.lerp(mid, 0.5), mid], [0.026, 0.021, 0.018], seg=10)
        S.ell(mid, (0.022, 0.022, 0.022), seg=10)
        S.tube([mid, mid.lerp(tip, 0.6), tip], [0.016, 0.011, 0.005], seg=10)
        out.append(S)
    return out


# ---------------------------------------------------------------- shapes
# Each shape is a closed mesh added to one bmesh; the whole lot is voxel
# remeshed into one skin, so overlaps fuse into smooth flesh.

_UNIT = {}


def unit_sphere(seg):
    """Vertices and faces of a unit UV sphere, made once per resolution."""
    if seg not in _UNIT:
        import numpy as np
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=max(8, seg // 2), radius=1.0)
        v = np.array([x.co[:] for x in bm.verts])
        f = [tuple(x.index for x in fc.verts) for fc in bm.faces]
        bm.free()
        _UNIT[seg] = (v, f)
    return _UNIT[seg]


class Part:
    """Shapes gathered as arrays (bmesh ops slow down as the mesh grows)."""
    def __init__(self):
        self.verts = []
        self.faces = []
        self.n = 0
        self.marks = []

    def mark(self, label):
        """Everything added since the last mark is one named piece (shown one by one when built live)."""
        self.marks.append((label, len(self.verts), len(self.faces), self.n))

    def pieces(self):
        """(label, Part) for each marked piece."""
        out, prev = [], (0, 0, 0)
        for label, nv, nf, n in self.marks:
            q = Part()
            q.verts = self.verts[prev[0]:nv]
            q.faces = [tuple(i - prev[2] for i in fc) for fc in self.faces[prev[1]:nf]]
            q.n = n - prev[2]
            out.append((label, q))
            prev = (nv, nf, n)
        return out

    def add(self, v, f):
        self.verts.append(v)
        self.faces.extend(tuple(i + self.n for i in fc) for fc in f)
        self.n += len(v)


class Sculpt:
    def __init__(self):
        self.bm = Part()
        self.cut = Part()   # carved out of the head afterwards (eye sockets, nostrils)

    def ell(self, c, r, basis=None, bm=None, seg=20):
        """Ellipsoid at c with radii r along the basis columns (Godot space)."""
        import numpy as np
        bm = bm or self.bm
        x, y, z = basis or (Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)))
        uv, uf = unit_sphere(seg)
        M = np.array([list(x * r[0]), list(y * r[1]), list(z * r[2])])  # rows: what unit x, y, z become
        g = uv @ M + np.array(list(c))
        bm.add(np.stack([g[:, 0], -g[:, 2], g[:, 1]], axis=1), uf)

    def tube(self, pts, radii, flat=1.0, side=None, seg=14):
        """A tapered tube along pts with round ends; `flat` squashes it along `side`'s normal."""
        n = len(pts)
        for i in range(n - 1):
            a, b = pts[i], pts[i + 1]
            ra, rb = radii[i], radii[i + 1]
            steps = max(2, int((b - a).length / (min(ra, rb) * 0.9)) + 1)
            for k in range(steps + 1):
                t = k / steps
                c = a.lerp(b, t)
                r = ra + (rb - ra) * t
                if flat == 1.0 or side is None:
                    self.ell(c, (r, r, r), seg=seg)
                else:
                    d = (b - a).normalized()
                    sx = (side - d * side.dot(d)).normalized()
                    sy = d.cross(sx).normalized()
                    self.ell(c, (r, r * 0.9, r * flat), (sx, d, sy), seg=seg)

    def arc_on(self, c, r, basis, pts_uv, thick):
        """A ridge (rib, tendon) lying on an ellipsoid's surface: pts_uv are
        (theta, height) pairs; theta 0 = back, pi/2 = side, pi = front."""
        x, y, z = basis
        pts = []
        for th, h, side in pts_uv:
            ry = max(0.0, 1.0 - (h / r[1]) ** 2)
            k = math.sqrt(ry)
            pts.append(c + x * (side * math.sin(th) * r[0] * k) + y * h + z * (-math.cos(th) * r[2] * k))
        self.tube(pts, [thick] * len(pts), seg=8)


def build_body(p):
    S = Sculpt()
    sp, nk = p["spine"], p["neck"]
    pelvis, chest = sp[0], sp[3]
    up = (chest - pelvis).normalized()
    fwd = p["chest_fwd"]
    cb = frame(fwd - up * fwd.dot(up), up)
    cx, cy, cz = cb
    cr = p["chest_r"]
    cc = chest - cy * cr.y * 0.75 + cz * cr.z * 0.45

    # --- ribcage: an egg, narrow at the shoulders, widest low, then pinched in
    S.ell(cc + cy * 0.05, (0.145, 0.16, 0.105), cb)
    S.ell(cc - cy * 0.07, (0.158, 0.13, 0.112), cb)
    S.ell(cc + cy * 0.15 - cz * 0.02, (0.17, 0.06, 0.085), cb)   # shoulder girdle
    S.bm.mark('ribcage')
    # ribs standing out of the skin: six a side, sloping down to the front
    rr = (0.152, 0.2, 0.113)
    for k in range(6):
        h0 = 0.1 - k * 0.042
        for s in (-1.0, 1.0):
            pts = []
            for j in range(9):
                th = 0.35 + j * (2.35 / 8)
                pts.append((th, h0 - 0.055 * (th / math.pi) - 0.008 * k * (th / math.pi), s))
            S.arc_on(cc - cy * 0.02, rr, cb, pts, 0.0075 + 0.0012 * (k < 4))
    S.bm.mark('ribs')
    # sternum and the hollow under it
    S.tube([cc + cy * 0.15 + cz * 0.095, cc - cy * 0.06 + cz * 0.11], [0.014, 0.011])
    # collarbones
    notch = cc + cy * 0.16 + cz * 0.085
    for i in (0, 1):
        sh = p["arms"][i][0]
        S.tube([notch, notch.lerp(sh, 0.5) + cy * 0.015, sh], [0.012, 0.011, 0.016])
    # shoulder blades, and the six knobs on them the mantle ribs grow from
    for s in (-1.0, 1.0):
        S.ell(cc + cx * s * 0.085 + cy * 0.06 - cz * 0.1, (0.065, 0.085, 0.022), cb)
    mo = p["cloak_o"]
    for i in range(6):
        a = (i - 2.5) * 0.32
        S.ell(mo + cx * math.sin(a) * 0.11 + cy * (math.cos(a) * 0.05 - 0.03) - cz * 0.012, (0.024, 0.024, 0.02), cb, seg=12)
    S.bm.mark("breastbone, collarbones, shoulder blades and the mantle's roots")
    # waist: wasted, the belly sucked in under the ribs
    S.tube([sp[0] + up * 0.02, sp[1], sp[2]], [0.085, 0.07, 0.09])
    S.ell(pelvis + up * 0.09 + cz * 0.01, (0.1, 0.085, 0.07), cb)
    # pelvis and the points of the hips
    S.ell(pelvis - up * 0.02, (0.13, 0.08, 0.085), cb)
    for s in (-1.0, 1.0):
        S.ell(pelvis + cx * s * 0.115 + up * 0.04 + cz * 0.03, (0.028, 0.04, 0.035), cb, seg=12)
    S.bm.mark('waist and pelvis')
    # backbone knobs from the tailbone up
    for i in range(3):
        for t in (0.0, 0.5):
            c = sp[i].lerp(sp[i + 1], t)
            S.ell(c - cz * (0.065 if i < 2 else 0.1) * (1.0 if i < 2 else 0.9), (0.018, 0.016, 0.02), cb, seg=10)

    S.bm.mark('backbone')
    # --- neck: long, corded, the windpipe showing
    S.tube([nk[0] - cz * 0.02, nk[1], nk[2]], [0.05, 0.04, 0.038])
    hc, hb, hinge = head_frame(p)
    hx, hy, hz = hb
    for s in (-1.0, 1.0):
        # the cords from behind the jaw down the sides of the throat
        ear = hc + hx * s * 0.045 - hy * 0.06 - hz * 0.05
        low = nk[0] + cx * s * 0.032 + cz * 0.025
        S.tube([ear, ear.lerp(low, 0.5) + hx * s * 0.006, low], [0.012, 0.011, 0.013], seg=10)
    S.tube([notch + cz * 0.005, (nk[1] + nk[2]) * 0.5 - hy * 0.035], [0.013, 0.012], seg=10)
    for i in range(2):
        for t in (0.3, 0.8):
            c = nk[i].lerp(nk[i + 1], t)
            d = (nk[i + 1] - nk[i]).normalized()
            back = (UP - d * UP.dot(d)).normalized()
            S.ell(c + back * 0.04, (0.014, 0.014, 0.014), seg=10)

    S.bm.mark('neck')
    # --- head: a long narrow skull, the face drawn out, deep sockets
    S.ell(hc - hz * 0.035 + hy * 0.02, (0.08, 0.092, 0.11), hb)          # cranium
    S.ell(hc + hz * 0.055 - hy * 0.015, (0.064, 0.07, 0.105), hb)        # face
    S.ell(hc + hz * 0.1 - hy * 0.045, (0.05, 0.035, 0.075), hb)          # upper jaw / muzzle
    S.ell(hc + hz * 0.09 + hy * 0.045, (0.075, 0.062, 0.075), hb)         # brow mass the eyes sit in
    for s in (-1.0, 1.0):
        S.tube([hc + hx * s * 0.018 + hy * 0.068 + hz * 0.125, hc + hx * s * 0.07 + hy * 0.05 + hz * 0.09], [0.016, 0.012])  # brow
        S.ell(hc + hx * s * 0.06 - hy * 0.005 + hz * 0.07, (0.018, 0.014, 0.045), hb, seg=12)  # cheekbone
        S.ell(hc + hx * s * 0.072 - hy * 0.035 - hz * 0.02, (0.012, 0.03, 0.018), hb, seg=10)  # jaw muscle
    S.tube([hc + hy * 0.06 + hz * 0.13, hc - hy * 0.005 + hz * 0.165], [0.011, 0.014], seg=10)  # nose ridge
    eo = [Vector((-0.042, 0.035, 0.13)), Vector((0.042, 0.035, 0.13))]  # two eyes (Ethan: the third felt alien)
    eyes = [hc + hx * e.x + hy * e.y + hz * e.z for e in eo]
    for e in eyes:
        S.ell(e + hz * 0.012, (0.03, 0.026, 0.026), hb, bm=S.cut)
    for s in (-1.0, 1.0):
        S.ell(hc + hx * s * 0.009 - hy * 0.012 + hz * 0.172, (0.005, 0.009, 0.01), hb, bm=S.cut, seg=10)
    S.ell(hc - hy * 0.07 + hz * 0.13, (0.045, 0.012, 0.06), hb, bm=S.cut)  # the mouth slit under the muzzle

    S.bm.mark('skull')
    # --- arms: wasted, knobbed, long hands
    for i, s in ((0, -1.0), (1, 1.0)):
        a = p["arms"][i]
        d0 = (a[1] - a[0]).normalized()
        d1 = (a[2] - a[1]).normalized()
        S.ell(a[0] + d0 * 0.045, (0.04, 0.075, 0.037), (cx, d0, cz))                              # deltoid
        S.tube([nk[0] - cz * 0.035, a[0].lerp(nk[0], 0.35) - cz * 0.03, a[0] - cz * 0.01], [0.04, 0.034, 0.03])  # trapezius
        S.tube([a[0], a[0].lerp(a[1], 0.5), a[1]], [0.044, 0.032, 0.03])
        S.ell(a[0].lerp(a[1], 0.42) + cz * 0.015, (0.026, 0.1, 0.024), (cx, d0, cz))              # biceps
        S.ell(a[0].lerp(a[1], 0.35) - cz * 0.018, (0.028, 0.12, 0.024), (cx, d0, cz))             # triceps
        S.ell(a[1] - cz * 0.012, (0.03, 0.034, 0.03))                                              # elbow
        S.tube([a[1], a[1].lerp(a[2], 0.45), a[2]], [0.03, 0.024, 0.02])
        S.ell(a[1].lerp(a[2], 0.22) + cz * 0.008, (0.022, 0.09, 0.02), (cx, d1, cz))              # forearm muscle
        S.ell(a[2], (0.024, 0.02, 0.019))                                                          # wrist
        fp, side, bend = fingers(i, a, p["spread"][i], p["curl"][i])
        S.tube([a[2], a[2].lerp(a[3], 0.6), a[3]], [0.02, 0.026, 0.024], flat=0.42, side=side)  # palm
        for f in range(5):
            j = fp[f]
            S.ell(j[0], (0.012, 0.012, 0.012), seg=12)                                            # knuckle
            S.tube(j, [0.0095, 0.0085, 0.007, 0.0055], seg=10)
            S.ell(j[1], (0.0105, 0.0105, 0.0105), seg=10)
            S.ell(j[2], (0.009, 0.009, 0.009), seg=10)

    S.bm.mark('arms and hands')
    # --- legs: thin, the knees and ankles bigger than the meat between
    for i, s in ((0, -1.0), (1, 1.0)):
        g = p["legs"][i]
        d0 = (g[1] - g[0]).normalized()
        d1 = (g[2] - g[1]).normalized()
        S.tube([g[0] + up * 0.03, g[0].lerp(g[1], 0.5), g[1]], [0.07, 0.05, 0.036])
        S.ell(g[0].lerp(g[1], 0.45) + cz * 0.02, (0.04, 0.16, 0.035), (cx, d0, cz))               # quads
        S.ell(g[0].lerp(g[1], 0.4) - cz * 0.022 + cx * s * 0.01, (0.035, 0.15, 0.03), (cx, d0, cz))  # hamstring
        S.ell(g[1] + cz * 0.022, (0.026, 0.03, 0.018))                                             # kneecap
        for t in (-1.0, 1.0):
            S.ell(g[1] + cx * t * 0.022 - cz * 0.004, (0.022, 0.03, 0.028), seg=12)                # knuckles of the knee
        S.tube([g[1], g[1].lerp(g[2], 0.5), g[2]], [0.034, 0.026, 0.02])
        S.tube([g[1] + cz * 0.022 - d1 * 0.03, g[1].lerp(g[2], 0.85) + cz * 0.014], [0.012, 0.009], seg=10)  # shinbone
        S.ell(g[1].lerp(g[2], 0.3) - cz * 0.02, (0.026, 0.11, 0.028), (cx, d1, cz))               # calf
        for t in (-1.0, 1.0):
            S.ell(g[2] + cx * t * 0.02, (0.012, 0.014, 0.012), seg=10)                              # ankle knobs
        S.ell(g[2] - cz * 0.025 - up * 0.02, (0.022, 0.028, 0.03))                                  # heel
        fd = (g[3] - g[2]).normalized()
        fs = fd.cross(UP).normalized()
        S.tube([g[2], g[2].lerp(g[3], 0.5), g[3]], [0.024, 0.026, 0.022], flat=0.55, side=fs)
        for t in range(4):
            off = (t - 1.5) * 0.013
            tip = g[3] + fd * (0.05 - abs(t - 1.5) * 0.008) + fs * off * 1.5 - up * 0.01
            S.tube([g[3] + fs * off, tip], [0.01, 0.0065], seg=10)
    S.bm.mark("legs and feet")
    return S, eyes


def jaw_shapes(p):
    """The lower jaw, its own piece so the mouth can hang open."""
    S = Sculpt()
    hc, hb, hinge = head_frame(p)
    jx, jy, jz = jaw_frame(hb, p.get("jaw", 0.0))
    S.ell(hinge + jz * 0.065 - jy * 0.006, (0.05, 0.02, 0.085), (jx, jy, jz))
    for s in (-1.0, 1.0):
        S.tube([hinge + jx * s * 0.05 + jy * 0.02, hinge + jx * s * 0.045 + jz * 0.06, hinge + jx * s * 0.02 + jz * 0.135 - jy * 0.006], [0.014, 0.012, 0.012], seg=10)
    S.ell(hinge + jz * 0.145 - jy * 0.012, (0.02, 0.016, 0.016), (jx, jy, jz), seg=12)  # chin
    return S


def teeth(p):
    """Thin uneven teeth along both jaws (not remeshed: kept sharp)."""
    bm = bmesh.new()
    hc, hb, hinge = head_frame(p)
    hx, hy, hz = hb
    jx, jy, jz = jaw_frame(hb, p.get("jaw", 0.0))
    import random
    rnd = random.Random(7)
    def tooth(base, down, ln, r):
        ret = bmesh.ops.create_cone(bm, cap_ends=True, segments=5, radius1=r, radius2=0.0005, depth=ln)
        z = down.normalized()
        x = z.cross(Vector((1, 0, 0)) if abs(z.x) < 0.9 else Vector((0, 1, 0))).normalized()
        y = z.cross(x)
        for v in ret["verts"]:
            q = v.co.copy()
            v.co = gb(base + x * q.x + y * q.y + z * (q.z + ln * 0.5))
    for k in range(11):
        u = (k - 5) / 5.0
        top = hc - hy * 0.058 + hz * (0.165 - 0.05 * u * u) + hx * u * 0.038
        tooth(top, -hy + hz * 0.15, 0.012 + rnd.random() * 0.01, 0.0032)
        bot = hinge + jz * (0.13 - 0.05 * u * u) + jx * u * 0.034 + jy * 0.01
        tooth(bot, jy + jz * 0.1, 0.009 + rnd.random() * 0.008, 0.0028)
    return bm


# ---------------------------------------------------------------- blender

def clear(live=False):
    if not live:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        return
    # live: keep the open window, just empty the scene
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)


def mesh_obj(name, bm):
    me = bpy.data.meshes.new(name)
    if isinstance(bm, Part):
        import numpy as np
        v = np.concatenate(bm.verts) if bm.verts else np.zeros((0, 3))
        me.from_pydata(v.tolist(), [], bm.faces)
        me.update()
    else:
        bm.to_mesh(me)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def apply_mods(ob):
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.view_layer.objects:
        o.select_set(o == ob)
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def remesh(ob, voxel, smooth=3, cut=None, noise=0.0):
    m = ob.modifiers.new("remesh", "REMESH")
    m.mode = "VOXEL"
    m.voxel_size = voxel
    m.adaptivity = 0.0
    m.use_smooth_shade = True
    apply_mods(ob)
    if cut is not None:
        b = ob.modifiers.new("cut", "BOOLEAN")
        b.operation = "DIFFERENCE"
        b.object = cut
        b.solver = "EXACT"
        apply_mods(ob)
        m = ob.modifiers.new("remesh2", "REMESH")
        m.mode = "VOXEL"
        m.voxel_size = voxel
        m.adaptivity = 0.0
        apply_mods(ob)
    if smooth:
        sm = ob.modifiers.new("smooth", "LAPLACIANSMOOTH")
        sm.lambda_factor = 0.6
        sm.iterations = smooth
        sm.use_volume_preserve = True
        apply_mods(ob)
    if noise > 0.0:
        tex = bpy.data.textures.new("skin_noise", "CLOUDS")
        tex.noise_scale = 0.035
        tex.noise_depth = 3
        d = ob.modifiers.new("lumps", "DISPLACE")
        d.texture = tex
        d.texture_coords = "GLOBAL"
        d.strength = noise
        d.mid_level = 0.5
        apply_mods(ob)


def decimate(ob, tris):
    n = sum(len(pl.vertices) - 2 for pl in ob.data.polygons)
    if n > tris:
        d = ob.modifiers.new("dec", "DECIMATE")
        d.ratio = tris / n
        apply_mods(ob)
    for pl in ob.data.polygons:
        pl.use_smooth = True


def build_armature(bones):
    arm = bpy.data.armatures.new("rig")
    ob = bpy.data.objects.new("creature_rig", arm)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, h, t, par, rollv, _r, _reg in bones:
        eb = arm.edit_bones.new(name)
        eb.head = gb(h)
        eb.tail = gb(t)
        eb.align_roll(gb(rollv))
        if par:
            eb.parent = arm.edit_bones[par]
            eb.use_connect = (arm.edit_bones[par].tail - eb.head).length < 1e-4
    bpy.ops.object.mode_set(mode="OBJECT")
    return ob


def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (p - (a + ab * t)).length


def skin(ob, rig, bones, only=None, smooth_iters=4):
    """Weights from distance to each bone, measured in that bone's own
    thickness, so a finger never pulls on the hip next to it."""
    import numpy as np
    me = ob.data
    names = [b[0] for b in bones]
    use = [i for i, b in enumerate(bones) if only is None or b[0] in only]
    segs = [(gb(bones[i][1]), gb(bones[i][2]), bones[i][5]) for i in use]
    nv = len(me.vertices)
    W = np.zeros((nv, len(use)), dtype=np.float64)
    for vi, v in enumerate(me.vertices):
        co = v.co
        for k, (a, b, r) in enumerate(segs):
            dn = seg_dist(co, a, b) / r
            W[vi, k] = 1.0 / (dn ** 6 + 1e-6)
    # keep the four strongest, then smooth over the surface
    if W.shape[1] > 4:
        cut = np.sort(W, axis=1)[:, -4][:, None]
        W[W < cut] = 0.0
    W /= W.sum(axis=1, keepdims=True)
    nbr = [[] for _ in range(nv)]
    for e in me.edges:
        a, b = e.vertices
        nbr[a].append(b)
        nbr[b].append(a)
    for _ in range(smooth_iters):
        W2 = W.copy()
        for vi in range(nv):
            if nbr[vi]:
                W2[vi] = W[vi] * 0.5 + W[nbr[vi]].mean(axis=0) * 0.5
        W = W2
    W[W < 0.02] = 0.0
    W /= W.sum(axis=1, keepdims=True)
    for k, i in enumerate(use):
        vg = ob.vertex_groups.new(name=names[i])
        idx = np.nonzero(W[:, k])[0]
        for vi in idx:
            vg.add([int(vi)], float(W[vi, k]), "REPLACE")
    mod = ob.modifiers.new("rig", "ARMATURE")
    mod.object = rig
    ob.parent = rig
    return W, use


def regions(ob, bones, W, use, mats):
    """Each face goes to the region (torso, spine, head, limbs, hands) of the
    bone that moves it most, so disguises can recolour them the same way."""
    import numpy as np
    order = list(mats.keys())
    ob.data.materials.clear()  # the remesh and cut leave an empty slot behind
    for m in order:
        ob.data.materials.append(mats[m])
    dom = W.argmax(axis=1)
    for pl in ob.data.polygons:
        vs = list(pl.vertices)
        votes = {}
        for v in vs:
            reg = bones[use[dom[v]]][6]
            votes[reg] = votes.get(reg, 0) + 1
        pl.material_index = order.index(max(votes, key=votes.get))


def cavity(ob):
    """Dark in the creases (between ribs, under the brow), light on the
    knuckles: a vertex colour the game's shader can multiply in (red).
    Also what the shader needs to pin its texture to the skin."""
    import numpy as np
    me = ob.data
    nv = len(me.vertices)
    co = np.array([v.co[:] for v in me.vertices])
    me.calc_normals_split() if hasattr(me, "calc_normals_split") else None
    no = np.array([v.normal[:] for v in me.vertices])
    acc = np.zeros((nv, 3))
    cnt = np.zeros(nv)
    el = 0.0
    for e in me.edges:
        a, b = e.vertices
        acc[a] += co[b]; acc[b] += co[a]
        cnt[a] += 1; cnt[b] += 1
        el += np.linalg.norm(co[a] - co[b])
    el /= max(len(me.edges), 1)
    mean = acc / np.maximum(cnt, 1)[:, None]
    c = ((mean - co) * no).sum(axis=1) / el   # + = concave
    # widen the effect a little
    nbr = [[] for _ in range(nv)]
    for e in me.edges:
        a, b = e.vertices
        nbr[a].append(b); nbr[b].append(a)
    for _ in range(3):
        c = np.array([(c[i] + c[nbr[i]].mean()) * 0.5 if nbr[i] else c[i] for i in range(nv)])
    shade = np.clip(1.0 - c * 4.5, 0.32, 1.1) / 1.1
    if hasattr(me, "color_attributes"):
        ca = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")  # linear: exported as is
    else:
        ca = me.vertex_colors.new(name="Col")
    # green: which face the game's shader projects its pixel texture from
    # (x, y or z of the modelled normal, Godot space), so the texture sits
    # on the skin as the body moves instead of crawling over it
    ax = np.abs(no[:, [0, 2, 1]]).argmax(axis=1) * 0.5
    for i in range(nv):
        s = float(shade[i])
        ca.data[i].color = (s, float(ax[i]), 0.0, 1.0)
    # where each vertex was when modelled (Godot space): UV = x, y (the
    # glTF export flips v), UV2.x = z
    uv0 = me.uv_layers.new(name="rest_xy")
    uv1 = me.uv_layers.new(name="rest_z")
    for lp in me.loops:
        x, y, z = co[lp.vertex_index]
        uv0.data[lp.index].uv = (x, z)
        uv1.data[lp.index].uv = (-y, 0.0)


def material(name, rgb, use_vcol=True):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.62
    for key in ("Subsurface Weight", "Subsurface"):
        if key in bsdf.inputs:
            bsdf.inputs[key].default_value = 0.08
            break
    if use_vcol:
        vc = nt.nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "Col"
        mix = nt.nodes.new("ShaderNodeMixRGB")
        mix.blend_type = "MULTIPLY"
        mix.inputs[0].default_value = 1.0
        mix.inputs[1].default_value = (*rgb, 1.0)
        nt.links.new(vc.outputs["Color"], mix.inputs[2])
        nt.links.new(mix.outputs[0], bsdf.inputs["Base Color"])
    return m


def srgb_to_lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


FLESH = tuple(srgb_to_lin(c) for c in (0.46, 0.38, 0.36))


import time
T0 = time.time()


def log(*a):
    print("[%6.1fs]" % (time.time() - T0), *a, flush=True)


def plain(v):
    if isinstance(v, Vector):
        return [v.x, v.y, v.z]
    if isinstance(v, (list, tuple)):
        return [plain(x) for x in v]
    if isinstance(v, dict):
        return {k: plain(x) for k, x in v.items()}
    return v


def build_steps(st, live=False):
    """The build, one visible step at a time: yields a caption after each.
    st collects the objects made. Headless, main() just runs it through."""
    clear(live)
    p = rest_pose()
    bones = bone_list(p)
    rig = build_armature(bones)
    st["rig"], st["pose"] = rig, p
    yield "the skeleton: the game's bones, same lengths"

    S, eyes = build_body(p)
    log("shapes", S.bm.n)
    if live:
        shown = []
        for label, part in S.bm.pieces():
            shown.append(mesh_obj("piece: " + label, part))
            yield label
        for o in shown:
            bpy.data.objects.remove(o)
    body = mesh_obj("creature_body", S.bm)
    if live:
        yield "all the pieces as one lump"

    cut = mesh_obj("cut", S.cut)
    remesh(body, VOXEL, smooth=4, cut=cut, noise=0.0022)
    log("remeshed", len(body.data.vertices))
    bpy.data.objects.remove(cut)
    yield "fused into one skin, sockets and nostrils carved, smoothed, lumps in the flesh"
    decimate(body, TRIS)
    log("decimated", len(body.data.vertices))
    yield "cut down to %d triangles for the game" % TRIS

    J = jaw_shapes(p)
    jaw = mesh_obj("creature_jaw", J.bm)
    remesh(jaw, VOXEL, smooth=3, noise=0.0012)
    decimate(jaw, 1600)

    tb = teeth(p)
    tooth = mesh_obj("creature_teeth", tb)

    eb = Part()
    for e in eyes:
        Sculpt().ell(e, (0.022, 0.022, 0.022), bm=eb, seg=12)
    eye = mesh_obj("creature_eyes", eb)

    mb = Part()
    hc, hb, hinge = head_frame(p)
    Sculpt().ell(hc - hb[1] * 0.06 + hb[2] * 0.08, (0.038, 0.02, 0.065), hb, bm=mb)
    mouth = mesh_obj("creature_mouth", mb)
    yield "jaw, teeth, eyes and the inside of the mouth"

    mats = {r: material("creature_" + r, FLESH) for r in ("torso", "spine", "head", "limbs", "hands")}
    W, use = skin(body, rig, bones, only=[b[0] for b in bones if b[0] != "jaw" and not b[0].startswith("rib_")])
    log("skinned")
    regions(body, bones, W, use, mats)
    cavity(body)
    cavity(jaw)
    jaw.data.materials.append(mats["head"])
    for ob, grp, mname, rgb in ((jaw, "jaw", None, None), (tooth, None, "creature_teeth", (0.62, 0.58, 0.48)),
                                (eye, "head", "creature_eye", (0.86, 0.84, 0.74)), (mouth, None, "creature_mouth", (0.16, 0.03, 0.04))):
        if mname:
            ob.data.materials.append(material(mname, tuple(srgb_to_lin(c) for c in rgb), use_vcol=False))
        for pl in ob.data.polygons:
            pl.use_smooth = True
        if ob is tooth:
            # upper teeth ride the skull, lower ones the jaw
            hg = ob.vertex_groups.new(name="head")
            jg = ob.vertex_groups.new(name="jaw")
            for v in ob.data.vertices:
                g = Vector((v.co.x, v.co.z, -v.co.y))
                (jg if (g - hinge).dot(hb[1]) < -0.012 else hg).add([v.index], 1.0, "REPLACE")
        elif ob is mouth:
            hg = ob.vertex_groups.new(name="head")
            jg = ob.vertex_groups.new(name="jaw")
            for v in ob.data.vertices:
                g = Vector((v.co.x, v.co.z, -v.co.y))
                t = max(0.0, min(1.0, 0.5 - (g - hinge).dot(hb[1]) / 0.04))
                hg.add([v.index], 1.0 - t, "REPLACE")
                jg.add([v.index], t, "REPLACE")
        else:
            vg = ob.vertex_groups.new(name=grp)
            vg.add([v.index for v in ob.data.vertices], 1.0, "REPLACE")
        mod = ob.modifiers.new("rig", "ARMATURE")
        mod.object = rig
        ob.parent = rig

    parts = []
    for i, R in enumerate(rib_shapes(p)):
        o = mesh_obj("rib_%d" % i, R.bm)
        remesh(o, VOXEL, smooth=2, noise=0.001)
        decimate(o, 500)
        skin(o, rig, bones, only=["rib_%d_0" % i, "rib_%d_1" % i], smooth_iters=2)  # each rib moves only with its own bones
        parts.append(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    ribs = parts[0]
    ribs.name = ribs.data.name = "creature_ribs"
    ribs.data.materials.clear()
    ribs.data.materials.append(material("creature_ribs", FLESH))
    cavity(ribs)
    st.update(body=body, jaw=jaw, teeth=tooth, eyes=eye, mouth=mouth, ribs=ribs)
    yield "skinned to the skeleton, creases shaded"

    # rig.json: what the game needs to drive it
    info = {"bones": [{"name": b[0], "parent": b[3], "head": list(gb(b[1])), "tail": list(gb(b[2])),
                        "region": b[6]} for b in bones],
            "side": {"0": SIDE[0], "1": SIDE[1]},
            # the pose the mesh was modelled in (Godot space): the game measures every pose against it
            "rest": plain(p),
            "tris": {o.name: sum(len(pl.vertices) - 2 for pl in o.data.polygons) for o in (body, jaw, tooth, eye, mouth, ribs)}}
    with open(os.path.join(OUT, "rig.json"), "w") as f:
        json.dump(info, f, indent=1)

    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "creature_body.blend"))
    export_glb(rig, os.path.join(OUT, "creature_body.glb"))
    print("BUILT", info["tris"])
    yield "saved creature_body.glb"


def main():
    st = {}
    for caption in build_steps(st):
        log(caption)


def pose_targets(rig, p):
    """Armature-space matrix of every bone for a game pose: its head at its
    joint, pointing at the next, rolled toward the same reference as at
    rest, stretched only where the game lets a bone stretch (hips,
    collarbones, back ribs)."""
    out = {}
    for name, h, t, _par, rollv, _r, _reg in bone_list(p):
        bone = rig.data.bones[name]
        H, T = gb(h), gb(t)
        y = T - H
        ln = y.length
        y.normalize()
        z = gb(rollv)
        z = z - y * z.dot(y)
        if z.length < 1e-3:
            rest = bone.matrix_local.to_3x3()
            z = rest.col[1].rotation_difference(y) @ rest.col[2]
        z.normalize()
        x = y.cross(z).normalized()
        s = ln / bone.length
        m = Matrix.Identity(4)
        for i in range(3):
            m[i][0], m[i][1], m[i][2], m[i][3] = x[i], y[i] * s, z[i], H[i]
        out[name] = m
    return out


def pose_rig(rig, p):
    """Pose the rig to a game pose. This is what the game will do with
    Skeleton3D.set_bone_global_pose. Returns {bone: matrix_basis}."""
    M = pose_targets(rig, p)
    basis = {}
    for pb in rig.pose.bones:
        b = pb.bone
        if b.parent:
            local_rest = b.parent.matrix_local.inverted() @ b.matrix_local
            basis[b.name] = local_rest.inverted() @ M[b.parent.name].inverted() @ M[b.name]
        else:
            basis[b.name] = b.matrix_local.inverted() @ M[b.name]
        pb.matrix_basis = basis[b.name]
    return basis


def export_glb(rig, path):
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    for c in rig.children:
        c.select_set(True)
    bpy.context.view_layer.objects.active = rig
    kw = dict(filepath=path, export_format="GLB", use_selection=True, export_skins=True,
              export_animations=False, export_yup=True, export_apply=False)
    for extra in ({"export_vertex_color": "ACTIVE"}, {"export_colors": True}, {}):
        try:
            bpy.ops.export_scene.gltf(**kw, **extra)
            return
        except TypeError:
            continue


if __name__ == "__main__":
    main()
