"""Sculpts the three caves below the mountains: the shape as two height fields (floor and ceiling), crystals, columns
and webs, and the light of everything that glows, stored in the corners of the triangles so that it costs nothing to draw.

    python3 tools/caves/sculpt.py <folder with h_*.bin> <names...>     then tools/caves/pack.gd

h_*.bin: ground heights around each site, written by tools/caves/heights.gd. Local axes: x into the mountain, z along
the road; the left side of the road is mirrored at the very end."""
import sys, os, json, math, numpy as np
from scipy.ndimage import map_coordinates, gaussian_filter, distance_transform_edt
D=sys.argv[1]; C=.6
rng=np.random.default_rng(3)
sm=lambda a,b,x: (lambda t: t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1))
_g=np.random.default_rng(77).standard_normal((9,64,64))
def noise(x,z,f,k=0): # smooth, about -1..1
    return map_coordinates(gaussian_filter(_g[k],1.0,mode='wrap')*3.2,[(x*f)%64,(z*f)%64],order=1,mode='grid-wrap')
def fbm(x,z,f,k=0): return noise(x,z,f,k)+.5*noise(x,z,f*2.1,k+1)+.25*noise(x,z,f*4.3,k+2)
def grid(F,a,b):
    r=map_coordinates(F.astype(float) if F.dtype==bool else F,[np.atleast_1d(a),np.atleast_1d(b)],order=1,mode='nearest'); return r if np.ndim(a) else r[0]
class Cave:
    def __init__(s,name,d0,box):
        s.name=name; h=np.fromfile(f'{D}/h_{name}.bin',np.float32); s.cx,s.side,s.z0=map(float,h[:3]); s.H=h[3:].reshape(161,241).astype(float); s.d0=d0
        s.x0,s.x1,s.zz0,s.zz1=box; s.nx=int((s.x1-s.x0)/C)+1; s.nz=int((s.zz1-s.zz0)/C)+1; s.X,s.Z=np.meshgrid(s.x0+np.arange(s.nx)*C,s.zz0+np.arange(s.nz)*C)
        s.y0=float(s.ground(0,0)); s.T=s.ground(s.X,s.Z)-s.y0; s.segs=[]; s.cut=[]; s.lanes=[]; s.pil=[]; s.pools=[]; s.lights=[]; s.poi={}; s.tris={}; s.solids=[]; s.zones=[]; s.nodes=[]; s.lamps=[]; s.ribs=0
    def ground(s,x,z): return grid(s.H,np.asarray(z,float)+80,np.asarray(x,float)+s.d0+20)
    # a passage from a to b: (x, height, z, half width, headroom)
    def way(s,pts,zone,hall=0):
        z=s.zone(zone); s.nodes+= [(p[0],p[2]) for p in pts]
        for a,b in zip(pts,pts[1:]): s.segs.append((a,b,z,hall,1,1))
    def room(s,x,y,z,rx,rz,h,zone,hall=0): r=min(rx,rz); s.segs.append(((x,y,z,r,h),(x+.01,y,z,r,h),s.zone(zone),hall,rx/r,rz/r)); s.nodes.append((x,z))
    def zone(s,n):
        if n not in s.zones: s.zones.append(n)
        return s.zones.index(n)
    def carve(s,rough=.75,edge=.9):
        X,Z=s.X,s.Z; Ss=[];Ys=[];Hs=[];Zn=[];Ha=[];Rs=[]
        for a,b,zn,hall,ex,ez in s.segs:
            ax,ay,az,ar,ah=a; bx,by,bz,br,bh=b; dx,dz=bx-ax,bz-az; L=dx*dx+dz*dz; t=np.clip(((X-ax)*dx+(Z-az)*dz)/max(L,1e-6),0,1); q=np.hypot((X-ax-t*dx)/ex,(Z-az-t*dz)/ez); r=ar+(br-ar)*t; tt=t*t*(3-2*t)*.5+t*.5
            Ss.append((r-q)*min(ex,ez)); Ys.append(ay+(by-ay)*tt); Hs.append(ah+(bh-ah)*t); Zn.append(zn); Ha.append(hall); Rs.append(r)
        S=np.array(Ss); m=S.max(0); w=np.exp(np.clip(S-m,-9,0)*1.15)*np.clip(S+3.0,.02,None); w/=w.sum(0); y=(w*np.array(Ys)).sum(0); H=(w*np.array(Hs)).sum(0); hall=(w*np.array(Ha)[:,None,None]).sum(0); R=(w*np.array(Rs)).sum(0); zn=np.array(Zn)[S.argmax(0)]
        S=m+.25*np.log(np.exp(np.clip((S-m)*4,-20,0)).sum(0)); nat=1-hall
        S=S+(rough*fbm(X,Z,.13)*.62+.25*noise(X,Z,.55,4))*nat*sm(-2,7,X)
        for x,z,r in s.pil: S=np.minimum(S,np.hypot(X-x,Z-z)-r*(1+.18*noise(X,Z,.8,5)*nat))
        W=np.clip(R*.80,1.2,5.2)*nat+1.1*hall; u=np.clip(S/W,0,1); dome=np.sqrt(np.clip(1-(1-u)**2,0,1)); dome=dome*nat+hall*(np.clip(u*3.2,0,1)*.70+.30*np.sqrt(np.clip(1-(1-np.clip(S/np.maximum(R,1),0,1))**2,0,1)))
        big=sm(4.5,9,H); near=sm(1.5,9,X)
        c=y+.12+H*dome*(1+nat*(.15*fbm(X,Z,.10,2)))-nat*dome*(np.clip(1-np.abs(noise(X,Z,.32,6))*1.9,0,1)**3*(.5+1.7*big)+.35*np.abs(noise(X,Z,.8,1)))
        if s.ribs: c-=dome*s.ribs*np.clip(np.sin((X*.8+Z*.55+2*noise(X,Z,.1,3))*2.0),0,1)**2
        f=y+(edge*(1-u)**3+.13*fbm(X,Z,.22,3)*np.clip(u*3,0,1)+.05*noise(X,Z,.9,5))*(nat+.10*hall)*near
        walk=S-W*(1-np.sqrt(np.clip(1-np.minimum(2.05/np.maximum(H,2.3),1)**2,0,1)))-.12
        for x,z,r,d in s.pools: q=np.hypot(X-x,Z-z)-r*(1+.12*noise(X,Z,.3,2)); f=f-d*sm(.8,-1.6,q); walk=np.minimum(walk,q-.1)
        for (a,b,r,d) in s.cut:
            a=np.array(a);b=np.array(b);ab=b-a;t=np.clip(((X-a[0])*ab[0]+(Z-a[1])*ab[1])/(ab@ab),0,1); q=r*(1+.10*noise(X,Z,.35,4))-np.hypot(X-a[0]-t*ab[0],Z-a[1]-t*ab[1]); lane=np.full(X.shape,-99.)
            for pts,lw in s.lanes:
                for p,p2 in zip(pts,pts[1:]): p=np.array(p);p2=np.array(p2);e=p2-p;t=np.clip(((X-p[0])*e[0]+(Z-p[1])*e[1])/(e@e),0,1); lane=np.maximum(lane,lw-np.hypot(X-p[0]-t*e[0],Z-p[1]-t*e[1]))
            f=f-d*sm(-.1,1.0,q)*sm(.05,-.95,lane); walk=np.minimum(walk,np.maximum(-q-.1,lane-.22))
        # out into the daylight: the way down begins level with the snow
        k=sm(-1.0,8.5,X); f=s.T*(1-k)+f*k; mouth=X<24; c=np.where(mouth,c,np.minimum(c,s.T-1.4)); f=np.minimum(f,np.where(mouth,s.T-.02,s.T-1.6))
        c=np.maximum(c,f); shut=S<=0; crease=np.where(shut,f,0); c=np.where(shut,f,c); s.S,s.f,s.c,s.walk,s.u,s.zn=S,f,c,np.where(shut,np.minimum(walk,S),walk),u,zn
        s.open=mouth&(c>s.T-.45)&(S>0); s.hall=hall
        # keep only what can be reached from the door
        from scipy.ndimage import label
        lb,_=label(s.walk>.28); ok=lb==lb[s.at(1.5,0)]; s.walk=np.where((s.walk>.28)&~ok,-.5,s.walk)
    def at(s,x,z): return int(round((z-s.zz0)/C)),int(round((x-s.x0)/C))
    def smp(s,F,x,z): return grid(F,(np.asarray(z,float)-s.zz0)/C,(np.asarray(x,float)-s.x0)/C)
    def fl(s,x,z): return float(s.smp(s.f,x,z))
    def ce(s,x,z): return float(s.smp(s.c,x,z))
    def light(s,x,y,z,col,i,r=9.): s.lights.append((x,y,z,*col,i,r))
    def lamp(s,x,y,z,col,e,r): s.lamps.append([x,y,z,*col,e,r]) # a real light, for people and animals; the nearest few are lit
    # ---------------------------------------------------------------- things
    def add(s,mat,v,f,col=None,n=None):
        q=s.tris.setdefault(mat,[[],[],[],[],0]); v=np.asarray(v,float); f=np.asarray(f,int).reshape(-1,3); p=v[f].reshape(-1,3); fn=np.cross(p[1::3]-p[0::3],p[2::3]-p[0::3]); fn/=np.linalg.norm(fn,axis=1,keepdims=True)+1e-9; nn=np.repeat(fn,3,0) if n is None else np.asarray(n)[f].reshape(-1,3)
        cc=np.tile(np.array(col if col is not None else (1,1,1,0),float),(len(p),1)) if col is None or np.ndim(col)==1 else np.asarray(col)[f].reshape(-1,4); q[0].append(p); q[1].append(nn); q[2].append(cc); q[3].append(np.arange(len(p))+q[4]); q[4]+=len(p)
    def prism(s,mat,a,b,r0,r1,n=6,col=(1,1,1),tip=.22,tw=0.):
        a=np.array(a,float);b=np.array(b,float);d=b-a;L=np.linalg.norm(d);d/=L;q=np.cross(d,[.31,.2,.93]);q/=np.linalg.norm(q);w=np.cross(d,q);v=[];cl=[]
        for t,r in ((0,r0),(1-tip,r1),(1,0.)):
            for k in range(n): g=TAU*k/n+tw*t; v.append(a+d*L*t+(q*math.cos(g)+w*math.sin(g))*r*(1+.16*math.sin(k*2.4+L))); cl.append((*col,t))
        F=[]
        for j in range(2):
            for k in range(n): x=j*n+k;y=j*n+(k+1)%n; F+=[(x,x+n,y),(y,x+n,y+n)]
        s.add(mat,v,F,np.array(cl))
    def cluster(s,x,z,size,col,n=7,up=1,glow=1.,lamp=0.,lean=None,solid=True):
        y=(s.fl if up>0 else s.ce)(x,z); base=np.array((x,y-.25*up*size**.5,z)); lean=np.array((0,0) if lean is None else lean,float)
        for k in range(n):
            g=rng.uniform(0,TAU); far=0 if k==0 else rng.uniform(.18,.6); l=size*(1 if k==0 else rng.uniform(.25,.72)); o=np.array((math.cos(g),0,math.sin(g)))*far*size*.34; d=np.array((math.cos(g)*far*1.05+lean[0],up,math.sin(g)*far*1.05+lean[1])); d/=np.linalg.norm(d); r=l*rng.uniform(.085,.135); p=base+o; e=p+d*l; h=s.ce(e[0],e[2])-.15 if up>0 else -99
            if up>0 and e[1]>h>p[1]+.3: e=p+d*l*(h-p[1])/(e[1]-p[1])
            s.prism('crystal',p,e,r,r*.9,6,tuple(np.array(col)*rng.uniform(.75,1.15)),rng.uniform(.14,.3))
        if glow: s.light(x+lean[0]*size*.3,y+up*size*.45,z+lean[1]*size*.3,col,glow*size**1.15,4+size*2.4)
        if lamp: s.lamp(x,y+up*size*.6,z,col,lamp,5+size*2.2)
        if solid and up>0 and size>.9: s.round(x,z,size*.20)
    def round(s,x,z,r): q=np.hypot(s.X-x,s.Z-z)-r; s.walk=np.minimum(s.walk,q)
    def icicles(s,n,big=1.,mat='ice',where=None):
        ok=(s.u>.25)&(s.c-s.f>3.2)&~s.open&(s.X>10); ok&= True if where is None else where; I=np.argwhere(ok)
        for i in rng.choice(len(I),min(n,len(I)),False):
            z,x=I[i]; x=s.X[z,x]+rng.uniform(-.3,.3); z=s.Z[z,0]+rng.uniform(-.3,.3); y=s.ce(x,z); room=y-s.fl(x,z); l=min(room-2.4,rng.uniform(.4,1.6)*big*(1+.07*room)); r=l*rng.uniform(.05,.09)+.03
            if l>.25: s.prism(mat,(x,y+.3,z),(x+rng.uniform(-.05,.05),y-l,z),r*1.4,r*.7,5,(.8,.9,1.),.62)
    def edges(s,lo=.25,hi=1.3,cond=None):
        ok=(s.S>lo)&(s.S<hi)&(s.X>12)&(s.c-s.f>1.0); ok&= True if cond is None else cond; return np.argwhere(ok)
    def block(s,x,y,z,sx,sy,sz,rot=0,mat='stone',col=(1,1,1,0),tilt=0):
        v=np.array([(a,b,c) for a in(-.5,.5) for b in(0,1) for c in(-.5,.5)])*(sx,sy,sz); ct,st=math.cos(tilt),math.sin(tilt); v=np.c_[v[:,0]*ct-v[:,1]*st,v[:,0]*st+v[:,1]*ct,v[:,2]]; cr,sr=math.cos(rot),math.sin(rot); v=np.c_[v[:,0]*cr-v[:,2]*sr,v[:,1],v[:,0]*sr+v[:,2]*cr]+(x,y,z)
        s.add(mat,v,[(0,1,2),(1,3,2),(4,6,5),(5,6,7),(0,4,1),(1,4,5),(2,3,6),(3,7,6),(1,5,3),(3,5,7),(0,2,4),(2,6,4)],col)
    def column(s,x,z,r,h=None,n=12,broken=0):
        y=s.fl(x,z)-.2; h=(s.ce(x,z)-y+.3) if h is None else h; rows=[(0,1.45),(.35,1.45),(.45,1.12),(.8,1.0),(h-1.1,.90),(h-.8,1.05),(h-.45,1.4),(h,1.5)] if not broken else [(0,1.45),(.35,1.45),(.45,1.12),(.8,1.0),(h,.95)]
        v=[];F=[]
        for t,k in rows:
            for i in range(n): g=TAU*i/n; q=r*k*(1 if (i%2 or t<.7 or t>h-1 and not broken) else .90); v.append((x+q*math.cos(g),y+t+(rng.uniform(-.5,.3) if broken and t==h else 0),z+q*math.sin(g)))
        for j in range(len(rows)-1):
            for i in range(n): a=j*n+i;b=j*n+(i+1)%n; F+=[(a,a+n,b),(b,a+n,b+n)]
        if broken: v.append((x,y+h-.1,z)); k=len(v)-1; j=(len(rows)-1)*n; F+=[(j+i,k,j+(i+1)%n) for i in range(n)]
        s.add('stone',v,F); s.round(x,z,r*1.4)
    def web(s,a,b,c,n=7,m=6,sag=.12,col=(.8,.85,.95,.2)): # a triangle of thread between three points
        a,b,c=(np.array(q,float) for q in (a,b,c)); mid=(a+b+c)/3+(0,-sag*3,0); rim=[]
        for p,q in ((a,b),(b,c),(c,a)): rim+=[p+(q-p)*t for t in np.linspace(0,1,n//3+2)[:-1]]
        w=.011; k=len(rim)
        def thread(p,q): 
            e=q-p; e/=np.linalg.norm(e)+1e-9; u=np.cross(e,(0,1,0)); u=u/(np.linalg.norm(u)+1e-9)*w; o=np.cross(e,u); s.add('web',[p-u,p+u,q+u,q-u,p-o,p+o,q+o,q-o],[(0,1,2),(0,2,3),(4,5,6),(4,6,7)],col)
        for r in rim: thread(mid,r)
        for j in range(1,m):
            t=j/m; ring=[mid+(r-mid)*t+(0,-.10*math.sin(t*math.pi),0) for r in rim]
            for i in range(k): thread(ring[i],ring[(i+1)%k])
    def tube(s,mat,pts,rad,n=7,col=(1,1,1,0)):
        pts=np.array(pts,float); v=[];nn=[];F=[]
        for i,p in enumerate(pts):
            t=pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]; t/=np.linalg.norm(t)+1e-9; u=np.cross(t,(.21,.35,.91)); u/=np.linalg.norm(u); w=np.cross(t,u)
            for k in range(n): g=TAU*k/n; d=u*math.cos(g)+w*math.sin(g); v.append(p+d*rad[i]); nn.append(d)
        for i in range(len(pts)-1):
            for k in range(n): a=i*n+k;b=i*n+(k+1)%n; F+=[(a,a+n,b),(b,a+n,b+n)]
        s.add(mat,v,F,col,nn)
    def orb(s,mat,c,r,sq=(1,1,1),col=(1,1,1,0),n=9,m=6):
        v=[];nn=[];F=[]
        for j in range(m+1):
            for i in range(n): a=math.pi*j/m;g=TAU*i/n;d=np.array((math.sin(a)*math.cos(g),math.cos(a),math.sin(a)*math.sin(g))); v.append(np.array(c)+d*np.array(sq)*r); nn.append(d)
        for j in range(m):
            for i in range(n): a=j*n+i;b=j*n+(i+1)%n; F+=[(a,b,a+n),(b,b+n,a+n)]
        s.add(mat,v,F,col,nn)
    # ---------------------------------------------------------------- baked light
    def shade(s,P,N,amb,deep):
        E=np.tile(np.array(amb,float),(len(P),1)); f=s.smp(s.f,P[:,0],P[:,2]); c=s.smp(s.c,P[:,0],P[:,2]); u=s.smp(s.u,P[:,0],P[:,2])
        occ=.45+.55*np.clip(np.where(N[:,1]>0,(c-P[:,1])/2.2,(P[:,1]-f)/2.2),0,1)*np.clip(.35+u*1.6,0,1); E*=occ[:,None]
        day=np.exp(-np.clip(P[:,0]-6,0,None)/6.5)[:,None]*np.array((.62,.78,1.0))*.85; E+=day*occ[:,None]
        for x,y,z,r,g,b,i,rad in s.lights:
            d=np.array((x,y,z))-P; q=np.linalg.norm(d,axis=1); m=np.nonzero(q<rad*2.6)[0]
            if not len(m): continue
            d=d[m];q=q[m];l=(d/q[:,None]*N[m]).sum(1); a=i*np.clip(l*.8+.2,.04,1)/(1+(q/rad*2.3)**2)*sm(rad*2.6,rad*1.2,q); vis=np.ones(len(m))
            for t in (.12,.25,.38,.5,.62,.75,.87): e=P[m]+N[m]*.25+d*t; vis*=np.clip(.12+((e[:,1]>s.smp(s.f,e[:,0],e[:,2])-.2)&(e[:,1]<s.smp(s.c,e[:,0],e[:,2])+.2)),0,1)
            E[m]+=(a*vis)[:,None]*np.array((r,g,b))
        g={'crystal':.13,'city':1.,'hive':.62}[s.name]; E=E*g/(1+E.max(1,keepdims=True)*g*(.30 if g<1 else .08)) # bright places keep their colour
        return np.clip(E,0,4)
    def mesh(s): # floor and ceiling as one sheet, cut into blocks
        out=[]; idx=-np.ones((2,s.nz,s.nx),int); P=[];N=[];n=0; X,Z=s.X,s.Z; Cc=np.where(s.open,s.T+.02,s.c); inn=s.S>0
        cell=inn[:-1,:-1]|inn[1:,:-1]|inn[:-1,1:]|inn[1:,1:]; o4=s.open[:-1,:-1]&s.open[1:,:-1]&s.open[:-1,1:]&s.open[1:,1:]
        def norm(F,sg): gz,gx=np.gradient(F,C); v=np.stack([-gx*sg,np.full(F.shape,float(sg)),-gz*sg],-1); return v/np.linalg.norm(v,axis=2,keepdims=True)
        Fs=(s.f,Cc); Ns=(norm(s.f,1),norm(Cc,-1)); T=[]
        for k in (0,1):
            for iz,ix in np.argwhere(cell if k==0 else cell&~o4):
                q=[(iz,ix),(iz,ix+1),(iz+1,ix),(iz+1,ix+1)]; a=[]
                for w in q:
                    if idx[(k,*w)]<0: idx[(k,*w)]=n; n+=1; P.append((X[w],Fs[k][w],Z[w])); N.append(Ns[k][w])
                    a.append(idx[(k,*w)])
                d=abs(Fs[k][q[0]]-Fs[k][q[3]])<abs(Fs[k][q[1]]-Fs[k][q[2]]); t=[(a[0],a[2],a[3]),(a[0],a[3],a[1])] if d else [(a[0],a[2],a[1]),(a[1],a[2],a[3])]
                T+=[(int(s.X[iz,ix]//26),int(s.Z[iz,ix]//26),*(v if k==0 else v[::-1])) for v in t]
        return np.array(P),np.array(N),np.array(T)
    def nav(s):
        pts=[(1.5,0.),(-3.5,0.)]+[p for p in s.nodes if float(s.smp(s.walk,*p))>.4]+[(v[0],v[2]) for v in s.poi.values() if float(s.smp(s.walk,v[0],v[2]))>.35]; I=np.argwhere(s.walk>.75); rng2=np.random.default_rng(1)
        for i in rng2.permutation(len(I)):
            x,z=s.X[0,I[i][1]],s.Z[I[i][0],0]
            if all((x-a)**2+(z-b)**2>3.1**2 for a,b in pts): pts.append((x,z))
        E=[]; pts=np.array(pts)
        for i in range(len(pts)):
            for j in range(i+1,len(pts)):
                d=math.dist(pts[i],pts[j])
                if d<8.5:
                    t=np.linspace(0,1,int(d/.3)+2); q=pts[i][None]*(1-t[:,None])+pts[j][None]*t[:,None]; w=s.smp(s.walk,q[:,0],q[:,1])
                    if w.min()>.33 or (min(i,j)<2 and w.min()>.05): E.append((i,j))
        while 1: # one graph: join what a bend has kept apart
            c=list(range(len(pts)))
            def root(i):
                while c[i]!=i: i=c[i]
                return i
            for i,j in E: c[root(i)]=root(j)
            best=None
            for i in range(len(pts)):
                for j in range(i+1,len(pts)):
                    d=math.dist(pts[i],pts[j])
                    if root(i)!=root(j) and d<9:
                        t=np.linspace(0,1,int(d/.3)+2); q=pts[i][None]*(1-t[:,None])+pts[j][None]*t[:,None]; w=s.smp(s.walk,q[:,0],q[:,1]).min()
                        if w>.1 and (best is None or w>best[0]): best=(w,i,j)
            if best is None: break
            E.append(best[1:])
        print('  parts',len({root(i) for i in range(len(pts))})); return [[float(a),s.fl(a,b),float(b)] for a,b in pts],E
    def save(s,amb,deep):
        P,N,T=s.mesh(); E=s.shade(P,N,amb,deep); sd=s.side; o={'name':s.name,'origin':[s.cx+sd*s.d0,s.y0,s.z0],'side':sd,'grid':[s.x0,s.zz0,C,s.nx,s.nz],'zones':s.zones,'lamps':s.lamps,'poi':{k:list(map(float,v)) for k,v in s.poi.items()},'pools':[[x,s.fl(x,z)+d*.80,z,r] for x,z,r,d in s.pools],'surfaces':[]}
        o['nav'],o['edges']=s.nav(); bin=[]
        def put(a,t): a=np.ascontiguousarray(a,t); bin.append(a.tobytes()); return [sum(map(len,bin[:-1])),len(bin[-1])]
        fix=lambda a: np.c_[a[:,0]*sd,a[:,1],a[:,2]]
        for b in sorted({tuple(t[:2]) for t in T}):
            t=T[(T[:,0]==b[0])&(T[:,1]==b[1])][:,2:]; u,i=np.unique(t,return_inverse=True); i=i.reshape(-1,3); i=i if sd<0 else i[:,::-1]
            o['surfaces'].append({'mat':'wall','v':put(fix(P[u]),'<f4'),'n':put(fix(N[u]),'<f4'),'c':put(np.c_[np.sqrt(E[u]/4),np.ones(len(u))],'<f4'),'i':put(i,'<i4')})
        for m,(v,n,c,_,_) in s.tris.items():
            v=np.concatenate(v);n=np.concatenate(n);c=np.concatenate(c); L=s.shade(v,n,amb,deep) if m!='crystal' else c[:,:3]*2; c=np.c_[np.sqrt(np.clip(L*(c[:,:3] if m!='crystal' else 1),0,4)/4),c[:,3]]; q=np.unique(np.round(np.c_[v,n,c],4),axis=0,return_inverse=True); i=q[1].reshape(-1,3); q=q[0]; i=i if sd<0 else i[:,::-1]
            o['surfaces'].append({'mat':m,'v':put(fix(q[:,:3]),'<f4'),'n':put(fix(q[:,3:6]),'<f4'),'c':put(q[:,6:10],'<f4'),'i':put(i,'<i4')})
        flat=lambda F,lo,hi: np.where(s.S>-1.3,np.clip(F,lo,hi),0)
        o['floor']=put(flat(s.f,-60,60),'<f4'); o['ceil']=put(np.where(s.open,60,flat(s.c,-60,60)),'<f4'); o['walk']=put(np.clip(s.walk,-2,4),'<f4'); o['zone']=put(np.where(s.S>-1,s.zn,255),'u1')
        # the hole in the snow, and a fine patch that joins it to the coarse ground
        hole=s.open; o['hole']=put(hole,'u1'); json.dump(o,open(f'{D}/{s.name}.json','w')); open(f'{D}/{s.name}.dat','wb').write(b''.join(bin)); tr={}
        for q in o['surfaces']: tr[q['mat']]=tr.get(q['mat'],0)+q['i'][1]//12
        print(s.name,'tris',tr,'nav',len(o['nav']),len(o['edges']),'lights',len(s.lights),'lamps',len(s.lamps),'walk m2',int((s.walk>.3).sum()*C*C))
        return P,N,T,E
TAU=2*math.pi
BLUE=(.20,.55,1.);CYAN=(.15,.95,1.);VIO=(.62,.28,1.);PINK=(1.,.32,.78);AQUA=(.18,1.,.72);AMBER=(1.,.62,.18);RED=(1.,.16,.07);GREEN=(.35,1.,.35)
# ==================================================================== 1. the whispering crystals
def crystal():
    s=Cave('crystal',44,(-6,118,-46,46)); w='ปากถ้ำคริสตัล'
    s.way([(-2,0,0,3.4,5.2),(9,-4.4,0,3.1,5.2),(18,-7.8,-3,2.7,4.6),(28,-10.2,4,3.0,5.2),(36,-12,7,3.4,6)],w)
    s.room(43,-12.4,8,10.5,9.0,10,'โถงเสาน้ำแข็ง'); s.way([(44,-12.6,14,2.6,4.6),(45,-13,24,2.2,4.0),(46,-13.2,32,2.8,4.6)],'ทางแคบ'); s.room(46,-13.3,33,6.6,5.6,5.6,'แคมป์ทีมที่หายไป')
    s.way([(51,-13.4,32,2.2,4),(61,-15.4,30,1.9,3.5),(70,-17.2,23,2.0,3.8),(77,-18,14,2.6,5)],'ช่องลับ')
    s.way([(50,-12.8,5,2.8,5.2),(58,-14.6,0,2.5,4.6),(66,-16.8,-4,2.9,5.2),(72,-18,-4,4,7)],'ทางสู่ทะเลสาบ'); s.room(88,-18,-1,21,17,20,'ทะเลสาบคริสตัล')
    s.way([(89,-18.2,-15,2.9,6),(90,-19,-23,2.7,5.4),(91,-19.8,-30,3.4,7)],'ประตูน้ำแข็ง'); s.room(91,-20,-35,8.4,7.6,10,'ห้องหัวใจน้ำแข็ง')
    s.pil=[(40,3.5,1.2),(47,11.5,1.4),(38.5,12.5,1.0),(80.5,-9.5,1.5),(100,8.5,1.7)]; s.pools=[(91,2.2,7.6,2.4)]
    s.carve()
    s.poi=dict(camp=(46.5,0,35),note=(43.6,0,35.4),crate1=(49.4,0,34.6),crate2=(48.6,0,30.8),song0=(76.5,0,3.5),song1=(84.5,0,-12.2),song2=(101.5,0,-6.5),song3=(92,0,12.6),mural=(87.2,0,-14.6),ice=(89.4,0,-18.2),heart=(91.5,0,-36.6),drop=(91,0,-32),mid=(43,0,5.5),lairA=(43,0,13.5),lairB=(70,0,-3.6),lairC=(101.5,0,1.5),lairD=(64,0,28))
    for i,(c,k) in enumerate(((BLUE,'song0'),(VIO,'song1'),(AQUA,'song2'),(AMBER,'song3'))): x,_,z=s.poi[k]; s.light(x,s.fl(x,z)+2.2,z,c,3.2,11); s.lamp(x,s.fl(x,z)+2.6,z,c,2.2,11)
    # giants round the lake
    for x,z,l,c,n in ((104,4,9.5,CYAN,9),(73.5,9,7.5,VIO,8),(97,-13,8.5,BLUE,9),(80,14.6,6.5,PINK,7),(107,-3.5,6.5,VIO,7),(99.5,13.2,7.5,CYAN,8),(71.5,-10.5,5.5,CYAN,6),(91,2.2,6.0,CYAN,6)): s.cluster(x,z,l,c,n,1,1.15,2.0,(( 88-x)*.018,(0-z)*.02))
    for x,z,l,c in ((90,-4,8,VIO),(82,5,6,BLUE),(97,4,7,PINK),(86,-9,5,CYAN),(43,8,3.4,BLUE),(91,-34,4.5,CYAN)): s.cluster(x,z,l,c,7,-1,1.2,0)
    I=s.edges(.35,1.5); pal=(BLUE,CYAN,VIO,BLUE,CYAN,PINK)
    for i in rng.choice(len(I),105,False):
        z,x=I[i]; x=s.X[z,x]; z=s.Z[z,0]; k=pal[int(rng.integers(6))] if x>52 else (BLUE,CYAN)[int(rng.integers(2))]; gz,gx=np.gradient(s.S[s.at(x,z)[0]-1:s.at(x,z)[0]+2,s.at(x,z)[1]-1:s.at(x,z)[1]+2]); l=rng.uniform(.5,1.7)*(1.35 if x>66 else 1.); s.cluster(x,z,l,k,int(rng.integers(4,8)),1 if rng.random()<.8 else -1,.8,1.1 if rng.random()<.16 else 0,(gx[1,1]*.9,gz[1,1]*.9))
    for x,z,c,l in ((8,2.6,CYAN,1.2),(22,1.8,CYAN,1.3),(31,1.2,BLUE,1.6),(90,-41,CYAN,3.2),(84.6,-36,BLUE,3.),(97.6,-35,VIO,3.)): s.cluster(x,z,l,c,7,1,1.3,1.8)
    s.icicles(420,1.25); return s,(.030,.055,.095),None
# ==================================================================== 2. the city under the ice
def city():
    s=Cave('city',46,(-6,134,-42,42)); s.way([(-2,0,0,3.6,5.8),(10,-5,0,3.3,5.6),(20,-8.4,0,3.1,5.4),(25,-9.2,0,4,7)],'ปากทางนครน้ำแข็ง'); s.room(31,-9.6,0,7.5,7.5,9.5,'ลานหน้าประตูนคร')
    s.way([(37,-9.9,0,2.6,6.5),(42,-10,0,2.8,6.5)],'ประตูนคร',1); s.way([(47,-10,0,9.5,13),(74,-10,0,9.5,13)],'โถงผู้เฝ้ามอง',1)
    s.way([(54,-10.1,8,2.1,4.6),(54,-10.4,20,2.1,4.4),(54,-10.8,25,2.6,5)],'ทางไปหอสวดซ้าย',1); s.room(54,-11,31,7.4,7.4,10,'หอสวดซ้าย',1)
    s.way([(66,-10.1,-8,2.1,4.6),(66,-10.4,-20,2.1,4.4),(66,-10.8,-25,2.6,5)],'ทางไปหอสวดขวา',1); s.room(66,-11,-31,7.4,7.4,10,'หอสวดขวา',1)
    s.way([(78,-10.2,0,2.8,6),(85,-11.2,0,3.2,6.4)],'ระเบียงเหว'); s.way([(95,-12,-13,12,15),(95,-12,13,12,15)],'เหวไร้ก้น'); s.way([(104,-12.2,1,3.4,7),(110,-13,-2,3.2,6)],'ทางสู่ห้องสะท้อนเสียง'); s.room(118,-13.6,-9,11.5,12.5,10.5,'ห้องสะท้อนเสียง')
    s.way([(119,-13.6,2,3,6),(120,-14,10,2.7,6)],'ประตูบัลลังก์',1); s.room(120,-14.4,18.5,8.4,8.4,14,'ห้องบัลลังก์น้ำแข็ง',1)
    s.cut=[((95,-30),(95,30),6.6,24.)]; s.lanes=[([(86,0),(90.5,3.0),(95,1.0),(99.5,-2.4),(104,1)],1.45)]
    s.pil=[(114,-14,1.3),(122,-13,1.2),(118,-4.5,1.1),(111,-7.5,1.),(125,-6,1.1),(33.5,6.2,.9),(33.5,-6.2,.9)]
    s.carve(.65)
    s.poi=dict(gate=(38,0,0),fire0=(54,0,33),fire1=(66,0,-33),fire2=(119,0,-17.6),door=(119.6,0,6.2),heart=(120,0,20.4),heartwatch=(120,0,14),listen=(117,0,-9),note=(31,0,4.4),crate1=(57.8,0,29.2),crate2=(69.8,0,-28.6),crate3=(108.6,0,-3.4),p0=(114.2,0,-9.4),p1=(121.5,0,-9.2),p2=(118.6,0,-14.8),p3=(115,0,-1.8),p4=(122.2,0,-2.6),lure0=(125.4,0,-11.2),lure1=(112.2,0,-14.0),
        w0=(49.5,0,3.4),w1=(56.5,0,-3.4),w2=(63.5,0,3.4),w3=(70.5,0,-3.4),w4=(57.6,0,34.2),w5=(62.4,0,-34.2),w6=(116.4,0,20.6),w7=(123.6,0,20.6),
        s0=(49.5,0,-6.9),s1=(56.5,0,6.9),s2=(63.5,0,-6.9),s3=(70.5,0,6.9),s4=(49.6,0,33.6),s5=(70.4,0,-33.6),s6=(114.8,0,16),s7=(125.2,0,16),s8=(35.6,0,3.6),s9=(35.6,0,-3.6))
    for x in np.arange(46,77,7.): # the avenue of columns
        for z in (-5.2,5.2):
            if (x,z) in ((60,5.2),(74,-5.2)): s.column(x,z,.72,4.2,12,1)
            else: s.column(x,z,.72)
    for x,z,r in ((54,31,6.),(66,-31,6.)):
        for k in range(6): g=TAU*k/6; s.column(x+r*math.cos(g),z+r*math.sin(g),.42)
    for k in range(8): g=TAU*(k+.5)/8; s.column(120+7*math.cos(g),18.5+7*math.sin(g),.5) if abs(math.cos(g))>.4 or math.sin(g)>0 else None
    f=s.fl
    for z in (-2.6,2.6): s.block(39.4,f(39,z)-.2,z,1.3,7,1.5); s.round(39.4,z,.9)
    s.block(39.4,f(39,0)+5.6,0,1.5,1.5,7.4); s.block(39.4,f(39,0)+7,0,1.1,1.2,4.6)
    for q,(x,z) in enumerate(((54,33),(66,-33),(119,-17.6))): # fire bowls
        y=f(x,z)
        for h,r in ((0,1.25),(.25,.95),(.5,.62)): s.block(x,y+h-.1,z,r*2,.3,r*2,.3*q)
        s.tube('stone',[(x,y+.6,z),(x,y+1.0,z),(x,y+1.25,z),(x,y+1.45,z)],[.24,.20,.42,.62],10); s.round(x,z,1.05)
    y=f(120,22.2) # the throne nobody sits on any more
    for h,r in ((0,2.4),(.3,1.9),(.6,1.4)): s.block(120,y+h-.1,23,r*2,.32,r*1.5)
    s.block(120,y+.9,24.2,1.9,4.6,.5); s.block(119.1,y+.9,23.5,.3,1.1,1.2); s.block(120.9,y+.9,23.5,.3,1.1,1.2); s.round(120,23.6,1.5)
    for k,l in ((-1.5,3.2),(-.8,4.6),(0,6.),(.8,4.6),(1.5,3.2)): s.prism('crystal',(120+k,y+4.8,24.3),(120+k*1.7,y+4.8+l,24.5),.20,.17,6,RED,.3)
    for x in (47,54,61,68,75): # what is carved into the floor glows a little
        for z in (-1.35,1.35): s.block(x,f(x,z)-.03,z,3.2,.045,.07,0,'glyph',(1,.30,.12,1))
        s.block(x+3.4,f(x+3.4,0)-.03,0,.07,.045,2.7,0,'glyph',(1,.30,.12,1)); s.light(x,f(x,0)+.9,0,RED,1.25,7)
    for _ in range(46): x=rng.uniform(43,77);z=rng.uniform(-8.6,8.6); s.block(x,f(x,z)-.12,z,rng.uniform(.2,.8),rng.uniform(.15,.5),rng.uniform(.2,.7),rng.uniform(0,3),'stone',(1,1,1,0),rng.uniform(-.3,.3)) if abs(z)>4 else None
    for i,(x,z) in enumerate(((44.5,8),(75.5,8),(44.5,-8),(75.5,-8),(47,30),(61,31),(59,-31),(73,-30))): s.cluster(x,z,1.7,CYAN if i%2 else BLUE,7,1,1.1,1.3,(0,-.3*np.sign(z)))
    for x,z,l,c in ((86,9,2.6,CYAN),(104.5,-9,2.6,BLUE),(104.5,9,2.2,CYAN),(86.5,-9,2.2,BLUE),(127,-12,2.4,VIO),(111,-16,2.6,VIO),(124,-18.5,2.,BLUE),(112.5,-1.5,1.6,CYAN),(24,2.6,1.6,CYAN),(12,-2.5,1.3,CYAN),(28,-5.5,2.2,BLUE)): s.cluster(x,z,l,c,7,1,1.15,1.5)
    s.light(95,-30,0,(.10,.45,.9),9,24); s.light(95,-30,14,(.10,.45,.9),7,20); s.light(95,-30,-14,(.10,.45,.9),7,20); s.light(120,f(120,20)+5,22,RED,3.6,13); s.lamp(120,f(120,20)+4,21,RED,2.0,13); s.lamp(60,f(60,0)+2.6,0,(1,.35,.16),1.5,12); s.lamp(72,f(72,0)+2.6,0,(1,.35,.16),1.2,11); s.lamp(48,f(48,0)+2.6,0,(1,.35,.16),1.2,11)
    s.icicles(260,1.3,where=s.hall<.5); s.icicles(110,1.5,where=s.hall>.5); return s,(.018,.024,.040),None
# ==================================================================== 3. where the queen lives
def hive():
    s=Cave('hive',50,(-6,122,-40,50)); s.ribs=.55; w='ปากรัง'
    s.way([(-2,0,0,3.2,4.9),(10,-5.2,0,2.7,4.5),(20,-9,6,2.4,4.0),(25,-12,18,2.5,4.0),(30,-13,21,3,4.6)],w); s.room(35,-13.5,22,7.2,6.6,6.4,'โพรงใยน้ำแข็ง')
    s.way([(33,-14.,28,2,3.4),(31,-15,35,2.2,3.8)],'โพรงไข่'); s.room(30,-15.4,40,6,5.6,5.8,'โพรงไข่')
    s.way([(41,-14.2,19,2.3,3.8),(49,-16,14,2.1,3.5),(56,-17.8,5,2.2,3.7),(63,-18.8,5,2.4,4.2)],'ลำคอของรัง'); s.way([(56,-18,2,2.1,3.5),(54,-18.8,-6,2.4,4)],'ห้องดักแด้'); s.room(53,-19,-12,6.4,6,6.2,'ห้องดักแด้')
    s.way([(63,-18.8,5,2.5,4.4),(71,-21,8,3,6)],'ลำคอของรัง'); s.room(88,-23,8,17.5,16.5,22,'บัลลังก์ราชินี')
    s.way([(88,-23.2,-7,3.0,5.4),(89,-24,-16,2.9,5.0)],'โพรงหัวใจเหนือ'); s.room(90,-24.2,-22,6.2,5.8,6,'โพรงหัวใจเหนือ'); s.way([(98,-23.3,17,3.1,5.4),(105,-24,25,2.9,5.0)],'โพรงหัวใจใต้'); s.room(108,-24.4,31,6,6,6,'โพรงหัวใจใต้')
    s.pil=[(80,16.5,1.2),(97.5,-1.5,1.3)]
    s.carve(.7,1.1)
    s.poi=dict(node0=(28.6,0,42.4),node1=(51.6,0,-14.4),node2=(91.6,0,-24.4),node3=(110,0,33),heart=(88,0,8),queen=(92,0,9),note=(36.5,0,26.2),crate1=(57.2,0,-13.2),crate2=(32.6,0,41.4),crate3=(86.4,0,-24.6),lairA=(35,0,21),lairB=(30,0,38),lairC=(53,0,-9),lairD=(66,0,6),lairE=(90,0,-20),lairF=(107,0,29),e0=(78,0,3),e1=(83,0,17),e2=(98,0,14),e3=(97,0,3.5))
    for k in range(4): x,_,z=s.poi[f'node{k}']; s.light(x,s.fl(x,z)+1.2,z,PINK,3.4,9); s.lamp(x,s.fl(x,z)+1.5,z,PINK,2.4,9)
    I=s.edges(.3,1.6); f=s.fl
    for i in rng.choice(len(I),64,False): # roots along the walls
        z,x=I[i]; x=s.X[z,x]; z=s.Z[z,0]; g=rng.uniform(0,TAU); y=f(x,z); p=[(x,y-.1,z)]; 
        for q in range(5): x+=math.cos(g)*.7;z+=math.sin(g)*.7;g+=rng.uniform(-.7,.7); p.append((x,max(f(x,z),min(f(x,z)+rng.uniform(.0,.35),s.ce(x,z)-.1)),z))
        s.tube('flesh',p,np.linspace(rng.uniform(.10,.24),.03,6))
    J=np.argwhere((s.S>.9)&(s.S<3.2)&(s.X>26)); eggs=0
    for i in rng.permutation(len(J))[:400]: # eggs in heaps
        z,x=J[i]; x=s.X[z,x]; z=s.Z[z,0]
        if eggs>=40 or float(s.smp(s.walk,x,z))>1.25: continue
        eggs+=1; col=(.9,.35,.85) if eggs%3 else (.35,.75,1.)
        for k in range(int(rng.integers(3,7))): a=x+rng.uniform(-.6,.6);b=z+rng.uniform(-.6,.6);r=rng.uniform(.14,.30); s.orb('egg',(a,f(a,b)+r*.7,b),r,(1,1.35,1),(*col,1),7,5)
        s.light(x,f(x,z)+.6,z,col,1.15,5.5)
        if eggs%5==0: s.lamp(x,f(x,z)+1,z,col,1.0,6)
    K=np.argwhere((s.u>.35)&(s.c-s.f>3.0)&(s.X>24)); 
    for i in rng.choice(len(K),46,False): # those who came before, wound up and hung from the roof
        z,x=K[i]; x=s.X[z,x]; z=s.Z[z,0]; c=s.ce(x,z); room=c-f(x,z); l=rng.uniform(1.3,1.9); y=max(f(x,z)+2.3+l,c-rng.uniform(.4,3.5+room*.3)); 
        if y>c-.1: continue
        s.tube('web',[(x,c+.2,z),(x,y,z)],[.03,.05],4,(.8,.85,.95,.2)); s.tube('cocoon',[(x,y,z),(x,y-.12*l,z),(x+.03,y-.35*l,z),(x,y-.68*l,z),(x,y-l,z)],[.05,.20,.29,.21,.04],9)
    for i in range(60): # sheets of web in corners
        z,x=I[rng.integers(len(I))]; x=s.X[z,x]; z=s.Z[z,0]; gz,gx=np.gradient(s.S[s.at(x,z)[0]-1:s.at(x,z)[0]+2,s.at(x,z)[1]-1:s.at(x,z)[1]+2]); g=np.array((gx[1,1],gz[1,1])); g/=np.linalg.norm(g)+1e-6; t=np.array((-g[1],g[0])); l=rng.uniform(1.2,2.8); a=np.array((x,z))-t*l*.7; b=np.array((x,z))+t*l*.7; c=np.array((x,z))+g*l*.9
        ya=min(s.ce(*a),f(*a)+2.8); yb=min(s.ce(*b),f(*b)+3.0); yc=s.ce(*c)
        if yc-f(*c)<2.4: continue
        s.web((a[0],ya,a[1]),(b[0],yb,b[1]),(c[0],yc,c[1]),6,5)
    for k in range(14): # threads as thick as an arm, holding the throne of web above the middle
        g=TAU*k/14+.2; r=15.; x=88+math.cos(g)*r;z=8+math.sin(g)*r; y=s.ce(x,z); s.tube('web',[(x,y+.2,z),(88+math.cos(g)*8,-23+13.5,8+math.sin(g)*8),(88+math.cos(g)*2.6,-23+14.6,8+math.sin(g)*2.6)],[.10,.06,.09],5,(.85,.8,.95,.2))
    for r in (2.6,4.4,6.4,8.6,11.): p=[(88+math.cos(TAU*k/28)*r,-23+14.6-(r-2.6)*.16+.12*math.sin(k*3),8+math.sin(TAU*k/28)*r) for k in range(29)]; s.tube('web',p,[.035]*29,4,(.85,.8,.95,.2))
    for k in range(9): # ribs of something the queen ate
        z=-3+k*2.4; p=[(76.5+2.9*(1-math.cos(q))+.1*k,f(78,z)-.4+3.6*math.sin(q),z+.3*math.sin(3*q)) for q in np.linspace(.05,2.5,8)]; s.tube('bone',p,np.linspace(.17,.05,8),7)
    s.light(88,-23+10,8,VIO,9,22); s.light(88,-23+3,8,PINK,3,14); s.lamp(88,-23+7,8,VIO,2.6,18)
    for x,z,l,c in ((12,2.2,1.2,VIO),(22,8.5,1.3,VIO),(27,16,1.2,PINK),(48,12.5,1.3,VIO),(60,7,1.3,VIO),(68,5.4,1.6,PINK),(103,8,3.,VIO),(76,-3.5,2.6,VIO),(86,-7,2.2,PINK),(92,22,2.8,VIO)): s.cluster(x,z,l,c,7,1,1.2,1.5)
    s.icicles(300,1.1); return s,(.030,.020,.045),None
if __name__=='__main__':
    for n in sys.argv[2:]: s,a,d=globals()[n](); s.poi={k:(v[0],s.fl(v[0],v[2]),v[2]) for k,v in s.poi.items()}; [print('  !! blocked',n,k,round(float(s.smp(s.walk,v[0],v[2])),2)) for k,v in s.poi.items() if float(s.smp(s.walk,v[0],v[2]))<.2]; s.save(a,d); np.savez(f'{D}/{n}.npz',f=s.f,c=s.c,S=s.S,walk=s.walk,open=s.open,T=s.T,X=s.X,Z=s.Z)
