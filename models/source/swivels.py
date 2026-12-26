"""Makes models/swivels.glb: the swivel autocannon, railgun and laser.
Run with Blender's Python, with defense.py beside it:  python swivels.py ../devices.glb ../swivels.glb
The guns are the fixed ones out of devices.glb without the plate they lock on with. Each stands on a
ball joint instead. `<type>` is what stands still, in the axes of its part (+Z leads into the hull);
`<type>_gun` is what turns, with the ball in its origin and the barrel along -Z. See Swivel in the game."""
import sys
from math import pi
from os.path import dirname, join

source = open(join(dirname(__file__), "defense.py")).read()
exec(source[:source.index("# --- PDC: what stands still")])  # its tools: Model, bolts, port and so on

HALF = {"cannon": 1.15, "railgun": 1.15, "laser": 1.1}  # half the length of the part
BALL = 0.32  # from the plate to the middle of the ball
NECK = 0.27  # from there to the back of the gun: room to turn 35 degrees
PLATE = {"cannon": 0.83, "railgun": 0.83, "laser": 0.735}  # along the fixed gun; what is wholly behind this is its plate

bpy.ops.import_scene.gltf(filepath=sys.argv[1])
fixed = {o.name: o for o in bpy.data.objects if o.name in HALF}
for old in list(bpy.data.materials):  # or the new ones get a number behind their name
    old.name = "old_" + old.name
raw = M(((1, 0, 0), (0, 0, 1), (0, -1, 0)))  # the importer turned them upright


def split(ob):
    """[plate, gun], as lists of (points, faces): faces are (corners, material, smooth)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.transform(raw.to_4x4() @ ob.matrix_world)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    seen, plate = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        piece, todo = {v}, [v]
        while todo:
            for e in todo.pop().link_edges:
                for w in e.verts:
                    if w not in piece:
                        piece.add(w)
                        todo.append(w)
        seen |= piece
        if min(p.co.z for p in piece) > PLATE[ob.name]:
            plate += piece
    rest = bm.copy()
    bm.verts.index_update()
    rest.verts.ensure_lookup_table()
    index = {v.index for v in plate}
    bmesh.ops.delete(rest, geom=[v for v in rest.verts if v.index in index], context='VERTS')
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.index not in index], context='VERTS')
    return bm, rest


def add(model, bm, ob, shift):
    slots = [model.slot(m.name.removeprefix("old_")) for m in ob.data.materials]
    new = {v: model.bm.verts.new(v.co + shift) for v in bm.verts}
    for f in bm.faces:
        g = model.bm.faces.new([new[v] for v in f.verts])
        g.material_index = slots[f.material_index]
        g.smooth = True


for name, half in HALF.items():
    ob = fixed[name]
    plate, gun = split(ob)
    old = max(v.co.z for v in plate.verts)
    top = max(v.co.z for v in gun.verts)
    b = Model(name + "_swivel")
    add(b, plate, ob, V((0, 0, half + 0.03 - old)))
    at = V((0, 0, half - BALL))  # the middle of the ball
    # The socket: a cup around the back of the ball, with a ring that holds it in.
    b.lathe([(0.215, 0.06), (0.215, 0.15), (0.20, 0.17), (0.15, 0.24), (0.15, 0.27)], "a_white", 48, at)
    b.lathe([(0.186, -0.035), (0.205, -0.03), (0.222, 0.0), (0.222, 0.065)], "a_dark", 48, at)
    b.ring(0.205, 0.012, -0.02, "a_steel", 56, 8, at)
    b.ring(0.222, 0.010, 0.066, "a_orange", 56, 8, at)
    for k in range(4):  # the motors that push the ball
        t = spin(pi / 4 + k * pi / 2)
        b.box(at + t @ V((0.215, 0, 0.09)), (0.06, 0.09, 0.13), "a_gun2", 0.012, t)
        b.box(at + t @ V((0.247, 0, 0.09)), (0.006, 0.05, 0.07), "a_orange", 0.002, t)
    b.finish()

    g = Model(name + "_swivel_gun")
    add(g, gun, ob, V((0, 0, -NECK - top)))
    profile = []
    for i in range(17):  # the ball, open where the neck goes in
        a = pi * i / 17 - pi / 2 + 0.02
        profile.append((max(0.186 * cos(a), 0.0005), 0.186 * sin(a)))
    g.lathe(profile, "a_steel", 40, turn=F, cap=False)
    g.lathe([(0.125, 0.13), (0.125, 0.165), (0.10, 0.18), (0.10, NECK + 0.02)], "a_gun2", 36, turn=F)
    g.ring(0.104, 0.012, -0.20, "a_rubber", 36, 8)
    g.ring(0.104, 0.012, -0.225, "a_rubber", 36, 8)
    g.ring(0.104, 0.012, -0.25, "a_rubber", 36, 8)
    print(name, "mouth at", round(max(-v.co.z for v in g.bm.verts), 3))
    g.finish()

for o in list(bpy.data.objects):
    if "_swivel" not in o.name:
        bpy.data.objects.remove(o)
bpy.ops.export_scene.gltf(filepath=sys.argv[2], export_format='GLB', export_yup=False, export_apply=True, export_texcoords=False, export_materials='EXPORT')
