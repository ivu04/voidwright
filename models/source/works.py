"""works.py <models folder>: the refinery and the crafting table of a station, and the components they make.
Axes as in outpost.py: X along the front, Y to the back, Z up; metres. A module is 2.6 m wide, its origin in the
middle of its front edge on the floor. Its couplings are at the same height on both sides, so any two fit together.
Writes works.glb (the modules and what moves on them) and components.glb."""
import sys, math, random, bpy
import export
from outpost import *
from kit import Model
from storage import Paint, named

W = 2.6; D = 1.55; PORT = (.95, 1.55) # the couplings: from the front, height

def frame(m, A):
    """What all modules share: the plinth, the back wall and the couplings to the next one."""
    m.box((W,D,.16),(0,D/2,.08),A.dark,.03); hazard(m,(-W/2+.04,-.002,.085),(W/2-.04,-.002,.085),.11,A,(0,-1,0),.1)
    for s in (-1,1):
        m.box((.1,D-.1,.12),(s*(W/2-.06),D/2,2.52),A.yellow,.02)
        for y in (.12,D-.1): m.box((.1,.1,2.4),(s*(W/2-.06),y,1.3),A.yellow,.02)
        y,z = PORT # reaches just past the edge, into the one beside it
        m.rod(.2,.12,(s*(W/2-.03),y,z),A.steel,(0,0,90),28); m.ring(.2,.03,(s*(W/2-.0),y,z),A.chrome,(0,0,90),28,8)
        for k in range(8): a = k*math.tau/8; m.bolt((s*(W/2+.02),y+.16*math.cos(a),z+.16*math.sin(a)),A.chrome,.016,(s,0,0),.012)
        m.rod(.13,.3,(s*(W/2-.14),y,z),A.copper,(0,0,90),24)
    m.box((W-.2,.08,2.3),(0,D-.08,1.31),A.armor2,.02)

def panel(m, A, x, y, z, words, w=.62, h=.42):
    """A tilted screen."""
    m.box((w+.1,.07,h+.1),(x,y,z),A.dark,.02,(-14,0,0)); m.box((w,.012,h),(x,y-.0456,z-.0114),A.screen,0,(-14,0,0))
    R = Euler((math.radians(-14),0,0)).to_matrix()
    def on(px,pz,d=.066): v = R@Vector((px,-d,pz)); return (x+v.x,y+v.y,z+v.z)
    m.text(words,h*.2,on(0,h*.32),A.green,(76,0,0))
    for k in range(4): m.box((w*(.3+.14*((k*7)%5)),.004,h*.05),on(-w*.08,h*(.1-.13*k)),A.green if k != 2 else A.cyan,0,(-14,0,0))

def sign(m, A, words, w):
    m.box((w,.07,.26),(0,.06,2.5),A.dark,.02); m.box((w-.06,.01,.2),(0,.022,2.5),A.black,0); m.text(words,.13,(0,.006,2.5),A.green,(90,0,0))

def refinery(A):
    m = Model('refinery'); frame(m,A)
    # the furnace: a lying drum with a hot window
    m.rod(.56,1.35,(-.38,.82,1.0),A.steel,(0,0,90),40)
    for x in (-1.0,-.68,-.08,.24): m.ring(.56,.035,(x,.82,1.0),A.dark,(0,0,90),40,8)
    for x in (-.9,.14): m.box((.16,1.0,.42),(x,.8,.33),A.dark,.03)
    m.rod(.34,.16,(-.38,.24,1.0),A.dark,(0,0,0),32); m.ring(.3,.045,(-.38,.17,1.0),A.yellow,(0,0,0),32,8); m.rod(.25,.05,(-.38,.17,1.0),A.black,(0,0,0),28)
    for k in range(3): m.box((.5,.03,.03),(-.38,.135,1.0),A.dark,.005,(0,60*k,0))
    for k in range(8): a = k*math.tau/8+.2; m.bolt((-.38+.3*math.cos(a),.12,1.0+.3*math.sin(a)),A.chrome,.022,(0,-1,0),.012)
    # the hopper the ore falls in from
    a = [(-.52,-.45),(.52,-.45),(.52,.45),(-.52,.45)]; b = [(-.17,-.17),(.17,-.17),(.17,.17),(-.17,.17)]
    m.loft(b,a,.5,(-.38,.82,1.93),A.yellow,.02,(90,0,0)); m.box((1.12,.98,.1),(-.38,.82,2.2),A.dark,.03); m.box((.92,.78,.02),(-.38,.82,2.252),A.black,0)
    d = random.Random(3)
    for k in range(16): m.box((d.uniform(.12,.24),)*3,(-.38+d.uniform(-.34,.34),.82+d.uniform(-.26,.26),2.24+d.uniform(-.02,.05)),d.choice((A.brick,A.grey,A.steel,A.shed)),.03,(d.uniform(0,90),d.uniform(0,90),d.uniform(0,90)),1)
    # pipes from the couplings, and to the parts press on the right
    y,z = PORT; m.pipe([(-1.2,y,z),(-1.08,y,z),(-1.08,y+.3,z),(-1.08,y+.3,.7),(-.95,y+.3,.7)],.055,A.copper,.08,10)
    m.pipe([(1.2,y,z),(1.02,y,z),(1.02,1.25,z),(1.02,1.25,2.1),(.3,1.25,2.1),(.3,1.25,1.4)],.055,A.copper,.1,10)
    m.pipe([(1.2,y+.1,z-.08),(.95,y+.1,z-.08),(.95,1.33,z-.08),(.95,1.33,1.9),(.2,1.33,1.9)],.035,A.brick,.08,8)
    m.rod(.13,.95,(.42,1.22,2.0),A.dark,(90,0,0),20); m.ring(.13,.02,(.42,1.22,2.46),A.steel,(90,0,0),20,6)
    # press and tray
    m.box((.82,1.0,.85),(.76,.75,.58),A.armor,.04); m.box((.66,.06,.5),(.76,.235,.52),A.black,.02); m.box((.7,.36,.05),(.76,.11,.29),A.steel,.012)
    for s in (-1,1): m.box((.04,.34,.14),(.76+s*.35,.1,.34),A.steel,.01)
    for k,(x,yy,s) in enumerate(((.55,.1,.13),(.74,.13,.15),(.95,.08,.12))): m.box((s,s,s*.6),(x,yy,.315+s*.3),(A.chrome,A.copper,A.plate)[k],.012,(0,0,20*k))
    m.box((.7,.7,.32),(.76,.72,1.16),A.steel,.04); m.rod(.1,.4,(.62,.85,1.45),A.chrome,(90,0,0),20); m.rod(.1,.4,(.92,.85,1.45),A.chrome,(90,0,0),20)
    panel(m,A,.76,.3,1.32,'REFINERY'); sign(m,A,'REFINERY',1.5)
    return m

def crafter(A):
    m = Model('crafter'); frame(m,A)
    m.box((2.3,1.1,.09),(0,.72,.94),A.steel,.02); m.box((2.2,1.0,.03),(0,.72,.995),A.dark,.005) # the table top
    for x in (-1.0,1.0): m.box((.14,1.0,.75),(x,.74,.53),A.armor2,.02)
    # drawers with components on the left, a tool chest on the right
    for i in range(2):
        for j in range(3): m.box((.42,.05,.2),(-.68+.46*i,.24,.32+.23*j),A.teal if (i+j)%2 else A.grey,.015); m.box((.16,.03,.03),(-.68+.46*i,.2,.36+.23*j),A.chrome,.005); m.box((.1,.01,.05),(-.68+.46*i,.213,.28+.23*j),A.white,0)
    m.box((.95,.9,.72),(-.45,.72,.53),A.dark,.02); m.box((.78,.9,.72),(.5,.72,.53),A.brick,.03)
    for j in range(4): m.box((.68,.03,.02),(.5,.26,.3+.16*j),A.black,.004); m.box((.3,.04,.025),(.5,.24,.36+.16*j if j < 3 else .82),A.chrome,.005)
    # back board with lamps and tools
    for z in (1.3,1.75): m.box((2.1,.05,.05),(0,D-.16,z),A.steel,.01)
    for x,l,c in ((-.95,.34,A.yellow),(-.8,.26,A.chrome),(-.66,.3,A.brick),(-.5,.22,A.chrome)): m.box((.045,.03,l),(x,D-.2,1.72-l/2),c,.008); m.box((.1,.06,.06),(x,D-.2,1.7),A.steel,.01)
    # rails for the head, see craft_head
    for y in (.5,1.05): m.box((2.3,.07,.09),(-.0,y,2.3),A.steel,.01); m.rod(.018,2.2,(0,y,2.24),A.chrome,(0,0,90),10)
    m.box((1.7,.1,.05),(0,.78,2.42),A.dark,.01); m.box((1.6,.07,.02),(0,.78,2.392),A.lamp,0)
    # the bed where things take shape, a vice, boxes
    m.box((.95,.7,.05),(-.25,.72,1.035),A.armor,.01); hazard(m,(-.72,.368,1.035),(.22,.368,1.035),.04,A,(0,-1,0),.05)
    for x in (-.7,.2):
        for y in (.4,1.04): m.rod(.025,.05,(x,y,1.08),A.cyan,(90,0,0),10)
    m.box((.2,.26,.12),(.42,.42,1.07),A.dark,.02); [m.box((.2,.05,.13),(.42,.34+.13*k,1.18),A.steel,.01) for k in (0,1)]; m.rod(.014,.24,(.42,.24,1.16),A.chrome,(0,0,0),10)
    m.box((.34,.3,.2),(.95,1.05,1.11),A.yellow,.02); m.box((.28,.24,.02),(.95,1.05,1.212),A.black,0); [m.rod(.03,.16,(.87+.08*k,1.05,1.22),A.copper,(90,0,0),12) for k in range(3)]
    y,z = PORT; m.pipe([(-1.2,y,z),(-1.05,y,z),(-1.05,1.33,z),(-1.05,1.33,1.02)],.05,A.copper,.08,10); m.pipe([(1.2,y,z),(1.1,y,z),(1.1,1.33,z),(1.1,1.33,1.02)],.05,A.copper,.08,10)
    panel(m,A,.88,.42,1.36,'CRAFTING',.5,.38); m.box((.07,.07,.28),(.88,.5,1.12),A.dark,.01); sign(m,A,'CRAFTING',1.5)
    return m

def craft_head(A):
    """Slides along the rails. Its origin is over the middle of the bed, on the table top."""
    m = Model('craft_head'); m.box((.3,.75,.09),(0,.05,1.24),A.yellow,.02); m.box((.22,.26,.22),(0,0,1.13),A.dark,.03)
    m.rod(.06,.42,(0,0,.86),A.chrome,(90,0,0),20); m.rod(.085,.16,(0,0,.62),A.steel,(90,0,0),24); m.rod(.04,.14,(0,0,.49),A.copper,(90,0,0),16,r2=.015)
    m.pipe([(.08,.1,1.12),(.2,.1,1.0),(.12,.0,.66)],.018,A.black,.1,8); m.box((.02,.12,.05),(-.115,0,1.13),A.green,0); return m

def fire(A):
    """What is seen through the furnace window while it works. Same origin as the refinery."""
    m = Model('refinery_fire'); m.rod(.23,.07,(-.38,.17,1.0),light('o_fire',(1,.25,.04),3),(0,0,0),28); return m

def status(A):
    m = Model('status'); m.rod(.045,.09,(0,0,.045),A.green,(90,0,0),16); return m

# --- components ---------------------------------------------------------------------------
def components(P):
    out = []; T = math.tau
    def new(name): m = Model('comp_'+name); out.append(m); return m
    m = new('steel'); [m.box((.34,.24,.022),(.012*k,.01*k,-.04+.034*k),P.alu if k%2 else P.steel,.004,(0,0,5*k-6)) for k in range(4)]
    m = new('girder')
    for z in (-.055,.055): m.box((.42,.11,.02),(0,0,z),P.orange,.004)
    m.box((.42,.02,.1),(0,0,0),P.orange,.002); [m.rod(.022,.024,(x,0,0),P.dark,(0,0,0),14) for x in (-.14,-.05,.05,.14)]
    m = new('bolts')
    for k,(x,y,a) in enumerate(((-.09,0,0),(.0,.02,70),(.09,-.01,150))):
        r = math.radians(a); m.rod(.018,.15,(x,y,.02*k),P.steel,(0,0,a),14); m.rod(.036,.028,(x+.08*math.sin(r),y-.08*math.cos(r),.02*k),P.steel,(0,0,a),6,edge=.002)
    [m.ring(.03,.013,(x,-.09,.0),P.gold if x > 0 else P.steel,(70,0,0),6,6) for x in (-.05,.06)]
    m = new('tube')
    for x,z in ((-.05,0),(.05,0),(0,.085)): m.lathe([(.032,-.2),(.046,-.2),(.046,.2),(.032,.2),(.032,-.2)],(x,0,z),P.alu,(0,0,90 if 0 else 0),24)
    m.box((.21,.03,.012),(0,-.1,-.05),P.strap,.002); m.box((.21,.03,.012),(0,.1,-.05),P.strap,.002)
    m = new('wire'); [m.ring(.1,.019,(0,0,-.05+.033*k),P.copper,(90,0,0),32,8) for k in range(4)]; [m.box((.03,.3,.012),(0,0,z),P.black,.002) for z in (-.08,.08)]; m.rod(.055,.18,(0,0,0),P.black,(90,0,0),20)
    m = new('coil'); m.rod(.04,.3,(0,0,0),P.dark,(0,0,90),20); [m.ring(.07,.017,(-.1+.029*k,0,0),P.copper,(0,0,90),28,8) for k in range(8)]; [m.box((.02,.2,.2),(s*.13,0,0),P.navy,.01) for s in (-1,1)]
    m = new('bearing'); m.lathe([(.1,-.035),(.14,-.035),(.14,.035),(.1,.035),(.1,-.035)],(0,0,0),P.steel,(90,0,0),36); m.lathe([(.045,-.035),(.075,-.035),(.075,.035),(.045,.035),(.045,-.035)],(0,0,0),P.alu,(90,0,0),30)
    [m.ball(.019,(.0875*math.cos(k*T/10),.0875*math.sin(k*T/10),0),P.gold,seg=12) for k in range(10)]
    m = new('motor'); m.rod(.09,.2,(0,0,0),P.panel,(0,0,90),32); [m.box((.18,.012,.025),(0,.093*math.cos(k*T/10),.093*math.sin(k*T/10)),P.dark,.002,(math.degrees(k*T/10)+0,0,0)) for k in range(10)]
    m.rod(.095,.03,(.11,0,0),P.orange,(0,0,90),32); m.rod(.018,.1,(.17,0,0),P.steel,(0,0,90),14); m.box((.09,.05,.06),(-.02,-.02,.11),P.black,.01); m.rod(.075,.03,(-.11,0,0),P.dark,(0,0,90),28)
    m = new('circuit'); green = P.green; m.box((.3,.22,.012),(0,0,0),P.navy,.003); m.box((.09,.09,.02),(-.05,.01,.014),P.black,.003); [m.box((.05,.03,.014),(.08,-.06+.05*k,.012),P.black,.002) for k in range(3)]
    [m.box((.012,.03,.006),(-.12+.024*k,-.1,.006),P.gold,0) for k in range(11)]; [m.rod(.012,.03,(-.12+.03*k,.085,.02),P.alu,(90,0,0),12) for k in range(4)]; m.box((.012,.012,.012),(.12,.085,.012),P.green,0)
    m = new('computer'); m.box((.3,.22,.12),(0,0,0),P.dark,.012); m.box((.2,.01,.075),(-.03,-.112,.005),P.screen,.002); [m.box((.1+.02*(k%2),.004,.008),(-.06,-.119,.028-.02*k),P.ui,0) for k in range(3)]
    [m.box((.02,.006,.02),(.115,-.113,.03-.035*k),P.led if k else P.orange,.002) for k in range(3)]; [m.box((.2,.012,.02),(0,-.07+.035*k,.066),P.alu,.002) for k in range(5)]
    m = new('sensor'); m.rod(.03,.1,(0,0,-.09),P.steel,(90,0,0),16); m.box((.12,.12,.03),(0,0,-.14),P.dark,.008); m.rod(.075,.14,(0,0,0),P.white,(12,0,0),28); m.rod(.06,.02,(0,-.075,.016),P.black,(12,0,0),28); m.rod(.04,.02,(0,-.084,.018),P.blue,(12,0,0),24); m.pipe([(0,.06,.0),(0,.12,.0),(0,.12,-.12)],.01,P.orange,.03)
    m = new('pane'); [m.box((.34,.012,.26),(0,.03*k,0),P.ui2,.004) for k in (0,)]; [m.box((.36,.03,.02),(0,0,z),P.alu,.003) for z in (-.135,.135)]; [m.box((.02,.03,.28),(x,0,0),P.alu,.003) for x in (-.175,.175)]; [m.box((.012,.014,.22),(x,-.002,0),P.ui,0,(0,28,0)) for x in (-.05,-.015)]
    m = new('cell'); [m.rod(.045,.22,(x,0,0),P.yellow,(90,0,0),24) for x in (-.095,0,.095)]; [m.rod(.046,.03,(x,0,.07),P.black,(90,0,0),24) for x in (-.095,0,.095)]; [m.rod(.018,.025,(x,0,.12),P.steel,(90,0,0),14) for x in (-.095,0,.095)]; m.box((.31,.1,.03),(0,0,-.1),P.dark,.008); m.box((.21,.012,.008),(0,0,.135),P.copper,.001)
    m = new('heat'); m.rod(.05,.26,(0,0,0),P.green,(90,0,0),28); [m.rod(.08,.035,(0,0,z),P.dark,(90,0,0),28) for z in (-.14,.14)]; [m.rod(.009,.28,(.066*math.cos(k*T/6),.066*math.sin(k*T/6),0),P.steel,(90,0,0),10) for k in range(6)]; m.ring(.03,.008,(0,0,.18),P.steel,(0,0,0),18,6)
    m = new('coolant'); m.rod(.08,.24,(0,0,-.02),P.white,(90,0,0),30); m.rod(.0815,.07,(0,0,-.02),P.blue,(90,0,0),30); m.rod(.03,.05,(0,0,.12),P.steel,(90,0,0),18); m.ring(.045,.01,(0,0,.155),P.red,(90,0,0),20,6); m.box((.09,.012,.012),(0,0,.155),P.red,.003)
    m = new('nozzle'); m.lathe([(.045,-.1),(.04,-.06),(.06,-.0),(.1,.08),(.13,.15),(.122,.15),(.09,.08),(.05,.0),(.03,-.06),(.03,-.1),(.045,-.1)],(0,0,0),P.gun2,(0,0,60),36); m.ring(.05,.013,(.082,.047,0),P.copper,(0,0,60),24,8); m.ring(.125,.008,(-.125,-.072,0),P.steel,(0,0,60),36,6)
    m = new('armor'); m.prism([(-.17,-.13),(.17,-.13),(.17,.07),(.11,.13),(-.17,.13)],.05,(0,0,0),P.gun2,.012); m.prism([(-.13,-.09),(.13,-.09),(.13,.05),(.09,.09),(-.13,.09)],.03,(0,-.035,0),P.grey,.008); [m.bolt((x,-.03,z),P.steel,.014,(0,-1,0),.01) for x,z in ((-.15,-.11),(.15,-.11),(-.15,.11),(.09,.112))]
    m = new('lens'); m.lathe([(.1,-.04),(.13,-.04),(.13,.04),(.1,.04),(.1,-.04)],(0,0,0),P.gold,(0,0,25),40); m.ball(.105,(0,0,0),P.led,.28,seg=30) ; m.box((.05,.06,.05),(0,0,-.14),P.dark,.01)
    m = new('rail'); [m.box((.4,.035,.05),(0,s*.05,.02),P.copper,.005) for s in (-1,1)]; [m.box((.03,.17,.12),(-.16+.08*k,0,0),P.dark,.006) for k in range(5)]; m.box((.4,.05,.02),(0,0,-.05),P.alu,.003)
    m = new('capacitor'); m.rod(.075,.22,(0,0,-.01),P.orange,(90,0,0),30); m.rod(.0765,.03,(0,0,.07),P.alu,(90,0,0),30); m.rod(.076,.02,(0,0,-.115),P.black,(90,0,0),30); [m.rod(.014,.05,(x,0,.12),P.gold,(90,0,0),14) for x in (-.032,.032)]; m.box((.01,.006,.1),(0,-.075,-.02),P.led,0)
    for m in out: # their front, or their long side, where the pictures in the game are taken from
        if m.name not in ('comp_tube','comp_nozzle','comp_bolts'): bmesh.ops.transform(m.bm,matrix=Matrix.Rotation(math.pi/2,4,'Z'),verts=m.bm.verts)
    return out

if __name__ == '__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True); A = Mats(); folder = sys.argv[1]
    export.save(folder+'/works.glb',[named(m) for m in (refinery(A),crafter(A),craft_head(A),fire(A),status(A))])
    export.save(folder+'/components.glb',[named(m) for m in components(Paint())])
