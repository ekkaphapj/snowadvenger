"""First-person weapons: puts a pair of gloved arms on each gun, closing every finger until it touches, and
writes fp_<id>.glb (gun parts and both arms) and gun_<id>.glb (light version for people, racks and cabinets).
Sources (all CC0): see assets/life/LICENSE.txt. Usage: hands.py <source assets dir> <out dir> [ids] [--view]"""
import bpy, sys, math, numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
SRC,OUT=sys.argv[1],sys.argv[2]; IDS=[a for a in sys.argv[3:] if a[0]!='-'] or ['pistol','shotgun','rifle','carbine','knife']; VIEW='--view' in sys.argv
X,Y,Z=np.eye(3)
def nz(v): v=np.asarray(v,float); return v/np.linalg.norm(v)
def rot(axis,deg):
    return np.array(Matrix.Rotation(math.radians(deg),3,Vector(axis)))
def fresh(): bpy.ops.wm.read_factory_settings(use_empty=True)
def grab(o):
    # numpy triangles of an object: positions, corner uv, corner normals, material index
    me=o.data; me.calc_loop_triangles(); M=np.array(o.matrix_world)
    v=np.empty(len(me.vertices)*3); me.vertices.foreach_get('co',v); v=v.reshape(-1,3)@M[:3,:3].T+M[:3,3]
    t=np.array([p.vertices[:] for p in me.loop_triangles]); l=np.array([p.loops[:] for p in me.loop_triangles])
    uv=np.empty(len(me.loops)*2); me.uv_layers[0].data.foreach_get('uv',uv); uv=uv.reshape(-1,2)
    return {'v':v,'t':t,'uv':uv[l],'m':np.array([p.material_index for p in me.loop_triangles]),'mats':[m.name for m in me.materials]}
def join(ps):
    out={'v':[],'t':[],'uv':[],'m':[]}; n=0
    for p in ps: out['v'].append(p['v']); out['t'].append(p['t']+n); out['uv'].append(p['uv']); out['m'].append(p['m']); n+=len(p['v'])
    r={k:np.concatenate(x) for k,x in out.items()}; r['mats']=ps[0]['mats']; return r
def build(name,p,ratio=1.0,smooth=40):
    me=bpy.data.meshes.new(name); me.from_pydata(p['v'].tolist(),[],p['t'].tolist()); uv=me.uv_layers.new(name='UVMap'); uv.data.foreach_set('uv',p['uv'].reshape(-1)); me.validate()
    o=bpy.data.objects.new(name,me); bpy.context.collection.objects.link(o); bpy.context.view_layer.objects.active=o; o.select_set(True)
    if ratio<1:
        m=o.modifiers.new('d','DECIMATE'); m.ratio=ratio; m.use_collapse_triangulate=True; bpy.ops.object.modifier_apply(modifier='d')
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.ops.object.shade_smooth_by_angle(angle=math.radians(smooth)); 
    for md in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=md.name)
    return o
# ---------------------------------------------------------------- arms
fresh(); bpy.ops.import_scene.gltf(filepath=SRC+'/characters/arms/arms.glb')
ao=[o for o in bpy.data.objects if o.name.startswith('ArmsFP')][0]; rig=[o for o in bpy.data.objects if o.type=='ARMATURE'][0]
ARM=grab(ao); names=[g.name for g in ao.vertex_groups]; W=np.zeros((len(ARM['v']),len(names)))
for i,v in enumerate(ao.data.vertices):
    for g in v.groups: W[i,g.group]=g.weight
W/=W.sum(1,keepdims=True); HEAD={b.name:np.array(b.head_local) for b in rig.data.bones}; TAIL={b.name:np.array(b.tail_local) for b in rig.data.bones}; PAR={b.name:b.parent.name if b.parent else None for b in rig.data.bones}
FING=['f_index','f_middle','f_ring','f_pinky']
def chain(s): return ['DEF-upper_arm.'+s,'DEF-forearm.'+s,'DEF-hand.'+s]
def pose(s,hand,wrist,elbow_dir,curl,thumb,spread={}):
    """hand: 3x3 rotation of the whole hand; wrist: where it is; curl[finger]=[a,b,c]; thumb=[(axis,deg)]*3."""
    sg=-1 if s=='R' else 1; d=np.array([sg,0,0.]); p=-Z; flex=np.cross(d,p); G={}
    h='DEF-hand.'+s; G[h]=(hand,wrist)
    def child(b,par,local):
        R,t=G[par]; at=R@(HEAD[b]-HEAD[par])+t if par in HEAD else t; G[b]=(R@local,at)
    for f in FING:
        par=h
        for j in range(3):
            b='DEF-%s.0%d.%s'%(f,j+1,s); L=rot(flex,curl[f][j])
            if j==0 and f in spread: L=rot(-Z*sg,spread[f])@L
            child(b,par,L); par=b
    par=h
    for j in range(3): b='DEF-thumb.0%d.%s'%(j+1,s); child(b,par,rot(*thumb[j])); par=b
    fo,up='DEF-forearm.'+s,'DEF-upper_arm.'+s; l=np.linalg.norm(HEAD[h]-HEAD[fo]); ed=nz(elbow_dir); fd=-ed   # forearm runs from the elbow to the wrist
    roll=nz(np.cross(fd,hand@p)); pal=np.cross(roll,fd); A=np.array([d,p,np.cross(d,p)]).T; B=np.array([fd,pal,np.cross(fd,pal)]).T
    Rf=B@np.linalg.inv(A); G[fo]=(Rf,wrist+ed*l); G[up]=(Rf,G[fo][1]+Rf@(HEAD[up]-HEAD[fo]))
    return G
def skin(s,G):
    v=ARM['v']; out=np.zeros_like(v); w=np.zeros(len(v))
    for i,n in enumerate(names):
        k=n
        if n not in G:
            if not n.endswith('.'+s) and not n.endswith(s): continue
            q=n
            while q and q not in G: q=PAR.get(q)
            if not q: continue
            k=q
        R,t=G[k]; out+=W[:,i:i+1]*((v-HEAD[k])@R.T+t); w+=W[:,i]
    return out,w
SIDE={s:(ARM['v'][:,0]*(-1 if s=='R' else 1)>0) for s in 'RL'}
def bone_verts(b,s):
    i=names.index(b); return np.where((W[:,i]>.55)&SIDE[s])[0]
def tree(parts): j=join(parts); return BVHTree.FromPolygons([Vector(x) for x in j['v']],[tuple(x) for x in j['t']])
def gap(tr,pts):
    m=9.
    for q in pts:
        r=tr.find_nearest(Vector(q),.05)
        if r[0] is not None: m=min(m,r[3])
    return m
def close(s,tr,hand,wrist,elbow,start,limit,thumb,spread={},skip=(),eps=.0022):
    curl={f:list(start[f]) for f in FING}; ids={(f,j):bone_verts('DEF-%s.0%d.%s'%(f,j+1,s),s) for f in FING for j in range(3)}
    for f in FING:
        if f in skip: continue
        held=0
        for step in range(60):
            G=pose(s,hand,wrist,elbow,curl,thumb,spread); v,_=skin(s,G)
            for j in range(2,held-1,-1):
                if gap(tr,v[ids[f,j]][::2])<eps: held=j+1; break
            if held>=3: break
            moved=False
            for j in range(held,3):
                if curl[f][j]<limit[j]: curl[f][j]+=[3,3.6,2.6][j]; moved=True
            if not moved: break
    return curl
def arm_part(s,G):
    v,w=skin(s,G); keep=np.all(SIDE[s][ARM['t']],axis=1); hd='DEF-upper_arm.'+s; i=names.index(hd)
    sh=[k for k,n in enumerate(names) if 'shoulder' in n or 'spine' in n]; keep&=~np.any(W[ARM['t']][:,:,sh].sum(2)>.3,axis=1)
    t=ARM['t'][keep]; u,inv=np.unique(t,return_inverse=True); return {'v':v[u],'t':inv.reshape(-1,3),'uv':ARM['uv'][keep],'m':np.zeros(len(t),int),'mats':['arms']}
def frame(f,p):   # rotation taking the resting right/left hand (fingers out, palm down) to fingers f, palm facing p
    f=nz(f); p=nz(np.asarray(p,float)-f*np.dot(f,p)); return f,p
def hand_rot(s,f,p):
    f,p=frame(f,p); d=np.array([-1. if s=='R' else 1.,0,0]); q=-Z; A=np.array([d,q,np.cross(d,q)]).T; B=np.array([f,p,np.cross(f,p)]).T; return B@A.T
def place(s,R,centre):   # wrist position so that the middle of the palm is at `centre`
    sg=-1 if s=='R' else 1; h=HEAD['DEF-hand.'+s]; palm=np.array([sg*.812,.062,1.441-.014]); return np.asarray(centre,float)-R@(palm-h)
# ---------------------------------------------------------------- the guns
GUN={
 'pistol':dict(src='pistol',grip=(0,.0098*-1,-.0833),static=['Body','Hammer','MagRelease','Safety','SlideStop','Trigger'],slide=['Slide'],mag=['Magazine'],ratio=.60,muzzle=(0,.1783,-.0143),eject=(.0102,.0425,-.0131)),
 'shotgun':dict(src='m870',grip=(0,-.1601,-.1147),static=['Body','Trigger'],slide=['Pump','BoltCarrier'],mag=[],ratio=.30,muzzle=(0,.6333,-.0147),eject=(.0148,.0385,-.0313)),
 'rifle':dict(src='m40',grip=(0,-.05,-.13),static=['Body','BoltStop','Safety','Trigger','Scope'],slide=['Bolt'],mag=['Magazine'],ratio=.38,muzzle=(0,.7373,-.0494),eject=(.014,.125,-.045)),
 'carbine':dict(src='m4',grip=(0,-.0275,-.1445),static=['Body','DustCover','RearSight','Selector','Trigger','ChargingHandle'],slide=['BoltCarrier'],mag=['Magazine'],ratio=.38,muzzle=(0,.5899,-.0628),eject=(.0164,.0728,-.0511)),
 'fifty':dict(src='fifty',grip=(0,0,0),static=['Body','Trigger'],slide=['Slide'],mag=['Magazine'],ratio=1.0,muzzle=(0,1.27,.088),eject=(.03,.13,.10)),
 'launcher':dict(src='launcher',grip=(0,0,0),static=['Body','Trigger'],slide=[],mag=['Magazine'],ratio=1.0,muzzle=(0,.565,.076),eject=(.03,.12,.08)),
 'hmg':dict(src='hmg',grip=(0,0,0),static=['Body','Trigger'],slide=['Slide'],mag=['Magazine'],ratio=1.0,muzzle=(0,.945,.094),eject=(.03,.13,.09)),
 'knife':dict(src='knife',grip=(0,0,0),static=['Blade','Grip','Guard','Pommel'],slide=[],mag=[],ratio=.22,muzzle=(0,0,0),eject=(0,0,0)),
}
OPEN={f:[8,8,5] for f in FING}; LIM=[88,100,70]
def hold(i,P):
    allp=P['static']+P['slide']+P['mag']; tr=tree(allp)
    def T(a,b,c): return [a,b,c]
    # Right hand: palm on the right and the back of the grip, thumb over the top, first finger on the trigger
    tilt=P['tilt']; ax=nz((0,-math.sin(tilt),-math.cos(tilt))) # down the grip
    f=nz(np.cross(ax,[1,0,0])*-1); f=f if f[1]>0 else -f
    f=nz(f+np.array(P.get('fin',(-.10,0,0)))); R=hand_rot('R',f,(-1,-.10,0)); c=np.array(P['palm'])
    th=[((0,0,1),P.get('th',(-22,0,0))[0]),((0,0,1),P.get('th',(0,-16,0))[1]),((0,0,1),-18)]
    w=place('R',R,c); st={k:list(P.get('st',v)) for k,v in OPEN.items()}; st['f_index']=list(P.get('trig',(22,30,18)))
    eR=P.get('elR',(.26,-.80,-.55)); cR=close('R',tr,R,w,eR,st,LIM,th,skip=('f_index',)); Gr=pose('R',R,w,eR,cR,th); right=arm_part('R',Gr)
    if 'left' not in P: return right,None,(cR,None)
    L=P['left']; tr2=tree(allp+[right]) if L.get('over') else tr
    RL=hand_rot('L',L['fin'],L['palm']); wl=place('L',RL,L['at']); tl=[((0,0,1),L['th'][0]),((0,0,1),L['th'][1]),((0,0,1),L['th'][2])]; eL=L['el']
    cL=close('L',tr2,RL,wl,eL,{k:[4,6,4] for k in FING},LIM,tl,eps=.0028); Gl=pose('L',RL,wl,eL,cL,tl); return right,arm_part('L',Gl),(cR,cL)
HOLD={
 'pistol':dict(tilt=.30,palm=(.024,-.012,.008),trig=(14,38,30),th=(-40,-14),elR=(.30,-.86,-.40),left=dict(fin=(.42,.86,-.28),palm=(1,-.34,.10),at=(-.030,.026,-.016),th=(-6,8,6),el=(-.52,-.78,-.36),over=True)),
 'shotgun':dict(tilt=.60,palm=(.029,.074,.034),trig=(10,40,34),th=(-34,-12),elR=(.38,-.72,-.58),left=dict(fin=(.80,.58,.10),palm=(-.12,.0,1),at=(.0,.4353,.030),th=(20,10,0),el=(-.42,-.72,-.55))),
 'rifle':dict(tilt=.55,palm=(.029,.014,.020),trig=(10,40,34),th=(-34,-12),elR=(.36,-.76,-.54),left=dict(fin=(.80,.58,.10),palm=(-.12,.0,1),at=(.0,.38,.030),th=(20,10,0),el=(-.42,-.72,-.55))),
 'carbine':dict(st=(44,48,30),tilt=.36,palm=(.026,-.010,.014),trig=(12,36,26),th=(-36,-8),elR=(.34,-.76,-.56),left=dict(fin=(.80,.58,.10),palm=(-.12,.0,1),at=(.0,.29,.040),th=(20,10,0),el=(-.42,-.72,-.55))),
 'fifty':dict(st=(44,48,30),tilt=.36,palm=(.026,-.010,.014),trig=(12,36,26),th=(-36,-8),elR=(.34,-.76,-.56),left=dict(fin=(.80,.58,.10),palm=(-.12,.0,1),at=(.0,0.4,0.04),th=(20,10,0),el=(-.42,-.72,-.55))),
 'launcher':dict(st=(44,48,30),tilt=.36,palm=(.026,-.010,.014),trig=(12,36,26),th=(-36,-8),elR=(.34,-.76,-.56),left=dict(fin=(.80,.58,.10),palm=(-.12,.0,1),at=(.0,0.395,0.036),th=(20,10,0),el=(-.42,-.72,-.55))),
 'hmg':dict(st=(44,48,30),tilt=.36,palm=(.026,-.010,.014),trig=(12,36,26),th=(-36,-8),elR=(.34,-.76,-.56),left=dict(fin=(.80,.58,.10),palm=(-.12,.0,1),at=(.0,0.365,0.04),th=(20,10,0),el=(-.42,-.72,-.55))),
 'knife':dict(tilt=math.pi/2+.0,palm=(.022,-.050,-.002),trig=(50,60,40),th=(-20,-10),elR=(.30,-.80,-.52)),
}
def mat(n,c):
    m=bpy.data.materials.new(n); m.use_nodes=True; b=[x for x in m.node_tree.nodes if x.type=='BSDF_PRINCIPLED'][0]; b.inputs['Base Color'].default_value=(*c,1); return m
def remap(p):   # rifle: gun, telescope and lens share one picture (tools/life/hands_tex.py lays it out)
    if p['mats'][0]=='Weapon' and len(p['mats'])==1 and not p.get('atlas'): return
    uv=p['uv'].copy()
    for k,n in enumerate(p['mats']):
        q=p['m']==k
        if n=='Weapon': uv[q]=np.stack([uv[q][...,0],.25+uv[q][...,1]*.75],-1)
        elif n=='Scope': uv[q]=np.stack([uv[q][...,0]*.5,uv[q][...,1]*.25],-1)
        else: uv[q]=np.array([.75,.12])
    p['uv']=uv
def run(i):
    g=GUN[i]; fresh(); bpy.ops.import_scene.gltf(filepath='%s/weapons/%s/%s.glb'%(SRC,g['src'],g['src'])); by={o.name.split('.')[0]:o for o in bpy.data.objects if o.type=='MESH'}
    off=-np.array(g['grip']); P=dict(HOLD[i])
    def get(ns):
        r=[]
        for n in ns: q=grab(by[n]); q['v']=q['v']+off; q['atlas']=i=='rifle'; r.append(q)
        return r
    for k in ('static','slide','mag'): P[k]=get(g[k])
    world=get(['World']) if i!='knife' else get(g['static'])
    R,L,c=hold(i,P); print(i,{k:[round(a) for a in v] for k,v in c[0].items()},c[1] and {k:[round(a) for a in v] for k,v in c[1].items()})
    if i=='rifle':
        for q in P['static']+P['slide']+P['mag']+world: remap(q)
    fresh(); mg=mat('gun',(.05,.05,.055)); ma=mat('arms',(.5,.25,.05)); obs=[]
    for n,k in (('Body','static'),('Slide','slide'),('Mag','mag')):
        if P[k]: o=build(n,join(P[k]),g['ratio']); o.data.materials.append(mg); obs.append(o)
    for n,a in (('ArmR',R),('ArmL',L)):
        if a: o=build(n,a,.24,60); o.data.materials.append(ma); obs.append(o)
    if VIEW: view(i,obs)
    def out(f):
        bpy.ops.export_scene.gltf(filepath=f,export_format='GLB',export_image_format='NONE',export_animations=False,use_selection=True,export_materials='PLACEHOLDER')
    bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in obs]; out('%s/fp_%s.glb'%(OUT,i)); print('fp',i,{o.name:len(o.data.polygons) for o in obs})
    w=build('gun',join(world),1.0 if i!='knife' else .12); w.data.materials.append(mg); bpy.ops.object.select_all(action='DESELECT'); w.select_set(True); out('%s/gun_%s.glb'%(OUT,i)); print('world',i,len(w.data.polygons),'muzzle',np.round(np.array(g['muzzle'])+off,4),'eject',np.round(np.array(g['eject'])+off,4),'lo/hi',np.round(join(world)['v'].min(0),3),np.round(join(world)['v'].max(0),3))
def view(i,obs):
    sc=bpy.context.scene; sc.render.engine='CYCLES'; sc.cycles.samples=12; sc.cycles.use_denoising=False; sc.render.resolution_x=520; sc.render.resolution_y=400
    wd=bpy.data.worlds.new('w'); sc.world=wd; wd.use_nodes=True; wd.node_tree.nodes['Background'].inputs[0].default_value=(.55,.6,.7,1)
    s=bpy.data.lights.new('s','SUN'); s.energy=3; so=bpy.data.objects.new('s',s); so.rotation_euler=(.7,.5,0); sc.collection.objects.link(so)
    for k,(p,t,fov) in enumerate([((-.16,-.36,.20),(-.03,.5,.02),62),((.75,.10,.12),(0,.10,-.02),46),((-.75,.25,.05),(0,.12,-.02),46),((.15,.12,-.75),(0,.12,0),46)]):
        c=bpy.data.cameras.new('c'); c.angle=math.radians(fov); c.clip_start=.02; co=bpy.data.objects.new('c',c); co.location=p; co.rotation_euler=(Vector(t)-Vector(p)).to_track_quat('-Z','Y').to_euler(); sc.collection.objects.link(co); sc.camera=co
        sc.render.filepath='/home/claude/fp/v_%s_%d.png'%(i,k); bpy.ops.render.render(write_still=True)
for i in IDS: run(i)
