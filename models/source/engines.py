"""Makes models/engines.glb: the connector, the extra large engine, the cold gas thruster
and the small hard point it sits on.
Run with Blender's Python:  python engines.py ../engines.glb
Sizes in metres, in the game's axes: exhaust along +Z, the connector's open side is -Z."""
from shapes import *


def around(n, start=0.0):
    return [start + i * tau / n for i in range(n)]


def at(r, a, z=0.0):
    return V((r * cos(a), r * sin(a), z))


# --- The extra large engine: 4 m across, 3.4 m long, on up to 25 hard points ------------------

e = Model("huge")
B = -1.7
e.prism(octagon(2.0, 0.5), B, B + 0.10, "a_alu", 0.02)
e.prism(octagon(1.94, 0.48), B + 0.10, B + 0.24, "a_white", 0.03)
e.prism(octagon(1.50, 0.44), B + 0.24, B + 0.30, "a_dark", 0.015)
for ix in range(5):
    for iy in range(5):
        x, y = (ix - 2) * 0.72, (iy - 2) * 0.72
        if max(abs(ix - 2), abs(iy - 2)) < 2 or abs(ix - 2) + abs(iy - 2) == 4:
            continue
        p = V((x, y, 0))
        e.prism(octagon(0.27, 0.09), B + 0.23, B + 0.27, "a_panel", 0.01, at=p)
        e.lathe([(0.085, B + 0.26), (0.085, B + 0.30), (0.07, B + 0.31)], "a_steel", 6, p)
for k in range(4):
    t = spin(k * pi / 2)
    for i in range(17):  # cooling slots
        e.box(t @ V((1.93, -0.96 + i * 0.12, B + 0.17)), (0.05, 0.05, 0.10), "a_black", 0, t)
    c = spin(pi / 4 + k * pi / 2)
    for i in range(5):  # warning stripes on the corners
        e.box(c @ V((2.40, -0.24 + i * 0.12, B + 0.17)), (0.05, 0.055, 0.13), "a_orange", 0, c)
    for m in (-1, 1):  # handrails for whoever services it
        e.tube([t @ V(p) for p in ((1.70, 0.62 * m - 0.22, B + 0.23), (1.70, 0.62 * m - 0.22, B + 0.36), (1.70, 0.62 * m + 0.22, B + 0.36), (1.70, 0.62 * m + 0.22, B + 0.23))], 0.018, "a_orange", 8, 0.05)
# Injector dome and combustion chamber.
e.lathe([(0.62, B + 0.28), (0.72, B + 0.36), (0.72, B + 0.50), (0.60, B + 0.60)], "a_gun2", 56)
e.lathe([(0.56, B + 0.55), (0.62, B + 0.66), (0.62, B + 1.00), (0.56, B + 1.14), (0.44, B + 1.30), (0.40, B + 1.38)], "a_dark", 56)
for z in (0.64, 0.76, 0.88, 1.00):
    e.ring(0.63, 0.028, B + z, "a_steel", 56, 8)
for a in around(28):
    e.lathe([(0.026, B + 0.50), (0.026, B + 0.56)], "a_steel", 6, at(0.665, a))
# The bell: inside, outside with cooling tubes, hoops, and a long smooth skirt below them.
bell = [(0.40, -0.32), (0.47, -0.24), (0.62, -0.08), (0.82, 0.12), (1.04, 0.36), (1.24, 0.62), (1.41, 0.90), (1.55, 1.18), (1.66, 1.45), (1.72, 1.67)]
e.lathe(bell, "a_gun2", 96, cap=False)
e.lathe([(r - 0.03, z) for r, z in bell][::-1], "a_bell_huge", 96, cap=False)
for i, a in enumerate(around(56)):
    e.tube([at(r * 1.006, a, z) for r, z in bell[1:-2]], 0.022, "a_steel" if i % 4 == 0 else "a_gun2", 6)
for r, z, w in ((0.70, 0.0, 0.045), (1.04, 0.36, 0.042), (1.33, 0.76, 0.042), (1.55, 1.18, 0.05)):
    e.ring(r + 0.035, w, z, "a_alu", 96, 8)
e.ring(1.715, 0.05, 1.65, "a_alu", 120, 10)
e.ring(1.625, 0.022, 1.36, "a_orange", 96, 8)
e.lathe([(0.0005, -0.30), (0.33, -0.30)], "a_blue", 32, cap=False)
# Two manifolds, fed by four large pumps on the diagonals.
e.ring(0.80, 0.095, 0.04, "a_steel", 80, 14)
e.ring(0.76, 0.055, B + 0.74, "a_copper", 72, 12)
for k in range(4):
    t = spin(pi / 4 + k * pi / 2)
    c = t @ V((1.36, 0, 0))
    e.lathe([(0.20, B + 0.23), (0.27, B + 0.32), (0.27, B + 0.98), (0.23, B + 1.05)], "a_white", 36, c)
    for z in (0.40, 0.90):
        e.ring(0.272, 0.022, B + z, "a_orange", 40, 8, c)
    e.lathe([(0.21, B + 1.04), (0.32, B + 1.12), (0.32, B + 1.28), (0.19, B + 1.38), (0.12, B + 1.46)], "a_gun2", 36, c)
    for a in around(12):
        e.lathe([(0.02, B + 1.27), (0.02, B + 1.315)], "a_steel", 6, c + at(0.275, a))
    e.tube([t @ V(p) for p in ((1.36, 0, B + 1.42), (1.36, 0, -0.12), (1.12, 0, 0.04), (0.82, 0, 0.04))], 0.085, "a_alu", 16, 0.2)
    e.tube([t @ V(p) for p in ((1.22, 0.20, B + 0.80), (0.98, 0.20, B + 0.74), (0.72, 0.06, B + 0.74))], 0.05, "a_copper", 12, 0.12)
    e.tube([t @ V(p) for p in ((1.42, -0.24, B + 0.26), (1.42, -0.34, B + 0.60), (1.18, -0.36, B + 1.18), (0.86, -0.20, -0.02))], 0.032, "a_rubber", 10, 0.18)
    # Struts to a collar on the throat, and a pair of rams that steer the bell.
    s = spin(k * pi / 2)
    for m in (-1, 1):
        e.tube([s @ V((1.66, 0.62 * m, B + 0.26)), s @ V((0.62, 0.17 * m, -0.44))], 0.05, "a_steel", 12)
        e.box(s @ V((1.62, 0.61 * m, B + 0.30)), (0.22, 0.18, 0.13), "a_alu", 0.015, s)
        e.tube([s @ V((1.50, 0.22 * m, B + 0.30)), s @ V((1.34, 0.17 * m, -0.52))], 0.075, "a_white", 18)
        e.tube([s @ V((1.34, 0.17 * m, -0.52)), s @ V((1.12, 0.10 * m, 0.30))], 0.04, "a_steel", 12)
    e.box(s @ V((1.03, 0, 0.36)), (0.20, 0.34, 0.12), "a_alu", 0.015, s)
    e.box(s @ V((1.52, 0, B + 0.29)), (0.24, 0.56, 0.12), "a_panel", 0.015, s)
    e.box(s @ V((1.655, 0, B + 0.30)), (0.02, 0.16, 0.05), "a_led", 0, s)
e.ring(0.62, 0.065, -0.44, "a_alu", 64, 10)
e.finish()

# --- The connector: 1 m across, 0.5 m deep. Two of them meet face to face at z = -0.25 ---------

d = Model("dock")
F = M.Rotation(pi, 3, 'Y')  # what points forward, along -Z, is drawn with positive numbers
FL = 0.25
d.prism(octagon(0.36, 0.09), 0.17, 0.25, "a_alu", 0.012)  # the foot that locks onto a hard point
d.prism(octagon(0.50, 0.14), 0.04, 0.18, "a_white", 0.02)
d.lathe([(0.455, -0.06), (0.455, 0.12), (0.44, 0.145)], "a_panel", 64, turn=F)
for a in around(16, pi / 16):  # shock absorbers around the drum
    d.tube([at(0.468, a, -0.12), at(0.468, a, 0.05)], 0.014, "a_steel", 8)
# The ring that meets the other one, with a dark seal in it.
d.lathe([(0.47, 0.13), (0.49, 0.15), (0.49, FL - 0.02), (0.475, FL - 0.002), (0.435, FL - 0.002)], "a_alu", 72, turn=F, cap=False)
d.lathe([(0.435, FL - 0.002), (0.43, FL + 0.004), (0.405, FL + 0.004), (0.40, FL - 0.002)], "a_rubber", 72, turn=F, cap=False)
d.lathe([(0.40, FL - 0.002), (0.375, FL - 0.002), (0.365, FL - 0.02), (0.365, 0.11)], "a_alu", 72, turn=F, cap=False)
d.lathe([(0.366, 0.11), (0.0005, 0.11)], "a_dark", 64, turn=F, cap=False)
# The hatch that cargo and propellant go through.
d.lathe([(0.225, 0.10), (0.225, 0.145), (0.205, 0.16), (0.0005, 0.16)], "a_white", 48, turn=F, cap=False)
d.ring(0.150, 0.010, -0.16, "a_orange", 48, 8)
d.lathe([(0.07, 0.155), (0.07, 0.175), (0.055, 0.185), (0.0005, 0.185)], "a_gun2", 32, turn=F, cap=False)
for a in around(4, pi / 4):
    t = spin(a)
    d.box(t @ V((0.185, 0, -0.165)), (0.05, 0.022, 0.014), "a_steel", 0.003, t)
for a in (0, pi):  # two sockets beside the hatch, for power and propellant
    d.lathe([(0.042, 0.10), (0.042, 0.15), (0.034, 0.155)], "a_copper", 24, at(0.295, a), F)
    d.lathe([(0.028, 0.15), (0.028, 0.16)], "a_black", 24, at(0.295, a), F)
# Petals that lead the other ring in. Turned over, those of the other one fall between them.
for a in around(4, pi / 8):
    t = spin(a)
    rows = []
    for z, r, w in ((-0.12, 0.352, 0.105), (-0.24, 0.352, 0.095), (-0.31, 0.335, 0.065), (-0.345, 0.312, 0.035)):
        half = w
        rows.append([t @ V((r * cos(q / r), r * sin(q / r), z)) for q in (-half, -half / 2, 0, half / 2, half)] +
                    [t @ V(((r - 0.022) * cos(q / r), (r - 0.022) * sin(q / r), z)) for q in (half, half / 2, 0, -half / 2, -half)])
    d.faces([r[::-1] for r in rows], "a_orange", cap=True)
# Hooks between the petals, and the lamps that say how it is doing.
for a in around(8, pi / 4):
    t = spin(a)
    d.box(t @ V((0.478, 0, -0.185)), (0.05, 0.075, 0.07), "a_gun2", 0.008, t)
for a in around(16, pi / 16):
    t = spin(a)
    d.box(t @ V((0.4895, 0, -0.195)), (0.012, 0.07, 0.024), "a_led", 0, t)
for a in around(4):
    t = spin(a)
    d.box(t @ V((0.500, 0, 0.11)), (0.012, 0.20, 0.03), "a_led", 0, t)
    c = spin(a + pi / 4)
    for i in range(3):
        d.box(c @ V((0.607, -0.05 + i * 0.05, 0.11)), (0.014, 0.024, 0.10), "a_orange", 0, c)
d.finish()

# --- The cold gas thruster: 0.2 m across, 0.26 m long ----------------------------------------

c = Model("cold")
Z = -0.13
c.prism(octagon(0.095, 0.022), Z, Z + 0.022, "a_alu", 0.004)
c.prism(octagon(0.082, 0.020), Z + 0.022, Z + 0.085, "a_white", 0.007)
c.lathe([(0.052, Z + 0.083), (0.052, Z + 0.108), (0.040, Z + 0.118), (0.026, Z + 0.126)], "a_gun2", 28)
c.ring(0.053, 0.0045, Z + 0.098, "a_blue", 36, 8)
cone = [(0.020, Z + 0.120), (0.026, Z + 0.132), (0.040, Z + 0.160), (0.056, Z + 0.196), (0.069, Z + 0.232), (0.075, Z + 0.254)]
c.lathe(cone, "a_steel", 40, cap=False)
c.lathe([(r - 0.005, z) for r, z in cone][::-1], "a_dark", 40, cap=False)
c.lathe([(0.0005, Z + 0.128), (0.016, Z + 0.128)], "a_black", 20, cap=False)
c.ring(0.0735, 0.0045, Z + 0.254, "a_alu", 40, 8)
c.ring(0.049, 0.004, Z + 0.180, "a_alu", 36, 8)
for k in range(4):
    t = spin(k * pi / 2)
    c.box(t @ V((0.083, 0, Z + 0.054)), (0.006, 0.055, 0.034), "a_navy" if k % 2 else "a_panel", 0.0015, t)
    q = spin(pi / 4 + k * pi / 2)
    c.lathe([(0.007, Z + 0.080), (0.007, Z + 0.090)], "a_steel", 6, q @ V((0.088, 0, 0)))
    c.tube([q @ V((0.062, 0, Z + 0.082)), q @ V((0.062, 0, Z + 0.125)), q @ V((0.036, 0, Z + 0.140))], 0.0055, "a_copper", 8, 0.012)
c.finish()

# --- The pipe hard point: 0.2 m across, 0.1 m high, one port on its side --------------------

h = Model("nozzle_point")
h.prism(octagon(0.10, 0.022), 0.018, 0.05, "a_alu", 0.004)
h.prism(octagon(0.088, 0.020), -0.030, 0.018, "a_white", 0.004)
h.prism(octagon(0.092, 0.020), -0.05, -0.030, "a_gun2", 0.004)
h.lathe([(0.030, 0.045), (0.030, 0.0515), (0.022, 0.0525), (0.0005, 0.0525)], "a_copper", 24, turn=F, cap=False)
h.lathe([(0.014, 0.0528), (0.0005, 0.0528)], "a_black", 20, turn=F, cap=False)
for k in range(4):
    q = spin(pi / 4 + k * pi / 2)
    h.lathe([(0.010, 0.048), (0.010, 0.054)], "a_steel", 6, q @ V((0.092, 0, 0)), F)
    t = spin(k * pi / 2)
    if k:
        h.box(t @ V((0.089, 0, -0.006)), (0.006, 0.07, 0.022), "a_blue" if k == 2 else "a_panel", 0.001, t)
P = M.Rotation(pi / 2, 3, 'Y')  # the port looks along +X
h.lathe([(0.046, 0.084), (0.046, 0.094), (0.042, 0.098)], "a_alu", 28, turn=P)
h.lathe([(0.038, 0.096), (0.038, 0.106), (0.026, 0.108), (0.026, 0.098)], "a_orange", 28, turn=P, cap=False)
h.lathe([(0.027, 0.099), (0.0005, 0.099)], "a_black", 24, turn=P, cap=False)
h.finish()

save(sys.argv[1])
