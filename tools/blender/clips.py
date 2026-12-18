# The sitter's clips: key poses and timing, baked with anim.py.
#   blender -b <dir>/creature_body.blend --python tools/blender/clips.py -- --dump=<poses dir> --out=<dir> [--clips=strike] [--video] [--live]
# For each clip writes <out>/clip_<name>.json (the game's joint data, 60 fps),
# keys it onto the rig as a Blender action, and with --video renders
# <out>/clip_<name>.mp4. --live opens it in a Blender window and plays it on a loop.

import bpy, json, math, os, sys
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_creature as BC
import anim

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
DUMP = next(a[7:] for a in ARGS if a.startswith("--dump="))
OUT = next((a[6:] for a in ARGS if a.startswith("--out=")), DUMP)
WANT = next((a[8:] for a in ARGS if a.startswith("--clips=")), "strike").split(",")
VIDEO = "--video" in ARGS
LIVE = "--live" in ARGS


def K(name):
    with open(os.path.join(DUMP, "joints_%s.json" % name)) as f:
        return json.load(f)


# ---------------------------------------------------------------- clips

def strike():
    """Calm, then a dart (study P7). It stands listening the wrong way. Its
    head snaps round to you and overshoots, and it goes dead still. Then,
    with no wind-up, it rears and lunges at you in a tenth of a second,
    the right arm a beat ahead of the left, neck and arms arriving after
    the body and overshooting toward your face, and settles there."""
    fast = {"neck": (8.0, 0.4, 1.2), "head": (8.0, 0.4, 1.2), "arms": (7.0, 0.45, 1.0),
            "fingers": (9.0, 0.4, 1.5), "spine": (5.0, 0.6, 0.5), "pelvis": (4.0, 0.7, 0.0),
            "root": (4.5, 0.6, 0.0), "ribs": (5.0, 0.45, 1.2), "jaw": (9.0, 0.35, 1.0),
            "legs": (5.0, 0.7, 0.3), "frill": (6.0, 0.45, 1.0), "sacs": (3.0, 0.45, 0.0)}
    keys = [
        {"t": 0.0, "pose": K("listen_away"), "root": [0, 0, 0]},
        {"t": 0.45, "dur": 0.0, "pose": K("listen_you"),
         "springs": {"neck": (4.5, 0.45, 1.6), "head": (4.5, 0.45, 1.6)}},
        {"t": 1.25, "dur": 0.1, "pose": K("rear"), "root": [0, 0, 1.45], "springs": fast,
         "lag": 0.3, "delay": {"arms.0": 0.05}},
    ]
    return keys, 2.8


CLIPS = {"strike": strike}


# ---------------------------------------------------------------- blender

def vec(v):
    if isinstance(v, list) and len(v) == 3 and all(isinstance(c, (int, float)) for c in v):
        return Vector(v)
    if isinstance(v, list):
        return [vec(c) for c in v]
    if isinstance(v, dict):
        return {k: vec(x) for k, x in v.items()}
    return v


def key_rig(rig, frames, name):
    """Every frame onto the rig as keys, so the clip plays and scrubs in Blender."""
    scene = bpy.context.scene
    scene.render.fps = anim.FPS
    scene.frame_start, scene.frame_end = 1, len(frames)
    rig.animation_data_clear()
    rig.rotation_mode = "XYZ"
    prevq = {}
    for i, fr in enumerate(frames, 1):
        basis = BC.pose_rig(rig, vec(fr["pose"]))
        for pb in rig.pose.bones:
            q = pb.rotation_quaternion
            if pb.name in prevq and q.dot(prevq[pb.name]) < 0:
                pb.rotation_quaternion = -q
            prevq[pb.name] = pb.rotation_quaternion.copy()
            pb.keyframe_insert("location", frame=i)
            pb.keyframe_insert("rotation_quaternion", frame=i)
            pb.keyframe_insert("scale", frame=i)
        rig.location = BC.gb(Vector(fr["root"]))
        rig.rotation_euler = (0.0, 0.0, fr["yaw"])
        rig.keyframe_insert("location", frame=i)
        rig.keyframe_insert("rotation_euler", frame=i)
    if rig.animation_data and rig.animation_data.action:
        rig.animation_data.action.name = "clip_" + name


def stage(scene):
    """A dim room and the player's torch, the player 2.2 m in front of it."""
    for o in [o for o in bpy.data.objects if o.type in ("LIGHT", "CAMERA") or o.name == "floor"]:
        bpy.data.objects.remove(o)
    w = scene.world or bpy.data.worlds.new("w")
    scene.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.012, 0.012, 0.015, 1)
    bpy.ops.mesh.primitive_plane_add(size=30)
    fl = bpy.context.object
    fl.name = "floor"
    fl.data.materials.append(BC.material("floor", (0.04, 0.04, 0.045), use_vcol=False))
    eye = Vector((0.6, -4.6, 1.55))
    tgt = Vector((0.0, -0.4, 1.1))
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.lens = 26
    scene.collection.objects.link(cam)
    cam.location = eye
    cam.rotation_euler = (tgt - eye).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    for name, kind, loc, energy, size in (("torch", "SPOT", eye + Vector((0.15, 0, -0.25)), 700, 0.02),
                                          ("fill", "AREA", Vector((-2.5, -2.0, 2.6)), 120, 3.0),
                                          ("rim", "AREA", Vector((1.2, 3.0, 2.8)), 450, 1.5)):
        d = bpy.data.lights.new(name, kind)
        d.energy = energy
        if kind == "SPOT":
            d.spot_size = math.radians(55)
            d.spot_blend = 0.5
            d.shadow_soft_size = size
        else:
            d.size = size
        o = bpy.data.objects.new(name, d)
        scene.collection.objects.link(o)
        o.location = loc
        o.rotation_euler = (Vector((0, 0, 1.0)) - loc).to_track_quat("-Z", "Y").to_euler()


def render_video(scene, path):
    for e in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
        try:
            scene.render.engine = e
            break
        except TypeError:
            continue
    try:
        scene.eevee.taa_render_samples = 16
    except AttributeError:
        pass
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    if hasattr(scene.render.image_settings, "media_type"):
        scene.render.image_settings.media_type = "VIDEO"   # Blender 5: video is its own media type
    scene.render.image_settings.file_format = "FFMPEG"
    scene.render.ffmpeg.format = "MPEG4"
    scene.render.ffmpeg.codec = "H264"
    scene.render.ffmpeg.constant_rate_factor = "HIGH"
    scene.render.filepath = path
    bpy.ops.render.render(animation=True)


def main():
    scene = bpy.context.scene
    rig = bpy.data.objects["creature_rig"]
    for name in WANT:
        keys, length = CLIPS[name]()
        frames = anim.bake(keys, length)
        path = os.path.join(OUT, "clip_%s.json" % name)
        anim.save(frames, path, name)
        print("BAKED", name, len(frames), "frames ->", path, flush=True)
        key_rig(rig, frames, name)
    stage(scene)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "clips.blend"))
    if VIDEO:
        for name in WANT:
            render_video(scene, os.path.join(OUT, "clip_%s.mp4" % name))
            print("VIDEO", name, flush=True)
    if LIVE:
        def play():
            for win in bpy.context.window_manager.windows:
                for area in win.screen.areas:
                    if area.type == "VIEW_3D":
                        area.spaces.active.shading.type = "MATERIAL"
                        r3 = area.spaces.active.region_3d
                        r3.view_perspective = "CAMERA"
                        with bpy.context.temp_override(window=win, area=area):
                            bpy.ops.screen.animation_play()
                        return None
            return None
        bpy.app.timers.register(play, first_interval=1.5)


main()
