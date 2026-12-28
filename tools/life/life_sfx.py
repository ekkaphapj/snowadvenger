"""Footsteps, animal and mutant voices, places, and the music. All synthesised, so nothing needs a licence.
    python3 tools/life/life_sfx.py [folder]"""
import numpy as np, wave, sys
from scipy.signal import butter, sosfilt, fftconvolve, resample_poly
R=44100; g=np.random.default_rng(5); OUT=(sys.argv[1] if len(sys.argv)>1 else '/home/claude/snowadvenger/assets/audio/')
T=lambda s: np.arange(int(R*s))/R
def f(x,a=None,b=None,o=2):
    if a and b: return sosfilt(butter(o,[a/(R/2),b/(R/2)],'band',output='sos'),x)
    return sosfilt(butter(o,(a or b)/(R/2),'high' if a else 'low',output='sos'),x)
N=lambda n: g.standard_normal(n)
def save(n,x,rate,p=.9,loop=False,drive=1.0):
    x=x/np.max(np.abs(x)); x=np.tanh(x*drive)/np.tanh(drive)
    if loop: # resample as a circle so the seam stays silent
        k=R//10; y=np.concatenate([x[-k:],x,x[:k]]); y=resample_poly(y,rate,R); k2=int(round(k*rate/R)); x=y[k2:k2+int(round(len(x)*rate/R))]
    else:
        x=resample_poly(x,rate,R); k=max(1,len(x)//8); x[-k:]*=np.linspace(1,0,k)**2
    x=x/np.max(np.abs(x))*p
    w=wave.open(OUT+n+'.wav','wb'); w.setparams((1,2,rate,0,'NONE','')); w.writeframes((x*32767).astype('<i2').tobytes()); w.close(); print(n,round(len(x)/rate,2))
env=lambda t,at,a,d: np.where(t>=at,(1-np.exp(-np.clip(t-at,0,None)/a))*np.exp(-np.clip(t-at,0,None)/d),0)

# ------------------------------------------------------------------ footsteps
for i in range(4):   # snow: crystals crushed in a quick crackle, heel then sole
    t=T(.34); x=np.zeros(len(t))
    for k in range(150):
        at=abs(g.normal(.055 if k%3 else .15,.035)); fr=g.uniform(1400,5200)
        q=np.clip(t-at,0,None); x+=(t>=at)*np.sin(2*np.pi*fr*q+g.uniform(0,6))*np.exp(-q*g.uniform(260,700))*g.uniform(.1,.5)
    x+=.9*f(N(len(t)),500,3400)*(env(t,.01,.012,.045)+.7*env(t,.12,.016,.05))
    x+=1.1*f(N(len(t)),60,240)*env(t,.008,.006,.04)
    save('step_snow%d'%i,f(x,b=6500),22050,.8)
for i in range(3):   # boots on a hard floor
    t=T(.24); x=1.6*np.sin(2*np.pi*(95-i*7)*t)*np.exp(-t*48)
    x+=.8*f(N(len(t)),300,1900)*env(t,.001,.0015,.016)+.5*f(N(len(t)),1500,5200)*env(t,.075,.004,.02)
    save('step_floor%d'%i,x,22050,.8)
for i in range(3):   # tread plate and steel steps
    t=T(.42); x=.9*f(N(len(t)),250,2600)*env(t,.001,.0015,.013)
    for k,(fr,a) in enumerate(((212,.8),(467,.55),(811,.4),(1330,.28),(2140,.16))): x+=a*np.sin(2*np.pi*fr*(1+i*.035)*t+k)*np.exp(-t*(16+k*9))
    save('step_metal%d'%i,x,22050,.75)
t=T(.6); x=1.7*np.sin(2*np.pi*(44*t-6*t*t))*np.exp(-t*9)+.5*f(N(len(t)),50,500)*env(t,.002,.01,.07); save('step_giant',x,16000,.9)

# ------------------------------------------------------------------ voices
def voice(d,pitch,formants,rough,breath,shape,jit=.03,sub=.0):
    """A throat: pulses at `pitch` (points over time), torn by `rough`, through moving resonances."""
    t=T(d); u=t/d; pt=np.interp(u,*zip(*pitch)); wob=1+jit*f(N(len(t)),b=18)*8
    ph=np.cumsum(pt*wob)/R; s=2*((ph)%1)-1; s=f(s,b=5000)
    if sub: s+=sub*np.sin(np.pi*ph*2*.5)
    s*=1+rough*np.sign(np.sin(2*np.pi*np.cumsum(pt*.5*wob)/R))*.6+rough*f(N(len(t)),20,140)*2.2
    n=f(N(len(t)),200,6000); src=s+breath*n
    y=np.zeros(len(t))
    for fr,bw,a in formants:
        y+=a*f(src,max(40,fr-bw/2),fr+bw/2,1)
    e=np.interp(u,*zip(*shape)); return y*e
def hall(x,sec,wet,cut=2600):
    t=T(sec); ir=f(N(len(t)),b=cut)*np.exp(-t*5.5/sec); ir/=np.sqrt(np.sum(ir**2)); y=fftconvolve(np.concatenate([x,np.zeros(len(t))]),ir)[:len(x)+len(t)]
    y=y/np.max(np.abs(y))*np.max(np.abs(x)); return np.concatenate([x,np.zeros(len(t))])*(1-wet*.4)+wet*y
F=((330,260,1.0),(820,420,.7),(1700,900,.28),(3000,1500,.10))
save('bear_growl',voice(1.7,((0,58),(.3,74),(.7,66),(1,50)),F,.9,.35,((0,0),(.12,.8),(.45,1),(.8,.6),(1,0)),.05,.5),22050,.9,drive=1.8)
save('bear_huff',voice(.55,((0,60),(1,44)),F,.5,1.8,((0,0),(.08,1),(.4,.35),(.55,.8),(1,0))),22050,.8)
M=((240,200,1.0),(640,260,.9),(1250,420,.6),(2600,900,.3))
save('mutant_growl',hall(voice(1.9,((0,46),(.25,39),(.6,61),(1,34)),M,1.5,.6,((0,0),(.1,.7),(.35,.5),(.6,1),(1,0)),.12,.9),.7,.35),22050,.9,drive=2.4)
a=voice(1.5,((0,190),(.15,420),(.5,610),(.75,330),(1,150)),((700,500,1),(1500,700,.9),(2900,1300,.6)),1.2,.7,((0,0),(.05,.8),(.5,1),(.85,.5),(1,0)),.14)
b=voice(1.5,((0,52),(.5,83),(1,40)),M,1.6,.4,((0,0),(.1,1),(.7,.8),(1,0)),.12,.8)
save('mutant_scream',hall(a+1.1*b,1.1,.45),22050,.92,drive=2.2)
t=T(1.3); x=np.zeros(len(t))
for k in range(24): # clicking in the throat
    at=.04*k+.0016*k*k*.4+g.uniform(0,.012); q=np.clip(t-at,0,None); x+=(t>=at)*np.sin(2*np.pi*(780+90*np.sin(k))*q)*np.exp(-q*190)*(.5+.5*np.sin(k*.7)**2)
save('mutant_click',hall(f(x,300,3800)+.15*f(N(len(t)),300,1500)*np.exp(-t*3),.9,.5),22050,.85)
save('seal_moan',hall(voice(1.9,((0,120),(.3,205),(.55,170),(1,88)),((420,240,1),(980,380,.8),(2200,900,.3)),.8,.5,((0,0),(.15,.9),(.6,1),(1,0)),.09,.6),.8,.4),22050,.88,drive=1.8)
save('mammoth_rumble',voice(2.4,((0,27),(.4,36),(1,24)),((110,120,1),(260,160,.7),(600,300,.25)),.5,.15,((0,0),(.2,1),(.7,.8),(1,0)),.04,1.2),16000,.92,drive=1.6)
save('howl_far',hall(voice(3.0,((0,210),(.2,390),(.6,410),(1,245)),((420,220,1),(900,300,.4)),.12,.2,((0,0),(.2,.7),(.6,1),(1,0)),.02),2.2,.8,1300),16000,.8)
# claws on steel, for something at the door
t=T(1.1); x=np.zeros(len(t))
for s in range(4):
    e=np.where((t>.05+s*.045)&(t<.75+s*.05),1,0)*np.interp(t,(0,.1,.75,.95),(0,1,.6,0)); x+=e*f(N(len(t))*(1+np.sin(2*np.pi*(70+s*13)*t)),1500+s*500,2500+s*700)
save('claw_metal',x,22050,.8)
# two bleeps for the radar, a squelch for the radio
t=T(.34); save('radar_ping',np.sin(2*np.pi*1180*t)*np.exp(-t*16)+.4*np.sin(2*np.pi*1770*t)*np.exp(-t*22),22050,.7)
t=T(.22); save('radio_in',f(N(len(t)),700,3200)*np.where(t<.13,1,.2)*np.exp(-t*6)+.5*np.sin(2*np.pi*1450*t)*(t>.14)*np.exp(-(t-.14)*40),22050,.6)
# the armour suit: clamps, then a rising (or falling) servo
for n,up in (('armor_on',1),('armor_off',0)):
    t=T(1.05); u=t/1.05; fr=260+520*(u if up else 1-u); w=np.sin(2*np.pi*np.cumsum(fr)/R)+.5*np.sin(4*np.pi*np.cumsum(fr)/R)
    x=.16*w*np.interp(u,(0,.12,.7,1),(0,1,.8,0))+.10*f(N(len(t)),1800,5000)*np.interp(u,(0,.3,.8,1),(0,1,.5,0))
    for at in ((.05,.42,.86) if up else (.02,.30,.55)):
        q=np.clip(t-at,0,None); x+=(t>=at)*(.9*f(N(len(t)),400,4200)*np.exp(-q*70)+.5*np.sin(2*np.pi*190*q)*np.exp(-q*38))
    save(n,x,22050,.75)
