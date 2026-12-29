"""The gun on the roof of the trucks: Base (fixed), Head (turns), Gun (tilts). Vertex colours; no textures.
    python3 tools/life/turret.py [--view]"""
import bpy, math, sys, os, numpy as np
from mathutils import Vector
OUT=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../assets/life/turret.glb')
PNT=(.145,.165,.165); DRK=(.022,.024,.028); STL=(.19,.20,.215); ORG=(.62,.17,.02); GLS=(.02,.10,.14); BRS=(.55,.33,.09)
bpy.ops.wm.read_factory_settings(use_empty=True); parts=[]
def fin(o,c,bev=0,rot=None):
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    if bev: m=o.modifiers.new('b','BEVEL'); m.width=bev; m.segments=2; m.limit_method='ANGLE'; bpy.ops.object.modifier_apply(modifier='b')
    a=o.data.color_attributes.new('Color','FLOAT_COLOR','POINT'); a.data.foreach_set('color',np.tile(np.array([*c,1],np.float32),len(o.data.vertices))); parts.append(o); return o
def box(c,s,p,r=(0,0,0),bev=.012):
    bpy.ops.mesh.primitive_cube_add(size=1,location=p,rotation=[math.radians(a) for a in r]); bpy.context.object.scale=s; return fin(bpy.context.object,c,bev)
def cyl(c,r,l,p,n=20,ax='y',r2=None,bev=0):
    bpy.ops.mesh.primitive_cone_add(vertices=n,radius1=r,radius2=r if r2 is None else r2,depth=l,location=p,rotation={'y':(-math.pi/2,0,0),'x':(0,math.pi/2,0),'z':(0,0,0)}[ax]); return fin(bpy.context.object,c,bev)
def done(name,at=(0,0,0)):
    global parts
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts: o.select_set(True)
    bpy.context.view_layer.objects.active=parts[0]; bpy.ops.object.join(); o=bpy.context.object; o.name=name; o.data.name=name
    for v in o.data.vertices: v.co-=Vector(at)
    o.location=at; bpy.ops.object.shade_smooth_by_angle(angle=math.radians(35))
    for m in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=m.name)
    m=bpy.data.materials.get('turret') or bpy.data.materials.new('turret'); m.use_nodes=True; nt=m.node_tree
    if not any(x.type=='VERTEX_COLOR' for x in nt.nodes): v=nt.nodes.new('ShaderNodeVertexColor'); v.layer_name='Color'; p=[x for x in nt.nodes if x.type=='BSDF_PRINCIPLED'][0]; nt.links.new(v.outputs[0],p.inputs['Base Color']); p.inputs['Metallic'].default_value=.55; p.inputs['Roughness'].default_value=.42
    o.data.materials.append(m); parts=[]; return o
# base
cyl(DRK,.86,.10,(0,0,.05),40,'z',bev=.02); cyl(PNT,.78,.30,(0,0,.22),40,'z',.70,bev=.02); cyl(STL,.72,.05,(0,0,.385),40,'z')
for k in range(12): a=k*math.pi/6; cyl(STL,.035,.05,(.81*math.cos(a),.81*math.sin(a),.115),6,'z')
box(ORG,(.30,.05,.07),(0,-.745,.22),(8,0,0)); base=done('Base')
# head
H=.41; cyl(PNT,.68,.13,(0,0,H+.065),40,'z',.64,bev=.02)
for s in (-1,1):
    box(PNT,(.10,.62,.62),(s*.36,-.02,H+.40),(0,0,0),.03); box(PNT,(.10,.36,.30),(s*.36,.30,H+.28),(38,0,0),.02); cyl(STL,.13,.16,(s*.40,0,H+.56),20,'x'); cyl(DRK,.07,.19,(s*.40,0,H+.56),16,'x')
    box(PNT,(.05,.95,.52),(s*.62,.02,H+.44),(0,s*-9,0),.02); box(DRK,(.03,.30,.05),(s*.655,.10,H+.60),(0,s*-9,0)); box(PNT,(.24,.05,.46),(s*.53,.50,H+.44),(-12,0,s*-24),.015)
box(PNT,(.42,.46,.40),(-.62-.24,-.12,H+.34),(0,0,0),.03); box(DRK,(.30,.02,.05),(-.86,.115,H+.44)); box(ORG,(.43,.05,.05),(-.86,-.12,H+.555)); box(DRK,(.20,.14,.16),(-.58,.06,H+.52),(0,20,0))
box(PNT,(.34,.40,.32),(.62+.20,-.16,H+.30),(0,0,0),.03); box(DRK,(.24,.02,.20),(.82,.045,H+.30))
for k in range(4): box(STL,(.26,.03,.025),(.82,.06,H+.23+k*.05))
box(DRK,(.54,.30,.34),(0,-.52,H+.24),(0,0,0),.03); cyl(DRK,.012,1.0,(.50,-.42,H+.95),6,'z'); head=done('Head',(0,0,H))
# gun: pivot at H+.56
G=H+.56; box(DRK,(.44,.92,.30),(0,-.06,G),(0,0,0),.03); box(PNT,(.48,.50,.20),(0,-.16,G+.14),(0,0,0),.03); box(STL,(.10,.30,.07),(-.13,.12,G+.18)); box(PNT,(.52,.05,.40),(0,.42,G+.02),(-14,0,0),.015)
cyl(DRK,.085,.55,(.10,.66,G-.01),24); cyl(STL,.060,1.75,(.10,1.45,G-.01),24,'y',.048); cyl(DRK,.078,.34,(.10,2.42,G-.01),24,bev=.01); 
for k in range(3): box(STL,(.19,.035,.10),(.10,2.32+.09*k,G-.01),(0,0,0),.006)
for x in (-.10,-.21):
    cyl(DRK,.044,.80,(x,.80,G+.045),16); cyl(STL,.020,1.30,(x,1.15,G+.045),14); cyl(DRK,.030,.16,(x,1.78,G+.045),12,'y',.036)
    for k in range(6): cyl(STL,.047,.018,(x,.50+.12*k,G+.045),16)
box(DRK,(.30,.06,.13),(-.155,1.16,G+.045),(0,0,0),.02)
for k in range(9): a=k/8; box(BRS,(.022,.10,.05),(-.26-.20*a,.08,G+.02+.10*math.sin(a*2.6)),(0,25*a,0),.005)
box(DRK,(.24,.40,.20),(.12,-.05,G+.33),(0,0,0),.03); cyl(STL,.075,.10,(.12,.18,G+.33),20); cyl(GLS,.062,.012,(.12,.235,G+.33),20); box(ORG,(.245,.05,.03),(.12,-.12,G+.42)); gun=done('Gun',(0,0,G))
gun.parent=head; gun.location=(0,0,G-H); print({o.name:len(o.data.polygons) for o in (base,head,gun)},'pivot head',H,'gun',G)
if '--view' in sys.argv:
    sc=bpy.context.scene; sc.render.engine='CYCLES'; sc.cycles.samples=16; sc.cycles.use_denoising=False; sc.render.resolution_x=900; sc.render.resolution_y=560; w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(.55,.6,.7,1)
    s=bpy.data.lights.new('s','SUN'); s.energy=3; so=bpy.data.objects.new('s',s); so.rotation_euler=(.7,.5,0); sc.collection.objects.link(so); c=bpy.data.cameras.new('c'); c.angle=.8; co=bpy.data.objects.new('c',c); co.location=(3.0,3.4,2.0); co.rotation_euler=(Vector((0,.7,.7))-co.location).to_track_quat('-Z','Y').to_euler(); sc.collection.objects.link(co); sc.camera=co; sc.render.filepath='/home/claude/art/hor/turret.png'; bpy.ops.render.render(write_still=True); bpy.data.objects.remove(co); bpy.data.objects.remove(so)
bpy.ops.object.select_all(action='SELECT'); bpy.ops.export_scene.gltf(filepath=OUT,export_format='GLB',export_image_format='NONE',export_animations=False,export_vertex_color='ACTIVE',export_apply=True)
