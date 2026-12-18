# Builds the sitter in an open Blender window, one step at a time, so it can
# be watched: the bones, each piece of the body, the pieces fusing into one
# skin, the skinning, then it folds into the game's standing pose next to
# the creature as it is now. The caption over the viewport says each step.
#   blender --factory-startup --python tools/blender/live_build.py -- --out=<dir> --dump=<dir with joints_*.json, current_*.glb>
# Saves the same creature_body.glb / .blend / rig.json as build_creature.py.

import bpy, math, os, sys
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_creature as BC
import render_compare as RC

PAUSE = 1.4     # seconds each step stays up
POSE_STEPS = 60


def view3d():
    for win in bpy.context.window_manager.windows:
        for area in win.screen.areas:
            if area.type == "VIEW_3D":
                region = next(r for r in area.regions if r.type == "WINDOW")
                return win, area, region
    return None, None, None


def look(area, at, dist, yaw=30.0, pitch=82.0):
    r3 = area.spaces.active.region_3d
    r3.view_perspective = "PERSP"
    r3.view_location = at
    r3.view_distance = dist
    r3.view_rotation = Euler((math.radians(pitch), 0.0, math.radians(yaw))).to_quaternion()


def steps():
    win, area, region = view3d()
    sp = area.spaces.active
    sp.shading.type = "SOLID"
    sp.shading.color_type = "MATERIAL"
    sp.overlay.show_floor = True
    look(area, Vector((0, 0, 1.05)), 4.2)
    st = {}
    for caption in BC.build_steps(st, live=True):
        if "rig" in st:
            st["rig"].show_in_front = True
        yield caption, PAUSE
    rig = st["rig"]
    sp.shading.type = "MATERIAL"
    yield "flesh colour and crease shading", PAUSE * 1.5
    # fold into the game's standing pose
    p = RC.load_pose("stand")
    RC.pose_rig(rig, p)
    goal = {pb.name: pb.matrix_basis.copy() for pb in rig.pose.bones}
    for i in range(1, POSE_STEPS + 1):
        t = i / POSE_STEPS
        t = t * t * (3 - 2 * t)
        for pb in rig.pose.bones:
            l, q, s = goal[pb.name].decompose()
            pb.matrix_basis = Matrix.LocRotScale(l * t, Matrix.Identity(3).to_quaternion().slerp(q, t), Vector((1, 1, 1)).lerp(s, t))
        yield "into the game's standing pose", 1 / 30
    # the creature as it is now, beside it
    RC.MAT.update(RC.make_mats())
    RC.import_current("stand", -1.4, "all")
    look(area, Vector((-0.7, 0, 1.1)), 5.2, yaw=18.0)
    yield "left: as it is now   right: the new body (cloak, frill and bladders stay as they are)", 0


def main():
    gen = steps()

    def tick():
        win, area, region = view3d()
        try:
            with bpy.context.temp_override(window=win, area=area, region=region):
                caption, wait = next(gen)
        except StopIteration:
            return None
        area.header_text_set("Building the sitter:  " + caption)
        print("LIVE", caption, flush=True)
        return wait if wait > 0 else None

    bpy.app.timers.register(tick, first_interval=2.0)


main()
