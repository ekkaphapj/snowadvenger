# Sculpts the animals and mutants from blended shapes, bakes fur and wounds to small textures, rigs and animates them.
import bpy, sys, math, numpy as np
from mathutils import Matrix, Quaternion, Vector
from skimage.measure import marching_cubes
from scipy.ndimage import gaussian_filter, map_coordinates
OUT='/home/claude/art/out'
rng=np.random.default_rng(7)
# ---------------------------------------------------------------- shapes
class P:  # round cone from a to b
    def __init__(s,bone,a,b,ra,rb=None,k=0.10,sub=False,tag=None,sq=(1,1,1)): s.bone=bone;s.a=np.array(a,float);s.b=np.array(b,float);s.ra=ra;s.rb=ra if rb is None else rb;s.k=k;s.sub=sub;s.tag=tag;s.sq=np.array(sq,float)
    def d(s,X):
        X=(X-s.a)/s.sq; ab=(s.b-s.a)/s.sq; L=ab@ab
        t=np.clip((X@ab)/L,0,1) if L>1e-9 else np.zeros(X.shape[:-1])
        return (np.linalg.norm(X-t[...,None]*ab,axis=-1)-(s.ra+(s.rb-s.ra)*t))*min(s.sq)
def sides(f): return [f(-1),f(1)]
def smin(a,b,k): h=np.clip(k-np.abs(a-b),0,None)/k; return np.minimum(a,b)-h*h*k*0.25
def smax(a,b,k): return -smin(-a,-b,k)
_N=np.random.default_rng(3).random((64,64,64)).astype(np.float32)
def noise(X,f):
    q=(np.asarray(X)*np.asarray(f)).reshape(-1,3).T%64
    return map_coordinates(_N,q,order=1,mode='grid-wrap').reshape(X.shape[:-1])*2-1
def fbm(X,f,o=3): return sum(noise(X+i*7.3,np.asarray(f)*2**i)*0.55**i for i in range(o))
def field(prims,X):
    d=None
    for p in prims:
        if p.sub: continue
        q=p.d(X); d=q if d is None else smin(d,q,p.k)
    for p in prims:
        if p.sub: d=smax(d,-p.d(X),p.k)
    return d
def sculpt(prims,vox,disp):
    lo=np.min([np.minimum(p.a,p.b)-max(p.ra,p.rb)*max(p.sq) for p in prims if not p.sub],0)-0.12; hi=np.max([np.maximum(p.a,p.b)+max(p.ra,p.rb)*max(p.sq) for p in prims if not p.sub],0)+0.12
    n=np.ceil((hi-lo)/vox).astype(int); print('grid',n)
    ax=[lo[i]+np.arange(n[i])*vox for i in range(3)]
    V=np.zeros(n,np.float32)
    for i in range(0,n[0],24):
        X=np.stack(np.meshgrid(ax[0][i:i+24],ax[1],ax[2],indexing='ij'),-1)
        d=field(prims,X); near=np.abs(d)<0.14
        if disp and near.any(): d[near]=d[near]+disp(X[near])
        V[i:i+24]=d
    v,f,_,_=marching_cubes(V,0.0); return v*vox+lo, f
def obj(name,v,f):
    m=bpy.data.meshes.new(name); m.vertices.add(len(v)); m.vertices.foreach_set('co',v.astype(np.float32).ravel())
    m.loops.add(len(f)*3); m.loops.foreach_set('vertex_index',f.astype(np.int32).ravel()); m.polygons.add(len(f)); m.polygons.foreach_set('loop_start',np.arange(0,len(f)*3,3,dtype=np.int32))
    m.update(); m.validate(); o=bpy.data.objects.new(name,m); bpy.context.collection.objects.link(o); m.shade_smooth(); return o
def tube(pts,rad,n=8):
    pts=np.array(pts,float); v=[];f=[]
    up=np.array([0.31,0.2,0.93])
    for i,p in enumerate(pts):
        t=pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]; t/=np.linalg.norm(t); s=np.cross(t,up); s/=np.linalg.norm(s)+1e-9; w=np.cross(s,t)
        for k in range(n): a=2*math.pi*k/n; v.append(p+(s*math.cos(a)+w*math.sin(a))*rad[i])
    for i in range(len(pts)-1):
        for k in range(n):
            a=i*n+k;b=i*n+(k+1)%n; f+=[[a,b,a+n],[b,b+n,a+n]]
    c=len(v); v.append(pts[-1]); f+=[[(len(pts)-1)*n+k,(len(pts)-1)*n+(k+1)%n,c] for k in range(n)]
    return np.array(v),np.array(f)
def ball(c,r,seg=8,ring=6,sq=(1,1,1)):
    v=[];f=[]
    for i in range(ring+1):
        for j in range(seg): a=math.pi*i/ring;b=2*math.pi*j/seg; v.append(np.array(c)+np.array([math.sin(a)*math.cos(b),math.sin(a)*math.sin(b),math.cos(a)])*r*np.array(sq))
    for i in range(ring):
        for j in range(seg): a=i*seg+j;b=i*seg+(j+1)%seg; f+=[[a,a+seg,b],[b,a+seg,b+seg]]
    return np.array(v),np.array(f)
def attr(o,name,col): 
    a=o.data.color_attributes.new(name,'FLOAT_COLOR','POINT'); c=np.ones((len(col),4),np.float32); c[:,:3]=col; a.data.foreach_set('color',c.ravel())
def emit_mat(name,at):
    m=bpy.data.materials.new(name); m.use_nodes=True; n=m.node_tree; n.nodes.clear(); a=n.nodes.new('ShaderNodeVertexColor'); a.layer_name=at; e=n.nodes.new('ShaderNodeEmission'); o=n.nodes.new('ShaderNodeOutputMaterial'); n.links.new(a.outputs[0],e.inputs[0]); n.links.new(e.outputs[0],o.inputs[0]); return m
def build(name,prims,bones,extras,color,glow,disp,vox,tris,texsize,anims,soft=0.07):
    bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene; sc.render.engine='CYCLES'; sc.cycles.device='CPU'; sc.cycles.samples=1; sc.render.fps=30
    v,f=sculpt(prims,vox,disp); print(name,'hi',len(v),len(f))
    hi=obj('hi',v,f); col=color(v)
    # cheap occlusion: how deep a point sits below the blurred surface
    base=field([p for p in prims],v+0) if len(v)<4e6 else np.zeros(len(v))
    crev=np.clip(1.0-np.clip(-(base-disp(v) if disp else base)*0,0,1),0,1)
    attr(hi,'col',np.clip(col,0,1)); g=glow(v) if glow else np.zeros((len(v),3)); attr(hi,'glow',g)
    lo=obj('Body',v,f); bpy.context.view_layer.objects.active=lo; lo.select_set(True)
    md=lo.modifiers.new('s','SMOOTH'); md.iterations=6; bpy.ops.object.modifier_apply(modifier='s')
    md=lo.modifiers.new('d','DECIMATE'); md.ratio=tris/len(f); bpy.ops.object.modifier_apply(modifier='d')
    lo.data.shade_smooth()
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=math.radians(62),island_margin=0.004); bpy.ops.object.mode_set(mode='OBJECT')
    mt=bpy.data.materials.new('hide'); mt.use_nodes=True; nt=mt.node_tree; lo.data.materials.append(mt)
    node=nt.nodes.new('ShaderNodeTexImage'); nt.nodes.active=node
    def bake(kind,mat,sz,noncolor=False):
        im=bpy.data.images.new(kind,sz,sz,float_buffer=False); 
        if noncolor: im.colorspace_settings.name='Non-Color'
        node.image=im; hi.data.materials.clear(); hi.data.materials.append(mat)
        bpy.ops.object.select_all(action='DESELECT'); hi.select_set(True); lo.select_set(True); bpy.context.view_layer.objects.active=lo
        bpy.ops.object.bake(type='NORMAL' if kind=='nor' else ('AO' if kind=='ao' else 'EMIT'),use_selected_to_active=True,cage_extrusion=0.05*max(1,vox/0.012),max_ray_distance=0.0,margin=6)
        a=np.array(im.pixels[:],dtype=np.float32).reshape(sz,sz,4); return a[::-1]
    A=bake('col',emit_mat('c','col'),texsize); N=bake('nor',emit_mat('c2','col'),texsize,True)
    sc.cycles.samples=12; O=bake('ao',emit_mat('c3','col'),texsize//2,True); sc.cycles.samples=1
    from PIL import Image
    ao=np.array(Image.fromarray((np.clip(O[...,0],0,1)*255).astype(np.uint8)).resize((texsize,texsize),Image.BILINEAR))/255.0
    dec=lambda c: np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)
    rgb=dec(np.clip(A[...,:3],0,1))*(0.30+0.70*ao[...,None])
    Image.fromarray((rgb*255).astype(np.uint8)).save(f'{OUT}/{name}_col.png'); Image.fromarray((np.clip(N[...,:3],0,1)*255).astype(np.uint8)).save(f'{OUT}/{name}_nor.png')
    if glow:
        G=bake('glow',emit_mat('g','glow'),texsize//2); Image.fromarray((np.clip(G[...,:3],0,1)*255).astype(np.uint8)).save(f'{OUT}/{name}_glow.png')
    bpy.data.objects.remove(hi)
    # rig
    ad=bpy.data.armatures.new('Rig'); arm=bpy.data.objects.new('Rig',ad); bpy.context.collection.objects.link(arm); bpy.context.view_layer.objects.active=arm; bpy.ops.object.mode_set(mode='EDIT')
    for b,(h,t,par) in bones.items():
        e=ad.edit_bones.new(b); e.head=h; e.tail=t
        if par: e.parent=ad.edit_bones[par]
    bpy.ops.object.mode_set(mode='OBJECT')
    lv=np.array([x.co[:] for x in lo.data.vertices]); bn=list(bones); D=np.full((len(lv),len(bn)),9.0)
    for p in prims:
        if p.sub or p.bone is None: continue
        i=bn.index(p.bone); D[:,i]=np.minimum(D[:,i],p.d(lv))
    W=np.exp(-(D-D.min(1,keepdims=True))/soft); W[W<0.02]=0; W/=W.sum(1,keepdims=True)
    for i,b in enumerate(bn):
        g=lo.vertex_groups.new(name=b)
        for vi in np.nonzero(W[:,i])[0]: g.add([int(vi)],float(W[vi,i]),'REPLACE')
    # extras: eyes, teeth, claws, tusks: [bone, verts, faces, colour name]
    mats={}
    objs=[lo]
    for k,(b,ev,ef,cn) in enumerate(extras):
        o=obj(f'x{k}',ev,ef); g=o.vertex_groups.new(name=b); g.add(list(range(len(ev))),1.0,'REPLACE')
        o.data.uv_layers.new(name=lo.data.uv_layers[0].name)
        if cn not in mats: mats[cn]=bpy.data.materials.new(cn)
        o.data.materials.append(mats[cn]); objs.append(o)
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active=lo; bpy.ops.object.join()
    nt.nodes.remove(node); lo.parent=arm; m=lo.modifiers.new('a','ARMATURE'); m.object=arm
    # animation: {name:(seconds, fn(phase)->{bone:(rx,ry,rz[,dx,dy,dz])})}; angles in degrees about world axes
    arm.animation_data_create(); acts=[]
    for an,(sec,fn) in anims.items():
        act=bpy.data.actions.new(an); arm.animation_data.action=act; n=max(8,int(sec*12)); prev={}
        for i in range(n+1):
            pose=fn(i/n)
            for b in bn:
                r=pose.get(b,(0,0,0)); pb=arm.pose.bones[b]; pb.rotation_mode='QUATERNION'; R=ad.bones[b].matrix_local.to_quaternion()
                q=Quaternion((0,0,1),math.radians(r[2]))@Quaternion((0,1,0),math.radians(r[1]))@Quaternion((1,0,0),math.radians(r[0]))
                q=R.inverted()@q@R
                if b in prev and prev[b].dot(q)<0: q=-q
                prev[b]=q; fr=1+i*sec*30/n
                pb.rotation_quaternion=q; pb.keyframe_insert('rotation_quaternion',frame=fr)
                if len(r)>3: pb.location=R.inverted()@Vector(r[3:]); pb.keyframe_insert('location',frame=fr)
        act.use_fake_user=True; acts.append(act)
    arm.animation_data.action=None
    for a in acts: t=arm.animation_data.nla_tracks.new(); t.name=a.name; t.strips.new(a.name,1,a)
    for pb in arm.pose.bones: pb.matrix_basis=Matrix()
    bpy.ops.export_scene.gltf(filepath=f'{OUT}/{name}.glb',export_format='GLB',export_image_format='NONE',export_animation_mode='ACTIONS',export_force_sampling=False,export_optimize_animation_size=True)
    print('MADE',name,'tris',sum(len(p.vertices)-2 for p in lo.data.polygons),[m.name for m in lo.data.materials])
S=lambda x:math.sin(2*math.pi*x); C=lambda x:math.cos(2*math.pi*x)
def bump(t,a,b): return math.sin(math.pi*min(max((t-a)/(b-a),0),1))
def ramp(t,a,b): x=min(max((t-a)/(b-a),0),1); return x*x*(3-2*x)
# ---------------------------------------------------------------- bear body, healthy or mutated
def bear_bones():
    b={'root':((0,0,0),(0,0,.2),None),'body':((0,.35,1.0),(0,.75,1.0),'root'),'chest':((0,.1,1.02),(0,-.5,1.05),'body'),'neck':((0,-.68,1.12),(0,-1.12,1.2),'chest'),'head':((0,-1.14,1.22),(0,-1.6,1.16),'neck'),'jaw':((0,-1.27,1.13),(0,-1.55,1.08),'head')}
    for s,n in ((1,'L'),(-1,'R')):
        b[f'fu{n}']=((.22*s,-.5,1.02),(.25*s,-.42,.62),'chest'); b[f'fl{n}']=((.25*s,-.42,.62),(.25*s,-.5,.2),f'fu{n}'); b[f'fp{n}']=((.25*s,-.5,.18),(.25*s,-.7,.05),f'fl{n}')
        b[f'hu{n}']=((.2*s,.72,.92),(.26*s,.56,.55),'body'); b[f'hl{n}']=((.26*s,.56,.55),(.25*s,.86,.28),f'hu{n}'); b[f'hp{n}']=((.25*s,.86,.26),(.25*s,.62,.05),f'hl{n}')
    return b
def bear_prims(mut):
    t=0.80 if mut else 1.0
    L=[P('body',(0,.72,1.0),(0,.2,.98),.40*t+.02,.42*t),P('chest',(0,.15,.98),(0,-.5,1.02),.41*t,.38),P('chest',(0,-.42,1.2),(0,-.62,1.2),.22,.2,.2),
       P('neck',(0,-.66,1.12),(0,-1.12,1.22),.30*(.9 if mut else 1),.18,.16),P('head',(0,-1.24,1.265),(0,-1.30,1.25),.165,.15,.12),P('head',(0,-1.36,1.205),(0,-1.60,1.165),.105,.07,.09),
       P('jaw',(0,-1.32,1.11),(0,-1.55,1.09),.075,.045,.03),P('body',(0,1.10,1.0),(0,1.17,.94),.07,.05,.08)]
    if not mut: L.append(P('body',(0,.1,.80),(0,.5,.82),.33,.33,.2))
    for s,n in ((1,'L'),(-1,'R')):
        L+=[P('head',(.10*s,-1.27,1.2),(.09*s,-1.33,1.18),.1,.09,.08),P('head',(.125*s,-1.19,1.39),(.14*s,-1.18,1.43),.05,.035,.03)]
        L+=[P(f'fu{n}',(.21*s,-.5,1.0),(.25*s,-.42,.62),.2,.13,.14),P(f'fl{n}',(.25*s,-.42,.62),(.25*s,-.5,.2),.132,.098,.06),P(f'fp{n}',(.25*s,-.52,.09),(.25*s,-.67,.075),.105,.095,.07)]
        L+=[P(f'hu{n}',(.19*s,.72,.92),(.26*s,.56,.56),.28*t+.02,.16,.14),P(f'hl{n}',(.26*s,.56,.56),(.25*s,.86,.28),.15,.09,.06),P(f'hp{n}',(.25*s,.84,.11),(.25*s,.62,.07),.09,.095,.07)]
        for i in range(4):
            x=(.25+(i-1.5)*.05)*s; L+=[P(f'fp{n}',(x,-.7,.065),(x,-.735,.055),.036,.034,.03),P(f'hp{n}',(x,.57,.06),(x,.535,.05),.034,.032,.03)]
    if mut: # wound that opens the left flank, torn cheek, swellings along the back
        L+=[P(None,(.42,-.12,.98),(.42,.32,.95),.23,.2,.03,True),P(None,(.13,-1.42,1.2),(.12,-1.5,1.18),.045,.04,.02,True)]
        for (y,z,r,x) in ((-.35,1.4,.12,.12),(.1,1.38,.13,-.13),(.5,1.36,.1,.1),(-.85,1.33,.09,-.12),(.62,1.2,.13,-.3),(-.45,1.05,.12,-.34)): L.append(P('chest' if y<.15 else 'body',(x,y,z),(x,y,z),r,None,.05))
    return L
BLOBS=[(.12,-.35,1.46),(-.13,.1,1.45),(.1,.5,1.42),(-.12,-.85,1.38),(-.38,.62,1.24),(-.42,-.45,1.07)]
def quad(gait,hz_amp,A,bend,spine,bob,head):
    # legs: phase offsets for hind-left, front-left, hind-right, front-right
    def f(t):
        r={'root':(0,0,0,0,0,bob*C(2*t)),'chest':(spine*S(t*1.0)*(1 if gait=='run' else 0),2.2*S(t),1.5*S(t)),'body':(-spine*.6*S(t)*(1 if gait=='run' else 0),-2.0*S(t),2*S(t)),'neck':(head*S(2*t+.1),0,-1.5*S(t)),'head':(-head*S(2*t),0,0)}
        ph={'walk':{'hL':0,'fL':.25,'hR':.5,'fR':.75},'run':{'hL':.0,'hR':.12,'fL':.5,'fR':.6}}[gait]
        for k,o in ph.items():
            x=(t+o)%1; sw=C(x)*A; lift=max(0,-S(x))   # swing forward during the second half
            if k[0]=='f': r['fu'+k[1]]=(-sw,0,0); r['fl'+k[1]]=(lift*bend,0,0); r['fp'+k[1]]=(lift*bend*.7-6*C(x),0,0)
            else: r['hu'+k[1]]=(-sw*.9,0,0); r['hl'+k[1]]=(-lift*bend*.75,0,0); r['hp'+k[1]]=(lift*bend*.9,0,0)
        return r
    return f
def bear_anims(mut):
    sway=5 if mut else 1.5
    def idle(t): return {'chest':(1.2*S(t),0,0),'neck':(3*S(t)+(8 if mut else 0),sway*S(t),7*S(t+.2)),'head':(2*S(2*t),sway*2*S(t+.3),6*S(t)),'jaw':(6+5*S(2*t) if mut else 1+S(t),0,0)}
    def attack(t):
        u=bump(t,0,.95); hit=ramp(t,.35,.5)-ramp(t,.6,.9); w=ramp(t,.05,.35)-ramp(t,.38,.52)
        return {'body':(-16*u,0,0,0,-.22*hit,.10*u),'chest':(-14*u+10*hit,0,-10*w+14*hit),'neck':(8*u,0,0),'head':(-10*u+14*hit,0,0),'jaw':(26*u,0,0),'fuR':(-75*w-45*hit,-22*w+14*hit,0),'flR':(38*w,0,0),'fpR':(20*w-25*hit,0,0),'fuL':(-14*u,0,0),'huL':(14*u,0,0),'huR':(14*u,0,0)}
    def roar(t):
        u=bump(t,0,1)**.6; return {'chest':(-10*u,0,0),'neck':(-14*u,0,3*S(6*t)*u),'head':(-16*u,0,4*S(7*t)*u),'jaw':(34*u,0,0),'fuL':(6*u,0,0),'fuR':(6*u,0,0)}
    def die(t):
        u=ramp(t,.05,.7); return {'body':(0,84*u,0,0,0,-.62*u),'neck':(18*u,0,-14*u),'head':(12*u,0,-10*u),'jaw':(16*u,0,0),'fuL':(-20*u,-24*u,0),'fuR':(22*u,-6*u,0),'flL':(26*u,0,0),'huL':(14*u,-20*u,0),'huR':(-18*u,0,0)}
    return {'idle':(3.2,idle),'walk':(1.15,quad('walk',1,21,42,0,.012,3)),'run':(.62,quad('run',1,36,62,9,.05,5)),'attack':(.95,attack),'roar':(1.6,roar),'die':(1.3,die)}
def bear_extras(mut):
    E=[]
    for s in (1,-1):
        eye=(.083*s,-1.405,1.275); E.append(('head',)+ball(eye,.021 if not mut else .034)+('glow_eye' if mut else 'gloss_black',))
        for i in range(4):
            x=(.25+(i-1.5)*.05)*s; L=.05 if not mut else .1
            for b,y,z in (('fpL' if s>0 else 'fpR',-.73,.06),('hpL' if s>0 else 'hpR',.54,.05)):
                E.append((b,)+tube([(x,y,z),(x,y-L*.6,z-.005),(x,y-L,max(z-.045,.0))],[.012,.009,.003],5)+('claw',))
    E.append(('head',)+ball((0,-1.665,1.19),.036,8,5,(1.1,.8,.8))+('gloss_black',))
    n=5 if not mut else 8
    for s in (1,-1):
        for i in range(n):
            y=-1.42-.2*i/(n-1); L=.05 if (i==n-2) else .022
            if mut: L=.055+.03*((i*7)%3)/2
            x=(.058-.012*i/(n-1))*s; E.append(('head',)+tube([(x,y,1.135),(x*1.04,y,1.135-L)],[.011,.002],5)+('bone',)); E.append(('jaw',)+tube([(x*.8,y+.01,1.12),(x*.86,y+.01,1.12+L*.8)],[.010,.002],5)+('bone',))
    if mut:
        for i in range(7): # ribs across the open flank
            y=-.24+i*.095; a=[(.12+.25*math.sin(q),y+.02*q,.98+.27*math.cos(q)) for q in np.linspace(.15,2.7,7)]
            E.append(('chest',)+tube(a,[.024,.023,.022,.021,.02,.018,.008],6)+('bone',))
        for i in range(9): # broken spine through the back
            y=-.6+i*.15; h=.13+.05*((i*5)%3); E.append(('chest' if y<.15 else 'body',)+tube([(.0,y,1.30),(.015,y+.03,1.38+h*.4),(.0,y+.10,1.36+h)],[.035,.024,.003],6)+('bone',))
    return E
def streak(X,amp,f=1.0): # clumped strands lying back along the body and down the legs
    a=fbm(X,(26*f,5*f,16*f),3); return -amp*a
def mixc(a,b,t): t=np.clip(t,0,1)[:,None]; return np.array(a)*(1-t)+np.array(b)*t
def bear_color(v):
    n=fbm(v,(18,4,11)); c=mixc((.93,.90,.82),(.78,.70,.54),.35+.45*n+.35*(1-v[:,2])); 
    nose=np.exp(-((np.linalg.norm((v-[0,-1.67,1.18])/[1.2,1,1],axis=1)/.05)**4)); lip=np.exp(-((v[:,2]-1.125)/.012)**2)*(v[:,1]<-1.36)*(np.abs(v[:,0])<.1); eye=sum(np.exp(-(np.linalg.norm(v-[.083*s,-1.405,1.275],axis=1)/.035)**4) for s in (1,-1)); pad=(v[:,2]<.02)*1.0
    return mixc(np.array(c).mean(0)*0+c if False else (0,0,0),(1,1,1),np.ones(len(v)))*0+ (c*(1-np.clip(nose+lip+eye*.9+pad*.7,0,1))[:,None]+np.array((.05,.045,.045))*np.clip(nose+lip+eye*.9+pad*.7,0,1)[:,None])
def zbear_color(v):
    n=fbm(v,(18,4,11)); big=fbm(v,(3.1,2.3,3.7),2); c=mixc((.40,.41,.36),(.20,.20,.16),.5+.6*n)
    bald=np.clip((big-.12)*5,0,1); skin=mixc((.34,.17,.17),(.42,.31,.30),.5+.7*fbm(v,(14,14,14))); c=c*(1-bald[:,None])+skin*bald[:,None]
    w=np.clip(1.35-np.minimum(P(0,(.42,-.12,.98),(.42,.32,.95),.23,.2).d(v),P(0,(.13,-1.42,1.2),(.12,-1.5,1.18),.05).d(v))/.035,0,1); fl=mixc((.30,.02,.03),(.12,.01,.02),.5+fbm(v,(20,20,20))); c=c*(1-w[:,None])+fl*w[:,None]
    drip=np.clip(np.exp(-((v[:,0]-.38)/.12)**2)*np.exp(-((v[:,1]-.1)/.36)**2)*(v[:,2]<.9)*(fbm(v,(30,30,1.5))>.05),0,1); c=c*(1-.8*drip[:,None])+np.array((.18,.01,.02))*.8*drip[:,None]
    mouth=np.exp(-((v[:,2]-1.125)/.03)**2)*(v[:,1]<-1.32); c=c*(1-.8*mouth[:,None])+np.array((.22,.02,.02))*.8*mouth[:,None]
    b=blob(v,BLOBS,.11); return c*(1-b[:,None])+np.array((.35,.52,.10))*b[:,None]
def blob(v,L,r): return np.clip(sum(np.exp(-(np.linalg.norm(v-np.array(q),axis=1)/r)**4) for q in L),0,1)
def zbear_glow(v): b=blob(v,BLOBS,.085)*np.clip(.55+fbm(v,(22,22,22)),0,1); return b[:,None]*np.array((.45,1.0,.12))
def zdisp(X): return streak(X,.012)*(fbm(X,(3.1,2.3,3.7),2)<.12)-.006*fbm(X,(14,14,14))
# ---------------------------------------------------------------- mammoth
def mam():
    B={'root':((0,0,0),(0,0,.3),None),'body':((0,.4,1.9),(0,1.2,1.7),'root'),'chest':((0,.1,2.0),(0,-.8,2.2),'body'),'head':((0,-1.15,2.55),(0,-1.75,2.5),'chest'),'jaw':((0,-1.5,2.05),(0,-1.85,1.85),'head')}
    tr=[(0,-1.95,2.25),(0,-2.12,1.75),(0,-2.13,1.25),(0,-2.05,.80),(0,-2.12,.40)]
    for i in range(4): B[f't{i}']=(tr[i],tr[i+1],'head' if i==0 else f't{i-1}')
    L=[P('body',(0,1.15,1.75),(0,.3,1.95),.78,.92,.3),P('chest',(0,.2,1.98),(0,-.7,2.1),.92,.86,.3),P('chest',(0,-.55,2.72),(0,-.75,2.7),.42,.4,.5),P('body',(0,.1,1.35),(0,.8,1.35),.62,.55,.4),
       P('chest',(0,-.95,2.3),(0,-1.2,2.4),.62,.55,.3),P('head',(0,-1.45,2.55),(0,-1.55,2.35),.52,.46,.2),P('head',(0,-1.42,2.98),(0,-1.45,2.9),.30,.36,.3),P('head',(0,-1.75,2.35),(0,-1.95,2.2),.33,.26,.2),P('jaw',(0,-1.5,2.0),(0,-1.82,1.86),.22,.12,.12),
       P('body',(0,1.85,1.75),(0,2.05,1.1),.09,.05,.1)]
    r=[.24,.19,.155,.125,.095]
    for i in range(4): L.append(P(f't{i}',tr[i],tr[i+1],r[i],r[i+1],.1))
    for s,n in ((1,'L'),(-1,'R')):
        B[f'fu{n}']=((.5*s,-.65,1.75),(.52*s,-.6,.95),'chest'); B[f'fl{n}']=((.52*s,-.6,.95),(.52*s,-.66,.1),f'fu{n}'); B[f'hu{n}']=((.48*s,1.05,1.5),(.5*s,.98,.9),'body'); B[f'hl{n}']=((.5*s,.98,.9),(.5*s,1.12,.1),f'hu{n}'); B[f'ear{n}']=((.5*s,-1.35,2.6),(.78*s,-1.2,2.4),'head')
        L+=[P(f'fu{n}',(.45*s,-.65,1.7),(.52*s,-.6,.95),.42,.30,.25),P(f'fl{n}',(.52*s,-.6,.95),(.52*s,-.66,.16),.28,.24,.1),P(f'fl{n}',(.52*s,-.7,.10),(.52*s,-.68,.10),.27,.27,.08,sq=(1,1,.5)),
            P(f'hu{n}',(.42*s,1.05,1.5),(.5*s,.98,.9),.46,.28,.25),P(f'hl{n}',(.5*s,.98,.9),(.5*s,1.12,.16),.25,.225,.1),P(f'hl{n}',(.5*s,1.06,.10),(.5*s,1.08,.10),.255,.255,.08,sq=(1,1,.5)),
            P(f'ear{n}',(.55*s,-1.33,2.58),(.76*s,-1.18,2.38),.13,.12,.05,sq=(.6,1,1))]
        g=np.random.default_rng(5+s)
        for y in np.linspace(-1.0,1.35,26): # hanging coat, uneven at the hem
            x=(.62+.2*math.cos((y-.1)*1.0))*s; bot=.72+.28*g.random(); L.append(P('chest' if y<.15 else 'body',(x*(.92+.12*g.random()),y,1.7),(x*(.95+.1*g.random()),y+.05*g.standard_normal(),bot),.17,.018,.14))
        for y in np.linspace(-1.3,-1.75,6): L.append(P('jaw' if y<-1.5 else 'head',(.24*s,y,2.0),(.24*s+.04*g.standard_normal(),y,1.45+.25*g.random()),.12,.012,.1))
        for a in np.linspace(0,2*math.pi,9)[:-1]:
            for nm,cx,cy,tp in ((f'fl{n}',.52*s,-.64,.8),(f'hl{n}',.5*s,1.05,.75)): L.append(P(nm,(cx+.2*math.cos(a),cy+.2*math.sin(a),tp),(cx+.25*math.cos(a),cy+.25*math.sin(a),.22+.15*g.random()),.1,.012,.08))
    for i in range(10): x=-.27+.06*i; L.append(P('head',(x,-1.62,3.0-.6*x*x),(x*1.1,-1.95,2.62+.1*((i*3)%2)),.1,.012,.1))
    E=[]
    for s in (1,-1):
        q=np.linspace(0,1,14); pts=[((.26+.62*math.sin(t*2.2)*(1-.25*t))*s,-1.85-1.55*math.sin(t*1.75),1.98-1.15*math.sin(t*2.5)+1.05*t*t) for t in q]
        E.append(('head',)+tube(pts,list(.115*(1-q)**.6+.012),10)+('ivory',)); E.append(('head',)+ball((.40*s,-1.80,2.50),.036)+('gloss_black',))
        for k in range(3): 
            for nm,cx,cy in (('fl'+('L' if s>0 else 'R'),.52*s,-.93),('hl'+('L' if s>0 else 'R'),.5*s,.84)): E.append((nm,)+ball((cx+(k-1)*.12,cy+.02*abs(k-1),.09),.062,7,5,(1,.6,1.1))+('claw',))
    return B,L,E
def mam_color(v):
    n=fbm(v,(9,9,1.6)); c=mixc((.36,.20,.10),(.13,.07,.04),.45+.7*n); c=c*(.75+.35*np.clip((v[:,2]-.7)/2.2,0,1))[:,None]
    skin=np.clip((-(v[:,1]+1.95))/.08,0,1)*(v[:,2]<2.2)*(np.abs(v[:,0])<.3); sk=mixc((.30,.22,.18),(.20,.14,.11),.5+S1(v[:,2]*22)*.5); c=c*(1-.8*skin[:,None])+sk*.8*skin[:,None]
    snow=np.clip((v[:,2]-2.35)/.5,0,1)*np.clip(fbm(v,(7,7,7))+.1,0,1); return c*(1-.55*snow[:,None])+np.array((.8,.84,.9))*.55*snow[:,None]
S1=lambda x:np.sin(x*2*math.pi)
def mam_anims():
    def legs(t,A,bend,ph):
        r={}
        for k,o in ph.items():
            x=(t+o)%1; sw=C(x)*A; lift=max(0,-S(x)); r[k[0]+'u'+k[1]]=(-sw,0,0); r[k[0]+'l'+k[1]]=((lift*bend) if k[0]=='f' else -lift*bend*.8,0,0)
        return r
    def trunk(t,a,c=0): return {f't{i}':(c+a*S(t+.12*i)*.4,0,a*S(t-.13*i)) for i in range(4)}
    def idle(t): return {'chest':(.6*S(t),0,0),'head':(2*S(t),0,4*S(t+.2)),'earL':(0,0,12*max(0,S(2*t))),'earR':(0,0,-12*max(0,S(2*t))),**trunk(t,7)}
    def walk(t): return {'root':(0,0,0,0,0,.02*C(2*t)),'body':(0,1.6*S(t),0),'head':(2.5*S(2*t),0,2*S(t)),**trunk(t,6),**legs(t,17,30,{'hL':0,'fL':.22,'hR':.5,'fR':.72})}
    def run(t): return {'root':(0,0,0,0,0,.05*C(2*t)),'body':(2*S(2*t),2*S(t),0),'head':(5*S(2*t)+6,0,2*S(t)),**trunk(t,8,-16),**legs(t,27,46,{'hL':0,'fL':.4,'hR':.5,'fR':.9})}
    def attack(t):
        w=bump(t,0,.5); h=ramp(t,.4,.55)-ramp(t,.65,.95); return {'body':(3*w-4*h,0,0,0,-.35*h,0),'head':(24*w-30*h,0,6*h),'jaw':(12*h,0,0),**{f't{i}':(-22*w-26*h,0,0) for i in range(4)},'fuL':(-8*h,0,0),'fuR':(-8*h,0,0)}
    def roar(t):
        u=bump(t,0,1)**.6; return {'head':(-18*u,0,3*S(5*t)*u),'jaw':(18*u,0,0),'earL':(0,0,30*u),'earR':(0,0,-30*u),'t0':(-55*u,0,0),'t1':(-48*u,0,0),'t2':(-30*u,0,6*S(6*t)*u),'t3':(-14*u,0,0)}
    def die(t):
        u=ramp(t,.05,.75); return {'body':(0,82*u,0,0,0,-1.12*u),'head':(12*u,0,-10*u),'fuL':(-16*u,-18*u,0),'fuR':(16*u,0,0),'huL':(12*u,-14*u,0),'huR':(-14*u,0,0),**{f't{i}':(-10*u,0,12*u) for i in range(4)}}
    return {'idle':(4,idle),'walk':(1.9,walk),'run':(1.0,run),'attack':(1.3,attack),'roar':(2.0,roar),'die':(1.8,die)}
# ---------------------------------------------------------------- mutated seal: splits open into a ring of teeth
def seal():
    B={'root':((0,0,0),(0,0,.2),None),'body':((0,.2,.42),(0,.6,.38),'root'),'tail1':((0,.6,.38),(0,1.1,.26),'body'),'tail2':((0,1.1,.26),(0,1.75,.12),'tail1'),'chest':((0,.1,.45),(0,-.45,.62),'body'),'neck':((0,-.5,.66),(0,-.8,.86),'chest'),'head':((0,-.82,.88),(0,-1.1,.92),'neck'),
       'pU':((0,-.98,1.0),(0,-1.35,1.06),'head'),'pL':((.1,-.98,.86),(.18,-1.34,.78),'head'),'pR':((-.1,-.98,.86),(-.18,-1.34,.78),'head'),'aL':((.36,-.3,.42),(.72,-.45,.08),'chest'),'aR':((-.36,-.3,.42),(-.72,-.45,.08),'chest')}
    L=[P('body',(0,.65,.38),(0,.1,.46),.33,.42,.2),P('chest',(0,.1,.46),(0,-.42,.6),.42,.34,.2),P('neck',(0,-.48,.64),(0,-.8,.86),.29,.2,.15),P('head',(0,-.86,.9),(0,-.96,.92),.2,.19,.1),P('tail1',(0,.65,.37),(0,1.15,.24),.31,.18,.15),P('tail2',(0,1.15,.24),(0,1.55,.13),.17,.09,.1),
       P('tail2',(.03,1.5,.12),(.26,1.86,.09),.08,.04,.05,sq=(1,1,.5)),P('tail2',(-.03,1.5,.12),(-.26,1.86,.09),.08,.04,.05,sq=(1,1,.5)),P('body',(0,.4,.24),(0,-.1,.26),.3,.3,.2,sq=(1.25,1,.8)),
       P('pU',(0,-1.0,1.0),(0,-1.36,1.05),.12,.05,.05,sq=(1.2,1,.7)),P('pL',(.08,-1.0,.86),(.17,-1.34,.79),.115,.05,.05,sq=(.9,1,.9)),P('pR',(-.08,-1.0,.86),(-.17,-1.34,.79),.115,.05,.05,sq=(.9,1,.9)),P(None,(0,-1.02,.92),(0,-1.4,.92),.075,.13,.04,True)]
    for s,n in ((1,'L'),(-1,'R')): L+=[P(f'a{n}',(.3*s,-.3,.42),(.56*s,-.38,.2),.14,.1,.08),P(f'a{n}',(.56*s,-.38,.18),(.78*s,-.52,.055),.1,.05,.05,sq=(1,1.3,.55))]
    for (x,y,z,r) in SB: L.append(P('chest' if y<.1 else ('body' if y<.65 else 'tail1'),(x,y,z),(x,y,z),r,None,.04))
    L.append(P(None,(-.42,.25,.5),(-.4,.5,.42),.13,.1,.03,True))
    E=[]
    for b,c,ax in (('pU',(0,1.0),(1,0)),('pL',(.09,.86),(-.4,-.9)),('pR',(-.09,.86),(.4,-.9))):
        for i in range(6):
            t=i/5
            for s in (1,-1):
                a=np.array(B[b][0])*(1-t)+np.array(B[b][1])*t; o=np.array([ax[0],0,ax[1]])*.045*s*(1.1-.5*t); inn=np.array([0,-1.2,.92])-a; inn[1]=0; inn/=np.linalg.norm(inn); q=a+o+inn*.05; E.append((b,)+tube([q,q+inn*(.07-.02*t)+np.array([0,-.01,0])],[.013,.002],5)+('bone',))
    for k in range(4): 
        a=k*1.57+.6; E.append(('head',)+ball((.15*math.cos(a),-.93+.02*k,.95+.13*math.sin(a)*(1 if math.sin(a)>0 else .4)),.024)+('glow_eye',))
    for s,n in ((1,'L'),(-1,'R')):
        for i in range(5): x=(.66+.045*i)*s; y=-.60+.028*i; E.append((f'a{n}',)+tube([(x,y+.04,.06),(x+.01*s,y-.05,.05),(x+.02*s,y-.12,.0)],[.014,.011,.002],5)+('claw',))
    for i in range(5): y=.22+i*.075; E.append(('body',)+tube([(-.22-.16*math.sin(q),y,.42+.2*math.cos(q)) for q in np.linspace(.3,2.5,5)],[.017,.017,.016,.014,.006],5)+('bone',))
    for i in range(8): y=-.35+i*.2; z=.88-.0*i-.42*max(0,(y-.1))**1.2*.75; E.append(('chest' if y<.1 else ('body' if y<.65 else 'tail1'),)+tube([(0,y,z-.08),(.01,y+.03,z+.03),(0,y+.09,z+.10)],[.026,.018,.002],5)+('bone',))
    return B,L,E
SB=[(.3,-.15,.7,.1),(-.22,.05,.82,.11),(.34,.35,.58,.1),(.12,.62,.66,.09),(-.2,-.5,.84,.08),(.2,.95,.42,.08)]
def seal_color(v):
    n=fbm(v,(6,6,6)); c=mixc((.27,.29,.30),(.12,.13,.15),.5+.7*n); pale=np.clip((.38-v[:,2])/.25,0,1)*np.clip(fbm(v,(4,4,4))+.6,0,1); c=c*(1-.6*pale[:,None])+np.array((.45,.38,.34))*.6*pale[:,None]
    rot=np.clip((fbm(v,(3.3,3.3,3.3),2)-.22)*6,0,1); c=c*(1-.8*rot[:,None])+np.array((.33,.08,.09))*.8*rot[:,None]
    w=np.clip(1.3-np.minimum(P(0,(-.42,.25,.5),(-.4,.5,.42),.13,.1).d(v),P(0,(0,-1.02,.92),(0,-1.4,.92),.10,.16).d(v))/.03,0,1); c=c*(1-w[:,None])+mixc((.42,.03,.05),(.16,.01,.02),.5+fbm(v,(20,20,20)))*w[:,None]
    b=blob(v,[q[:3] for q in SB],.1); return c*(1-b[:,None])+np.array((.36,.5,.1))*b[:,None]
def seal_glow(v): b=blob(v,[q[:3] for q in SB],.08)*np.clip(.5+fbm(v,(22,22,22)),0,1); return b[:,None]*np.array((.45,1.0,.12))
def seal_anims():
    def petals(o): return {'pU':(-o,0,0),'pL':(o*.55,0,o*.85),'pR':(o*.55,0,-o*.85)}
    def idle(t): return {'chest':(3*S(t),0,3*S(t)),'neck':(6*S(t),0,9*S(t+.2)),'head':(4*S(2*t),8*S(t),0),'tail1':(0,0,8*S(t)),'tail2':(0,0,12*S(t-.2)),**petals(8+8*S(2*t))}
    def crawl(a): return lambda t:{'root':(0,0,0,0,0,.05*max(0,S(t))),'body':(-7*S(t)*a,0,0),'chest':(-14*S(t+.1)*a,0,5*S(t)),'neck':(12*S(t)*a,0,0),'tail1':(13*S(t)*a,0,6*S(t)),'tail2':(18*S(t-.15)*a,0,9*S(t)),'aL':(-38*C(t)*a,16*max(0,S(t)),0),'aR':(-38*C(t+.12)*a,-16*max(0,S(t)),0),**petals(14+10*S(2*t))}
    def attack(t):
        w=bump(t,0,.45); h=ramp(t,.35,.5)-ramp(t,.65,.95); return {'body':(-8*w,0,0,0,.12*w-.45*h,.05*h),'chest':(-26*w-8*h,0,0),'neck':(-18*w+22*h,0,0),'head':(-10*w+10*h,0,0),'tail1':(10*w,0,0),'aL':(-30*w+30*h,0,0),'aR':(-30*w+30*h,0,0),**petals(26*w+48*h)}
    def roar(t): u=bump(t,0,1)**.6; return {'chest':(-24*u,0,0),'neck':(-14*u,0,5*S(5*t)*u),'head':(0,10*S(6*t)*u,0),**petals(56*u)}
    def die(t): u=ramp(t,.05,.7); return {'body':(0,70*u,0,0,0,-.1*u),'chest':(12*u,0,8*u),'neck':(22*u,0,18*u),'head':(10*u,0,0),'tail2':(0,0,-20*u),'aL':(0,-26*u,0),**petals(34*u)}
    return {'idle':(2.8,idle),'walk':(1.2,crawl(.7)),'run':(.7,crawl(1.1)),'attack':(.9,attack),'roar':(1.6,roar),'die':(1.3,die)}
if __name__=='__main__':
    w=sys.argv[1:]
    if 'polar_bear' in w: build('polar_bear',bear_prims(False),bear_bones(),bear_extras(False),bear_color,None,lambda X:streak(X,.013),.011,5200,1024,bear_anims(False))
    if 'zombie_bear' in w: build('zombie_bear',bear_prims(True),bear_bones(),bear_extras(True),zbear_color,zbear_glow,zdisp,.011,5400,1024,bear_anims(True))
    if 'mammoth' in w: B,L,E=mam(); build('mammoth',L,B,E,mam_color,None,lambda X:-.035*fbm(X,(9,9,1.4),3),.022,7000,1024,mam_anims(),.14)
    if 'zombie_seal' in w: B,L,E=seal(); build('zombie_seal',L,B,E,seal_color,seal_glow,lambda X:-.008*fbm(X,(11,11,11),3),.010,4600,1024,seal_anims())
