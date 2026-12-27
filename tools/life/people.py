# Builds the station crew from Microsoft Rocketbox avatars (MIT): one texture, about 24 bones, 5k triangles each.
import bpy, sys, os, re, math
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from PIL import Image
RB='/home/claude/microsoft/microsoft-rocketbox/Assets'
OUT='/home/claude/art/out'
P=[('anchalee','Professions/Medical_Female_02'),('mai','Professions/Medical_Female_03'),('nida','Adults/Female_Adult_07'),
   ('dech','Professions/Construction_Male_03'),('somchai','Professions/Medical_Male_03'),('win','Adults/Male_Adult_17'),
   ('kanya','Adults/Female_Adult_05'),('praew','Adults/Female_Adult_14'),('boon','Professions/Gardener_Male_01'),('korn','Adults/Male_Adult_02')]
KEEP=['Pelvis','Spine','Spine1','Spine2','Neck','Head','MJaw','REyeBlinkTop','LEyeBlinkTop']+[s+' '+b for s in 'LR' for b in ('Clavicle','UpperArm','Forearm','Hand','Finger0','Finger1','Thigh','Calf','Foot','Toe0')]
KEEP=['Bip01 '+k for k in KEEP]
def reset(): bpy.ops.wm.read_factory_settings(use_empty=True); bpy.context.scene.render.fps=30
def imp(f):
    before=set(bpy.data.objects); bpy.ops.wm.fbx_import(filepath=f)
    return [o for o in bpy.data.objects if o not in before]
def avatar(path):
    n=path.split('/')[-1]
    obs=imp(f'{RB}/Avatars/{path}/Export/{n}.fbx')
    arm=[o for o in obs if o.type=='ARMATURE'][0]; me=[o for o in obs if o.type=='MESH'][0]
    arm.animation_data_clear()
    for pb in arm.pose.bones: pb.matrix_basis=Matrix()
    for o in (arm,me):
        o.select_set(True)
    # bake every transform into the data
    mw=me.matrix_world.copy(); aw=arm.matrix_world.copy()
    me.parent=None; me.matrix_world=mw
    bpy.ops.object.select_all(action='DESELECT'); me.select_set(True); bpy.context.view_layer.objects.active=me
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    bpy.ops.object.select_all(action='DESELECT'); arm.select_set(True); bpy.context.view_layer.objects.active=arm
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    return arm,me
def slim_bones(arm,me):
    # weights of dropped bones move to the nearest kept ancestor
    names={b.name for b in arm.data.bones}; keep=[k for k in KEEP if k in names]
    vg=me.vertex_groups
    for b in arm.data.bones:
        if b.name in keep: continue
        a=b.parent
        while a and a.name not in keep: a=a.parent
        tgt=a.name if a else 'Bip01 Pelvis'
        if b.name in vg:
            src=vg[b.name].index
            if tgt not in vg: vg.new(name=tgt)
            for v in me.data.vertices:
                for g in v.groups:
                    if g.group==src: vg[tgt].add([v.index],g.weight,'ADD')
            vg.remove(vg[b.name])
    bpy.context.view_layer.objects.active=arm; bpy.ops.object.mode_set(mode='EDIT')
    for b in list(arm.data.edit_bones):
        if b.name not in keep: arm.data.edit_bones.remove(b)
    bpy.ops.object.mode_set(mode='OBJECT')
def make(name,path):
    reset(); arm,me=avatar(path)
    d=f'{RB}/Avatars/{path}/Textures/'; files=[f for f in os.listdir(d) if 'color' in f]
    def tex(key): 
        f=[x for x in files if key in x]; return Image.open(d+f[0]) if f else None
    W=H=1024
    atlas=Image.new('RGBA',(W,H),(90,90,90,255))
    # regions in pixels: x,y,w,h
    reg={'body':(0,0,1024,512),'head':(0,512,600,512),'opacity':(600,512,424,300),'helmet':(600,512,300,300),'tools':(600,812,212,212),'stetoskop':(812,812,212,212)}
    me.data.uv_layers.active=me.data.uv_layers[0]; uv=me.data.uv_layers[0].data
    cut=[]
    slots=[m.name for m in me.data.materials]
    for i,m in enumerate(slots):
        key=re.sub(r'\.\d+$','',m).split('_',1)[1]
        k=[r for r in reg if r in key][0]; im=tex(k)
        x,y,w,h=reg[k]
        if im: atlas.paste(im.convert('RGBA').resize((w,h),Image.LANCZOS),(x,y))
        for p in me.data.polygons:
            if p.material_index!=i: continue
            for li in p.loop_indices:
                u,v=uv[li].uv; u=min(max(u if 0<=u<=1 else u%1,0.003),0.997); v=min(max(v if 0<=v<=1 else v%1,0.003),0.997)
                uv[li].uv=((x+u*w)/W, 1-(y+(1-v)*h)/H)
        if k=='opacity': cut.append(i)
    a=np.array(atlas); 
    if not cut: a[...,3]=255
    png=f'{OUT}/{name}_tex.png'; Image.fromarray(a).save(png)
    # two materials: solid, and cut-out for hair
    body=[i for i,m in enumerate(slots) if any(k in m for k in ('body','tools','stetoskop'))]
    idx=np.array([2 if p.material_index in body else (1 if p.material_index in cut else 0) for p in me.data.polygons],dtype=np.int32)
    me.data.materials.clear()
    img=bpy.data.images.load(png)
    for nm in ['skin','hair','clothes']:
        mt=bpy.data.materials.new(nm); mt.use_nodes=True; nt=mt.node_tree; bs=[n for n in nt.nodes if n.type=='BSDF_PRINCIPLED'][0]
        t=nt.nodes.new('ShaderNodeTexImage'); t.image=img; nt.links.new(t.outputs[0],bs.inputs['Base Color']); bs.inputs['Roughness'].default_value=0.78
        me.data.materials.append(mt)
    me.data.polygons.foreach_set('material_index',idx)
    slim_bones(arm,me)
    tris=sum(len(p.vertices)-2 for p in me.data.polygons)
    mod=me.modifiers.new('d','DECIMATE'); mod.ratio=min(1.0,5200/tris); mod.use_collapse_triangulate=True
    bpy.context.view_layer.objects.active=me
    while me.modifiers[0]!=mod: bpy.ops.object.modifier_move_up(modifier=mod.name)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.ops.object.shade_smooth()
    if not any(m.type=='ARMATURE' for m in me.modifiers):
        m=me.modifiers.new('a','ARMATURE'); m.object=arm
    for m in me.modifiers:
        if m.type=='ARMATURE': m.object=arm
    me.parent=arm; arm.name='Rig'
    # clothes apart from the head, so that they can be changed for the expedition suit
    import bmesh
    bd=me.copy(); bd.data=me.data.copy(); bpy.context.collection.objects.link(bd); me.name='Head'; bd.name='Body'
    for o,drop in ((me,[2]),(bd,[0,1])):
        bm=bmesh.new(); bm.from_mesh(o.data); bmesh.ops.delete(bm,geom=[f for f in bm.faces if f.material_index in drop],context='FACES'); bm.to_mesh(o.data); bm.free()
        for i in reversed(range(3)):
            if not any(p.material_index==i for p in o.data.polygons): o.data.materials.pop(index=i)
    export(f'{OUT}/{name}.glb',False)
    print('MADE',name,tris,len(arm.data.bones),'height',max(v.co.z for v in me.data.vertices), 'cut',cut)
def export(f,anim):
    bpy.ops.export_scene.gltf(filepath=f,export_format='GLB',export_animations=anim,export_image_format='NONE' if True else 'AUTO',export_yup=True,export_def_bones=False,export_optimize_animation_size=True,
      **({'export_animation_mode':'ACTIONS','export_force_sampling':False} if anim else {}))
ANIMS={'idle':('static','{g}_idle_neutral_01',3,240),'talk':('static','{g}_gestic_talk_neutral_02',3,300),'sit':('static','{g}_sit_chair_idle_neutral_01',4,300),
 'work':('static','{g}_work_table',3,240),'crouch':('static','{g}_crouch_idle',4,160),'walk':('xy','{g}_walk_neutral',1,0),'run':('xy','{g}_run_neutral',1,0)}
def anims(g,base):
    reset(); arm,me=avatar(base); slim_bones(arm,me); bpy.data.objects.remove(me); arm.name='Rig'
    arm.animation_data_create()
    bones=[b.name for b in arm.data.bones]
    order=sorted(bones,key=lambda n: len(arm.data.bones[n].parent_recursive))
    skip={'Bip01 MJaw','Bip01 REyeBlinkTop','Bip01 LEyeBlinkTop'}
    sc=bpy.context.scene
    for an,(kind,fn,step,lim) in ANIMS.items():
        obs=imp(f'{RB}/Animations/all_animations_max_motextr_{kind}/{fn.format(g=g)}.max.fbx'); src=[o for o in obs if o.type=='ARMATURE'][0]
        acts=src.animation_data.action; f0,f1=[int(x) for x in acts.frame_range]
        if lim: f1=min(f1,f0+lim)
        act=bpy.data.actions.new(an); arm.animation_data.action=act
        sw0=None; travel=0
        prev={}
        for f in range(f0,f1+1,step):
            sc.frame_set(f)
            W={b:(src.matrix_world@src.pose.bones[b].matrix) for b in bones}
            if f==f0: s0=W['Bip01 Pelvis'].translation.copy()
            t=(f-f0)+1
            M={}
            for b in order:
                db=arm.data.bones[b]; pb=arm.pose.bones[b]; pb.rotation_mode='QUATERNION'
                rest=db.matrix_local if not db.parent else db.parent.matrix_local.inverted()@db.matrix_local
                if db.parent: rel=(W[db.parent.name].inverted()@W[b]).to_quaternion()
                else: rel=W[b].to_quaternion()
                q=(rest.to_quaternion().inverted()@rel).normalized()
                if b in prev and prev[b].dot(q)<0: q=-q
                prev[b]=q
                if b in skip: continue
                pb.rotation_quaternion=q; pb.keyframe_insert('rotation_quaternion',frame=t)
                if not db.parent:
                    p=W[b].translation.copy()
                    if kind=='xy': p.x=0; p.y=0
                    d=rest.inverted()@p; pb.location=d; pb.keyframe_insert('location',frame=t)
        sc.frame_set(f0); a=src.matrix_world@src.pose.bones['Bip01 Pelvis'].matrix; sc.frame_set(f1); b2=src.matrix_world@src.pose.bones['Bip01 Pelvis'].matrix
        print('ANIM',g,an,f0,f1,'travel',(b2.translation-a.translation)[:], 'pelvis z',a.translation.z)
        for o in obs: bpy.data.objects.remove(o)
        act.use_fake_user=True
    for a in list(bpy.data.actions):
        if a.name not in ANIMS: bpy.data.actions.remove(a)
    # one NLA strip per action, so the exporter writes them all
    arm.animation_data.action=None
    for a in bpy.data.actions:
        tr=arm.animation_data.nla_tracks.new(); tr.name=a.name; st=tr.strips.new(a.name,1,a)
    export(f'{OUT}/people_{g}_anims.glb',True)
if __name__=='__main__':
    for n,p in P: make(n,p)
    if 'anims' in sys.argv: anims('f',P[0][1]); anims('m',P[4][1])
