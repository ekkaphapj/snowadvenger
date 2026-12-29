# The six horrors of the deep ice, sculpted, baked, rigged and animated with the tools of beasts.py.
# Usage: horrors.py <out dir> <names...>      (forward is -y, z is up, metres)
import sys, os, math, numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import beasts as B
from beasts import P,S,C,bump,ramp,tube,ball,fbm,mixc,noise,smin,smax
from skimage.measure import marching_cubes
B.OUT=sys.argv[1]
# Each shape only touches the voxels around it, so hundreds of tatters cost little.
def sculpt(prims,vox,disp):
    ext=lambda p: (np.minimum(p.a,p.b)-max(p.ra,p.rb)*p.sq,np.maximum(p.a,p.b)+max(p.ra,p.rb)*p.sq)
    solid=[p for p in prims if not p.sub]; lo=np.min([ext(p)[0] for p in solid],0)-.1; hi=np.max([ext(p)[1] for p in solid],0)+.1; n=np.ceil((hi-lo)/vox).astype(int); ax=[lo[i]+np.arange(n[i])*vox for i in range(3)]
    V=np.full(n,.5,np.float32)
    for sub in (False,True):
        for p in prims:
            if p.sub!=sub: continue
            a,b=ext(p); m=max(.05,p.k)+vox*3; i0=np.clip(((a-m-lo)/vox).astype(int),0,n); i1=np.clip(((b+m-lo)/vox).astype(int)+1,0,n); s=tuple(slice(x,y) for x,y in zip(i0,i1))
            if any(x>=y for x,y in zip(i0,i1)): continue
            X=np.stack(np.meshgrid(ax[0][s[0]],ax[1][s[1]],ax[2][s[2]],indexing='ij'),-1); d=p.d(X).astype(np.float32); V[s]=smax(V[s],-d,p.k) if sub else smin(V[s],d,p.k)
    if disp:
        for i in range(0,n[0],24):
            near=np.abs(V[i:i+24])<.12
            if near.any(): X=np.stack(np.meshgrid(ax[0][i:i+24],ax[1],ax[2],indexing='ij'),-1)[near]; V[i:i+24][near]+=disp(X)
    v,f,_,_=marching_cubes(V,0.); 
    # throw away crumbs that float free
    import scipy.sparse as sp, scipy.sparse.csgraph as cg
    g=sp.coo_matrix((np.ones(len(f)*2),(np.r_[f[:,0],f[:,1]],np.r_[f[:,1],f[:,2]])),shape=(len(v),)*2); k,l=cg.connected_components(g,False); big=np.bincount(l); keep=big[l]>60; f=f[keep[f].all(1)]; ix=np.cumsum(keep)-1; return v[keep]*vox+lo,ix[f]
B.sculpt=sculpt; B.field=lambda prims,X: np.zeros(len(X))
def make(name,prims,bones,extras,color,glow,disp,vox,tris,tex,anims,soft=.07):
    g={}
    for b,v,f,c in extras:
        q=g.setdefault((b,c),[[],[],0]); q[0].append(v); q[1].append(np.array(f)+q[2]); q[2]+=len(v)
    B.build(name,prims,bones,[(b,np.concatenate(q[0]),np.concatenate(q[1]),c) for (b,c),q in g.items()],color,glow,disp,vox,tris,tex,anims,soft)
R=np.random.default_rng(11)
def chain(bone,pts,rad,k=.05,sq=(1,1,1)):   # bone: one name, or a function of the middle of each piece
    pts=np.array(pts,float); return [P(bone if isinstance(bone,str) else bone((pts[i]+pts[i+1])/2),pts[i],pts[i+1],rad[i],rad[i+1],k,sq=sq) for i in range(len(pts)-1)]
def curve(a,b,c,n): t=np.linspace(0,1,n)[:,None]; a,b,c=map(np.array,(a,b,c)); return (1-t)**2*a+2*t*(1-t)*b+t*t*c
def spike(bone,a,d,l,r,col='ice',bend=.12,n=5):   # crystal or thorn standing on a surface
    a=np.array(a,float); d=np.array(d,float); d/=np.linalg.norm(d); s=np.cross(d,[.3,.7,.2]); s/=np.linalg.norm(s); return (bone,)+tube([a-d*r,a+d*l*.35+s*l*bend*.4,a+d*l+s*l*bend],[r,r*.72,r*.06],n)+(col,)
def icicle(bone,a,l,r): return (bone,)+tube([a,np.array(a)+[0,.01,-l*.5],np.array(a)+[0,.0,-l]],[r,r*.55,.002],5)+('ice',)
def claw(bone,a,b,c,r,col='claw2'): return (bone,)+tube(curve(a,b,c,5),[r,r*.9,r*.7,r*.45,.002],6)+(col,)
def tuft(bone,a,d,l,r,k=.05): a=np.array(a,float); d=np.array(d,float); d/=np.linalg.norm(d); return P(bone,a,a+d*l,r,.007,k)
def frost(v,c,amt=.5,z0=-9.,col=(.86,.91,.95)):
    n=np.clip(fbm(v,(6,6,6))*1.3+.25,0,1)*amt*np.clip((v[:,2]-z0)/.6,0,1); return c*(1-n[:,None])+np.array(col)*n[:,None]
def near(v,q,r): return np.exp(-(np.linalg.norm(v-np.array(q),axis=1)/r)**4)
# ---------------------------------------------------------------- Frost Stalker: long-legged, eyeless, half starved
def stalker():
    b={'root':((0,0,0),(0,0,.2),None),'body':((0,.3,1.55),(0,.95,1.4),'root'),'chest':((0,.3,1.6),(0,-.45,1.55),'body'),'neck':((0,-.55,1.58),(0,-.94,1.5),'chest'),'head':((0,-.96,1.5),(0,-1.7,1.15),'neck'),'jaw':((0,-1.0,1.33),(0,-1.5,1.03),'head')}
    L=[P('body',(0,.98,1.38),(0,.70,1.46),.17,.15,.1),P('body',(0,.70,1.5),(0,.3,1.6),.105,.115,.1),P('chest',(0,.3,1.58),(0,-.15,1.52),.13,.20,.12),P('chest',(0,-.12,1.50),(0,-.5,1.52),.27,.25,.12),P('chest',(0,-.45,1.70),(0,-.05,1.74),.13,.10,.12),
       P('neck',(0,-.55,1.56),(0,-.92,1.50),.19,.15,.10),P('head',(0,-.98,1.50),(0,-1.18,1.44),.175,.165,.06),P('head',(0,-1.18,1.43),(0,-1.60,1.25),.150,.080,.06,sq=(.85,1,1)),P('head',(0,-1.58,1.25),(0,-1.70,1.10),.075,.022,.05),P('head',(0,-.95,1.62),(0,-1.25,1.56),.085,.06,.05),P('head',(.10,-1.12,1.44),(.13,-1.22,1.38),.07,.05,.04),P('head',(-.10,-1.12,1.44),(-.13,-1.22,1.38),.07,.05,.04),P('jaw',(0,-1.05,1.27),(0,-1.52,1.02),.075,.030,.03,sq=(1.25,1,1)),P('body',(0,1.05,1.40),(0,1.45,1.15),.06,.02,.06)]
    E=[]
    for s,n in ((1,'L'),(-1,'R')):
        b[f'fu{n}']=((.22*s,-.42,1.58),(.44*s,-.18,1.02),'chest'); b[f'fl{n}']=((.44*s,-.18,1.02),(.42*s,-.66,.30),f'fu{n}'); b[f'fp{n}']=((.42*s,-.66,.28),(.42*s,-.92,.05),f'fl{n}')
        b[f'hu{n}']=((.17*s,.92,1.38),(.36*s,.62,.92),'body'); b[f'hl{n}']=((.36*s,.62,.92),(.32*s,1.28,.44),f'hu{n}'); b[f'hp{n}']=((.32*s,1.28,.42),(.32*s,1.02,.05),f'hl{n}')
        L+=[P(f'fu{n}',(.20*s,-.42,1.58),(.44*s,-.18,1.02),.145,.082,.08),P(f'fl{n}',(.44*s,-.18,1.02),(.42*s,-.66,.30),.082,.055,.03),P(f'fl{n}',(.44*s,-.13,1.04),(.44*s,-.10,1.05),.06,.05,.04),P(f'fp{n}',(.42*s,-.68,.24),(.42*s,-.84,.10),.056,.055,.04),
            P(f'hu{n}',(.16*s,.92,1.38),(.36*s,.62,.92),.17,.090,.08),P(f'hl{n}',(.36*s,.62,.92),(.32*s,1.28,.44),.088,.054,.03),P(f'hp{n}',(.32*s,1.28,.42),(.32*s,1.12,.12),.05,.045,.04),P(f'hp{n}',(.32*s,1.14,.10),(.32*s,1.0,.07),.05,.05,.04)]
        for i in range(4):
            o=(i-1.5)*.062; 
            for bn,x,y,l in ((f'fp{n}',.42*s,-.86,.20),(f'hp{n}',.32*s,.98,.15)):
                q=(x+o*1.1,y+abs(o)*.6,.075); t=(x+o*2.1,y-l*.62+abs(o)*.8,.055); L.append(P(bn,q,t,.030,.024,.03)); E.append(claw(bn,t,(t[0]+o*.3,t[1]-l*.35,.10),(t[0]+o*.6,t[1]-l*.72,.0),.022))
        for i in range(8): # ribs under tight skin
            y=-.42+i*.085; h=.215-.012*i; L+=chain('chest',[(s*h*math.sin(q)*1.02,y+.03*q,1.53+h*1.05*math.cos(q)) for q in np.linspace(.35,2.6,6)],[.024]*5+[.012],.018)
        for i in range(40): # white mane on the shoulders
            a=R.uniform(.1,1.5); y=R.uniform(-.62,.12); L.append(tuft('chest',(s*.20*math.sin(a),y,1.60+.17*math.cos(a)),(s*(.5+a*.35),R.uniform(.1,.7),-.35-a*.7),R.uniform(.26,.55),.056))
        for i in range(12):
            a=R.uniform(.3,1.6); y=R.uniform(.68,1.05); L.append(tuft('body',(s*.15*math.sin(a),y,1.42+.13*math.cos(a)),(s*.45,.35,-1),R.uniform(.20,.38),.042))
        for i in range(7): y=-1.14-.075*i; r=.060+.035*((i*5)%3)/2+(.05 if i in(2,5) else 0); x=(.112-.0125*i)*s; z=1.325-.030*i; E.append(claw('head',(x,y,z),(x*1.15,y-.01,z-r*.6),(x*1.0,y+.015,z-r*1.5),.012,'bone')); E.append(claw('jaw',(x*.78,y+.05,z-.10-.012*i),(x*.92,y+.04,z-.07-.012*i+r*.4),(x*.82,y+.05,z-.09-.012*i+r*1.25),.012,'bone'))
        for i in range(5): E.append(icicle('chest',(s*R.uniform(.12,.24),R.uniform(-.5,.1),1.36),R.uniform(.12,.3),.013)); E.append(icicle(f'fl{n}',(.43*s,-.18-.08*i,.98-.12*i),.12,.010))
    for i in range(15): y=-.75+i*.125; z=1.70+.11*math.exp(-((y+.25)/.35)**2)-.28*max(0,y-.6); E.append(spike('neck' if y<-.6 else 'chest' if y<.3 else 'body',(0,y,z-.02),(R.uniform(-.2,.2),.55,1),.13+.09*((i*5)%3)/2,.022,'ice' if i%2 else 'bone'))
    def col(v):
        n=fbm(v,(16,16,5)); c=mixc((.55,.46,.38),(.26,.19,.16),.42+.75*n); m=np.clip(np.exp(-((v[:,1]+.25)/.42)**4)*(v[:,2]>1.28)*(np.abs(v[:,0])*1.4+v[:,2]-1.55>0)+np.exp(-((v[:,1]-.88)/.25)**4)*(v[:,2]>1.15)*(np.abs(v[:,0])>.08),0,1); fur=mixc((.88,.89,.88),(.55,.56,.57),.35+.8*fbm(v,(30,30,6)))
        c=c*(1-m[:,None])+fur*m[:,None]; sk=np.clip((-(v[:,1]+1.02))/.1,0,1); c=c*(1-.75*sk[:,None])+mixc((.80,.76,.66),(.50,.43,.35),.4+.8*fbm(v,(12,12,12)))*.75*sk[:,None]
        mouth=np.clip(1.3-np.abs((v[:,2]-1.285)-(v[:,1]+1.14)*.46)/.045,0,1)*(v[:,1]<-1.0); c=c*(1-.85*mouth[:,None])+np.array((.16,.03,.03))*.85*mouth[:,None]; return frost(v,c,.45,.4)
    q=B.quad
    def idle(t): return {'chest':(1.5*S(t),0,2*S(t+.1)),'neck':(10+7*S(t),0,16*S(t)),'head':(4*S(2*t+.2),18*S(t+.25),8*S(t)),'jaw':(16+10*S(3*t),0,0)}
    def attack(t):
        w=ramp(t,.03,.33)-ramp(t,.36,.5); h=ramp(t,.35,.5)-ramp(t,.65,.95); return {'body':(-20*w+6*h,0,0,0,.18*w-.5*h,.10*w),'chest':(-12*w+12*h,0,0),'neck':(-14*w+22*h,0,0),'head':(-12*w-8*h,0,0),'jaw':(46*w+20*h,0,0),'fuL':(-62*w-20*h,18*w,0),'fuR':(-62*w-20*h,-18*w,0),'flL':(30*w,0,0),'flR':(30*w,0,0),'huL':(20*w,0,0),'huR':(20*w,0,0)}
    def roar(t): u=bump(t,0,1)**.5; return {'chest':(-8*u,0,0),'neck':(-14*u,0,5*S(5*t)*u),'head':(-6*u,10*S(7*t)*u,0),'jaw':(48*u,0,0)}
    def die(t): u=ramp(t,.05,.7); return {'body':(0,86*u,0,0,0,-1.12*u),'neck':(26*u,0,-24*u),'head':(12*u,0,-14*u),'jaw':(34*u,0,0),'fuL':(-34*u,-30*u,0),'fuR':(30*u,-10*u,0),'flL':(46*u,0,0),'flR':(38*u,0,0),'huL':(26*u,-24*u,0),'huR':(-28*u,0,0),'hlL':(-36*u,0,0)}
    make('stalker',L,b,E,col,None,lambda X:-.010*fbm(X,(28,28,7),3),.0115,5600,1024,{'idle':(3.0,idle),'walk':(1.35,q('walk',1,24,46,0,.02,5)),'run':(.56,q('run',1,42,66,11,.07,7)),'attack':(.9,attack),'roar':(1.6,roar),'die':(1.2,die)})
# ---------------------------------------------------------------- Blizzard Wraith: an empty hood and torn ice
def wraith():
    b={'root':((0,0,0),(0,0,.2),None),'body':((0,.03,1.55),(0,.03,2.0),'root'),'chest':((0,.03,2.0),(0,.02,2.4),'body'),'head':((0,.0,2.45),(0,-.05,2.8),'chest'),'robe1':((0,.05,1.5),(0,.08,.85),'body'),'robe2':((0,.08,.85),(.02,.22,.1),'robe1'),'cape1':((0,.18,2.25),(-.25,.75,2.1),'chest'),'cape2':((-.25,.75,2.1),(-.55,1.4,1.95),'cape1')}
    L=[P('head',(0,.03,2.56),(0,-.03,2.68),.185,.165,.08),P('head',(0,.10,2.42),(0,.06,2.6),.16,.18,.1),P('chest',(-.27,.03,2.25),(.27,.03,2.25),.125,.125,.1),P('chest',(0,.03,2.2),(0,.04,1.75),.20,.135,.1),P('body',(0,.04,1.75),(0,.05,1.4),.135,.18,.1),P('robe1',(0,.05,1.42),(.02,.08,.85),.19,.15,.1),P('robe2',(.02,.08,.85),(.02,.22,.12),.14,.03,.08),
       P(None,(0,-.32,2.54),(0,-.08,2.585),.105,.115,.03,True)]
    E=[]; low=lambda m: 'chest' if m[2]>1.95 else 'body' if m[2]>1.5 else 'robe1' if m[2]>.85 else 'robe2'
    for i in range(22): # bands of frozen cloth winding down
        a=i*TAU/22+R.uniform(-.1,.1); tw=R.uniform(.9,2.0); z0=R.uniform(1.7,2.3); z1=R.uniform(.12,.75); pts=[]
        for q in np.linspace(0,1,8): z=z0+(z1-z0)*q; r=(.23 if z>2.05 else .17+.07*math.exp(-((z-1.35)/.4)**2))*(.5+.5*min(1,(z+.25)/1.0))+.012; pts.append((r*math.cos(a+tw*q)+.02,.06+r*math.sin(a+tw*q)*.9+.10*max(0,.6-z),z))
        L+=chain(low,pts,[.034,.036,.034,.032,.028,.024,.018,.006],.028)
    for i in range(18): # tatters blown out behind
        z=R.uniform(1.7,2.45); s=R.uniform(-1,1); a=(s*.24,.10,z); l=R.uniform(.7,1.5); m=(s*.32-.25*l,.10+.45*l,z+R.uniform(-.1,.14)); e=(s*.3-.52*l,.14+.95*l,z+R.uniform(-.22,.10)); pts=curve(a,m,e,6); L+=chain(lambda m_: 'chest' if m_[1]<.3 else 'cape1' if m_[1]<.75 else 'cape2',pts,[.042,.036,.028,.021,.014,.005],.03,(1,1,.75))
    for i in range(12): a=R.uniform(-1.3,1.3)+math.pi/2; L.append(tuft('head',(.15*math.cos(a),.10+.08*math.sin(a),2.7-R.uniform(0,.2)),(-.5+.4*math.cos(a),1,-.25),R.uniform(.2,.45),.032))
    for s,n in ((1,'L'),(-1,'R')):
        p=[(.30*s,.02,2.24),(.60*s,-.02,1.66),(.74*s,-.40,1.16),(.76*s,-.52,1.02)]
        for k,(nm,par) in enumerate(((f'au{n}','chest'),(f'al{n}',f'au{n}'),(f'ah{n}',f'al{n}'))): b[nm]=(p[k],p[k+1] if k<2 else (.77*s,-.72,.80),par)
        L+=[P(f'au{n}',p[0],p[1],.070,.042,.06),P(f'al{n}',p[1],p[2],.046,.030,.02),P(f'ah{n}',p[2],p[3],.034,.046,.02)]
        for i in range(5): q=np.array(p[0])*(1-i/5)+np.array(p[1])*i/5; L.append(tuft(f'au{n}',q,(s*.1,.55,-1),R.uniform(.16,.40),.030)); E.append(icicle(f'al{n}',np.array(p[1])*(1-i/5)+np.array(p[2])*i/5,R.uniform(.07,.18),.010))
        for i in range(4): o=(i-1.5); a0=np.array(p[3])+[o*.024*s,-.02,0]; E.append(claw(f'ah{n}',a0,a0+[o*.035*s,-.10,-.12],a0+[o*.030*s,-.09+.04,-.42+.04*abs(o)],.019))
        E.append(claw(f'ah{n}',np.array(p[3])+[-.03*s,.01,.0],np.array(p[3])+[-.09*s,-.06,-.08],np.array(p[3])+[-.07*s,-.08,-.24],.016)); E.append(('head',)+ball((.045*s,-.055,2.60),.013,6,4)+('eye_blue',))
    def col(v):
        n=fbm(v,(14,14,3)); c=mixc((.80,.87,.92),(.40,.50,.58),.40+.85*n); arm=(np.abs(v[:,0])>.33)*(v[:,1]<.0)*1.0; c=c*(1-arm[:,None])+mixc((.36,.33,.34),(.16,.15,.17),.4+.8*fbm(v,(18,18,8)))*arm[:,None]; h=near(v,(0,-.10,2.58),.150)*(v[:,1]<.03)*1.; c=c*(1-h[:,None])+np.array((.008,.01,.014))*h[:,None]; return c
    def hang(t,a=1.): return {'robe1':(5*a*S(t),0,4*S(t+.3)),'robe2':(12*a*S(t-.15),0,9*S(t+.1)),'cape1':(8*S(2*t),0,12*S(t)),'cape2':(14*S(2*t-.2),0,18*S(t-.15))}
    def idle(t): return {'root':(0,0,0,0,0,.16*S(t)),'chest':(3*S(t),0,3*S(t+.2)),'head':(6*S(t),14*S(t+.1),0),'auL':(-6*S(t),5*S(t),0),'auR':(-6*S(t+.2),-5*S(t),0),'alL':(-8*S(t-.1),0,0),'alR':(-8*S(t+.1),0,0),**hang(t)}
    def glide(k): return lambda t:{'root':(14*k,0,0,0,0,.12*S(t)),'chest':(8*k+2*S(t),0,4*S(t)),'head':(-14*k,6*S(t),0),'auL':(-34*k+6*S(t),10,0),'auR':(-34*k+6*S(t+.4),-10,0),'alL':(-24*k,0,0),'alR':(-24*k,0,0),**{a:(x[0]+22*k,x[1],x[2]) for a,x in hang(t,1.6).items() if a[0]=='r'},'cape1':(10*S(2*t),0,14*S(t)),'cape2':(16*S(2*t),0,20*S(t))}
    def attack(t):
        w=ramp(t,.02,.35)-ramp(t,.36,.5); h=ramp(t,.36,.5)-ramp(t,.65,.95); return {'root':(-10*w+22*h,0,0,0,-.45*h,.25*w),'auL':(-110*w-60*h,30*w-20*h,0),'auR':(-110*w-60*h,-30*w+20*h,0),'alL':(-20*w-30*h,0,0),'alR':(-20*w-30*h,0,0),'head':(-16*w+10*h,0,0),**hang(t,2)}
    def roar(t): u=bump(t,0,1)**.5; return {'root':(-8*u,0,0,0,0,.3*u),'chest':(-14*u,0,0),'head':(-26*u,16*S(8*t)*u,0),'auL':(-50*u,58*u,0),'auR':(-50*u,-58*u,0),'alL':(-26*u,0,0),'alR':(-26*u,0,0),**hang(3*t,1.5)}
    def die(t): u=ramp(t,.0,.95); return {'root':(-20*u,0,40*u,0,.2*u,-1.9*u),'chest':(26*u,0,0),'head':(40*u,0,0),'auL':(30*u,24*u,0),'auR':(30*u,-24*u,0),**hang(2*t,1.5)}
    make('wraith',L,b,E,col,None,lambda X:-.007*fbm(X,(34,34,6),3),.0105,5400,1024,{'idle':(3.4,idle),'walk':(2.4,glide(.6)),'run':(1.6,glide(1.25)),'attack':(1.0,attack),'roar':(1.7,roar),'die':(1.5,die)})
TAU=2*math.pi
# ---------------------------------------------------------------- Ice Burrower: armour, claws and a round mouth
WP=np.array([(0,1.75,-1.9),(0,1.70,-.7),(0,1.45,.45),(0,.95,1.45),(0,.15,2.15),(0,-.75,2.35),(0,-1.45,2.12)],float); WR=[.72,.72,.70,.66,.62,.58,.56]
_wl=np.r_[0,np.cumsum(np.linalg.norm(np.diff(WP,axis=0),axis=1))]
def worm_s(X):   # how far along the body the nearest point of the spine is
    best=np.full(len(X),9.); s=np.zeros(len(X))
    for i in range(len(WP)-1):
        ab=WP[i+1]-WP[i]; L=ab@ab; t=np.clip(((X-WP[i])@ab)/L,0 if i else -9,1 if i<len(WP)-2 else 9); d=np.linalg.norm(X-WP[i]-t[:,None]*ab,axis=1); m=d<best; best[m]=d[m]; s[m]=(_wl[i]+t*math.sqrt(L))[m]
    return s
def burrower():
    b={'root':((0,0,0),(0,0,.2),None)}
    for i in range(6): b[f's{i}']=(WP[i],WP[i+1],'root' if i==0 else f's{i-1}')
    L=[P(f's{i}',WP[i],WP[i+1],WR[i],WR[i+1],.12) for i in range(6)]; ax=WP[6]-WP[5]; ax/=np.linalg.norm(ax); up=np.cross([1,0,0],ax); up=up if up[2]>0 else -up; side=np.array([1.,0,0]); M=WP[6]
    L+=[P('s5',M+ax*.10+(side*math.cos(a)+up*math.sin(a))*.47,M+ax*.24+(side*math.cos(a)+up*math.sin(a))*.49,.115,.085,.07) for a in np.linspace(0,TAU,17)[:-1]]
    L+=[P(None,M-ax*.75,M+ax*.5,.16,.47,.05,True)]; E=[]
    for ring,(r,n,dep,l) in enumerate(((.47,20,.22,.34),(.40,17,.02,.27),(.31,13,-.22,.20),(.22,10,-.45,.14))):
        for i in range(n): a=TAU*i/n+ring*.2; o=side*math.cos(a)+up*math.sin(a); q=M+ax*dep+o*r; k=l*(1.25 if i%3==0 else .85); E.append(claw('s5',q+o*.04,q+ax*k*.55-o*k*.25,q+ax*k*.55-o*k*.85,.040-.005*ring,'bone'))
    g=np.linspace(1.0,_wl[-1]-.35,15)
    for j,s_ in enumerate(g):
        i=min(5,int(np.searchsorted(_wl,s_)-1)); t=(s_-_wl[i])/(_wl[i+1]-_wl[i]); c=WP[i]*(1-t)+WP[i+1]*t; d=(WP[i+1]-WP[i])/np.linalg.norm(WP[i+1]-WP[i]); u2=np.cross([1,0,0],d); belly=u2 if u2@np.array([0,-1.,-.9])>0 else -u2; rad=WR[i]*(1-t)+WR[i+1]*t
        for s in (1,-1):
            o=nz_(np.array([s*.80,0,0])+belly*.60); q=c+o*rad*.94; l=.42+.10*(j%2); L.append(P(f's{i}',c+o*rad*.75,q+o*.10,.13,.09,.06)); E.append(claw(f's{i}',q+o*.06,q+o*(l*.75)+d*.05,q+o*l*.75+belly*l*.8-np.array([0,0,.12]),.070,'bone'))
        if j%2==0:
            for s in (1,-1): E.append(spike(f's{i}',c-belly*rad*.96+np.array([s*.16,0,0]),-belly+np.array([s*.5,0,0])-d*.6,.34,.050,'bone',.2))
        for q_ in range(2): E.append(icicle(f's{i}',c+nz_(belly+np.array([R.uniform(-.8,.8),0,0]))*rad*.95,R.uniform(.12,.34),.018))
    def col(v):
        s=worm_s(v); seg=(s/.30)%1; n=fbm(v,(7,7,7)); c=mixc((.60,.54,.46),(.33,.28,.25),.40+.8*n); c=c*(.42+.58*np.clip(np.minimum(seg,1-seg)*7,0,1))[:,None]; d=(v-M)@ax; o=np.linalg.norm((v-M)-d[:,None]*ax,axis=1); m=np.clip((.50-o)/.06,0,1)*(d>-1.2)*(d<.42)*(np.linalg.norm(v-M,axis=1)<1.0); c=c*(1-m[:,None])+mixc((.42,.10,.09),(.10,.02,.02),.35+.65*np.clip(-d+.1,0,1))*m[:,None]; return frost(v,c,.55,.3)
    def disp(X): s=worm_s(X); seg=(s/.30)%1; return -.05*np.sin(math.pi*seg)**.5-.022*fbm(X,(9,9,9),3)+.02
    # The legs of the animation are the seven rings themselves: it sways, rears and throws itself forward.
    def sway(t,a,c=0): return {f's{i}':(a*S(t-.10*i)*(1+.2*i)+c*(1 if i>1 else 0),0,a*1.2*S(t+.13*i)) for i in range(6)}
    def idle(t): return sway(t,2.4)
    def move(t): return sway(t,4,2)
    def attack(t):
        w=ramp(t,.03,.38)-ramp(t,.40,.52); h=ramp(t,.40,.54)-ramp(t,.68,.96); return {f's{i}':((-7*w+15*h)*(1 if i>1 else .5)*(1.0 if i<5 else -1.2),0,0) for i in range(6)}
    def roar(t): u=bump(t,0,1)**.5; return {f's{i}':(-9*u*(1 if 0<i<5 else .3)+(16*u if i==5 else 0),0,4*S(5*t+.1*i)*u) for i in range(6)}
    def die(t): u=ramp(t,.05,.75); return {'root':(0,0,0,0,0,-.2*u),**{f's{i}':([4,14,24,26,10,-14][i]*u,[0,6,10,12,8,4][i]*u,8*u) for i in range(6)}}
    make('burrower',L,b,E,col,None,disp,.021,6400,1024,{'idle':(3.2,idle),'walk':(1.4,move),'run':(.8,move),'attack':(1.15,attack),'roar':(1.7,roar),'die':(1.7,die)},.14)
def nz_(v): v=np.asarray(v,float); return v/np.linalg.norm(v)
# ---------------------------------------------------------------- Hollow Bear: twice a bear, flayed, with a jaw of ice
def hollow():
    b=B.bear_bones(); L=[p for p in B.bear_prims(False) if not (p.bone=='head' and p.ra==.105) and p.bone!='jaw']; E=[]
    L+=[P('chest',(0,-.18,1.42),(0,-.60,1.38),.38,.33,.2),P('neck',(0,-.7,1.22),(0,-1.1,1.25),.33,.23,.18),P('head',(0,-1.20,1.27),(0,-1.36,1.24),.20,.155,.08),P('head',(0,-1.34,1.225),(0,-1.62,1.18),.140,.100,.05),P('jaw',(0,-1.28,1.07),(0,-1.55,.98),.100,.066,.03)]
    for s,n in ((1,'L'),(-1,'R')):
        L+=[P(f'fu{n}',(.27*s,-.5,1.05),(.32*s,-.42,.62),.27,.19,.16),P(f'fl{n}',(.31*s,-.42,.62),(.31*s,-.5,.2),.185,.15,.08),P(f'fp{n}',(.31*s,-.52,.10),(.31*s,-.72,.09),.15,.13,.08),P(f'hp{n}',(.27*s,.84,.11),(.27*s,.60,.08),.115,.12,.07)]
        for i in range(34): a=R.uniform(.5,1.7); y=R.uniform(-1.05,.0); r=.42 if y>-.75 else .33; L.append(tuft('chest' if y>-.72 else 'neck',(s*r*math.sin(a),y,1.12+r*.95*math.cos(a)),(s*.35,R.uniform(.15,.6),-1),R.uniform(.18,.42),.055,.06))
        for i in range(16): a=R.uniform(0,TAU); nm,x,y=((f'fl{n}',.31*s,-.45),(f'hl{n}',.26*s,.68))[i%2]; L.append(tuft(nm,(x+.13*math.cos(a),y+.13*math.sin(a),R.uniform(.42,.62)),(math.cos(a)*.25,math.sin(a)*.25,-1),R.uniform(.16,.32),.05,.05))
        for i in range(12): y=R.uniform(.2,1.0); L.append(tuft('body',(s*R.uniform(.2,.38),y,.80),(s*.1,.2,-1),R.uniform(.15,.34),.05,.05))
        for i in range(5):
            x=(.31+(i-2)*.058)*s; E.append(claw(f'fp{n}',(x,-.80,.085),(x,-.95,.13),(x,-1.02,.0),.024)); 
            if i<4: x2=(.27+(i-1.5)*.058)*s; E.append(claw(f'hp{n}',(x2,.50,.075),(x2,.40,.11),(x2,.35,.0),.020))
        for i in range(7): y=-1.36-.042*i; r=.08+.06*(i in(1,5)); x=(.106-.007*i)*s; E.append(claw('head',(x,y,1.150),(x*1.2,y-.01,1.150-r*.6),(x*1.05,y,1.15-r*1.55),.017,'ice')); E.append(claw('jaw',(x*.86,y+.02,1.035),(x*1.05,y+.01,1.035+r*.5),(x*.9,y+.02,1.035+r*1.35),.015,'ice'))
        E.append(spike('head',(.10*s,-1.30,1.28),(s*.6,.5,.7),.13,.030)); E.append(('head',)+ball((.092*s,-1.42,1.265),.022,7,5)+('eye_blue',))
        for i in range(4): E.append(icicle('jaw',(.05*s,-1.36-.05*i,1.01),R.uniform(.05,.12),.010)); E.append(icicle('head',(.10*s,-1.28-.05*i,1.12),R.uniform(.05,.11),.010))
    for i in range(26): y=-.75+i*.070; z=1.62-.10*abs(y+.35)-.22*max(0,y)**1.1; x=R.uniform(-.20,.20); l=.16+.34*R.random()*(1-.35*abs(y)); E.append(spike('chest' if y<.15 else 'body',(x,y,z-.05-.5*x*x),(x*2.2,.45+R.uniform(-.2,.3),1),l,.034+.05*l,'ice',.05,6))
    def col(v):
        c=mixc((.80,.79,.75),(.45,.44,.42),.35+.85*fbm(v,(24,24,6))); big=fbm(v,(2.3,2.0,2.3),2); up=np.clip((v[:,2]-.95)/.3,0,1); raw=np.clip((big-.05)*6,0,1)*np.clip(up*(v[:,1]>-.62)*1.+ (np.abs(v[:,0])>.20)*(v[:,2]<.62)*(v[:,2]>.16)*.9,0,1); fl=mixc((.40,.20,.19),(.17,.07,.08),.40+.9*fbm(v,(5,18,18))); c=c*(1-raw[:,None])+fl*raw[:,None]
        sk=np.clip((-(v[:,1]+1.36))/.06,0,1); c=c*(1-sk[:,None])+mixc((.80,.86,.88),(.42,.47,.50),.4+.9*fbm(v,(16,16,16)))*sk[:,None]; m=np.exp(-((v[:,2]-1.125)/.030)**2)*(v[:,1]<-1.28); c=c*(1-.8*m[:,None])+np.array((.10,.02,.03))*.8*m[:,None]; e=sum(near(v,(.092*s,-1.42,1.265),.045) for s in(1,-1)); return frost(v,c*(1-.9*np.clip(e,0,1))[:,None],.35,.6)
    an=B.bear_anims(True); idle0=an['idle'][1]; an['idle']=(3.2,lambda t:{**idle0(t),'jaw':(16+6*S(t),0,0)}); make('hollow_bear',L,b,E,col,None,lambda X:-.020*fbm(X,(22,22,6),3),.0125,6200,1024,an,.08)
# ---------------------------------------------------------------- Glacier Leviathan: what lives under the lakes
def leviathan():
    b={'root':((0,0,0),(0,0,.5),None),'body':((0,2.6,1.1),(0,.4,1.5),'root'),'chest':((0,.4,1.5),(0,-1.3,2.1),'body'),'head':((0,-1.4,2.2),(0,-3.4,2.7),'chest'),'jaw':((0,-1.7,1.75),(0,-3.3,1.85),'head'),'t1':((0,2.6,1.1),(0,4.8,.7),'body'),'t2':((0,4.8,.7),(0,7.6,.1),'t1')}
    L=[P('body',(0,2.6,1.0),(0,.4,1.35),1.12,1.30,.4),P('chest',(0,.4,1.40),(0,-1.2,1.95),1.30,1.18,.4),P('head',(0,-1.3,2.15),(0,-3.0,2.65),1.05,.95,.35),P('head',(0,-2.9,2.75),(0,-3.55,2.70),.80,.62,.3),P('jaw',(0,-1.5,1.55),(0,-3.15,1.72),.66,.42,.2),P(None,(0,-3.9,2.02),(0,-2.1,1.98),.36,.20,.12,True),P('t1',(0,2.6,.98),(0,4.8,.62),1.10,.76,.3),P('t2',(0,4.8,.62),(0,7.6,.1),.76,.22,.3),P('t2',(0,7.3,.12),(1.25,8.5,.18),.24,.07,.15,sq=(1,1,.45)),P('t2',(0,7.3,.12),(-1.25,8.5,.18),.24,.07,.15,sq=(1,1,.45))]
    E=[]
    def branch(bn,a,d,l,r,dep):
        d=nz_(d); m=a+d*l*.5+np.array([0,0,.10*l]); e=a+d*l+np.array([0,.12*l,.05*l]); E.append((bn,)+tube(curve(a,m,e,6),[r,r*.85,r*.7,r*.52,r*.32,.01],6)+('ice',)); 
        for k in range(int(3*l)): q=curve(a,m,e,6)[R.integers(1,6)]; E.append(icicle(bn,q,R.uniform(.12,.4),.022))
        if dep:
            for t,sg in ((.35,1),(.62,-1)): q=a*(1-t)+e*t+np.array([0,0,.06]); branch(bn,q,d+np.array([sg*.5*np.sign(d[0]+1e-6),.1,.45*(1 if sg>0 else .1)]),l*.52,r*.55,dep-1)
    for s,n in ((1,'L'),(-1,'R')):
        b[f'fi{n}']=((1.0*s,-.35,1.0),(2.3*s,-.9,.35),'chest'); b[f'fo{n}']=((2.3*s,-.9,.35),(4.0*s,-.7,.05),f'fi{n}')
        L+=[P(f'fi{n}',(.95*s,-.35,1.05),(2.3*s,-.95,.42),.46,.40,.3,sq=(1,1,.75)),P(f'fo{n}',(2.3*s,-.95,.40),(4.0*s,-.55,.10),.40,.10,.2,sq=(1,1.3,.5))]
        for i in range(34): y=R.uniform(-3.7,-1.2); a=np.clip(R.normal(1.1,.35),.3,1.75); rr=.98-.22*max(0,-3.0-y); L.append(tuft('head',(s*rr*math.sin(a),y,2.45+(-y-1.3)*.18+rr*.9*math.cos(a)),(s*.08,.10,-1),R.uniform(.35,.95),.12,.10))
        for i in range(24): y=-3.75+i*.10; E.append(icicle('head',(s*(.82-.42*max(0,(-3.1-y)/.6)),y,2.10+(-y-1.4)*.10),R.uniform(.3,1.05),.045)); 
        for i in range(12): y=-3.55+i*.15; E.append(claw('head',(s*.50*(1-.5*max(0,(-3.0-y)/.6)),y,2.12),(s*.48,y,1.95),(s*.40,y+.03,1.70-.12*(i%2)),.050,'bone')); E.append(claw('jaw',(s*.36,y+.12,1.92),(s*.38,y+.12,2.05),(s*.36,y+.14,2.24),.040,'bone'))
        for i,(y,z) in enumerate(((-2.7,3.35),(-2.1,3.20),(-1.55,3.0))): branch('head',np.array((.38*s,y,z)),(s*(.42+.15*i),.95,.42-.12*i),1.9-.25*i,.13,2)
        E.append(('head',)+ball((.90*s,-2.85,2.52),.085,8,6)+('eye_blue',))
        for i in range(9): q=np.array((2.3*s,-.95,.42))*(1-i/8)+np.array((4.0*s,-.55,.10))*i/8; E.append(icicle(f'fo{n}',q+[0,-.2,.02],.25,.03))
    for i in range(22): y=-1.0+i*.36; z=(3.05 if y<-.3 else 2.72-.02*y) if y<2.6 else 2.05-.30*(y-2.6); E.append(spike('chest' if y<.4 else 'body' if y<2.6 else 't1' if y<4.8 else 't2',(R.uniform(-.1,.1),y,z-.10),(R.uniform(-.2,.2),.8,1),.42+.35*((i*7)%4)/3,.085,'ice',.1))
    def disp(X): g=np.abs(np.sin(X[:,0]*9+fbm(X,(1,1,1))*1.5)); return -.05*fbm(X,(3.2,1.2,3.2),3)+.05*(1-g)**3*(X[:,2]<1.6)*(X[:,1]<1.2)
    def spots(v): h=np.clip((noise(v,(5.3,5.3,5.3))-.62)*7,0,1); line=np.exp(-((v[:,2]-1.0-.35*np.sin(v[:,1]*1.1)-.25*fbm(v,(1.2,1.2,1.2)))/.032)**2)*np.clip(fbm(v,(4,4,4))*2+.35,0,1); return np.clip(h*np.clip((2.0-v[:,2])/1.,0,1)+line*(v[:,1]>-1.4),0,1)*(np.abs(v[:,0])>.3)
    def col(v): c=mixc((.23,.30,.36),(.06,.09,.12),.42+.8*fbm(v,(2.2,1.,2.2))); ice=np.clip((v[:,2]-2.0-.5*fbm(v,(1.6,1.6,1.6)))/.5,0,1); c=c*(1-ice[:,None])+mixc((.80,.87,.90),(.46,.57,.64),.4+.8*fbm(v,(9,9,2.4)))*ice[:,None]; m=np.clip(near(v,(0,-3.0,1.98),.62)*(np.abs(v[:,2]-2.0)<.32),0,1); c=c*(1-m[:,None])+np.array((.05,.03,.06))*m[:,None]; g=spots(v); return frost(v,c*(1-g[:,None])+np.array((.25,.75,.85))*g[:,None],.35,.9)
    def glow(v): return spots(v)[:,None]*np.array((.15,.85,1.0))
    def fl(t,a): return {'fiL':(6*a*S(t),10*a*S(t+.1),0),'foL':(0,8*a*S(t-.1),0),'fiR':(6*a*S(t),-10*a*S(t+.1),0),'foR':(0,-8*a*S(t-.1),0),'t1':(3*a*S(t),0,6*a*S(t)),'t2':(5*a*S(t-.2),0,10*a*S(t-.15))}
    def idle(t): return {'chest':(2*S(t),0,2*S(t+.1)),'head':(3*S(t+.1),3*S(t),5*S(t)),'jaw':(5+4*S(t),0,0),**fl(t,.8)}
    def move(t): return {'root':(0,0,0,0,0,.10*S(t)),'body':(-3*S(t),0,2*S(t)),'chest':(-5*S(t+.1),0,-3*S(t)),'head':(6*S(t),0,3*S(t)),**{k:(v[0]*2-20*C(t)*(k[0]=='f'),v[1]*1.8,v[2]) for k,v in fl(t,1.2).items()}}
    def attack(t):
        w=ramp(t,.03,.40)-ramp(t,.42,.54); h=ramp(t,.42,.55)-ramp(t,.70,.96); return {'body':(-10*w+4*h,0,0,0,.3*w-1.2*h,.35*w),'chest':(-14*w+12*h,0,0),'head':(-14*w+16*h,0,0),'jaw':(38*w+6*h,0,0),'fiL':(20*w-20*h,-16*w,0),'fiR':(20*w-20*h,16*w,0),'t1':(-8*w,0,0)}
    def roar(t): u=bump(t,0,1)**.5; return {'body':(-9*u,0,0,0,0,.25*u),'chest':(-14*u,0,0),'head':(-18*u,3*S(5*t)*u,0),'jaw':(42*u,0,0),'fiL':(0,-18*u,0),'fiR':(0,18*u,0),'t2':(16*u,0,0)}
    def die(t): u=ramp(t,.05,.85); return {'root':(0,34*u,0,0,0,-.9*u),'chest':(14*u,0,-8*u),'head':(20*u,0,-10*u),'jaw':(26*u,0,0),'fiL':(0,20*u,0),'fiR':(0,-26*u,0),'t2':(-10*u,0,18*u)}
    make('leviathan',L,b,E,col,glow,disp,.045,7600,1024,{'idle':(4.2,idle),'walk':(2.6,move),'run':(1.7,move),'attack':(1.6,attack),'roar':(2.4,roar),'die':(2.6,die)},.22)
# ---------------------------------------------------------------- The White King
def king():
    b={'root':((0,0,0),(0,0,.4),None),'body':((0,.02,2.0),(0,.02,2.5),'root'),'chest':((0,.02,2.5),(0,-.02,3.3),'body'),'head':((0,-.06,3.42),(0,-.12,3.95),'chest'),'jaw':((0,-.14,3.52),(0,-.30,3.40),'head'),'c0':((0,.30,3.2),(0,.62,1.9),'chest'),'c1':((0,.62,1.9),(0,1.05,.2),'c0')}
    L=[P('body',(0,.02,2.05),(0,.02,2.5),.27,.20,.15),P('chest',(0,.02,2.5),(0,.0,3.0),.21,.36,.15),P('chest',(-.42,.02,3.20),(.42,.02,3.20),.21,.21,.15),P('head',(0,-.04,3.3),(0,-.08,3.62),.12,.13,.1),P('head',(0,-.08,3.72),(0,-.12,3.86),.165,.13,.06),P('head',(0,-.17,3.86),(0,-.30,3.60),.135,.055,.04,sq=(.95,1,1)),P('head',(0,-.30,3.60),(0,-.33,3.38),.050,.008,.04),P('head',(.13,-.10,3.80),(.10,-.22,3.52),.07,.012,.04),P('head',(-.13,-.10,3.80),(-.10,-.22,3.52),.07,.012,.04),P('jaw',(0,-.12,3.52),(0,-.24,3.30),.075,.020,.03),P('head',(.05,-.24,3.88),(.17,-.16,3.98),.045,.015,.03),P('head',(-.05,-.24,3.88),(-.17,-.16,3.98),.045,.015,.03)]
    E=[]; plate=lambda bn,a,c,r,q=(1,.45,1): P(bn,a,c,r,.012,.05,sq=q)
    for i in range(7): z=3.26-.19*i; w=.24-.022*i; L+=[plate('chest' if z>2.5 else 'body',(s*w,-.20+.012*i,z+.06),(s*.02,-.40+.03*i,z-.36),.17) for s in(1,-1)]
    E+=[spike('head',(.155*math.sin(a),-.08-.13*math.cos(a),3.90),(math.sin(a)*.42,-math.cos(a)*.25,1),l,.036,'ice',.03,6) for a,l in zip(np.linspace(0,TAU,12)[:-1],[.80,.42,.62,.36,.52,.34,.34,.52,.36,.62,.42])]
    for s,n in ((1,'L'),(-1,'R')):
        arms=(('a',[(.50,.02,3.26),(1.22,.10,2.92),(1.72,-.42,2.10),(1.78,-.56,1.92)],1.0),('b',[(.36,.10,2.84),(.98,.28,2.36),(1.12,-.42,1.72),(1.12,-.56,1.58)],.80))
        for nm,p,k in arms:
            p=[np.array((x*s,y,z)) for x,y,z in p]
            for j,(q,par) in enumerate((('u','chest'),('l',nm+'u'+n),('h',nm+'l'+n))): b[nm+q+n]=(p[j],p[j+1] if j<2 else p[3]+[0,-.15,-.35],par)
            L+=[P(nm+'u'+n,p[0],p[1],.20*k,.115*k,.1),P(nm+'l'+n,p[1],p[2],.138*k,.074*k,.05),P(nm+'h'+n,p[2],p[3],.070*k,.092*k,.04),P(nm+'l'+n,p[1],p[1]+[.02*s,.16,.10],.085*k,.02,.05)]
            for i in range(5): t=i/5; q=p[0]*(1-t)+p[1]*t; L.append(tuft(nm+'u'+n,q,(0,.15,-1),R.uniform(.25,.6),.06*k,.06)); q=p[1]*(1-t)+p[2]*t; E.append(icicle(nm+'l'+n,q-[0,0,.05],R.uniform(.12,.36),.020))
            for i in range(3): t=.2+.3*i; q=p[0]*(1-t)+p[1]*t; E.append(spike(nm+'u'+n,q+[0,0,.08],(s*.4,.2,1),.24*k,.035,'ice',.1))
            for i in range(4): o=i-1.5; a0=p[3]+[o*.042*s*k,-.02,0]; E.append(claw(nm+'h'+n,a0,a0+[o*.05*s,-.14*k,-.10*k],a0+[o*.045*s,-.12*k,(-.50+.04*abs(o))*k],.034*k))
            E.append(claw(nm+'h'+n,p[3]+[-.06*s*k,0,0],p[3]+[-.16*s*k,-.08,-.08],p[3]+[-.13*s*k,-.10,-.28*k],.030*k))
        for (d,l,r) in (((s*1.,.15,.55),.95,.12),((s*.8,.5,.95),.62,.085),((s*1.1,-.3,.15),.55,.08),((s*.4,.3,1.2),.42,.07)): E.append(spike('chest',(.50*s,.05,3.34),d,l,r,'ice',.1,6))
        L+=[plate('chest',(.46*s,-.08,3.36),(.86*s,-.10,3.10),.19,(1,.7,1)),plate('chest',(.40*s,-.12,3.16),(.70*s,-.16,2.78),.15,(1,.6,1))]
        b[f'hu{n}']=((.20*s,.02,2.02),(.42*s,-.22,1.16),'body'); b[f'hl{n}']=((.42*s,-.22,1.16),(.44*s,.10,.22),f'hu{n}'); b[f'hp{n}']=((.44*s,.10,.20),(.46*s,-.30,.05),f'hl{n}')
        L+=[P(f'hu{n}',(.18*s,.02,2.02),(.42*s,-.22,1.16),.20,.11,.12),P(f'hl{n}',(.42*s,-.22,1.16),(.44*s,.10,.22),.12,.072,.05),P(f'hp{n}',(.44*s,.10,.16),(.46*s,-.18,.09),.085,.085,.05),plate(f'hu{n}',(.33*s,-.18,1.62),(.45*s,-.40,1.08),.14,(1,.6,1)),plate(f'hl{n}',(.43*s,-.22,1.12),(.45*s,-.16,.55),.11,(1,.8,1))]
        for i in range(4): L+=[plate('body',(s*(.12+.10*i),-.20+.07*i,2.30-.06*i),(s*(.20+.17*i),-.28+.07*i,1.56-.05*i),.16),plate('body',(s*(.14+.13*i),-.16+.09*i,1.95-.05*i),(s*(.26+.22*i),-.20+.10*i,1.05-.04*i),.16)]
        for i in range(4): o=i-1.5; q=(.46*s+o*.07,-.22+abs(o)*.03,.08); L.append(P(f'hp{n}',q,(q[0]+o*.03,-.34,.06),.042,.034,.03)); E.append(claw(f'hp{n}',(q[0]+o*.03,-.34,.065),(q[0]+o*.045,-.48,.12),(q[0]+o*.06,-.56,.0),.030))
        for i in range(34): # the mantle
            x=s*R.uniform(.05,.62); z=R.uniform(2.6,3.25); e=(x*R.uniform(1.5,3.0),R.uniform(.45,1.35),R.uniform(.02,.35)); pts=curve((x,.20,z),(x*1.25,.45,z*.55),e,7); L+=chain(lambda m_: 'chest' if m_[2]>2.9 else 'c0' if m_[2]>1.6 else 'c1',pts,[.055,.06,.055,.05,.045,.036,.012],.05)
        for i in range(9): a=R.uniform(-.2,1.3); L.append(tuft('body',(s*.24*math.sin(a),-.22*math.cos(a),2.12),(s*.25*math.sin(a),-.1,-1),R.uniform(.5,1.3),.055,.05))
        E.append(('head',)+ball((.066*s,-.285,3.755),.022,7,5)+('eye_blue',)); L.append(P(None,(.066*s,-.40,3.75),(.068*s,-.27,3.755),.040,.036,.02,True))
        for i in range(6): E.append(icicle('jaw',(s*(.01+.012*i),-.25+.012*i,3.42),R.uniform(.08,.34),.013)); E.append(icicle('head',(s*(.03+.018*i),-.27+.022*i,3.50+.02*i),R.uniform(.10,.36),.013))
    for i in range(9): E.append(spike('chest',(R.uniform(-.1,.1),.24,3.25-.12*i),(R.uniform(-.4,.4),1,.7),.40-.02*i,.05,'ice',.1))
    def col(v):
        c=mixc((.66,.72,.74),(.27,.32,.35),.40+.85*fbm(v,(8,8,2.6))); arm=np.clip((np.abs(v[:,0])-.85)/.2,0,1)*(v[:,1]<.4); c=c*(1-.6*arm[:,None])+mixc((.52,.50,.46),(.24,.21,.20),.4+.8*fbm(v,(12,12,8)))*.6*arm[:,None]; dark=np.clip(1-np.abs(v[:,0])/.20,0,1)*(v[:,2]<2.05)*(v[:,1]>-.12)*(v[:,1]<.5)*1.; c=c*(1-.75*dark[:,None]); e=np.clip(sum(near(v,(.066*s,-.285,3.755),.058) for s in(1,-1))+near(v,(0,-.20,3.46),.085),0,1); return frost(v,c*(1-.93*e[:,None]),.5,.5)
    def glow(v): crack=np.clip(1-np.abs(fbm(v,(5,5,3),2))/.03,0,1)*np.clip(1-np.abs(v[:,0])/.38,0,1)*(v[:,2]>2.0)*(v[:,2]<3.3)*(v[:,1]<.05); return crack[:,None]*np.array((.25,.8,1.0))
    def cape(t,a): return {'c0':(3*a*S(t),0,3*a*S(t+.2)),'c1':(7*a*S(t-.15),0,6*a*S(t))}
    def idle(t): return {'chest':(1.6*S(t),0,2*S(t+.1)),'head':(3*S(t),5*S(t+.2),5*S(t)),'jaw':(5+4*S(t),0,0),'auL':(-4*S(t),4*S(t),0),'auR':(-4*S(t+.1),-4*S(t),0),'alL':(-6*S(t-.1),0,0),'alR':(-6*S(t),0,0),'buL':(-6*S(t+.3),0,0),'buR':(-6*S(t+.4),0,0),**cape(t,1)}
    def legs(k,A,bend,lean): return lambda t:{'root':(0,0,0,0,0,.05*C(2*t)),'chest':(lean+2*S(2*t),0,5*S(t)),'body':(lean*.4,2*S(t),-4*S(t)),'head':(-lean*.8,0,0),'huL':(-A*C(t),0,0),'hlL':(-bend*max(0,-S(t)),0,0),'hpL':(bend*.5*max(0,-S(t)),0,0),'huR':(A*C(t),0,0),'hlR':(-bend*max(0,S(t)),0,0),'hpR':(bend*.5*max(0,S(t)),0,0),'auL':(A*.8*C(t)-6*k,6,0),'auR':(-A*.8*C(t)-6*k,-6,0),'alL':(-14*k,0,0),'alR':(-14*k,0,0),'buL':(-A*.5*C(t)-10*k,0,0),'buR':(A*.5*C(t)-10*k,0,0),**{a:(x[0]+8*k,x[1],x[2]) for a,x in cape(t,1.6).items()}}
    def attack(t):
        w=ramp(t,.03,.38)-ramp(t,.40,.53); h=ramp(t,.40,.54)-ramp(t,.70,.96); return {'body':(-6*w+10*h,0,0,0,-.35*h,-.12*h),'chest':(-16*w+24*h,0,-10*w+16*h),'head':(6*w-14*h,0,0),'jaw':(24*w,0,0),'auL':(-30*w-40*h,20*w,0),'auR':(-128*w-50*h,-26*w+10*h,0),'alR':(-30*w-14*h,0,0),'buR':(-50*w-60*h,0,0),'buL':(-40*w-70*h,0,0),'blL':(-10*w-20*h,0,0),**cape(t,2)}
    def roar(t): u=bump(t,0,1)**.45; return {'chest':(-15*u,0,0),'head':(-16*u,6*S(6*t)*u,0),'jaw':(34*u,0,0),'auL':(-60*u,62*u,0),'auR':(-60*u,-62*u,0),'alL':(-34*u,0,0),'alR':(-34*u,0,0),'buL':(-30*u,40*u,0),'buR':(-30*u,-40*u,0),'blL':(-30*u,0,0),'blR':(-30*u,0,0),**cape(3*t,2)}
    def die(t): k=ramp(t,.05,.4); u=ramp(t,.45,.95); return {'root':(0,0,0,0,-.2*u,-1.0*k-.45*u),'body':(14*k+58*u,0,8*u),'chest':(16*k+10*u,0,0),'head':(20*k+16*u,0,20*u),'jaw':(18*k,0,0),'huL':(-72*k-10*u,0,0),'hlL':(108*k*-1*-1 if False else 84*k,0,0),'huR':(20*k,0,0),'hlR':(-96*k,0,0),'auL':(-20*k-50*u,10,0),'auR':(-20*k-60*u,-10,0),'c0':(-10*u,0,0)}
    make('white_king',L,b,E,col,glow,lambda X:-.018*fbm(X,(15,15,5),3),.021,8600,1024,{'idle':(4.0,idle),'walk':(1.9,legs(.6,24,40,5)),'run':(1.05,legs(1.3,34,58,14)),'attack':(1.35,attack),'roar':(2.4,roar),'die':(2.6,die)},.10)
if __name__=='__main__':
    for n in sys.argv[2:]: {'stalker':stalker,'wraith':wraith,'burrower':burrower,'hollow_bear':hollow,'leviathan':leviathan,'white_king':king}[n]()
