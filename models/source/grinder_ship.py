"""Makes models/grinder_ship.glb: the ship's grinder and its two wheels.
Run with Blender's Python:  python grinder_ship.py ../grinder_ship.glb
Sizes in metres, in the game's axes: the wheels are in front, at -Z, and turn about X."""
import sys
from math import cos, sin, pi, tau
import bpy, bmesh
from mathutils import Vector as V, Matrix as M

bpy.ops.wm.read_factory_settings(use_empty=True)
MATS = {}


def mat(name):
    if name not in MATS:
        MATS[name] = bpy.data.materials.new(name)
    return MATS[name]


class Model:
    def __init__(self, name):
        self.bm = bmesh.new()
        self.names = []
        self.name = name

    def slot(self, material):
        if material not in self.names:
            self.names.append(material)
        return self.names.index(material)

    def faces(self, rings, material, closed=True, cap=False):
        """Skins a list of rings with the same number of points."""
        k = self.slot(material)
        rows = [[self.bm.verts.new(p) for p in ring] for ring in rings]
        n = len(rows[0])
        for a, b in zip(rows, rows[1:]):
            for i in range(n if closed else n - 1):
                f = self.bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
                f.material_index = k
                f.smooth = True
        if cap:
            for row, turn in ((rows[0], True), (rows[-1], False)):
                f = self.bm.faces.new(row[::-1] if turn else row)
                f.material_index = k

    def lathe(self, profile, material, segs=32, at=V((0, 0, 0)), turn=None, cap=True):
        """Turns [(radius, z)] around Z. Goes from low to high z for outsides."""
        turn = turn or M.Identity(3)
        self.faces([[at + turn @ V((r * cos(-i * tau / segs), r * sin(-i * tau / segs), z)) for i in range(segs)][::-1] for r, z in profile], material, cap=cap)

    def ring(self, radius, thick, z, material, segs=48, around=10, at=V((0, 0, 0)), turn=None):
        turn = turn or M.Identity(3)
        loops = []
        for i in range(segs + 1):
            a = i * tau / segs
            loops.append([at + turn @ V(((radius + thick * cos(b)) * cos(a), (radius + thick * cos(b)) * sin(a), z + thick * sin(b))) for b in (k * tau / around for k in range(around))][::-1])
        self.faces(loops, material)

    def tube(self, path, radius, material, segs=10, bend=0.0, cap=True):
        """A pipe through points, with rounded corners."""
        path = [V(p) for p in path]
        if bend:
            out = [path[0]]
            for a, b, c in zip(path, path[1:], path[2:]):
                r = min(bend, (a - b).length * 0.45, (c - b).length * 0.45)
                p, q = b + (a - b).normalized() * r, b + (c - b).normalized() * r
                out += [p.lerp(b, t).lerp(b.lerp(q, t), t) for t in (0, .25, .5, .75, 1)]
            path = out + [path[-1]]
        rings, side = [], None
        for i, p in enumerate(path):
            way = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
            if side is None:
                side = way.orthogonal().normalized()
            side = (side - way * side.dot(way)).normalized()
            up = way.cross(side)
            rings.append([p + (side * cos(k * tau / segs) + up * sin(k * tau / segs)) * radius for k in range(segs)])
        self.faces(rings, material, cap=cap)

    def prism(self, outline, z0, z1, material, bevel=0.0, turn=None, at=V((0, 0, 0))):
        """A flat outline (counterclockwise, seen from +Z) pulled from z0 to z1."""
        turn = turn or M.Identity(3)
        mid = V((sum(p[0] for p in outline), sum(p[1] for p in outline))) / len(outline)

        def loop(z, inset):
            out = []
            n = len(outline)
            for i in range(n):
                p, a, b = V(outline[i]), V(outline[i - 1]), V(outline[(i + 1) % n])
                u, w = (p - a).normalized(), (b - p).normalized()
                nu, nw = V((-u.y, u.x)), V((-w.y, w.x))
                m = (nu + nw).normalized()
                out.append(at + turn @ V((*(p + m * inset / max(m.dot(nu), 0.3)), z)))
            return out
        rows = [loop(z0, bevel), loop(z0 + bevel, 0), loop(z1 - bevel, 0), loop(z1, bevel)] if bevel else [loop(z0, 0), loop(z1, 0)]
        k = self.slot(material)
        rows = [[self.bm.verts.new(p) for p in r] for r in rows]
        n = len(outline)
        for a, b in zip(rows, rows[1:]):
            for i in range(n):
                self.bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])).material_index = k
        self.bm.faces.new(rows[0][::-1]).material_index = k
        self.bm.faces.new(rows[-1]).material_index = k

    def box(self, at, size, material, bevel=0.0, turn=None):
        x, y, z = (s / 2 for s in size)
        self.prism([(-x, -y), (x, -y), (x, y), (-x, y)], -z, z, material, bevel, turn, V(at))

    def finish(self):
        me = bpy.data.meshes.new(self.name)
        self.bm.normal_update()
        self.bm.to_mesh(me)
        for n in self.names:
            me.materials.append(mat(n))
        me.shade_smooth()
        me.set_sharp_from_angle(angle=0.6)
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)



def spin(angle):
    return M.Rotation(angle, 3, 'Z')


SIDE = M(((0, 0, 1), (0, 1, 0), (-1, 0, 0)))  # outlines in (forward, up), pulled along x
OUT = M.Rotation(pi / 2, 3, 'Y')  # lathes that point along +X


def side(g, outline, x0, x1, material, bevel=0.0):
    g.prism(outline, x0, x1, material, bevel, SIDE)


# --- The machine: 0.86 m wide, 1.52 m high, 1.9 m deep, locked on by its back at z = 0.95 -----------

AXLE = -0.25  # where the wheels turn, along z
R = 0.7
WHEELS = [-0.17, 0.17]


def arc(r, a0, a1, n):
    """Points around the axle; 0 is back, 90 is up, as (forward, up)."""
    return [(-AXLE - r * cos(a), r * sin(a)) for a in (a0 + (a1 - a0) * i / n for i in range(n + 1))]


def eight(w, h, c):
    return [(w, -h + c), (w, h - c), (w - c, h), (-w + c, h), (-w, h - c), (-w, -h + c), (-w + c, -h), (w - c, -h)]


g = Model("grinder")
g.prism(eight(0.30, 0.30, 0.06), 0.89, 0.95, "a_alu", 0.01)
g.prism(eight(0.37, 0.31, 0.10), 0.84, 0.90, "a_dark", 0.012)
# The motor: a cast body with white covers, a red stripe, air slots and a small screen.
g.prism(eight(0.40, 0.34, 0.13), 0.555, 0.85, "a_dark", 0.025)
for m in (-1, 1):
    x0, x1 = sorted((0.395 * m, 0.415 * m))
    side(g, [(-0.81, -0.19), (-0.60, -0.19), (-0.58, -0.16), (-0.58, 0.16), (-0.60, 0.19), (-0.81, 0.19), (-0.83, 0.16), (-0.83, -0.16)], x0, x1, "a_white", 0.005)
    for i in range(6):
        g.box((0.416 * m, 0.125 - i * 0.05, 0.775), (0.006, 0.02, 0.07), "a_black")
for k in (-1, 1):
    g.box((0, 0.342 * k, 0.70), (0.52, 0.024, 0.24), "a_white", 0.006)
    g.box((0.17, 0.3485 * k, 0.70), (0.05, 0.016, 0.242), "a_orange", 0.002)
    for i in range(6):
        g.box((-0.22 + i * 0.045, 0.3515 * k, 0.77), (0.022, 0.006, 0.08), "a_black")
g.box((0.0, 0.353, 0.66), (0.17, 0.008, 0.07), "a_panel", 0.002)
g.box((0.0, 0.358, 0.66), (0.13, 0.003, 0.018), "a_led")
# An arm for each wheel, on its outside, from the motor to the axle.
ARM = [(-0.84, -0.18), (-0.56, -0.18), (-0.12, -0.135), (0.08, -0.125)] + [(-AXLE + 0.14 * cos(a), 0.14 * sin(a)) for a in (-1.2 + i * 0.3 for i in range(9))] + [(0.08, 0.125), (-0.12, 0.135), (-0.56, 0.18), (-0.84, 0.18)]
for m in (-1, 1):
    x0, x1 = sorted((0.315 * m, 0.385 * m))
    side(g, [(p, q) for p, q in ARM if p > -0.7] + [(-0.60, 0.185), (-0.60, -0.185)], x0, x1, "a_dark", 0.014)
    x0, x1 = sorted((0.38 * m, 0.392 * m))
    side(g, [(-0.46, -0.11), (0.0, -0.07), (0.03, -0.045), (0.03, 0.045), (0.0, 0.07), (-0.46, 0.11), (-0.49, 0.08), (-0.49, -0.08)], x0, x1, "a_gun2", 0.004)
    turn = OUT if m > 0 else M.Rotation(-pi / 2, 3, 'Y')
    at = V((0, 0, AXLE))
    g.lathe([(0.115, 0.38), (0.115, 0.408), (0.10, 0.42)], "a_gun", 40, at, turn)
    g.lathe([(0.055, 0.418), (0.055, 0.426), (0.047, 0.43)], "a_steel", 6, at, turn)
    for i in range(6):
        a = i * tau / 6
        g.lathe([(0.010, 0.416), (0.010, 0.425)], "a_steel", 6, at + V((0, 0.085 * sin(a), 0.085 * cos(a))), turn)
    # Lamps that light up what is being cut.
    g.box((0.335 * m, 0.235, 0.50), (0.08, 0.08, 0.14), "a_dark", 0.01)
    g.box((0.335 * m, 0.235, 0.427), (0.06, 0.06, 0.01), "a_lamp")
    g.tube([(0.35 * m, -0.215, 0.60), (0.35 * m, -0.215, 0.34)], 0.032, "a_gun2", 16)
    g.tube([(0.35 * m, -0.215, 0.36), (0.35 * m, -0.145, 0.0)], 0.015, "a_steel", 12)
# The gearbox reaches in between the wheels and holds the axle.
side(g, [(-0.60, -0.14), (0.20, -0.095), (0.32, -0.04), (0.32, 0.04), (0.20, 0.095), (-0.60, 0.14)], -0.055, 0.055, "a_gun", 0.014)
# A guard over the back of each wheel: a hood with closed sides and a red edge.
A0, A1, EDGE = -0.45, 2.02, 0.12


def shield(r0, r1, a0, a1, x0, x1, material):
    side(g, (arc(r1, a0, a1, 30) + arc(r0, a0, a1, 30)[::-1])[::-1], min(x0, x1), max(x0, x1), material)


for x in WHEELS:
    shield(0.728, 0.752, A0, A1 - EDGE, x - 0.095, x + 0.095, "a_white")
    shield(0.725, 0.756, A1 - EDGE, A1, x - 0.098, x + 0.098, "a_orange")
    shield(0.749, 0.759, A0, A1 - 0.25, x - 0.02, x + 0.02, "a_dark")
    for m in (-1, 1):
        shield(0.47, 0.752, A0, A1 - EDGE, x + 0.079 * m, x + 0.095 * m, "a_white")
        shield(0.466, 0.756, A1 - EDGE, A1, x + 0.077 * m, x + 0.098 * m, "a_orange")
        shield(0.62, 0.645, A0 + 0.1, A1 - 0.25, x + 0.092 * m, x + 0.101 * m, "a_dark")
g.finish()

# --- The wheels on their axle, about its middle ---------------------------------------------------

TEETH = 28
outline = []
for k in range(TEETH):  # a slope and a steep front, like a saw
    a = k * tau / TEETH
    outline += [(0.625 * cos(a), 0.625 * sin(a)), (R * cos(a + 0.86 * tau / TEETH), R * sin(a + 0.86 * tau / TEETH)), (0.692 * cos(a + 0.95 * tau / TEETH), 0.692 * sin(a + 0.95 * tau / TEETH))]
w = Model("wheel")
side(w, outline, -0.022, 0.022, "a_steel", 0.003)
w.finish()
c = Model("cut")
for i in range(6):
    a = i * tau / 6
    c.lathe([(0.072, -0.1), (0.072, 0.1)], "a_gun", 28, V((0, 0.37 * sin(a), 0.37 * cos(a))), OUT)
    c.box((0, 0.51 * sin(a + 0.5), 0.51 * cos(a + 0.5)), (0.2, 0.016, 0.09), "a_gun", 0, M.Rotation(-a - 0.5, 3, 'X'))
c.finish()
wheel, cut = bpy.data.objects["wheel"], bpy.data.objects["cut"]
b = wheel.modifiers.new("holes", 'BOOLEAN')
b.object, b.operation, b.solver = cut, 'DIFFERENCE', 'EXACT'
bpy.context.view_layer.update()
holed = bpy.data.meshes.new_from_object(wheel.evaluated_get(bpy.context.evaluated_depsgraph_get()))
bpy.data.objects.remove(wheel)
bpy.data.objects.remove(cut)

d = Model("grinder_drum")
d.slot("a_steel")
for i, x in enumerate(WHEELS):
    one = holed.copy()
    one.transform(M.Translation(V((x, 0, 0))) @ M.Rotation(i * 0.29 * tau / TEETH, 4, 'X'))
    before = len(d.bm.faces)
    d.bm.from_mesh(one)
    d.bm.faces.ensure_lookup_table()
    for f in d.bm.faces[before:]:
        f.material_index = 0
    d.lathe([(0.13, x - 0.034), (0.15, x - 0.026), (0.15, x + 0.026), (0.13, x + 0.034)], "a_gun2", 36, turn=OUT)
    d.lathe([(0.562, x - 0.0255), (0.568, x - 0.0255), (0.568, x + 0.0255), (0.562, x + 0.0255)], "a_gun", 64, turn=OUT, cap=False)
d.lathe([(0.075, -0.34), (0.085, -0.33), (0.085, 0.33), (0.075, 0.34)], "a_gun", 32, turn=OUT)
d.finish()

bpy.ops.export_scene.gltf(filepath=sys.argv[1], export_format='GLB', export_yup=False, export_apply=True, export_texcoords=False, export_materials='EXPORT')
