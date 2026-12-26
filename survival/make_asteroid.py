"""make_asteroid.py <dtm.tif> <mosaic.tif> <out dir> [name]: the shapes that big_rock.gd uses (needs numpy, scipy and pillow).
`ceres` is the dwarf planet Ceres, 1.4 km across, out of the maps of NASA's Dawn mission. Both are in
https://asc-pds-services.s3.us-west-2.amazonaws.com/mosaic/ :
Ceres_Dawn_FC_HAMO_DTM_DLR_Global_60ppd_Oct2016.tif (heights) and Ceres_Dawn_FC_DLR_global_20ppd_Oct2015.tif (photographs).
`giant_1` to `giant_3` (450 m) and `rock` (200 m) are invented ones for the belt. For each, six faces of a cube in the order and directions of a cubemap (+X -X +Y -Y +Z -Z):
<name>.bin: height of the ground in metres above the lowest one, as 16 bit floats.
<name>_n_0..5.png: which way the ground faces (RGB) and its height (A), for the shader.
ceres_tone.bin: how bright the ground is, a byte each.
The station stands on the top (+Y), so each is turned until its most level ground is there. The numbers printed are in big_rock.gd, see SHAPES.
The maps are only needed for Ceres: without them, `- -`, it makes the others. With a name it makes only that one."""
import sys, numpy as np
from PIL import Image
from scipy.ndimage import map_coordinates, gaussian_filter
Image.MAX_IMAGE_PIXELS = None
out = sys.argv[3]; only = sys.argv[4] if len(sys.argv) > 4 else ''
def cube(N):
    c = (np.arange(N)+.5)/N*2-1; s,t = np.meshgrid(c,c); o = np.ones_like(s)
    D = np.stack([np.stack(q,-1) for q in ((o,-t,-s),(-o,-t,s),(s,o,t),(s,-o,-t),(s,-t,o),(-s,-t,-o))]); return D/np.linalg.norm(D,axis=-1,keepdims=True)
def lattice(p, seed):
    """Smooth noise at points p, about -1..1."""
    i = np.floor(p).astype(np.int64); f = p-i; f = f*f*f*(f*(f*6-15)+10); r = 0
    for k in range(8):
        d = np.array([(k>>q)&1 for q in range(3)]); h = i+d; v = (h[...,0]*73856093)^(h[...,1]*19349663)^(h[...,2]*83492791)^(seed*2654435761); v = (v^(v>>13))*1274126177; v = ((v^(v>>16))&0xffff)/32767.5-1
        w = np.prod(np.where(d,f,1-f),axis=-1); r = r+v*w
    return r
def cloud(p, size, octaves, seed, rough=.5):
    r = 0; a = 1
    for k in range(octaves): r = r+a*lattice(p/size*2**k+k*17.3,seed+k); a *= rough
    return r
def seen(h, V):
    """The heights h, on the cube, in the directions V."""
    a = np.abs(V); m = a.max(-1); x,y,z = V[...,0],V[...,1],V[...,2]; N = h.shape[1]
    on = [(a[...,0] == m)&(x > 0),(a[...,0] == m)&(x <= 0),(a[...,1] == m)&(y > 0),(a[...,1] == m)&(y <= 0),(a[...,2] == m)&(z > 0),a[...,2] == m]
    f = np.select(on,range(6)); s = np.select(on,[-z,z,x,x,x,-x])/m; t = np.select(on,[-y,-y,z,-z,-y,-y])/m
    return map_coordinates(h,[f,np.clip((t+1)*.5*N-.5,0,N-1),np.clip((s+1)*.5*N-.5,0,N-1)],order=1)
def turned(up, yaw):
    """Rows: where the x, y and z of the turned asteroid are on the one before."""
    a = np.cross(up,[0,0,1.] if abs(up[2]) < .9 else [1.,0,0]); a /= np.linalg.norm(a); b = np.cross(a,up); x = a*np.cos(yaw)+b*np.sin(yaw); return np.stack([x,up,np.cross(x,up)])
def over(h, T, X, Z):
    """How high the ground is over the places X, Z of a level plane."""
    Y = np.full(X.shape,h.mean())
    for i in range(6): p = np.stack([X,Y,Z],-1); Y = np.sqrt(np.maximum(seen(h,(p/np.linalg.norm(p,axis=-1,keepdims=True))@T)**2-X**2-Z**2,1))
    return Y
SITE = np.meshgrid(np.arange(-64,65,8.),np.arange(-24,41,8.)) # the station and its ramps
def site(h, turns):
    """The turn that brings the most level ground to the top."""
    def rough(T): y = over(h,T,*SITE); return y.std()+.25*(y.max()-y.min())
    marks = [rough(T) for T in turns]; k = int(np.argmin(marks)); print('  the most level of',len(turns),'places:',np.round(marks[k],1),'and the middle one',np.round(np.median(marks),1)); return turns[k]
def settle(D, h, bumps):
    """The ground stays as it is, with the bumps by the station lower. Returns it and the height that the station's legs are made for."""
    X,Z = np.meshgrid(np.arange(-90,91,6.),np.arange(-60,67,6.)); Y = over(h,np.eye(3),X,Z); terms = lambda x,z: np.stack([np.ones_like(x),x,z,x*x,x*z,z*z],-1)
    fit = np.linalg.lstsq(terms(X.ravel(),Z.ravel()),Y.ravel(),rcond=None)[0]; up = np.maximum(D[...,1],.3); y = np.full(up.shape,Y.mean()); close = (D[...,1] > .3)&(np.hypot(D[...,0],D[...,2])/up*Y.mean() < 140)
    for i in range(6): x = D[...,0]/up*y; z = D[...,2]/up*y; y = np.where(close,terms(x,z)@fit,y)
    broad = y/up; off = np.hypot(np.maximum(np.abs(x)-64,0),np.maximum(np.abs(z-8)-32,0)); k = np.clip(1-off/50,0,1); k = np.where(close,k*k*(3-2*k),0)
    h = h-bumps*k*(h-broad); feet = np.round(np.quantile(over(h,np.eye(3),*SITE),.85)-UNDER)
    y = h*up ; top = feet+UNDER+.8*np.hypot(np.maximum(np.abs(D[...,0]/up*y)-62,0),np.maximum(np.abs(D[...,2]/up*y-6)-24,0)); over_it = np.where(close,y-top,-9.); h = h-np.where(over_it > -1.5,np.where(over_it > 1.5,over_it,(over_it+1.5)**2/6),0)/up
    size = 2*h[2].mean()/h.shape[1]; zone = np.clip(k[2]*3,0,1)
    for i in range(400): # wear down what is too steep to walk on
        gy,gx = np.gradient(h[2]*D[2,...,1]); steep = gaussian_filter((np.hypot(gx,gy)/size > np.tan(np.radians(STEEPEST))).astype(float),2)*zone
        if steep.max() < .02: break
        h[2] += (gaussian_filter(h[2],1.5)-h[2])*np.clip(steep*3,0,1)
    y = over(h,np.eye(3),*SITE); gy,gx = np.gradient(y,8.); print('  ground by the station from',y.min().round(1),'to',y.max().round(1),'slope up to',np.degrees(np.arctan(np.hypot(gx,gy).max())).round(),'"plateau":',feet); return h
STEEPEST = 27.; UNDER = 3. # degrees; metres of ground that fit between the feet and the floor
def save(name, D, h):
    low = np.floor(h.min()-1); span = np.ceil(h.max()+1)-low; print(name,'ground from',h.min().round(1),'to',h.max().round(1),'"low":',low,'"span":',span)
    (h-low).astype('<f2').tofile(f'{out}/{name}.bin'); V = D*h[...,None]
    n = np.cross(np.gradient(V,axis=2),np.gradient(V,axis=1)); n /= np.linalg.norm(n,axis=-1,keepdims=True); n *= np.sign((n*D).sum(-1,keepdims=True))
    for f in range(6): Image.fromarray(np.clip(np.concatenate([n[f]*127.5+127.5,((h[f]-low)/span*255)[...,None]],-1)+.5,0,255).astype(np.uint8)).save(f'{out}/{name}_n_{f}.png')

# --- Ceres
def ceres(D, tone=False):
    SCALE = 470./700 # km to a metre
    STEEP = 4. # the relief is this much higher than it should be, or so small a world looks smooth
    OCCATOR = np.radians([19.8,239.3]); AWAY = np.radians(22); HEADING = np.radians(215) # the crater with the white salt lies in front of the station
    raw = np.memmap(sys.argv[1],'<i2','r',offset=87217,shape=(10800,21600))
    H = np.stack([raw[i:i+5].astype('f4').mean(0).reshape(4320,5).mean(1) for i in range(0,10800,5)])/1000 # km, 12 pixels a degree
    photo = np.asarray(Image.open(sys.argv[2]).resize((4320,2160),Image.BOX)).astype('f4')
    place = lambda lat,lon: np.array([np.cos(lat)*np.cos(lon),np.cos(lat)*np.sin(lon),np.sin(lat)])
    occ = place(*OCCATOR); north = np.array([0,0,1.])-occ*occ[2]; north /= np.linalg.norm(north); east = np.cross(north,occ)
    way = north*np.cos(HEADING)+east*np.sin(HEADING); up = occ*np.cos(AWAY)+way*np.sin(AWAY); front = occ-up*(occ@up); front /= np.linalg.norm(front)
    W = D[...,0:1]*np.cross(up,front)+D[...,1:2]*up+D[...,2:3]*front
    sin = np.clip(W[...,2],-1,1); row = (90-np.degrees(np.arcsin(sin)))*12-.5; col = np.degrees(np.arctan2(W[...,1],W[...,0]))%360*12-.5
    pick = lambda m: map_coordinates(np.concatenate([m[:,-4:],m,m[:,:4]],1),[np.clip(row,0,2159),col+4],order=1)
    smooth = 1/np.sqrt((1-sin**2)/482**2+sin**2/446**2) # km
    h = (smooth+(pick(H)+470-smooth)*STEEP)/SCALE+.25*cloud(D*700,6,3,71)
    if not tone: return h
    # The photographs show light and shadow as well, so only broad differences and the white salt are taken from them.
    broad = gaussian_filter(photo,5,mode=('nearest','wrap')); wide = gaussian_filter(photo,90,mode=('nearest','wrap')); deg = np.abs(90-(np.arange(2160)+.5)/12)[:,None]
    tone = .42+(np.clip(.42+(broad-wide)/255*1.3,.15,.6)-.42)*np.clip((62-deg)/12,0,1)
    tone = np.maximum(tone,np.clip((gaussian_filter(photo,.7,mode=('nearest','wrap'))-195)/40,0,1)*(deg < 40))
    (np.clip(pick(tone.astype('f4')),0,1)*255+.5).astype(np.uint8).tofile(out+'/ceres_tone.bin')
if sys.argv[1] != '-' and only in ('','ceres'):
    near = [turned(np.array([np.sin(a)*np.cos(b),np.cos(a),np.sin(a)*np.sin(b)]),0) for a in np.linspace(0,.24,13) for b in np.arange(0,2*np.pi,.3)]
    flip = [np.stack([np.cross(T[1],q),T[1],q]) for T in near for q in [np.array([0,0,1.])-T[1]*T[1][2]] for q in [q/np.linalg.norm(q)]] # the front keeps looking at the salt
    D = cube(720); T = site(ceres(cube(256)),flip); save('ceres',D,settle(D,ceres(D@T),.5)); ceres(D@T,True)

# --- Three large ones for the belt, each with a station
def giant(name, seed, stretch, big, R=160., LARGER=1.4): # laid out for a radius of R, and then made larger
    if only not in ('',name): return
    def ground(D):
        P = D*R; Q = P+np.stack([cloud(P,90,3,seed+s) for s in (3,5,7)],-1)*22
        h = R*(1+.20*cloud(D,1.05,2,seed+11,.45))*np.linalg.norm(D*np.array(stretch),axis=-1)+9*cloud(Q,46,4,seed+21,.52)-7*np.abs(cloud(Q,60,3,seed+41,.5))+1.5*cloud(P,13,4,seed+31,.55)
        rng = np.random.default_rng(seed+8)
        for k in range(150): # craters, a few of them big
            size = 5+big*rng.random()**5.5; w = rng.normal(size=3); w /= np.linalg.norm(w)
            a = np.arccos(np.clip(D@w,-1,1))*R/size; a = a*(1+.10*lattice(P/(size*.9),100+k)); deep = size*.20
            h = h+np.where(a < 1,-deep*np.maximum(1-a**2,0)**.9*1.15,0)+deep*.38*np.exp(-((a-1.05)/.22)**2)+deep*.10*np.exp(-np.maximum(a-1,0)*2.2)*(a>1)
        return h*LARGER
    ways = np.random.default_rng(1).normal(size=(900,3)); ways /= np.linalg.norm(ways,axis=1,keepdims=True)
    D = cube(320); T = site(ground(cube(128)),[turned(w,a) for w in ways for a in np.arange(4)*np.pi/4]); save(name,D,settle(D,ground(D@T),.6))
giant('giant_1',0,(1.12,.92,.98),38)
giant('giant_2',200,(1.02,.94,1.10),60)
giant('giant_3',480,(1.20,.90,.88),46)

# --- A smaller one for the belt
if only in ('','rock'):
    D = cube(256); R = 70.; P = D*R; Q = P+np.stack([cloud(P,34,3,s) for s in (3,5,7)],-1)*8
    h = R*(1+.24*cloud(D,.95,2,17,.45))*np.linalg.norm(D*np.array([1.18,.95,.9]),axis=-1)+4*cloud(Q,18,4,21,.52)-3*np.abs(cloud(Q,23,3,41,.5))+.7*cloud(P,6,3,31,.55)
    rng = np.random.default_rng(3)
    for k in range(45):
        size = 2.5+13*rng.random()**4; w = rng.normal(size=3); w /= np.linalg.norm(w)
        a = np.arccos(np.clip(D@w,-1,1))*R/size; a = a*(1+.10*lattice(P/(size*.9),100+k)); deep = size*.2
        h = h+np.where(a < 1,-deep*np.maximum(1-a**2,0)**.9*1.15,0)+deep*.38*np.exp(-((a-1.05)/.22)**2)
    save('rock',D,h*1.4)
