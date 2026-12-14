"""Shrinks the downloaded CC0 models for the game: one mesh each, decimated hard
to the triangle budget in assets.json, flat shaded, and with no textures. Each
material slot is renamed to the game material (Props.MATS) listed in "mats",
so the model wears the same colours and texels as the rest of the house.
usage: blender -b -P models.py -- <download folder> <art/cc0/models>
"""
import bmesh, bpy, json, os, sys

src, out = sys.argv[sys.argv.index("--") + 1:][:2]
here = os.path.dirname(os.path.abspath(__file__))
models = json.load(open(os.path.join(here, "assets.json")))["models"]
os.makedirs(out, exist_ok=True)

for name, spec in models.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    d = name if os.path.isdir(os.path.join(src, "model", name)) else spec["id"]
    bpy.ops.import_scene.gltf(filepath=os.path.join(src, "model", d, d + ".gltf"))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    # sets that hold several things: only the named pieces
    if "keep" in spec:
        meshes = [o for o in meshes if any(k in o.name for k in spec["keep"])
                  and not any(k in o.name for k in spec.get("drop", []))]
    for o in meshes:
        o.data = o.data.copy()
        w = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = w
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # glTF splits vertices along every texture seam, and on round shapes the
    # decimator then tears them open along those lines: "weld" joins them first
    # (not the default: on boxy things with thin walls it does worse)
    if spec.get("weld"):
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0002)
        bm.to_mesh(ob.data)
        bm.free()
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    if tris > spec["tris"]:
        m = ob.modifiers.new("d", "DECIMATE")
        m.ratio = spec["tris"] / tris
        m.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=m.name)
    # one slot per game material: slots that share a name are merged on export
    made = {}
    for i, slot in enumerate(ob.material_slots):
        want = spec["mats"][min(i, len(spec["mats"]) - 1)]
        if want not in made:
            made[want] = bpy.data.materials.new(want)
            made[want].name = want
        slot.material = made[want]
    # a one-material tool: handle and head, cut across its longest side.
    # [fraction up that side, material below, material above]
    if "split" in spec:
        at, low, high = spec["split"]
        co = [v.co for v in ob.data.vertices]
        axis = max(range(3), key=lambda k: ob.dimensions[k])
        lo = min(c[axis] for c in co)
        cut = lo + (max(c[axis] for c in co) - lo) * at
        ob.data.materials.clear()
        for want in (low, high):
            m = made.get(want) or bpy.data.materials.new(want)
            made[want] = m
            ob.data.materials.append(m)
        for p in ob.data.polygons:
            p.material_index = 1 if p.center[axis] > cut else 0
    for p in ob.data.polygons:
        p.use_smooth = False
    for other in [o for o in bpy.context.scene.objects if o != ob]:
        bpy.data.objects.remove(other)
    ob.name = name
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + ".glb"), export_format="GLB",
                              export_materials="EXPORT", export_image_format="NONE", export_yup=True)
    print("MODEL", name, tris, "->", sum(len(p.vertices) - 2 for p in ob.data.polygons),
          "mats", len(ob.material_slots), "size", [round(v, 2) for v in ob.dimensions])
