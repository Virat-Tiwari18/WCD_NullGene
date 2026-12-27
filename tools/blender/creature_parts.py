"""Clay kit: soft lumps -> one fused skin -> .glb.  Written in GODOT axes: x right, y up, z towards the tail.
Blender is z-up, so every point goes through g() and the exporter turns it back (+Y up).

usage: blender --background --factory-startup --python kit.py -- OUT_DIR [name ...]
"""
import bpy, bmesh, sys, os, math, time
from mathutils import Vector, Matrix, noise

ANKLE = 0.100   # neck radius of every foot (matches the leg tube)
TIP = 0.040     # neck radius of every antenna tip
ROOT = 0.075    # neck radius of every fin

def g(p): return Vector((p[0], -p[2], p[1]))     # Godot -> Blender

class Clay:
    def __init__(s, voxel=0.02): s.objs = []; s.voxel = voxel
    def _add(s, me):
        ob = bpy.data.objects.new("lump", me); bpy.context.collection.objects.link(ob); s.objs.append(ob); return ob
    def egg(s, c, r, turn=(0, 0, 0)):
        """ellipsoid; r = radius or (rx, ry, rz); turn = degrees about Godot x, y, z"""
        if not hasattr(r, "__len__"): r = (r, r, r)
        me = bpy.data.meshes.new("egg"); bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)
        rot = Matrix.Rotation(math.radians(turn[2]), 3, 'Z') @ Matrix.Rotation(math.radians(turn[1]), 3, 'Y') @ Matrix.Rotation(math.radians(turn[0]), 3, 'X')
        for v in bm.verts:
            q = rot @ Vector((v.co.x * r[0], v.co.y * r[1], v.co.z * r[2]))
            v.co = g(q + Vector(c))
        bm.to_mesh(me); bm.free(); return s._add(me)
    def rope(s, pts, radii, n=None):
        """tube through points, one radius per point, round ends. The workhorse."""
        n = n or max(8, len(pts) * 6)
        P = [Vector(p) for p in pts]
        for i in range(n + 1):
            t = i / n * (len(P) - 1); k = min(int(t), len(P) - 2); f = t - k
            a = P[max(k - 1, 0)]; b = P[k]; c = P[k + 1]; d = P[min(k + 2, len(P) - 1)]
            q = 0.5 * ((2 * b) + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f ** 3)
            s.egg(q, radii[k] * (1 - f) + radii[k + 1] * f)
        return s
    def done(s, name, tris, melt=6, dent=0.010, dent_size=0.22, keep_neck=None, flat_y=None, paint=None):
        """fuse, melt the joins, dent, cut to budget, export. keep_neck=(radius, y_from) keeps the joint exactly round."""
        for o in bpy.context.selected_objects: o.select_set(False)
        for o in s.objs: o.select_set(True)
        bpy.context.view_layer.objects.active = s.objs[0]
        bpy.ops.object.join(); ob = bpy.context.view_layer.objects.active; ob.name = name; ob.data.name = name
        def mod(kind, **kw):
            m = ob.modifiers.new(kind, kind)
            for k, v in kw.items(): setattr(m, k, v)
            bpy.ops.object.modifier_apply(modifier=m.name)
        mod('REMESH', mode='VOXEL', voxel_size=s.voxel, use_smooth_shade=True)
        mod('SMOOTH', factor=0.5, iterations=melt)
        for v in ob.data.vertices:                      # hand-made: slow dents, never noise
            p = v.co / dent_size
            v.co += v.normal * dent * noise.noise(p) * 1.6
        if flat_y is not None:                          # soles are pressed flat on the table
            for v in ob.data.vertices:
                if v.co.z < flat_y + 0.03:
                    v.co.z = flat_y + max(0.0, v.co.z - flat_y) * 0.35 if v.co.z > flat_y else flat_y
        if keep_neck:                                   # exact half ball round the joint, so tube and part meet
            r, y0, sign = keep_neck
            for v in ob.data.vertices:
                h = v.co.z * sign                       # above the joint
                ax = math.hypot(v.co.x, v.co.y)
                w = min(1.0, max(0.0, (h + y0) / y0))   # 0 at y0 below the joint, 1 at the joint
                if w > 0 and ax > 1e-6 and ax < r * 2.2:
                    if h <= 0: k = r / ax
                    else: k = math.sqrt(max(r * r - min(h, r) ** 2, 0.0)) / ax
                    w = w * w * (3 - 2 * w)
                    v.co.x += (v.co.x * k - v.co.x) * w; v.co.y += (v.co.y * k - v.co.y) * w
                    if h > r: v.co.z = sign * r
        now = sum(len(p.vertices) - 2 for p in ob.data.polygons)
        if now > tris: mod('DECIMATE', ratio=tris / now, use_collapse_triangulate=True)
        for p in ob.data.polygons: p.use_smooth = True
        col = ob.data.color_attributes.new("mask", 'BYTE_COLOR', 'POINT')   # red = second colour, green = shade in creases
        for i, v in enumerate(ob.data.vertices):
            q = Vector((v.co.x, v.co.z, -v.co.y))
            col.data[i].color = (paint(q) if paint else 0.0, 0.0, 0.0, 1.0)
        ob.data.materials.clear(); ob.data.materials.append(bpy.data.materials.new("clay"))
        for o in bpy.context.selected_objects: o.select_set(False)
        ob.select_set(True)
        path = os.path.join(OUT, name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=True, export_yup=True, export_vertex_color='ACTIVE', export_all_vertex_colors=False)
        print("MADE %-16s %5d tris  %6d bytes" % (name, sum(len(p.vertices) - 2 for p in ob.data.polygons), os.path.getsize(path)))
        bpy.data.objects.remove(ob)

PARTS = {}
def part(f): PARTS[f.__name__] = f; return f

# Feet: origin at the ankle, sole at y = -0.30, toes point to -z.
@part
def foot_bell():
    c = Clay(); c.rope([(0, 0, 0), (0, -0.10, 0), (0, -0.20, -0.02)], [ANKLE, 0.105, 0.17]); c.egg((0, -0.23, -0.03), (0.24, 0.11, 0.26))
    c.done("foot_bell", 420, melt=8, keep_neck=(ANKLE, 0.05, 1), flat_y=-0.30)
@part
def foot_toes():
    c = Clay(0.018); c.rope([(0, 0, 0), (0, -0.12, 0)], [ANKLE, 0.12]); c.egg((0, -0.20, -0.03), (0.17, 0.12, 0.20))
    for x, z in ((-0.15, -0.20), (0, -0.27), (0.15, -0.20)): c.egg((x, -0.225, z), (0.085, 0.080, 0.105))
    c.done("foot_toes", 600, melt=4, keep_neck=(ANKLE, 0.05, 1), flat_y=-0.30)
@part
def fin_fan():
    c = Clay(0.016); c.rope([(0, 0, 0), (0, 0.12, 0)], [ROOT, 0.07])
    for k in range(5):
        a = math.radians(-46 + 23 * k); L = 0.62 + 0.06 * math.cos(a * 2)
        c.rope([(0, 0.06, 0), (0, 0.06 + L * 0.5 * math.cos(a), L * 0.5 * math.sin(a)), (0, 0.06 + L * math.cos(a), L * math.sin(a))], [0.05, 0.045, 0.055])
    for k in range(4):
        a = math.radians(-34.5 + 23 * k); c.egg((0, 0.06 + 0.33 * math.cos(a), 0.33 * math.sin(a)), (0.026, 0.27, 0.085), (math.degrees(a), 0, 0))
    c.done("fin_fan", 700, melt=4, keep_neck=(ROOT, 0.04, -1))
@part
def lid_plain():
    # half dome round an eyeball of radius 0.18, origin at the eyeball's centre, hinge = x axis
    c = Clay(0.014); c.egg((0, 0, 0), 0.205)
    ob = c.objs[0]; bm = bmesh.new(); bm.from_mesh(ob.data)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, 0.015), plane_no=(0, 0, -1), clear_outer=True)
    bm.to_mesh(ob.data); bm.free()
    m = ob.modifiers.new("thick", 'SOLIDIFY'); m.thickness = 0.030; m.offset = 1.0
    bpy.context.view_layer.objects.active = ob; bpy.ops.object.modifier_apply(modifier=m.name)
    c.done("lid_plain", 360, melt=3, dent=0.004)
@part
def tip_bob():
    c = Clay(0.014); c.rope([(0, 0, 0), (0, 0.05, 0)], [TIP, 0.042]); c.egg((0, 0.115, 0), 0.090)
    c.done("tip_bob", 220, melt=4, dent=0.006, keep_neck=(TIP, 0.02, -1), paint=lambda p: 1.0 if p.y > 0.06 else 0.0)

@part
def foot_frog():
    # long and flat, three fingers with a web
    c = Clay(0.018); c.rope([(0, 0, 0), (0, -0.14, 0.01), (0, -0.23, -0.02)], [ANKLE, 0.09, 0.10])
    for x in (-0.20, 0.0, 0.20):
        z = -0.46 + abs(x) * 0.6
        c.rope([(0, -0.235, -0.02), (x * 0.55, -0.245, z * 0.55), (x, -0.25, z)], [0.075, 0.050, 0.070])
    for x in (-0.09, 0.09): c.egg((x, -0.265, -0.20), (0.07, 0.030, 0.15), (0, -x * 200, 0))
    c.done("foot_frog", 620, melt=4, keep_neck=(ANKLE, 0.05, 1), flat_y=-0.30)
@part
def fin_paddle():
    c = Clay(0.018); c.rope([(0, 0, 0), (0, 0.10, 0)], [ROOT, 0.07]); c.egg((0, 0.38, 0.03), (0.070, 0.34, 0.20), (6, 0, 0))
    c.done("fin_paddle", 420, melt=8, keep_neck=(ROOT, 0.04, -1))
@part
def fin_wing():
    # swept back to a round tip, with two pressed grooves
    c = Clay(0.018); c.rope([(0, 0, 0), (0, 0.10, 0)], [ROOT, 0.07])
    for k in range(3):
        z = -0.05 + 0.12 * k
        c.rope([(0, 0.08, z * 0.4), (0, 0.42 - 0.05 * k, z), (0, 0.80 - 0.17 * k, 0.20 + 0.10 * k)], [0.060, 0.072, 0.045])
    c.done("fin_wing", 560, melt=5, keep_neck=(ROOT, 0.04, -1))
# Spikes: origin on the skin, +y points out. The wide skirt makes the soft rim they sit in.
@part
def spike_thorn():
    c = Clay(0.012); c.rope([(0, -0.03, 0), (0, 0.06, 0), (0, 0.27, 0.03)], [0.105, 0.070, 0.018])
    c.done("spike_thorn", 130, melt=4, dent=0.004, paint=lambda p: min(1.0, max(0.0, (p.y - 0.06) / 0.10)))
@part
def spike_knob():
    c = Clay(0.013); c.rope([(0, -0.03, 0), (0, 0.05, 0), (0, 0.10, 0)], [0.095, 0.050, 0.050]); c.egg((0, 0.16, 0), 0.085)
    c.done("spike_knob", 160, melt=3, dent=0.004, paint=lambda p: min(1.0, max(0.0, (p.y - 0.09) / 0.05)))
@part
def spike_plate():
    # upright leaf-shaped plate, thin along x
    c = Clay(0.013); c.rope([(0, -0.02, -0.06), (0, 0.0, 0.0), (0, -0.02, 0.06)], [0.055, 0.060, 0.055]); c.egg((0, 0.15, 0), (0.038, 0.17, 0.12)); c.egg((0, 0.29, 0.02), (0.026, 0.07, 0.05))
    c.done("spike_plate", 180, melt=3, dent=0.004, paint=lambda p: min(1.0, max(0.0, (p.y - 0.10) / 0.10)))
@part
def tip_curl():
    c = Clay(0.011); pts = [(0, 0, 0), (0, 0.06, 0.0)]; r = [TIP, 0.042]
    for k in range(8):
        a = -0.5 + k * 0.70; q = 0.105 - 0.009 * k
        pts.append((0, 0.13 + math.sin(a) * q, -0.09 + math.cos(a) * q)); r.append(0.042 - 0.0015 * k)
    c.rope(pts, r, 60); c.done("tip_curl", 360, melt=2, dent=0.003, keep_neck=(TIP, 0.02, -1), paint=lambda p: min(1.0, max(0.0, (p.y - 0.05) / 0.05)))
@part
def tip_leaf():
    c = Clay(0.012); c.rope([(0, 0, 0), (0, 0.05, 0)], [TIP, 0.040]); c.egg((0, 0.17, 0), (0.095, 0.14, 0.036))
    c.done("tip_leaf", 220, melt=4, dent=0.005, keep_neck=(TIP, 0.02, -1), paint=lambda p: min(1.0, max(0.0, (p.y - 0.05) / 0.06)))

if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    OUT = os.path.abspath(a[0]); os.makedirs(OUT, exist_ok=True)
    t = time.time()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for n in (a[1:] or PARTS): PARTS[n]()
    print("KIT done in %.1fs" % (time.time() - t))
