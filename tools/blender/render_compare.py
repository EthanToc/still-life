# Renders the sculpted body next to the current primitive one, in the same
# pose, for judging before it goes in the game.
#   blender -b <dir>/creature_body.blend --python tools/blender/render_compare.py -- --dump=<dir with joints_*.json, current_*.glb> --out=<dir>
# Writes compare_<pose>_<view>.png (clean light) and game_<pose>.png (the
# game's 320x180 with a torch, light stepped like the game's shader, shown 4x).

import bpy, json, math, os, struct, sys
from mathutils import Vector, Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_creature as BC

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
DUMP = next(a[7:] for a in ARGS if a.startswith("--dump="))
OUT = next((a[6:] for a in ARGS if a.startswith("--out=")), DUMP)
POSES = next((a[8:] for a in ARGS if a.startswith("--poses=")), "stand,rear").split(",")
os.makedirs(OUT, exist_ok=True)

GAP = 1.5  # metres between the figures


def load_pose(kind):
    with open(os.path.join(DUMP, "joints_%s.json" % kind)) as f:
        d = json.load(f)
    def vec(x):
        if isinstance(x, list) and len(x) == 3 and all(isinstance(c, (int, float)) for c in x):
            return Vector(x)
        if isinstance(x, list):
            return [vec(c) for c in x]
        return x
    return {k: vec(v) for k, v in d.items()}


def pose_rig(rig, p):
    """Put every bone where the game's pose puts it: the head at its joint,
    pointing at the next, rolled toward the same reference as at rest.
    This is what the game will do with Skeleton3D.set_bone_global_pose."""
    bones = BC.bone_list(p)
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()
    for name, h, t, _par, rollv, _r, _reg in bones:
        pb = rig.pose.bones[name]
        H, T = BC.gb(h), BC.gb(t)
        y = T - H
        ln = y.length
        y.normalize()
        z = BC.gb(rollv)
        z = z - y * z.dot(y)
        if z.length < 1e-3:
            # reference along the bone: keep the rest roll, swung onto the new direction
            rest = pb.bone.matrix_local.to_3x3()
            q = rest.col[1].rotation_difference(y)
            z = q @ rest.col[2]
        z.normalize()
        x = y.cross(z).normalized()
        s = ln / pb.bone.length
        m = Matrix.Identity(4)
        for i in range(3):
            m[i][0], m[i][1], m[i][2], m[i][3] = x[i], y[i] * s, z[i], H[i]
        pb.matrix = m
        bpy.context.view_layer.update()


def glb_node_order(path):
    """Mesh node names in the order the game created them."""
    with open(path, "rb") as f:
        f.read(12)
        ln, _typ = struct.unpack("<II", f.read(8))
        js = json.loads(f.read(ln))
    root = js["nodes"][js["scenes"][0]["nodes"][0]]
    return [js["nodes"][i].get("name", "") for i in root.get("children", [])]


def import_current(kind, offset, keep):
    """keep: 'all', 'organs' (cloak, webs, frill, quills, bladders) or 'body'."""
    path = os.path.join(DUMP, "current_%s.glb" % kind)
    order = glb_node_order(path)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    by_name = {o.name.split(".")[0]: o for o in new}  # a second import adds .001 suffixes
    root = [o for o in new if o.parent is None]
    for r in root:
        r.location.x += offset
    # body primitives are the first 69 children, organs up to the eyes
    for i, n in enumerate(order):
        o = by_name.get(n)
        if o is None:
            continue
        organ = 69 <= i < len(order) - 3
        eye = i >= len(order) - 3
        mouth = i == 18
        if keep == "organs" and not organ:
            new.remove(o)
            bpy.data.objects.remove(o)
            continue
        if o.type == "MESH":
            o.data.materials.clear()
            o.data.materials.append(MAT["eye"] if eye else MAT["mouth"] if mouth else MAT["flesh"])
    return new


def make_mats():
    flesh = BC.material("cmp_flesh", BC.FLESH, use_vcol=False)
    eye = BC.material("cmp_eye", tuple(BC.srgb_to_lin(c) for c in (0.86, 0.84, 0.74)), use_vcol=False)
    mouth = BC.material("cmp_mouth", tuple(BC.srgb_to_lin(c) for c in (0.16, 0.03, 0.04)), use_vcol=False)
    for m in (flesh, eye, mouth):
        m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.62
    return {"flesh": flesh, "eye": eye, "mouth": mouth}


def engine(scene):
    for e in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
        try:
            scene.render.engine = e
            return
        except TypeError:
            continue


def studio(scene):
    for o in [o for o in bpy.data.objects if o.type in ("LIGHT", "CAMERA") or o.name == "floor"]:
        bpy.data.objects.remove(o)
    w = bpy.data.worlds.new("w") if not scene.world else scene.world
    scene.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.03, 0.03, 0.035, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    bpy.ops.mesh.primitive_plane_add(size=30, location=(GAP, 0, 0))
    fl = bpy.context.object
    fl.name = "floor"
    fm = BC.material("floor", (0.05, 0.05, 0.055), use_vcol=False)
    fl.data.materials.append(fm)
    def area(name, loc, energy, size, target):
        d = bpy.data.lights.new(name, "AREA")
        d.energy = energy
        d.size = size
        o = bpy.data.objects.new(name, d)
        scene.collection.objects.link(o)
        o.location = loc
        o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    area("key", (GAP - 2.5, -3.5, 3.2), 900, 2.0, (GAP, 0, 1.2))
    area("fill", (GAP + 3.5, -2.5, 1.5), 160, 3.0, (GAP, 0, 1.0))
    area("rim", (GAP + 1.0, 3.5, 3.0), 700, 1.5, (GAP, 0, 1.4))


def camera(scene, loc, target, lens=50, name="cam"):
    c = bpy.data.cameras.new(name)
    c.lens = lens
    o = bpy.data.objects.new(name, c)
    scene.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    scene.camera = o
    return o


def render(scene, path, w, h, samples=48):
    scene.render.resolution_x = w
    scene.render.resolution_y = h
    scene.render.resolution_percentage = 100
    try:
        scene.eevee.taa_render_samples = samples
    except AttributeError:
        pass
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def game_look(scene, kind, x, tag, show):
    """The game's view: 320x180, a torch from eye height, light in steps.
    Only `show` (and the floor) is drawn."""
    for o in [o for o in bpy.data.objects if o.type in ("LIGHT", "CAMERA")]:
        bpy.data.objects.remove(o)
    keep = set(o.name for o in show)
    for o in bpy.data.objects:
        if o.type == "MESH" and o.name != "floor":
            o.hide_render = o.name not in keep
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.004, 0.004, 0.005, 1)
    eye = Vector((x + 0.5, -3.2, 1.55))
    tgt = Vector((x, 0, 1.0))
    camera(scene, eye, tgt, lens=24, name="gamecam")
    d = bpy.data.lights.new("torch", "SPOT")
    d.energy = 900
    d.spot_size = math.radians(42)
    d.spot_blend = 0.5
    d.shadow_soft_size = 0.02
    o = bpy.data.objects.new("torch", d)
    scene.collection.objects.link(o)
    o.location = eye + Vector((0.18, 0.0, -0.25))
    o.rotation_euler = (tgt - o.location).to_track_quat("-Z", "Y").to_euler()
    path = os.path.join(OUT, "_raw.png")
    scene.view_settings.view_transform = "Standard"
    render(scene, path, 320, 180, samples=16)
    import numpy as np
    img = bpy.data.images.load(path)
    px = np.array(img.pixels[:]).reshape(180, 320, 4)
    rgb = px[:, :, :3]
    lum = rgb @ np.array([0.2126, 0.7152, 0.0722])
    q = np.round(lum * 6.0) / 6.0
    rgb = rgb * (q / np.maximum(lum, 1e-4))[:, :, None]
    px[:, :, :3] = np.clip(rgb, 0, 1)
    big = px.repeat(4, axis=0).repeat(4, axis=1)
    out = bpy.data.images.new("game_big", 1280, 720, alpha=True)
    out.pixels = big.ravel().tolist()
    out.filepath_raw = os.path.join(OUT, "game_%s_%s.png" % (kind, tag))
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(img)
    os.remove(path)
    for o in bpy.data.objects:
        o.hide_render = False


MAT = {}


def main():
    scene = bpy.context.scene
    engine(scene)
    scene.view_settings.view_transform = "AgX" if "AgX" in [i.identifier for i in scene.view_settings.bl_rna.properties["view_transform"].enum_items] else "Filmic"
    MAT.update(make_mats())
    rig = bpy.data.objects["creature_rig"]
    for kind in POSES:
        p = load_pose(kind)
        pose_rig(rig, p)
        # left: as it is now; middle: new body wearing the current organs; right: new body bare
        imported = import_current(kind, 0.0, "all")
        first = list(imported)
        rig.location.x = GAP
        imported += import_current(kind, GAP, "organs")
        twin = rig.copy()
        twin.data = rig.data
        scene.collection.objects.link(twin)
        twin.location.x = 2 * GAP
        twins = []
        for c in rig.children:
            cc = c.copy()
            cc.data = c.data
            scene.collection.objects.link(cc)
            cc.parent = twin
            for m in cc.modifiers:
                if m.type == "ARMATURE":
                    m.object = twin
            twins.append(cc)
        twin.animation_data_clear()
        bpy.context.view_layer.update()
        pose_rig(twin, p)
        studio(scene)
        camera(scene, (GAP + 0.4, -6.6, 1.5), (GAP, 0, 1.0), lens=35)
        render(scene, os.path.join(OUT, "compare_%s_front.png" % kind), 1920, 1080)
        camera(scene, (GAP + 6.0, -3.0, 1.4), (GAP, 0, 1.0), lens=35, name="cam_side")
        render(scene, os.path.join(OUT, "compare_%s_threequarter.png" % kind), 1920, 1080)
        # heads close: current and new, three-quarter from the front
        h = BC.head_frame(p)[0]
        hb = BC.gb(h)
        for x, tag in ((0.0, "current"), (2 * GAP, "new")):
            camera(scene, (hb.x + x + 0.45, hb.y - 0.6, hb.z + 0.08), (hb.x + x, hb.y, hb.z - 0.04), lens=50, name="cam_head")
            render(scene, os.path.join(OUT, "head_%s_%s.png" % (kind, tag)), 1200, 1200)
        mid = [o for o in imported if o not in first] + list(rig.children)
        game_look(scene, kind, 0.0, "current", first)
        game_look(scene, kind, GAP, "new", mid)
        for o in imported + twins + [twin]:
            if o.name in bpy.data.objects:
                bpy.data.objects.remove(o)
        rig.location.x = 0.0
    print("RENDERED", OUT)


if __name__ == "__main__":
    main()
