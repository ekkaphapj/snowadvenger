"""The polar armour: plates fitted over the expedition suit of either body, bone by bone.
Usage: armor.py <out.json> ; then tools/bake_armor.gd turns it into assets/life/armor_{m,f,rack}.res
Game coordinates: x to the wearer's left, y up, z the way they face."""
import json,struct,sys,math,numpy as np
R=__file__.rsplit('/tools/',1)[0]+'/assets/life/'
V=lambda *a: np.array(a,float)
nrm=lambda v: v/np.linalg.norm(v)
def glb(p):
    d=open(p,'rb').read(); n=struct.unpack('<I',d[12:16])[0]; j=json.loads(d[20:20+n]); b=d[28+n:]
    def acc(i):
        a=j['accessors'][i]; v=j['bufferViews'][a['bufferView']]; t={5126:'<f4',5123:'<u2',5121:'u1',5125:'<u4'}[a['componentType']]; k={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[a['type']]; o=v.get('byteOffset',0)+a.get('byteOffset',0)
        st=v.get('byteStride',0); w=np.dtype(t).itemsize*k
        if st and st!=w: return np.stack([np.frombuffer(b,t,k,o+i*st) for i in range(a['count'])])
        return np.frombuffer(b,t,k*a['count'],o).reshape(-1,k)
    p=j['meshes'][0]['primitives'][0]; q=p['attributes']; s=j['skins'][0]
    return dict(v=acc(q['POSITION']).astype(float),f=acc(p['indices']).reshape(-1,3).astype(int),j=acc(q['JOINTS_0']).astype(int),w=acc(q['WEIGHTS_0']).astype(float),names=[j['nodes'][i]['name'][6:] for i in s['joints']],ibm=acc(s['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1).astype(float))
# kind: 0 plain, 1 painted in the wearer's colour, 2 light, 3 battery bar, 4 visor
MAT={'shell':((.36,.395,.44),.30,.25,0),'grey':((.095,.106,.122),.38,.55,0),'dark':((.022,.025,.031),.52,.2,0),'metal':((.42,.45,.48),.26,.8,0),'accent':((1,1,1),.34,.1,1),'glow':((1,1,1),.3,0,2),'bar':((1,1,1),.3,0,3),'visor':((.010,.014,.020),.06,.9,4)}
class Suit:
    def __init__(s,g):
        s.b=glb(R+f'suit_{g}.glb'); b=s.b; s.J={n:np.linalg.inv(m)[:3,3] for n,m in zip(b['names'],b['ibm'])}
        s.dom=np.array(b['names'])[b['j'][np.arange(len(b['v'])),b['w'].argmax(1)]]; s.parts=[]; s.k=1. if g=='m' else .93
    def tris(s,names): m=np.isin(s.dom,names); return s.b['v'][s.b['f'][m[s.b['f']].all(1)]]
    def fit(s,A,B,ref,names,t0=-.05,t1=1.05,n=16,m=40,lo=.03,hi=.30,smooth=1.6):
        """How far the cloth stands off the line A-B, all the way round. Angle 0 is towards ref."""
        a=B-A; L=np.linalg.norm(a); a=a/L; f=nrm(ref-a*a.dot(ref)); T=s.tris(names); e1,e2=T[:,1]-T[:,0],T[:,2]-T[:,0]; r=np.zeros((n,m)); sd=np.cross(a,f); 
        for i in range(n):
            o=A+a*L*(t0+(t1-t0)*i/(n-1))
            for k in range(m):
                th=k*math.tau/m; d=f*math.cos(th)+sd*math.sin(th); h=np.cross(d,e2); det=(e1*h).sum(1); ok=np.abs(det)>1e-12; iv=np.where(ok,1/np.where(ok,det,1),0); q=o-T[:,0]; u=(q*h).sum(1)*iv; w=np.cross(q,e1); v=(w@d)*iv; t=(w*e2).sum(1)*iv; hit=ok&(u>=-1e-4)&(v>=-1e-4)&(u+v<=1.0002)&(t>.005)&(t<hi); r[i,k]=t[hit].max() if hit.any() else np.nan
        for _ in range(6):
            bad=np.isnan(r)
            if not bad.any(): break
            p=np.stack([np.roll(r,1,1),np.roll(r,-1,1),np.vstack([r[:1],r[:-1]]),np.vstack([r[1:],r[-1:]])]); r=np.where(bad,np.nanmean(p,0) if not np.isnan(p).all(0).any() else np.nan_to_num(np.nanmean(np.where(np.isnan(p).all(0),lo,p),0),nan=lo),r)
        r=np.clip(np.nan_to_num(r,nan=lo),lo,hi); from scipy.ndimage import gaussian_filter,maximum_filter
        r=gaussian_filter(maximum_filter(r,3,mode=('nearest','wrap')),smooth,mode=('nearest','wrap'))
        def S(th,t,up=0.):
            x=(t-t0)/(t1-t0)*(n-1); x=min(max(x,0),n-1.001); y=(th/math.tau*m)%m; i,k=int(x),min(int(y),m-1); fx,fy=x-i,y-k; k2=(k+1)%m; q=(r[i,k]*(1-fy)+r[i,k2]*fy)*(1-fx)+(r[i+1,k]*(1-fy)+r[i+1,k2]*fy)*fx
            return A+a*L*t+(f*math.cos(th)+sd*math.sin(th))*(q+up)
        S.scale=(lambda t: L); S.rad=float(r.mean()); return S
    def add(s,bone,mat,v,f,bar=0.,flat=False): s.parts.append((bone,mat,np.array(v,float),f,bar)); return s
    def patch(s,bone,mat,S,rows,lift=.015,bev=.006,nu=8,sub=3,ridge=0.,base=-.012,bar=0.,flare=0.,both=True):
        """rows: [along, from angle, to angle]. A plate with that outline, its edges bevelled down to the cloth."""
        rows=np.array(rows,float); t=np.concatenate([np.linspace(rows[i,0],rows[i+1,0],sub,endpoint=False) for i in range(len(rows)-1)]+[[rows[-1,0]]]); a=np.interp(t,rows[:,0],rows[:,1]); b=np.interp(t,rows[:,0],rows[:,2]); n=len(t)
        ti=t.copy(); dt=bev/S.scale(0); ti[0]+=dt; ti[-1]-=dt; da=bev/S.rad; f_=lambda i: flare*(1-i/(n-1)) if flare>0 else -flare*i/(n-1)
        us=np.linspace(0,1,nu+1); top=[S(a[i]+da+(b[i]-a[i]-2*da)*u,ti[i],lift+f_(i)+ridge*(1-abs(2*u-1))) for i in range(n) for u in us]
        per=[(0,k) for k in range(nu)]+[(i,nu) for i in range(n-1)]+[(n-1,k) for k in range(nu,0,-1)]+[(i,0) for i in range(n-1,0,-1)]
        decal=bev<=.002; drop=.004 if decal else bev
        rim=[S(a[i]+(b[i]-a[i])*us[k],t[i],lift+f_(i)-drop+ridge*(1-abs(2*us[k]-1))*.6) for i,k in per]; low=[] if decal else [S(a[i]+(b[i]-a[i])*us[k],t[i],base) for i,k in per]
        v=top+rim+low; N=(nu+1)*n; P=len(per); q=[]
        for i in range(n-1):
            for k in range(nu): x=i*(nu+1)+k; q+=[(x,x+1,x+nu+2),(x,x+nu+2,x+nu+1)]
        for e in range(P):
            c=(e+1)%P; i,k=per[e]; i2,k2=per[c]; x,y=i*(nu+1)+k,i2*(nu+1)+k2; q+=[(y,x,N+e),(y,N+e,N+c)]+([] if decal else [(N+c,N+e,N+P+e),(N+c,N+P+e,N+P+c)])
        v=np.array(v); c=v[:N].mean(0); m=N//2; g=np.cross(v[q[0][1]]-v[q[0][0]],v[q[0][2]]-v[q[0][0]]); out=S(a[0]+da,ti[0],lift+.05)-S(a[0]+da,ti[0],lift)
        if g.dot(out)<0: q=[(z,y,x) for x,y,z in q]
        return s.add(bone,mat,v,q,bar)
    def lathe(s,bone,mat,C,ax,prof,n=16,sq=(1,1),ref=V(0,0,1),bar=0.):
        a=nrm(ax); f=nrm(ref-a*a.dot(ref)); d=np.cross(a,f); v=[C+a*y+(f*math.cos(k*math.tau/n)*sq[0]+d*math.sin(k*math.tau/n)*sq[1])*r for r,y in prof for k in range(n)]; q=[]
        for i in range(len(prof)-1):
            for k in range(n): x,y=i*n+k,i*n+(k+1)%n; q+=[(x,y,y+n),(x,y+n,x+n)]
        q+=[(0,k+1,k) for k in range(1,n-1)]; o=(len(prof)-1)*n; q+=[(o,o+k,o+k+1) for k in range(1,n-1)]
        return s.add(bone,mat,v,q,bar)
    def block(s,bone,mat,C,size,ch=.012,B=np.eye(3),taper=(1,1),bar=0.):
        """A box with its edges cut off. B: columns are its own x, y and z; taper: how much narrower it is at the top."""
        h=np.array(size)/2; v=[];q=[]; ix={}
        for sx in(-1,1):
            for sy in(-1,1):
                for sz in(-1,1):
                    for ax in range(3):
                        p=V(sx,sy,sz)*h; 
                        for o in range(3):
                            if o!=ax: p[o]-=V(sx,sy,sz)[o]*ch
                        if sy>0: p[0]*=taper[0]; p[2]*=taper[1]
                        ix[(sx,sy,sz,ax)]=len(v); v.append(C+B@p)
        def face(l):
            c=np.mean([v[i] for i in l],0); g=np.cross(v[l[1]]-v[l[0]],v[l[2]]-v[l[0]]); l=l if g.dot(c-C)>0 else l[::-1]
            for i in range(1,len(l)-1): q.append((l[0],l[i],l[i+1]))
        for ax in range(3):
            o=[i for i in range(3) if i!=ax]
            for sg in(-1,1):
                l=[]
                for a_,b_ in((-1,-1),(1,-1),(1,1),(-1,1)): k=[0,0,0]; k[ax]=sg; k[o[0]]=a_; k[o[1]]=b_; l.append(ix[(*k,ax)])
                face(l)
            for a_ in(-1,1):
                for b_ in(-1,1):
                    k1=[0,0,0]; k1[o[0]]=a_; k1[o[1]]=b_; k2=list(k1); k1[ax]=-1; k2[ax]=1; face([ix[(*k1,o[0])],ix[(*k2,o[0])],ix[(*k2,o[1])],ix[(*k1,o[1])]])
        for sx in(-1,1):
            for sy in(-1,1):
                for sz in(-1,1): face([ix[(sx,sy,sz,a)] for a in range(3)])
        return s.add(bone,mat,v,q,bar)
    def mirror(s,start):
        for bone,mat,v,f,bar in s.parts[start:]: s.parts.append((bone.replace('L ','R '),mat,v*V(-1,1,1),[(c,b,a) for a,b,c in f],bar))
def ball(C,rad,fwd=V(0,0,1),up=V(0,1,0),e=1.):
    f=nrm(fwd); u=nrm(up-f*f.dot(up)); l=np.cross(u,f)   # angle turns from forward towards the left, t climbs towards up
    def S(th,t,lift=0.):
        d=V(math.sin(th)*math.cos(t),math.sin(t),math.cos(th)*math.cos(t)); r=1/(sum(abs(d[i]/rad[i])**(2*e) for i in range(3))**(1/(2*e))); return C+(l*d[0]+u*d[1]+f*d[2])*(r+lift)
    S.scale=lambda t: sum(rad)/3; S.rad=sum(rad)/3; return S
def over(C,rad,e=1.):   # across the head: angle = sideways, t = from the brow over the crown to the nape
    def S(w,t,lift=0.):
        d=V(math.sin(w),math.cos(w)*math.sin(t),math.cos(w)*math.cos(t)); r=1/(sum(abs(d[i]/rad[i])**(2*e) for i in range(3))**(1/(2*e))); return C+d*(r+lift)
    S.scale=lambda t: sum(rad)/3; S.rad=sum(rad)/3; return S
def make(g):
    s=Suit(g); J=s.J; k=s.k; pel,nk,s1,s2,hd=J['Pelvis'],J['Neck'],J['Spine1'],J['Spine2'],J['Head']
    # ---- body: along = 0 at the hips, 1 at the neck; angle 0 in front, positive to the left
    A=V(0,pel[1],.0); B=V(0,nk[1],-.012); T=s.fit(A,B,V(0,0,1),['Pelvis','Spine','Spine1','Spine2','Neck','L Clavicle','R Clavicle'],-.12,.98,lo=.09,hi=.24*k+.02)
    i0=len(s.parts); a_=lambda x: x
    sg=1 if np.dot(T(1.,.5)-T(-1.,.5),V(1,0,0))>0 else -1; T0=T; Q=lambda th,t,l=0.: T0(th*sg,t,l); Q.scale,Q.rad=T.scale,T.rad; T=Q
    p=lambda *a,**w: s.patch(*a,**w)
    p('Spine2','shell',T,[(.615,.16,.50),(.67,.105,.86),(.83,.105,1.10),(.915,.22,.80)],lift=.030,bev=.007,nu=8,sub=2,ridge=.008)
    p('Spine2','accent',T,[(.655,.60,.80),(.675,.60,.92)],lift=.041,bev=.002,nu=3,sub=1)
    p('Spine2','grey',T,[(.60,.92,1.55),(.70,1.02,1.62),(.80,1.18,1.55)],lift=.016,bev=.005,nu=4,sub=2)
    p('Spine2','glow',T,[(.727,.36,.86),(.754,.32,.92)],lift=.0405,bev=.0012,nu=6,sub=1)
    p('Spine2','grey',T,[(.90,.10,.78),(.965,.20,.62)],lift=.020,bev=.005,nu=4,sub=1)
    for i,(t0,t1,w) in enumerate([(.345,.415,.40),(.43,.50,.46),(.515,.585,.52)]):
        p('Spine1' if i else 'Pelvis','grey',T,[(t0,.022,w-.07),(t0+.02,.022,w),(t1,.022,w-.02)],lift=.018,bev=.004,nu=4,sub=1)
        p('Spine1' if i else 'Pelvis','shell',T,[(t0+.005,w+.07,w+.40),(t1,w+.09,w+.52)],lift=.020,bev=.005,nu=4,sub=1)
    p('Spine1','glow',T,[(.40,.975,1.03),(.585,1.10,1.155)],lift=.012,bev=.0012,nu=1,sub=3,base=0)
    p('Pelvis','dark',T,[(.185,0.,math.pi),(.29,0.,math.pi)],lift=.020,bev=.005,nu=12,sub=1)
    p('Pelvis','grey',T,[(.19,.62,1.02),(.285,.62,1.02)],lift=.046,bev=.008,nu=3,sub=1)
    p('Pelvis','grey',T,[(.19,1.12,1.50),(.285,1.12,1.50)],lift=.046,bev=.008,nu=3,sub=1)
    p('Pelvis','accent',T,[(.255,.66,.98),(.265,.66,.98)],lift=.0475,bev=.0012,nu=2,sub=1)
    p('Pelvis','shell',T,[(-.05,1.10,1.62),(.03,.92,1.95),(.155,.86,2.15),(.175,1.0,2.0)],lift=.034,bev=.007,nu=8,sub=2,ridge=.006)
    p('Pelvis','glow',T,[(.02,1.42,1.51),(.135,1.42,1.51)],lift=.0425,bev=.0012,nu=1,sub=2)
    p('Spine2','shell',T,[(.60,1.95,2.35),(.70,1.85,2.50),(.88,1.85,2.45),(.93,2.0,2.35)],lift=.020,bev=.006,nu=4,sub=2)
    for i,(t0,t1) in enumerate([(.33,.40),(.415,.485),(.50,.57)]):
        p('Spine1' if i else 'Pelvis','grey',T,[(t0,math.pi-.44-.06*i,math.pi-.03),(t1,math.pi-.52-.06*i,math.pi-.03)],lift=.018,bev=.004,nu=2,sub=1)
    p('Pelvis','grey',T,[(-.09,2.35,2.95),(.10,2.28,3.06),(.15,2.4,3.06)],lift=.016,bev=.006,nu=4,sub=1)
    # shoulder
    ua,fa,ha=J['L UpperArm'],J['L Forearm'],J['L Hand']; ad=nrm(fa-ua); outw=nrm(V(1,1,0)-ad*ad.dot(V(1,1,0))); F=['L UpperArm','L Forearm','L Clavicle']
    C=ua+outw*.004+ad*.012; Sh=ball(C,V(.118,.118,.112)*k,outw,-ad,1.15)
    p('L UpperArm','dark',Sh,[(-.55,-1.35,1.35),(.6,-1.35,1.35),(.95,-1.0,1.0)],lift=-.006,bev=.004,nu=8,sub=2,base=-.03)
    p('L UpperArm','shell',Sh,[(.10,-1.05,1.05),(.30,-1.32,1.32),(.80,-1.15,1.15),(1.12,-.70,.70)],lift=.016,bev=.008,nu=8,sub=2,ridge=.012)
    p('L UpperArm','glow',Sh,[(-.005,-1.0,1.0),(.070,-1.08,1.08)],lift=.004,bev=.0015,nu=8,sub=1)
    p('L UpperArm','shell',Sh,[(-.52,-.55,.55),(-.36,-1.0,1.0),(-.04,-1.18,1.18)],lift=.008,bev=.007,nu=8,sub=1,ridge=.008)
    p('L UpperArm','accent',Sh,[(.52,-.98,-.62),(.72,-.94,-.62)],lift=.0225,bev=.0015,nu=2,sub=1); p('L UpperArm','accent',Sh,[(.52,.62,.98),(.72,.62,.94)],lift=.0225,bev=.0015,nu=2,sub=1)
    U=s.fit(ua,fa,outw,['L UpperArm','L Forearm'],0.1,1.1,lo=.045,hi=.12)
    p('L UpperArm','grey',U,[(.50,-.95,.95),(.60,-1.25,1.25),(.80,-1.05,1.05),(.86,-.6,.6)],lift=.012,bev=.005,nu=8,sub=1)
    E=ball(fa,V(.072,.072,.074)*k,outw,-ad); p('L Forearm','shell',E,[(-.62,-.40,.40),(-.2,-.72,.72),(.32,-.66,.66),(.66,-.34,.34)],lift=.012,bev=.006,nu=6,sub=2,ridge=.008)
    # forearm: a wide gauntlet with a light down the middle
    fd=nrm(ha-fa); o2=nrm(outw-fd*fd.dot(outw)); W=s.fit(fa,ha,o2,['L Forearm','L Hand'],0.,1.05,lo=.034,hi=.10)
    p('L Forearm','shell',W,[(.13,-.75,.75),(.26,-1.45,1.45),(.72,-1.30,1.30),(.84,-.80,.80)],lift=.013,bev=.006,nu=8,sub=2,ridge=.010,flare=.014)
    p('L Forearm','glow',W,[(.30,-.09,.09),(.72,-.13,.13)],lift=.0315,bev=.0015,nu=2,sub=3,flare=.008)
    for sd in(-1,1): p('L Forearm','accent',W,[(.36,sd*.62-.09,sd*.62+.09),(.60,sd*.62-.09,sd*.62+.09)],lift=.0215,bev=.0015,nu=2,sub=2,flare=.011)
    p('L Forearm','dark',W,[(.80,-math.pi,math.pi),(.97,-math.pi,math.pi)],lift=.012,bev=.005,nu=10,sub=1)
    p('L Forearm','metal',W,[(.88,-math.pi,math.pi),(.905,-math.pi,math.pi)],lift=.0145,bev=.0015,nu=10,sub=1)
    Bh=np.stack([np.cross(fd,o2),fd,o2],1); s.block('L Hand','grey',ha+fd*.050+o2*.030,(.074*k,.070,.022),.007,Bh,(.86,.7)); s.block('L Hand','accent',ha+fd*.048+o2*.0425,(.030,.034,.004),.0015,Bh)
    # legs
    th,ca,fo=J['L Thigh'],J['L Calf'],J['L Foot']; L=s.fit(th,ca,V(0,0,1),['L Thigh','L Calf','Pelvis'],.05,1.05,lo=.055,hi=.14)
    q=1 if np.dot(L(1.,.5)-L(-1.,.5),V(1,0,0))>0 else -1; L0=L; L=lambda a,t,l=0.: L0(a*q,t,l); L.scale,L.rad=L0.scale,L0.rad
    p('L Thigh','shell',L,[(.17,.25,1.15),(.27,-.42,1.62),(.60,-.55,1.42),(.74,-.30,.70)],lift=.017,bev=.007,nu=8,sub=2,ridge=.009)
    p('L Thigh','glow',L,[(.29,.99,1.09),(.62,.80,.90)],lift=.0245,bev=.0015,nu=1,sub=3)
    p('L Thigh','accent',L,[(.33,1.17,1.34),(.45,1.12,1.29)],lift=.0215,bev=.0015,nu=2,sub=2)
    p('L Thigh','grey',L,[(.22,1.80,3.3),(.30,1.74,3.7),(.58,1.62,3.6),(.68,1.9,3.2)],lift=.010,bev=.006,nu=6,sub=1); p('L Thigh','dark',L,[(.77,-1.5,1.7),(.86,-1.5,1.7)],lift=.012,bev=.004,nu=8,sub=1)
    M=s.fit(ca,fo,V(0,0,1),['L Calf','L Foot'],.05,1.05,lo=.045,hi=.13); M0=M; q2=1 if np.dot(M(1.,.5)-M(-1.,.5),V(1,0,0))>0 else -1; M=lambda a,t,l=0.: M0(a*q2,t,l); M.scale,M.rad=M0.scale,M0.rad
    fr=max(L(0.,.97)[2],M(0.,.06)[2])-ca[2]; K=ball(ca+V(0,.004,fr-.070*k),V(.072,.086,.076)*k); p('L Calf','grey',K,[(-.75,-.85,.85),(.70,-.85,.85)],lift=.004,bev=.005,nu=8,sub=4)
    p('L Calf','shell',K,[(-.62,-.22,.22),(-.15,-.62,.62),(.28,-.62,.62),(.62,-.30,.30)],lift=.019,bev=.006,nu=6,sub=2,ridge=.009)
    p('L Calf','shell',M,[(.17,-.50,.50),(.27,-1.05,1.15),(.66,-.98,1.05),(.86,-.55,.55)],lift=.014,bev=.007,nu=8,sub=2,ridge=.016)
    for sd in(-1,1): p('L Calf','glow',M,[(.32,sd*.56-.07,sd*.56+.07),(.72,sd*.47-.06,sd*.47+.06)],lift=.0245,bev=.0015,nu=1,sub=3)
    p('L Calf','grey',M,[(.14,2.2,4.08),(.30,1.75,4.53),(.62,2.0,4.28)],lift=.014,bev=.006,nu=8,sub=2); p('L Calf','accent',M,[(.30,math.pi-.10,math.pi+.10),(.50,math.pi-.07,math.pi+.07)],lift=.0155,bev=.0015,nu=2,sub=2)
    p('L Calf','dark',M,[(.86,-math.pi,math.pi),(.985,-math.pi,math.pi)],lift=.013,bev=.005,nu=10,sub=1)
    v=s.b['v'][np.isin(s.dom,['L Foot','L Toe0'])&(s.b['v'][:,1]<.055)]; lo,hi=v.min(0),v.max(0); c=(lo+hi)/2; z0,z1=lo[2],hi[2]; W_=hi[0]-lo[0]
    s.block('L Foot','dark',V(c[0],.022,(z0+z1)/2),(W_+.010,.040,z1-z0+.016),.012); s.block('L Foot','shell',V(c[0],.062,z1-.055),(W_+.006,.070,.112),.018,taper=(.70,.60)); s.block('L Foot','grey',V(c[0],.068,z0+.034),(W_*.86,.084,.074),.016,taper=(.8,.8)); s.block('L Foot','glow',V(c[0]+W_/2+.004,.030,(z0+z1)/2-.01),(.006,.008,.100),.002)
    # helmet, left half
    Hc=hd+V(0,.108,.012); hr=V(.124,.158,.150)*(1+(k-1)*.35); H=ball(Hc,hr,e=1.12); O=over(Hc,hr,1.12)
    p('Head','shell',O,[(.66,.215,.72),(.95,.195,.98),(1.9,.195,1.05),(2.55,.215,.80)],lift=.014,bev=.006,nu=6,sub=3)
    p('Head','glow',O,[(.80,.138,.186),(2.25,.138,.186)],lift=.006,bev=.0012,nu=1,sub=5)
    p('Head','shell',H,[(-.98,.50,.95),(-.62,.60,1.42),(-.40,.98,1.50),(-.20,1.36,1.52)],lift=.018,bev=.006,nu=5,sub=2)
    p('Head','grey',H,[(-.92,.38,.60),(-.60,.42,.72)],lift=.020,bev=.005,nu=3,sub=1)
    p('Head','shell',H,[(-.80,2.15,2.95),(-.45,1.98,3.02),(.10,1.95,3.02),(.34,2.10,2.95)],lift=.013,bev=.006,nu=4,sub=2)
    p('Head','glow',H,[(-.50,3.045,3.12),(.22,3.045,3.12)],lift=.005,bev=.0012,nu=1,sub=3)
    e=Hc+V(hr[0]*.96,-.012,-.022); s.lathe('Head','grey',e,V(1,0,0),[(.046,-.02),(.046,.014),(.038,.022)],16); s.lathe('Head','glow',e,V(1,0,0),[(.032,.018),(.032,.0245),(.026,.0245)],16); s.lathe('Head','dark',e,V(1,0,0),[(.025,.02),(.025,.027),(.018,.029)],12)
    # the pack: a battery between two cells
    zb=T(math.pi,.75)[2]; pk=V(0,A[1]+(B[1]-A[1])*.735,zb-.030)
    s.block('Spine2','shell',pk+V(.082*k,.012,-.006),(.075*k,.290*k,.092),.020,np.array([[math.cos(.22),0,-math.sin(.22)],[0,1,0],[math.sin(.22),0,math.cos(.22)]]),(.82,.80))
    s.lathe('Spine2','metal',pk+V(.128*k,-.105,.004),V(.12,1,0),[(.020,-.03),(.032,-.02),(.032,.12),(.022,.14)],14); s.lathe('Spine2','glow',pk+V(.1215*k,-.140,.004),V(.12,1,0),[(.016,-.004),(.024,.002),(.024,.010)],14)
    s.lathe('Spine2','accent',pk+V(.131*k,-.045,.004),V(.12,1,0),[(.0335,0),(.0335,.012)],14)
    s.mirror(i0)
    # ---- along the middle
    p('Spine2','dark',T,[(.62,-.12,.12),(.90,-.13,.13)],lift=.024,bev=.004,nu=4,sub=3)
    for i in range(4): p('Spine2','bar',T,[(.655+i*.058,-.060-.004*i,.060+.004*i),(.69+i*.058,-.063-.004*i,.063+.004*i)],lift=.028,bev=.0015,nu=2,sub=1,bar=(i+.5)/4)
    p('Pelvis','shell',T,[(.175,-.20,.20),(.24,-.28,.28),(.30,-.18,.18)],lift=.032,bev=.006,nu=4,sub=1); p('Pelvis','glow',T,[(.218,-.10,.10),(.250,-.13,.13)],lift=.0335,bev=.0015,nu=2,sub=1)
    p('Pelvis','grey',T,[(-.10,-.14,.14),(.08,-.32,.32),(.15,-.36,.36)],lift=.020,bev=.006,nu=6,sub=2)
    N=ball(V(0,nk[1]-.020,nk[2]+.012),V(.128,.128,.130)*k); 
    p('Spine2','dark',N,[(-.55,-math.pi,math.pi),(.42,-math.pi,math.pi)],lift=0,bev=.006,nu=14,sub=3)
    p('Spine2','shell',N,[(-.15,.62,2*math.pi-.62),(.20,.80,2*math.pi-.80),(.52,1.25,2*math.pi-1.25)],lift=.014,bev=.006,nu=12,sub=1)
    s.block('Spine2','dark',pk+V(0,.0,.004),(.150*k,.300*k,.090),.018,taper=(.9,.8)); s.block('Spine2','grey',pk+V(0,.015,-.046),(.062,.235*k,.030),.010)
    for i in range(5): s.block('Spine2','bar',pk+V(0,-.068+i*.040*k,-.0615),(.036,.024,.006),.002,bar=(i+.5)/5)
    p('Head','dark',H,[(-1.05,-math.pi,math.pi),(1.25,-math.pi,math.pi)],lift=0.,bev=.004,nu=16,sub=7)
    p('Head','visor',H,[(-.46,-.62,.62),(-.24,-1.02,1.02),(.02,-1.34,1.34),(.30,-1.30,1.30),(.52,-.86,.86)],lift=.013,bev=.005,nu=14,sub=2,ridge=.004)
    p('Head','shell',O,[(.60,-.105,.105),(.95,-.125,.125),(2.65,-.115,.115)],lift=.024,bev=.006,nu=4,sub=7,ridge=.006)
    p('Head','accent',O,[(.75,-.035,.035),(1.30,-.03,.03)],lift=.0305,bev=.0012,nu=2,sub=4)
    p('Head','glow',H,[(.555,-.68,.68),(.615,-.56,.56)],lift=.0125,bev=.0015,nu=10,sub=1)
    p('Head','shell',H,[(-1.02,-.26,.26),(-.80,-.34,.34),(-.52,-.38,.38)],lift=.032,bev=.007,nu=6,sub=2,ridge=.008)
    for y in(-.86,-.72): p('Head','dark',H,[(y,-.17,.17),(y+.05,-.18,.18)],lift=.0405,bev=.002,nu=4,sub=1)
    return s
def arrays(parts):
    """Corners split where two faces meet at more than 32 degrees."""
    O=dict(p=[],n=[],c=[],u=[],b=[],i=[])
    for bone,mat,v,f,bar in parts:
        f=np.array(f); a,b,c=v[f[:,0]],v[f[:,1]],v[f[:,2]]; fn=np.cross(b-a,c-a); ar=np.linalg.norm(fn,axis=1); ok=ar>1e-10; f,fn,ar=f[ok],fn[ok],ar[ok]; un=fn/ar[:,None]; at={}
        key=[tuple(np.round(x*20000).astype(int)) for x in v]
        for t,tr in enumerate(f):
            for x in tr: at.setdefault(key[x],[]).append(t)
        col,ro,me,kind=MAT[mat]; seen={}
        for t,tr in enumerate(f):
            for x in tr:
                l=[q for q in at[key[x]] if un[q]@un[t]>.848]; n=fn[l].sum(0); n=n/np.linalg.norm(n); kk=(key[x],tuple(np.round(n*200).astype(int)))
                if kk not in seen:
                    seen[kk]=len(O['p']); O['p'].append(v[x].round(5).tolist()); O['n'].append(n.round(4).tolist()); O['c'].append([*col,ro]); O['u'].append([kind+.5,bar if kind==3 else me]); O['b'].append(bone)
                O['i'].append(seen[kk])
    return O
def rack(s):
    """The empty suit with its arms hanging, undersuit and all, as one stiff mesh."""
    b=s.b; J=s.J; X={}
    def rot(a,to): a,to=nrm(a),nrm(to); v=np.cross(a,to); c=a@to; K=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]]); return np.eye(3)+K+K@K/(1+c)
    for sd,x in(('L ',1),('R ',-1)):
        u,f,h=J[sd+'UpperArm'],J[sd+'Forearm'],J[sd+'Hand']; R1=rot(f-u,V(x*.20,-1,.02)); f2=u+R1@(f-u); R2=rot(R1@(h-f),V(x*.06,-1,.24))@R1; X[sd+'UpperArm']=(R1,u,u); X[sd+'Forearm']=(R2,f,f2); h2=f2+R2@(h-f); X[sd+'Hand']=(R2,h,h2)
        for n in('Finger0','Finger1'): X[sd+n]=(R2,h,h2)
    I=(np.eye(3),V(0,0,0),V(0,0,0)); mv=lambda n,v: (v-X.get(n,I)[1])@X.get(n,I)[0].T+X.get(n,I)[2]
    P=[('',m,mv(n,v),f,bar) for n,m,v,f,bar in s.parts]; w=np.zeros_like(b['v'])
    for c in range(4):
        for ji,n in enumerate(b['names']): m=b['j'][:,c]==ji; w[m]+=mv(n,b['v'][m])*b['w'][m,c:c+1]
    P.append(('','dark',w,b['f'].tolist(),0.)); return P
if __name__=='__main__':
    out={}
    for g in 'mf':
        s=make(g); from collections import Counter; C=Counter()
        for b,m,v,f,_ in s.parts: C[(b,m)]+=len(f)
        print(C.most_common(14)); out[g]=arrays(s.parts); print(g,'tris',len(out[g]['i'])//3,'verts',len(out[g]['p']))
        if g=='m': out['rack']=arrays(rack(s)); print('rack',len(out['rack']['i'])//3)
    json.dump(out,open(sys.argv[1],'w'))
