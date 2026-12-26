"""Makes models/defense.glb: the two PDCs and the targeting computer.
Run with Blender's Python:  python defense.py ../defense.glb
Sizes in metres. What turns on a PDC is modelled upright: the guns point along -Z, up is +Y,
and the origin is where it turns, see Pdc in the game. The bases and the computer are in the
axes of their part instead, where +Z leads into the hull."""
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


def octagon(half, cut):
    h, c = half, half - cut
    return [(c, -h), (h, -c), (h, c), (c, h), (-c, h), (-h, c), (-h, -c), (-c, -h)]


def spin(angle):
    return M.Rotation(angle, 3, 'Z')



F = M.Rotation(pi, 3, 'Y')  # lathes that point forward, along -Z
U = M.Rotation(-pi / 2, 3, 'X')  # upright, from +Z to +Y
X = M.Rotation(pi / 2, 3, 'Y')  # along +X
SIDE = M(((0, 0, 1), (0, 1, 0), (-1, 0, 0)))  # outlines as (forward, up), pulled along X


def o(x=0, y=0, z=0):
    return V((x, y, z))


def slab(m, outline, x0, x1, material, bevel=0.01):
    m.prism(outline, x0, x1, material, bevel, SIDE)


def bolts(m, radius, count, z, at=o(), turn=None, size=0.014, high=0.012, start=0.0):
    turn = turn or M.Identity(3)
    for i in range(count):
        a = start + i * tau / count
        m.lathe([(size, z), (size, z + high)], "a_steel", 6, at + turn @ V((radius * cos(a), radius * sin(a), 0)), turn)


def port(m, at, out):
    """A socket for a cable."""
    t = {'z': M.Identity(3), '-z': F, 'x': X, '-x': M.Rotation(-pi / 2, 3, 'Y')}[out]
    m.lathe([(0.052, -0.05), (0.052, 0.0), (0.044, 0.008)], "a_alu", 24, V(at), t)
    m.ring(0.036, 0.006, 0.008, "a_blue", 24, 6, V(at), t)
    m.lathe([(0.032, 0.006), (0.0005, 0.0065)], "a_black", 20, V(at), t, cap=False)


# --- PDC: what stands still. In the axes of the part, 0.8 m across, from z 0.5 to the ring -----

b = Model("pdc")
b.prism(octagon(0.36, 0.10), 0.43, 0.5, "a_alu", 0.01)
b.prism(octagon(0.39, 0.12), 0.33, 0.435, "a_white", 0.02)
for k in range(4):
    t = spin(k * pi / 2)
    for i in range(5):
        b.box(t @ V((0.387, -0.12 + i * 0.06, 0.385)), (0.02, 0.026, 0.05), "a_black", 0, t)
    c = spin(pi / 4 + k * pi / 2)
    b.box(c @ V((0.463, 0, 0.385)), (0.012, 0.12, 0.07), "a_orange", 0.003, c)
b.lathe([(0.30, 0.21), (0.33, 0.235), (0.33, 0.31), (0.36, 0.34)], "a_dark", 48)
b.ring(0.315, 0.018, 0.235, "a_steel", 64, 8)
bolts(b, 0.345, 16, -0.345, turn=F, size=0.012, high=0.02)
b.finish()

# --- PDC: what turns around. Origin at the axle of the gun, the ring is 0.36 below it ----------

y = Model("pdc_yoke")
y.lathe([(0.27, -0.375), (0.31, -0.355), (0.31, -0.315), (0.28, -0.295)], "a_gun2", 48, turn=U)
y.lathe([(0.24, -0.30), (0.24, -0.27)], "a_dark", 40, turn=U)
cheek = [(-0.20, -0.30), (0.20, -0.30), (0.22, -0.20), (0.13, 0.08), (0.06, 0.14), (-0.10, 0.14), (-0.24, 0.02), (-0.26, -0.20)]
for m in (-1, 1):
    slab(y, cheek, *sorted((0.19 * m, 0.265 * m)), "a_white", 0.014)
    slab(y, [(p[0] * 0.72, p[1] * 0.72 - 0.05) for p in cheek], *sorted((0.262 * m, 0.275 * m)), "a_panel", 0.005)
    t = X if m > 0 else M.Rotation(-pi / 2, 3, 'Y')
    y.lathe([(0.085, 0.26), (0.085, 0.30), (0.07, 0.315)], "a_alu", 32, turn=t)
    y.lathe([(0.04, 0.315), (0.04, 0.325)], "a_orange", 20, turn=t)
    bolts(y, 0.063, 8, 0.314, turn=t, size=0.008)
    y.box((0.23 * m, -0.05, 0.255), (0.06, 0.10, 0.02), "a_orange", 0.004)
y.tube([(0.30, -0.02, 0.10), (0.33, -0.12, 0.16), (0.31, -0.28, 0.10), (0.20, -0.31, 0.10)], 0.017, "a_rubber", 10, 0.05)
y.tube([(-0.30, -0.02, 0.10), (-0.33, -0.12, 0.16), (-0.31, -0.28, 0.10), (-0.20, -0.31, 0.10)], 0.017, "a_copper", 10, 0.05)
# The box behind it with the electronics, and the mast that the radar turns on.
y.box((0, -0.12, 0.27), (0.36, 0.30, 0.15), "a_dark", 0.02)
for i in range(5):
    y.box((0, -0.22 + i * 0.05, 0.347), (0.26, 0.018, 0.01), "a_black", 0)
y.box((0.12, 0.04, 0.27), (0.03, 0.012, 0.03), "a_led", 0.002)
y.lathe([(0.055, 0.02), (0.045, 0.05), (0.032, 0.20), (0.032, 0.235)], "a_alu", 24, o(0, 0, 0.28), U)
y.lathe([(0.055, 0.225), (0.055, 0.255)], "a_gun2", 24, o(0, 0, 0.28), U)
y.finish()

# --- The small radar on top. It only turns to look good ----------------------------------------

r = Model("pdc_radar")
r.lathe([(0.045, 0.0), (0.045, 0.03), (0.03, 0.045)], "a_dark", 24, turn=U)
r.tube([(0, 0.03, 0), (0, 0.075, 0.05)], 0.016, "a_alu", 10)
rows = []
for i in range(9):  # a dish, cut wide
    a = (i - 4) / 4
    rows.append([o(0.23 * a, 0.11 + h, 0.06 - 0.11 * a * a - h * h * 6) for h in (-0.065, -0.035, 0.0, 0.035, 0.065)])
r.faces(rows, "a_white", closed=False)
r.faces([[p + o(0, 0, 0.012) for p in row][::-1] for row in rows], "a_panel", closed=False)
for h in (-0.065, 0.065):
    r.tube([o(0.23 * a, 0.11 + h, 0.066 - 0.11 * a * a - h * h * 6) for a in [(i - 4) / 4 for i in range(9)]], 0.009, "a_orange", 8)
for e in (-1, 1):
    r.tube([o(0.23 * e, 0.11 + h, 0.066 - 0.11 - h * h * 6) for h in (-0.065, 0, 0.065)], 0.009, "a_orange", 8)
r.tube([(0, 0.05, 0.05), (0, 0.055, -0.10), (0, 0.10, -0.13)], 0.008, "a_steel", 8, 0.03)
r.box((0, 0.11, -0.13), (0.10, 0.03, 0.03), "a_dark", 0.006)
r.finish()

# --- The gun of the autocannon PDC: six barrels that spin ---------------------------------------

g = Model("pdc_gun")
g.box((0, 0, 0.02), (0.26, 0.22, 0.34), "a_dark", 0.025)
g.box((0, 0.115, 0.03), (0.17, 0.03, 0.24), "a_panel", 0.008)
g.box((0, 0.0, 0.20), (0.18, 0.15, 0.05), "a_gun2", 0.015)
g.lathe([(0.10, 0.14), (0.115, 0.16), (0.115, 0.24), (0.095, 0.27)], "a_gun2", 40, turn=F)
g.ring(0.116, 0.008, -0.20, "a_orange", 40, 8)
g.lathe([(0.125, -0.13), (0.125, 0.13)], "a_white", 32, o(0, -0.13, 0.03), X)  # drum with rounds
for m in (-1, 1):
    t = X if m > 0 else M.Rotation(-pi / 2, 3, 'Y')
    g.lathe([(0.10, 0.13), (0.09, 0.14)], "a_alu", 32, o(0, -0.13, 0.03), t)
    bolts(g, 0.07, 6, 0.14, o(0, -0.13, 0.03), t, 0.009)
g.box((0.10, 0.155, -0.02), (0.06, 0.06, 0.16), "a_gun2", 0.012)  # the eye it aims with
g.lathe([(0.022, 0.0), (0.022, 0.02), (0.018, 0.021)], "a_steel", 20, o(0.10, 0.155, -0.10), F)
g.lathe([(0.017, 0.0215), (0.0005, 0.022)], "a_hot", 16, o(0.10, 0.155, -0.10), F, cap=False)
g.finish()
q = Model("pdc_barrels")
for i in range(6):
    a = i * tau / 6
    at = o(0.058 * cos(a), 0.058 * sin(a), 0)
    q.lathe([(0.021, 0.24), (0.021, 0.62), (0.018, 0.64), (0.018, 0.88), (0.025, 0.885), (0.025, 0.94)], "a_gun2", 14, at, F)
    q.lathe([(0.013, 0.941), (0.0005, 0.9415)], "a_black", 12, at, F, cap=False)
for z in (0.36, 0.60, 0.84):
    q.lathe([(0.086, z), (0.09, z + 0.006), (0.09, z + 0.026), (0.086, z + 0.032)], "a_steel", 36, turn=F)
q.finish()

# --- The gun of the railgun PDC: two rails and their coils --------------------------------------

s = Model("pdc_rail_gun")
s.box((0, 0, 0.03), (0.26, 0.24, 0.40), "a_white", 0.025)
s.box((0, 0.125, 0.02), (0.15, 0.03, 0.28), "a_dark", 0.008)
s.box((0, 0.0, 0.245), (0.20, 0.17, 0.05), "a_gun2", 0.015)
for m in (-1, 1):
    slab(s, [(0.16, 0.05 * m - 0.027), (1.10, 0.05 * m - 0.022), (1.24, 0.05 * m - 0.010), (1.24, 0.05 * m + 0.010), (1.10, 0.05 * m + 0.022), (0.16, 0.05 * m + 0.027)], -0.045, 0.045, "a_gun2", 0.006)
    s.box((0, 0.024 * m, -0.68), (0.05, 0.006, 0.98), "a_blue", 0)
    s.box((0, 0.081 * m, -0.60), (0.03, 0.012, 0.76), "a_copper", 0.003)
    s.lathe([(0.052, -0.10), (0.052, 0.10)], "a_copper", 24, o(0.075 * m, -0.165, 0.05))
    s.ring(0.054, 0.007, 0.145, "a_steel", 24, 6, o(0.075 * m, -0.165, 0.0))
    s.ring(0.054, 0.007, -0.045, "a_steel", 24, 6, o(0.075 * m, -0.165, 0.0))
for i in range(6):
    z = -0.24 - i * 0.15
    s.box((0, 0, z), (0.135, 0.205, 0.05), "a_dark", 0.012)
    s.box((0, 0.104, z), (0.07, 0.01, 0.02), "a_blue", 0.002)
s.box((0.10, 0.17, -0.04), (0.06, 0.06, 0.16), "a_gun2", 0.012)
s.lathe([(0.022, 0.0), (0.022, 0.02), (0.018, 0.021)], "a_steel", 20, o(0.10, 0.17, -0.12), F)
s.lathe([(0.017, 0.0215), (0.0005, 0.022)], "a_blue", 16, o(0.10, 0.17, -0.12), F, cap=False)
s.finish()

# --- The targeting computer: 0.8 m each way, with its ports where the core has them ---------------

c = Model("targeter")
c.box((0, -0.36, 0), (0.80, 0.08, 0.80), "a_alu", 0.015)
c.box((0, -0.02, 0.06), (0.70, 0.62, 0.62), "a_white", 0.03)
for m in (-1, 1):
    c.box((0.352 * m, -0.02, 0.06), (0.02, 0.46, 0.48), "a_panel", 0.008)
    for i in range(6):
        c.box((0.364 * m, -0.18 + i * 0.06, 0.06), (0.006, 0.026, 0.36), "a_black", 0)
    c.box((0.31 * m, 0.0, -0.262), (0.05, 0.56, 0.03), "a_orange", 0.006)
T = M.Rotation(0.32, 3, 'X')
c.box((0, 0.10, -0.27), (0.52, 0.42, 0.06), "a_dark", 0.015, T)
c.box((0, 0.10, -0.301), (0.46, 0.36, 0.006), "a_screen", 0, T)
face = o(0, 0.10, -0.306)
for radius, look in ((0.155, "a_ui"), (0.105, "a_ui2"), (0.055, "a_ui2")):
    c.ring(radius, 0.0028, 0.0, look, 48, 5, face, T)
c.box(face, (0.31, 0.003, 0.002), "a_ui2", 0, T)
c.box(face, (0.003, 0.31, 0.002), "a_ui2", 0, T)
for p in ((0.07, 0.06), (-0.09, -0.03)):  # the two things it can follow
    c.box(face + T @ V((p[0], p[1], -0.003)), (0.018, 0.018, 0.003), "a_hot", 0, T)
for i in range(8):
    c.box((-0.21 + i * 0.06, -0.235, -0.268), (0.04, 0.03, 0.03), ("a_led", "a_panel", "a_green", "a_panel", "a_orange", "a_panel", "a_panel", "a_led")[i], 0.004)
c.lathe([(0.17, 0.29), (0.17, 0.315), (0.14, 0.33)], "a_dark", 40, o(-0.10, 0, 0.12), U)  # the dome
c.lathe([(0.13, 0.325), (0.125, 0.35), (0.10, 0.375), (0.06, 0.39), (0.0005, 0.395)], "a_white", 40, o(-0.10, 0, 0.12), U, cap=False)
c.ring(0.132, 0.006, 0.335, "a_orange", 40, 6, o(-0.10, 0, 0.12), U)
c.tube([(0.24, 0.28, 0.24), (0.24, 0.40, 0.24)], 0.010, "a_steel", 8)
for at, out in (((0, -0.32, -0.45), '-z'), ((0, -0.32, 0.45), 'z'), ((-0.45, -0.32, 0), '-x'), ((0.45, -0.32, 0), 'x')):
    port(c, at, out)
c.finish()

bpy.ops.export_scene.gltf(filepath=sys.argv[1], export_format='GLB', export_yup=False, export_apply=True, export_texcoords=False, export_materials='EXPORT')
