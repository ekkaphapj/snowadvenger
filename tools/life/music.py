"""Three loops: the long road, the research centre, and something hunting you.  python3 tools/life/music.py [folder]"""
import numpy as np, sys
sys.argv=[sys.argv[0]]+sys.argv[1:]
exec(open(__file__.replace('music.py','life_sfx.py')).read().split('# ------------------------------------------------------------------ footsteps')[0])
hz=lambda m: 440*2**((m-69)/12)
class Loop: # everything is added round a circle, tails included
    def __init__(s,sec): s.n=int(R*sec); s.x=np.zeros(s.n)
    def add(s,at,y,v=1.0):
        i=(int(at*R)+np.arange(len(y)))%s.n; np.add.at(s.x,i,y*v)
    def reverb(s,sec,wet,cut):
        t=T(sec); ir=f(N(len(t)),a=140); ir=f(ir,b=cut)*np.exp(-t*5.2/sec); ir/=np.sqrt(np.sum(ir**2))
        y=np.fft.irfft(np.fft.rfft(s.x)*np.fft.rfft(ir,s.n),s.n); s.x=s.x+wet*y
def pad(m,d,bright=1.0):
    t=T(d); e=np.clip(t/(d*.32),0,1)**1.4*np.clip((d-t)/(d*.36),0,1)**1.3; y=0
    for det in (-.06,-.02,.03,.07):
        w=hz(m+det); ph=2*np.pi*w*t+g.uniform(0,6)+.15*np.sin(2*np.pi*g.uniform(.1,.25)*t)
        for k in range(1,7): y=y+np.sin(k*ph)/k**(2.1-.35*bright)*(1 if k<4 else bright)
    return y*e*.12
def piano(m,v=1.0,d=4.5):
    t=T(d); w=hz(m); y=0
    for k in range(1,8):
        w2=w*k*np.sqrt(1+.0004*k*k); y=y+np.sin(2*np.pi*w2*t)*np.exp(-t*(.75+.42*k)*(w/260)**.4)/k**(1.75-.25*v)
    y=y*np.clip(t/.004,0,1)+.05*f(N(len(t)),300,2200)*np.exp(-t*60); return y*v*.34*np.clip((d-t)/.5,0,1)
def bass(m,d):
    t=T(d); return (np.sin(2*np.pi*hz(m)*t)+.35*np.sin(4*np.pi*hz(m)*t))*np.clip(t/.08,0,1)*np.exp(-t*.45)*np.clip((d-t)/.6,0,1)*.36
def bell(m,v=1.0):
    t=T(3.5); w=hz(m); return v*.11*(np.sin(2*np.pi*w*t)*np.exp(-t*1.5)+.5*np.sin(2*np.pi*w*2.756*t)*np.exp(-t*3.2)+.2*np.sin(2*np.pi*w*5.4*t)*np.exp(-t*6))
# --- the road: wide, cold, a little hopeful. 8 bars of 7 seconds
L=Loop(56); B=7.0
for i,(b,c) in enumerate(((38,(57,62,65,69)),(34,(58,62,65,70)),(41,(57,60,65,69)),(36,(55,60,64,67)),(38,(57,62,65,72)),(43,(58,62,67,70)),(34,(58,62,65,69)),(45,(57,61,64,69)))):
    at=i*B; L.add(at,bass(b,B+.8)); L.add(at-1.0,pad(b+12,B+3,.5),.9)
    for m in c: L.add(at-1.2,pad(m,B+3.6),.62)
    for k,(p,m,v) in enumerate(((0,c[2]+12,.8),(1.75,c[1]+12,.5),(2.625,c[3]+12,.62),(4.375,c[2]+12,.45),(5.25,c[1]+12,.38))):
        if (i,k) not in ((1,4),(3,1),(5,3),(7,4),(7,3)): L.add(at+p,piano(m,v))
    if i%2==0: L.add(at+3.5,bell(c[3]+24,.9)); L.add(at+6.1,bell(c[2]+24,.55))
t=np.arange(L.n)/R; air=f(N(L.n),300,1200); k=R; air[:k]=air[:k]*np.linspace(0,1,k)+0; air[-k:]*=np.linspace(1,0,k); L.x+=.018*air*(1+.6*np.sin(2*np.pi*t*3/56))
L.reverb(3.6,.85,3200); save('music_road',L.x,24000,.85,True,1.1)
# --- the centre: warm, close, lamps on. 6 bars of 5 seconds
L=Loop(40); B=5.0
for i,(b,c) in enumerate(((41,(60,64,65,69)),(38,(60,62,65,69)),(46,(58,62,65,69)),(36,(58,60,64,67)),(45,(60,64,67,72)),(38,(60,62,65,72)),(43,(58,62,65,70)),(36,(58,60,64,70)))):
    at=i*B; L.add(at,bass(b,B+.4),.8); L.add(at-.8,pad(c[0],B+2.4,.3),.5); L.add(at-.8,pad(c[2],B+2.4,.3),.5)
    for k,(p,q,v) in enumerate(((0,0,.6),(.625,1,.42),(1.25,2,.48),(1.875,3,.55),(2.5,2,.4),(3.125,1,.36),(3.75,3,.5))):
        L.add(at+p+g.uniform(-.012,.012),piano(c[q],v,3.4))
    if i in (1,3,5,6): L.add(at+1.25,piano(c[3]+12,.62)); L.add(at+2.5,piano(c[2]+12,.45))
L.reverb(1.8,.45,3600); save('music_home',L.x,22050,.85,True,1.1)
# --- hunted: a heartbeat of drums under grinding strings. 100 beats a minute, 24 s
L=Loop(24*60/100*1.6667); beat=.6; nb=int(round(L.n/R/beat))
def drum(w0,d,v):
    t=T(d); return v*(np.sin(2*np.pi*(w0*t+w0*.06*(1-np.exp(-t*28))))*np.exp(-t*7)+.25*f(N(len(t)),80,700)*np.exp(-t*24))
def tick(v): t=T(.09); return v*f(N(len(t)),3500,9000)*np.exp(-t*70)
for k in range(nb):
    L.add(k*beat,drum(52,.9,1.0 if k%4==0 else .55 if k%4==2 else 0.0)); L.add(k*beat+.45,drum(74,.5,.42 if k%4 in (1,3) else .0))
    for s in range(4): L.add(k*beat+s*.15,tick((.10,.04,.07,.05)[s]))
    if k%8==7:
        for s in range(6): L.add(k*beat+s*.1,drum(92+s*7,.35,.16+.07*s))
for i in range(nb//4+1):
    r=(38,38,39,37)[i//2%4]; at=i*4*beat
    for p in range(8): # low strings, bowed short
        t=T(.42); w=hz(r+(12 if p in(3,6) else 0)); y=f(2*((w*t)%1)-1+.8*(2*((w*1.006*t)%1)-1),b=900)*np.clip(t/.012,0,1)*np.exp(-t*7); L.add(at+p*beat/2,y,.30)
    L.add(at-.3,pad(r+24,4*beat+1.2,1.4),.5); L.add(at-.3,pad(r+30 if i%2 else r+25,4*beat+1.2,1.4),.42)
    if i%4==3: t=T(1.9); w=np.linspace(520,980,len(t)); L.add(at+.5,f(2*((np.cumsum(w)/R)%1)-1,500,2600)*(t/1.9)**2*.10)
L.reverb(1.5,.35,2600); save('music_hunt',L.x,24000,.88,True,1.5)
