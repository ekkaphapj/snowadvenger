"""Furniture and gear of the research centre, modelled from scratch: writes furniture.glb.
Every material is named after an entry of Decor.LOOK (or a glass/liquid in Decor.mat); "seat" is chosen in the game.
Coordinates here are the game's: x right, y up, z forward. Usage: furniture.py <out.glb> [--view]"""
import bpy, sys, math, numpy as np
from mathutils import Vector
OUT=sys.argv[1]; VIEW='--view' in sys.argv
bpy.ops.wm.read_factory_settings(use_empty=True)
V3=lambda *a: np.array(a,float)
class Item:
    def __init__(s,name): s.n=name; s.p={}
    def add(s,mat,v,f):
        q=s.p.setdefault(mat,[[],[]]); n=len(q[0]); q[0]+=[tuple(x) for x in v]; q[1]+=[tuple(i+n for i in t) for t in f]; return s
    def tube(s,mat,pts,r,sides=8,closed=False,cap=True):
        sides=max(5,int(sides*.8))
        P=[np.array(p,float) for p in pts]; n=len(P); R=r if hasattr(r,'__len__') else [r]*n; v=[]; up=None
        for i in range(n):
            a=P[(i-1)%n] if closed or i>0 else P[i]; b=P[(i+1)%n] if closed or i<n-1 else P[i]; t=(b-a)/np.linalg.norm(b-a)
            if up is None: up=np.cross(t,V3(0,0,1) if abs(t[2])<.9 else V3(1,0,0))
            up=up-t*up.dot(t); up/=np.linalg.norm(up); w=np.cross(t,up)
            v+=[P[i]+(up*math.cos(k*math.tau/sides)+w*math.sin(k*math.tau/sides))*R[i] for k in range(sides)]
        f=[]
        for i in range(n if closed else n-1):
            for k in range(sides):
                a,b=i*sides+k,i*sides+(k+1)%sides; c,d=((i+1)%n)*sides+k,((i+1)%n)*sides+(k+1)%sides; f.append((a,b,d,c))
        if cap and not closed: f+=[tuple(reversed(range(sides))),tuple(range((n-1)*sides,n*sides))]
        return s.add(mat,v,f)
    def lathe(s,mat,prof,at=(0,0,0),sides=20,thin=False):   # profile from the bottom to the top: (radius, height)
        v=[];f=[]
        for r,y in prof: v+=[V3(math.cos(k*math.tau/sides)*r,y,-math.sin(k*math.tau/sides)*r)+at for k in range(sides)]
        for i in range(len(prof)-1):
            for k in range(sides): a,b=i*sides+k,i*sides+(k+1)%sides; f.append((a,b,b+sides,a+sides))
        if prof[0][0]>1e-4 and not thin: f.append(tuple(reversed(range(sides))))
        if prof[-1][0]>1e-4 and not thin: f.append(tuple(range((len(prof)-1)*sides,len(prof)*sides)))
        return s.add(mat,v,f)
    def box(s,mat,size,at,rx=0.,ry=0.,rz=0.):
        x,y,z=np.array(size)/2; v=[V3(a*x,b*y,c*z) for a in(-1,1) for b in(-1,1) for c in(-1,1)]
        cx,sx,cy,sy,cz,sz=[g(math.radians(q)) for q in(rx,ry,rz) for g in(math.cos,math.sin)]
        M=np.array([[cy,0,sy],[0,1,0],[-sy,0,cy]])@np.array([[1,0,0],[0,cx,-sx],[0,sx,cx]])@np.array([[cz,-sz,0],[sz,cz,0],[0,0,1]])
        return s.add(mat,[M@q+np.array(at) for q in v],[(0,1,3,2),(4,6,7,5),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3)])
    def sheet(s,mat,grid,thick):   # a curved plate: grid[v][u] of points, thickened downwards along its normals
        G=np.array(grid,float); m,n=G.shape[:2]; du=np.gradient(G,axis=1); dv=np.gradient(G,axis=0); N=np.cross(dv,du); N/=np.linalg.norm(N,axis=2,keepdims=True)
        if N[m//4,n//2][1]<0: N=-N
        top=G.reshape(-1,3); bot=(G-N*thick).reshape(-1,3); k=m*n; f=[]
        flip=np.dot(np.cross(G[0,1]-G[0,0],G[1,0]-G[0,0]),N[0,0])<0
        q=lambda a,b,c,d: (a,b,c,d) if not flip else (d,c,b,a)
        for i in range(m-1):
            for j in range(n-1): a=i*n+j; f.append(q(a,a+1,a+n+1,a+n)); f.append(q(k+a+n,k+a+n+1,k+a+1,k+a))
        for i in range(m-1):
            a,b=i*n,i*n+n-1; f.append(q(a,a+n,k+a+n,k+a)); f.append(q(b+n,b,k+b,k+b+n))
        for j in range(n-1):
            a,b=j,(m-1)*n+j; f.append(q(a+1,a,k+a,k+a+1)); f.append(q(b,b+1,k+b+1,k+b))
        return s.add(mat,np.concatenate([top,bot]),f)
def curve(pts,n):   # smooth line through points
    P=np.array(pts,float); t=np.linspace(0,1,len(P)); from scipy.interpolate import CubicSpline as C; return C(t,P)(np.linspace(0,1,n))
def shell(prof,widths,cup,n=12,m=7,lift=0.,inset=0.,span=(0,1)):   # a moulded seat: side view, half widths, how far the edges curl
    s=np.linspace(0,1,60); p=curve(prof,60); t=np.linspace(*span,n); z=np.interp(t,s,p[:,0]); y=np.interp(t,s,p[:,1]); w=np.interp(t,np.linspace(0,1,len(widths)),widths)-inset; c=np.interp(t,np.linspace(0,1,len(cup)),cup)
    dz,dy=np.gradient(z),np.gradient(y); l=np.hypot(dz,dy); nz,ny=dy/l,-dz/l
    e=np.clip(np.minimum(t-t[0],t[-1]-t)/(t[-1]-t[0])/.10,0,1); w=w*(1-.16*(1-np.sqrt(1-(1-e)**2)))
    return [[(w[i]*u,y[i]+ny[i]*(c[i]*abs(u)**2.4+lift),z[i]+nz[i]*(c[i]*abs(u)**2.4+lift)) for u in np.linspace(-1,1,m)] for i in range(n)]
items=[]
def new(n): i=Item(n); items.append(i); return i
SEAT=[(.235,.415),(.205,.447),(.02,.440),(-.135,.445),(-.205,.490),(-.232,.58),(-.258,.72),(-.285,.845)]; WID=[.205,.222,.225,.215,.205,.215,.222,.195]; CUP=[.0,.018,.030,.045,.060,.050,.030,.012]
def legs(c,mat,r0=.0165,r1=.0095):
    for x in(-1,1):
        for z,fz in((.13,.225),(-.13,-.235)): c.tube(mat,[(x*.13,.432,z),(x*.215,.0,fz)],[r0,r1],10)
    for z in(.115,-.115): c.tube('dark',[(-.135,.418,z),(.135,.418,z)],.009,6)
    for x in(-.1,.1): c.tube('dark',[(x,.418,-.13),(x,.418,.13)],.009,6)
c=new('chair'); c.sheet('white',shell(SEAT,WID,CUP),.011)
c.sheet('seat',shell(SEAT,WID,CUP,6,5,.018,.030,(.07,.46)),.020); c.sheet('seat',shell(SEAT,WID,CUP,6,5,.018,.034,(.60,.955)),.020); legs(c,'birch')
o=new('office'); OS=[(.25,.435),(.215,.470),(.02,.462),(-.15,.468),(-.225,.52),(-.250,.64),(-.262,.80),(-.30,1.00)]; OW=[.215,.240,.245,.235,.215,.225,.225,.190]
o.sheet('dark',shell(OS,OW,CUP),.014); o.sheet('seat',shell(OS,OW,CUP,7,5,.030,.022,(.05,.47)),.032); o.sheet('seat',shell(OS,OW,CUP,7,5,.026,.022,(.57,.97)),.028)
o.lathe('dark',[(.10,.415),(.10,.445)],sides=14); o.lathe('steel',[(.024,.10),(.024,.42)],sides=12); o.lathe('dark',[(.045,.085),(.045,.13),(.030,.16),(.030,.27)],sides=12)
for k in range(5):
    a=k*math.tau/5+.3; d=V3(math.sin(a),0,math.cos(a)); o.tube('steel',[d*.03+V3(0,.115,0),d*.18+V3(0,.100,0),d*.29+V3(0,.078,0)],[.021,.017,.012],8); t=np.cross(d,V3(0,1,0)); o.tube('dark',[d*.29+V3(0,.030,0)-t*.022,d*.29+V3(0,.030,0)+t*.022],.030,12)
for x in(-1,1): o.tube('dark',[(x*.12,.43,-.02),(x*.265,.45,-.03),(x*.285,.55,-.04),(x*.285,.655,-.04)],.013,8); o.box('dark',(.055,.026,.25),(x*.285,.668,.01))
s=new('stool'); s.lathe('birch',[(.150,.620),(.172,.628),(.175,.645),(.165,.655)],sides=22); s.lathe('steel',[(.10,.606),(.10,.620)],sides=14)
for k in range(4):
    a=k*math.tau/4+.78; d=V3(math.sin(a),0,math.cos(a)); s.tube('steel',[d*.09+V3(0,.612,0),d*.20],[.012,.012],8)
s.tube('steel',[V3(math.sin(a),0,math.cos(a))*.165+V3(0,.22,0) for a in np.linspace(0,math.tau,18,endpoint=False)],.008,6,True)
p=new('pendant'); dome=[(.235,0),(.222,.045),(.185,.100),(.125,.145),(.060,.170),(.034,.185)]; p.lathe('seat',dome,sides=26,thin=True); p.lathe('white',[(r-.006,y-.002) for r,y in reversed(dome)],sides=26,thin=True)
p.lathe('steel',[(.036,.183),(.036,.215),(.012,.235)],sides=12); p.lathe('lens',[(.0,.018),(.045,.030),(.060,.065),(.045,.105),(.02,.13)],sides=14); p.tube('dark',[(0,.23,0),(0,1.2,0)],.005,5)
# laboratory
q=new('flask'); q.lathe('glass',[(.050,0),(.054,.008),(.020,.095),(.017,.135),(.021,.14)],sides=16); q.lathe('liquid',[(.047,.004),(.049,.010),(.034,.050)],sides=16)
q=new('beaker'); q.lathe('glass',[(.040,0),(.043,.006),(.043,.110),(.046,.114)],sides=16); q.lathe('liquid',[(.039,.004),(.040,.060)],sides=16)
q=new('round'); q.lathe('steel',[(.050,0),(.055,.006),(.050,.012)],sides=16); q.lathe('glass',[(.02,.012),(.048,.030),(.062,.066),(.052,.104),(.020,.128),(.016,.185),(.020,.19)],sides=18); q.lathe('liquid',[(.019,.015),(.045,.032),(.058,.064)],sides=18)
q=new('tubes'); q.box('white',(.26,.012,.070),(0,.006,0)); q.box('white',(.26,.010,.070),(0,.075,0)); [q.box('white',(.010,.080,.070),(x,.040,0)) for x in(-.125,.125)]
for k in range(6): q.lathe('glass',[(.009,.014),(.011,.022),(.011,.125)],(-.095+k*.038,0,0),10); q.lathe('liquid',[(.009,.016),(.009,.050+.008*(k*3%5))],(-.095+k*.038,0,0),8)
q=new('microscope'); q.box('white',(.17,.030,.23),(0,.015,0)); q.tube('white',[(0,.03,-.085),(0,.14,-.098),(0,.25,-.080),(0,.310,-.030),(0,.320,.02)],[.030,.027,.026,.028,.026],10)
q.box('dark',(.13,.012,.12),(0,.130,.010)); q.lathe('steel',[(.022,.165),(.030,.19),(.034,.23),(.034,.245)],(0,0,.012),14); q.lathe('dark',[(.010,.140),(.011,.17)],(0,0,.012),10); q.lathe('dark',[(.024,.03),(.028,.055),(.020,.06)],(0,0,.012),14)
for x in(-.030,.030): q.tube('dark',[(x,.315,.02),(x,.385,.095)],[.017,.0155],10)
for x in(-1,1): q.tube('dark',[(x*.03,.105,-.09),(x*.056,.105,-.09)],.022,14)
q=new('centrifuge'); q.lathe('white',[(.150,0),(.165,.012),(.165,.150),(.150,.175)],sides=24); q.lathe('dark',[(.150,.175),(.140,.200),(.085,.222),(.0,.230)],sides=24); q.box('screen',(.10,.040,.004),(0,.085,.166)); q.box('steel',(.05,.018,.03),(0,.190,.135),18)
q=new('scope_screen'); q.box('white',(.46,.30,.30),(0,.155,-.02)); q.box('dark',(.27,.19,.012),(-.065,.175,.132)); q.box('screen',(.24,.16,.006),(-.065,.175,.139))
for k in range(6): q.lathe('dark',[(.0,0),(.001,0)],(0,0,0),3) if False else q.tube('dark',[(.115+.055*(k%2),.24-.055*(k//2),.128),(.115+.055*(k%2),.24-.055*(k//2),.146)],.014,10)
# gear for the ice
k=new('skis')
for x in(-.075,.075):
    path=[(x,.02,.0),(x,.6,.012),(x,1.0,.018),(x,1.5,.006),(x,1.72,.004),(x,1.82,.030),(x,1.88,.075)]; P=curve(path,16); w=np.interp(np.linspace(0,1,16),[0,.1,.5,.9,1],[.028,.034,.031,.036,.014])
    k.sheet('seat',[[(q[0]+u*ww,q[1],q[2]) for u in(-1,0,1)] for q,ww in zip(P,w)],.010); k.box('dark',(.052,.26,.022),(x,.92,.030)); k.box('steel',(.060,.03,.040),(x,1.02,.036))
for x in(-.20,.20): k.tube('steel',[(x,.03,.015),(x,1.28,.015)],.008,8); k.tube('dark',[(x,1.18,.015),(x,1.33,.015)],.014,8); k.lathe('dark',[(.045,.085),(.012,.10)],(x,0,.015),12)
b=new('boots')
for x in(-.075,.075):
    foot=curve([(x,.055,-.10),(x,.060,-.02),(x,.060,.07),(x,.052,.145),(x,.045,.175)],9); b.tube('seat',foot,[.040,.054,.053,.047,.026],10) if False else b.tube('seat',foot,list(np.interp(np.linspace(0,1,9),[0,.2,.6,.9,1],[.036,.053,.052,.044,.022])),12)
    b.tube('seat',[(x,.05,-.055),(x,.16,-.055),(x,.27,-.060)],[.052,.050,.058],12); b.tube('cream',[(x,.258,-.060),(x,.300,-.062)],[.064,.066],12); b.box('dark',(.105,.030,.30),(x,.015,.035)); b.box('dark',(.104,.018,.012),(x,.17,-.004))
h=new('helmet'); h.lathe('seat',[(.128,.0),(.135,.05),(.125,.11),(.085,.155),(.0,.175)],sides=20); g=[(math.sin(a)*.140,.045,math.cos(a)*.140) for a in np.linspace(-1.15,1.15,11)]; h.tube('dark',g,.036,8); h.tube('gold',[(math.sin(a)*.150,.045,math.cos(a)*.150) for a in np.linspace(-.85,.85,9)],.030,8)
r=new('rope'); [r.tube('seat',[(math.sin(a)*(.15+.012*j),-.02+math.cos(a)*(.20+.008*j),.02+.022*(j%2)) for a in np.linspace(0,math.tau,16,endpoint=False)],.012,5,True) for j in range(4)]; r.tube('seat',[(-.04,.17,.06),(.04,.17,.06)],.030,8)
a=new('axe'); a.tube('birch',[(0,-.38,0),(0,.32,0)],[.013,.012],8); a.tube('steel',[(0,-.38,0),(0,-.45,0)],[.010,.002],6); a.sheet('steel',[[(-.02-.23*t,.335-.05*t*t+u*.018*(1-t*.8),.0) for u in(-1,0,1)] for t in np.linspace(0,1,6)],.008); a.box('steel',(.13,.045,.010),(.055,.335,.0)); a.box('steel',(.045,.085,.010),(.125,.335,0))
m=new('coffee'); m.box('dark',(.30,.36,.30),(0,.18,-.04)); m.box('steel',(.26,.012,.24),(0,.046,.06)); m.box('steel',(.30,.09,.36),(0,.345,-.01)); m.lathe('steel',[(.035,.255),(.035,.30)],(0,0,.075),14); m.tube('dark',[(0,.262,.09),(0,.258,.20)],.012,8); m.lathe('white',[(.028,.052),(.038,.056),(.040,.12)],(0,0,.075),14); m.box('screen',(.10,.03,.004),(0,.355,.171))
k=new('kettle'); k.lathe('seat',[(.085,0),(.092,.02),(.088,.10),(.062,.155),(.030,.170),(.012,.178),(.014,.195),(.0,.20)],sides=22); k.tube('seat',[(.075,.07,0),(.125,.12,0),(.140,.155,0)],[.018,.012,.010],8); k.tube('birch',curve([(-.075,.14,0),(-.05,.245,0),(.05,.245,0),(.065,.15,0)],10),.009,8)
def make(it):
    obs=[]; me=bpy.data.meshes.new(it.n); v=[];f=[];mi=[]
    for i,(mt,(pv,pf)) in enumerate(it.p.items()):
        n=len(v); v+=[(x,-z,y) for x,y,z in pv]; f+=[tuple(q+n for q in t) for t in pf]; mi+=[i]*len(pf)
        me.materials.append(bpy.data.materials.get(mt) or bpy.data.materials.new(mt))
    me.from_pydata(v,[],f); me.polygons.foreach_set('material_index',mi); me.validate(); ob=bpy.data.objects.new(it.n,me); bpy.context.collection.objects.link(ob)
    bpy.ops.object.select_all(action='DESELECT'); ob.select_set(True); bpy.context.view_layer.objects.active=ob; bpy.ops.object.shade_smooth_by_angle(angle=math.radians(42))
    for md in list(ob.modifiers): bpy.ops.object.modifier_apply(modifier=md.name)
    print(it.n,sum(len(x.vertices)-2 for x in me.polygons),list(it.p)); return ob
obs=[make(i) for i in items]
bpy.ops.object.select_all(action='SELECT'); bpy.ops.export_scene.gltf(filepath=OUT,export_format='GLB',use_selection=True,export_animations=False,export_image_format='NONE',export_texcoords=False)
if VIEW:
    C={'seat':(.75,.25,.05),'white':(.8,.8,.8),'birch':(.65,.45,.28),'dark':(.05,.05,.06),'steel':(.5,.5,.52),'glass':(.7,.85,.9),'liquid':(.1,.4,.8),'lens':(1,.9,.7),'screen':(.1,.6,.8),'gold':(.7,.4,.05),'cream':(.7,.66,.55)}
    for m in bpy.data.materials: m.use_nodes=True; [setattr(n.inputs['Base Color'],'default_value',(*C.get(m.name,(1,0,1)),1)) for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED']
    big=['chair','office','stool','pendant','skis']; x=0
    for ob in obs: ob.location=((big.index(ob.name)*.75,0,0) if ob.name in big else (([i.name for i in obs if i.name not in big].index(ob.name)%7)*.55,-1.5-([i.name for i in obs if i.name not in big].index(ob.name)//7)*.7,0)); ob.rotation_euler=(0,0,.6)
    sc=bpy.context.scene; sc.render.engine='CYCLES'; sc.cycles.samples=16; sc.render.resolution_x=1300; sc.render.resolution_y=800; wd=bpy.data.worlds.new('w'); sc.world=wd; wd.use_nodes=True; wd.node_tree.nodes['Background'].inputs[0].default_value=(.6,.65,.7,1)
    s=bpy.data.lights.new('s','SUN'); s.energy=2.5; so=bpy.data.objects.new('s',s); so.rotation_euler=(.6,.4,0); sc.collection.objects.link(so); c=bpy.data.cameras.new('c'); co=bpy.data.objects.new('c',c); co.location=(1.6,-6.2,3.2); co.rotation_euler=(Vector((1.6,-.7,.55))-Vector(co.location)).to_track_quat('-Z','Y').to_euler(); c.angle=.75; sc.collection.objects.link(co); sc.camera=co; sc.render.filepath='/home/claude/g/fur.png'; bpy.ops.render.render(write_still=True)
