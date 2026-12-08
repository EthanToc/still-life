# Builds the real furniture the creature copies (floor lamp, armchair under
# its dust sheet, coat rack with coats, big potted plant, scarecrow) as
# modelled meshes, and exports one .glb per prop.
#   blender -b --factory-startup --python tools/blender/build_props.py -- --out=<dir> [--only=lamp,plant]
# Writes <dir>/<prop>.glb and <dir>/props.blend.
#
# The lamp is turned to the folded body's own outline (see floor_lamp). The
# others keep the size and outline of the primitive one they replace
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
    """Tall floor lamp (props.gd "lamp"), drawn around the creature folded
    into it (Poses.lamp, measured from tools/dump_creature.gd --disguises):
    every width here is the folded body's own half width from the front at
    that height, so the fake needs no squeezing to pass for it. 2.2 m.
      feet         two long feet turned out          -> two splayed feet (and a
                                                        third straight back, hidden)
      shins        pressed together                  -> the slim lower stem
      knees, calves                                  -> a turned swell at 0.4 m
      vertebrae                                      -> thin rings on the column
      hands        hanging at 0.55-0.7 m             -> a second swell
      belly sac    blown up at 1.2 m                 -> a ring under the urn
      chest, arms  20 cm across                      -> the long upper column
      shoulders    at 1.67 m                         -> the collar
      frill        nine quills, skin between, flared -> a nine-panel shade with a
                   level round the bowed head           pointed hem, 11 cm forward
                                                        of the column on a bent stem
      skull top                                      -> the finial
      skull under the frill                          -> a big globe bulb
    Its one tell from the front: the real lamp has a cord, the fake doesn't."""
    parts = []
    # base: a cast hub and three feet, two out to the sides like the fake's
    # turned-out feet, one straight back
    parts.append(lathe([(0.0, 0.015), (0.06, 0.015), (0.065, 0.04), (0.05, 0.07), (0.0, 0.07)], 16, None, "hub", "brass"))
    for (dx, dy) in ((-0.29, 0.08), (0.29, 0.08), (0.0, 0.3)):
        d = Vector((dx, dy, 0))
        pts = curve_pts([Vector((0, 0, 0.05)), d * 0.35 + Vector((0, 0, 0.045)), d * 0.8 + Vector((0, 0, 0.022)),
                         d + Vector((0, 0, 0.012))], 6)
        parts.append(tube(pts, [0.03 - 0.016 * k / len(pts) for k in range(len(pts))], 8, "foot", "brass", squash=0.55))
        pad = lathe([(0.0, 0.0), (0.022, 0.0), (0.022, 0.014), (0.0, 0.014)], 8, None, "pad", "black")
        pad.location = d
        parts.append(pad)
    # the turned column, its radius the folded body's half width from the front
    prof = [(0.0, 0.07), (0.05, 0.07), (0.054, 0.095), (0.038, 0.12), (0.036, 0.18), (0.044, 0.24), (0.054, 0.3),
            (0.062, 0.36), (0.066, 0.42), (0.062, 0.49), (0.07, 0.53), (0.078, 0.58), (0.08, 0.64), (0.074, 0.7),
            (0.068, 0.76), (0.068, 0.93), (0.08, 0.945), (0.08, 0.96), (0.07, 0.975), (0.07, 1.1), (0.08, 1.17),
            (0.112, 1.21), (0.12, 1.26), (0.112, 1.31), (0.096, 1.35), (0.094, 1.44), (0.104, 1.46), (0.104, 1.475),
            (0.094, 1.49), (0.096, 1.58), (0.118, 1.62), (0.138, 1.67), (0.13, 1.7), (0.09, 1.72), (0.05, 1.735),
            (0.034, 1.76), (0.0, 1.76)]
    parts.append(lathe(prof, 24, None, "column", "brass"))
    # bent stem forward to the shade, socket and bulb under it
    stem = curve_pts([(0, 0, 1.74), (0, 0, 1.8), (0, -0.06, 1.87), (0, -0.109, 1.91)], 5)
    parts.append(tube(stem, 0.012, 6, "stem", "brass"))
    sock = lathe([(0.0, 1.87), (0.024, 1.87), (0.026, 1.93), (0.0, 1.93)], 10, None, "socket", "brass")
    sock.location = (0, -0.109, 0)
    parts.append(sock)
    bulb = lathe([(0.0, 1.77), (0.035, 1.78), (0.055, 1.81), (0.05, 1.845), (0.02, 1.87), (0.0, 1.87)], 10, None, "bulb", "shade")
    bulb.location = (0, -0.109, 0)
    parts.append(bulb)
    # the shade: nine taut panels, pointed at the hem where the fake's
    # quill tips are, the top ring round where its skull is
    bm = bmesh.new()
    n = 9
    hem, top = [], []
    for i in range(n * 2):
        a = TAU * i / (n * 2) + math.radians(10)
        r = 0.341 if i % 2 == 0 else 0.295
        z = 1.8 if i % 2 == 0 else 1.837
        hem.append(bm.verts.new((math.cos(a) * r, math.sin(a) * r, z)))
        top.append(bm.verts.new((math.cos(a) * 0.12, math.sin(a) * 0.12, 2.109)))
    for i in range(n * 2):
        j = (i + 1) % (n * 2)
        bm.faces.new((hem[i], hem[j], top[j], top[i]))
    shade = obj_from_bm(bm, "shade", "shade", smooth=False)
    shade.location = (0, -0.109, 0)
    s = shade.modifiers.new("solid", "SOLIDIFY")
    s.thickness = 0.008
    top = [shade]
    # binding round the top
    ring = [(math.cos(TAU * i / 36) * 0.122, -0.109 + math.sin(TAU * i / 36) * 0.122, 2.109) for i in range(37)]
    top.append(tube(ring, 0.006, 4, "rim", "brass", caps=False))
    # a finial on top, where the fake's skull rises out of the frill
    fin = lathe([(0.0, 2.05), (0.014, 2.05), (0.014, 2.11), (0.036, 2.14), (0.042, 2.165), (0.03, 2.19), (0.012, 2.205),
                 (0.0, 2.215)], 12, None, "finial", "brass")
    fin.location = (0, -0.109, 0)
    top.append(fin)
    # the cord: out of the hub at the back and away along the floor to the wall
    cord = curve_pts([(0.0, 0.05, 0.05), (0.03, 0.12, 0.012), (0.12, 0.4, 0.008), (0.05, 0.8, 0.008),
                      (0.15, 1.2, 0.008)], 6)
    parts.append(tube(cord, 0.006, 5, "cord", "black"))
    # the shade is its own node ("shade"): the fake's shadow stand-in keeps
    # it full size, so the fake's frill is shaded by it as the real shade
    # shades itself (CreatureBody._make_proxy)
    lamp = join(parts, "lamp")
    top = join(top, "shade")
    top.parent = lamp
    return lamp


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


def coat_rack():
    """Coat rack (props.gd "coat_rack"), drawn around the creature folded
    into it (Poses.coat_rack, measured from tools/dump_creature.gd
    --disguises), 2.2 m:
      legs pressed together, feet turned out  -> the turned pole on a tripod foot
      frill, nine quills flat round the head  -> a crown of nine pegs at 2.11 m
      skull                                   -> a hat hung on the crown,
      frill skin between the quills              its brim where the frill lies flat
      cloak ribs and the skin web between     -> a long coat hung from the crown,
                                                 its six folds where the ribs are
      forearm bladders                        -> the coat's two sleeves
    Its one tell from the front: the real sleeves hang empty, the fake's
    long fingers hang out of the cuffs."""
    parts = []
    # tripod foot: two legs out to the sides like the fake's turned-out feet, one back
    parts.append(lathe([(0.0, 0.02), (0.055, 0.02), (0.06, 0.05), (0.045, 0.09), (0.0, 0.09)], 16, None, "hub", "wood"))
    for (dx, dy) in ((-0.28, 0.06), (0.28, 0.06), (0.0, 0.3)):
        d = Vector((dx, dy, 0))
        pts = curve_pts([Vector((0, 0, 0.06)), d * 0.4 + Vector((0, 0, 0.05)), d * 0.85 + Vector((0, 0, 0.02)),
                         d + Vector((0, 0, 0.012))], 6)
        parts.append(tube(pts, [0.03 - 0.014 * k / len(pts) for k in range(len(pts))], 8, "foot", "wood", squash=0.6))
    # the pole: as wide as the fake's two shins together, swelling at the knees
    prof = [(0.0, 0.08), (0.045, 0.08), (0.05, 0.11), (0.038, 0.14), (0.04, 0.3), (0.05, 0.45), (0.056, 0.6),
            (0.05, 0.72), (0.042, 0.84), (0.04, 1.9), (0.05, 1.95), (0.05, 1.98), (0.04, 2.0), (0.035, 2.08),
            (0.0, 2.08)]
    parts.append(lathe(prof, 16, None, "pole", "wood"))
    # crown: a hub at 2.11 and nine pegs out to where the fake's quill tips
    # are (a 0.265 m ring centred 0.105 forward, round the bowed head)
    parts.append(lathe([(0.0, 2.07), (0.05, 2.07), (0.06, 2.1), (0.05, 2.13), (0.0, 2.13)], 16, None, "crown", "wood"))
    centre = Vector((0, -0.105, 2.11))
    for i in range(9):
        a = TAU * i / 9 + math.radians(10)
        tip = centre + Vector((math.cos(a) * 0.265, math.sin(a) * 0.265, 0))
        d = Vector((tip.x, tip.y, 0)).normalized()
        pts = curve_pts([Vector((0, 0, 2.105)) + d * 0.04, Vector((0, 0, 2.1)).lerp(tip, 0.65) - Vector((0, 0, 0.012)),
                         tip + Vector((0, 0, 0.02))], 4)
        parts.append(tube(pts, [0.014 - 0.004 * k / len(pts) for k in range(len(pts))], 6, "peg", "wood"))
        knob = lathe([(0.0, -0.02), (0.016, -0.01), (0.018, 0.005), (0.01, 0.02), (0.0, 0.022)], 8, None, "pegknob", "wood")
        knob.location = tip + Vector((0, 0, 0.02))
        parts.append(knob)
    # a wide hat hung on the crown: its brim is where the fake's frill lies
    # flat with skin between the quills, its crown where the skull rises
    hc = Vector((0, -0.105, 0))
    brim = lathe([(0.07, 2.125), (0.2, 2.115), (0.262, 2.1), (0.27, 2.095), (0.262, 2.11), (0.2, 2.128),
                  (0.07, 2.138)], 24, lambda a, z, r: r * (1.0 + 0.04 * math.sin(a * 2 + 0.5)), "brim", "coat2",
                 False, False)
    brim.location = hc
    parts.append(brim)
    hat = lathe([(0.07, 2.13), (0.078, 2.17), (0.074, 2.21), (0.05, 2.225), (0.0, 2.228)], 16, None, "hat", "coat2")
    hat.scale = (1.0, 0.85, 1.0)
    hat.location = hc
    parts.append(hat)
    band = lathe([(0.075, 2.135), (0.079, 2.15), (0.075, 2.16)], 16, None, "band", "black", False, False)
    band.scale = (1.0, 0.85, 1.0)
    band.location = hc
    parts.append(band)
    # the coat: hung from the crown, a straight cone to the hem at 0.86 like
    # the fake's rib cone, folds deepest where its six ribs are
    def fold(a, z, r):
        k = (2.03 - z) / 1.17
        return r * (1.0 + 0.07 * k * math.cos(6 * (a - math.pi / 6)) + 0.03 * noise.noise(Vector((a * 1.3, z * 4, 1.0))))
    prof = [(0.31 * (0.28 + 0.72 * t), 2.03 - 1.17 * t) for t in [k / 12 for k in range(13)]]
    body = lathe(list(reversed(prof)), 24, fold, "coat", "coat", cap_top=False, cap_bottom=False)
    body.scale = (1.0, 0.76, 1.0)
    body.location = (0, -0.065, 0)
    sd = body.modifiers.new("solid", "SOLIDIFY")
    sd.thickness = 0.012
    parts.append(body)
    col = lathe([(0.1, 1.95), (0.12, 2.0), (0.08, 2.06)], 16, None, "collar", "coat", False, False)
    col.scale = (1, 0.8, 1)
    col.location = (0, -0.06, 0)
    sd = col.modifiers.new("solid", "SOLIDIFY")
    sd.thickness = 0.01
    parts.append(col)
    # sleeves over the fake's forearm bladders, open at the cuff
    for s in (-1, 1):
        pts = curve_pts([(s * 0.12, -0.02, 1.95), (s * 0.22, 0.02, 1.55), (s * 0.26, -0.03, 1.3),
                         (s * 0.265, -0.03, 0.86)], 4)
        sl = tube(pts, [0.058 + 0.008 * k / len(pts) for k in range(len(pts))], 10, "sleeve",
                  "coat", caps=False)
        sd = sl.modifiers.new("solid", "SOLIDIFY")
        sd.thickness = 0.01
        parts.append(sl)
    o = join(parts, "coat_rack")
    displace(o, 0.003, 0.05, 3.0)
    return o


def plant():
    """Big floor plant (props.gd "plant"): a stout palm in a round-bellied
    pot, drawn around the creature folded into it (Poses.plant, measured
    from tools/dump_creature.gd --disguises), 1.95 m to the top tufts:
      belly bladder blown up round the folded legs -> the round-bellied pot
      chest squatting on it                         -> the stout scaly trunk
      knees drawn up beside the chest               -> two cut cane stumps
      cloak ribs with the skin between, raised      -> six broad leaves in a star,
                                                       six short ones between
      arms raised up and back, hands spread         -> two thin canes, each with
                                                       a fan of narrow leaves
    Its one tell from the front: the real pot stands in a saucer."""
    rnd = random.Random(4)
    parts = []
    parts.append(lathe([(0.0, 0.0), (0.27, 0.0), (0.285, 0.012), (0.285, 0.026), (0.26, 0.022), (0.0, 0.022)], 28,
                       None, "saucer", "pot"))
    pot = [(0.0, 0.01), (0.19, 0.01), (0.245, 0.05), (0.268, 0.15), (0.272, 0.3), (0.262, 0.42), (0.23, 0.5),
           (0.19, 0.545), (0.18, 0.56), (0.19, 0.575), (0.175, 0.58), (0.16, 0.55), (0.0, 0.55)]
    o = lathe(pot, 28, None, "pot", "pot")
    o.location = (0, 0.02, 0)
    parts.append(o)
    parts.append(lathe([(0.0, 0.55), (0.165, 0.55), (0.16, 0.56), (0.0, 0.56)], 20, None, "soil", "soil"))
    # the trunk: as wide as the squatting chest, rough with old leaf scars
    trunk = lathe([(0.07, 0.54), (0.1, 0.57), (0.13, 0.61), (0.155, 0.67), (0.155, 0.76), (0.14, 0.84), (0.1, 0.9),
                   (0.05, 0.94), (0.0, 0.95)], 16,
                  lambda a, z, r: r * (1.0 + 0.06 * math.sin(z * 90 + 3 * math.sin(a * 5))), "trunk", "pot")
    trunk.location = (0, 0.05, 0)
    parts.append(trunk)
    # two cut cane stumps where its knees come up beside the chest
    for s in (-1, 1):
        pts = curve_pts([(s * 0.15, -0.03, 0.54), (s * 0.2, -0.05, 0.68), (s * 0.24, -0.05, 0.8)], 4)
        parts.append(tube(pts, 0.05, 10, "cane", "pot", wobble=lambda a, k: 1.0 + 0.05 * math.sin(k * 2.7)))
        cap = lathe([(0.0, 0.0), (0.04, 0.0), (0.045, 0.01), (0.0, 0.012)], 10, None, "cut", "soil")
        cap.location = (s * 0.24, -0.05, 0.8)
        parts.append(cap)
    # six broad leaves along the fake's ribs, six short ones in the sag between
    base = Vector((0, 0.05, 0.84))
    for i in range(12):
        a = TAU * i / 12 + 0.3
        big = i % 2 == 0
        d = Vector((math.cos(a), -math.sin(a), 0.85 if big else 0.45)).normalized()
        L = 0.95 if big else 0.62
        tip = base + d * L
        ctrl = [base, base + d * L * 0.35 + Vector((0, 0, 0.05)), base + d * L * 0.7 + Vector((0, 0, 0.03)), tip]
        pts = curve_pts(ctrl, 4)
        n = len(pts)
        wmax = 0.17 if big else 0.11
        w = [wmax * math.sin(math.pi * min(0.12 + 0.88 * k / (n - 1), 0.97)) ** 0.8 + 0.004 for k in range(n)]
        parts.append(blade(pts, w, Vector((0, 0, 1)), "leaf", "leaf", fold=0.15))
    # a few furled leaves in the middle, where the fake's head is tucked
    for i in range(4):
        a = TAU * i / 4 + 0.5
        d = Vector((math.cos(a), math.sin(a), 0))
        pts = curve_pts([base, base + d * 0.04 + Vector((0, 0, 0.12)), base + d * 0.08 + Vector((0, 0, 0.22))], 3)
        parts.append(blade(pts, [0.03, 0.025, 0.015, 0.008, 0.004, 0.002, 0.002][:len(pts)], Vector((0, 0, 1)),
                           "leaf", "leaf", fold=0.6))
    # two thin canes up and back along its arms, a fan of narrow leaves on each
    for arm in ([(-0.18, 0.06, 0.86), (-0.29, 0.5, 1.23), (-0.14, 0.0, 1.42)],
                [(0.18, 0.06, 0.86), (0.3, 0.55, 1.16), (0.13, 0.09, 1.44)]):
        pts = curve_pts(arm, 5)
        parts.append(tube(pts, [0.035 - 0.012 * k / len(pts) for k in range(len(pts))], 8, "cane", "pot"))
        top = Vector(arm[-1])
        side = 1 if top.x > 0 else -1
        for j in range(7):
            f = (j - 3) / 3.0
            d = Vector((f * 0.45 + side * 0.15, rnd.uniform(-0.15, 0.15), 1.0)).normalized()
            L = rnd.uniform(0.45, 0.55) * (1.0 - 0.25 * abs(f))
            pts = curve_pts([top, top + d * L * 0.5, top + d * L + Vector((f * 0.05, 0, -0.03))], 3)
            n = len(pts)
            parts.append(blade(pts, [0.035 * math.sin(math.pi * min(0.15 + 0.85 * k / (n - 1), 0.97)) + 0.003
                                     for k in range(n)], Vector((0, -1, 0)), "leaf", "leaf", fold=0.3))
    o = join(parts, "plant")
    return o


def scarecrow():
    """Scarecrow (farm.gd _scarecrow), drawn around the creature folded
    into it (Poses.scarecrow, measured from tools/dump_creature.gd
    --disguises), 2.35 m to the hat brim, 2.66 m across the sleeves:
      legs pressed together, knees soft     -> stuffed trousers on the post
      feet (straw)                          -> straw spilling out on the ground
      arms out, sagging at the elbows       -> coat sleeves sagging on the crossbar
      hands hanging limp (straw)            -> straw out of the cuffs
      ribs and skin web over the belly sac  -> the coat, stuffed fat at the belly
      head hung forward                     -> a sacking head lolled on its chest
      frill flat round the bowed skull      -> a straw hat tipped down over it
    Its one tell from the front: the real one's crossbar shows above the
    sag of each sleeve, the fake's sleeves hang on nothing."""
    rnd = random.Random(9)
    parts = []
    # post behind the trouser legs, crossbar inside the sleeves
    parts.append(box((0.07, 0.07, 2.02), (0, 0.07, 1.01), "wood", "post", 0.006))
    parts.append(box((2.5, 0.07, 0.07), (0, 0.0, 1.91), "wood", "bar", 0.006))
    displace(parts[-1], 0.006, 0.08, 1.0)
    # the coat: shoulders at 2.03, hem at 1.15, stuffed out at the belly
    def body_r(a, z, r):
        front = max(0.0, -math.sin(a))  # -Y is the front
        belly = 0.25 * front * max(0.0, 1.0 - abs(z - 1.4) / 0.22)
        rag = 0.07 * math.sin(a * 9) if z < 1.3 else 0.0
        return r * (1.0 + belly + rag + 0.05 * noise.noise(Vector((a * 1.5, z * 6, 2.0))))
    prof = [(0.24, 1.15), (0.2, 1.3), (0.17, 1.5), (0.16, 1.7), (0.17, 1.88), (0.15, 1.98), (0.1, 2.03)]
    o = lathe(prof, 24, body_r, "coat", "coat", True, False)
    o.scale = (1.0, 0.8, 1.0)
    o.location = (0, -0.045, 0)
    sd = o.modifiers.new("solid", "SOLIDIFY")
    sd.thickness = 0.012
    parts.append(o)
    for i in range(9):
        a = TAU * i / 9
        p = Vector((math.cos(a) * 0.235, -0.045 + math.sin(a) * 0.19, 1.17))
        L = rnd.uniform(0.06, 0.14)
        parts.append(blade([p, p + Vector((0, 0, -L * 0.5)), p + Vector((rnd.uniform(-0.02, 0.02), 0, -L))],
                           [0.05, 0.045, 0.02], Vector((math.cos(a), math.sin(a), 0)), "rag", "coat", fold=0.0))
    # sleeves along the fake's arms: shoulder 1.99, elbow sagging to 1.85, cuff at 1.3 m out
    for s in (-1, 1):
        pts = curve_pts([(s * 0.18, 0, 1.97), (s * 0.74, 0, 1.86), (s * 1.28, 0, 1.88)], 6)
        parts.append(tube(pts, [0.07 - 0.008 * math.sin(math.pi * k / (len(pts) - 1)) for k in range(len(pts))],
                          10, "sleeve", "coat", caps=False, squash=0.9,
                          wobble=lambda a, k: 1.0 + 0.08 * math.sin(a * 3 + k)))
        # straw hanging out of the cuff where the fake's hands hang
        for j in range(14):
            base = Vector((s * 1.29, rnd.uniform(-0.05, 0.05), 1.87 + rnd.uniform(-0.04, 0.04)))
            tip = base + Vector((s * rnd.uniform(0.0, 0.06), rnd.uniform(-0.04, 0.04), rnd.uniform(-0.24, -0.12)))
            parts.append(tube([base, base.lerp(tip, 0.5), tip], [0.008, 0.006, 0.002], 3, "straw", "hay", caps=False))
    # trousers down the fake's legs to the ground, straw spilling out forward where its feet are
    for s in (-1, 1):
        pts = curve_pts([(s * 0.05, 0.0, 1.26), (s * 0.05, -0.08, 0.65), (s * 0.05, -0.03, 0.08)], 5)
        parts.append(tube(pts, [0.06 - 0.012 * k / len(pts) for k in range(len(pts))], 8, "leg", "coat",
                          caps=False, wobble=lambda a, k: 1.0 + 0.06 * math.sin(a * 4 + k * 0.7)))
        for j in range(12):
            base = Vector((s * 0.05 + rnd.uniform(-0.03, 0.03), -0.03 + rnd.uniform(-0.03, 0.03), 0.08))
            tip = Vector((s * rnd.uniform(0.02, 0.1), rnd.uniform(-0.26, -0.08), 0.0))
            parts.append(tube([base, base.lerp(tip, 0.5) + Vector((0, 0, 0.01)), tip], [0.007, 0.005, 0.002], 3,
                              "straw", "hay", caps=False))
    # the head: a lumpy sack lolled forward on its chest, cinched at the neck
    head = lathe([(0.0, -0.06), (0.06, -0.05), (0.11, 0.0), (0.12, 0.06), (0.1, 0.12), (0.05, 0.15), (0.0, 0.16)], 16,
                 lambda a, z, r: r * (1.0 + 0.07 * noise.noise(Vector((a * 2, z * 9, 5.0)))), "head", "burlap")
    head.location = (0, -0.14, 2.06)
    head.rotation_euler = (math.radians(50), 0, 0)
    parts.append(head)
    tw = lathe([(0.06, -0.01), (0.065, 0.0), (0.06, 0.01)], 12, None, "twine", "hay", False, False)
    tw.location = (0, -0.04, 2.03)
    tw.rotation_euler = (math.radians(30), 0, 0)
    parts.append(tw)
    # straw hat tipped down over the face: the fake's frill, 0.28 m round,
    # centred 0.27 m forward and tilted 41 degrees
    hat = []
    hat.append(lathe([(0.11, 0.01), (0.2, 0.004), (0.28, -0.01), (0.29, -0.02)], 28,
                     lambda a, z, r: r * (1.0 + 0.04 * math.sin(a * 3)), "brim", "wicker", False, False))
    sd = hat[-1].modifiers.new("solid", "SOLIDIFY")
    sd.thickness = 0.012
    hat.append(lathe([(0.12, 0.0), (0.125, 0.05), (0.1, 0.09), (0.0, 0.08)], 20,
                     lambda a, z, r: r * (1.0 - 0.15 * max(0.0, math.cos(a)) * z * 6), "crown", "wicker", False, False))
    for h in hat:
        h.location = (0, -0.25, 2.16)
        h.rotation_euler = (math.radians(41), 0, 0)
        parts.append(h)
    return join(parts, "scarecrow")


# ------------------------------------------------------------ sheeted props
# The creature covers itself with its own skin pulled over blown-up
# bladders (CreatureBody._place_sheet). These real ones are made the same
# way, from the fake's own numbers (tools/dump_creature.gd --disguises
# writes them: sac_c, sac_r, sheet_box, sheet_drop, sheet_ragged), so the
# cloth settles to the same shape; what's under it, and one thing the fake
# can't copy, is real. Numbers below are Godot space (x, up, z forward).

def g2b(v):
    return Vector((v[0], -v[2], v[1]))


def drape(lo, hi, lumps, drop=2.2, ragged=0.0, name="sheet", material="sheet", sub=3, seed=0.0):
    """A cloth settled over soft boxes [(centre, radii)] inside the floor
    rectangle lo..hi (x, z), falling to the floor at the edges, as the
    fake's sheet does but on a finer grid."""
    NX, NZ = 22, 20
    nx, nz = (NX - 1) * sub + 1, (NZ - 1) * sub + 1
    cell = (hi[0] - lo[0]) / (NX - 1)
    xs = [lo[0] + (hi[0] - lo[0]) * i / (nx - 1) for i in range(nx)]
    zs = [lo[1] + (hi[1] - lo[1]) * i / (nz - 1) for i in range(nz)]
    h = [[0.0] * nx for _ in range(nz)]
    for iz, z in enumerate(zs):
        for ix, x in enumerate(xs):
            top = 0.0
            for (c, r) in lumps:
                k = 1.0 - (abs(x - c[0]) / r[0]) ** 4 - (abs(z - c[2]) / r[2]) ** 4
                if k > 0.0:
                    top = max(top, c[1] + r[1] * k ** 0.25)
            if ix in (0, nx - 1) or iz in (0, nz - 1):
                top = 0.012
            h[iz][ix] = top + 0.02
    d = cell * drop / sub
    for _ in range(5 * sub):
        for iz in range(1, nz - 1):
            for ix in range(1, nx - 1):
                m = max(h[iz][ix - 1], h[iz][ix + 1], h[iz - 1][ix], h[iz + 1][ix])
                h[iz][ix] = max(h[iz][ix], m - d)
    cx, cz = (lo[0] + hi[0]) * 0.5, (lo[1] + hi[1]) * 0.5
    bm = bmesh.new()
    vs = []
    for iz, z in enumerate(zs):
        row = []
        for ix, x in enumerate(xs):
            p = Vector((x, h[iz][ix], z))
            # the folds a real cloth has where the fake's grid is faceted
            p.y += 0.006 * noise.noise(Vector((x * 9, z * 9, seed))) * min(1.0, p.y * 8)
            if ragged > 0.0 and (ix in (0, nx - 1) or iz in (0, nz - 1)):
                k = (math.sin(ix * 12.9898 + iz * 78.233) * 43758.5453) % 1.0
                p = p.lerp(Vector((cx, p.y, cz)), ragged * (0.04 + 0.12 * k))
            row.append(bm.verts.new(g2b(p)))
        vs.append(row)
    for iz in range(nz - 1):
        for ix in range(nx - 1):
            bm.faces.new((vs[iz][ix], vs[iz][ix + 1], vs[iz + 1][ix + 1], vs[iz + 1][ix]))
    o = obj_from_bm(bm, name, material)
    s = o.modifiers.new("solid", "SOLIDIFY")
    s.thickness = 0.008
    return o


def laundry():
    """Heap of washing (props.gd "laundry"), a sheet dropped over two lumps
    of clothes and a bundled shirt, as Poses.laundry heaps itself. Its one
    tell: the real heap has a red sleeve and a blue trouser leg trailing out
    from under the sheet; the fake is all one skin."""
    lumps = [((0.16, 0.17, 0.08), (0.3, 0.18, 0.27)), ((-0.34, 0.13, -0.1), (0.28, 0.14, 0.25)),
             ((-0.413, 0.144, -0.2), (0.04, 0.035, 0.035)), ((-0.258, 0.344, 0.195), (0.2, 0.13, 0.14))]
    parts = [drape((-0.66, -0.42), (0.5, 0.42), lumps, 1.2, 1.0, "sheet", "sheet", seed=1.0)]
    sleeve = curve_pts([g2b((0.22, 0.05, 0.3)), g2b((0.33, 0.03, 0.42)), g2b((0.38, 0.015, 0.58)),
                        g2b((0.32, 0.012, 0.7))], 4)
    parts.append(tube(sleeve, 0.04, 8, "sleeve", "fabric_red", squash=0.45))
    leg = curve_pts([g2b((-0.45, 0.05, 0.28)), g2b((-0.56, 0.02, 0.45)), g2b((-0.72, 0.014, 0.5))], 4)
    parts.append(tube(leg, 0.055, 8, "trouser", "fabric_blue", squash=0.4))
    return join(parts, "laundry")


def hay_bale():
    """Hay bale (farm.gd: 1.1 x 0.5 x 0.5), the block Poses.hay_bale blows
    its belly and back bladders up into: stalks pressed into flakes, loose
    straw at the cut ends. Its one tell: two bands of twine round it."""
    rnd = random.Random(7)
    parts = []
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=8, use_grid_fill=True)
    for v in bm.verts:
        p = v.co
        v.co = Vector((p.x * 1.04, p.y * 0.48, p.z * 0.48 + 0.25))
    o = obj_from_bm(bm, "bale", "hay", smooth=False)
    b = o.modifiers.new("bevel", "BEVEL")
    b.width = 0.05
    b.segments = 3
    apply_all(o)
    # pressed flakes: a ripple along its length, and shaggy everywhere
    for v in o.data.vertices:
        v.co += v.normal * (0.008 * math.sin(v.co.x * 28) + 0.012 * noise.noise(v.co * 14))
    parts.append(o)
    for j in range(40):
        s = rnd.choice((-1, 1))
        base = Vector((s * 0.52, rnd.uniform(-0.22, 0.22), rnd.uniform(0.04, 0.47)))
        tip = base + Vector((s * rnd.uniform(0.03, 0.09), rnd.uniform(-0.05, 0.05), rnd.uniform(-0.06, 0.03)))
        parts.append(tube([base, tip], [0.006, 0.002], 3, "straw", "hay", caps=False))
    for x in (-0.28, 0.28):
        ring = [Vector((x, math.cos(TAU * i / 32) * 0.255, 0.25 + math.sin(TAU * i / 32) * 0.255)) for i in range(33)]
        for q in ring:
            q.y = max(-0.248, min(0.248, q.y))
            q.z = max(0.006, min(0.494, q.z))
        parts.append(tube(ring, 0.006, 4, "twine", "burlap", caps=False))
    return join(parts, "hay_bale")


def feed_sack():
    """Sack of feed (farm.gd), slumped full, the shape Poses.feed_sack
    blows its belly bladder up into with one fist pushed up through the
    top as the gathered neck. Its one tell: the real neck is tied off with
    twine, its ends hanging down the sack."""
    def sack_r(a, z, r):
        flat = 0.82 / math.sqrt((math.cos(a) * 0.82) ** 2 + math.sin(a) ** 2)  # 0.27 wide, 0.22 deep
        return r * flat * (1.0 + 0.04 * noise.noise(Vector((a * 2, z * 7, 3.0))))
    prof = [(0.0, 0.0), (0.18, 0.005), (0.25, 0.04), (0.27, 0.12), (0.275, 0.36), (0.27, 0.54), (0.23, 0.62),
            (0.16, 0.665), (0.09, 0.68), (0.07, 0.69), (0.085, 0.73), (0.09, 0.76), (0.04, 0.77), (0.0, 0.765)]
    o = lathe(prof, 24, sack_r, "sack", "burlap")
    parts = [o]
    tie = lathe([(0.075, 0.68), (0.08, 0.69), (0.075, 0.7)], 12, None, "tie", "hay", False, False)
    parts.append(tie)
    for s in (-1, 1):
        end = curve_pts([(s * 0.07, -0.04, 0.69), (s * 0.11, -0.12, 0.63), (s * 0.13, -0.17, 0.53)], 4)
        parts.append(tube(end, 0.005, 4, "twine", "hay", caps=False))
    return join(parts, "feed_sack")


def tarp():
    """Tarpaulin over a woodpile (farm.gd), settled as the fake
    settles its skin over its two humped bladders (Poses.tarp): cord wood
    under the high end, a sawhorse under the low one, the cut ends of the
    logs showing under the hem. Its one tell: a rope thrown over the top,
    weighted at each side with a stone."""
    rnd = random.Random(5)
    lumps = [((0.22, 0.27, 0.04), (0.42, 0.27, 0.32)), ((-0.4, 0.22, -0.04), (0.4, 0.22, 0.3)),
             ((-0.413, 0.144, -0.2), (0.04, 0.035, 0.035))]
    parts = [drape((-0.78, -0.42), (0.62, 0.42), lumps, 1.0, 0.25, "tarp", "tarp", seed=2.0)]
    # log ends under the front hem of the high end
    for j in range(5):
        x = 0.0 + j * 0.1 + rnd.uniform(-0.02, 0.02)
        r = rnd.uniform(0.045, 0.06)
        log = lathe([(0.0, 0.0), (r, 0.0), (r, 0.3), (0.0, 0.3)], 10, None, "log", "wood")
        log.rotation_euler = (math.radians(90), 0, 0)
        log.location = g2b((x, r, 0.42))
        parts.append(log)
        face = lathe([(0.0, 0.0), (r * 0.97, 0.0), (r * 0.97, 0.004), (0.0, 0.004)], 10, None, "logend", "wood_dark")
        face.rotation_euler = (math.radians(90), 0, 0)
        face.location = g2b((x, r, 0.424))
        parts.append(face)
    # the rope over the top to a stone either side
    pts = []
    for i in range(17):
        z = -0.48 + 0.96 * i / 16
        y = 0.0
        for (c, rr) in lumps[:2]:
            k = 1.0 - (abs(0.1 - c[0]) / rr[0]) ** 4 - (abs(z - c[2]) / rr[2]) ** 4
            if k > 0.0:
                y = max(y, c[1] + rr[1] * k ** 0.25)
        pts.append(g2b((0.1, max(y + 0.035, 0.02), z)))
    parts.append(tube(curve_pts(pts, 2), 0.009, 5, "rope", "burlap", caps=False))
    for z in (-0.5, 0.5):
        st = lathe([(0.0, 0.0), (0.07, 0.0), (0.075, 0.04), (0.05, 0.08), (0.0, 0.085)], 9,
                   lambda a, zz, r: r * (1.0 + 0.15 * math.sin(a * 3 + z)), "stone", "metal")
        st.location = g2b((0.1, 0.0, z))
        parts.append(st)
    return join(parts, "tarp")


BUILDERS = {"lamp": floor_lamp, "armchair": armchair, "coat_rack": coat_rack, "plant": plant, "scarecrow": scarecrow,
            "laundry": laundry, "hay_bale": hay_bale, "feed_sack": feed_sack, "tarp": tarp}


def export(o, path):
    bpy.ops.object.select_all(action="DESELECT")
    for x in [o] + list(o.children_recursive):
        x.select_set(True)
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
