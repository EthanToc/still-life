# Builds the real furniture the creature copies (floor lamp, armchair under
# its dust sheet, coat rack with coats, big potted plant, scarecrow) as
# modelled meshes, and exports one .glb per prop.
#   blender -b --factory-startup --python tools/blender/build_props.py -- --out=<dir> [--only=lamp,plant]
# Writes <dir>/<prop>.glb and <dir>/props.blend.
#
# Each prop keeps the size and outline of the primitive one it replaces
# (scripts/props.gd), because the disguises (scripts/poses.gd) are posed to
# match those: a real one and a fake must read alike at a glance.
# Material slots are named after Props.MATS keys; the game swaps in its own
# pixel shader material for each by name.
# Built in Blender space: Z up, the prop's front faces -Y (Godot's +Z).

import bpy, bmesh, math, os, random, sys
from mathutils import Vector, Matrix, noise

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = next((a[6:] for a in ARGS if a.startswith("--out=")), os.path.join(os.getcwd(), "props_out"))
ONLY = next((a[7:].split(",") for a in ARGS if a.startswith("--only=")), None)
os.makedirs(OUT, exist_ok=True)
TAU = math.pi * 2

# viewport colours only (the game uses its own materials by name)
COLS = {"brass": (0.58, 0.46, 0.24), "shade": (0.8, 0.72, 0.56), "wood": (0.42, 0.28, 0.18),
        "wood_dark": (0.27, 0.17, 0.11), "dust_sheet": (0.66, 0.64, 0.58), "coat": (0.5, 0.42, 0.3),
        "coat2": (0.2, 0.22, 0.28), "pot": (0.36, 0.24, 0.17), "leaf": (0.22, 0.38, 0.19),
        "hay": (0.7, 0.55, 0.24), "burlap": (0.5, 0.42, 0.3), "wicker": (0.6, 0.5, 0.32),
        "metal": (0.5, 0.5, 0.48), "black": (0.07, 0.07, 0.08), "soil": (0.15, 0.1, 0.07)}


def mat(name):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        c = COLS.get(name, (0.5, 0.5, 0.5))
        m.diffuse_color = (c[0], c[1], c[2], 1.0)
        m.use_nodes = True
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (c[0], c[1], c[2], 1.0)
        m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.85
    return m


def obj_from_bm(bm, name, material, smooth=True):
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    me.materials.append(mat(material))
    for p in me.polygons:
        p.use_smooth = smooth
    return o


# ------------------------------------------------------------ shape helpers

def lathe(profile, sides=16, wobble=None, name="lathe", material="wood", cap_top=True, cap_bottom=True, smooth=True):
    """Spin a profile [(r, z)] round Z. wobble(theta, z, r) -> new r."""
    bm = bmesh.new()
    rings = []
    for (r, z) in profile:
        ring = []
        for i in range(sides):
            a = TAU * i / sides
            rr = wobble(a, z, r) if wobble else r
            ring.append(bm.verts.new((math.cos(a) * rr, math.sin(a) * rr, z)))
        rings.append(ring)
    for k in range(len(rings) - 1):
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]))
    if cap_bottom and profile[0][0] > 1e-4:
        bm.faces.new(list(reversed(rings[0])))
    if cap_top and profile[-1][0] > 1e-4:
        bm.faces.new(rings[-1])
    return obj_from_bm(bm, name, material, smooth)


def _frames(pts):
    """Parallel-transport frames along a polyline."""
    tans = []
    for i in range(len(pts)):
        a = pts[max(i - 1, 0)]
        b = pts[min(i + 1, len(pts) - 1)]
        tans.append((b - a).normalized())
    up = Vector((0, 0, 1)) if abs(tans[0].z) < 0.9 else Vector((1, 0, 0))
    n = tans[0].cross(up).normalized()
    out = []
    for i, t in enumerate(tans):
        if i > 0:
            n = (n - t * n.dot(t)).normalized()
        out.append((t, n, t.cross(n).normalized()))
    return out


def tube(pts, radii, sides=8, name="tube", material="wood", caps=True, squash=1.0, wobble=None):
    pts = [Vector(p) for p in pts]
    if not isinstance(radii, (list, tuple)):
        radii = [radii] * len(pts)
    bm = bmesh.new()
    rings = []
    for k, (p, (t, n, b)) in enumerate(zip(pts, _frames(pts))):
        ring = []
        for i in range(sides):
            a = TAU * i / sides
            r = radii[k] * (wobble(a, k) if wobble else 1.0)
            ring.append(bm.verts.new(p + n * math.cos(a) * r + b * math.sin(a) * r * squash))
        rings.append(ring)
    for k in range(len(rings) - 1):
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]))
    if caps:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    return obj_from_bm(bm, name, material)


def curve_pts(ctrl, n=12):
    """Catmull-Rom through control points."""
    ctrl = [Vector(c) for c in ctrl]
    P = [ctrl[0] * 2 - ctrl[1]] + ctrl + [ctrl[-1] * 2 - ctrl[-2]]
    out = []
    for s in range(1, len(P) - 2):
        p0, p1, p2, p3 = P[s - 1], P[s], P[s + 1], P[s + 2]
        for i in range(n):
            t = i / n
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    out.append(ctrl[-1])
    return out


def blade(path, widths, normal_hint, name="leaf", material="leaf", fold=0.25, thick=0.004):
    """A leaf: a strip along `path`, `widths` per point, V-folded along the midrib."""
    path = [Vector(p) for p in path]
    bm = bmesh.new()
    rows = []
    for k, p in enumerate(path):
        t = (path[min(k + 1, len(path) - 1)] - path[max(k - 1, 0)]).normalized()
        side = t.cross(Vector(normal_hint)).normalized()
        up = side.cross(t).normalized()
        w = widths[k]
        row = [bm.verts.new(p + side * (-w) + up * (w * fold)),
               bm.verts.new(p + up * (-thick)),
               bm.verts.new(p + side * w + up * (w * fold))]
        rows.append(row)
    for k in range(len(rows) - 1):
        bm.faces.new((rows[k][0], rows[k][1], rows[k + 1][1], rows[k + 1][0]))
        bm.faces.new((rows[k][1], rows[k][2], rows[k + 1][2], rows[k + 1][1]))
    o = obj_from_bm(bm, name, material)
    m = o.modifiers.new("solid", "SOLIDIFY")
    m.thickness = 0.006
    return o


def box(size, at, material, name="box", bevel=0.01, rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    o = obj_from_bm(bm, name, material, smooth=False)
    o.location = at
    o.rotation_euler = rot
    if bevel > 0:
        b = o.modifiers.new("bevel", "BEVEL")
        b.width = bevel
        b.segments = 2
    return o


def displace(o, strength, scale, seed=0.0, axis_w=(1, 1, 1)):
    """Lumpy cloth/organic noise on the vertices, along their normals."""
    me = o.data
    for v in me.vertices:
        p = v.co * (1.0 / scale) + Vector((seed, seed * 1.7, seed * 0.3))
        d = noise.noise(p) * strength
        v.co += Vector((v.normal.x * axis_w[0], v.normal.y * axis_w[1], v.normal.z * axis_w[2])) * d


def apply_all(o):
    bpy.context.view_layer.objects.active = o
    for m in list(o.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def join(objs, name):
    for o in objs:
        o.select_set(False)
    for o in objs:
        apply_all(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = name
    o.data.name = name
    return o


# ------------------------------------------------------------------ props

def floor_lamp():
    """Tall floor lamp (props.gd "lamp"): three splayed feet, a turned brass
    column 1.6 m, a knob at 0.95, a pleated shade 1.64 to 2.0 m."""
    parts = []
    for i in range(3):
        a = TAU * i / 3.0 + math.pi / 2
        d = Vector((math.cos(a), math.sin(a), 0))
        pts = curve_pts([Vector((0, 0, 0.16)) + d * 0.03, Vector((0, 0, 0.1)) + d * 0.14,
                         Vector((0, 0, 0.03)) + d * 0.26, Vector((0, 0, 0.012)) + d * 0.3], 6)
        parts.append(tube(pts, [0.026 - 0.012 * k / len(pts) for k in range(len(pts))], 6, "foot", "brass"))
        parts.append(lathe([(0.0, 0.0), (0.03, 0.0), (0.03, 0.02), (0.0, 0.02)], 8, None, "pad", "black"))
        parts[-1].location = d * 0.3
    # turned column: rings, a long taper, a knob, a collar under the shade
    prof = [(0.0, 0.12), (0.075, 0.12), (0.08, 0.15), (0.055, 0.17), (0.05, 0.22), (0.062, 0.25), (0.05, 0.28),
            (0.03, 0.31), (0.026, 0.85), (0.04, 0.88), (0.075, 0.93), (0.08, 0.96), (0.065, 1.0), (0.03, 1.03),
            (0.024, 1.04), (0.022, 1.6), (0.035, 1.62), (0.035, 1.66), (0.018, 1.68), (0.018, 1.74), (0.0, 1.74)]
    parts.append(lathe(prof, 14, None, "column", "brass"))
    # bulb socket and harp, under the shade
    parts.append(lathe([(0.0, 1.72), (0.022, 1.72), (0.022, 1.78), (0.0, 1.78)], 8, None, "socket", "brass"))
    for s in (-1, 1):
        parts.append(tube(curve_pts([(0, 0, 1.68), (s * 0.06, 0, 1.75), (s * 0.05, 0, 1.92), (0, 0, 1.98)], 5),
                          0.005, 4, "harp", "brass"))
    # pull chain hanging under the shade's edge
    parts.append(tube([(0.12, -0.05, 1.7), (0.13, -0.05, 1.5)], 0.004, 4, "chain", "brass"))
    parts.append(lathe([(0.0, 1.48), (0.012, 1.49), (0.0, 1.52)], 6, None, "bob", "brass"))
    parts[-1].location = (0.13, -0.05, 0)
    # the shade: an open drum, pleated, wider at the bottom, a little crooked
    def pleat(a, z, r):
        return r * (1.0 + 0.035 * abs(math.sin(a * 14)))
    sh = []
    for k in range(9):
        t = k / 8
        sh.append((0.38 - (0.38 - 0.2) * t, 1.64 + 0.36 * t))
    shade = lathe(sh, 56, pleat, "shade", "shade", cap_top=False, cap_bottom=False)
    s = shade.modifiers.new("solid", "SOLIDIFY")
    s.thickness = 0.008
    shade.rotation_euler = (0.03, -0.02, 0)
    parts.append(shade)
    # binding rims top and bottom
    for (r, z) in ((0.385, 1.64), (0.205, 2.0)):
        o = tube([(r, 0, z)] + [(r * math.cos(TAU * i / 40), r * math.sin(TAU * i / 40), z) for i in range(1, 41)],
                 0.007, 4, "rim", "brass", caps=False)
        o.rotation_euler = (0.03, -0.02, 0)
        o.location = (0, 0, 0)
        parts.append(o)
    return join(parts, "lamp")


def armchair():
    """Armchair under a dust sheet (props.gd "armchair": 0.8 wide, seat 0.42,
    back to 1.03, arms 0.66). A wing chair is built, the sheet dropped over
    it as cloth, and only the sheet and the feet are kept."""
    chair = []
    chair.append(box((0.8, 0.72, 0.42), (0, 0.0, 0.21), "wood_dark", "seat", 0.05))
    chair.append(box((0.8, 0.2, 0.64), (0, 0.29, 0.72), "wood_dark", "back", 0.08, (math.radians(-8), 0, 0)))
    for sx in (-1, 1):
        chair.append(box((0.15, 0.7, 0.26), (sx * 0.38, -0.02, 0.54), "wood_dark", "arm", 0.06))
        chair.append(box((0.1, 0.26, 0.26), (sx * 0.39, 0.24, 0.79), "wood_dark", "wing", 0.05))
    chair.append(box((0.62, 0.55, 0.12), (0, -0.04, 0.47), "wood_dark", "cushion", 0.05))
    for o in chair:
        apply_all(o)
        c = o.modifiers.new("col", "COLLISION")
        o.collision.thickness_outer = 0.012
        o.collision.cloth_friction = 6.0
    # floor
    fl = box((4, 4, 0.02), (0, 0, -0.01), "wood_dark", "floor", 0)
    fl.modifiers.new("col", "COLLISION")
    # the sheet: a square of cloth, dropped from above, a little off-centre
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=56, y_subdivisions=56, size=2.1, location=(0.03, -0.04, 1.12))
    sheet = bpy.context.active_object
    sheet.name = "sheet"
    sheet.rotation_euler = (0, 0, math.radians(4))
    sheet.data.materials.append(mat("dust_sheet"))
    cl = sheet.modifiers.new("cloth", "CLOTH")
    cs = cl.settings
    cs.quality = 8
    cs.mass = 0.35
    cs.tension_stiffness = 6
    cs.compression_stiffness = 6
    cs.shear_stiffness = 3
    cs.bending_stiffness = 0.06
    cs.air_damping = 2.0
    cl.collision_settings.use_self_collision = True
    cl.collision_settings.distance_min = 0.008
    cl.collision_settings.self_distance_min = 0.006
    cl.point_cache.frame_start = 1
    cl.point_cache.frame_end = 80
    sc = bpy.context.scene
    for f in range(1, 81):
        sc.frame_set(f)
    bpy.context.view_layer.objects.active = sheet
    bpy.ops.object.modifier_apply(modifier="cloth")
    sc.frame_set(1)
    s = sheet.modifiers.new("solid", "SOLIDIFY")
    s.thickness = 0.008
    s.offset = 1.0
    for p in sheet.data.polygons:
        p.use_smooth = True
    # keep just the feet of the chair, peeking out under the hem
    for o in chair + [fl]:
        bpy.data.objects.remove(o, do_unlink=True)
    feet = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            feet.append(lathe([(0.0, 0.0), (0.022, 0.0), (0.03, 0.06), (0.035, 0.1), (0.0, 0.1)], 8, None,
                              "foot", "wood_dark"))
            feet[-1].location = (sx * 0.34, sy * 0.3, 0)
    return join([sheet] + feet, "armchair")


def coat(top, length, width, material, seed, sleeve_sway=0.0):
    """An old coat hung by its loop: narrow shoulders under the hook, the
    body widening to a flared hem, sleeves hanging at its sides."""
    parts = []
    def body_r(a, z, r):
        k = (top.z - z) / length
        # flatter front to back, folds deepening toward the hem
        f = 1.0 + 0.09 * k * math.sin(a * 7 + seed) + 0.05 * noise.noise(Vector((a * 1.3, z * 4, seed)))
        return r * f
    prof = []
    for k in range(13):
        t = k / 12
        r = width * (0.25 + 0.75 * math.sin(min(t * 3.2, math.pi / 2))) * (1.0 + 0.25 * t)
        prof.append((r, top.z - 0.02 - length * t))
    prof = list(reversed(prof))
    o = lathe(prof, 20, body_r, "coat", material, cap_top=False, cap_bottom=False)
    o.scale = (1.0, 0.55, 1.0)
    o.location = (top.x, top.y, 0)
    sd = o.modifiers.new("solid", "SOLIDIFY")
    sd.thickness = 0.012
    parts.append(o)
    # collar
    c = lathe([(width * 0.3, top.z - 0.1), (width * 0.42, top.z - 0.06), (width * 0.3, top.z)], 16, None, "collar", material,
              False, False)
    c.scale = (1, 0.6, 1)
    c.location = (top.x, top.y, 0)
    sd = c.modifiers.new("solid", "SOLIDIFY")
    sd.thickness = 0.01
    parts.append(c)
    for s in (-1, 1):
        sh = Vector((top.x + s * width * 0.75, top.y, top.z - 0.14))
        pts = curve_pts([sh, sh + Vector((s * 0.03, -0.02, -0.25)), sh + Vector((s * (0.01 + sleeve_sway), -0.05, -0.52))], 5)
        parts.append(tube(pts, [0.06, 0.055, 0.05, 0.05, 0.048, 0.045, 0.045, 0.047, 0.05, 0.05, 0.052][:len(pts)], 8,
                          "sleeve", material))
    return parts


def coat_rack():
    """Coat rack (props.gd "coat_rack": a round foot, a 1.75 m pole, a knob
    at 1.8, two coats hung round 1.3)."""
    parts = []
    parts.append(lathe([(0.0, 0.0), (0.22, 0.0), (0.21, 0.035), (0.17, 0.05), (0.06, 0.07), (0.04, 0.11), (0.0, 0.11)],
                       24, None, "foot", "wood"))
    prof = [(0.0, 0.1), (0.035, 0.1), (0.03, 0.2), (0.028, 1.62), (0.04, 1.66), (0.03, 1.7), (0.03, 1.74),
            (0.05, 1.78), (0.045, 1.83), (0.02, 1.86), (0.0, 1.86)]
    parts.append(lathe(prof, 10, None, "pole", "wood"))
    # hooks: four curled pegs under the knob
    for i in range(4):
        a = TAU * i / 4 + math.pi / 4
        d = Vector((math.cos(a), math.sin(a), 0))
        pts = curve_pts([Vector((0, 0, 1.68)), d * 0.08 + Vector((0, 0, 1.66)), d * 0.13 + Vector((0, 0, 1.7)),
                         d * 0.14 + Vector((0, 0, 1.75))], 4)
        parts.append(tube(pts, 0.011, 6, "hook", "brass"))
    parts += coat(Vector((-0.07, -0.06, 1.66)), 0.95, 0.17, "coat", 1.0, 0.02)
    parts += coat(Vector((0.08, 0.04, 1.69)), 0.8, 0.15, "coat2", 2.7, -0.03)
    o = join(parts, "coat_rack")
    displace(o, 0.004, 0.05, 3.0)
    return o


def plant():
    """Big floor plant (props.gd "plant"): a 0.55 m pot, woody stems, a fan
    of long arching leaves to about 1.6 m."""
    rnd = random.Random(4)
    parts = []
    pot = [(0.0, 0.0), (0.19, 0.0), (0.2, 0.02), (0.235, 0.3), (0.26, 0.47), (0.285, 0.48), (0.29, 0.55),
           (0.265, 0.56), (0.255, 0.5), (0.0, 0.5)]
    parts.append(lathe(pot, 24, None, "pot", "pot"))
    parts.append(lathe([(0.0, 0.5), (0.255, 0.5), (0.25, 0.515), (0.0, 0.515)], 20,
                       lambda a, z, r: r * (1 + 0.02 * math.sin(a * 5)), "soil", "soil"))
    tops = []
    for st in ((-0.06, 0.04, 0.95, 0.15), (0.07, -0.03, 1.05, -0.1), (0.0, 0.05, 1.12, 0.05)):
        base = Vector((st[0], st[1], 0.5))
        top = Vector((st[0] * 2.2 + st[3], st[1] * 1.5, st[2]))
        pts = curve_pts([base, base.lerp(top, 0.5) + Vector((0.02, 0, 0)), top], 5)
        parts.append(tube(pts, [0.02 - 0.008 * k / len(pts) for k in range(len(pts))], 6, "stem", "pot"))
        tops.append(top)
    # leaves: long blades that rise and arch over, drooping at the tips
    for i in range(16):
        a = TAU * i / 16 + rnd.uniform(-0.15, 0.15)
        top = tops[i % 3]
        d = Vector((math.cos(a), math.sin(a), 0))
        L = rnd.uniform(0.55, 0.8)
        rise = rnd.uniform(0.25, 0.55)
        ctrl = [top, top + d * L * 0.3 + Vector((0, 0, rise * 0.8)), top + d * L * 0.65 + Vector((0, 0, rise)),
                top + d * L + Vector((0, 0, rise * 0.45))]
        pts = curve_pts(ctrl, 4)
        n = len(pts)
        w = [0.07 * math.sin(math.pi * min(0.15 + k / (n - 1), 0.98)) + 0.004 for k in range(n)]
        parts.append(blade(pts, w, Vector((0, 0, 1)), "leaf", "leaf", fold=0.3))
    # a few young leaves standing up in the middle
    for i in range(5):
        a = TAU * i / 5 + 0.9
        d = Vector((math.cos(a), math.sin(a), 0))
        top = tops[2]
        pts = curve_pts([top, top + d * 0.08 + Vector((0, 0, 0.25)), top + d * 0.2 + Vector((0, 0, 0.42))], 4)
        n = len(pts)
        parts.append(blade(pts, [0.04 * math.sin(math.pi * min(0.15 + k / (n - 1), 0.98)) + 0.003 for k in range(n)],
                           Vector((0, 0, 1)), "leaf", "leaf", fold=0.4))
    return join(parts, "plant")


def scarecrow():
    """Scarecrow (farm.gd _scarecrow: a 2 m post, a 2.2 m crossbar at 1.88,
    a coat on the body and arms, a sacking head at 2.02 under a straw hat)."""
    rnd = random.Random(9)
    parts = []
    parts.append(box((0.09, 0.09, 2.0), (0, 0.02, 1.0), "wood", "post", 0.006))
    parts.append(box((2.2, 0.1, 0.1), (0, 0.0, 1.88), "wood", "bar", 0.006))
    displace(parts[-1], 0.006, 0.08, 1.0)
    # the coat: a stuffed body, sagging, with a ragged hem
    def body_r(a, z, r):
        return r * (1.0 + 0.06 * noise.noise(Vector((a * 1.5, z * 6, 2.0))) + (0.08 * math.sin(a * 9) if z < 1.3 else 0))
    prof = [(0.12, 1.92), (0.2, 1.88), (0.22, 1.8), (0.21, 1.6), (0.2, 1.4), (0.23, 1.25), (0.26, 1.17)]
    o = lathe(list(reversed([(r, z) for (r, z) in prof])), 20, body_r, "coat", "coat", True, False)
    o.scale = (1.0, 0.62, 1.0)
    sd = o.modifiers.new("solid", "SOLIDIFY")
    sd.thickness = 0.012
    parts.append(o)
    # ragged hem: tattered flaps hanging from the coat's edge
    for i in range(9):
        a = math.pi * (0.1 + 0.8 * i / 8) + math.pi  # the front half
        a = TAU * i / 9
        p = Vector((math.cos(a) * 0.25, math.sin(a) * 0.155, 1.18))
        L = rnd.uniform(0.06, 0.16)
        parts.append(blade([p, p + Vector((0, 0, -L * 0.5)), p + Vector((rnd.uniform(-0.02, 0.02), 0, -L))],
                           [0.05, 0.045, 0.02], Vector((math.cos(a), math.sin(a), 0)), "rag", "coat", fold=0.0))
    # sleeves along the crossbar, drooping, open at the cuffs with straw
    for s in (-1, 1):
        pts = curve_pts([(s * 0.15, 0, 1.86), (s * 0.55, 0, 1.84), (s * 0.85, 0, 1.82), (s * 1.06, 0, 1.8)], 4)
        parts.append(tube(pts, [0.09, 0.085, 0.08, 0.08, 0.078, 0.078, 0.08, 0.082, 0.085, 0.09, 0.095, 0.1, 0.1][:len(pts)],
                          10, "sleeve", "coat", caps=False, squash=0.9,
                          wobble=lambda a, k: 1.0 + 0.08 * math.sin(a * 3 + k)))
        for j in range(12):
            base = Vector((s * 1.08, rnd.uniform(-0.06, 0.06), 1.8 + rnd.uniform(-0.06, 0.06)))
            tip = base + Vector((s * rnd.uniform(0.04, 0.12), rnd.uniform(-0.05, 0.05), rnd.uniform(-0.22, -0.08)))
            parts.append(tube([base, base.lerp(tip, 0.5), tip], [0.008, 0.006, 0.002], 3, "straw", "hay", caps=False))
    # trousers: two stuffed legs hanging either side of the post, straw out the bottom
    for s in (-1, 1):
        pts = curve_pts([(s * 0.07, 0.03, 1.2), (s * 0.075, 0.05, 0.9), (s * 0.06, 0.04, 0.55)], 4)
        parts.append(tube(pts, [0.085, 0.08, 0.075, 0.07, 0.068, 0.065, 0.06, 0.06, 0.062][:len(pts)], 8, "leg", "coat2",
                          caps=False, wobble=lambda a, k: 1.0 + 0.06 * math.sin(a * 4 + k * 0.7)))
        for j in range(8):
            base = Vector((s * 0.06 + rnd.uniform(-0.04, 0.04), 0.04 + rnd.uniform(-0.04, 0.04), 0.56))
            parts.append(tube([base, base + Vector((rnd.uniform(-0.04, 0.04), rnd.uniform(-0.04, 0.04), -0.15))],
                              [0.007, 0.002], 3, "straw", "hay", caps=False))
    # the head: a lumpy sack cinched with twine at the neck
    head = lathe([(0.0, 1.9), (0.06, 1.91), (0.12, 1.96), (0.14, 2.03), (0.13, 2.1), (0.08, 2.15), (0.0, 2.16)], 16,
                 lambda a, z, r: r * (1.0 + 0.07 * noise.noise(Vector((a * 2, z * 9, 5.0)))), "head", "burlap")
    head.location = (0.03, -0.04, 0.0)
    parts.append(head)
    parts.append(lathe([(0.065, 1.925), (0.07, 1.935), (0.065, 1.945)], 12, None, "twine", "hay", False, False))
    parts[-1].location = (0.03, -0.04, 0)
    # straw hat: a floppy brim, a dented crown
    brim = lathe([(0.12, 2.12), (0.2, 2.115), (0.3, 2.1), (0.31, 2.09)], 28,
                 lambda a, z, r: r * (1.0 + 0.04 * math.sin(a * 3)), "brim", "wicker", False, False)
    brim.location = (0.03, -0.06, 0)
    brim.rotation_euler = (math.radians(6), math.radians(-4), 0)
    sd = brim.modifiers.new("solid", "SOLIDIFY")
    sd.thickness = 0.012
    parts.append(brim)
    crown = lathe([(0.13, 2.11), (0.14, 2.2), (0.12, 2.27), (0.0, 2.25)], 20,
                  lambda a, z, r: r * (1.0 - 0.1 * max(0.0, math.cos(a)) * (z - 2.11) * 6), "crown", "wicker", False, False)
    crown.location = (0.03, -0.06, 0)
    crown.rotation_euler = (math.radians(6), math.radians(-4), 0)
    parts.append(crown)
    return join(parts, "scarecrow")


BUILDERS = {"lamp": floor_lamp, "armchair": armchair, "coat_rack": coat_rack, "plant": plant, "scarecrow": scarecrow}


def export(o, path):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=True, export_animations=False)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    x = 0.0
    for name, fn in BUILDERS.items():
        if ONLY and name not in ONLY:
            continue
        o = fn()
        export(o, os.path.join(OUT, name + ".glb"))
        tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
        print("PROP %s: %d tris, size %s" % (name, tris, tuple(round(d, 2) for d in o.dimensions)))
        o.location.x = x
        x += 2.6
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "props.blend"))


if __name__ == "__main__":
    main()
