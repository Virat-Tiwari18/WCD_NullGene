"""Island props: rocks, plants, berry, nest bowl, missing piece and the stalker, modelled as soft clay.

Written in GODOT axes (x right, y up, z towards the viewer) and turned into Blender's z-up by g().
Every part: origin at its foot (or joint), +Y up after export, real size in metres, one material slot,
vertex colour red = second colour (tips, shading), low triangle counts.

usage: blender --background --factory-startup --python tools/blender/island_props.py -- OUT_DIR [name ...]
"""
import bpy, bmesh, sys, os, math, time, random
from mathutils import Vector, Matrix, noise

OUT = "."


def g(p):
    return Vector((p[0], -p[2], p[1]))


class Clay:
    def __init__(s, voxel=0.03):
        s.objs = []
        s.voxel = voxel

    def _add(s, me):
        ob = bpy.data.objects.new("lump", me)
        bpy.context.collection.objects.link(ob)
        s.objs.append(ob)
        return ob

    def egg(s, c, r, turn=(0, 0, 0), sub=3):
        if not hasattr(r, "__len__"):
            r = (r, r, r)
        me = bpy.data.meshes.new("egg")
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
        rot = Matrix.Rotation(math.radians(turn[2]), 3, 'Z') @ Matrix.Rotation(math.radians(turn[1]), 3, 'Y') @ Matrix.Rotation(math.radians(turn[0]), 3, 'X')
        for v in bm.verts:
            q = rot @ Vector((v.co.x * r[0], v.co.y * r[1], v.co.z * r[2]))
            v.co = g(q + Vector(c))
        bm.to_mesh(me)
        bm.free()
        return s._add(me)

    def rope(s, pts, radii, sub=2):
        """smooth tube through points with one radius per point."""
        P = [Vector(p) for p in pts]
        length = sum((P[i + 1] - P[i]).length for i in range(len(P) - 1))
        n = max(8, int(length / (min(radii) * 0.55 + 0.01)))
        n = min(n, 160)
        for i in range(n + 1):
            t = i / n * (len(P) - 1)
            k = min(int(t), len(P) - 2)
            f = t - k
            a = P[max(k - 1, 0)]
            b = P[k]
            c = P[k + 1]
            d = P[min(k + 2, len(P) - 1)]
            q = 0.5 * ((2 * b) + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f ** 3)
            s.egg(q, radii[k] * (1 - f) + radii[k + 1] * f, sub=sub)
        return s

    def join(s, name):
        for o in bpy.context.selected_objects:
            o.select_set(False)
        for o in s.objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = s.objs[0]
        bpy.ops.object.join()
        ob = bpy.context.view_layer.objects.active
        ob.name = name
        ob.data.name = name
        return ob

    def done(s, name, tris, melt=5, dent=0.012, dent_size=0.25, sink=None, paint=None, scale_y=1.0, pre=None, after_remesh=None):
        ob = s.join(name)
        if pre:
            ob = pre(ob)

        def mod(kind, **kw):
            m = ob.modifiers.new(kind, kind)
            for k, v in kw.items():
                setattr(m, k, v)
            bpy.ops.object.modifier_apply(modifier=m.name)
        mod('REMESH', mode='VOXEL', voxel_size=s.voxel, use_smooth_shade=True)
        if after_remesh:
            after_remesh(ob, mod)
        mod('SMOOTH', factor=0.5, iterations=melt)
        for v in ob.data.vertices:
            p = v.co / dent_size
            v.co += v.normal * dent * noise.noise(p) * 1.6
        if sink is not None:   # flat underside pressed to the ground, nothing below `sink`
            for v in ob.data.vertices:
                if v.co.z < sink:
                    v.co.z = sink + (v.co.z - sink) * 0.0
        now = sum(len(p.vertices) - 2 for p in ob.data.polygons)
        if now > tris:
            mod('DECIMATE', ratio=tris / now, use_collapse_triangulate=True)
        for p in ob.data.polygons:
            p.use_smooth = True
        col = ob.data.color_attributes.new("mask", 'BYTE_COLOR', 'POINT')
        for i, v in enumerate(ob.data.vertices):
            q = Vector((v.co.x, v.co.z, -v.co.y))   # back to Godot axes
            col.data[i].color = (paint(q) if paint else 0.0, 0.0, 0.0, 1.0)
        ob.data.materials.clear()
        ob.data.materials.append(bpy.data.materials.new("clay"))
        for o in bpy.context.selected_objects:
            o.select_set(False)
        ob.select_set(True)
        path = os.path.join(OUT, name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=True, export_yup=True,
                                  export_vertex_color='ACTIVE', export_all_vertex_colors=False)
        print("MADE %-18s %5d tris  %6d bytes" % (name, sum(len(p.vertices) - 2 for p in ob.data.polygons), os.path.getsize(path)))
        bpy.data.objects.remove(ob)


PARTS = {}


def part(f):
    PARTS[f.__name__] = f
    return f


def clamp01(x):
    return max(0.0, min(1.0, x))


# ---------------------------------------------------------------- boulders: radius 1, base on y = 0 (buried a little)
def _rock(name, seed, lumps, flat=0.82):
    r = random.Random(seed)
    c = Clay(0.055)
    c.egg((0, 0.50 * flat, 0), (1.0, 0.82 * flat, 0.94), turn=(0, r.uniform(0, 90), 0), sub=4)
    for _ in range(lumps):
        a = r.uniform(0, math.tau)
        d = r.uniform(0.35, 0.70)
        rr = r.uniform(0.28, 0.5)
        c.egg((math.cos(a) * d, r.uniform(0.25, 0.85) * flat, math.sin(a) * d), (rr, rr * r.uniform(0.7, 1.0), rr))
    c.done(name, 700, melt=7, dent=0.05, dent_size=0.55, sink=-0.12, paint=lambda p: clamp01(p.y * 0.9 + 0.1 * math.sin(p.x * 3)))


@part
def rock_a():
    _rock("rock_a", 3, 5)


@part
def rock_b():
    _rock("rock_b", 11, 6, 0.95)


@part
def rock_c():
    _rock("rock_c", 29, 4, 0.7)


# ---------------------------------------------------------------- plants
@part
def tuft():
    """wind plant: a fan of curved blades, about 0.7 m tall"""
    r = random.Random(5)
    c = Clay(0.017)
    c.egg((0, 0.02, 0), (0.12, 0.06, 0.12))
    for k in range(6):
        a = k / 6 * math.tau + r.uniform(-0.25, 0.25)
        lean = r.uniform(0.15, 0.42)
        h = r.uniform(0.45, 0.72)
        dx, dz = math.cos(a), math.sin(a)
        pts = [(dx * 0.03, 0.0, dz * 0.03), (dx * lean * 0.35, h * 0.5, dz * lean * 0.35), (dx * lean, h, dz * lean)]
        c.rope(pts, [0.075, 0.058, 0.020], sub=1)
    c.done("tuft", 420, melt=4, dent=0.004, dent_size=0.12, paint=lambda p: clamp01(p.y / 0.7))


@part
def reed():
    """bog plant: three tall stalks with soft seed heads, 1.0 m"""
    r = random.Random(8)
    c = Clay(0.02)
    c.egg((0, 0.02, 0), (0.15, 0.07, 0.15))
    for k, (x, z, h) in enumerate([(0, 0, 1.0), (0.14, 0.06, 0.78), (-0.1, 0.1, 0.62)]):
        bend = r.uniform(-0.08, 0.08)
        c.rope([(x, 0, z), (x + bend, h * 0.5, z), (x + bend * 2.2, h * 0.98, z + bend)], [0.042, 0.032, 0.026], sub=1)
        c.egg((x + bend * 2.2, h + 0.06, z + bend), (0.07, 0.17, 0.07))
    c.rope([(0.03, 0.02, 0), (0.34, 0.32, 0.05), (0.52, 0.34, 0.07)], [0.05, 0.035, 0.012], sub=1)
    c.done("reed", 480, melt=4, dent=0.004, dent_size=0.12, paint=lambda p: clamp01((p.y - 0.55) * 2.0))


@part
def pad():
    """bog lily pad: a flat disc with a notch, radius 0.5, plus a bud"""
    c = Clay(0.03)
    c.egg((0, 0.035, 0), (0.50, 0.05, 0.47), sub=4)
    c.egg((0, 0.075, 0), (0.44, 0.04, 0.41), sub=4)
    c.egg((0.1, 0.17, -0.04), (0.09, 0.14, 0.09))

    c.done("pad", 260, melt=3, dent=0.006, dent_size=0.2, paint=lambda p: clamp01(0.5 + p.y * 3))


@part
def horn():
    """ash plant: a cluster of stubby curved horns, 0.55 m"""
    c = Clay(0.022)
    c.egg((0, 0.05, 0), (0.30, 0.12, 0.30))
    for x, z, h, bx, bz, w in [(0, 0, 0.55, 0.12, 0.05, 0.14), (0.20, 0.10, 0.36, 0.14, 0.0, 0.11), (-0.17, 0.12, 0.30, -0.12, 0.08, 0.10)]:
        c.rope([(x, 0.05, z), (x + bx * 0.4, h * 0.5, z + bz * 0.4), (x + bx, h, z + bz)], [w, w * 0.62, 0.022], sub=2)
    c.done("horn", 520, melt=5, dent=0.01, dent_size=0.18, paint=lambda p: clamp01(p.y * 1.8))


@part
def berry():
    """one clay berry, 0.26 m across, with a stem nub"""
    c = Clay(0.02)
    c.egg((0, 0.12, 0), (0.135, 0.12, 0.135), sub=3)
    c.rope([(0, 0.2, 0), (0.02, 0.29, 0.0), (0.06, 0.31, 0.0)], [0.03, 0.022, 0.016], sub=1)
    c.done("berry", 240, melt=4, dent=0.006, dent_size=0.12, paint=lambda p: 1.0 if p.y > 0.22 else 0.0)


# ---------------------------------------------------------------- nest and missing piece
@part
def nest_bowl():
    """a pressed clay bowl, 2.6 m across, hollow, rim lumpy"""
    r = random.Random(2)
    c = Clay(0.05)
    c.egg((0, 0.03, 0), (1.25, 0.10, 1.25), sub=4)
    n = 24
    for i in range(n):
        a = i / n * math.tau
        rad = 1.0 + r.uniform(-0.05, 0.05)
        c.egg((math.cos(a) * rad, 0.25, math.sin(a) * rad), (0.32, 0.32 + r.uniform(0, 0.07), 0.32), sub=2)
    c.done("nest_bowl", 900, melt=6, dent=0.03, dent_size=0.4, paint=lambda p: clamp01(math.hypot(p.x, p.z) * 0.8))


@part
def goal_piece():
    """the missing piece: a chunky jigsaw plate, about 3.0 x 2.2 plan, 0.9 thick, lying flat (y up).
    Two tabs (+x and -z) and two bites (-x and +z). The same outline is drawn dashed on the ground (dash.gdshader)."""
    c = Clay(0.04)
    me = bpy.data.meshes.new("blk")
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = g((v.co.x * 3.0, 0.45 + v.co.y * 0.9, v.co.z * 2.2))
    bm.to_mesh(me)
    bm.free()
    blk = c._add(me)
    bpy.context.view_layer.objects.active = blk
    bv = blk.modifiers.new("bv", 'BEVEL')
    bv.width = 0.32
    bv.segments = 5
    bpy.ops.object.modifier_apply(modifier=bv.name)
    # tabs: a neck and a round head
    c.rope([(1.3, 0.45, 0.15), (1.62, 0.45, 0.15), (1.8, 0.45, 0.15)], [0.30, 0.27, 0.30], sub=2)
    c.egg((1.95, 0.45, 0.15), (0.46, 0.45, 0.46))
    c.rope([(-0.3, 0.45, -1.0), (-0.3, 0.45, -1.3), (-0.3, 0.45, -1.45)], [0.30, 0.27, 0.30], sub=2)
    c.egg((-0.3, 0.45, -1.62), (0.46, 0.45, 0.46))

    def bite(ob, mod):
        for (x, z) in ((-1.5, 0.1), (0.45, 1.1)):
            me = bpy.data.meshes.new("cut")
            bm = bmesh.new()
            bmesh.ops.create_icosphere(bm, subdivisions=4, radius=0.48)
            bm.to_mesh(me)
            bm.free()
            cutter = bpy.data.objects.new("cutter", me)
            bpy.context.collection.objects.link(cutter)
            cutter.location = g((x, 0.45, z))
            cutter.scale = (1.0, 1.0, 3.0)
            bpy.context.view_layer.update()
            mod('BOOLEAN', operation='DIFFERENCE', object=cutter, solver='EXACT')
            bpy.data.objects.remove(cutter)
    c.done("goal_piece", 2000, melt=5, dent=0.006, dent_size=0.6, sink=0.02, after_remesh=bite,
           paint=lambda p: clamp01(p.y * 1.2))


# ---------------------------------------------------------------- the stalker
EYE = (1.75, 3.35, 0.0)   # eyeball centre, relative to the foot of the stalk (also used by the game)


@part
def stalker_mound():
    r = random.Random(4)
    c = Clay(0.07)
    c.egg((0, 0.45, 0), (3.0, 1.05, 2.8), sub=4)
    for _ in range(12):
        a = r.uniform(0, math.tau)
        d = r.uniform(1.2, 2.2)
        rr = r.uniform(0.4, 0.8)
        c.egg((math.cos(a) * d, rr * 0.3, math.sin(a) * d), (rr, rr * 0.45, rr))
    c.egg((0, 1.15, 0), (1.7, 0.85, 1.7))
    c.done("stalker_mound", 1400, melt=6, dent=0.08, dent_size=0.8, sink=-0.05, paint=lambda p: clamp01(p.y * 1.2))


@part
def stalker_stalk():
    """thick stalk bent over like a question mark, ending in a heavy head that faces +x. Origin at the foot."""
    c = Clay(0.05)
    c.rope([(0, -0.1, 0), (-0.15, 0.9, 0), (-0.60, 1.9, 0), (-0.55, 2.7, 0), (-0.05, 3.1, 0), (0.95, 3.05, 0)],
           [0.85, 0.62, 0.44, 0.42, 0.44, 0.44], sub=3)
    # head: a fat lump with a brow, the eye sits in the front of it
    c.egg((1.0, 3.12, 0), (0.62, 0.48, 0.50), sub=4)
    c.egg((0.75, 3.1, 0), (0.55, 0.55, 0.62))

    def socket(ob):   # press a round pocket for the eye into the front of the head
        for v in ob.data.vertices:
            q = Vector((v.co.x, v.co.z, -v.co.y))
            d = (q - Vector(EYE)).length
            if d < 0.7 and q.x > EYE[0] - 0.25:
                k = (1 - d / 0.7)
                q.x -= k * k * 0.42
                v.co = g(q)
        return ob
    c.done("stalker_stalk", 1800, melt=7, dent=0.04, dent_size=0.6, paint=lambda p: clamp01(p.y / 4.0), pre=socket)


LIDR = 0.735  # inner radius of a lid, just over the eyeball (0.72 in the game)


def _lid(name, lat_deg, upper, thick, roll, tris, lat_end=62):
    """a patch of shell that hugs the eyeball from latitude lat to the pole, with a fat rolled rim along the edge.
    origin at the eye centre; the eye looks along +x; hinge = z axis."""
    c = Clay(0.016)
    c.egg((0, 0, 0), LIDR, sub=4)
    ob = c.objs[0]
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    y0 = LIDR * math.sin(math.radians(lat_deg))
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=g((0, y0, 0)),
                           plane_no=g((0, -1.0 if upper else 1.0, 0)), clear_outer=True)
    # a crescent, not a cap: stop short of the pole
    y1 = LIDR * math.sin(math.radians(lat_end if upper else -lat_end))
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=g((0, y1, 0)),
                           plane_no=g((0, 1.0 if upper else -1.0, 0)), clear_outer=True)
    # keep only the front two thirds so the lid wraps the eye and fades into the head behind
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=g((0.02, 0, 0)),
                           plane_no=g((-1.0, 0, 0)), clear_outer=True)
    bm.to_mesh(ob.data)
    bm.free()
    m = ob.modifiers.new("thick", 'SOLIDIFY')
    m.thickness = thick
    m.offset = 1.0
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier=m.name)
    # the rolled rim: a fat rope along the latitude circle
    rr = LIDR * math.cos(math.radians(lat_deg))
    pts = []
    for i in range(0, 13):
        a = math.radians(-100 + 200 * i / 12)
        pts.append((rr * math.cos(a) * 1.02, y0 + (0.02 if upper else -0.02), rr * math.sin(a) * 1.02))
    c.rope(pts, [roll] * len(pts), sub=2)
    c.done(name, tris, melt=7, dent=0.006, dent_size=0.3, paint=lambda p: clamp01(abs(p.y) * 1.2))


@part
def stalker_lid_up():
    _lid("stalker_lid_up", 30, True, 0.035, 0.05, 1800)


@part
def stalker_lid_lo():
    _lid("stalker_lid_lo", -38, False, 0.03, 0.045, 1400)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    OUT = os.path.abspath(a[0])
    os.makedirs(OUT, exist_ok=True)
    t = time.time()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for n in (a[1:] or PARTS):
        PARTS[n]()
    print("PROPS done in %.1fs" % (time.time() - t))
