# Builds your car (scripts/car.gd): an old four-door sedan, body, glass and
# a full interior, as one .glb with the parts the opening drive moves kept
# as their own nodes.
#   blender -b --factory-startup --python tools/blender/build_car.py -- --out=<dir>
# Writes <dir>/car.glb and <dir>/car.blend.
#
# Everything is placed in Godot's frame (x to the driver's side, y up, z to
# the front; g2b turns that into Blender's) at the sizes car.gd drives:
# 4.6 m long, 1.8 m wide, wheels 0.33 m on a 2.8 m wheelbase, left-hand
# drive with the driver at x 0.38. Nodes car.gd looks for by name:
#   door       the driver's door, its origin on the front hinge (opens about y)
#   steering   the steering wheel, its origin at the hub, the rim round its
#              local z (car.gd tilts it onto the column and turns it)
#   wheel_*    the four road wheels, origins on the axles (roll about x)
#   glass*     the windows: hidden while the camera is in the driver's seat
# Material slots are named after Props.MATS keys.

import bpy, bmesh, math, os, sys
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_props as bp
from build_props import lathe, tube, curve_pts, obj_from_bm, apply_all, mat, TAU

bp.COLS.update({"car": (0.3, 0.34, 0.4), "glass": (0.5, 0.58, 0.58), "steel": (0.6, 0.62, 0.64),
                "lens": (0.9, 0.85, 0.7)})
LEN, WID = 4.6, 1.8
WB, TRACK, WR = 1.4, 0.78, 0.33      # half wheelbase, half track, wheel radius
ZF, ZR = 0.76, -1.46                 # windscreen and rear window bases
ROOF_F, ROOF_R, ROOF_Y = 0.12, -0.86, 1.4


def g2b(v):
    return Vector((v[0], -v[2], v[1]))


def gbox(size, at, material, name="box", bevel=0.01, rot=(0.0, 0.0, 0.0)):
    """A box in Godot's frame: size and centre (x, y, z), rot about Godot's x, y, z."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    rx, ry, rz = rot
    for v in bm.verts:
        p = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        p.rotate(bp.Matrix.Rotation(rz, 3, "Z"))
        p.rotate(bp.Matrix.Rotation(rx, 3, "X"))
        p.rotate(bp.Matrix.Rotation(ry, 3, "Y"))
        v.co = g2b(p + Vector(at))
    o = obj_from_bm(bm, name, material, smooth=False)
    if bevel > 0:
        b = o.modifiers.new("bevel", "BEVEL")
        b.width = bevel
        b.segments = 2
        b.limit_method = "ANGLE"
    return o


def gtube(pts, radii, sides=8, name="tube", material="steel", caps=True):
    return tube([g2b(p) for p in pts], radii, sides, name, material, caps)


def ring(centre, r, tube_r, normal, name, material, sides=32, tsides=8):
    """A torus in Godot's frame round `normal`."""
    n = Vector(normal).normalized()
    a = n.orthogonal().normalized()
    b = n.cross(a)
    pts = [Vector(centre) + (a * math.cos(TAU * i / sides) + b * math.sin(TAU * i / sides)) * r for i in range(sides + 1)]
    return tube([g2b(p) for p in pts], tube_r, tsides, name, material, caps=False)


def disc(centre, r, depth, normal, name, material, sides=20):
    """A short cylinder in Godot's frame along `normal`."""
    n = Vector(normal).normalized()
    a = n.orthogonal().normalized()
    b = n.cross(a)
    bm = bmesh.new()
    rings = []
    for d in (0.0, depth):
        rr = []
        for i in range(sides):
            t = TAU * i / sides
            rr.append(bm.verts.new(g2b(Vector(centre) + n * d + (a * math.cos(t) + b * math.sin(t)) * r)))
        rings.append(rr)
    for i in range(sides):
        j = (i + 1) % sides
        bm.faces.new((rings[0][i], rings[0][j], rings[1][j], rings[1][i]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[1])
    return obj_from_bm(bm, name, material, smooth=True)


def prism(poly, axis, lo, hi, name="cut"):
    """A solid: polygon `poly` across Godot axis `axis` ((z, y) for x, (x, z)
    for y, (x, y) for z), extruded
    along it from lo to hi. Used to cut openings."""
    bm = bmesh.new()
    other = {0: [2, 1], 1: [0, 2], 2: [0, 1]}[axis]
    caps = []
    for d in (lo, hi):
        vs = []
        for (u, w) in poly:
            p = [0.0, 0.0, 0.0]
            p[axis] = d
            p[other[0]] = u
            p[other[1]] = w
            vs.append(bm.verts.new(g2b(p)))
        caps.append(vs)
    n = len(poly)
    bm.faces.new(caps[0])
    bm.faces.new(list(reversed(caps[1])))
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((caps[0][i], caps[1][i], caps[1][j], caps[0][j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    o = obj_from_bm(bm, name, "black", smooth=False)
    o.display_type = "WIRE"
    return o


def boolean(o, cutter, op="DIFFERENCE"):
    m = o.modifiers.new("bool", "BOOLEAN")
    m.operation = op
    m.object = cutter
    m.solver = "EXACT"
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier=m.name)


def duplicate(o, name):
    c = o.copy()
    c.data = o.data.copy()
    c.name = name
    bpy.context.scene.collection.objects.link(c)
    return c


def set_all_materials(o, material):
    o.data.materials.clear()
    o.data.materials.append(mat(material))
    for p in o.data.polygons:
        p.material_index = 0


def reorigin(o, pivot):
    """Moves the object's origin to the Godot point `pivot`, the mesh staying put."""
    apply_all(o)
    pb = g2b(pivot)
    o.data.transform(bp.Matrix.Translation(-pb))
    o.location = pb


def join(objs, name):
    return bp.join(objs, name)


# ------------------------------------------------------------ the body

def section(z):
    """The body's outline across at `z`: right-half points from the middle
    of the floor round the side and over the top to the middle of the roof
    (or bonnet, or boot lid). The same count everywhere, so it lofts."""
    end = max(0.0, (abs(z) - 1.85) / 0.45)
    hw = 0.885 - 0.07 * end ** 2
    bottom = 0.27 + 0.12 * end ** 1.5
    if z > ZF:                                            # bonnet: falls to the nose
        belt = 0.905 - 0.1 * ((z - ZF) / (LEN * 0.5 - ZF)) ** 1.6
    elif z < ZR:                                          # boot lid
        belt = 0.92 - 0.06 * ((ZR - z) / (LEN * 0.5 + ZR)) ** 1.4
    else:
        belt = 0.92
    # the glasshouse over the cabin: windscreen, roof, rear window
    if ROOF_R <= z <= ROOF_F:
        top = ROOF_Y + 0.012 * math.cos((z - (ROOF_F + ROOF_R) * 0.5) * 2.2)
    elif ROOF_F < z < ZF:
        t = (z - ROOF_F) / (ZF - ROOF_F)
        top = belt + 0.035 + (ROOF_Y - belt - 0.035) * (1.0 - t) ** 0.85
    elif ZR < z < ROOF_R:
        t = (ROOF_R - z) / (ROOF_R - ZR)
        top = belt + 0.035 + (ROOF_Y - belt - 0.035) * (1.0 - t) ** 0.9
    else:
        top = belt + 0.035
    g = top - belt - 0.035
    s = min(1.0, g / 0.12)
    gwb = hw - 0.075            # glasshouse at the waist
    rhw = 0.655                 # and at the roof
    pts = [(0.0, bottom), (hw - 0.14, bottom), (hw - 0.04, bottom + 0.035), (hw - 0.005, bottom + 0.14),
           (hw, belt - 0.3), (hw + 0.005, belt - 0.16), (hw, belt - 0.05), (hw - 0.03, belt),
           (hw - 0.06, belt + 0.012)]
    deck = [(hw - 0.11, belt + 0.02), (hw - 0.3, belt + 0.028), (hw - 0.55, belt + 0.033), (0.0, belt + 0.035)]
    cab = [(gwb, belt + 0.02), (gwb - (gwb - rhw) * 0.55, belt + 0.02 + g * 0.55), (rhw + 0.005, top - 0.035),
           (0.0, top)]
    for (a, b) in zip(deck, cab):
        pts.append((a[0] + (b[0] - a[0]) * s, a[1] + (b[1] - a[1]) * s))
    return pts


def body_shell():
    zs = [LEN * 0.5 - i * LEN / 92 for i in range(93)]
    bm = bmesh.new()
    rings = []
    for z in zs:
        half = section(z)
        # a loop from the middle of the roof down the left side, across the
        # floor and up the right
        loop = [(-x, y) for (x, y) in reversed(half)] + [(x, y) for (x, y) in half[1:-1]]
        rings.append([bm.verts.new(g2b((x, y, z))) for (x, y) in loop])
    n = len(rings[0])
    for k in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]))
    bm.faces.new(rings[0])
    bm.faces.new(list(reversed(rings[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    o = obj_from_bm(bm, "body", "car", smooth=True)
    o.data.materials.append(mat("coat"))    # the inside of the shell: vinyl trim
    sd = o.modifiers.new("solid", "SOLIDIFY")
    sd.thickness = 0.03
    sd.offset = -1.0
    sd.material_offset = 1
    sd.use_even_offset = True
    apply_all(o)
    return o


# ------------------------------------------------------------ build

def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body = body_shell()
    out = []
    # wheel arches
    for x in (-1, 1):
        for z in (-WB, WB):
            c = disc((x * 0.55, WR, z), 0.39, 0.5, (x, 0, 0), "arch", "black", 32)
            boolean(body, c)
            bpy.data.objects.remove(c)
            liner = lathe([(0.39, -0.17), (0.39, 0.17)], 32, None, "liner", "black", False, False)
            liner.rotation_euler = (0.0, math.radians(90), 0.0)
            liner.location = g2b((x * 0.72, WR, z))
            out.append(liner)
    # the openings: windscreen, rear window, four side windows
    openings = []
    ws = [(0.74, 0.975), (0.6, 1.355), (-0.6, 1.355), (-0.74, 0.975)]          # (x, y), extruded along z
    openings.append(("glass_front", prism(ws, 2, ROOF_F + 0.05, ZF + 0.06)))
    openings.append(("glass_back", prism(ws, 2, ZR - 0.06, ROOF_R - 0.05)))
    for s in (-1, 1):
        front = [(0.6, 0.975), (0.6, 0.995), (0.17, 1.345), (-0.41, 1.345), (-0.41, 0.975)]   # (z, y)
        back = [(-0.5, 0.975), (-0.5, 1.345), (-0.83, 1.345), (-1.17, 0.975)]
        lo, hi = (0.58, 1.05) if s > 0 else (-1.05, -0.58)
        openings.append(("glass_driver" if s > 0 else "glass_side_r", prism(front, 0, lo, hi)))
        openings.append(("glass_rear_l" if s > 0 else "glass_rear_r", prism(back, 0, lo, hi)))
    glass = []
    for (name, cut) in openings:
        pane = duplicate(body, name)
        boolean(pane, cut, "INTERSECT")
        set_all_materials(pane, "glass")
        glass.append(pane)
        boolean(body, cut)
        bpy.data.objects.remove(cut)
    # the driver's door: cut out of the side, hinged at its front edge
    door_cut = prism([(0.56, 0.29), (0.56, 0.955), (-0.43, 0.955), (-0.43, 0.29)], 0, 0.6, 1.05, "door_cut")
    door = duplicate(body, "door")
    boolean(door, door_cut, "INTERSECT")
    boolean(body, door_cut)
    bpy.data.objects.remove(door_cut)
    # the passenger doors' shut lines, a groove where each would open
    for (x, z0, z1) in ((-1, 0.56, -0.43), (-1, -0.47, -1.18), (1, -0.47, -1.18)):
        for z in (z0, z1):
            out.append(gbox((0.006, 0.6, 0.004), (x * 0.888, 0.62, z), "black", "seam", 0.0))
        out.append(gbox((0.012, 0.006, abs(z1 - z0)), (x * 0.88, 0.955, (z0 + z1) * 0.5), "black", "seam", 0.0))
    out += trim()
    out += lights()
    inside = interior()
    door_parts = door_trim()
    # door: its own node, origin on the hinge; its glass and trim go with it
    hinge = (0.885, 0.3, 0.56)
    driver_glass = next(g for g in glass if g.name == "glass_driver")
    glass.remove(driver_glass)
    door = join([door] + door_parts, "door")
    reorigin(door, hinge)
    reorigin(driver_glass, hinge)
    driver_glass.parent = door
    driver_glass.location = (0, 0, 0)
    steering = steering_wheel()
    wheels = road_wheels()
    shell = join([body] + out + inside, "body")
    root = bpy.data.objects.new("car", None)
    bpy.context.scene.collection.objects.link(root)
    for o in [shell, door, steering] + wheels + glass:
        o.parent = root
    return root


def trim():
    parts = []
    # bumpers: chrome, wrapping round the corners
    for (z, d) in ((LEN * 0.5 + 0.03, 1), (-LEN * 0.5 - 0.03, -1)):
        # straight face, ends swept back round the corner in a quarter arc that hugs the body
        pts = [(-0.8, 0.44, z)]
        for k in range(1, 6):
            a = k / 5 * 1.1
            pts.append((-(0.8 + 0.1 * math.sin(a)), 0.44, z - d * 0.17 * (1 - math.cos(a))))
        pts = pts[::-1] + [(-p[0], p[1], p[2]) for p in pts[1:]]
        parts.append(gtube(pts, 0.05, 8, "bumper", "steel"))
        for x in (-0.3, 0.3):
            parts.append(gbox((0.06, 0.1, 0.05), (x, 0.46, z + d * 0.04), "steel", "overrider", 0.015))
    # grille between the headlamps: a black mouth with chrome bars
    parts.append(gbox((1.0, 0.2, 0.04), (0, 0.66, LEN * 0.5 - 0.01), "black", "grille", 0.01))
    for y in (0.6, 0.66, 0.72):
        parts.append(gbox((1.0, 0.012, 0.02), (0, y, LEN * 0.5 + 0.012), "steel", "bar", 0.0))
    parts.append(gbox((1.04, 0.24, 0.02), (0, 0.66, LEN * 0.5 + 0.004), "steel", "surround", 0.006))
    # the chrome strip along the waist and round the windows
    for s in (-1, 1):
        parts.append(gtube([(s * 0.89, 0.86, 2.1), (s * 0.895, 0.86, 0.0), (s * 0.89, 0.86, -2.15)], 0.008, 5,
                           "strip", "steel", caps=True))
        parts.append(gtube(curve_pts([(s * 0.815, 0.985, 0.62), (s * 0.73, 1.2, 0.38), (s * 0.67, 1.36, 0.14),
                                      (s * 0.665, 1.365, -0.85), (s * 0.73, 1.2, -1.1), (s * 0.81, 0.985, -1.3)], 5),
                           0.008, 5, "window_trim", "steel"))
    # wipers, bonnet ornament, number plates, exhaust
    for x in (-0.42, 0.12):
        parts.append(gbox((0.5, 0.012, 0.02), (x, 0.99, 0.72), "black", "wiper", 0.0, (0.0, 0.0, -0.08)))
    parts.append(gbox((0.04, 0.03, 0.1), (0, 0.86, 2.15), "steel", "ornament", 0.01))
    for (z, d) in ((LEN * 0.5 + 0.1, 1), (-LEN * 0.5 - 0.1, -1)):
        parts.append(gbox((0.52, 0.11, 0.01), (0, 0.3 if d > 0 else 0.62, z - d * 0.07), "white", "plate", 0.004))
    parts.append(gtube([(-0.45, 0.22, -2.0), (-0.45, 0.22, -2.36)], 0.025, 8, "exhaust", "steel"))
    # the wing mirror on the driver's door goes with the door (door_trim)
    return parts


def lights():
    parts = []
    for x in (-0.66, 0.66):
        # headlamps: round, in chrome rims
        parts.append(disc((x, 0.67, LEN * 0.5 - 0.03), 0.085, 0.05, (0, 0, 1), "headlamp", "lens"))
        parts.append(ring((x, 0.67, LEN * 0.5 + 0.02), 0.09, 0.012, (0, 0, 1), "rim", "steel"))
        # tail lamps: tall red blocks at the back corners, a white reversing lamp
        parts.append(gbox((0.24, 0.16, 0.03), (x, 0.7, -LEN * 0.5 - 0.0), "fabric_red", "taillamp", 0.01))
        parts.append(gbox((0.06, 0.06, 0.03), (x * 0.82, 0.58, -LEN * 0.5 - 0.0), "white", "reverse", 0.008))
    return parts


def interior():
    parts = []
    # the floor and its carpet, the tunnel down the middle
    parts.append(gbox((1.66, 0.02, 2.0), (0, 0.31, -0.32), "coat2", "carpet", 0.0))
    parts.append(gbox((0.24, 0.12, 2.0), (0, 0.36, -0.32), "coat2", "tunnel", 0.03))
    # the firewall under the dash
    parts.append(gbox((1.66, 0.5, 0.03), (0, 0.55, 0.86), "black", "firewall", 0.0))
    # the dashboard: a padded roll along the top, a painted face, the
    # driver's binnacle with its dials, the radio in the middle, the glovebox
    parts.append(gbox((1.68, 0.2, 0.3), (0, 0.85, 0.74), "car", "dash", 0.02))
    parts.append(gtube([(-0.82, 0.965, 0.66), (0.82, 0.965, 0.66)], 0.04, 10, "dash_roll", "black"))
    parts.append(gbox((1.6, 0.13, 0.02), (0, 0.87, 0.6), "black", "dash_face", 0.01))
    parts.append(gbox((0.5, 0.07, 0.16), (0.38, 0.99, 0.63), "black", "binnacle", 0.025))
    for (x, r) in ((0.29, 0.068), (0.47, 0.068), (0.38, 0.032)):
        y = 0.9 if r > 0.05 else 0.82
        parts.append(disc((x, y, 0.595), r, 0.012, (0, 0, -1), "dial", "white"))
        parts.append(ring((x, y, 0.585), r, 0.007, (0, 0, -1), "dial_rim", "steel", 24, 5))
        parts.append(gbox((0.004, r * 0.85, 0.004), (x - r * 0.2, y + r * 0.35, 0.58), "fabric_red", "needle", 0.0,
                          (0.0, 0.0, 0.6)))
    parts.append(gbox((0.22, 0.07, 0.03), (0.0, 0.86, 0.595), "steel", "radio", 0.006))
    parts.append(gbox((0.12, 0.025, 0.01), (0.0, 0.875, 0.578), "lens", "radio_dial", 0.0))
    for k in range(5):
        parts.append(gbox((0.018, 0.016, 0.02), (-0.05 + k * 0.025, 0.84, 0.575), "black", "radio_button", 0.003))
    for x in (-0.1, 0.1):
        parts.append(disc((x, 0.86, 0.585), 0.016, 0.02, (0, 0, -1), "knob", "black", 10))
    parts.append(gbox((0.4, 0.12, 0.01), (-0.42, 0.85, 0.592), "car", "glovebox", 0.004))
    parts.append(gbox((0.06, 0.012, 0.01), (-0.42, 0.885, 0.585), "steel", "glovebox_catch", 0.002))
    # the steering column and its stalks, the pedals
    parts.append(gtube([(0.38, 0.82, 0.72), (0.38, 0.93, 0.5)], 0.03, 8, "column", "black"))
    parts.append(gtube([(0.36, 0.9, 0.55), (0.2, 0.9, 0.52)], 0.007, 5, "stalk", "black"))
    parts.append(gtube([(0.41, 0.91, 0.54), (0.6, 0.88, 0.5)], 0.008, 5, "shifter", "steel"))
    for (x, w) in ((0.27, 0.07), (0.45, 0.1)):
        parts.append(gbox((w, 0.11, 0.015), (x, 0.42, 0.72), "black", "pedal", 0.004, (-0.5, 0.0, 0.0)))
    # mirror and sun visors, the headliner
    parts.append(gtube([(0.0, 1.37, 0.18), (0.0, 1.32, 0.21)], 0.008, 5, "mirror_arm", "steel"))
    parts.append(gbox((0.24, 0.06, 0.015), (0.0, 1.3, 0.21), "black", "mirror", 0.01, (0.3, 0.0, 0.0)))
    for x in (-0.36, 0.36):
        parts.append(gbox((0.4, 0.015, 0.16), (x, 1.355, 0.1), "sheet", "visor", 0.008))
    parts.append(gbox((1.26, 0.01, 1.0), (0, 1.375, -0.37), "sheet", "headliner", 0.0))
    # the front bench: a cushion and a back, tuck-and-roll pleats
    parts += bench(0.0, 0.45, 1.44, -0.06)
    # the back seat, the parcel shelf behind it
    parts += bench(-1.0, 0.48, 1.5, -0.2)
    parts.append(gbox((1.4, 0.02, 0.4), (0, 0.95, -1.5), "coat2", "parcel_shelf", 0.0))
    return parts


def bench(z, y, w, tilt):
    """A bench seat: cushion with its front at z, its top at y; the back
    leaning back by `tilt` behind it."""
    parts = []
    parts.append(gbox((w, 0.14, 0.52), (0, y - 0.07, z - 0.26), "fabric_red", "cushion", 0.045))
    back_z = z - 0.52
    parts.append(gbox((w, 0.56, 0.13), (0, y + 0.27, back_z), "fabric_red", "seat_back", 0.045, (tilt - 0.12, 0.0, 0.0)))
    for k in range(7):
        x = -w * 0.5 + w * (k + 0.5) / 7
        parts.append(gtube([(x, y + 0.002, z - 0.04), (x, y + 0.002, z - 0.46)], 0.009, 5, "pleat", "fabric_red", False))
        top = (x, y + 0.5, back_z + 0.03 + math.sin(-(tilt - 0.12)) * 0.25)
        parts.append(gtube([(x, y + 0.06, back_z + 0.07), top], 0.009, 5, "pleat", "fabric_red", False))
    return parts


def door_trim():
    """What hangs on the driver's door: the door card's armrest, handle and
    window winder inside, the handle and wing mirror outside."""
    parts = []
    parts.append(gbox((0.06, 0.05, 0.36), (0.83, 0.66, -0.12), "fabric_red", "armrest", 0.015))
    parts.append(gbox((0.02, 0.025, 0.12), (0.845, 0.76, 0.3), "steel", "inner_handle", 0.006))
    parts.append(disc((0.85, 0.6, 0.18), 0.02, -0.03, (1, 0, 0), "winder_hub", "steel", 10))
    parts.append(gtube([(0.82, 0.6, 0.18), (0.82, 0.53, 0.24)], 0.006, 5, "winder", "steel"))
    parts.append(gbox((0.02, 0.025, 0.14), (0.9, 0.84, -0.3), "steel", "door_handle", 0.008))
    parts.append(gtube([(0.885, 0.98, 0.45), (0.96, 1.04, 0.44)], 0.01, 6, "mirror_stalk", "steel"))
    parts.append(disc((0.98, 1.05, 0.44), 0.06, -0.04, (0, 0, 1), "wing_mirror", "steel", 16))
    return parts


def steering_wheel():
    """The wheel in its own frame: the rim round local z (Godot), centred."""
    parts = [ring((0, 0, 0), 0.19, 0.014, (0, 0, 1), "rim", "black", 40, 8),
             ring((0, 0, -0.025), 0.11, 0.006, (0, 0, 1), "horn_ring", "steel", 28, 5),
             disc((0, 0, -0.04), 0.045, 0.045, (0, 0, 1), "hub", "black", 14)]
    for a in (math.pi * 0.0, math.pi * 1.0, math.pi * 1.5):
        d = Vector((math.cos(a), math.sin(a), 0.0))
        parts.append(gtube([d * 0.04 + Vector((0, 0, -0.03)), d * 0.18], [0.012, 0.009], 6, "spoke", "black"))
    o = join(parts, "steering")
    reorigin(o, (0, 0, 0))
    o.location = g2b((0.38, 0.96, 0.4))
    return o


def road_wheels():
    out = []
    tyre = [(0.2, -0.105), (0.3, -0.11), (0.33, -0.07), (0.335, 0.0), (0.33, 0.07), (0.3, 0.11), (0.2, 0.105)]
    for (name, x, z) in (("wheel_fl", TRACK, WB), ("wheel_fr", -TRACK, WB), ("wheel_rl", TRACK, -WB),
                         ("wheel_rr", -TRACK, -WB)):
        s = 1 if x > 0 else -1
        t = lathe(tyre, 28, None, "tyre", "black", False, False)
        cap = lathe([(0.0, 0.11), (0.08, 0.108), (0.17, 0.1), (0.2, 0.09), (0.205, 0.07), (0.0, 0.07)], 24, None,
                    "hubcap", "steel")
        inner = lathe([(0.2, -0.1), (0.2, 0.08)], 24, None, "rim", "black", False, False)
        for o in (t, cap, inner):
            o.rotation_euler = (0.0, math.radians(90 * s), 0.0)
        w = join([t, cap, inner], name)
        reorigin(w, (0, 0, 0))
        w.location = g2b((x, WR, z))
        out.append(w)
    return out


def main():
    out = next((a[6:] for a in bp.ARGS if a.startswith("--out=")), bp.OUT)
    os.makedirs(out, exist_ok=True)
    root = build()
    bpy.ops.object.select_all(action="DESELECT")
    for x in [root] + list(root.children_recursive):
        x.select_set(True)
    bpy.context.view_layer.objects.active = root
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, "car.glb"), export_format="GLB", use_selection=True,
                              export_yup=True, export_apply=True, export_animations=False)
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in root.children_recursive if o.type == "MESH")
    print("CAR: %d tris, %d nodes" % (tris, len(root.children_recursive)))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, "car.blend"))


if __name__ == "__main__":
    main()
