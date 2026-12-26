"""Makes models/factions.glb: the large engine and the paint gun.
Run with Blender's Python:  python factions.py ../factions.glb
Sizes in metres, in the game's axes: exhaust along +Z, the gun points along -Z."""
from shapes import *

# --- The large engine: 2.2 m across, 1.9 m long, on nine hard points -------------------------

e = Model("heavy")
BASE = -0.95
e.prism(octagon(1.10, 0.26), BASE, BASE + 0.07, "a_alu", 0.012)
e.prism(octagon(1.06, 0.25), BASE + 0.07, BASE + 0.15, "a_white", 0.02)
e.prism(octagon(0.70, 0.24), BASE + 0.15, BASE + 0.19, "a_dark", 0.01)
for x in (-0.72, 0, 0.72):  # a plate over each of the nine hard points
    for y in (-0.72, 0, 0.72):
        if x or y:
            e.prism(octagon(0.27, 0.09), BASE + 0.14, BASE + 0.168, "a_panel", 0.008, at=V((x, y, 0)))
            e.lathe([(0.085, BASE + 0.16), (0.085, BASE + 0.19), (0.07, BASE + 0.2)], "a_steel", 6, V((x, y, 0)))
            for k in range(4):
                a = pi / 4 + k * pi / 2
                e.lathe([(0.02, BASE + 0.16), (0.02, BASE + 0.182)], "a_steel", 6, V((x + 0.235 * cos(a), y + 0.235 * sin(a), 0)))
for k in range(4):  # cooling slots along the edges, and stripes on the corners
    t = spin(k * pi / 2)
    for i in range(9):
        e.box(t @ V((1.05, -0.32 + i * 0.08, BASE + 0.11)), (0.05, 0.035, 0.09), "a_black", 0, t)
    c = spin(pi / 4 + k * pi / 2)
    for i in range(3):
        e.box(c @ V((1.33, -0.09 + i * 0.09, BASE + 0.11)), (0.03, 0.04, 0.085), "a_orange", 0, c)
# Combustion chamber with its injector and flanges.
e.lathe([(0.30, BASE + 0.15), (0.36, BASE + 0.19), (0.36, BASE + 0.27), (0.30, BASE + 0.31)], "a_gun2", 40)
e.lathe([(0.29, -0.66), (0.33, -0.60), (0.33, -0.34), (0.30, -0.26), (0.225, -0.16), (0.20, -0.11)], "a_dark", 40)
for z in (-0.62, -0.5, -0.38):
    e.ring(0.335, 0.018, z, "a_steel", 40, 8)
for i in range(16):
    a = i * tau / 16
    e.lathe([(0.016, -0.70), (0.016, -0.665)], "a_steel", 6, V((0.32 * cos(a), 0.32 * sin(a), 0)))
# Bell: outside and inside, cooling tubes, hoops and rim.
bell = [(0.20, -0.11), (0.245, -0.05), (0.34, 0.05), (0.47, 0.18), (0.61, 0.34), (0.74, 0.52), (0.85, 0.70), (0.93, 0.86), (0.955, 0.93)]
e.lathe(bell, "a_gun2", 72, cap=False)
e.lathe([(r - 0.018, z) for r, z in bell][::-1], "a_bell_big", 72, cap=False)
for i in range(36):
    a = i * tau / 36
    e.tube([(r * cos(a) * 1.006, r * sin(a) * 1.006, z) for r, z in bell[1:-1]], 0.013, "a_steel" if i % 3 == 0 else "a_gun2", 6)
for r, z, w in ((0.375, 0.08, 0.026), (0.60, 0.33, 0.024), (0.795, 0.61, 0.024)):
    e.ring(r + 0.02, w, z, "a_alu", 72, 8)
e.ring(0.95, 0.03, 0.92, "a_alu", 96, 10)
e.lathe([(0.0005, -0.10), (0.15, -0.10)], "a_blue", 24, cap=False)
# Fuel manifold around the bell, fed by four pumps.
e.ring(0.47, 0.055, 0.12, "a_steel", 64, 12)
for k in range(4):
    t = spin(pi / 4 + k * pi / 2)
    e.lathe([(0.10, BASE + 0.14), (0.15, BASE + 0.20), (0.15, -0.60), (0.13, -0.57)], "a_dark", 24, t @ V((0.78, 0, 0)))
    e.ring(0.152, 0.014, -0.68, "a_orange", 28, 8, t @ V((0.78, 0, 0)))
    e.lathe([(0.12, -0.57), (0.17, -0.53), (0.17, -0.45), (0.10, -0.40), (0.07, -0.36)], "a_gun2", 24, t @ V((0.78, 0, 0)))
    for i in range(8):
        b = i * tau / 8
        e.lathe([(0.012, -0.46), (0.012, -0.435)], "a_steel", 6, t @ V((0.78, 0, 0)) + V((0.145 * cos(b), 0.145 * sin(b), 0)))
    e.tube([t @ V(p) for p in ((0.78, 0, -0.38), (0.78, 0, -0.06), (0.66, 0, 0.12), (0.48, 0, 0.12))], 0.05, "a_alu", 14, 0.14)
    e.tube([t @ V(p) for p in ((0.70, 0.12, -0.52), (0.52, 0.12, -0.52), (0.32, 0.03, -0.52))], 0.032, "a_copper", 10, 0.08)
    # Struts from the base to a collar on the chamber, and the rams that steer the bell.
    s = spin(k * pi / 2)
    for m in (-1, 1):
        e.tube([s @ V((0.92, 0.36 * m, BASE + 0.14)), s @ V((0.36, 0.10 * m, -0.22))], 0.028, "a_steel", 10)
        e.box(s @ V((0.90, 0.36 * m, BASE + 0.17)), (0.13, 0.11, 0.07), "a_alu", 0.01, s)
    e.tube([s @ V((0.86, 0, BASE + 0.18)), s @ V((0.74, 0, -0.30))], 0.045, "a_white", 14)
    e.tube([s @ V((0.74, 0, -0.30)), s @ V((0.62, 0, 0.16))], 0.024, "a_steel", 10)
    e.box(s @ V((0.55, 0, 0.20)), (0.14, 0.09, 0.07), "a_alu", 0.01, s)
e.ring(0.345, 0.04, -0.24, "a_alu", 48, 8)
e.finish()

# --- The paint gun. Its origin is the middle of the handle, like that of the other tools -------

g = Model("paintgun")
X = M.Rotation(pi / 2, 3, 'Y')  # outlines in (z, y) of the gun, pulled along x


def side(outline, half, material, bevel=0.003):
    # From (forward, up) to a prism along X.
    t = M(((0, 0, 1), (0, 1, 0), (-1, 0, 0)))
    g.prism(outline, -half, half, material, bevel, t)


side([(-0.014, -0.058), (0.012, -0.062), (0.022, 0.035), (-0.02, 0.035)], 0.0145, "a_rubber", 0.006)
side([(-0.017, -0.066), (0.014, -0.070), (0.013, -0.058), (-0.0155, -0.054)], 0.016, "a_orange", 0.003)
for i in range(5):
    side([(-0.0225 + i * 0.0004, -0.045 + i * 0.015), (0.0205, -0.045 + i * 0.015), (0.0205, -0.041 + i * 0.015), (-0.0225, -0.041 + i * 0.015)], 0.0158, "a_gun", 0.001)
side([(-0.045, 0.036), (0.13, 0.036), (0.15, 0.052), (0.15, 0.082), (0.135, 0.092), (-0.03, 0.092), (-0.052, 0.076)], 0.0185, "a_white", 0.005)
side([(-0.02, 0.046), (0.10, 0.046), (0.108, 0.056), (0.10, 0.064), (-0.02, 0.064), (-0.028, 0.056)], 0.0205, "a_panel", 0.002)
side([(0.108, 0.034), (0.140, 0.034), (0.155, 0.050), (0.155, 0.084), (0.140, 0.094), (0.108, 0.094)], 0.0205, "a_dark", 0.003)
F = M(((1, 0, 0), (0, 1, 0), (0, 0, -1)))
F = M.Rotation(pi, 3, 'Y')  # lathes that point forward, along -Z
at = V((0, 0.066, 0))
g.lathe([(0.016, 0.15), (0.016, 0.17), (0.013, 0.175), (0.013, 0.19)], "a_steel", 24, at, F)
g.lathe([(0.019, 0.186), (0.021, 0.19), (0.021, 0.205), (0.016, 0.216), (0.010, 0.219)], "a_orange", 24, at, F)
for k in range(2):  # the two horns of the air cap
    g.box((0.017 - 0.034 * k, 0.066, -0.219), (0.008, 0.012, 0.016), "a_gun2", 0.002)
g.lathe([(0.006, 0.216), (0.004, 0.226)], "a_steel", 12, at, F)
# Trigger and its guard.
side([(0.030, 0.036), (0.040, 0.036), (0.036, 0.012), (0.041, -0.008), (0.034, -0.008), (0.028, 0.012)], 0.005, "a_orange", 0.002)
g.tube([(0, 0.036, -0.066), (0, -0.018, -0.060), (0, -0.026, -0.044), (0, -0.026, -0.015)], 0.0035, "a_gun2", 8, 0.02)
# The paint: a bottle on top in the colour that is in it, see PaintGun.
U = M.Rotation(-pi / 2, 3, 'X')  # upright, from +Z to +Y
b = V((0, 0, -0.045))
g.lathe([(0.017, 0.090), (0.017, 0.100), (0.022, 0.104)], "a_gun2", 28, b, U)
g.lathe([(0.022, 0.104), (0.030, 0.112), (0.030, 0.158), (0.027, 0.164)], "a_paint", 32, b, U)
g.lathe([(0.0315, 0.160), (0.0325, 0.163), (0.0325, 0.175), (0.028, 0.180)], "a_dark", 32, b, U)
g.ring(0.0305, 0.0022, 0.118, "a_alu", 32, 6, b, U)
g.ring(0.0305, 0.0022, 0.152, "a_alu", 32, 6, b, U)
for k in range(3):
    a = k * tau / 3 + 0.5
    g.tube([(0.032 * cos(a), 0.115, -0.045 + 0.032 * sin(a)), (0.032 * cos(a), 0.162, -0.045 + 0.032 * sin(a))], 0.0022, "a_alu", 6)
# Air: a small cartridge below the barrel, a hose, a gauge and a lamp.
g.lathe([(0.004, 0.072), (0.011, 0.078), (0.011, 0.130), (0.007, 0.137)], "a_navy", 20, V((0, 0.022, 0)), F)
g.ring(0.0112, 0.0016, -0.086, "a_alu", 24, 6, V((0, 0.022, 0)))
g.ring(0.0112, 0.0016, -0.122, "a_alu", 24, 6, V((0, 0.022, 0)))
g.box((0, 0.030, -0.100), (0.010, 0.014, 0.05), "a_gun2", 0.002)
g.tube([(0.0, 0.078, 0.050), (0.0, 0.074, 0.072), (0.0, 0.03, 0.074), (0.0, -0.03, 0.052), (0.0, -0.058, 0.012)], 0.0045, "a_rubber", 10, 0.025)
g.lathe([(0.012, 0.0), (0.012, 0.006), (0.010, 0.0075)], "a_gun2", 24, V((0, 0.090, 0.022)), U)
g.lathe([(0.0095, 0.0076), (0.0001, 0.0078)], "a_screen", 24, V((0, 0.090, 0.022)), U, cap=False)
g.box((0, 0.0982, 0.020), (0.0012, 0.0006, 0.010), "a_ui", 0)
for m in (-1, 1):
    g.box((0.0205 * m, 0.055, -0.02), (0.002, 0.006, 0.016), "a_led", 0)
    for z in (-0.005, -0.09):
        g.lathe([(0.0035, 0.0), (0.0035, 0.0025)], "a_steel", 6, V((0.0185 * m, 0.079, z)), M.Rotation(pi / 2 * m, 3, 'Y'))
g.finish()

save(sys.argv[1])
