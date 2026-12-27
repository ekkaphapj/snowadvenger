import bpy, math, numpy as np
from mathutils import Matrix, Vector
OUT='/home/claude/snowadvenger/assets/life/'
MET=(.055,.06,.07); DRK=(.022,.023,.026); WOD=(.20,.085,.035); STL=(.30,.31,.33); RED=(.5,.02,.02)
def new(): bpy.ops.wm.read_factory_settings(use_empty=True)
parts=[]
def col(o,c):
    a=o.data.color_attributes.new('Color','FLOAT_COLOR','POINT'); a.data.foreach_set('color',np.tile(np.array([*c,1.0],np.float32),len(o.data.vertices))); parts.append(o); return o
def fin(o,c,bev):
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    if bev: m=o.modifiers.new('b','BEVEL'); m.width=bev; m.segments=1; m.limit_method='ANGLE'; bpy.ops.object.modifier_apply(modifier='b')
    return col(o,c)
def box(c,s,p,rx=0,bev=.003):
    bpy.ops.mesh.primitive_cube_add(size=1,location=p,rotation=(math.radians(rx),0,0)); o=bpy.context.object; o.scale=s; return fin(o,c,bev)
def cyl(c,r,l,p,n=12,ax='y',r2=None):
    bpy.ops.mesh.primitive_cone_add(vertices=n,radius1=r,radius2=r if r2 is None else r2,depth=l,location=p,rotation=(-math.pi/2,0,0) if ax=='y' else ((0,math.pi/2,0) if ax=='x' else (0,0,0))); return fin(bpy.context.object,c,0)
def save(n):
    global parts
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts: o.select_set(True)
    bpy.context.view_layer.objects.active=parts[0]; bpy.ops.object.join(); o=bpy.context.object; o.name=n; o.data.shade_flat()
    m=bpy.data.materials.new('gun'); m.use_nodes=True; nt=m.node_tree; v=nt.nodes.new('ShaderNodeVertexColor'); v.layer_name='Color'; nt.links.new(v.outputs[0],[x for x in nt.nodes if x.type=='BSDF_PRINCIPLED'][0].inputs['Base Color']); o.data.materials.append(m)
    bpy.ops.export_scene.gltf(filepath=OUT+n+'.glb',export_format='GLB',export_image_format='NONE',export_animations=False,export_vertex_color='ACTIVE')
    print('GUN',n,sum(len(p.vertices)-2 for p in o.data.polygons)); parts=[]
# origin = right hand on the grip; +Y towards the muzzle
new(); box(MET,(.026,.20,.034),(0,.06,.052)); box(DRK,(.024,.15,.024),(0,.055,.026)); box(DRK,(.028,.048,.105),(0,-.012,-.028),-14); cyl(STL,.007,.03,(0,.165,.055),8); box(DRK,(.008,.05,.004),(0,.052,-.012)); box(DRK,(.006,.004,.026),(0,.077,.0)); box(DRK,(.006,.012,.01),(0,.150,.074)); box(DRK,(.018,.01,.01),(0,-.030,.074)); save('gun_pistol')
new(); cyl(MET,.0125,.60,(0,.42,.06)); cyl(MET,.0115,.46,(0,.36,.032)); box(MET,(.036,.21,.065),(0,.035,.042)); box(WOD,(.046,.17,.044),(0,.33,.030),0,.01); box(WOD,(.036,.13,.05),(0,-.10,.0),18,.01); box(WOD,(.040,.24,.095),(0,-.25,-.035),8,.012); box(DRK,(.042,.02,.105),(0,-.375,-.052),8); box(DRK,(.008,.06,.005),(0,.03,-.022)); cyl(RED,.004,.012,(0,.70,.077),6,'z')
for i in range(4): cyl((.45,.03,.02),.010,.055,(-.028,-.03+.026*i,.045),8,'z')
save('gun_shotgun')
new(); cyl(MET,.0105,.66,(0,.52,.058),12,'y',.0085); box(WOD,(.042,.52,.045),(0,.18,.022),0,.012); box(MET,(.030,.20,.034),(0,.05,.055)); box(WOD,(.034,.12,.05),(0,-.10,-.004),20,.01); box(WOD,(.040,.26,.10),(0,-.27,-.035),7,.014); box(DRK,(.042,.02,.105),(0,-.405,-.05),7)
cyl(DRK,.017,.20,(0,.07,.112)); cyl(DRK,.024,.06,(0,.19,.112),12,'y',.022); cyl(DRK,.021,.05,(0,-.05,.112)); box(DRK,(.012,.02,.03),(0,.02,.09)); box(DRK,(.012,.02,.03),(0,.13,.09)); cyl(STL,.005,.05,(.034,-.01,.050),6,'x'); cyl(STL,.010,.014,(.062,-.01,.044),8,'x'); box(DRK,(.008,.06,.005),(0,.03,-.020)); save('gun_rifle')
new(); box(MET,(.040,.24,.062),(0,.06,.046)); cyl(MET,.010,.20,(0,.38,.050)); box(DRK,(.044,.17,.052),(0,.26,.048),0,.008); box(DRK,(.030,.05,.10),(0,-.022,-.028),-16); box(DRK,(.024,.055,.17),(0,.082,-.062),10); box(DRK,(.026,.045,.05),(0,.105,-.150),24); box(MET,(.020,.16,.022),(0,-.13,.052)); box(DRK,(.034,.10,.10),(0,-.24,.028),0,.008); box(DRK,(.018,.22,.012),(0,.10,.083)); box(DRK,(.030,.06,.036),(0,.06,.106)); cyl(DRK,.014,.05,(0,.49,.050),8); box(DRK,(.006,.012,.03),(0,.33,.092)); save('gun_carbine')
