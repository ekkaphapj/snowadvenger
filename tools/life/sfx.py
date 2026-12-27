# Synthesised sound effects (16-bit mono)
import numpy as np, wave
from scipy.signal import butter, lfilter, sosfilt
R=22050; g=np.random.default_rng(4); OUT='/home/claude/snowadvenger/assets/audio/'
def T(s): return np.arange(int(R*s))/R
def bp(x,a,b): return sosfilt(butter(3,[a/(R/2),min(b/(R/2),.98)],'band',output='sos'),x)
def lp(x,a): return sosfilt(butter(3,a/(R/2),'low',output='sos'),x)
def save(n,x,p=.92):
    x=np.tanh(x/np.max(np.abs(x))*1.6); x=x/np.max(np.abs(x))*p; k=min(400,len(x)//4); x[-k:]*=np.linspace(1,0,k)
    w=wave.open(OUT+n+'.wav','wb'); w.setparams((1,2,R,0,'NONE','')); w.writeframes((x*32767).astype('<i2').tobytes()); w.close(); print(n,len(x)/R)
def shot(d,body,crack,tail): 
    t=T(d); n=g.standard_normal(len(t)); return crack*bp(n,900,9000)*np.exp(-t*70)+1.4*lp(n,body)*np.exp(-t*16)+np.sin(2*np.pi*(body*.45*np.exp(-t*20)+38)*t)*np.exp(-t*18)*1.3+tail*lp(g.standard_normal(len(t)),1400)*np.exp(-t*5)
save('gun_pistol',shot(.55,900,1.5,.10)); save('gun_shotgun',shot(.9,420,1.1,.25)); save('gun_rifle',shot(1.1,600,1.8,.28)); save('gun_carbine',shot(.38,800,1.4,.10))
t=T(.75); x=np.zeros(len(t))
for a,f in ((.02,2400),(.30,1500),(.36,3100),(.60,1900)):
    q=np.clip(t-a,0,None); x+=(t>=a)*(bp(g.standard_normal(len(t)),f*.6,f*1.8)*np.exp(-q*75)+.5*np.sin(2*np.pi*f*q)*np.exp(-q*90))
save('reload',x,.6)
t=T(.09); save('dry',bp(g.standard_normal(len(t)),1500,5000)*np.exp(-t*90),.45)
def growl(d,f0,f1,rough,air,form):
    t=T(d); e=np.sin(np.pi*np.clip(t/d,0,1))**.6; f=f0+(f1-f0)*t/d+6*np.sin(2*np.pi*3.1*t); ph=2*np.pi*np.cumsum(f*(1+rough*lp(g.standard_normal(len(t)),60)*6))/R
    s=sum(np.sin(k*ph)/k**.8 for k in range(1,16)); s=sum(w*bp(s,a,b) for a,b,w in form); am=1+.6*np.sin(2*np.pi*27*t+3*np.sin(2*np.pi*4*t)); return e*(s*am+air*bp(g.standard_normal(len(t)),300,2600))
save('bear_roar',growl(1.7,92,58,.05,.35,((90,420,1),(500,1100,.7),(1500,2600,.25)))); save('mutant_roar',growl(1.9,150,44,.16,.55,((70,300,1),(700,1700,.9),(2300,4200,.5)))+.5*growl(1.9,410,230,.2,.2,((900,3000,1),)))
t=T(2.1); e=np.clip(t/.12,0,1)*np.exp(-np.clip(t-1.3,0,None)*4); f=250+190*np.sin(np.pi*np.clip(t/1.5,0,1))+10*np.sin(2*np.pi*7*t); ph=2*np.pi*np.cumsum(f)/R; s=sum(np.sin(k*ph)/k**.55 for k in range(1,14)); save('mammoth_call',e*(np.tanh(s)+.35*bp(g.standard_normal(len(t)),700,3500)+.7*np.sin(2*np.pi*46*t)))
t=T(.4); save('hit_flesh',lp(g.standard_normal(len(t)),700)*np.exp(-t*24)+.6*bp(g.standard_normal(len(t)),1200,3800)*np.exp(-t*45)+np.sin(2*np.pi*80*t)*np.exp(-t*20),.8)
t=T(.45); save('hurt',growl(.45,190,120,.05,.3,((250,900,1),(1000,2200,.5))),.7)
t=T(.5); save('door_slam',lp(g.standard_normal(len(t)),380)*np.exp(-t*20)*1.5+.35*sum(np.sin(2*np.pi*f*t)*np.exp(-t*q) for f,q in ((220,14),(347,18),(610,26)))+(t>.09)*bp(g.standard_normal(len(t)),1800,4200)*np.exp(-np.clip(t-.09,0,None)*70)*.6,.85)
