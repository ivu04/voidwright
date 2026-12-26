"""What the model scripts here share: ways to build a mesh out of rings, pipes and prisms.
Sizes in metres, in the game's axes. Every material is only a name, see scripts/looks.gd."""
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


def save(path):
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', export_yup=False, export_apply=True, export_texcoords=False, export_materials='EXPORT')
