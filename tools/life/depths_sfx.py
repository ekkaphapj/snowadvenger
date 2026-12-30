"""Voices of what lives in the caves, the singing crystals, and the caves themselves. All synthesised.
    python3 tools/life/depths_sfx.py [folder]"""
import sys, os, types
D=os.path.dirname(os.path.abspath(__file__)); out=sys.argv[1] if len(sys.argv)>1 else os.path.join(D,'../../assets/audio/')
h=types.ModuleType('h'); h.__dict__['__file__']=os.path.join(D,'horror_sfx.py'); sys.argv=['x',out]
src=open(os.path.join(D,'horror_sfx.py')).read(); exec(src.split('# the stalker: dry clicks')[0],h.__dict__)
np=h.np; T=h.T; f=h.f; N=h.N; R=h.R; voice=h.voice; hall=h.hall; save=h.save; g=h.g; M=h.M; crackle=h.crackle
# ice weavers: many small hard feet, and a hiss through fangs
t=T(1.1); x=np.zeros(len(t))
for k in range(34):
    at=.02+g.random()*.95; q=np.clip(t-at,0,None); x+=(t>=at)*g.uniform(.3,1)*np.sin(2*np.pi*g.uniform(1900,4200)*q)*np.exp(-q*g.uniform(260,520))
save('weaver_chitter',hall(x,.8,.4),22050,.7)
t=T(1.0); u=t; save('weaver_hiss',hall(f(N(len(t)),2400,9000)*np.interp(u,(0,.06,.5,1),(0,1,.6,0))*(1+.8*np.sin(2*np.pi*46*t))+.5*voice(1.0,((0,420),(.2,760),(1,300)),((1400,700,1),(3000,1200,.7)),1.2,.9,((0,0),(.05,1),(1,0)),.14),.8,.4),22050,.85,drive=1.6)
# the queen: a woman's voice, twice, a little apart, over something much larger
def q(d,p): return sum(voice(d,tuple((a,b*k) for a,b in p),((800,220,1),(1250,260,.8),(2900,700,.5)),.5,.35,((0,0),(.08,.9),(.7,.8),(1,0)),.045) for k in (1,1.047,1.5))
save('queen_scream',hall(q(2.3,((0,360),(.25,840),(.55,980),(1,300)))+.8*voice(2.3,((0,58),(.3,86),(1,40)),M,1.3,.4,((0,0),(.1,1),(1,0)),.08,1.0),2.0,.5),22050,.93,drive=2.2)
t=T(3.4); u=t/3.4; p=np.interp(u,(0,.2,.4,.6,.8,1),(330,392,370,294,311,247)); x=sum(a*np.sin(2*np.pi*np.cumsum(p*k*(1+.009*np.sin(2*np.pi*5.3*t+k)))/R) for k,a in ((1,1),(2,.35),(3,.12),(1.059,.45))); save('queen_song',hall((x+.35*f(N(len(t)),900,2600))*np.interp(u,(0,.15,.85,1),(0,1,.8,0)),2.6,.75,3000),22050,.8)
# the watcher: stone dragged over stone, and the breath you hear when it stands behind you
t=T(1.3); am=np.abs(f(N(len(t)),b=14))**.7; am=am/am.max(); save('watcher_scrape',hall(f(N(len(t)),90,700)*am*1.6+.7*f(N(len(t)),1400,3600)*am**2+.4*crackle(1.3,40,400,2200,.6),1.0,.4),22050,.9,drive=1.8)
t=T(2.0); u=t/2; save('watcher_sting',hall(sum(np.sin(2*np.pi*np.cumsum(k*(1+.03*u*(j%2)))/R) for j,k in enumerate((196,207.6,277,293.7,415,440)))*np.interp(u,(0,.03,.2,1),(0,1,.5,0))+f(N(len(t)),3000,8000)*np.exp(-t*9)*2,2.4,.6),22050,.88,drive=1.5)
# the listener: clicks that come back from the walls, then a throat like a pipe organ
t=T(1.6); x=np.zeros(len(t))
for k,at in enumerate((.02,.10,.17,.23,.28,.32,.355,.385)): s=np.clip(t-at,0,None); x+=(t>=at)*np.sin(2*np.pi*(2600-900*np.exp(-s*90))*s)*np.exp(-s*150)
save('listener_click',hall(x,1.6,.75),22050,.8)
x=voice(2.4,((0,48),(.2,92),(.5,78),(1,36)),((240,160,1),(560,220,1),(1300,420,.6),(2700,900,.35)),1.5,.6,((0,0),(.06,1),(.6,.9),(1,0)),.10,1.1)+.4*voice(2.4,((0,900),(.3,1500),(1,700)),((1800,600,1),(3600,900,.6)),.4,.7,((0,0),(.1,.8),(.6,.5),(1,0)),.08); save('listener_roar',hall(x,1.8,.5),22050,.94,drive=2.4)
t=T(2.2); u=t/2.2; save('listener_breath',hall(f(N(len(t)),260,1500)*np.interp(u,(0,.3,.45,.55,.85,1),(0,1,.05,.0,.9,0))+.25*voice(2.2,((0,52),(1,46)),M,.8,1.2,((0,0),(.3,1),(.45,0),(.6,0),(.8,.9),(1,0)),.05),1.0,.4),16000,.7)
# four crystals, a wrong note, a heart of ice
for k,p in enumerate((293.66,369.99,440.0,587.33)):
    t=T(2.0); x=sum(a*np.sin(2*np.pi*p*m*t+m)*np.exp(-t*d) for m,a,d in ((1,1,1.6),(2.01,.5,2.4),(2.99,.34,3.4),(4.16,.25,5),(5.43,.16,7),(6.8,.1,9))); save(f'crystal{k}',hall(x*(1-np.exp(-t*400)),2.2,.55,5000),22050,.8)
t=T(1.4); save('crystal_wrong',hall(sum(np.sin(2*np.pi*p*t*(1-.05*t)) for p in (185,196,277,293))*np.exp(-t*2.6)+crackle(1.4,20,900,4200,1.5)*.7,1.4,.5),22050,.88,drive=1.6)
t=T(2.4); x=0
for at,a in ((.0,1),(.26,.75),(1.2,1),(1.46,.75)): s=np.clip(t-at,0,None); x=x+a*(t>=at)*np.sin(2*np.pi*(46+30*np.exp(-s*30))*s)*np.exp(-s*11)
save('ice_heart',x+.12*sum(np.sin(2*np.pi*p*t) for p in (440,659.3,880))*(.6+.4*np.sin(2*np.pi*t/1.2)),22050,.85,loop=True)
# the cave: water falling a long way, wind in a throat of ice, and the whole thing coming down
t=T(9.0); u=t/9; x=.55*f(N(len(t)),40,190)*(.6+.4*np.sin(2*np.pi*u*2))+.10*sum(np.sin(2*np.pi*p*t+j)*(.5+.5*np.sin(2*np.pi*u*(j+1)+j)) for j,p in enumerate((73.4,110,146.8,155.6)))
for k in range(9): at=.2+k*.93+g.random()*.3; s=np.clip(t-at,0,None); p=g.uniform(900,2300); x=x+(t>=at)*.35*np.sin(2*np.pi*p*(1+.5*np.exp(-s*60))*s)*np.exp(-s*26)
save('cave_loop',hall(x,2.0,.35),16000,.7,loop=True)
t=T(6.0); u=t/6; save('cave_fall',(f(N(len(t)),22,140)*2.2+crackle(6.0,220,120,1500,.0)*.8)*(.75+.25*np.sin(2*np.pi*u*3)),16000,.92,drive=1.8,loop=True)
t=T(3.4); u=t/3.4; save('gate_open',hall((f(N(len(t)),30,210)*2.0+.6*f(N(len(t)),500,1500)*np.abs(np.sin(2*np.pi*7*t))**8)*np.interp(u,(0,.1,.85,1),(0,1,.9,0))+crackle(3.4,70,200,2600,.3)+sum(np.sin(2*np.pi*p*t) for p in (146.8,220,293.7))*np.interp(u,(0,.4,.8,1),(0,.0,.5,0)),1.6,.4),22050,.94,drive=2.0)
t=T(1.2); save('web_snap',hall(np.sin(2*np.pi*np.cumsum(260+900*np.exp(-t*30))/R)*np.exp(-t*14)+f(N(len(t)),1200,6000)*np.exp(-t*24),.6,.3),22050,.8)
