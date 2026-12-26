"""make_station.py <recordings> <out dir>: the sounds of the station's robots (needs numpy, scipy and ffmpeg).
The recordings are the public domain (CC0) files listed in CREDITS.md, as .ogg."""
import sys, subprocess, wave, numpy as np
from scipy import signal
src, out = sys.argv[1:3]; R = 44100; rng = np.random.default_rng(4)
def rec(name, a=0., b=None, speed=1.):
    raw = subprocess.run(['ffmpeg','-v','error','-i',f'{src}/{name}.ogg','-ac','1','-ar',str(R),'-f','f32le','-'],capture_output=True,check=True).stdout
    x = np.frombuffer(raw,np.float32).astype(float)[int(a*R):int(b*R) if b else None]
    return x if speed == 1 else np.interp(np.arange(0,len(x)-1,speed),np.arange(len(x)),x)
def band(x, lo=None, hi=None, order=2):
    if lo: x = signal.sosfiltfilt(signal.butter(order,lo,'hp',fs=R,output='sos'),x)
    if hi: x = signal.sosfiltfilt(signal.butter(order,hi,'lp',fs=R,output='sos'),x)
    return x
def level(x, rms): return x*rms/max(np.sqrt(np.mean(x**2)),1e-9)
def even(x, t=.25):
    """Takes out slow changes in loudness, so that a loop does not pulse."""
    n = int(t*R); e = np.sqrt(signal.fftconvolve(np.pad(x**2,n,'reflect'),np.hanning(n)/np.hanning(n).sum(),'same')[n:-n]); return x/np.maximum(e,e.mean()*.2)
def loop(x, fade=.5):
    n = int(fade*R); k = np.sin(np.linspace(0,np.pi/2,n)); y = x[n:].copy(); y[-n:] = y[-n:]*k[::-1]+x[:n]*k; return y
def grains(x, seconds, size=(.09,.22)):
    """New stretches of the same noise, from random bits laid over each other."""
    y = np.zeros(int((seconds+.5)*R)); at = 0
    while at < seconds*R:
        n = int(rng.uniform(*size)*R); i = rng.integers(0,len(x)-n); y[at:at+n] += x[i:i+n]*np.hanning(n)*rng.uniform(.75,1.15); at += n//3
    return y[:int(seconds*R)]
def mix(seconds, *parts):
    y = np.zeros(int(seconds*R))
    for x,at,g in parts: i = int(at*R); n = min(len(x),len(y)-i); y[i:i+n] += x[:n]*g
    return y
def ease(x, a=.004, b=.05): n,m = int(a*R),int(b*R); x = x.copy(); x[:n] *= np.linspace(0,1,n); x[-m:] *= np.linspace(1,0,m)**2; return x
def save(name, x, peak=.8):
    x = np.clip(x*peak/np.abs(x).max(),-1,1); w = wave.open(f'{out}/{name}.wav','wb'); w.setparams((1,2,R,0,'NONE','')); w.writeframes((x*32767).astype('<i2').tobytes()); w.close(); print(name,round(len(x)/R,2),'s rms',round(20*np.log10(np.sqrt(np.mean(x**2))),1),'dB')
clunk = lambda speed: ease(rec('toolbox_close',.1,.6,speed),.002,.2)
# --- loops
motor = level(even(rec('hydraulic_press',2.2,8.6,1.25)),1); gears = level(even(band(rec('hydraulic_press',3.,8.8,2.1),400)),1); n = int(4.2*R); gears = np.tile(loop(gears,.3),3)[:n]
save('servo',loop(motor[:n]*.8+gears*.4,.6),.7)
sizzle = grains(level(rec('tesla_consume',.2,.72),1),6.5); spit = grains(level(band(rec('fire',.3,1.7),900),1),6.5,(.2,.45)); hum = np.tile(loop(level(even(rec('buzz_loop')),1),.3),3)[:int(6.5*R)]
flutter = 1+.35*band(rng.normal(size=len(sizzle)),4,30)/.03*.25; save('arc',loop((sizzle*.8*np.clip(flutter,.3,1.8)+spit*.45+band(hum,60,500)*.35),.5),.75)
feed = level(even(rec('uniformprinter',.5,3.7)),1); m = min(len(feed),len(hum)); save('print',loop(band(feed[:m],None,3500)*.7+hum[:m]*.5,.5),.6)
# --- single sounds
tick = [(rec('toolbox_insert',.0,.37,1.7),2600),(rec('fence_rattle2',.05,.45,1.5),2200),(rec('toolbox_insert',.18,.37,2.3),3000),(rec('fence_rattle3',.1,.5,1.9),2500)]
for k,(x,lo) in enumerate(tick):
    x = band(x,lo); i = max(np.abs(x).argmax()-60,0); x = x[i:i+int(.2*R)]; save(f'cool{k+1}',ease(x*np.exp(-np.arange(len(x))/R/.045),.001,.03),.5)
swell = np.tile(loop(level(rec('buzz_loop'),1),.3),2)[:int(2.4*R)]; t = np.arange(len(swell))/R; save('charge',mix(2.6,(level(clunk(.8),1),0,.9),(ease(swell*np.minimum(t/1.3,1)**1.6*np.exp(-np.maximum(t-1.4,0)*3.5),.01,.3),.08,.8),(level(clunk(1.15),1),1.35,.35)),.7)
gas = level(rec('soda_spray',0,1.1,.75),1); save('release',mix(2.4,(level(clunk(.55),1),0,1.1),(ease(band(gas,300),.01,.5),.12,.55),(level(clunk(.7),1),.42,.8),(level(ease(rec('hydraulic_press',8.6,10.4),.1,.5),1),.5,.35)),.85)
for k,(a,b,s) in enumerate(((.0,.42,.62),(.2,.6,.5))): save(f'joint{k+1}',ease(band(rec('toolbox_insert' if k == 0 else 'generator-tug-1',a if k == 0 else 1.15,b if k == 0 else 1.6,s),60,2600),.003,.2),.6)
save('cash',mix(1.1,(level(ease(rec('diagnoser_printing',2.35,3.2),.005,.1),1),0,.6),(level(clunk(1.5),1),.72,.6)),.6)
flow = grains(level(rec('soda_spray',.05,.8,.6),1),2.6,(.2,.4)); t = np.arange(len(flow))/R; save('hose',mix(3.1,(level(clunk(.8),1),0,1),(ease(band(flow,120,3200)*np.minimum(t/.25,1),.01,.5),.2,.5),(level(clunk(1.),1),2.65,.7)),.7)
