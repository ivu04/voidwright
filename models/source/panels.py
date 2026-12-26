"""Makes models/panels.glb: the control panels, the screen that sits on them, and the pilot's
seat with the bracket that holds them. The seat itself comes out of models/devices.glb.
Run with Blender as a Python module, in this folder:  python panels.py ../panels.glb
Panels are in the axes of their part: the front looks along -Z, up is +Y. See scripts/controls/panels.gd."""
import sys
from math import cos, sin, pi, radians, sqrt
import shapes
from shapes import Model, V, M, bpy, bmesh

CELL = 0.2
THICK = 0.03
BEND = radians(15)
S = sqrt(0.5)


def cell(m, x, y):
    """One place for a button: a dark well in a light frame, a socket and four clips."""
    front = -THICK / 2
    h = CELL / 2
    m.box((x, y, front + 0.0045), (0.168, 0.168, 0.003), 'a_dark', 0.0)
    for sx in (-1, 1):  # the frame around it
        m.box((x + sx * (h - 0.008), y, front + 0.004), (0.014, CELL - 0.002, 0.008), 'a_white', 0.0015)
        m.box((x, y + sx * (h - 0.008), front + 0.004), (CELL - 0.03, 0.014, 0.008), 'a_white', 0.0015)
        for sy in (-1, 1):
            m.box((x + sx * 0.071, y + sy * 0.071, front + 0.004), (0.02, 0.02, 0.006), 'a_steel', 0.002)
    m.lathe([(0.026, 0.0), (0.026, 0.004)], 'a_alu', 20, at=V((x, y, front + 0.0005)))
    m.lathe([(0.017, 0.0), (0.017, 0.002)], 'a_black', 16, at=V((x, y, front - 0.0010)))
    for sx in (-1, 1):
        m.box((x + sx * 0.007, y, front - 0.0012), (0.004, 0.012, 0.002), 'a_gold')


def sockets(m, places):
    """Where a cable plugs in, at the middle of an edge."""
    for (x, y), (ox, oy) in places:
        size = (0.012, 0.034, 0.018) if ox else (0.034, 0.012, 0.018)
        m.box((x - ox * 0.0055, y - oy * 0.0055, 0.003), size, 'a_orange', 0.001)


def slab(m, w, h):
    m.box((0, 0, 0.0035), (w - 0.002, h - 0.002, THICK - 0.007), 'a_panel', 0.002)


def panel():
    m = Model('panel')
    slab(m, 1.2, 0.4)
    for i in range(6):
        for k in range(2):
            cell(m, -0.5 + i * CELL, -0.1 + k * CELL)
    sockets(m, [((-0.6, 0), (-1, 0)), ((0.6, 0), (1, 0)), ((0, -0.2), (0, -1)), ((0, 0.2), (0, 1))])
    return m


def bend():
    """Two places side by side. What is put on its lower edge stands 15 degrees off it."""
    m = Model('panel_bend')
    slab(m, 0.4, 0.2)
    for x in (-0.1, 0.1):
        cell(m, x, 0)
    sockets(m, [((-0.2, 0), (-1, 0)), ((0.2, 0), (1, 0))])
    # The wedge that closes the gap behind the fold: from the front edge, fanning out to the back.
    y, f, b = -0.1, -THICK / 2, THICK / 2
    out = THICK * sin(BEND)
    low = f + THICK * cos(BEND)
    for x0, x1, name in ((-0.199, -0.14, 'a_orange'), (-0.14, 0.14, 'a_steel'), (0.14, 0.199, 'a_orange')):
        ring = [V((0, y + 0.001, f + 0.001)), V((0, y + 0.001, b)), V((0, y - out + 0.0008, low))]
        k = m.slot(name)
        a, c = ([m.bm.verts.new(p + V((x, 0, 0))) for p in ring] for x in (x0, x1))
        for i in range(3):
            m.bm.faces.new((a[i], c[i], c[(i + 1) % 3], a[(i + 1) % 3])).material_index = k
        m.bm.faces.new(a).material_index = k
        m.bm.faces.new(c[::-1]).material_index = k
    return m


def screen():
    """Two by two, 5 cm deep. The picture itself is drawn by the game, see PanelScreen."""
    m = Model('screen')
    m.box((0, 0, 0.004), (0.392, 0.392, 0.036), 'a_dark', 0.006)
    m.box((0, 0, 0.0225), (0.33, 0.33, 0.005), 'a_steel')
    m.box((0, 0, -0.0155), (0.384, 0.384, 0.006), 'a_white', 0.004)
    m.box((0, 0.008, -0.019), (0.352, 0.344, 0.004), 'a_black', 0.002)
    m.box((0, 0.008, -0.0214), (0.34, 0.332, 0.001), 'a_screen')
    for x in (-0.184, 0.184):
        for y in (-0.184, 0.184):
            m.lathe([(0.004, 0.0), (0.004, 0.003)], 'a_steel', 10, at=V((x, y, -0.0205)))
    m.box((0.12, -0.179, -0.0192), (0.016, 0.005, 0.003), 'a_led')
    m.box((-0.12, -0.179, -0.0192), (0.05, 0.005, 0.003), 'a_orange')
    return m


# Where panels stand in front of the seat: the front of their lowest edge, and which way they rise.
# The same numbers are in Panels.RAIL.
FOOT = V((0, -0.041, -0.579))
RISE = V((0, S, -S))
FACE = V((0, S, S))


def seat():
    """The old seat without the two small screens on its arms, and with a bracket in their place."""
    bpy.ops.import_scene.gltf(filepath='../devices.glb')
    old = bpy.data.objects['seat']
    me = old.data
    m = Model('seat')
    slots = [m.slot(s.name.split('.')[0]) for s in me.materials]
    # Which faces hang together, by the place of their corners.
    root = {}

    def top(a):
        while root[a] != a:
            root[a] = root[root[a]]
            a = root[a]
        return a

    spot = lambda i: tuple(round(c, 4) for c in me.vertices[i].co)
    for p in me.polygons:
        keys = [spot(i) for i in p.vertices]
        for k in keys:
            root.setdefault(k, k)
        for k in keys[1:]:
            root[top(k)] = top(keys[0])
    game = lambda c: V((c.x, c.z, -c.y))  # Blender turned it upright on the way in
    span = {}
    for p in me.polygons:
        k = top(spot(p.vertices[0]))
        for i in p.vertices:
            c = game(me.vertices[i].co)
            lo, hi = span.get(k, (c, c))
            span[k] = (V(map(min, lo, c)), V(map(max, hi, c)))
    gone = {k for k, (lo, hi) in span.items() if lo.z < -0.43 and hi.y > 0.0 and hi.z < -0.4}
    print('left out', len(gone), 'pieces')
    made = {}
    for p in me.polygons:
        k = top(spot(p.vertices[0]))
        if k in gone:
            continue
        vs = []
        for i in p.vertices:
            key = (k, spot(i))
            if key not in made:
                made[key] = m.bm.verts.new(game(me.vertices[i].co))
            vs.append(made[key])
        try:
            f = m.bm.faces.new(vs)
        except ValueError:
            continue
        f.material_index = slots[p.material_index]
        f.smooth = p.use_smooth
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    bpy.data.orphans_purge(do_recursive=True)
    # The bracket: two arms from the clamps at the ends of the armrests to two bars behind the panel.
    at = lambda x, up, back: FOOT + RISE * up - FACE * (THICK + back) + V((x, 0, 0))
    turn = M((V((1, 0, 0)), RISE, V((1, 0, 0)).cross(RISE))).transposed()
    for up in (0.075, 0.325):
        m.tube([at(-0.5, up, 0.014), at(0.5, up, 0.014)], 0.0125, 'a_steel', 14)
        for s in (-1, 1):
            m.box(at(s * 0.5, up, 0.014), (0.02, 0.036, 0.036), 'a_dark', 0.004, turn)
            m.box(at(s * 0.25, up, 0.010), (0.06, 0.034, 0.026), 'a_orange', 0.003, turn)
    for s in (-1, 1):
        x = s * 0.4
        m.box(at(x, 0.2, 0.034), (0.05, 0.31, 0.014), 'a_white', 0.004, turn)
        m.box(at(x, 0.2, 0.046), (0.026, 0.24, 0.014), 'a_dark', 0.003, turn)
        m.box(at(x, 0.1, 0.056), (0.06, 0.06, 0.014), 'a_steel', 0.004, turn)
        m.tube([(x, -0.05, -0.43), (x, -0.05, -0.50), at(x, 0.02, 0.10), at(x, 0.1, 0.058)], 0.0165, 'a_steel', 14, bend=0.03)
        m.box((x, -0.05, -0.452), (0.062, 0.062, 0.022), 'a_dark', 0.004)
        # Its cable runs along inside.
        m.tube([(x - s * 0.03, -0.055, -0.43), (x - s * 0.03, -0.06, -0.52), at(x - s * 0.03, 0.04, 0.09), at(x - s * 0.03, 0.17, 0.052)], 0.005, 'a_orange', 8, bend=0.03)
    return m


made = seat()  # first, because it clears the scene
for m in (made, panel(), bend(), screen()):
    m.finish()
shapes.save(sys.argv[1])
