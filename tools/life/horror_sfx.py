"""Voices of the six horrors, breaking ice, the truck's guns and the heavier hand weapons. All synthesised.
    python3 tools/life/horror_sfx.py [folder]"""
import sys, os, types
src=open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'life_sfx.py')).read()
m=types.ModuleType('l'); keep=sys.argv; sys.argv=['x',(keep[1] if len(keep)>1 else os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../assets/audio/'))]
exec(src.split('# ------------------------------------------------------------------ footsteps')[0]+src.split('# ------------------------------------------------------------------ voices')[1].split("F=((330")[0],m.__dict__)
np=m.np; T=m.T; f=m.f; N=m.N; R=m.R; voice=m.voice; hall=m.hall; save=m.save; g=m.g
M=((240,200,1.0),(640,260,.9),(1250,420,.6),(2600,900,.3))
def crackle(d,n,lo,hi,dec): # ice: many small sharp breaks
    t=T(d); x=np.zeros(len(t))
    for k in range(n):
        at=int(R*d*.8*g.random()**1.6); w=min(len(t)-at,int(R*.06)); q=np.arange(w)/R; x[at:at+w]+=g.uniform(.2,1)*(np.sin(2*np.pi*g.uniform(lo,hi)*q*(1-q*2))+.7*g.standard_normal(w))*np.exp(-q*g.uniform(60,220))
    return f(x,120,7000)*np.exp(-t*dec)
# the stalker: dry clicks through teeth, then a torn shriek
t=T(1.0); x=np.zeros(len(t))
for k in range(17):
    at=.03+.045*k+.0012*k*k; q=np.clip(t-at,0,None); x+=(t>=at)*(np.sin(2*np.pi*(1500+260*np.sin(k*1.3))*q)+.5*np.sin(2*np.pi*620*q))*np.exp(-q*260)
save('stalk_click',hall(x,.9,.45),22050,.75)
a=voice(1.5,((0,310),(.12,760),(.45,980),(.7,540),(1,240)),((900,500,1),(2100,800,.9),(3600,1500,.5)),1.1,.9,((0,0),(.04,1),(.5,.9),(.85,.4),(1,0)),.10); b=voice(1.5,((0,70),(.4,112),(1,52)),M,1.5,.4,((0,0),(.1,.8),(.7,.7),(1,0)),.12,.7)
save('stalk_shriek',hall(a+.7*b,1.2,.45),22050,.9,drive=2.0)
# the wraith: wind that has learned to sing
t=T(3.0); u=t/3; p1=np.interp(u,(0,.3,.55,1),(300,470,430,250)); x=0
for k,(h,am) in enumerate(((1,1),(1.5,.5),(2.02,.45),(2.98,.25))): x=x+am*np.sin(2*np.pi*np.cumsum(p1*h*(1+.012*np.sin(2*np.pi*5.1*t+k)))/R)
x=x*(.5+.5*f(N(len(t)),b=9)*9).clip(.1,1.3)+1.1*f(N(len(t)),350,1500)*(.4+.6*np.sin(np.pi*u*2)**2); save('wraith_wail',hall(x*np.interp(u,(0,.25,.7,1),(0,1,.7,0)),2.0,.7,2200),22050,.85)
t=T(1.1); u=t/1.1; save('wraith_hiss',hall(f(N(len(t)),1800,7000)*np.interp(u,(0,.08,.4,1),(0,1,.5,0))*(1+.6*np.sin(2*np.pi*31*t))+voice(1.1,((0,150),(.3,96),(1,60)),M,1.2,.8,((0,0),(.1,.6),(1,0)),.1)*.6,.8,.4),22050,.8)
# the burrower: ground that moves, and a scream out of a pipe
t=T(2.0); u=t/2; x=f(N(len(t)),25,120)*np.interp(u,(0,.2,.8,1),(0,1,.9,0))*2+crackle(2.0,70,200,1500,.3)*.5; save('burrow_rumble',x,16000,.9)
x=voice(1.7,((0,92),(.2,168),(.6,140),(1,66)),((180,120,1),(520,160,1),(1040,260,.8),(1900,500,.6),(3100,900,.3)),1.9,.6,((0,0),(.05,1),(.6,.9),(1,0)),.13,1.0); save('burrow_screech',hall(x,.9,.4),22050,.92,drive=2.6)
# the hollow bear: a bear in a cave of ice
x=voice(2.1,((0,44),(.25,66),(.6,55),(1,32)),((190,160,1),(420,240,.9),(900,420,.6),(1900,900,.3)),1.3,.5,((0,0),(.1,.8),(.4,1),(.8,.6),(1,0)),.08,1.0); save('hollow_roar',hall(x+.12*crackle(2.1,40,1500,5000,.5),1.3,.45),22050,.93,drive=2.6)
# the leviathan: a song from far below, then the same throat above the ice
t=T(3.6); u=t/3.6; p1=np.interp(u,(0,.25,.5,.75,1),(62,88,71,120,58)); x=sum(am*np.sin(2*np.pi*np.cumsum(p1*h)/R) for h,am in ((1,1),(2,.6),(3.01,.35),(4.6,.18))); save('levi_song',hall(x*np.interp(u,(0,.2,.8,1),(0,1,.8,0)),2.2,.7,900),16000,.9)
x=voice(2.8,((0,38),(.2,74),(.45,96),(.7,60),(1,28)),((95,90,1),(260,180,1),(620,300,.7),(1500,700,.4)),1.2,.5,((0,0),(.08,1),(.6,.9),(1,0)),.06,1.3); y=voice(2.8,((0,240),(.3,520),(.6,390),(1,170)),((700,300,1),(1500,500,.6)),.5,.3,((0,0),(.2,.8),(.6,.6),(1,0)),.05); save('levi_roar',hall(x+.35*y,2.0,.5,1800),22050,.95,drive=2.4)
# the king: several voices at once
v=sum(voice(2.6,((0,p),(.3,p*1.32),(.65,p*1.18),(1,p*.75)),((210,170,1),(520,220,.9),(1150,420,.6),(2500,900,.25)),1.0,.35,((0,0),(.08,.9),(.55,1),(1,0)),.05,.9) for p in (34,51,68.5)); save('king_roar',hall(v+.10*crackle(2.6,60,1800,6000,.4),2.0,.5),22050,.95,drive=2.6)
v=sum(voice(2.4,((0,p),(.4,p*1.1),(1,p*.86)),((260,150,1),(700,180,.7),(1500,400,.3)),.7,.9,((0,0),(.15,.8),(.3,.3),(.45,1),(.7,.4),(.85,.7),(1,0)),.03) for p in (43,57)); save('king_voice',hall(v,1.8,.6,1500),22050,.8)
# ice
save('ice_crack',hall(crackle(1.4,26,300,2600,1.6)+.8*np.sin(2*np.pi*70*T(1.4))*np.exp(-T(1.4)*9),1.0,.35),22050,.92,drive=1.6)
t=T(1.0); save('ice_spikes',crackle(1.0,46,900,6500,2.0)+.7*f(N(len(t)),60,300)*np.exp(-t*8)+.3*np.sin(2*np.pi*np.cumsum(900+2600*t)/R)*np.exp(-t*7),22050,.9)
# ------------------------------------------------------------------ guns
def boom(d,low,body,crack,dl,db,dc,tail=.0,cut=1800):
    t=T(d); n=N(len(t)); x=1.3*np.sin(2*np.pi*np.cumsum(low*(1+1.6*np.exp(-t*38)))/R)*np.exp(-t*dl)+body*f(n,80,cut)*np.exp(-t*db)+crack*f(N(len(t)),1500,9000)*np.exp(-t*dc); x*=1-np.exp(-t*5000)
    return hall(x,1.1,tail) if tail else x
for k in range(3): # twin machine gun on the roof
    save(f"gun_mg{k}",boom(.34,62+4*k,1.7,1.3,15,24+3*k,70,0,2600),22050,.92,drive=3.0)
save('gun_cannon0',boom(1.5,41,1.9,1.4,5.5,7.5,42,.35,1500),22050,.96,drive=3.2)
save('blast',boom(1.9,33,2.4,.9,3.6,4.6,20,.35,1200)+0,22050,.96,drive=3.0)
save('shell_load',f(boom(.5,150,.5,.7,30,40,60),200,6000)+np.pad(.8*boom(.25,210,.4,.8,40,60,70),(int(R*.25),0))[:int(R*.5)],22050,.7)
t=T(.5); save('turret_turn',np.sin(2*np.pi*np.cumsum(190+18*np.sin(2*np.pi*4*t))/R)*.5+.3*f(N(len(t)),400,1800),16000,.4,loop=True)
for k in range(2): # .50 anti-materiel rifle, 40 mm launcher, light machine gun
    save(f'gun_fifty{k}',boom(1.1,48+5*k,2.0,1.8,8,11,48,.25,2300),22050,.96,drive=3.4)
    save(f'gun_launcher{k}',boom(.45,95+9*k,1.3,.35,16,20,60,0,1100)+0,22050,.85,drive=1.8)
    save(f'gun_lmg{k}',boom(.22,78+6*k,1.5,1.3,24,34,80,0,3000),22050,.9,drive=2.8)
