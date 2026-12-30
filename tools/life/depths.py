# What lives in the caves under the ice: the ice weaver, its queen, the watcher and the listener.
# Usage: depths.py <out dir> <names...>      (built on horrors.py; forward is -y, z is up, metres)
import sys, os, math, numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import horrors as H, beasts as B
from horrors import *
B.OUT=sys.argv[1]
R=np.random.default_rng(29)
nz=lambda v: np.array(v,float)/np.linalg.norm(v)
# ---------------------------------------------------------------- legs of a spider: (angle from straight ahead, knee, foot) for each pair
LEGS=[(34,.50,.60,1.02,1.32),(70,.52,.66,1.08,1.18),(108,.52,.64,1.05,1.18),(146,.52,.62,1.00,1.42)]
def spider_legs(b,L,E,par,c,k=1.,col='claw2',fur=True):
    out=[]
    for s,n in ((1,'L'),(-1,'R')):
        for i,(ang,r0,_,zk,rf) in enumerate(LEGS):
            a=math.radians(ang); d=np.array([math.sin(a)*s,-math.cos(a),0]); o=np.array(c)+d*.16*k; h=o+d*.20*k+[0,0,.03]; kn=np.array(c)*[1,1,0]+d*r0*1.25*k+[0,0,zk*k]; an=np.array(c)*[1,1,0]+d*rf*.86*k+[0,0,.34*k]; ft=np.array(c)*[1,1,0]+d*rf*k+[0,0,.01]
            A,Q,F=f'a{i}{n}',f'b{i}{n}',f'c{i}{n}'; b[A]=(tuple(o),tuple(kn),par); b[Q]=(tuple(kn),tuple(an),A); b[F]=(tuple(an),tuple(ft),Q)
            L+=[P(A,o,h,.075*k,.070*k,.06*k),P(A,h,kn,.058*k,.040*k,.04*k),P(A,kn-[0,0,.01],kn+[0,0,.03*k],.052*k,.046*k,.03*k),P(Q,kn,an,.040*k,.026*k,.02*k),P(F,an,ft+[0,0,.05*k],.028*k,.013*k,.02*k)]
            E.append(claw(F,an*.12+ft*.88,ft+[0,0,.03*k]+d*.03*k,ft+d*.06*k,.016*k,col))
            u=nz(kn-h)
            for j in range(4): q=h*(1-j/4)+kn*j/4; E.append(spike(A,q+[0,0,.03*k],np.array([0,0,1])+d*.3,(.10+.05*((j*3+i)%3))*k,.014*k,'ice',.1,4))
            for j in range(3): q=kn*(1-j/3-.1)+an*(j/3+.1); E.append(icicle(Q,q-[0,0,.02*k],(.06+.05*((j+i)%2))*k,.010*k))
            if fur:
                for j in range(5): q=kn*(1-j/5)+an*j/5; L.append(tuft(Q,q,d*.6+np.array([0,0,-.8]),(.09+.03*(j%2))*k,.018*k,.02*k))
            out.append((A,Q,F,d,i,s))
    return out
def gait(legs,A,lift,sp=1):  # two groups of four, always half of them on the ground
    def f(t):
        r={}
        for a,q,c,d,i,s in legs:
            x=t+(.5 if (i+(s>0))%2 else 0)+i*.04; sw=C(x)*A*s; up=max(0,-S(x))*lift; ax=np.cross(d,[0,0,1.]); r[a]=(ax[0]*up,ax[1]*up,sw); r[q]=(-ax[0]*up*.6,-ax[1]*up*.6,0)
        return r
    return f
def rear(legs,u,front=2,wide=0.):   # the front pairs come off the ground
    r={}
    for a,q,c,d,i,s in legs:
        ax=np.cross(d,[0,0,1.])
        if i<front: k=u*(62-22*i); r[a]=(ax[0]*k,ax[1]*k,-s*wide*u); r[q]=(ax[0]*k*.35,ax[1]*k*.35,0)
        else: r[a]=(-ax[0]*6*u,-ax[1]*6*u,0)
    return r
def curl(legs,u):
    r={}
    for a,q,c,d,i,s in legs: ax=np.cross(d,[0,0,1.]); r[a]=(ax[0]*46*u,ax[1]*46*u,0); r[q]=(-ax[0]*96*u,-ax[1]*96*u,0); r[c]=(-ax[0]*50*u,-ax[1]*50*u,0)
    return r
def ice_skin(v,dark=(.10,.12,.17),pale=(.42,.50,.60),amt=.6):
    c=mixc(dark,pale,.25+.9*fbm(v,(9,9,9))); up=np.clip(fbm(v,(4,4,4))*1.2+.4,0,1)*amt; return c*(1-up[:,None])+np.array((.78,.86,.92))*up[:,None]
def weaver():
    b={'root':((0,0,0),(0,0,.2),None),'body':((0,.12,.62),(0,-.26,.60),'root'),'abd':((0,.16,.66),(0,1.0,.86),'body'),'head':((0,-.26,.60),(0,-.52,.56),'body'),'jawL':((.07,-.44,.55),(.07,-.60,.34),'head'),'jawR':((-.07,-.44,.55),(-.07,-.60,.34),'head')}
    L=[P('body',(0,.14,.62),(0,-.18,.62),.17,.20,.08,sq=(1.15,1,.8)),P('head',(0,-.24,.62),(0,-.42,.59),.155,.125,.06,sq=(1.1,1,.9)),P('abd',(0,.20,.66),(0,.34,.70),.07,.12,.06),P('abd',(0,.46,.76),(0,.80,.86),.27,.30,.12),P('abd',(0,.80,.86),(0,1.14,.80),.30,.10,.10),P('abd',(0,1.12,.80),(0,1.26,.74),.07,.02,.05)]
    E=[]; legs=spider_legs(b,L,E,'body',(0,-.02,.60))
    for s,n in ((1,'L'),(-1,'R')):
        L+=[P('jaw'+n,(.075*s,-.44,.56),(.085*s,-.55,.46),.062,.046,.04)]; E.append(claw('jaw'+n,(.085*s,-.55,.47),(.10*s,-.64,.38),(.03*s,-.60,.22),.030,'bone'))
        for x,z,r in ((.045,.655,.028),(.105,.665,.021),(.135,.615,.016),(.060,.605,.014)): E.append(('head',)+ball((x*s,-.535+.22*x+(.02 if z<.62 else .0),z),r,7,5)+('eye_blue',))
        for i in range(9): L.append(tuft('head',(s*R.uniform(.02,.13),-.40+R.uniform(0,.2),.70),(s*.3,.5,.8),R.uniform(.08,.16),.018,.02))
    for i in range(26): # crystals growing out of its back
        a=R.uniform(-1.2,1.2); y=R.uniform(.42,1.08); r=.27*math.sqrt(max(.1,1-((y-.75)/.45)**2)); q=(r*math.sin(a),y,.82+r*math.cos(a)*.9); E.append(spike('abd',q,(math.sin(a)*.9,.45,math.cos(a)),R.uniform(.10,.34)*(1.25-abs(a)*.5),.032,'ice',.08,5))
    def col(v): c=ice_skin(v); m=np.clip(1-np.abs(fbm(v,(7,7,7),2))/.06,0,1)*(v[:,1]>.35); c=c*(1-.6*m[:,None]); return frost(v,c,.55,.2)
    def glow(v): m=np.clip(1-np.abs(fbm(v,(6,6,6),2))/.055,0,1)*np.clip((v[:,1]-.34)/.12,0,1); return m[:,None]*np.array((.10,.75,1.0))
    def idle(t): return {'body':(0,0,0,0,0,.02*S(t)),'abd':(-5*S(t),0,3*S(t+.2)),'head':(3*S(2*t),0,8*S(t)),'jawL':(0,0,8*S(3*t)),'jawR':(0,0,-8*S(3*t)),**{l[0]:(0,0,2.5*S(t+l[4]*.23+(l[5]>0)*.4)) for l in legs}}
    def move(A,lift,bob): g=gait(legs,A,lift); return lambda t:{**g(t),'body':(2*S(2*t),0,0,0,0,bob*S(2*t)),'abd':(6*S(2*t+.2),0,5*S(t)),'jawL':(0,0,6),'jawR':(0,0,-6)}
    def attack(t): w=ramp(t,.0,.36)-ramp(t,.40,.54); h=ramp(t,.40,.54)-ramp(t,.68,.95); u=w-.35*h; return {'body':(-26*w+14*h,0,0,0,.16*w-.42*h,.14*w+.02*h),'abd':(18*w-10*h,0,0),'jawL':(0,0,30*w-10*h),'jawR':(0,0,-30*w+10*h),**rear(legs,u)}
    def roar(t): u=bump(t,0,1)**.45; return {'body':(-24*u,0,0,0,.10*u,.16*u),'abd':(20*u,0,0),'jawL':(0,0,34*u),'jawR':(0,0,-34*u),**rear(legs,u*(1+.10*S(6*t)),2,8)}
    def die(t): k=ramp(t,.0,.45); u=ramp(t,.25,.9); return {'root':(0,178*k,0,0,0,.92*k-.30*u*.6),'abd':(-14*u,0,0),'head':(-20*u,0,0),**curl(legs,u)}
    make('weaver',L,b,E,col,glow,lambda X:-.010*fbm(X,(24,24,24),3),.0105,5200,1024,{'idle':(2.6,idle),'walk':(.9,move(15,16,.012)),'run':(.46,move(25,24,.03)),'attack':(.85,attack),'roar':(1.3,roar),'die':(1.1,die)},.045)
# ---------------------------------------------------------------- the queen: a gaunt pale body grown out of an ice weaver
def queen():
    b={'root':((0,0,0),(0,0,.2),None),'body':((0,.16,.70),(0,-.28,.70),'root'),'abd':((0,.20,.74),(0,1.4,1.10),'body'),'waist':((0,-.30,.74),(0,-.36,1.12),'body'),'chest':((0,-.36,1.12),(0,-.36,1.60),'waist'),'neck':((0,-.36,1.60),(0,-.42,1.78),'chest'),'head':((0,-.42,1.78),(0,-.48,2.05),'neck'),'jaw':((0,-.46,1.80),(0,-.58,1.72),'head'),'v0':((0,-.24,1.66),(0,.02,1.20),'chest'),'v1':((0,.02,1.20),(0,.26,.95),'v0')}
    L=[P('body',(0,.18,.70),(0,-.24,.70),.22,.25,.1,sq=(1.15,1,.8)),P('abd',(0,.26,.74),(0,.44,.82),.10,.17,.08),P('abd',(0,.66,.98),(0,1.20,1.16),.42,.50,.16),P('abd',(0,1.20,1.16),(0,1.72,1.00),.50,.16,.14),P('abd',(0,1.70,1.0),(0,1.94,.90),.10,.02,.06),
       P('waist',(0,-.28,.76),(0,-.35,1.10),.17,.095,.10,sq=(1.15,1,1)),P('chest',(0,-.35,1.10),(0,-.36,1.42),.10,.165,.10,sq=(1.15,1,1)),P('chest',(-.17,-.36,1.55),(.17,-.36,1.55),.085,.085,.08),P('neck',(0,-.36,1.58),(0,-.42,1.80),.058,.05,.05),P('head',(0,-.42,1.92),(0,-.45,2.00),.112,.105,.05),P('head',(0,-.49,1.88),(0,-.53,1.80),.075,.045,.05),P('jaw',(0,-.48,1.80),(0,-.55,1.735),.050,.028,.03),
       P(None,(.044,-.60,1.925),(.046,-.52,1.925),.030,.026,.015,True),P(None,(-.044,-.60,1.925),(-.046,-.52,1.925),.030,.026,.015,True),P(None,(0,-.64,1.785),(0,-.50,1.795),.030,.022,.015,True)]
    E=[]; legs=spider_legs(b,L,E,'body',(0,-.02,.68),1.12)
    for i in range(9): # ribs and backbone
        z=1.18+.036*i; r=.125+.035*math.sin(i/8*math.pi)
        for s in (1,-1): L+=chain('chest',[(s*r*math.sin(q)*1.05,-.36-r*math.cos(q),z+.05*q/3) for q in np.linspace(.35,2.7,6)],[.013]*5+[.006],.012)
    for i in range(12): E.append(spike('chest' if i>5 else 'waist',(0,-.24+.004*i,.84+.066*i),(R.uniform(-.2,.2),1,.5),.10+.05*(i%3),.018,'ice',.1,4))
    for a,l in zip(np.linspace(-2.2,2.2,11),(.30,.44,.36,.56,.46,.74,.46,.56,.36,.44,.30)): E.append(spike('head',(.105*math.sin(a),-.44-.09*math.cos(a),2.01),(math.sin(a)*.62,-math.cos(a)*.18+.12,1),l,.026,'ice',.05,6))
    for s,n in ((1,'L'),(-1,'R')):
        p=[np.array(q)*[s,1,1] for q in ((.21,-.36,1.55),(.50,-.20,1.20),(.56,-.70,1.02),(.56,-.84,1.00))]
        for k,(nm,par) in enumerate((('u'+n,'chest'),('f'+n,'u'+n),('h'+n,'f'+n))): b[nm]=(p[k],p[k+1] if k<2 else p[3]+[0,-.22,-.04],par)
        L+=[P('u'+n,p[0],p[1],.052,.034,.05),P('f'+n,p[1],p[2],.036,.024,.02),P('h'+n,p[2],p[3],.028,.038,.02),P('chest',(.09*s,-.46,1.42),(.10*s,-.44,1.34),.05,.03,.05)]
        for i in range(4): o=i-1.5; a0=p[3]+[o*.022*s,-.02,0]; E.append(claw('h'+n,a0,a0+[o*.03*s,-.13,.03],a0+[o*.028*s,-.30+.03*abs(o),-.07],.015,'claw2'))
        E.append(('head',)+ball((.045*s,-.532,1.925),.016,7,5)+('eye_blue',))
        E.append(claw('jaw',(.034*s,-.55,1.76),(.07*s,-.64,1.72),(.012*s,-.63,1.62),.014,'bone'))
        for i in range(5): E.append(icicle('f'+n,p[1]*(1-i/5)+p[2]*i/5,R.uniform(.06,.16),.008))
        for i in range(26): # hair like torn web
            x=s*R.uniform(.01,.10); e=(x*R.uniform(1.4,4.5),R.uniform(-.16,.30),R.uniform(.92,1.5)); L+=chain(lambda m_: 'head' if m_[2]>1.8 else 'v0' if m_[2]>1.25 else 'v1',curve((x,-.36,2.0),(x*1.8,-.18,1.85),e,7),[.020,.022,.019,.016,.013,.009,.004],.015)
    for i in range(44):
        a=R.uniform(-1.35,1.35); y=R.uniform(.55,1.65); r=.47*math.sqrt(max(.08,1-((y-1.05)/.72)**2)); q=(r*math.sin(a),y,1.10+r*math.cos(a)*.9); E.append(spike('abd',q,(math.sin(a)*.9,.5,math.cos(a)),R.uniform(.16,.60)*(1.25-abs(a)*.5),.045,'ice',.08,5))
    for i in range(16): a=R.uniform(-1,1); y=R.uniform(.7,1.6); L.append(P('abd',(a*.34,y,.80),(a*.36,y,.74),.10,.08,.05)) # eggs under the skin
    def col(v):
        c=ice_skin(v,(.07,.08,.13),(.34,.40,.52)); up=np.clip((v[:,2]-1.02)/.12,0,1)*(v[:,1]<-.05)*1.; skin=mixc((.74,.80,.84),(.40,.44,.54),.35+.8*fbm(v,(10,10,5))); c=c*(1-up[:,None])+skin*up[:,None]
        e=np.clip(near(v,(.045,-.55,1.925),.040)+near(v,(-.045,-.55,1.925),.040)+near(v,(0,-.57,1.785),.036),0,1); return frost(v,c*(1-.93*e[:,None]),.4,.2)
    def glow(v): m=np.clip(1-np.abs(fbm(v,(4.5,4.5,4.5),2))/.055,0,1)*np.clip((v[:,1]-.42)/.15,0,1); w=np.clip(1-np.abs(fbm(v,(9,9,4),2))/.03,0,1)*(v[:,2]>1.1)*(v[:,2]<1.6)*(v[:,1]<-.2)*.6; return m[:,None]*np.array((.62,.22,1.0))+w[:,None]*np.array((.2,.7,1.0))
    hair=lambda t,a:{'v0':(4*a*S(t),0,4*a*S(t+.2)),'v1':(9*a*S(t-.15),0,8*a*S(t))}
    def idle(t): return {'body':(0,0,0,0,0,.02*S(t)),'abd':(-4*S(t),0,2*S(t+.2)),'waist':(4*S(t),0,5*S(t+.1)),'chest':(-3*S(t+.1),0,5*S(t)),'head':(5*S(t),12*S(t+.3),8*S(t)),'uL':(-8*S(t),8*S(t),0),'uR':(-8*S(t+.2),-8*S(t),0),'fL':(-10*S(t+.1),0,0),'fR':(-10*S(t+.4),0,0),'jaw':(6+6*S(2*t),0,0),**hair(t,1),**{l[0]:(0,0,2*S(t+l[4]*.23+(l[5]>0)*.4)) for l in legs}}
    def move(A,lift,k): g=gait(legs,A,lift); return lambda t:{**g(t),'body':(2*S(2*t),0,0,0,0,.02*S(2*t)),'abd':(4*S(2*t+.2),0,4*S(t)),'waist':(12*k+3*S(2*t),0,4*S(t)),'head':(-12*k,0,0),'uL':(-46*k,14,0),'uR':(-46*k,-14,0),'fL':(-20*k,0,0),'fR':(-20*k,0,0),'jaw':(18*k,0,0),**hair(2*t,1.4)}
    def attack(t): w=ramp(t,.0,.38)-ramp(t,.42,.55); h=ramp(t,.42,.55)-ramp(t,.70,.96); return {'body':(-14*w+8*h,0,0,0,.14*w-.40*h,.10*w),'abd':(12*w,0,0),'waist':(-20*w+30*h,0,0),'chest':(-14*w+16*h,0,0),'head':(10*w-20*h,0,0),'jaw':(34*w,0,0),'uL':(-120*w-60*h,24*w,0),'uR':(-120*w-60*h,-24*w,0),'fL':(-30*w,0,0),'fR':(-30*w,0,0),**hair(2*t,2),**rear(legs,w-.3*h)}
    def roar(t): u=bump(t,0,1)**.45; return {'body':(-16*u,0,0,0,.06*u,.14*u),'abd':(16*u,0,0),'waist':(-14*u,0,0),'chest':(-18*u,0,0),'head':(-22*u,10*S(7*t)*u,0),'jaw':(48*u,0,0),'uL':(-50*u,72*u,0),'uR':(-50*u,-72*u,0),'fL':(-30*u,0,0),'fR':(-30*u,0,0),**hair(3*t,2),**rear(legs,u*(1+.08*S(6*t)),2,10)}
    def die(t): k=ramp(t,.05,.5); u=ramp(t,.4,.95); return {'root':(0,24*u,0,0,0,-.42*k),'abd':(-12*k,0,0),'waist':(-30*k+92*u,0,10*u),'chest':(-20*k+30*u,0,0),'head':(-30*k+50*u,0,20*u),'jaw':(40*k,0,0),'uL':(-60*k+20*u,60*k-40*u,0),'uR':(-60*k+20*u,-60*k+40*u,0),**hair(t,1),**curl(legs,.62*k+.1*u)}
    make('queen',L,b,E,col,glow,lambda X:-.008*fbm(X,(26,26,26),3),.0135,8600,1024,{'idle':(3.4,idle),'walk':(1.2,move(13,14,.6)),'run':(.64,move(22,20,1.2)),'attack':(1.2,attack),'roar':(2.0,roar),'die':(2.4,die)},.045)
# ---------------------------------------------------------------- the watcher: a tall stone figure that moves when nobody looks
def watcher():
    b={'root':((0,0,0),(0,0,.2),None),'body':((0,.02,1.15),(0,.02,1.60),'root'),'chest':((0,.02,1.60),(0,-.02,2.20),'body'),'neck':((0,-.02,2.20),(0,-.08,2.40),'chest'),'head':((0,-.08,2.40),(0,-.10,2.86),'neck')}
    L=[P('body',(0,.03,1.10),(0,.02,1.60),.20,.13,.1),P('chest',(0,.02,1.60),(0,.0,2.02),.13,.21,.1,sq=(1.15,.85,1)),P('chest',(-.24,.02,2.14),(.24,.02,2.14),.095,.095,.08),P('neck',(0,.0,2.18),(0,-.07,2.44),.062,.055,.06),P('head',(0,-.07,2.56),(0,-.08,2.76),.120,.130,.05,sq=(.9,1.05,1)),P('head',(0,-.12,2.50),(0,-.13,2.44),.075,.040,.05),
       P(None,(0,-.30,2.78),(0,-.27,2.46),.012,.010,.004,True)]
    E=[]
    for i in range(34): # the pleats of its robe
        a=i*TAU/34; r0=.135+.02*math.cos(3*a); r1=.44+.05*math.sin(5*a); pts=[(r*math.cos(a),.03+r*math.sin(a)*.92,z) for r,z in ((r0,1.52),(r0+.04,1.20),(.26+.03*math.sin(4*a),.72),(r1*.86,.30),(r1,.02))]; L+=chain(lambda m_: 'body' if m_[2]>.95 else 'root',pts,[.026,.034,.046,.052,.056],.030)
    for s,n in ((1,'L'),(-1,'R')):
        p=[np.array(q)*[s,1,1] for q in ((.29,.02,2.13),(.44,.12,1.58),(.40,-.34,1.24),(.40,-.48,1.22))]
        for k,(nm,par) in enumerate((('u'+n,'chest'),('f'+n,'u'+n),('h'+n,'f'+n))): b[nm]=(p[k],p[k+1] if k<2 else p[3]+[0,-.24,-.02],par)
        L+=[P('u'+n,p[0],p[1],.078,.052,.06),P('f'+n,p[1],p[2],.055,.036,.03),P('h'+n,p[2],p[3],.040,.050,.03)]
        for i in range(7): t=i/7; q=p[0]*(1-t)+p[1]*t; L.append(P('u'+n,q+[0,.03,0],q+[0,.10+.03*(i%2),-.34],.050,.018,.05))
        for i in range(6): t=i/6; q=p[1]*(1-t)+p[2]*t; L.append(P('f'+n,q,q+[0,.05,-.40+.04*(i%3)],.042,.014,.04))
        for i in range(4): o=i-1.5; a0=p[3]+[o*.028*s,-.02,0]; pts=curve(a0,a0+[o*.03*s,-.13,.03],a0+[o*.034*s,-.27+.03*abs(o),-.05],4); L+=chain('h'+n,pts,[.017,.015,.011,.004],.012)
        for k,(z,l,dx) in enumerate(((2.78,.62,.75),(2.70,.42,1.1),(2.60,.30,1.3))): # a rack of stone branches
            a=(.10*s,-.04,z); m=(s*(.10+.34*l*dx),.04,z+.42*l); e=(s*(.10+.30*l*dx),-.02,z+1.0*l); L+=chain('head',curve(a,m,e,6),[.034,.030,.024,.019,.013,.004],.02); mid=curve(a,m,e,6)[3]; L+=chain('head',[mid,mid+[s*.10*l,-.10*l,.26*l]],[.017,.004],.015)
    def col(v):
        c=mixc((.36,.39,.42),(.13,.14,.17),.35+.9*fbm(v,(5,5,5))); vein=np.clip(1-np.abs(fbm(v,(3,3,3),2))/.03,0,1); c=c*(1-.6*vein[:,None])+np.array((.62,.68,.72))*.6*vein[:,None]; low=np.clip(1-v[:,2]/.9,0,1); c=c*(1-.35*low[:,None]); return frost(v,c,.5,.9)
    def glow(v): m=np.clip(1-np.abs(v[:,0])/.012,0,1)*(v[:,1]<-.14)*(v[:,2]>2.44)*(v[:,2]<2.82); return m[:,None]*np.array((1.0,.16,.06))
    def idle(t): return {'head':(8,0,0),'uL':(8,-6,0),'uR':(8,6,0),'fL':(-16,0,-30),'fR':(-16,0,30)}
    def glide(k): return lambda t:{'root':(5*k,0,0),'chest':(6*k,0,4*S(t)),'head':(-12*k,14*S(t),0),'uL':(-62*k,10,0),'uR':(-88*k,-10,0),'fL':(-14*k,0,0),'fR':(10*k,0,0),'hL':(-10,0,0),'hR':(-14,0,0)}
    def attack(t): w=ramp(t,.0,.30)-ramp(t,.34,.46); h=ramp(t,.34,.46)-ramp(t,.70,.97); return {'root':(-4*w+12*h,0,0,0,-.42*h,0),'chest':(-10*w+18*h,0,0),'head':(-10*w,16*w,0),'uL':(-104*w-70*h,20*w-14*h,0),'uR':(-104*w-70*h,-20*w+14*h,0),'fL':(-20*w,0,0),'fR':(-20*w,0,0)}
    def roar(t): u=bump(t,0,1)**.4; return {'chest':(-12*u,0,0),'head':(-24*u,20*S(9*t)*u,0),'uL':(-40*u,64*u,0),'uR':(-40*u,-64*u,0),'fL':(-40*u,0,0),'fR':(-40*u,0,0)}
    def die(t): u=ramp(t,.1,.62); k=ramp(t,.62,.7); return {'root':(86*u,0,0,0,-.2*u,.16*u),'head':(-30*k,0,26*k,0,-.2*k,0),'uL':(-60*u,30*u,0),'uR':(-20*u,-20*u,0)}
    make('watcher',L,b,E,col,glow,lambda X:-.007*fbm(X,(18,18,18),3)-.012*(fbm(X,(6,6,6),2)>.55),.0115,6400,1024,{'idle':(3.0,idle),'walk':(1.6,glide(.7)),'run':(.8,glide(1.15)),'attack':(.95,attack),'roar':(1.4,roar),'die':(1.3,die)},.05)
# ---------------------------------------------------------------- the listener: no eyes, all ears
def listener():
    b={'root':((0,0,0),(0,0,.2),None),'body':((0,.55,1.30),(0,1.15,1.05),'root'),'chest':((0,.55,1.35),(0,-.40,1.62),'body'),'neck':((0,-.45,1.62),(0,-.88,1.56),'chest'),'head':((0,-.88,1.56),(0,-1.46,1.40),'neck'),'jaw':((0,-.96,1.42),(0,-1.44,1.22),'head'),'earL':((.16,-.92,1.66),(.62,-.62,2.14),'head'),'earR':((-.16,-.92,1.66),(-.62,-.62,2.14),'head')}
    L=[P('body',(0,1.10,1.02),(0,.70,1.22),.20,.22,.14),P('body',(0,.72,1.24),(0,.35,1.42),.19,.21,.14),P('chest',(0,.30,1.40),(0,-.35,1.54),.27,.38,.16,sq=(1.1,1,1)),P('chest',(-.34,-.34,1.62),(.34,-.34,1.62),.20,.20,.14),P('neck',(0,-.44,1.62),(0,-.88,1.58),.21,.17,.12),P('head',(0,-.92,1.60),(0,-1.18,1.55),.20,.185,.08,sq=(1,1,.9)),P('head',(0,-1.18,1.52),(0,-1.44,1.42),.165,.095,.08,sq=(1.15,1,.85)),P('jaw',(0,-.98,1.40),(0,-1.40,1.23),.12,.060,.05,sq=(1.35,1,.8))]
    E=[]
    for i in range(12): L.append(P('body' if i<5 else 'chest' if i<10 else 'neck',(0,1.02-.155*i,1.24+.058*i-.0*(i>8)),(0,1.06-.155*i,1.34+.058*i),.060,.020,.05))
    for s,n in ((1,'L'),(-1,'R')):
        b[f'fu{n}']=((.40*s,-.36,1.62),(.78*s,-.10,.98),'chest'); b[f'fl{n}']=((.78*s,-.10,.98),(.70*s,-.66,.22),f'fu{n}'); b[f'fp{n}']=((.70*s,-.66,.20),(.70*s,-.98,.05),f'fl{n}')
        b[f'hu{n}']=((.20*s,1.02,1.02),(.44*s,.66,.60),'body'); b[f'hl{n}']=((.44*s,.66,.60),(.38*s,1.24,.30),f'hu{n}'); b[f'hp{n}']=((.38*s,1.24,.28),(.38*s,.98,.05),f'hl{n}')
        L+=[P(f'fu{n}',(.38*s,-.36,1.62),(.78*s,-.10,.98),.205,.110,.12),P(f'fl{n}',(.78*s,-.10,.98),(.70*s,-.66,.22),.125,.078,.05),P(f'fp{n}',(.70*s,-.68,.18),(.70*s,-.88,.09),.085,.090,.05),P(f'hu{n}',(.18*s,1.02,1.02),(.44*s,.66,.60),.185,.105,.10),P(f'hl{n}',(.44*s,.66,.60),(.38*s,1.24,.30),.100,.060,.04),P(f'hp{n}',(.38*s,1.22,.26),(.38*s,1.02,.08),.060,.065,.04)]
        for i in range(4):
            o=(i-1.5)
            for bn,x,y,l in ((f'fp{n}',.70*s,-.90,.36),(f'hp{n}',.38*s,.98,.20)): q=(x+o*.060,y,.085); t=(x+o*.105,y-l*.62,.065); L.append(P(bn,q,t,.040,.028,.03)); E.append(claw(bn,t,(t[0]+o*.02,t[1]-l*.35,.12),(t[0]+o*.03,t[1]-l*.72,.0),.026))
        root=np.array((.14*s,-.95,1.66)) # the ears: a fan of long bones with skin between them
        tips=[np.array((s*x,y,z)) for x,y,z in ((.34,-1.02,2.34),(.58,-.86,2.30),(.78,-.62,2.12),(.86,-.38,1.84),(.76,-.22,1.56))]
        for j,tp in enumerate(tips): L+=chain('ear'+n,curve(root,root*.45+tp*.55+[0,-.05,.04],tp,6),[.040,.030,.024,.019,.014,.006],.03)
        for j in range(4):
            for q in np.linspace(.12,.86,8): a=root*(1-q)+tips[j]*q; c=root*(1-q)+tips[j+1]*q; L.append(P('ear'+n,a,c,.0165,.0165,.03))
        for i in range(5): y=-.52-.075*i; L.append(P(None,(.24*s,y,1.70),(.20*s,y-.02,1.46),.016,.014,.012,True)) # gills
        for i in range(11): y=-1.04-.038*i; x=(.178-.0085*i)*s; r=.075+.05*((i*5)%3)/2; E.append(claw('head',(x,y,1.435-.006*i),(x*1.10,y-.02,1.36-r*.4),(x*.96,y,1.40-r*1.7),.0125,'bone')); E.append(claw('jaw',(x*.88,y+.02,1.35-.011*i),(x*1.02,y,1.40-.011*i+r*.5),(x*.92,y+.02,1.36-.011*i+r*1.4),.0125,'bone'))
        for i in range(9): # ribs
            y=-.44+i*.092; h=.355-.013*i; L+=chain('chest',[(s*h*math.sin(q)*1.05,y+.04*q,1.50+h*1.02*math.cos(q)) for q in np.linspace(.45,2.6,6)],[.026]*5+[.012],.022)
    def col(v):
        c=mixc((.72,.66,.66),(.40,.33,.37),.35+.85*fbm(v,(7,7,7))); vein=np.clip(1-np.abs(fbm(v,(6,6,6),2))/.035,0,1); c=c*(1-.45*vein[:,None])+np.array((.30,.16,.30))*.45*vein[:,None]
        ear=((np.abs(v[:,0])>.24)*(v[:,2]>1.60)*(v[:,1]<-.24))*1.; c=c*(1-.5*ear[:,None])+mixc((.62,.36,.38),(.30,.14,.20),.4+.7*fbm(v,(9,9,9)))*.5*ear[:,None]
        m=np.clip(1.4-np.abs((v[:,2]-1.375)-(v[:,1]+1.2)*.28)/.045,0,1)*(v[:,1]<-.98); c=c*(1-.85*m[:,None])+np.array((.12,.02,.04))*.85*m[:,None]; return frost(v,c,.22,.6)
    def glow(v): g=((np.abs(v[:,0])>.13)*(np.abs(v[:,0])<.27)*(v[:,2]>1.42)*(v[:,2]<1.74)*(v[:,1]<-.48)*(v[:,1]>-.86))*np.clip((S_(v[:,1]*13.3+.52)-.55)/.3,0,1); return g[:,None]*np.array((.75,.25,1.0))
    q=B.quad
    ear=lambda t,a,o=0.:{'earL':(10*a*S(t+o),0,16*a*S(2*t+o)+6*a*S(5*t)),'earR':(10*a*S(t+.3+o),0,-16*a*S(2*t+.35+o)-6*a*S(5*t+.2))}
    def idle(t): return {'chest':(2*S(t),0,2*S(t+.1)),'neck':(6*S(t),0,20*S(t)),'head':(5*S(2*t+.2),20*S(t+.25),12*S(t)),'jaw':(6+5*S(2*t),0,0),**ear(t,1)}
    def go(f,a): return lambda t:{**f(t),**ear(t,a),'jaw':(10+8*S(2*t),0,0)}
    def attack(t): w=ramp(t,.03,.36)-ramp(t,.38,.52); h=ramp(t,.38,.52)-ramp(t,.68,.96); return {'body':(-22*w+8*h,0,0,0,.2*w-.6*h,.15*w),'chest':(-16*w+16*h,0,0),'neck':(-14*w+20*h,0,0),'head':(-10*w-8*h,0,0),'jaw':(50*w+10*h,0,0),'fuL':(-78*w-24*h,20*w,0),'fuR':(-78*w-24*h,-20*w,0),'flL':(36*w,0,0),'flR':(36*w,0,0),'huL':(24*w,0,0),'huR':(24*w,0,0),'earL':(-20*w,0,-30*w),'earR':(-20*w,0,30*w)}
    def roar(t): u=bump(t,0,1)**.45; return {'body':(-10*u,0,0),'chest':(-12*u,0,0),'neck':(-20*u,0,6*S(5*t)*u),'head':(-10*u,10*S(8*t)*u,0),'jaw':(56*u,0,0),'earL':(12*u,0,24*u+8*S(12*t)*u),'earR':(12*u,0,-24*u-8*S(12*t)*u)}
    def die(t): u=ramp(t,.05,.72); return {'body':(0,84*u,0,0,0,-.92*u),'neck':(24*u,0,-20*u),'head':(10*u,0,-12*u),'jaw':(40*u,0,0),'fuL':(-30*u,-34*u,0),'fuR':(34*u,-12*u,0),'flL':(50*u,0,0),'huL':(30*u,-20*u,0),'huR':(-26*u,0,0),'earL':(0,0,-40*u),'earR':(0,0,40*u)}
    make('listener',L,b,E,col,glow,lambda X:-.010*fbm(X,(16,16,16),3),.0145,7400,1024,{'idle':(3.6,idle),'walk':(2.0,go(q('walk',1,20,38,0,.03,5),.8)),'run':(.72,go(q('run',1,36,58,9,.10,6),.4)),'attack':(1.1,attack),'roar':(1.9,roar),'die':(1.6,die)},.08)
S_=lambda x:np.sin(2*np.pi*x)
if __name__=='__main__':
    for n in sys.argv[2:]: {'weaver':weaver,'queen':queen,'watcher':watcher,'listener':listener}[n]()
