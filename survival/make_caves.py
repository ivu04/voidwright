"""make_caves.py <survival dir>: the caves of Ceres, out of its ground (ceres.bin). See scripts/survival/deep_caves.gd.
Run it again whenever make_asteroid.py made a new Ceres (needs numpy and scipy)."""
import sys, re, json, numpy as np
from scipy.ndimage import map_coordinates, gaussian_filter, label
from scipy.spatial import cKDTree
here = sys.argv[1]
look = re.search(r'"ceres": \{"face": (\d+).*?"plateau": ([\d.]+).*?"low": ([\d.]+)', open(here+'/../scripts/survival/big_rock.gd').read())
FACE, TOP, LOW = int(look[1]), float(look[2]), float(look[3])
G = np.fromfile(here+'/ceres.bin','<f2').reshape(6,FACE,FACE).astype(float)+LOW
def ground(V):
    """How far from the middle the ground is, in the directions V."""
    a = np.abs(V); m = a.max(-1); x,y,z = V[...,0],V[...,1],V[...,2]
    on = [(a[...,0] == m)&(x > 0),(a[...,0] == m)&(x <= 0),(a[...,1] == m)&(y > 0),(a[...,1] == m)&(y <= 0),(a[...,2] == m)&(z > 0),a[...,2] == m]
    f = np.select(on,range(6)); s = np.select(on,[-z,z,x,x,x,-x])/m; t = np.select(on,[-y,-y,z,-z,-y,-y])/m
    return map_coordinates(G,[f,np.clip((t+1)*.5*FACE-.5,0,FACE-1),np.clip((s+1)*.5*FACE-.5,0,FACE-1)],order=1)
def at(x, z, deep):
    """The place so far under the ground, over x and z of the level plane at the top."""
    w = np.array([x,TOP,z],float); w /= np.linalg.norm(w); return w*(ground(w[None])[0]-deep)
def lattice(p, seed):
    i = np.floor(p).astype(np.int64); f = p-i; f = f*f*(3-2*f); r = 0
    for k in range(8):
        d = np.array([(k>>q)&1 for q in range(3)]); h = i+d; v = (h[...,0]*73856093)^(h[...,1]*19349663)^(h[...,2]*83492791)^(seed*2654435761); v = (v^(v>>13))*1274126177; v = ((v^(v>>16))&0xffff)/32767.5-1
        r = r+v*np.prod(np.where(d,f,1-f),axis=-1)
    return r

# --- Where they go. Iron, copper, ice, silicon and salt are 0, 1, 2, 4 and 5 in Ore.KINDS.
SHAFTS = [(8.,94.),(262.,96.),(196.,300.)] # x, z of the three ways in
SHAFT = 30. # how deep the ground is open there, as DEEP in big_rock.gd
HALLS = {'a1': (26,142,48,17,11,0,4), 'a2': (74,196,80,23,14,1,6), 'a3': (-22,226,100,15,11,4,3), 'a4': (128,250,118,21,15,2,6), 'a5': (118,170,62,12,9,1,2), 'a6': (-48,168,66,12,9,0,2), # x, z, depth, half the width, half the height, ore, deposits
    'b1': (252,146,50,18,11,0,4), 'b2': (222,214,84,25,15,4,6), 'b3': (308,232,72,14,10,5,3), 'b4': (180,262,70,14,10,2,3), 'b5': (170,196,116,22,14,5,6), 'b6': (290,284,104,16,11,1,4)}
WAYS = [('s0','a1'),('a1','a2'),('a1','a6'),('a2','a3'),('a2','a4'),('a2','a5'),('a6','a3'),('s1','b1'),('b1','b2'),('b1','b3'),('b2','b4'),('b2','b5'),('b2','b6'),('s2','b4'),('b3','b6'),('a4','b5')]
NARROW = 7.6 # metres from the middle of a tunnel to its walls, before they are made rough
LEAST = 6.0 # and after that: a small ship has to fit
dice = np.random.default_rng(12)
spot = {k: at(*v[:3]) for k,v in HALLS.items()}; spot.update({f's{i}': at(*s,SHAFT+4) for i,s in enumerate(SHAFTS)})
balls = [] # x y z, radius, and how flat
lines = []
for a,b in WAYS:
    p,q = spot[a],spot[b]; long = np.linalg.norm(q-p); n = max(int(long/2.5),6); t = np.linspace(0,1,n)[:,None]; way = (q-p)/long
    if a[0] == 's': # straight down first
        down = -p/np.linalg.norm(p); m = p+down*14; line = (1-t)**2*p+2*t*(1-t)*m+t*t*q
    else: line = p+(q-p)*t
    u = np.cross(way,p/np.linalg.norm(p)); u /= np.linalg.norm(u); v = np.cross(u,way); ph = dice.uniform(0,6.3,4); s = np.sin(np.pi*t)
    line = line+s*(u*(long*.11*np.sin(t*5+ph[0])+4*np.sin(t*long/9+ph[1]))+v*(long*.05*np.sin(t*4+ph[2])+1.5*np.sin(t*long/8+ph[3])))
    wide = NARROW+1.3+1.3*np.sin(t[:,0]*long/11+ph[1])+dice.uniform(0,1.2)*np.sin(t[:,0]*long/5+ph[2]); wide = np.maximum(wide,NARROW)
    lines.append(line); balls += [(*c,w,1.) for c,w in zip(line,wide)]
for c in ('a2','a4','a1','b2','b5','b3','b6'): # dead ends
    h = HALLS[c]; p = spot[c]; up = p/np.linalg.norm(p); d = np.cross(dice.normal(size=3),up); d /= np.linalg.norm(d); long = h[3]+dice.uniform(16,26)
    line = p+d*np.linspace(0,1,14)[:,None]*long+up*(np.linspace(0,1,14)[:,None]**2*dice.uniform(-5,5)); lines.append(line); balls += [(*x,w,1.) for x,w in zip(line,np.linspace(9.5,7.,14))]
for i,(x,z) in enumerate(SHAFTS): # through the ground
    p = [at(x,z,d) for d in np.arange(SHAFT,SHAFT+4,2.)]; lines.append(np.array(p)); balls += [(*c,8.2,1.) for c in p]
B = np.array(balls)

# --- The hollow as a field: below 0 is open
STEP = 2.2
low = B[:,:3].min(0)-34; many = np.ceil((B[:,:3].max(0)+34-low)/STEP).astype(int); print('grid',many)
I = np.stack(np.meshgrid(*[np.arange(k) for k in many],indexing='ij'),-1); P = low+I*STEP
F = np.full(many,30.)
def fill(c, w, h):
    """A ball, or a hall that is flatter than wide, blended into what is there."""
    r = w+14; a = np.maximum(((c-r-low)/STEP).astype(int),0); b = np.minimum(((c+r-low)/STEP).astype(int)+2,many); k = tuple(slice(*q) for q in zip(a,b)); d = P[k]-c; up = c/np.linalg.norm(c)
    if h == w: e = np.linalg.norm(d,axis=-1)-w
    else: y = d@up; side = np.sqrt(np.maximum((d*d).sum(-1)-y*y,0)); y = np.where(y < 0,y*1.35,y); e = (np.sqrt((side/w)**2+(y/h)**2)-1)*h
    f = F[k]; m = np.clip(.5+.5*(f-e)/3,0,1); F[k] = f*(1-m)+e*m-3*m*(1-m)
F_ = None
for x,y,z,w,_ in B:
    c = np.array([x,y,z]); r = w+6; a = np.maximum(((c-r-low)/STEP).astype(int),0); b = np.minimum(((c+r-low)/STEP).astype(int)+2,many); k = tuple(slice(*q) for q in zip(a,b)); F[k] = np.minimum(F[k],np.linalg.norm(P[k]-c,axis=-1)-w)
for v,h in HALLS.items():
    c = spot[v]; fill(c,h[3],h[4])
    for i in range(4): # bays, so that no hall is round
        up = c/np.linalg.norm(c); d = np.cross(dice.normal(size=3),up); d /= np.linalg.norm(d); fill(c+d*h[3]*dice.uniform(.5,.85)+up*dice.uniform(-.3,.3)*h[4],h[3]*dice.uniform(.35,.55),h[4]*dice.uniform(.5,.8))
near = F < 9
D_ = ground(P[near]/np.linalg.norm(P[near],axis=-1,keepdims=True))-np.linalg.norm(P[near],axis=-1)
N = np.zeros(many); Q = P[near]
N[near] = 2.6*lattice(Q/13,1)+1.5*lattice(Q/6.1,2)+.6*lattice(Q/3.4,3)
calm = np.clip((D_-SHAFT-1)/7,0,1); N[near] *= calm # smooth where it meets the ground
F = F+N
clear,_ = cKDTree(np.concatenate(lines)).query(Q); F[near] = np.minimum(F[near],clear-LEAST-.9) # never narrower than this
for x,z in SHAFTS: # it opens like a funnel right below the ground, wider than the hole there at the top and narrower at the bottom, so that no gap shows
    c = at(x,z,0); r = np.linalg.norm(P*1.,axis=-1); k = np.linalg.norm(P/r[...,None]*np.linalg.norm(c)-c,axis=-1) < 30; q = P[k]; w = q/np.linalg.norm(q,axis=-1,keepdims=True)
    off = np.linalg.norm(w*np.linalg.norm(c)-c,axis=-1); d = ground(w)-np.linalg.norm(q,axis=-1); F[k] = np.minimum(F[k],np.where(d < SHAFT+4,(off-np.interp(d,[SHAFT-7,SHAFT-5,SHAFT,SHAFT+4],[20.,18.5,8.5,8.]))*.6,30))

# --- Its walls: one point in each cell of the grid that they go through (surface nets)
inside = F < 0; solid,n = label(inside); size = np.bincount(solid.ravel()); size[0] = 0; keep = solid == size.argmax(); print(n,'hollows, the largest',size.max()*STEP**3,'m3 of',inside.sum()*STEP**3); F = np.where(inside&~keep,.5,F); inside = keep
C = np.zeros(many-1,int); 
for k in range(8): C += inside[tuple(slice((k>>q)&1,many[q]-1+((k>>q)&1)) for q in range(3))]
cut = (C > 0)&(C < 8); num = np.full(many-1,-1); num[cut] = np.arange(cut.sum()); cells = np.argwhere(cut); S = np.zeros((len(cells),3)); W = np.zeros(len(cells))
for ax in range(3):
    for o in range(4):
        d = np.zeros(3,int); oth = [q for q in range(3) if q != ax]; d[oth[0]] = o&1; d[oth[1]] = o>>1; e = np.eye(3,dtype=int)[ax]; f0 = F[tuple((cells+d).T)]; f1 = F[tuple((cells+d+e).T)]; on = (f0 < 0) != (f1 < 0)
        s = np.where(on,f0/np.where(on,f0-f1,1),0); S += (d+e*s[:,None])*on[:,None]; W += on
V = low+(cells+S/W[:,None])*STEP
T = []
for ax in range(3):
    o1,o2 = [q for q in range(3) if q != ax]; e = np.eye(3,dtype=int)
    a = inside[tuple(slice(0,many[q]-(q == ax)) for q in range(3))]; b = inside[tuple(slice(q == ax,None) for q in range(3))]; edges = np.argwhere(a != b); edges = edges[(edges[:,o1] > 0)&(edges[:,o2] > 0)&(edges[:,o1] < many[o1]-1)&(edges[:,o2] < many[o2]-1)]
    q = [num[tuple((edges-d).T)] for d in (0*e[0],e[o1],e[o1]+e[o2],e[o2])]; first = inside[tuple(edges.T)]; flip = first != (ax == 1)
    q = np.stack(q,1); q = np.where(flip[:,None],q[:,::-1],q); T += [q[:,[0,1,2]],q[:,[0,2,3]]]
T = np.concatenate(T)
# the walls face into the hollow, going round to the right as Godot has it
g = np.stack(np.gradient(gaussian_filter(F,.6),STEP),-1)
def field(p, m): return np.stack([map_coordinates(m[...,q],((p-low)/STEP).T,order=1) for q in range(3)],-1)
n = -field(V,g); n /= np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-6)
face = np.cross(V[T[:,2]]-V[T[:,0]],V[T[:,1]]-V[T[:,0]]); wrong = (face*n[T].sum(1)).sum(1) < 0; print('turned round',wrong.sum(),'of',len(T)); T[wrong] = T[wrong][:,::-1]
# nothing of it above the ground, or beside the shafts higher up
deep = ground(V/np.linalg.norm(V,axis=1,keepdims=True))-np.linalg.norm(V,axis=1); t_deep = deep[T].min(1); T = T[t_deep > SHAFT-4.5]
used = np.unique(T); new = np.full(len(V),-1); new[used] = np.arange(len(used)); V,n,T,deep = V[used],n[used],new[T],deep[used]
print(len(V),'points',len(T),'triangles, from',deep.min().round(1),'to',deep.max().round(1),'m deep')
wall = cKDTree(V[deep > SHAFT+3])
for l in lines:
    gap = wall.query(l)[0].min()
    if gap < LEAST: print('  only',gap.round(1),'m from the middle of a tunnel to its wall')

# --- Ore on the walls: [x, y, z, which way it grows, kind, size]
D = []
def grow(c, reach, kind, count, size):
    up_c = c/np.linalg.norm(c); d = np.linalg.norm(V-c,axis=1); slope = n@up_c
    want = {0: slope > .2, 1: abs(slope) < .75, 2: slope < -.55, 4: slope > -.9, 5: abs(slope) < .6}[kind]&(d < reach*1.6)&(deep > SHAFT+6)
    for q in dice.permutation(np.flatnonzero(want)):
        if count == 0: break
        s = size*dice.uniform(.8,1.25)
        if all(np.linalg.norm(V[q]-np.array(x[:3])) > (s+x[7])*2.1 for x in D) and min(np.linalg.norm(l-V[q],axis=1).min() for l in lines) > LEAST+s*.6:
            way = n[q]*.8+n[np.linalg.norm(V-V[q],axis=1) < 5].mean(0); way /= np.linalg.norm(way); D.append([*V[q],*way,kind,s]); count -= 1
    if count: print('  no room for',count,'of kind',kind)
for h in HALLS.values(): grow(at(*h[:3]),h[3],h[5],h[6],1.7+h[2]/75)
print(len(D),'deposits')
top = []
for kind,x,z in ((0,-44,37),(1,84,78),(0,150,-90),(1,-160,-60),(0,-60,190),(0,330,60),(1,40,-170),(0,190,30)): p = at(x,z,.3); e = 3.; w = np.cross(at(x,z+e,0)-at(x,z-e,0),at(x+e,z,0)-at(x-e,z,0)); w /= np.linalg.norm(w); w *= np.sign(w@p); top.append([*p,*w,kind,1.3])
with open(here+'/ceres_caves.bin','wb') as f:
    np.array([len(V),len(T)],'<u4').tofile(f); V.astype('<f4').tofile(f); n.astype('<f4').tofile(f); T.astype('<u4').tofile(f)
L = np.concatenate(lines); L = L[::2]
json.dump({'shafts': [[*at(x,z,0).round(3)] for x,z in SHAFTS],'halls': [[*spot[k].round(2),h[3],h[5]] for k,h in HALLS.items()],'ways': [[*p.round(2)] for p in L],'ore': [[round(float(q),3) for q in d] for d in D+top]},open(here+'/ceres_caves.json','w'))
