# Splits the people into head and clothes, and builds the expedition suit and the player's hairstyles.
import sys; sys.path.insert(0,'/home/claude/art')
import people as P
from people import *
import heads, cv2
def parts_mesh(me,arm,groups):
    # groups: {name:[material indices]} -> separate objects
    res={}
    for nm,idx in groups.items():
        o=me.copy(); o.data=me.data.copy(); o.name=nm; bpy.context.collection.objects.link(o)
        import bmesh; bm=bmesh.new(); bm.from_mesh(o.data)
        bmesh.ops.delete(bm,geom=[f for f in bm.faces if f.material_index not in idx],context='FACES'); bm.to_mesh(o.data); bm.free(); res[nm]=o
    bpy.data.objects.remove(me); return res
def finish(o,arm,tris):
    n=sum(len(p.vertices)-2 for p in o.data.polygons)
    m=o.modifiers.new('d','DECIMATE'); m.ratio=min(1.0,tris/max(n,1)); m.use_collapse_triangulate=True
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o
    while o.modifiers[0]!=m: bpy.ops.object.modifier_move_up(modifier=m.name)
    bpy.ops.object.modifier_apply(modifier=m.name); bpy.ops.object.shade_smooth()
    for q in list(o.modifiers):
        if q.type=='ARMATURE': o.modifiers.remove(q)
    q=o.modifiers.new('a','ARMATURE'); q.object=arm; o.parent=arm
def mats(o,names,assign):
    idx=np.array([assign[p.material_index] for p in o.data.polygons],dtype=np.int32); o.data.materials.clear()
    for n in names: o.data.materials.append(bpy.data.materials.new(n))
    if len(idx): o.data.polygons.foreach_set('material_index',idx)
def wrapuv(o):
    uv=o.data.uv_layers[0].data
    for l in uv: 
        u,v=l.uv; l.uv=(u if 0<=u<=1 else u%1, v if 0<=v<=1 else v%1)
def uvmap(o,N): # position and normal of the surface under every texel
    me=o.data; pos=np.zeros((N,N,3),np.float32); nor=pos.copy(); hit=np.zeros((N,N),np.uint8); uv=me.uv_layers[0].data; me.calc_loop_triangles()
    for t in me.loop_triangles:
        q=np.array([(uv[l].uv[0]*N,(1-uv[l].uv[1])*N) for l in t.loops]); p=np.array([me.vertices[v].co for v in t.vertices]); n=np.array([me.vertices[v].normal for v in t.vertices])
        x0,y0=np.floor(q.min(0)).astype(int)-1; x1,y1=np.ceil(q.max(0)).astype(int)+1; x0=max(x0,0);y0=max(y0,0);x1=min(x1,N-1);y1=min(y1,N-1)
        if x1<=x0 or y1<=y0: continue
        X,Y=np.meshgrid(np.arange(x0,x1+1)+.5,np.arange(y0,y1+1)+.5); d=(q[1,0]-q[0,0])*(q[2,1]-q[0,1])-(q[2,0]-q[0,0])*(q[1,1]-q[0,1])
        if abs(d)<1e-6: continue
        b=((X-q[0,0])*(q[2,1]-q[0,1])-(q[2,0]-q[0,0])*(Y-q[0,1]))/d; c=((q[1,0]-q[0,0])*(Y-q[0,1])-(X-q[0,0])*(q[1,1]-q[0,1]))/d; a=1-b-c; k=(a>-.12)&(b>-.12)&(c>-.12)
        W=np.stack([a,b,c],-1)
        pos[y0:y1+1,x0:x1+1][k]=(W@p)[k]; nor[y0:y1+1,x0:x1+1][k]=(W@n)[k]; hit[y0:y1+1,x0:x1+1][k]=1
    return pos,nor,hit
SUIT={'m':'Professions/Medical_Male_02','f':'Professions/Medical_Female_03'}
def suit(g):
    reset(); arm,me=avatar(SUIT[g]); slots=[m.name for m in me.data.materials]; bi=[i for i,m in enumerate(slots) if 'body' in m]
    wrapuv(me); slim_bones(arm,me); o=parts_mesh(me,arm,{'Suit':bi})['Suit']
    if g=='m': suit_tex(o,arm)
    # a little more padding than a plain jacket
    vs=o.data.vertices; co=np.array([v.co for v in vs]); n=np.array([v.normal for v in vs]); hb=arm.data.bones
    hand=np.min([np.linalg.norm(co-np.array(hb[f'Bip01 {s} Hand'].head_local),axis=1) for s in 'LR'],0)
    puff=.013*np.clip((hand-.05)/.1,0,1)*np.clip((co[:,2]-.12)/.1,0,1); co+=n*puff[:,None]
    o.data.vertices.foreach_set('co',co.ravel()); o.data.update()
    mats(o,['suit'],{i:0 for i in range(9)}); finish(o,arm,3000); arm.name='Rig'; export(f'{OUT}/suit_{g}.glb',False); print('MADE suit',g)
def suit_tex(o,arm):
    N=1024; S=RB+'/Avatars/'+SUIT['m']+'/Textures/'
    rd=lambda f:cv2.resize(np.array(Image.open(S+f).convert('RGB')),(N,N),interpolation=cv2.INTER_AREA).astype(np.float32)/255
    im=rd('m154_body_color_blue.tga'); nr=rd('m154_body_normal.tga'); pos,nor,hit=uvmap(o,N)
    r,gg,b=im[...,0],im[...,1],im[...,2]; mx=im.max(2); sat=(mx-im.min(2))/(mx+1e-4)
    blue=(b>r*1.7)&(b>.16); white=(sat<.22)&(mx>.45); dark=~blue&~white&(mx<.3); skin=(r>b*1.12)&(mx>.35)
    # fold shading, whatever the original colour was
    L=np.where(blue,b/.80,np.where(white,mx/.86,np.where(skin,r/.90,.35+mx/.18*.5))); good=(blue|white|skin|dark)
    L=np.clip(L,.35,1.15); L=cv2.bilateralFilter(L.astype(np.float32),7,.2,5)
    # flatten lettering and badges: restore from the surroundings
    y,x=np.mgrid[0:N,0:N]/N*700; bad=np.zeros((N,N),np.uint8)
    for x0,y0,x1,y1 in [(275,195,425,240),(385,335,430,382),(580,362,616,402)]: bad[(x>x0)&(x<x1)&(y>y0)&(y<y1)]=1
    bl=cv2.inpaint((np.clip(L,0,1)*255).astype(np.uint8),bad,9,cv2.INPAINT_TELEA)/255.; L=np.where(bad>0,bl,L)
    nr=np.where(bad[...,None]>0,cv2.GaussianBlur(nr,(0,0),14),nr)
    B=lambda n:np.array(arm.data.bones['Bip01 '+n].head_local); z=pos[...,2]; fr=-nor[...,1]; ax=np.abs(pos[...,0])
    navy=np.zeros((N,N),bool)
    arm_d=np.full((N,N),9.); 
    for s in 'LR':
        a,e,h=B(s+' UpperArm'),B(s+' Forearm'),B(s+' Hand'); sx=np.sign(a[0]); d=h-a; ln=np.linalg.norm(d); d/=ln
        t=((pos-a)@d)/ln; off=np.linalg.norm((pos-a)-((pos-a)@d)[...,None]*d,axis=2); on=(t>-.12)&(t<1.0)&(off<.16)&(pos[...,0]*sx>abs(a[0])*.72)
        out=np.array([sx*.75,0.25,.75]); out-=d*(out@d); out/=np.linalg.norm(out); side=nor@out
        navy|=on&(side>.22+.25*np.clip(t-.55,0,1))&(t<.83)          # shoulder and the outside of the sleeve
        arm_d=np.where(on,t,arm_d)
        k=B(s+' Calf'); near=(pos[...,0]*sx>0)
        navy|=near&(z<k[2]+.17)&(z>k[2]-.20)&(fr>.12)&(arm_d>5)       # knee panels
        navy|=near&(z<.30)&(z>.05)&(pos[...,0]*sx<k[0]*sx)&(np.abs(fr)<.75)&(arm_d>5)
    torso=(arm_d>5); sh=B('L UpperArm')[2]
    navy|=torso&(z>sh+.045)&(z<sh+.3)&(ax>.07)&(fr<.75)&(z>.9)      # yoke
    side=torso&(z>1.0)&(z<sh-.12)&(np.abs(nor[...,0])>.86); navy|=side
    glove=skin; boots=(z<.13)&~blue&~white
    refl=np.zeros((N,N),bool); cz=sh-.115
    refl|=torso&(np.abs(z-cz)<.011)&(fr>.25)&(ax<.155)&(ax>.035); refl|=torso&(np.abs(z-cz)<.013)&(fr<-.25)&(ax<.16)
    for s in 'LR': refl|=(np.abs(arm_d-.80)<.012)
    zipz=torso&(ax<.006)&(fr>.3)&(z>.80); flap=torso&(ax>.008)&(ax<.010)&(fr>.3)&(z>.85)
    waist=torso&(ax<.25)&(np.abs(z-(B('Spine')[2]+.03))<.006)
    cuff=(arm_d>.90)&(arm_d<.985)&~glove
    collar=(z>B('Neck')[2]-.005)&(ax<.13)&torso; lining=collar&(((pos-np.array([0,B('Neck')[1],0]))*np.array([1,1,0])*nor).sum(2)<0)
    pocket=torso&(fr>.3)&(ax>.04)&(ax<.15)&((np.abs(z-(cz-.028))<.0025)|((np.abs(z-(cz-.15))<.0025)))|torso&(fr>.3)&((np.abs(ax-.04)<.0022)|(np.abs(ax-.15)<.0022))&(z<cz)&(z>cz-.15)
    # colours: grey = takes the chosen suit colour
    C=np.ones((N,N,3),np.float32); al=np.ones((N,N),np.float32)
    def put(m,c,k=1.0): 
        w=cv2.GaussianBlur(m.astype(np.float32),(0,0),.8)[...,None]*k; C[:]=C*(1-w)+np.array(c,np.float32)*w; al[:]=al*(1-w[...,0])
    put(navy,(.085,.10,.15)); put(cuff,(.085,.10,.15)); put(refl,(.80,.83,.86)); put(zipz,(.05,.05,.06)); put(flap,(.12,.10,.10),.5); put(waist,(.06,.06,.07)); put(pocket,(.10,.10,.12),.45)
    put(lining,(.62,.05,.09)); put(glove,(.07,.08,.10)); put(boots,(.075,.07,.07))
    noise=cv2.GaussianBlur(np.random.default_rng(3).normal(0,1,(N,N)).astype(np.float32),(0,0),1.0)*.05
    shade=np.where(navy|cuff|glove|boots,.55+L*.75,L)[...,None]; out=np.clip(C*shade*(1+noise[...,None]),0,1)
    cv2.imwrite(OUT+'/suit_col.png',(np.dstack([out[...,::-1],np.clip(.2+.8*al,0,1)])*255).astype(np.uint8)); cv2.imwrite(OUT+'/suit_nor.png',(nr[...,::-1]*255).astype(np.uint8))
    cv2.imwrite('/tmp/s.jpg',(np.where(al[...,None]>.5,out*np.array([1,.55,.07]),out)[...,::-1]*255).astype(np.uint8))
def hairstyle(g,i,p):
    reset(); arm,me=avatar(p); slots=[m.name for m in me.data.materials]; wrapuv(me); slim_bones(arm,me)
    hi=[k for k,m in enumerate(slots) if 'head' in m]; op=[k for k,m in enumerate(slots) if 'opacity' in m]
    o=parts_mesh(me,arm,{'Head':hi+op})['Head']; mats(o,['head','cards'] if op else ['head'],{k:(1 if k in op else 0) for k in range(9)})
    finish(o,arm,2300); arm.name='Rig'; export(f'{OUT}/head_{g}{i}.glb',False)
    if op:
        d=f'{RB}/Avatars/{p}/Textures/'; f=[x for x in os.listdir(d) if 'opacity_color' in x][0]; a=np.array(Image.open(d+f).convert('RGBA').resize((256,256),Image.LANCZOS)).astype(np.float32)
        q=a[...,3]>60; gr=a[...,:3].mean(2); gr=np.clip(gr/max(np.median(gr[q]),8)*100,0,235); Image.fromarray(np.dstack([gr,gr,gr,a[...,3]]).astype(np.uint8)).save(f'{OUT}/cards_{g}{i}.png')
    print('MADE head',g,i,'cards',bool(op))
if __name__=='__main__' and len(sys.argv)<2:
    for g in 'mf':
        suit(g)
        for i,p in enumerate(heads.STYLES[g]): hairstyle(g,i,p)
