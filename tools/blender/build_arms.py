# Builds your own arms for first person: two arms in work-jacket sleeves,
# bare hands with three-jointed fingers, skinned to a rig the game poses
# (scripts/fp_arms.gd), and the old flashlight you carry.
#   blender -b --factory-startup --python tools/blender/build_arms.py -- --out=<dir>
# Writes <dir>/arms.glb, <dir>/arms_rig.json, <dir>/flashlight.glb, <dir>/arms.blend.
#
# Built in camera space, Godot axes (Y up, -Z where you look), converted to
# Blender space at the end: (x, y, z) -> (x, -z, y). Rest pose: both arms
# straight out ahead, palms down, fingers straight. Every bone's rest head,
# tail and "up" (the back of the hand) go in arms_rig.json, so the game can
# turn each bone from its rest frame onto the frame it wants.

import bpy, bmesh, json, math, os, sys
from mathutils import Vector, Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = next((a[6:] for a in ARGS if a.startswith("--out=")), os.path.join(os.getcwd(), "arms_out"))
os.makedirs(OUT, exist_ok=True)
TAU = math.pi * 2
V = Vector


def gb(v):
    return V((v.x, -v.z, v.y))


# ---------------------------------------------------------------- the rig
# [name, parent, head, tail, up] in Godot camera space
FINGERS = {  # x offset toward the little finger (times side), knuckle z back, phalanges, radius
    "index": (-0.027, 0.0, (0.04, 0.025, 0.02), 0.0085),
    "middle": (-0.008, -0.004, (0.045, 0.028, 0.022), 0.009),
    "ring": (0.011, 0.0, (0.042, 0.026, 0.021), 0.0085),
    "pinky": (0.028, 0.01, (0.033, 0.02, 0.018), 0.0075),
}


def rig_bones():
    bones = []
    for side, s in (("L", -1.0), ("R", 1.0)):
        S = V((s * 0.19, -0.27, 0.08))
        E = S + V((0, 0, -0.32))
        W = E + V((0, 0, -0.3))
        K = W + V((0, 0, -0.088))
        up = V((0, 1, 0))
        bones.append([side + "_upper", None, S, E, up])
        bones.append([side + "_fore", side + "_upper", E, W, up])
        bones.append([side + "_hand", side + "_fore", W, K, up])
        for f, (dx, dz, segs, r) in FINGERS.items():
            p = V((W.x + s * dx, W.y, K.z + dz))
            par = side + "_hand"
            for k, L in enumerate(segs):
                q = p + V((0, 0, -L))
                nm = "%s_%s%d" % (side, f, k + 1)
                bones.append([nm, par, p, q, up])
                par = nm
                p = q
        # thumb: from the heel of the hand, out toward the middle and down
        p = W + V((-s * 0.024, -0.012, -0.022))
        d = V((-s * 0.55, -0.3, -0.78)).normalized()
        tup = V((-s * 0.75, 0.6, 0.0)).normalized()
        tup = (tup - d * tup.dot(d)).normalized()
        par = side + "_hand"
        for k, L in enumerate((0.042, 0.032, 0.026)):
            q = p + d * L
            nm = "%s_thumb%d" % (side, k + 1)
            bones.append([nm, par, p, q, tup])
            par = nm
            p = q
    return bones


BONES = rig_bones()
BY = {b[0]: b for b in BONES}


# ------------------------------------------------------------ geometry
def mat(name, rgb):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = (*rgb, 1)
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*rgb, 1)
    return m


def _frames(pts):
    tans = []
    for i in range(len(pts)):
        a = pts[max(i - 1, 0)]
        b = pts[min(i + 1, len(pts) - 1)]
        tans.append((b - a).normalized())
    ref = V((0, 1, 0)) if abs(tans[0].y) < 0.9 else V((1, 0, 0))
    n = tans[0].cross(ref).normalized()
    out = []
    for i, t in enumerate(tans):
        if i > 0:
            n = (n - t * n.dot(t)).normalized()
        out.append((t, n, t.cross(n).normalized()))
    return out


def tube(bm, pts, radii, sides=10, flat=1.0, cap0=True, cap1=True, fold=None):
    """A tube in Godot space; `flat` squashes it along the frame's second axis."""
    rings = []
    for k, (p, (t, n, b)) in enumerate(zip(pts, _frames(pts))):
        ring = []
        for i in range(sides):
            a = TAU * i / sides
            r = radii[k] * (fold(a, k) if fold else 1.0)
            ring.append(bm.verts.new(p + n * math.cos(a) * r + b * math.sin(a) * r * flat))
        rings.append(ring)
    for k in range(len(rings) - 1):
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]))
    # rounded tips: a cone point a little past the end
    if cap0:
        t = (pts[0] - pts[1]).normalized()
        c = bm.verts.new(pts[0] + t * radii[0] * 0.6)
        for i in range(sides):
            bm.faces.new((rings[0][(i + 1) % sides], rings[0][i], c))
    if cap1:
        t = (pts[-1] - pts[-2]).normalized()
        c = bm.verts.new(pts[-1] + t * radii[-1] * 0.7)
        for i in range(sides):
            bm.faces.new((rings[-1][i], rings[-1][(i + 1) % sides], c))


def lerp_pts(a, b, n):
    return [a.lerp(b, i / (n - 1)) for i in range(n)]


def hand_mesh(side, s):
    """Palm, fingers, thumb and the wrist up into the cuff (skin)."""
    bm = bmesh.new()
    W = BY[side + "_hand"][2]
    K = BY[side + "_hand"][3]
    # palm: a flattened, rounded slab from the wrist to the knuckles
    pts = lerp_pts(W + V((0, 0, 0.02)), K + V((0, 0, 0.004)), 6)
    widths = [0.032, 0.036, 0.039, 0.041, 0.042, 0.04]
    tube(bm, pts, widths, 14, flat=0.36)
    # the wrist and a bit of forearm, into the sleeve
    W0 = BY[side + "_fore"][2]
    tube(bm, lerp_pts(W0.lerp(W, 0.6), W + V((0, 0, -0.01)), 5), [0.034, 0.032, 0.03, 0.03, 0.032], 12, flat=0.72,
         cap0=False, cap1=False)
    for f, (dx, dz, segs, r) in FINGERS.items():
        chain = [BY["%s_%s%d" % (side, f, k + 1)] for k in range(3)]
        pts = [chain[0][2] + V((0, 0, 0.012))] + [c[3] for c in chain]
        pts = [pts[0]] + [chain[0][2]] + pts[1:]
        tube(bm, pts, [r * 1.05, r * 1.05, r * 0.95, r * 0.88, r * 0.8], 8, flat=0.85)
    chain = [BY["%s_thumb%d" % (side, k + 1)] for k in range(3)]
    pts = [chain[0][2] - (chain[0][3] - chain[0][2]).normalized() * 0.01] + [chain[0][2]] + [c[3] for c in chain]
    tube(bm, pts, [0.016, 0.015, 0.012, 0.011, 0.0095], 8, flat=0.85)
    return bm


def sleeve_mesh(side, s):
    """Work-jacket sleeve: from behind the shoulder to a turned cuff."""
    bm = bmesh.new()
    S = BY[side + "_upper"][2]
    E = BY[side + "_upper"][3]
    W = BY[side + "_fore"][3]
    pts = lerp_pts(S + V((0, 0, 0.08)), E, 6) + lerp_pts(E, W + V((0, 0, 0.045)), 7)[1:]
    n = len(pts)
    radii = [0.062 - 0.016 * k / (n - 1) for k in range(n)]
    tube(bm, pts, radii, 14, flat=0.9, cap0=False, cap1=False,
         fold=lambda a, k: 1.0 + 0.05 * math.sin(a * 3 + k * 1.7) * (1.0 if 3 < k < 9 else 0.4))
    # the cuff: a thicker band at the wrist end
    c = W + V((0, 0, 0.045))
    tube(bm, [c + V((0, 0, 0.03)), c + V((0, 0, 0.0)), c + V((0, 0, -0.004))], [0.049, 0.05, 0.047], 14, flat=0.9,
         cap0=False, cap1=False)
    return bm


def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (a + ab * t - p).length


def make_obj(bm, name, material, cands):
    """bmesh in Godot space -> Blender object, weighted to the nearest of `cands`."""
    gpos = [v.co.copy() for v in bm.verts]
    for v in bm.verts:
        v.co = gb(v.co)
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    me.materials.append(material)
    for p in me.polygons:
        p.use_smooth = True
    groups = {c: o.vertex_groups.new(name=c) for c in cands}
    for i, p in enumerate(gpos):
        ds = sorted(((seg_dist(p, BY[c][2], BY[c][3]), c) for c in cands))[:3]
        ws = [(1.0 / (d + 0.003) ** 4, c) for d, c in ds]
        tot = sum(w for w, _ in ws)
        for w, c in ws:
            if w / tot > 0.02:
                groups[c].add([i], w / tot, "REPLACE")
    return o


def armature():
    arm = bpy.data.armatures.new("arms_rig")
    rig = bpy.data.objects.new("arms_rig", arm)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    eb = {}
    for nm, par, h, t, up in BONES:
        b = arm.edit_bones.new(nm)
        b.head = gb(h)
        b.tail = gb(t)
        b.align_roll(gb(up))
        if par:
            b.parent = eb[par]
        eb[nm] = b
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def flashlight():
    """A 1950s flashlight: ribbed chrome barrel, a flared head with its lens
    at -Z, a slide switch. Origin at the middle of the grip."""
    bm = bmesh.new()
    prof = [(0.0, 0.085), (0.017, 0.085), (0.019, 0.08)]
    for k in range(10):  # ribbed grip
        z = 0.075 - k * 0.012
        prof += [(0.0195, z), (0.0182, z - 0.006)]
    prof += [(0.019, -0.05), (0.02, -0.06), (0.03, -0.095), (0.032, -0.11), (0.031, -0.115), (0.0, -0.115)]
    sides = 16
    rings = []
    for r, z in prof:
        rings.append([bm.verts.new(V((math.cos(TAU * i / sides) * r, math.sin(TAU * i / sides) * r, z))) for i in range(sides)])
    for k in range(len(rings) - 1):
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]))
    for v in bm.verts:
        v.co = gb(v.co)
    me = bpy.data.meshes.new("flashlight")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("flashlight", me)
    bpy.context.scene.collection.objects.link(o)
    me.materials.append(mat("metal", (0.5, 0.5, 0.48)))
    for p in me.polygons:
        p.use_smooth = True
    # lens (glass) and the switch
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, segments=16, radius=0.028)
    for v in bm.verts:
        v.co = gb(V((v.co.x, v.co.y, -0.1155)))
    me2 = bpy.data.meshes.new("lens")
    bm.to_mesh(me2)
    bm.free()
    lens = bpy.data.objects.new("lens", me2)
    bpy.context.scene.collection.objects.link(lens)
    me2.materials.append(mat("lens", (0.95, 0.92, 0.8)))
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = gb(V((v.co.x * 0.008, v.co.y * 0.006 + 0.021, v.co.z * 0.02 + 0.02)))
    me3 = bpy.data.meshes.new("switch")
    bm.to_mesh(me3)
    bm.free()
    sw = bpy.data.objects.new("switch", me3)
    bpy.context.scene.collection.objects.link(sw)
    me3.materials.append(mat("black", (0.07, 0.07, 0.08)))
    bpy.ops.object.select_all(action="DESELECT")
    for x in (o, lens, sw):
        x.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.join()
    return o


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    from build_creature import cavity
    skin = mat("hand_skin", (0.62, 0.47, 0.39))
    cloth = mat("jacket", (0.36, 0.3, 0.22))
    rig = armature()
    objs = []
    for side, s in (("L", -1.0), ("R", 1.0)):
        hand_b = [b[0] for b in BONES if b[0].startswith(side) and b[0] != side + "_upper"]
        objs.append(make_obj(hand_mesh(side, s), side + "_hand_mesh", skin, hand_b))
        objs.append(make_obj(sleeve_mesh(side, s), side + "_sleeve", cloth, [side + "_upper", side + "_fore"]))
    # one mesh, two materials
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    body = bpy.context.view_layer.objects.active
    body.name = "arms"
    # rounder: one level of subdivision (the weights follow)
    bpy.context.view_layer.objects.active = body
    sd = body.modifiers.new("smooth", "SUBSURF")
    sd.levels = 1
    bpy.ops.object.modifier_apply(modifier="smooth")
    cavity(body)
    body.parent = rig
    md = body.modifiers.new("rig", "ARMATURE")
    md.object = rig
    # export the arms
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = rig
    kw = dict(filepath=os.path.join(OUT, "arms.glb"), export_format="GLB", use_selection=True, export_skins=True,
              export_animations=False, export_yup=True, export_apply=False)
    for extra in ({"export_vertex_color": "ACTIVE"}, {"export_colors": True}, {}):
        try:
            bpy.ops.export_scene.gltf(**kw, **extra)
            break
        except TypeError:
            continue
    rigd = [{"name": n, "parent": p, "head": list(h), "tail": list(t), "up": list(u)} for n, p, h, t, u in BONES]
    with open(os.path.join(OUT, "arms_rig.json"), "w") as f:
        json.dump(rigd, f, indent=1)
    fl = flashlight()
    fl.location = (3, 0, 0)
    bpy.ops.object.select_all(action="DESELECT")
    fl.select_set(True)
    bpy.context.view_layer.objects.active = fl
    loc = fl.location.copy()
    fl.location = (0, 0, 0)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "flashlight.glb"), export_format="GLB", use_selection=True,
                              export_yup=True, export_apply=True, export_animations=False)
    fl.location = loc
    tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
    print("ARMS %d tris, %d bones" % (tris, len(BONES)))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "arms.blend"))


if __name__ == "__main__":
    main()
