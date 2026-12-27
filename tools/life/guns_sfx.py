"""Gunshots built the way they are recorded: a pressure wave, its reflections from the ground and the gun,
burning gas, the action cycling, and separate recordings of what the surroundings answer."""
import numpy as np, wave, sys
from scipy.signal import butter, sosfilt, fftconvolve
R=44100; g=np.random.default_rng(11); OUT=(sys.argv[1] if len(sys.argv)>1 else '/home/claude/snowadvenger/assets/audio/')
def T(s): return np.arange(int(R*s))/R
def f(x,a=None,b=None,o=2):
    if a and b: return sosfilt(butter(o,[a/(R/2),b/(R/2)],'band',output='sos'),x)
    return sosfilt(butter(o,(a or b)/(R/2),'high' if a else 'low',output='sos'),x)
def N(t): return g.standard_normal(len(t))
def save(n,x,rate,p=.95,drive=1.0):
    from scipy.signal import resample_poly
    x=x/np.max(np.abs(x)); x=np.tanh(x*drive)/np.tanh(drive)
    x=resample_poly(x,rate,R) if rate!=R else x; x=x/np.max(np.abs(x))*p; k=len(x)//6; x[-k:]*=np.linspace(1,0,k)**2
    w=wave.open(OUT+n+'.wav','wb'); w.setparams((1,2,rate,0,'NONE','')); w.writeframes((x*32767).astype('<i2').tobytes()); w.close(); print(n,round(len(x)/rate,2))
def blast(t,at,ms,b=1.1):           # Friedlander wave: sharp rise, then suction
    q=(t-at)/(ms/1000); return np.where(q>=0,(1-q)*np.exp(-b*np.clip(q,0,None)),0)
def click(t,at,fr,dec,amp):
    q=np.clip(t-at,0,None); on=t>=at
    return amp*on*(f(N(t),fr*.5,min(fr*2,20000))*np.exp(-q*dec*1.6)*.8+sum(np.sin(2*np.pi*fr*k*q+k)*np.exp(-q*dec*k**.5)/k for k in (1,1.51,2.27)))
def shot(d,ms,crack,gas,boom,bf,dec,mech=()):
    t=T(d); n=N(t)
    x=1.5*blast(t,.0015,ms)
    for i in range(9):                # ground, snow, stock, shoulder
        at=.0015+.0016*(i+1)**1.45*g.uniform(.85,1.15); x+=.75*.70**i*g.choice([1,-.8])*f(blast(t,at,ms*(1.2+.2*i)),b=max(700,7000-900*i))
    x+=crack*f(n,2200,14000)*np.exp(-t*150)+gas*f(N(t),350,3800)*np.exp(-t*dec)
    x+=gas*.55*f(N(t),120,900)*np.exp(-t*dec*.55)
    x+=boom*np.sin(2*np.pi*(bf*t+bf*.9*(1-np.exp(-t*32))/32))*np.exp(-t*dec*.62)*np.clip(t/.002,0,1)
    x=np.tanh(x*1.5)
    for m in mech: x+=click(t,*m)
    return x
save('gun_pistol', shot(.42,1.0,1.0,.75,.55,95,38,((.046,3100,210,.10),(.078,2300,170,.12))),R,drive=1.5)
save('gun_shotgun',shot(1.0,2.6,.55,1.0,1.25,58,19,((.42,1500,95,.12),(.445,2600,150,.08),(.60,1250,85,.15),(.615,3000,170,.09))),32000,drive=1.7)
save('gun_rifle',  shot(1.35,1.9,1.35,.95,1.1,66,17,((.62,2700,150,.07),(.72,1700,110,.09),(.93,1500,100,.09),(1.03,3200,190,.08))),32000,drive=1.9)
save('gun_carbine',shot(.34,1.2,1.25,.80,.60,84,36,((.036,2500,190,.09),(.064,3400,220,.08))),R,drive=1.6)
# --- answers: mountains, a bare room, and a shot heard from far off
src=shot(.25,2.0,.6,1.0,1.0,64,22)
t=T(2.3); ir=np.zeros(len(t))
for at,a,cut in ((.10,.30,2200),(.31,.8,1500),(.52,1.0,1150),(.83,.7,900),(1.12,.42,700),(1.5,.25,520)):
    q=np.clip(t-at,0,None); ir+=a*f(N(t)*(t>=at)*np.exp(-q*13)*(1-np.exp(-q*60)),b=cut)
ir+=.10*f(N(t),b=700)*np.exp(-t*2.6)*np.clip(t/.06,0,1)
save('gun_echo',f(fftconvolve(src,ir)[:len(t)],a=55),16000,.9)
t=T(.75); ir=f(N(t),180,5200)*np.exp(-t*8.5)*np.clip(t/.004,0,1)
for at in (.006,.011,.017,.024,.033): ir[int(at*R)]+=7
save('gun_room',fftconvolve(src,ir)[:len(t)],22050,.9)
t=T(1.3); far=f(shot(1.3,4.5,.05,.7,1.4,52,9),b=520); far+=.5*np.roll(far,int(.21*R))*(t>.21); save('gun_far',f(far,a=40),16000,.9)
# --- magazine out, magazine in, bolt home
t=T(1.05); x=np.zeros(len(t))
for m in ((.03,2300,120,.6),(.05,900,70,.5),(.40,1300,80,.7),(.43,2900,150,.8),(.47,700,60,.5),(.76,1900,100,.6),(.86,2500,110,1.0),(.875,1100,70,.8)): x+=click(t,*m)
for a,b in ((.08,.24),(.32,.40),(.77,.85)): x+=.10*f(N(t),1200,6500)*((t>a)&(t<b))*np.sin(np.pi*np.clip((t-a)/(b-a),0,1))
save('reload',x,32000,.65)
t=T(.10); save('dry',click(t,.002,2700,190,1)+click(t,.022,4100,260,.4),R,.5)
