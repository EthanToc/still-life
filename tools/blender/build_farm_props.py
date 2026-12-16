# Hand-modelled farm props that replace box stand-ins in the yard and house:
# the tractor, left where it stopped. (More below as they are done.)
#   python3 tools/blender/build_farm_props.py -- --out=art/props [--only=tractor] [--preview=/tmp/p]
# Uses the helpers of build_props.py; materials are named after Props.MATS keys and
# the game swaps in its own shader material by name. Z up, front along +Y here,
# which glTF export turns into Godot's -Z (the tractor's nose points -Z in the yard).

import bpy, bmesh, math, os, sys
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_props as bp
from build_props import box, lathe, tube, curve_pts, join, obj_from_bm, TAU

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = next((a[6:] for a in ARGS if a.startswith("--out=")), "farm_props_out")
ONLY = next((a[7:].split(",") for a in ARGS if a.startswith("--only=")), None)
PREVIEW = next((a[10:] for a in ARGS if a.startswith("--preview=")), None)
bp.COLS.update({"fabric_red": (0.46, 0.19, 0.17), "black": (0.07, 0.07, 0.08), "white": (0.84, 0.84, 0.8),
                "glass": (0.5, 0.58, 0.58), "steel": (0.38, 0.4, 0.42), "pot": (0.36, 0.24, 0.17)})


def sloped_box(w0, w1, y0, y1, z0, z1, z1_back, material, name="hood"):
    """A hood: wider at the back (y0), narrower at the nose (y1); the top slopes from z1_back to z1."""
    bm = bmesh.new()
    v = [bm.verts.new(p) for p in [
        (-w0 / 2, y0, z0), (w0 / 2, y0, z0), (w1 / 2, y1, z0), (-w1 / 2, y1, z0),
        (-w0 / 2, y0, z1_back), (w0 / 2, y0, z1_back), (w1 / 2, y1, z1), (-w1 / 2, y1, z1)]]
    for f in [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]:
        bm.faces.new([v[i] for i in f])
    o = obj_from_bm(bm, name, material, smooth=False)
    b = o.modifiers.new("bevel", "BEVEL")
    b.width = 0.02
    b.segments = 2
    return o


def wheel(x, y, z, R, w, rim_r, side, lugs=0, name="wheel"):
    """Tyre (rubber), painted rim disc and hub. Axle along X."""
    parts = []
    prof = [(rim_r, -w / 2), (R - 0.07, -w / 2), (R - 0.015, -w * 0.36), (R, -w * 0.2), (R, w * 0.2),
            (R - 0.015, w * 0.36), (R - 0.07, w / 2), (rim_r, w / 2), (rim_r, -w / 2)]
    t = lathe(prof, 20, name=name + "_tyre", material="black", cap_top=False, cap_bottom=False)
    t.rotation_euler = (0, math.pi / 2, 0)
    t.location = (x, y, z)
    parts.append(t)
    disc = lathe([(0.0, -0.03), (rim_r, -0.03), (rim_r, 0.03), (0.0, 0.03)], 16, name=name + "_rim", material="fabric_red")
    disc.rotation_euler = (0, math.pi / 2, 0)
    disc.location = (x + side * (w / 2 - 0.05), y, z)
    parts.append(disc)
    hub = lathe([(0.0, 0.0), (0.09, 0.0), (0.09, 0.09), (0.05, 0.12), (0.0, 0.12)], 10, name=name + "_hub", material="metal")
    hub.rotation_euler = (0, side * math.pi / 2, 0)
    hub.location = (x + side * (w / 2 - 0.05), y, z)
    parts.append(hub)
    for k in range(lugs):
        a = TAU * k / lugs
        l = box((w * 0.84, 0.1, 0.075), (x, y + math.cos(a) * (R - 0.01), z + math.sin(a) * (R - 0.01)), "black",
                "lug", bevel=0.008, rot=(a - math.pi / 2, 0, 0.0))
        parts.append(l)
    return parts


def arc_strip(cx, cy, cz, r, a0, a1, width, thick, material, name="fender", steps=10):
    """A curved fender over a wheel: arc in the YZ plane, `width` along X."""
    bm = bmesh.new()
    rows = []
    for i in range(steps + 1):
        a = a0 + (a1 - a0) * i / steps
        y, z = cy + math.cos(a) * r, cz + math.sin(a) * r
        rows.append((bm.verts.new((cx - width / 2, y, z)), bm.verts.new((cx + width / 2, y, z))))
    for i in range(steps):
        bm.faces.new((rows[i][0], rows[i][1], rows[i + 1][1], rows[i + 1][0]))
    o = obj_from_bm(bm, name, material, smooth=True)
    m = o.modifiers.new("solid", "SOLIDIFY")
    m.thickness = thick
    return o


def tractor():
    P = []
    # --- wheels: big lugged rears, small fronts on an axle
    for s in (-1, 1):
        P += wheel(s * 0.84, -0.6, 0.7, 0.7, 0.36, 0.42, s, lugs=14, name="rear")
        P += wheel(s * 0.6, 0.95, 0.4, 0.4, 0.2, 0.24, s, lugs=0, name="front")
        # fenders over the rear wheels
        P.append(arc_strip(s * 0.84, -0.6, 0.7, 0.78, 0.25, math.pi - 0.45, 0.42, 0.03, "fabric_red", "fender"))
        # axle shafts
        P.append(box((0.3, 0.1, 0.1), (s * 0.62, -0.6, 0.7), "metal", "rear_axle"))
    P.append(box((1.1, 0.09, 0.09), (0, 0.95, 0.42), "steel", "front_axle"))
    P.append(box((0.12, 0.14, 0.2), (0, 0.95, 0.52), "steel", "pivot"))
    # --- chassis rails, the gearbox and the engine under the hood
    P.append(box((0.7, 0.95, 0.52), (0, -0.55, 0.85), "fabric_red", "gearbox", bevel=0.03))
    P.append(box((0.5, 1.5, 0.22), (0, 0.5, 0.52), "steel", "sump", bevel=0.03))
    # the hood, tapering to the nose, with a fuel cap on top
    P.append(sloped_box(0.62, 0.5, 0.0, 1.35, 0.6, 1.3, 1.42, "fabric_red"))
    cap = lathe([(0.0, 0.0), (0.07, 0.0), (0.07, 0.05), (0.0, 0.05)], 10, name="fuelcap", material="metal")
    cap.location = (0, 0.3, 1.40)
    P.append(cap)
    # the grille: a steel frame with vertical bars, and the two lamps
    P.append(box((0.46, 0.05, 0.58), (0, 1.37, 0.95), "steel", "grille_frame", bevel=0.012))
    for k in range(-3, 4):
        P.append(box((0.025, 0.06, 0.5), (k * 0.058, 1.4, 0.95), "black", "bar", bevel=0.004))
    for s in (-1, 1):
        l = lathe([(0.0, 0.0), (0.07, 0.0), (0.075, 0.05), (0.05, 0.09), (0.0, 0.09)], 10, name="lamp", material="white")
        l.rotation_euler = (-math.pi / 2, 0, 0)
        l.location = (s * 0.27, 1.38, 1.1)
        P.append(l)
    # --- exhaust pipe with a rain cap, and the air cleaner
    P.append(tube([(0.17, 0.85, 1.3), (0.17, 0.85, 1.95)], 0.035, 8, "exhaust", "black", caps=False))
    P.append(box((0.1, 0.1, 0.02), (0.17, 0.85, 2.0), "black", "rain_cap", bevel=0.004, rot=(0.0, 0.0, 0.0)))
    P.append(tube([(-0.17, 0.75, 1.28), (-0.17, 0.75, 1.6)], 0.05, 8, "air_cleaner", "steel"))
    # --- the driver's place: a pressed seat on a spring post, steering column and wheel, levers
    P.append(tube([(0, -0.95, 1.12), (0, -0.95, 1.36)], 0.035, 6, "seat_post", "steel"))
    seat = lathe([(0.0, 0.0), (0.22, 0.0), (0.25, 0.03), (0.22, 0.06), (0.0, 0.07)], 14, name="seat", material="steel")
    seat.scale = (1.0, 1.1, 1.0)
    seat.location = (0, -0.95, 1.38)
    P.append(seat)
    back = box((0.42, 0.04, 0.3), (0, -1.14, 1.58), "steel", "seat_back", bevel=0.015, rot=(-0.25, 0, 0))
    P.append(back)
    P.append(tube([(0, -0.22, 1.05), (0, -0.12, 1.52)], 0.025, 6, "column", "black"))
    ring = [Vector((math.cos(TAU * i / 20) * 0.22, -0.12 + math.sin(TAU * i / 20) * 0.04, 1.55 + math.sin(TAU * i / 20) * 0.04))
            for i in range(21)]
    P.append(tube(ring, 0.017, 6, "steering_wheel", "black", caps=False))
    for a in (0.0, 2.1, 4.2):
        P.append(tube([(0, -0.12, 1.53), (math.cos(a) * 0.22, -0.12 + math.sin(a) * 0.04, 1.55 + math.sin(a) * 0.04)],
                      0.012, 5, "spoke", "black"))
    for s, h in ((-1, 1.35), (1, 1.2)):
        P.append(tube([(s * 0.26, -0.5, 1.1), (s * 0.28, -0.62, h)], 0.015, 5, "lever", "steel"))
        k = lathe([(0, 0), (0.025, 0), (0.025, 0.05), (0, 0.05)], 6, name="knob", material="black")
        k.location = (s * 0.28, -0.62, h)
        P.append(k)
    # --- the drawbar and the hitch at the back, a step either side
    P.append(box((0.34, 0.6, 0.06), (0, -1.35, 0.42), "steel", "drawbar", bevel=0.01))
    P.append(box((0.1, 0.1, 0.18), (0, -1.62, 0.5), "steel", "hitch", bevel=0.01))
    for s in (-1, 1):
        P.append(box((0.22, 0.4, 0.04), (s * 0.5, -0.55, 0.62), "steel", "step", bevel=0.008))
    o = join(P, "tractor")
    return o


def mower():
    """A push mower, handle at +Y (Godot -Z), deck nose at -Y."""
    P = []
    deck = sloped_box(0.5, 0.5, -0.4, 0.3, 0.14, 0.3, 0.3, "fabric_red", "deck")
    P.append(deck)
    P.append(box((0.54, 0.08, 0.05), (0, -0.4, 0.2), "steel", "front_lip", bevel=0.01))
    # engine: a squat cover with a pull-start housing and a fuel cap
    eng = lathe([(0.0, 0.0), (0.15, 0.0), (0.16, 0.05), (0.13, 0.13), (0.0, 0.15)], 12, name="engine", material="metal")
    eng.location = (0, 0.0, 0.3)
    P.append(eng)
    P.append(box((0.12, 0.1, 0.1), (0, 0.13, 0.4), "black", "recoil", bevel=0.015))
    cap = lathe([(0, 0), (0.035, 0), (0.035, 0.03), (0, 0.03)], 8, name="cap", material="black")
    cap.location = (0.07, -0.06, 0.45)
    P.append(cap)
    # four wheels
    for sx in (-1, 1):
        for y, r in ((-0.27, 0.085), (0.25, 0.11)):
            P += wheel(sx * 0.27, y, r, r, 0.05, r * 0.55, sx, name="mw")
    # grass bag at the back and the handle up to the grip
    bag = box((0.36, 0.28, 0.24), (0, 0.45, 0.32), "burlap", "bag", bevel=0.04)
    P.append(bag)
    for sx in (-1, 1):
        P.append(tube([(sx * 0.21, 0.28, 0.28), (sx * 0.21, 0.55, 0.62), (sx * 0.2, 0.78, 0.98)], 0.014, 6, "handle", "steel"))
    P.append(tube([(-0.21, 0.78, 0.98), (0.21, 0.78, 0.98)], 0.018, 6, "grip", "black"))
    P.append(tube([(0.1, 0.78, 0.97), (0.04, 0.62, 0.7)], 0.008, 4, "cable", "black", caps=False))
    return join(P, "mower")


def tub():
    """A clawfoot bath; long axis X, back (against the wall) at +Y."""
    P = []
    prof = [(0.27, 0.2), (0.33, 0.26), (0.375, 0.42), (0.39, 0.62), (0.405, 0.65), (0.37, 0.66), (0.34, 0.63),
            (0.325, 0.55), (0.29, 0.34), (0.2, 0.27), (0.0, 0.265)]
    bowl = lathe(prof, 28, name="bowl", material="white", cap_top=False, cap_bottom=False)
    bowl.scale = (2.1, 1.0, 1.0)
    P.append(bowl)
    water = lathe([(0.001, 0.0), (0.3, 0.0), (0.3, 0.006)], 28, name="water", material="black")
    water.scale = (2.0, 1.0, 1.0)
    water.location = (0, 0, 0.5)
    P.append(water)
    # claw feet: a ball held in a bent leg, at the four corners
    for sx in (-1, 1):
        for sy in (-1, 1):
            leg = tube([(sx * 0.62, sy * 0.18, 0.26), (sx * 0.64, sy * 0.21, 0.13), (sx * 0.62, sy * 0.19, 0.06)],
                       [0.04, 0.035, 0.03], 8, "leg", "brass")
            P.append(leg)
            ball = lathe([(0.0, 0.0), (0.04, 0.01), (0.045, 0.04), (0.03, 0.07), (0.0, 0.075)], 8, name="ball", material="brass")
            ball.location = (sx * 0.62, sy * 0.19, 0.0)
            P.append(ball)
    # a tap and spout on the end wall, and a rim lip is already in the profile
    P.append(tube([(-0.78, 0.0, 0.62), (-0.78, 0.0, 0.88), (-0.66, 0.0, 0.92)], 0.016, 6, "pipe", "brass"))
    for sy in (-1, 1):
        k = lathe([(0, 0), (0.03, 0), (0.03, 0.05), (0, 0.06)], 6, name="knob", material="brass")
        k.rotation_euler = (0, -math.pi / 2, 0)
        k.location = (-0.8, sy * 0.1, 0.66)
        P.append(k)
    return join(P, "tub")



def piano():
    """An upright piano under a dust sheet, lofted as one draped surface: lid, keyboard shelf bump, then a skirt
    that flares into soft folds toward a ragged hem; black legs and brass pedals show below. Front at -Y."""
    n = 10.0
    N = 112
    # rows top to bottom: (z, half width, half depth back, half depth front)
    rows = [(1.20, 0.62, 0.22, 0.22), (1.17, 0.70, 0.29, 0.29), (1.11, 0.71, 0.30, 0.30), (0.90, 0.71, 0.30, 0.30),
            (0.83, 0.71, 0.30, 0.38), (0.74, 0.71, 0.30, 0.41), (0.68, 0.71, 0.30, 0.34), (0.52, 0.72, 0.32, 0.35),
            (0.36, 0.74, 0.34, 0.37), (0.20, 0.76, 0.36, 0.39)]
    bm = bmesh.new()
    grid = []
    for ri, (z, hx, hyb, hyf) in enumerate(rows):
        depth = max(0.0, (0.90 - z) / 0.70)  # 0 at the top, 1 at the hem
        ring = []
        for i in range(N):
            th = TAU * i / N
            c, sn = math.cos(th), math.sin(th)
            x = hx * math.copysign(abs(c) ** (2 / n), c)
            y = (hyb if sn > 0 else hyf) * math.copysign(abs(sn) ** (2 / n), sn)
            wave = math.sin(th * 13 + 1.3 * math.sin(th * 3)) * 0.6 + math.sin(th * 29 + 2.0) * 0.4
            k = 1.0 + 0.085 * depth ** 1.2 * wave
            zz = z - (0.07 * (wave * 0.5 + 0.5) if ri == len(rows) - 1 else 0.0)
            ring.append(bm.verts.new((x * k, y * k, zz)))
        grid.append(ring)
    for ri in range(len(grid) - 1):
        for i in range(N):
            j = (i + 1) % N
            bm.faces.new([grid[ri][i], grid[ri + 1][i], grid[ri + 1][j], grid[ri][j]])
    top = bm.verts.new((0, 0, 1.205))
    for i in range(N):
        bm.faces.new([grid[0][i], grid[0][(i + 1) % N], top])
    sheet = obj_from_bm(bm, "sheet", "dust_sheet", smooth=True)
    P = [sheet]
    for sx in (-1, 1):
        P.append(box((0.08, 0.08, 0.16), (sx * 0.66, -0.27, 0.08), "black", "leg", bevel=0.01))
        P.append(box((0.08, 0.08, 0.16), (sx * 0.66, 0.27, 0.08), "black", "leg", bevel=0.01))
    P.append(box((0.3, 0.03, 0.06), (0, -0.4, 0.09), "brass", "pedals", bevel=0.005))
    return join(P, "piano")


def prism_xz(poly, y0, y1, material, name="prism"):
    """A polygon given in (x, z), extruded along y from y0 to y1."""
    bm = bmesh.new()
    a = [bm.verts.new((x, y0, z)) for x, z in poly]
    b = [bm.verts.new((x, y1, z)) for x, z in poly]
    n = len(poly)
    bm.faces.new(a[::-1])
    bm.faces.new(b)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([a[i], a[j], b[j], b[i]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return obj_from_bm(bm, name, material, smooth=False)


def barn_roof():
    """The barn's gambrel roof and gable ends, to sit on 12 x 10 m walls 5.2 m up (origin at the wall top,
    centre of the floor plan). Ridge runs front to back; the door gable faces -Y here (+Z in the game)."""
    P = []
    prof = [(-6.4, -0.2), (-4.5, 1.55), (0.0, 2.75), (4.5, 1.55), (6.4, -0.2)]
    th = 0.14
    for i in range(4):
        (xa, za), (xb, zb) = prof[i], prof[i + 1]
        d = Vector((xb - xa, zb - za)); d.normalize()
        nx, nz = -d.y, d.x  # up-ish normal
        if nz < 0:
            nx, nz = -nx, -nz
        poly = [(xa, za), (xb, zb), (xb - nx * th, zb - nz * th), (xa - nx * th, za - nz * th)]
        P.append(prism_xz(poly, -5.5, 5.5, "roof", "sheet"))
    P.append(prism_xz([(-0.35, 2.7), (0.35, 2.7), (0.3, 2.95), (-0.3, 2.95)], -5.55, 5.55, "wood_dark", "ridge"))
    gable = [(-6.0, 0.0), (6.0, 0.0), (4.4, 1.5), (0.0, 2.62), (-4.4, 1.5)]
    for sy in (-1, 1):
        P.append(prism_xz(gable, sy * 4.9, sy * 5.1, "barn", "gable"))
        # barge boards along the roof edge
        for i in range(4):
            (xa, za), (xb, zb) = prof[i], prof[i + 1]
            poly = [(xa, za - 0.02), (xb, zb - 0.02), (xb, zb - 0.22), (xa, za - 0.22)]
            P.append(prism_xz(poly, sy * 5.5 - 0.04, sy * 5.5 + 0.04, "white", "fascia"))
    # the hayloft door and its hoist beam on the front gable, trimmed in white
    P.append(box((1.5, 0.08, 1.35), (0, -5.13, 1.15), "white", "loft_trim", bevel=0.01))
    P.append(box((1.26, 0.1, 1.1), (0, -5.16, 1.15), "wood_dark", "loft_door", bevel=0.01))
    P.append(box((0.06, 0.12, 1.1), (0, -5.18, 1.15), "white", "loft_split", bevel=0.005))
    P.append(box((0.1, 0.9, 0.1), (0, -5.5, 2.1), "wood_dark", "hoist", bevel=0.01))
    # white corner boards down each end of the gable
    for sx in (-1, 1):
        P.append(box((0.22, 0.1, 1.5), (sx * 5.9, -5.13, 0.7), "white", "corner", bevel=0.008, rot=(0, -sx * 0.0, 0)))
    return join(P, "barn_roof")


def prism_yz(poly, x0, x1, material, name="prism", bevel=0.0):
    """A polygon given in (y, z), extruded along x from x0 to x1."""
    bm = bmesh.new()
    a = [bm.verts.new((x0, y, z)) for y, z in poly]
    b = [bm.verts.new((x1, y, z)) for y, z in poly]
    n = len(poly)
    bm.faces.new(a)
    bm.faces.new(b[::-1])
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([a[j], a[i], b[i], b[j]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    o = obj_from_bm(bm, name, material, smooth=False)
    if bevel:
        m = o.modifiers.new("bevel", "BEVEL")
        m.width = bevel
        m.segments = 2
    return o


def truck():
    """Walt's old pickup, up on blocks with the wheels off (origin at the top of the blocks, front +Y, 2.0 wide,
    5.0 long, 2.0 high): rounded cab with a window all round, sloping hood, open bed with wheel wells,
    chrome bumpers, a toothy grille, drum brakes bare where the wheels were."""
    P = []
    B = "paint_green"
    # lower body and the fenders' swell either side of the hood
    P.append(prism_yz([(-2.5, 0.42), (2.45, 0.42), (2.5, 0.55), (2.5, 1.0), (-2.5, 1.0)], -0.93, 0.93, B, "lower", 0.025))
    # hood and cowl, sloping to the nose
    P.append(prism_yz([(1.65, 1.0), (2.48, 1.0), (2.5, 1.22), (2.42, 1.36), (1.65, 1.5)], -0.9, 0.9, B, "hood", 0.03))
    for sx in (-1, 1):  # front fenders bulging over the wheel openings
        P.append(prism_yz([(1.1, 0.95), (1.2, 1.38), (1.7, 1.46), (2.35, 1.42), (2.5, 1.12), (2.5, 0.95)],
                          sx * 0.95 - 0.07, sx * 0.95 + 0.07, B, "fender", 0.03))
    # cab: belt up to the windows, then a greenhouse of pillars and glass
    P.append(prism_yz([(-0.12, 1.0), (1.68, 1.0), (1.68, 1.5), (-0.12, 1.5)], -0.9, 0.9, B, "cab_lower", 0.03))
    cab = [(-0.1, 1.5), (1.62, 1.5), (1.05, 2.0), (0.0, 2.0)]
    P.append(prism_yz(cab, -0.84, 0.84, B, "cab_upper", 0.04))
    for sx in (-1, 1):
        # side glass, framed by the pillars left standing
        P.append(prism_yz([(0.12, 1.56), (1.3, 1.56), (0.9, 1.94), (0.18, 1.94)], sx * 0.84 - 0.02 + (0.03 if sx > 0 else 0),
                          sx * 0.84 + 0.02 + (0.03 if sx > 0 else 0), "glass", "window"))
    # windscreen and back window
    P.append(prism_yz([(1.56, 1.58), (1.17, 1.94), (1.1, 1.94), (1.49, 1.58)], -0.7, 0.7, "glass", "windscreen"))
    P.append(box((1.3, 0.03, 0.34), (0, -0.1, 1.72), "glass", "rear_glass", bevel=0.005))
    # the bed: floor, sides rolled at the top, front and tailgate, wheel wells
    P.append(box((1.7, 2.35, 0.06), (0, -1.33, 0.86), "wood_dark", "bed_floor", bevel=0.01))
    for sx in (-1, 1):
        P.append(prism_yz([(-2.5, 0.42), (-0.18, 0.42), (-0.18, 1.52), (-2.5, 1.52)], sx * 0.9 - 0.06 * sx + 0.0 - 0.02,
                          sx * 0.9 + 0.06 * sx + 0.0 + 0.02, B, "bedside", 0.02))
        P.append(box((0.22, 0.52, 0.3), (sx * 0.74, -1.5, 1.02), B, "well", bevel=0.03))
    P.append(box((1.8, 0.07, 0.52), (0, -2.47, 1.26), B, "tailgate", bevel=0.015))
    P.append(box((1.7, 0.07, 0.4), (0, -0.2, 1.1), B, "bed_front", bevel=0.01))
    # bumpers, grille, lamps
    P.append(box((2.0, 0.16, 0.2), (0, 2.6, 0.62), "steel", "bumper_f", bevel=0.05))
    P.append(box((2.0, 0.14, 0.17), (0, -2.58, 0.62), "steel", "bumper_r", bevel=0.05))
    P.append(box((1.1, 0.06, 0.34), (0, 2.5, 1.14), "black", "grille", bevel=0.01))
    for k in range(5):
        P.append(box((1.08, 0.04, 0.025), (0, 2.53, 1.02 + k * 0.07), "steel", "bar", bevel=0.004))
    for sx in (-1, 1):
        lamp = lathe([(0.0, 0.0), (0.12, 0.0), (0.12, 0.06), (0.0, 0.08)], 14, name="lamp", material="white")
        lamp.rotation_euler = (-math.pi / 2, 0, 0)
        lamp.location = (sx * 0.74, 2.46, 1.26)
        P.append(lamp)
        # drum brakes and hubs bare where the wheels were
        for wy in (1.75, -1.45):
            drum = lathe([(0.0, 0.0), (0.3, 0.0), (0.3, 0.16), (0.0, 0.16)], 18, name="drum", material="steel")
            drum.rotation_euler = (0, math.pi / 2 * sx, 0)
            drum.location = (sx * 0.78, wy, 0.55)
            P.append(drum)
            hub = lathe([(0.0, 0.0), (0.11, 0.0), (0.11, 0.1), (0.0, 0.1)], 10, name="hubcap", material="black")
            hub.rotation_euler = (0, math.pi / 2 * sx, 0)
            hub.location = (sx * 0.92, wy, 0.55)
            P.append(hub)
        P.append(box((0.07, 0.14, 0.2), (sx * 0.9, -2.5, 0.95), "red_paint", "taillamp", bevel=0.01))
        P.append(box((0.1, 0.1, 0.22), (sx * 1.0, 0.95, 1.72), "black", "mirror", bevel=0.02))
    return join(P, "truck")


def generator():
    """A petrol generator in the cellar: tubular frame, engine and alternator on a base, fuel tank on top,
    recoil starter housing and a control panel on the front (-Y), exhaust, two small rubber wheels. 1.3 x 0.8 x 0.95."""
    P = []
    R = "red_paint"
    # frame: two loops of tube at either end, rails between
    for sx in (-1, 1):
        x = sx * 0.6
        P.append(tube([(x, -0.36, 0.12), (x, -0.36, 0.86), (x, 0.36, 0.86), (x, 0.36, 0.12)], 0.022, 8, name="loop", material="steel"))
    for y in (-0.36, 0.36):
        P.append(tube([(-0.6, y, 0.86), (0.6, y, 0.86)], 0.02, 8, name="rail", material="steel"))
        P.append(tube([(-0.6, y, 0.12), (0.6, y, 0.12)], 0.02, 8, name="rail", material="steel"))
    P.append(box((1.1, 0.6, 0.05), (0, 0, 0.14), "steel", "base", bevel=0.01))
    # alternator (round, left) and engine block (right)
    alt = lathe([(0.0, -0.3), (0.27, -0.3), (0.3, -0.25), (0.3, 0.25), (0.27, 0.3), (0.0, 0.3)], 20, name="alternator", material=R)
    alt.rotation_euler = (0, math.pi / 2, 0)
    alt.location = (-0.3, 0.0, 0.5)
    P.append(alt)
    P.append(box((0.5, 0.52, 0.5), (0.3, 0.0, 0.4), "black", "engine", bevel=0.03))
    P.append(box((0.5, 0.2, 0.14), (0.3, 0.0, 0.7), R, "valve_cover", bevel=0.02))
    for k in range(5):
        P.append(box((0.5, 0.54, 0.014), (0.3, 0.0, 0.2 + k * 0.07), "steel", "fin", bevel=0.003))
    # fuel tank across the top with a cap
    tank = box((0.9, 0.42, 0.2), (0.0, 0.0, 0.93), R, "tank", bevel=0.07)
    P.append(tank)
    cap = lathe([(0.0, 0.0), (0.06, 0.0), (0.06, 0.04), (0.0, 0.05)], 12, name="cap", material="black")
    cap.location = (0.25, 0.0, 1.03)
    P.append(cap)
    # recoil starter on the front, with its handle
    st = lathe([(0.0, 0.0), (0.16, 0.0), (0.16, 0.1), (0.0, 0.1)], 18, name="starter", material=R)
    st.rotation_euler = (math.pi / 2, 0, 0)
    st.location = (0.38, -0.3, 0.45)
    P.append(st)
    P.append(tube([(0.38, -0.42, 0.45), (0.38, -0.5, 0.4), (0.3, -0.52, 0.33)], 0.008, 6, name="rope", material="black"))
    P.append(box((0.1, 0.04, 0.04), (0.3, -0.52, 0.33), "black", "handle", bevel=0.01))
    # control panel on the alternator side: sockets, a switch, a dial
    P.append(box((0.34, 0.04, 0.26), (-0.3, -0.34, 0.5), "black", "panel", bevel=0.01))
    for k in range(2):
        P.append(box((0.06, 0.03, 0.06), (-0.4 + k * 0.1, -0.375, 0.56), "white", "socket", bevel=0.005))
    P.append(box((0.04, 0.04, 0.07), (-0.38, -0.375, 0.43), "red_paint", "switch", bevel=0.005))
    # exhaust pipe and muffler out of the back, two little wheels
    P.append(tube([(0.5, 0.2, 0.3), (0.62, 0.4, 0.3), (0.62, 0.5, 0.3)], 0.025, 8, name="exhaust", material="steel"))
    muff = lathe([(0.0, -0.18), (0.08, -0.18), (0.08, 0.18), (0.0, 0.18)], 12, name="muffler", material="steel")
    muff.rotation_euler = (math.pi / 2, 0, 0)
    muff.location = (0.64, 0.25, 0.3)
    P.append(muff)
    for sx in (-1, 1):
        wh = lathe([(0.0, -0.03), (0.1, -0.03), (0.1, 0.03), (0.0, 0.03)], 14, name="wheel", material="black")
        wh.rotation_euler = (0, math.pi / 2, 0)
        wh.location = (sx * 0.66, 0.36, 0.1)
        P.append(wh)
    return join(P, "generator")


def keypad():
    """The gate keypad on its post: a steel post, a weather hood over a black housing, a 3x4 grid of keys and a
    small lamp recess. Front faces -Y here (+Z in the game). Post 1.3 m."""
    P = []
    P.append(box((0.15, 0.15, 1.3), (0, 0, 0.65), "steel", "post", bevel=0.01))
    P.append(box((0.24, 0.1, 0.34), (0, -0.1, 1.38), "black", "housing", bevel=0.015))
    P.append(box((0.28, 0.16, 0.03), (0, -0.12, 1.57), "steel", "hood", bevel=0.01, rot=(-0.2, 0, 0)))
    for r in range(4):
        for c in range(3):
            P.append(box((0.045, 0.02, 0.035), (-0.06 + c * 0.06, -0.16, 1.45 - r * 0.045), "white", "key", bevel=0.004))
    P.append(box((0.07, 0.02, 0.025), (0, -0.16, 1.5), "steel", "lamp_rim", bevel=0.004))
    return join(P, "keypad")


def greenhouse_frame():
    """The greenhouse's glazing frame (11 x 8 m, centre at the origin, floor at 0): white-painted mullions and
    rails round the walls above the low brick course, rafters under the roof panes (eaves 2.5 m, ridge 4.7 m,
    ridge along Y), a ridge cap and gutters, trussed gable ends."""
    P = []
    W, D = 11.0, 8.0
    hx, hy = W / 2, D / 2
    eave, ridge, base = 2.5, 4.7, 0.8
    t = 0.07
    # rails round the walls at the sill, mid height and eaves
    for z in (base, 1.65, eave):
        P.append(box((W, t, 0.06), (0, -hy, z), "white", "rail", bevel=0))
        P.append(box((W, t, 0.06), (0, hy, z), "white", "rail", bevel=0))
        P.append(box((t, D, 0.06), (-hx, 0, z), "white", "rail", bevel=0))
        P.append(box((t, D, 0.06), (hx, 0, z), "white", "rail", bevel=0))
    # mullions
    n = 10
    for k in range(n + 1):
        x = -hx + W * k / n
        for y in (-hy, hy):
            P.append(box((t, t, eave - base), (x, y, (eave + base) / 2), "white", "mullion", bevel=0))
    m = 8
    for k in range(m + 1):
        y = -hy + D * k / m
        for x in (-hx, hx):
            P.append(box((t, t, eave - base), (x, y, (eave + base) / 2), "white", "mullion", bevel=0))
    # rafters every metre, each side, a little under the panes; purlin along the middle of each slope
    import math as _m
    slope = _m.atan2(ridge - eave, hx)
    L = hx / _m.cos(slope)
    for k in range(m + 1):
        y = -hy + D * k / m
        for sx in (-1, 1):
            P.append(box((L, 0.06, 0.07), (sx * hx / 2, y, (eave + ridge) / 2 - 0.05), "white", "rafter", bevel=0.008,
                         rot=(0, sx * slope, 0)))
    for sx in (-1, 1):
        P.append(box((0.05, D, 0.05), (sx * hx / 2, 0, (eave + ridge) / 2 + 0.01), "white", "purlin", bevel=0.008, rot=(0, sx * slope, 0)))
        # gutter along the eave
        P.append(box((0.14, D, 0.09), (sx * (hx + 0.05), 0, eave - 0.05), "steel", "gutter", bevel=0.02))
    P.append(box((0.16, D + 0.1, 0.1), (0, 0, ridge + 0.02), "white", "ridge", bevel=0.02))
    # gable ends: king post and two braces
    for y in (-hy, hy):
        P.append(box((0.07, 0.07, ridge - eave), (0, y, (ridge + eave) / 2), "white", "king", bevel=0.01))
        for sx in (-1, 1):
            P.append(box((hx * 0.55, 0.06, 0.05), (sx * hx * 0.28, y, eave + 0.55), "white", "brace", bevel=0.008,
                         rot=(0, sx * slope, 0)))
    return join(P, "greenhouse_frame")


def _post(P):
    # a weathered post: slightly tapered, chamfered cap, a split down one face, a nail or two
    P.append(box((0.13, 0.13, 1.0), (0, 0, 0.5), "wood_dark", "post", bevel=0.012))
    P.append(box((0.16, 0.16, 0.05), (0, 0, 1.02), "wood_dark", "cap", bevel=0.018, rot=(0.0, 0.0, 0.0)))
    P.append(box((0.018, 0.02, 0.5), (0.0, -0.07, 0.45), "black", "split", bevel=0))
    for z in (0.55, 0.85):
        P.append(box((0.025, 0.02, 0.025), (0.03, -0.07, z), "steel", "nail", bevel=0))


def fence_post():
    P = []
    _post(P)
    return join(P, "fence_post")


def fence_bay():
    """A post with two split rails running 4 m toward -Y (+Z in the game), sagging a little in the middle."""
    P = []
    _post(P)
    for z in (0.85, 0.5):
        pts = [(0.0, -0.06, z)]
        for k in range(1, 9):
            u = k / 8
            pts.append((0.0, -0.06 - 3.9 * u, z - 0.04 * math.sin(math.pi * u)))
        P.append(tube(pts, 0.035, 6, name="rail", material="wood_dark"))
    return join(P, "fence_bay")


def gate_leaf():
    """One leaf of the drive gate, hinged at the origin and reaching along -X: 3.0 m wide, steel frame from
    0.2 to 3.8 m, spear-topped pickets, a diagonal brace, a latch stile with a bolt. Mirror it with scale.x = -1."""
    P = []
    w, y0, y1 = 3.0, 0.2, 3.8
    h = y1 - y0
    S = "steel"
    for z in (y0, 1.9, y1 - 0.04):
        P.append(box((w, 0.06, 0.08), (-w / 2, 0, z), S, "rail", bevel=0.008))
    for x in (-0.04, -w + 0.04):
        P.append(box((0.08, 0.08, h), (x, 0, (y0 + y1) / 2), S, "stile", bevel=0.008))
    n = 13
    for k in range(1, n):
        x = -w * k / n
        top = y1 + 0.18 if k % 2 == 0 else y1 + 0.02
        P.append(box((0.03, 0.03, top - y0), (x, 0, (top + y0) / 2), S, "picket", bevel=0))
        sp = lathe([(0.0, 0.0), (0.03, 0.0), (0.0, 0.1)], 4, name="spear", material=S)
        sp.location = (x, 0, top)
        P.append(sp)
    # diagonal brace corner to corner of the lower panel, scroll ring where it crosses the mid rail
    import math as _m
    dx, dz = w - 0.1, 1.9 - y0
    P.append(box((_m.hypot(dx, dz), 0.04, 0.045), (-w / 2, 0.04, (y0 + 1.9) / 2), S, "brace", bevel=0,
                 rot=(0, _m.atan2(dz, dx), 0)))
    ring = lathe([(0.2, -0.015), (0.23, -0.015), (0.23, 0.015), (0.2, 0.015)], 18, name="ring", material=S, cap_top=False, cap_bottom=False)
    ring.rotation_euler = (math.pi / 2, 0, 0)
    ring.location = (-w / 2, 0.0, 2.9)
    P.append(ring)
    P.append(box((0.12, 0.05, 0.05), (-w + 0.1, 0.06, 1.2), "black", "bolt", bevel=0.01))
    return join(P, "gate_leaf")


BUILDERS = {"fence_post": fence_post, "fence_bay": fence_bay, "gate_leaf": gate_leaf, "greenhouse_frame": greenhouse_frame, "generator": generator, "keypad": keypad, "truck": truck, "barn_roof": barn_roof, "tractor": tractor, "mower": mower, "tub": tub, "piano": piano}


def preview(o, path):
    bpy.context.scene.render.engine = "BLENDER_WORKBENCH"
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = 640, 480
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "MATERIAL"
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    for name, loc in (("front34", (3.4, 4.2, 2.6)), ("side", (6.0, -0.2, 1.3)), ("back34", (-3.2, -4.4, 2.4))):
        cam.location = loc
        d = Vector((0, 0.1, 0.95)) - Vector(loc)
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(path, name + ".png")
        bpy.ops.render.render(write_still=True)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT, exist_ok=True)
    for name, fn in BUILDERS.items():
        if ONLY and name not in ONLY:
            continue
        o = fn()
        bp.export(o, os.path.join(OUT, name + ".glb"))
        tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
        d = o.dimensions
        print("PROP %s: %d tris, size %.2f x %.2f x %.2f" % (name, tris, d.x, d.y, d.z))
        if PREVIEW:
            os.makedirs(PREVIEW, exist_ok=True)
            preview(o, PREVIEW)


if __name__ == "__main__":
    main()
