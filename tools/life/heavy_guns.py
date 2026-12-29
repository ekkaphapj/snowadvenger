"""Three heavier weapons, modelled from scratch: the .50 rifle, the 40 mm launcher and the light machine gun.
Writes <src>/weapons/<id>/<id>.glb with moving parts (hands.py puts the arms on them) and one shared picture gun_heavy_*.
    python3 tools/life/heavy_guns.py <source assets dir> <life dir> [--view]"""
import bpy, math, sys, os, numpy as np
from mathutils import Vector
from PIL import Image
from scipy.ndimage import gaussian_filter
SRC,LIFE=sys.argv[1],sys.argv[2]; VIEW='--view' in sys.argv
# ---------------------------------------------------------------- picture: 4 x 2 cells
CELL=[('poly',(.050,.052,.056),.78,0),('gun',(.085,.090,.098),.44,.9),('steel',(.30,.31,.33),.30,1),('olive',(.135,.145,.095),.62,.15),('tan',(.31,.245,.155),.62,.1),('worn',(.40,.40,.41),.36,1),('rubber',(.028,.028,.030),.92,0),('mark',(.62,.20,.03),.55,.1)]
IX={c[0]:i for i,c in enumerate(CELL)}; g=np.random.default_rng(4); S=512; col=np.zeros((S,S,3)); orm=np.ones((S,S,3)); h=np.zeros((S,S))
for i,(n,c,r,m) in enumerate(CELL):
    x,y=(i%4)*128,(i//4)*256; a=gaussian_filter(g.standard_normal((256,128)),1.2)*2; b=gaussian_filter(g.standard_normal((256,128)),(1,14))*5; s=np.zeros((256,128))
    for k in range(16): p=g.uniform((0,0),(256,128)); an=g.uniform(0,6.28); L=g.uniform(6,34); t=np.linspace(0,1,60); q=(p+np.outer(t,(math.sin(an),math.cos(an)))*L).astype(int)%[256,128]; s[q[:,0],q[:,1]]=1
    s=gaussian_filter(s,.5); big=gaussian_filter(g.standard_normal((256,128)),18)*30
    f=1+.10*a+.06*b+.10*big; col[y:y+256,x:x+128]=np.array(c)*f[...,None]+s[...,None]*(.16 if n!='rubber' else .02); orm[y:y+256,x:x+128,1]=np.clip(r+.06*a+.05*big-.2*s,.1,1); orm[y:y+256,x:x+128,2]=m; h[y:y+256,x:x+128]=a*(.5 if n in('poly','rubber') else .12)-s*.5
enc=lambda c: np.where(c<=.0031308,c*12.92,1.055*np.clip(c,1e-6,1)**(1/2.4)-.055)
col*=.42
gy,gx=np.gradient(gaussian_filter(h,.6)); N=np.dstack([-gx*.9,gy*.9,np.ones_like(h)]); N/=np.linalg.norm(N,axis=2,keepdims=True)
for n,a in (('col',enc(np.clip(col,0,1))),('orm',orm),('nor',N*.5+.5)): Image.fromarray((np.clip(a,0,1)*255).astype(np.uint8)).save(f'{LIFE}/gun_heavy_{n}.webp',quality=88,method=6)
# ---------------------------------------------------------------- parts
parts=[]
def fin(c,bev):
    o=bpy.context.object; bpy.ops.object.transform_apply(location=True,rotation=True,scale=True); n0=None
    if bev:
        m=o.modifiers.new('b','BEVEL'); m.width=bev; m.segments=1; m.limit_method='ANGLE'; m.angle_limit=math.radians(40); m.material=1
        a,b=bpy.data.materials.new('a'),bpy.data.materials.new('b'); o.data.materials.append(a); o.data.materials.append(b); bpy.ops.object.modifier_apply(modifier='b')
    me=o.data; uv=me.uv_layers.active or me.uv_layers.new(name='UVMap'); v=np.array([x.co[:] for x in me.vertices]); lo=v.min(0); sz=np.maximum(v.max(0)-lo,1e-4); seed=g.uniform(0,.35,2)
    for p in me.polygons:
        worn=bev and p.material_index==1 and c in('gun','steel','olive','tan'); k=IX['worn' if worn else c]; ax=int(np.argmax(np.abs(np.array(p.normal)))); i,j=[(1,2),(1,0),(0,2)][ax] if ax!=1 else (0,2)
        for l in p.loop_indices: q=v[me.loops[l].vertex_index]; a=(q[i]-lo[i])/sz[i]; b=(q[j]-lo[j])/sz[j]; w=min(1,sz[i]/.35)*.60+.05; t=min(1,sz[j]/.12)*.55+.05; uv.data[l].uv=((k%4+.04+.9*(seed[0]*(1-w)+b*t))/4,1-((k//4)+.04+.9*(seed[1]*(1-w)+a*w))/2)
    me.materials.clear(); parts.append(o); return o
def box(c,s,p,rx=0,ry=0,bev=.0022): bpy.ops.mesh.primitive_cube_add(size=1,location=p,rotation=(math.radians(rx),math.radians(ry),0)); bpy.context.object.scale=s; return fin(c,bev)
def cyl(c,r,l,p,n=16,ax='y',r2=None,bev=0): bpy.ops.mesh.primitive_cone_add(vertices=n,radius1=r,radius2=r if r2 is None else r2,depth=l,location=p,rotation={'y':(-math.pi/2,0,0),'x':(0,math.pi/2,0),'z':(0,0,0)}[ax]); return fin(c,bev)
obs=[]
def done(name):
    global parts
    bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in parts]; bpy.context.view_layer.objects.active=parts[0]; bpy.ops.object.join(); o=bpy.context.object; o.name=name; o.data.name=name; bpy.ops.object.shade_smooth_by_angle(angle=math.radians(35)); [bpy.ops.object.modifier_apply(modifier=m.name) for m in list(o.modifiers)]
    m=bpy.data.materials.get('Weapon') or bpy.data.materials.new('Weapon'); o.data.materials.append(m); obs.append(o); parts=[]
def grip(c='poly'): box(c,(.032,.044,.105),(0,-.018,-.012),-20,0,.006); box(c,(.034,.012,.09),(0,-.044,-.006),-20,0,.003); [box('rubber',(.0335,.03,.004),(0,-.018-k*.0055,.018-k*.015),-20) for k in range(5)]; box('gun',(.010,.058,.004),(0,.040,.004)); box('gun',(.010,.004,.034),(0,.068,.020),8)
def trigger(): box('steel',(.006,.006,.026),(0,.034,.026),-14); done('Trigger')
def rail(y0,y1,z,c='gun'): box(c,(.021,y1-y0,.007),(0,(y0+y1)/2,z)); [box(c,(.024,.006,.0055),(0,y,z+.005),bev=.0008) for y in np.arange(y0+.008,y1-.004,.0125)]
def bipod(y,z,l): 
    box('gun',(.036,.030,.022),(0,y,z))
    for s in(-1,1): cyl('gun',.0065,l,(s*.021,y+l*.48,z-.008),10); cyl('rubber',.0085,.030,(s*.021,y+l*.96,z-.008),10); cyl('steel',.0042,l*.5,(s*.021,y+l*.8,z-.008),8)
def save(i,**k):
    bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in obs]; bpy.ops.object.duplicate(); bpy.context.view_layer.objects.active=bpy.context.selected_objects[0]; bpy.ops.object.join(); w=bpy.context.object; w.name='World'; w.data.name='World'
    if VIEW: w.hide_render=True; view(i); w.hide_render=False
    d=f'{SRC}/weapons/{i}'; os.makedirs(d,exist_ok=True); bpy.ops.object.select_all(action='SELECT'); bpy.ops.export_scene.gltf(filepath=f'{d}/{i}.glb',export_format='GLB',export_image_format='NONE',export_animations=False,use_selection=True,export_materials='PLACEHOLDER'); print(i,{o.name:len(o.data.polygons) for o in obs}); obs.clear()
def view(i):
    sc=bpy.context.scene; sc.render.engine='CYCLES'; sc.cycles.samples=20; sc.cycles.use_denoising=False; sc.render.resolution_x=1100; sc.render.resolution_y=420; w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(.6,.65,.75,1)
    m=bpy.data.materials['Weapon']; m.use_nodes=True; nt=m.node_tree; p=[x for x in nt.nodes if x.type=='BSDF_PRINCIPLED'][0]; t=nt.nodes.new('ShaderNodeTexImage'); t.image=bpy.data.images.load(f'{LIFE}/gun_heavy_col.webp'); nt.links.new(t.outputs[0],p.inputs['Base Color']); p.inputs['Metallic'].default_value=.5; p.inputs['Roughness'].default_value=.45
    s=bpy.data.lights.new('s','SUN'); s.energy=3; so=bpy.data.objects.new('s',s); so.rotation_euler=(.7,.6,0); sc.collection.objects.link(so); c=bpy.data.cameras.new('c'); c.angle=.62; co=bpy.data.objects.new('c',c); co.location=(1.35,.95,.42); co.rotation_euler=(Vector((0,.22,.03))-co.location).to_track_quat('-Z','Y').to_euler(); sc.collection.objects.link(co); sc.camera=co; sc.render.filepath=f'/home/claude/art/hor/{i}.png'; bpy.ops.render.render(write_still=True); bpy.data.objects.remove(co); bpy.data.objects.remove(so)
new=lambda: bpy.ops.wm.read_factory_settings(use_empty=True)
B=.088   # the bore, above the grip
# ---------------------------------------------------------------- .50 rifle
new(); grip(); box('tan',(.046,.40,.060),(0,.10,B-.012),0,0,.005); box('gun',(.040,.38,.030),(0,.10,B+.028),0,0,.004); box('tan',(.044,.34,.052),(0,.44,B-.016),0,0,.006)
for k in range(6): box('poly',(.046,.026,.009),(0,.32+k*.047,B-.004))
cyl('gun',.0165,.30,(0,.70,B),20); cyl('gun',.0145,.40,(0,.98,B),20,r2=.0125)
for k in range(7): cyl('poly',.0172,.007,(0,.60+k*.036,B),20)
box('steel',(.052,.050,.032),(0,1.20,B),0,0,.005); box('steel',(.050,.034,.030),(0,1.247,B),0,0,.005); [box('poly',(.054,.007,.020),(0,1.185+k*.016,B)) for k in range(4)]
rail(-.06,.30,B+.047); cyl('poly',.0185,.24,(0,.09,B+.092),24); cyl('poly',.030,.085,(0,.245,B+.092),28,r2=.033,bev=.002); cyl('poly',.0245,.075,(0,-.055,B+.092),28,bev=.002); cyl('mark',.0335,.005,(0,.286,B+.092),28); cyl('gun',.012,.050,(0,.10,B+.115),16,'z'); cyl('gun',.012,.050,(.028,.10,B+.092),16,'x')
for y in(.0,.18): box('gun',(.030,.022,.042),(0,y,B+.066)); 
box('tan',(.032,.22,.034),(0,-.17,B-.002),0,0,.004); box('tan',(.030,.18,.022),(0,-.19,B-.075),12,0,.004); box('tan',(.040,.036,.150),(0,-.295,B-.050),0,0,.006); box('rubber',(.042,.022,.155),(0,-.322,B-.050),0,0,.006); box('poly',(.040,.15,.022),(0,-.17,B+.022),0,0,.006); bipod(.56,B-.052,.21); done('Body')
trigger(); box('steel',(.030,.10,.022),(.012,.13,B+.012)); cyl('steel',.006,.036,(.040,.10,B+.012),12,'x'); cyl('gun',.010,.018,(.060,.10,B+.012),14,'x'); done('Slide'); box('gun',(.036,.100,.125),(0,.130,B-.095),5,0,.004); [box('poly',(.038,.086,.005),(0,.131+k*.002,B-.065-k*.024),5) for k in range(4)]; done('Magazine'); save('fifty')
# ---------------------------------------------------------------- 40 mm launcher with a drum
new(); grip(); box('olive',(.044,.17,.050),(0,.02,B-.020),0,0,.005); box('gun',(.026,.36,.018),(0,.15,B+.062),0,0,.004); box('gun',(.026,.020,.10),(0,-.03,B+.020)); box('gun',(.030,.024,.115),(0,.275,B+.010),0,0,.004); cyl('gun',.0265,.27,(0,.42,B-.012),28); cyl('poly',.0295,.030,(0,.545,B-.012),28,bev=.002); cyl('rubber',.0215,.006,(0,.5605,B-.012),28)
for k in range(5): cyl('poly',.0315,.022,(0,.335+k*.034,B-.012),28,bev=.002)
cyl('steel',.007,.24,(0,.14,B-.012),12); rail(.0,.30,B+.074); box('poly',(.040,.060,.012),(0,.10,B+.088)); [box('poly',(.005,.058,.044),(s*.020,.10,B+.108)) for s in(-1,1)]; box('poly',(.044,.058,.005),(0,.10,B+.131)); box('mark',(.006,.004,.004),(0,.072,B+.096))
box('gun',(.022,.20,.020),(0,-.15,B-.010)); box('poly',(.036,.060,.120),(0,-.250,B-.040),0,0,.008); box('rubber',(.038,.020,.125),(0,-.285,B-.040),0,0,.006); box('poly',(.030,.10,.026),(0,-.18,B-.034),0,0,.006); done('Body'); trigger()
cyl('olive',.062,.115,(0,.165,B-.012),30,bev=.004); cyl('gun',.064,.010,(0,.112,B-.012),30); cyl('gun',.064,.010,(0,.218,B-.012),30)
for k in range(6): a=k*math.pi/3+.5236; cyl('poly',.0205,.003,(.0385*math.cos(a),.2235,B-.012+.0385*math.sin(a)),18); cyl('mark',.012,.006,(.0385*math.cos(a),.2225,B-.012+.0385*math.sin(a)),14); a+=.5236; box('gun',(.012,.085,.012),(.060*math.cos(a),.165,B-.012+.060*math.sin(a)),0,-math.degrees(a),.002)
done('Magazine'); save('launcher')
# ---------------------------------------------------------------- light machine gun
new(); grip(); box('gun',(.048,.33,.064),(0,.10,B-.014),0,0,.005); box('olive',(.052,.25,.028),(0,.09,B+.030),0,0,.006); box('olive',(.052,.23,.056),(0,.375,B-.012),0,0,.008)
for k in range(5): box('poly',(.054,.012,.026),(0,.295+k*.038,B-.006))
cyl('gun',.0125,.44,(0,.68,B+.006),18); cyl('steel',.0085,.30,(0,.60,B-.026),14); box('gun',(.024,.030,.048),(0,.755,B-.008)); cyl('poly',.0165,.070,(0,.905,B+.006),18,bev=.002); [box('steel',(.036,.006,.008),(0,.885+k*.014,B+.006)) for k in range(4)]; box('gun',(.006,.014,.040),(0,.80,B+.040)); box('gun',(.022,.020,.012),(0,.80,B+.018))
rail(-.03,.20,B+.048); box('gun',(.012,.016,.050),(-.030,.265,B+.050),0,-14); cyl('poly',.0125,.115,(-.036,.300,B+.082),14,bev=.002); box('gun',(.026,.014,.020),(0,-.015,B+.062)); 
box('poly',(.040,.20,.050),(0,-.155,B-.014),4,0,.008); box('poly',(.042,.050,.130),(0,-.262,B-.040),0,0,.008); box('rubber',(.044,.020,.135),(0,-.292,B-.040),0,0,.006); bipod(.545,B-.050,.20); done('Body'); trigger()
box('steel',(.012,.055,.012),(.030,.14,B+.004)); cyl('gun',.007,.028,(.044,.120,B+.004),12,'x'); done('Slide')
box('olive',(.078,.105,.095),(-.018,.140,B-.098),0,0,.006); box('gun',(.080,.030,.012),(-.018,.140,B-.050)); box('poly',(.082,.107,.014),(-.018,.140,B-.140)); box('mark',(.040,.003,.012),(-.018,.194,B-.100))
for k in range(6): a=k/5; cyl('mark',.0048,.052,(-.052+.026*a,.140,B-.045+.040*a),8); cyl('steel',.0054,.020,(-.052+.026*a,.118,B-.045+.040*a),8)
done('Magazine'); save('hmg')
