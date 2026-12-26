"""make.py <out dir>: the sounds made from scratch with numpy.
Loops are built from whole cycles, so they repeat without a seam."""
import sys, wave, zlib
import numpy as np
out = sys.argv[1]; SR = 44100; T = 2*np.pi
seed = lambda name: np.random.default_rng(zlib.crc32(name.encode()))
def save(name, x, peak=.89):
    x = np.asarray(x, float); x = x/np.abs(x).max()*peak
    if x.ndim == 1: x = x[:,None]
    r = np.random.default_rng(1); d = np.clip(np.round(x*32767+r.random(x.shape)-r.random(x.shape)), -32768, 32767).astype('<i2')
    with wave.open(f'{out}/{name}.wav','wb') as w: w.setnchannels(d.shape[1]); w.setsampwidth(2); w.setframerate(SR); w.writeframes(d.tobytes())
def noise(r, n, shape):
    """Noise with a given loudness per frequency. Loops perfectly."""
    f = np.fft.rfftfreq(n, 1/SR); a = shape(np.maximum(f, SR/n)); s = a*np.exp(1j*T*r.random(len(f))); s[0] = 0; x = np.fft.irfft(s*np.sqrt(-2*np.log(r.random(len(f))+1e-12)), n); return x/x.std()
band = lambda lo, hi, k=2: (lambda f: 1/np.sqrt(1+(lo/f)**(2*k))/np.sqrt(1+(f/hi)**(2*k)))
def slow(r, n, hz, lo=0., hi=1.):
    x = noise(r, n, lambda f: np.exp(-(f/hz)**2)); x = .5+.5*np.tanh(x*.8); return lo+(hi-lo)*x
def filt(x, shape): # for one-shots: padded, so nothing wraps round
    n = len(x); p = np.fft.rfft(x, 2*n); f = np.maximum(np.fft.rfftfreq(2*n,1/SR),1.); return np.fft.irfft(p*shape(f), 2*n)[:n]
def fade(x, a=.002, b=.03):
    n = len(x); e = np.ones(n); i, j = max(1,int(a*SR)), max(1,int(b*SR)); e[:i] = np.linspace(0,1,i); e[-j:] *= .5+.5*np.cos(np.linspace(0,np.pi,j)); return x*(e if x.ndim == 1 else e[:,None])
t_ = lambda s: np.arange(int(s*SR))/SR
def modes(r, t, lo, hi, count, ring, tilt=.6, bright=1.):
    """Struck metal: many unrelated tones, the high ones dying first."""
    x = np.zeros(len(t)); fs = lo*(hi/lo)**np.sort(r.random(count))
    for f in fs:
        d = ring*(lo/f)**tilt*r.uniform(.6,1.4); b = r.uniform(.4,3.)
        x += r.uniform(.4,1)*(lo/f)**(.45/bright)*np.exp(-t/d)*np.sin(T*f*t+r.random()*T)*(1+.4*np.sin(T*b*t+r.random()*T))
    return x/np.abs(x).max()
def sat(x, k): return np.tanh(x*k)/np.tanh(k)
def room(r, x, seconds, amount, hi=2500): # sound travelling through the hull
    t = t_(seconds); h = r.normal(size=len(t))*np.exp(-t/(seconds/5)); h = filt(h, band(60,hi)); h /= np.sqrt((h**2).sum()); y = np.concatenate([x, np.zeros(len(t))]); n = len(y); N = 2**int(np.ceil(np.log2(2*n))); w = np.fft.irfft(np.fft.rfft(y,N)*np.fft.rfft(h,N),N)[:n]
    return y + amount*w*np.abs(x).max()/max(np.abs(w).max(),1e-9)

def weld(): # an arc: mains buzz, with metal spitting irregularly
    r = seed('weld'); S = 5; n = S*SR; t = np.arange(n)/SR; x = np.zeros((n,2)); buzz = np.abs(np.sin(T*50*t))**6-.3
    p = np.zeros(n); i = r.integers(0,n,1500); p[i] = r.pareto(2.,1500)+.2; k = np.exp(-np.arange(300)/45.); f = np.fft.rfft(p)*np.fft.rfft(k,n)*band(500,6500,1)(np.maximum(np.fft.rfftfreq(n,1/SR),1)); spit = np.fft.irfft(f,n); spit = np.tanh(spit/spit.std()*.7)
    for c in (0,1): x[:,c] = (.55*buzz*(1+.25*noise(r,n,band(5,30)))+.8*spit+.35*noise(r,n,band(900,5200,1))*np.clip(buzz+.5,0,1))*slow(r,n,7,.6,1)
    save('weld', x, .6)
def cabin():
    r = seed('cabin'); S = 12; n = S*SR; t = np.arange(n)/SR; q = lambda f: round(f*S)/S; x = np.zeros((n,2))
    hum = sum(a*np.sin(T*q(f)*t+r.random()*T) for f,a in ((50,1),(50.33,.5),(100,.6),(150,.22),(200,.16),(300,.07),(600,.02)))*(1+.08*np.sin(T*q(.5)*t))
    for c in (0,1): x[:,c] = .6*hum/hum.std()+.05*noise(r,n,band(90,420,1))*slow(r,n,.4,.7,1) # almost no hiss: it would sound like wind
    save('cabin', x, .5)
def hit(i):
    r = seed('hit%d'%i); t = t_(.9); n = len(t); crack = filt(r.normal(size=n),band(400,7500,1))*np.exp(-t*95); crack /= np.abs(crack).max(); th = np.sin(T*(58*t+60*(1-np.exp(-t*50))/50))*np.exp(-t*17)
    x = crack*.75+th*.9+modes(r,t,r.uniform(120,170),4600,42,.32)*.85; siz = filt(r.normal(size=n),band(2500,9000))*(t>.03)*np.exp(-t*7)*(r.random(n)>.985); siz = siz/np.abs(siz).max()*.2 # molten spatter
    save('hit%d'%i, fade(room(r,sat(x+siz,1.5),.7,.15),.0005,.4), .85)
def rock_hit():
    r = seed('rock'); t = t_(.8); n = len(t); x = filt(r.normal(size=n),band(70,1400,1))*np.exp(-t*16); x /= np.abs(x).max(); g = np.zeros(n)
    for _ in range(26): k = int(r.exponential(.13)*SR); L = min(n-k,2200); (L>50) and np.add.at(g,np.arange(k,k+L),r.uniform(.1,.6)*np.exp(-np.arange(L)/r.uniform(150,500))*np.sin(T*r.uniform(500,2600)*np.arange(L)/SR))
    save('rock', fade(sat(x*1.2+np.sin(T*(46*t))*np.exp(-t*13)+g*.4,1.6),.001,.3), .8)
def hammer(i):
    r = seed('hammer%d'%i); t = t_(1.5); n = len(t); tick = filt(r.normal(size=n),band(1500,9000,1))*np.exp(-t*320); tick /= np.abs(tick).max()
    x = tick*.8+modes(r,t,r.uniform(180,230),5200,34,.55,.5,1.4)+.55*np.sin(T*(74*t+40*(1-np.exp(-t*60))/60))*np.exp(-t*20); save('hammer%d'%i, fade(room(r,sat(x,1.4),.8,.14),.0004,.6), .85)
def glass():
    r = seed('glass'); t = t_(1.6); n = len(t); x = filt(r.normal(size=n),band(1800,9500,1))*np.exp(-t*42); x /= np.abs(x).max()
    for _ in range(90): # pieces knocking together
        k = int(min(r.exponential(.28),1.3)*SR); L = min(n-k,int(.16*SR)); u = np.arange(L)/SR; f = r.uniform(2300,8200); x[k:k+L] += r.uniform(.05,.4)*np.exp(-k/SR*1.6)*np.exp(-u*r.uniform(28,90))*(np.sin(T*f*u)+.5*np.sin(T*f*r.uniform(1.4,1.9)*u))*(1-np.exp(-u*3000))
    save('glass', fade(sat(x,1.2),.0005,.4), .75)
def snap_(i): # a joint or a beam giving way
    r = seed('snap%d'%i); t = t_(1.7); n = len(t); x = np.zeros(n)
    for k,a in ((0,1.),(int(r.uniform(.05,.09)*SR),.7),(int(r.uniform(.14,.24)*SR),.45)):
        u = t[:n-k]; c = filt(r.normal(size=n-k),band(250,6500,1))*np.exp(-u*70); x[k:] += a*(c/np.abs(c).max()+.9*modes(r,u,95,3300,30,.4))
    f = 170*np.exp(-t*r.uniform(.5,1.))+18*np.interp(t,np.linspace(0,1.7,30),r.normal(size=30)); ph = T*np.cumsum(f)/SR; tear = sum(np.sin(ph*k+r.random()*T)/k**.8 for k in range(1,14))*np.exp(-t*2.3)*(1-np.exp(-t*16)); tear *= .6+.4*np.abs(np.interp(t,np.linspace(0,1.7,140),r.normal(size=140))) # stick-slip shriek
    save('snap%d'%i, fade(room(r,sat(x+.32*tear/np.abs(tear).max(),1.6),1.,.2,1500),.0005,.6), .9)
def creak(i): # metal under load
    r = seed('creak%d'%i); S = 2.6; t = t_(S); n = len(t); f = np.interp(t,np.linspace(0,S,9),np.sort(r.uniform(38,86,9))[::r.choice([-1,1])]); pulses = np.zeros(n); ph = np.cumsum(f*(1+.12*np.interp(t,np.linspace(0,S,200),r.normal(size=200))))/SR; pulses[np.flatnonzero(np.diff(np.floor(ph)))] = r.uniform(.5,1,len(np.flatnonzero(np.diff(np.floor(ph)))))
    body = lambda q: sum(np.exp(-((q-c)/w)**2)*a for c,w,a in ((r.uniform(130,190),40,1),(r.uniform(300,420),60,.8),(r.uniform(640,860),110,.45),(r.uniform(1300,1700),200,.16)))
    e = np.sin(np.pi*t/S)**1.2*(.5+.5*np.interp(t,np.linspace(0,S,12),r.random(12))); save('creak%d'%i, fade(room(r,filt(pulses,body)*e,1.2,.35,900),.02,.6), .6)
def blast(big):
    name = 'blast_big' if big else 'blast'; r = seed(name); S = 4.2 if big else 1.9; t = t_(S); n = len(t); k = 1. if big else 2.1
    c = filt(r.normal(size=n),band(500,8000,1))*np.exp(-t*60); c /= np.abs(c).max(); b = filt(r.normal(size=n),lambda f: band(28,420 if big else 700,1)(f)); b *= np.exp(-t*1.9*k)*(1+.5*np.interp(t,np.linspace(0,S,int(S*14)),r.normal(size=int(S*14)))); b /= np.abs(b).max()
    boom = np.sin(T*(31*t+75*(1-np.exp(-t*13))/13))*np.exp(-t*2.6*k); deb = np.zeros(n)
    for _ in range(26 if big else 9): j = int(r.uniform(.08,S*.6)*SR); L = min(n-j,int(.5*SR)); deb[j:j+L] += r.uniform(.05,.3)*np.exp(-j/SR*1.1)*modes(r,np.arange(L)/SR,r.uniform(200,700),4200,10,.09)
    save(name, fade(room(r,sat(c*.7+b*1.25+boom*1.3+deb*.6,2.),1.6,.2,700),.0006,1.2), .95)
def laser():
    r = seed('laser'); S = 3; n = S*SR; t = np.arange(n)/SR; q = lambda f: round(f*S)/S; x = np.zeros((n,2))
    for c in (0,1):
        y = sum(a*np.sin(T*q(f)*t+r.random()*T+.35*np.sin(T*q(8)*t)) for f,a in ((100,.8),(200,.6),(300,.35),(400,.3),(800,.14),(1600,.07),(3200,.04),(6400,.02)))*(1+.16*np.sin(T*q(33)*t)); x[:,c] = y+.10*noise(r,n,band(2500,8000))
    save('laser', x, .55)
def sizzle():
    r = seed('sizzle'); S = 4; n = S*SR; x = np.zeros((n,2))
    for c in (0,1):
        p = np.zeros(n); i = r.integers(0,n,900); p[i] = r.pareto(2.2,900)+.2; k = np.exp(-np.arange(260)/38.); f = np.fft.rfft(p)*np.fft.rfft(k,n); pops = np.fft.irfft(f*band(700,8500,1)(np.maximum(np.fft.rfftfreq(n,1/SR),1)),n); pops /= pops.std(); x[:,c] = .8*np.tanh(pops*.6)+.5*noise(r,n,band(1600,7000,1))*slow(r,n,14,.35,1)+.35*noise(r,n,band(90,420,1))*slow(r,n,6,.4,1)
    save('sizzle', x, .6)
def step(i):
    r = seed('step%d'%i); t = t_(.34); n = len(t); d = lambda u: np.sin(T*(66*u+35*(1-np.exp(-u*70))/70))*np.exp(-u*30); k = int(.055*SR); x = d(t)+.5*modes(r,t,190,2100,18,.07); x[k:] += .45*modes(r,t[:n-k],320,2900,14,.05); save('step%d'%i, fade(x,.001,.08), .55)
def clunk(name, up):
    r = seed(name); t = t_(.5); n = len(t); x = .8*np.sin(T*(80*t+50*(1-np.exp(-t*60))/60))*np.exp(-t*28)+.7*modes(r,t,300,4200,26,.10)
    for j,at in enumerate((.09,.15) if up else (.05,)): k = int(at*SR); x[k:] += .4*modes(r,t[:n-k],700 if up else 420,5200,16,.05)
    save(name, fade(x,.0005,.2), .6)
def tick():
    r = seed('tick'); t = t_(.07); save('tick', fade(modes(r,t,1300,4200,6,.012)+.4*np.sin(T*620*t)*np.exp(-t*90),.0005,.02), .35)
def radio(): # a small speaker: it opens with a crackle, two soft tones, and closes again
    r = seed('radio'); t = t_(.34); n = len(t); hiss = filt(r.normal(size=n),band(700,3200,2)); hiss *= .16/hiss.std()*(np.exp(-t*30)+.9*np.exp(-((t-.27)/.012)**2)+.12*(t<.28))
    x = hiss
    for at, f in ((.03,740),(.13,988)): u = np.maximum(t-at,0); x = x+.6*(t>at)*np.sin(T*f*u)*(1-np.exp(-u*400))*np.exp(-u*24)
    save('radio', fade(x,.001,.05), .4)
jobs = [weld,cabin,rock_hit,glass,laser,sizzle,tick,radio]
for f in jobs: f()
for i in (1,2,3): hit(i); step(i)
for i in (1,2): hammer(i); snap_(i); creak(i)
blast(False); blast(True); clunk('place',True); clunk('remove',False)
