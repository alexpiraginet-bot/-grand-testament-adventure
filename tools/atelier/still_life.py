"""Original miniature props for the satchel, rendered with Cycles.
blender -b -t 2 -P tools/atelier/still_life.py -- /path/to/output [bread ...]
All shapes, marks and materials are defined here. Blender 4.3+, no plug-ins.
"""
import bpy as b, math, random, sys
from math import cos,sin,tau,pi,sqrt
from mathutils import Vector, Euler
from pathlib import Path
args=sys.argv[sys.argv.index('--')+1:]
folder=Path(args[0]).resolve()
folder.mkdir(parents=True,exist_ok=True)

def rgb(h):
    v=tuple(((int(h[i:i+2],16)/255+.055)/1.055)**2.4 for i in (0,2,4))
    return (*v,1)

def mat(name,a,c,scale=8,rough=.63,bump=.012,metal=0,freq=86):
    m=b.data.materials.new(name)
    m.use_nodes=True
    tree=m.node_tree
    p=tree.nodes.get('Principled BSDF')
    p.inputs['Roughness'].default_value=rough
    p.inputs['Metallic'].default_value=metal
    noise=tree.nodes.new('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value=scale
    noise.inputs['Detail'].default_value=6
    noise.inputs['Roughness'].default_value=.71
    mix=tree.nodes.new('ShaderNodeValToRGB')
    for element,col,t in zip(mix.color_ramp.elements,[a,c],[.34,.64]):
        element.position=t;element.color=rgb(col)
    tree.links.new(noise.outputs['Fac'],mix.inputs['Fac'])
    tree.links.new(mix.outputs[0],p.inputs['Base Color'])
    if bump:
        n=tree.nodes.new('ShaderNodeTexNoise')
        n.inputs['Scale'].default_value=freq
        n.inputs['Detail'].default_value=5
        n.inputs['Roughness'].default_value=.68
        node=tree.nodes.new('ShaderNodeBump')
        node.inputs['Strength'].default_value=.63
        node.inputs['Distance'].default_value=bump
        tree.links.new(n.outputs['Fac'],node.inputs['Height'])
        tree.links.new(node.outputs[0],p.inputs['Normal'])
    return m

def finish(o,m,loc=(0,0,0),rot=(0,0,0)):
    o.location=loc
    o.rotation_euler=rot
    o.data.materials.append(m)
    if hasattr(o.data,'polygons'):o.data.polygons.foreach_set('use_smooth',[True]*len(o.data.polygons))
    return o

def geo(name,p,f,m,loc=(0,0,0),rot=(0,0,0)):
    mesh=b.data.meshes.new(name)
    mesh.from_pydata(p,[],f);mesh.update()
    obj=b.data.objects.new(name,mesh);scene.collection.objects.link(obj)
    return finish(obj,m,loc,rot)

def ball(m,loc,r,rot=(0,0,0),n=28):
    b.ops.mesh.primitive_uv_sphere_add(segments=n,ring_count=max(6,n//2),radius=1)
    obj=b.context.object;obj.scale=r
    return finish(obj,m,loc,rot)

def turn(m,profile,loc=(0,0,0),rot=(0,0,0),deform=None,n=96):
    p=[];f=[]
    for j,(r,z) in enumerate(profile):
        for i in range(n):
            t=i/n*tau
            a,b,d=(r,r,z) if not deform else deform(r,z,t)
            p.append((a*cos(t),b*sin(t),d))
            if j:
                u=len(p)-1;v=j*n+(i+1)%n
                f.append((u-n,v-n,v,u))
    return geo('Thrown on a wheel',p,f,m,loc,rot)

def tube(m,points,radius,cyclic=False):
    crv=b.data.curves.new('Cord','CURVE');crv.dimensions='3D';crv.resolution_u=6
    crv.bevel_depth=radius;crv.bevel_resolution=2;crv.use_fill_caps=True
    sp=crv.splines.new('BEZIER');sp.bezier_points.add(len(points)-1);sp.use_cyclic_u=cyclic
    for p,pt in zip(sp.bezier_points,points):
        p.co=pt[:3];p.handle_left_type='AUTO';p.handle_right_type='AUTO'
        if len(pt)>3:p.radius=pt[3]
    obj=b.data.objects.new('Cord',crv);scene.collection.objects.link(obj)
    return finish(obj,m)
def ring(m,r,z,tube_r,loc=(0,0,0),rot=(0,0,0)):
    b.ops.mesh.primitive_torus_add(major_radius=r,minor_radius=tube_r,major_segments=84,minor_segments=10)
    return finish(b.context.object,m,Vector(loc)+Euler(rot).to_matrix()@Vector((0,0,z)),rot)

def seeds(m,grain,n=9):
    # A single joined, randomly oriented mesh for the small grains.
    pts=[];f=[]
    for loc,r,rotation in grain:
        start=len(pts)
        M=Euler(rotation).to_matrix()
        for j in range(7):
            a=j*pi/6
            for i in range(n):
                t=i*tau/n
                p=Vector((r[0]*sin(a)*cos(t),r[1]*sin(a)*sin(t),-r[2]*cos(a)))
                pts.append(Vector(loc)+M@p)
                if j:
                    u=len(pts)-1;v=start+j*n+(i+1)%n;f.append((u-n,v-n,v,u))
    if pts:geo('Kernels',pts,f,m)

def light(loc,energy,color,size):
    b.ops.object.light_add(type='AREA', location=loc)
    o=b.context.object;o.data.energy=energy;o.data.shape='DISK';o.data.size=size;o.data.color=color
    o.rotation_euler=(Vector((0,0,.8))-o.location).to_track_quat('-Z','Y').to_euler()

def scene_setup():
    global scene,grain,grain2,pale,linen,burnish,warm,clay,oxide,rope,cord,wood,leather
    b.ops.wm.read_factory_settings(use_empty=True)
    scene=b.context.scene
    scene.render.engine='CYCLES'
    scene.cycles.samples=48
    scene.cycles.use_denoising=False
    scene.cycles.max_bounces=4
    scene.render.resolution_x=scene.render.resolution_y=512
    scene.render.resolution_percentage=100;scene.render.film_transparent=True
    scene.view_settings.view_transform='AgX'
    scene.view_settings.look='AgX - Medium High Contrast'
    scene.render.image_settings.file_format='PNG'
    scene.render.image_settings.color_mode='RGBA'
    world=b.data.worlds.new('Studio');scene.world=world;world.use_nodes=True
    bg=world.node_tree.nodes.get('Background')
    bg.inputs[0].default_value=(.32,.37,.42,1);bg.inputs[1].default_value=.61
    light((-3,-3.5,5),440,(1,.85,.69),3.5)
    light((4,-2,3),170,(.77,.88,1),3)
    light((1,3.5,4),530,(1,.87,.66),2)
    light((-1,-1.5,.4),14,(1,.74,.46),1.0)
    b.ops.object.camera_add()
    scene.camera=b.context.object
    scene.camera.data.type='ORTHO'
    grain=mat('Wheat','935520','efbe70',4,bump=.004)
    grain2=mat('Wheat','ac6b21','ffdf92',6,bump=.003)
    pale=mat('Seeds','f2bd72','fff7d9',10,bump=.008)
    linen=mat('Linen','885731','dbad6b',12,.84,.026,freq=155)
    warm=mat('Crust','74300e','f9ad46',6,.65,.032)
    burnish=mat('Bronze','543316','db9235',5,.34,.014,.85)
    clay=mat('Clay','9d3f1b','e9995e',3,.48,.008)
    oxide=mat('Paint','361d17','642f22',7,.57,.009)
    rope=mat('Rope','704622','d6a36c',19,.82,.014)
    cord=mat('Cord','a07040','f6ce8d',22,.78,.014)
    wood=mat('Wood','421f12','b06133',7,.45,.022)
    leather=mat('Leather','37201b','7a371d',6,.57,.009)

def camera(alt,azimuth,centre,diameter):
    cam=scene.camera;cam.data.ortho_scale=diameter
    cam.location=Vector(centre)+Vector((sin(azimuth)*cos(alt),-cos(azimuth)*cos(alt),sin(alt)))*10
    cam.rotation_euler=(Vector(centre)-cam.location).to_track_quat('-Z','Y').to_euler()

def water():
    camera(.31,.37,(0,0,1.04),2.53)
    profile=[(0,0),(.33,0),(.35,.07),(.35,.11),(.4,.18),(.53,.4),(.642,.68),(.666,.88),(.657,1.01),(.58,1.23),(.46,1.36),(.242,1.48),(.20,1.57),(.20,1.84),(.242,1.86),(.262,1.89),(.262,1.95),(.238,1.984),(.162,1.98),(.151,1.91),(.152,1.59),(.17,1.52),(.264,1.43),(.43,1.28),(.54,1.1),(.6,.9),(0,.7)]
    turn(clay,profile)
    for r,z,d,m in [(.642,.68,.014,oxide),(.66,.76,.007,cord),(.656,1.01,.018,oxide),(.631,1.09,.009,oxide),(.222,1.54,.01,oxide),(.203,1.81,.016,cord),(.348,.085,.016,oxide)]:
        ring(m,r,z,d)
    for i in range(24):
        pts=[]
        for j in range(9):
            a=(i+j/8)*tau/24
            z=.86+.067*cos(j*pi/4)
            pts.append((.669*cos(a),.669*sin(a),z))
        tube(oxide,pts,.008)
    for q in [1,-1]:
        tube(clay,[(q*x,.013,z) for x,z in [(.18,1.72),(.36,1.69),(.73,1.57),(.79,1.34),(.61,1.06)]],.079)
    glaze=mat('Water','125759','358590',5,.1,.002)
    turn(glaze,[(.15,1.86),(.145,1.85),(0,1.849)])
def coin():
    camera(.47,.31,(0,0,.54),2.76)
    gold=mat('Gold','986625','ffc864',5,.33,.79e-2,.76)
    edge=mat('Relief','ce8b34','ffeaa4',9,.31,.006,.82)
    def piece(c,rot=(0,0,0),r=.56,relief=True):
        turn(gold,[(0,-.05),(r-.03,-.05),(r,-.031),(r,.024),(r-.02,.048),(r-.054,.048),(r-.07,.033),(0,.033)],c,rot)
        ring(edge,r-.026,.048,.012,c,rot);ring(burnish,r-.096,.039,.006,c,rot)
        if not relief:return
        M=Euler(rot).to_matrix()
        def local(x,y,z):return Vector(c)+M@Vector((x*r,y*r,z))
        for j in range(38):
            t=tau*j/38
            ball(edge,local(.884*cos(t),.884*sin(t),.045),(.013,.013,.011),rot,10)
        for sign in (-1,1):
            tube(edge,[local(0,-.67,.052),local(.19*sign,-.37,.052),local(.28*sign,0,.052),local(.15*sign,.49,.052)],.014)
            for i in range(5):
                x=[.13,.215,.27,.29,.25][i];y=i*.173-.49
                for d in [1,-1]:
                    tube(edge,[(*local(x*sign,y,.046),.3),(*local((x+.105*d)*sign,y+.123,.054),1),(*local((x+.18*d)*sign,y+.24,.046),0)],.027)
        tube(edge,[local(0,.22,.047),local(0,.7,.047)],.027)
    for x,y,n,r in [(-.51,.06,7,.528),(.26,.48,4,.59)]:
        for i in range(n):piece((x+random.uniform(-.03,.03),y+random.uniform(-.03,.03),.107*i),r=r,relief=i==n-1)
    piece((-.13,-.71,.014),(.09,0,.21),.515)
    piece((.53,-.32,.556),(1.13,-.46,.45),.623)
def bowl():
    turn(wood,[(0,0),(.46,0),(.49,.05),(.5,.12),(.641,.17),(.855,.34),(.94,.51),(.955,.633),(.934,.665),(.884,.667),(.865,.625),(.81,.452),(.72,.34),(.56,.232),(0,.147)])
    for d,z in [(.495,.092),(.91,.45),(.936,.51),(.956,.62)]:ring(rope if z>.6 else oxide,d,z,.015)

def flour():
    camera(.46,.27,(0,0,.57),2.52);bowl()
    m=mat('Flour','dfc9b3','fff2dc',15,.96,.043,freq=148)
    turn(m,[(0,.39),(.86,.49),(.86,.59),(.73,.68),(.53,.846),(.29,.968),(.1,1.039),(0,1.055)],
         deform=lambda r,z,t:(r,r,z+r*.031*(sin(t*9+z*4)+cos(t*7+z))))
    bowlrot=(.05,-.36,-.15)
    ball(wood,(-.12,-.15,1.004),(.255,.144,.045),bowlrot)
    tube(rope,[(.08,-.17,1.078),(.29,-.18,1.178),(.966,-.27,1.437)],.055)
    ball(m,(-.111,-.156,1.035),(.23,.114,.045),bowlrot)

def wheat():
    camera(.414,.31,(0,0,.85),2.64)
    def warp(r,z,t):
        q=r+.024*cos(t*14+.4*z)+.021*sin(t*7+z*5)+.024*cos(t*4+z)
        return q,q,z+min(.07,z*.048)*cos(4*t)
    turn(linen,[(0,.012),(.53,.017),(.744,.115),(.791,.27),(.793,.48),(.615,.861),(.53,1.044),(.55,1.097),(.665,1.201),(.668,1.275),(.602,1.316),(.548,1.298),(.479,1.121),(0,1.10)],deform=warp,n=150)
    for j in range(2):
        tube(cord,[(.557*cos(t),.557*sin(t),1.04+j*.053+.044*cos(t*4)) for t in [i*tau/48 for i in range(48)]],.031,True)
    for q in [-1,1]:
        tube(rope,[(0,-.55,1.134),(.139*q,-.61,.97),(.32*q,-.776,.621)],.037)
    ball(cord,(0,-.61,1.109),(.102,.101,.084))
    ball(grain2,(0,0,1.20),(.592,.59,.217))
    for m in [grain2,grain,grain2]:
        kern=[]
        for i in range(234):
            theta=random.random()*tau;s=.601*sqrt(random.random())
            kern.append(((s*cos(theta),s*sin(theta),1.447-s*s*.47+.024*random.random()),(.022,.021,.046),(1.35,random.random()*3,random.random()*6.28)))
        seeds(m,kern)
    for i in range(3):
        x=.52-.128*i
        tube(grain2,[(x-.05,-.097,.90),(x,-.041,1.44),(x+.20,0,2.01-.14*i)],.016)
        for j in range(8):
            q=1 if j%2==0 else -1
            px=x+.064+j*.021;pz=1.56-.07*i+.052*j
            ball(grain2,(px+.031*q,-.02,pz),(.044,.046,.114),(0,.318+q*.461,0),14)
            tube(grain2,[(px+.054*q,-.02,pz+.043),(px+.195*q+.12,-.02,pz+.32,.05)],.008)
def bread():
    camera(.44,.24,(0,0,.478),2.88)
    def loaf(loc,rot,rx,ry):
        h=.168
        def warp(r,z,t):
            v=1+.026*sin(t*5+loc[0])+.017*cos(t*9-z)
            return rx*v*r,ry*v*r,z+.038*r*cos(t*4-z)
        turn(warm,[(sin(i*pi/24),-cos(i*pi/24)*h) for i in range(25)],loc,rot,warp)
        M=Euler(rot).to_matrix()
        def local(x,y,z):return Vector(loc)+M@Vector((rx*x,ry*y,z))
        for iz in [-.49,0,.49]:
            Q=[]
            for j in range(13):
                y=(j/12-.5)*(1.31-abs(iz)*.46)
                x=iz+.24*y+.035*cos(y*4)
                z=h*sqrt(1-x*x-y*y)
                Q.append((*local(x,y,z-.017),sin(j*pi/12)))
            tube(pale,Q,.05)
        kern=[]
        for _ in range(89):
            t=random.random()*tau;s=sqrt(random.random())*.907
            x=s*cos(t);y=s*sin(t)
            kern.append((local(x,y,h*sqrt(1-s*s)),(.013,.022,.012),(0,0,random.random()*tau)))
        seeds(pale,kern)
    loaf((-.084,.095,.16),(0,0,.23),1.064,.944)
    loaf((-.049,.145,.462),(0,.086,.25),1.0,.911)
    loaf((.085,-.106,.786),(.153,-.056,-.23),1.11,.8)
def figs():
    camera(.49,.34,(0,0,.747),2.84);bowl()
    fig=mat('Fig','1a0d26','68203d',4,.48,.017)
    forest=mat('Stalk','47571f','91a24e',5,.44,.012)
    inside=mat('Pulp','740629','ef5a57',10,.62,.033)
    for i,(x,y,z) in enumerate([(-.457,.13,.745),(-.07,.446,.791),(.46,.12,.742),(-.19,-.389,.823),(.195,-.105,1.05)]):
        rot=(random.uniform(-.31,.31),x+random.uniform(-.23,.23),0)
        def warp(r,z,t):
            q=r*(1+.04*cos(11*t+z))
            return q,q,z
        turn(fig,[(0,-.265),(.22,-.238),(.331,-.107),(.372,.051),(.321,.22),(.172,.41),(.069,.529),(.059,.594),(0,.61)],(x,y,z),rot,warp)
        stem=Vector((x,y,z))+Euler(rot).to_matrix()@Vector((0,0,.602))
        ball(forest,stem,(.063,.055,.086),rot)
    centre=(.494,-.455,.879)
    ball(fig,centre,(.347,.234,.401))
    ball(pale,(.543,-.592,.905),(.335,.137,.382),(.41,0,.314))
    ball(inside,(.576,-.679,.963),(.276,.098,.305),(.41,0,.314))
    seeds(pale,[(Vector((.576,-.679,.963))+Euler((.41,0,.314)).to_matrix()@Vector((.246*cos(j),-.055,.245*sin(j))),(.011,.017,.01),(0,0,0)) for j in [i*tau/32 for i in range(32)]])
    for i in range(3):
        loc=Vector((-.46,.221,.999))
        end=loc+Vector((-.71,.11,.291+i*.131))
        mid=(loc+end)*.5
        ball(forest,mid,(.43,.251,.033),(.24,.413+i*.081,i*.5-.5))
        tube(forest,[loc,mid+Vector((0,0,.069)),end],.014)
for name in args[1:] or ['bread','water','wheat','flour','figs','coin']:
    random.seed(186)
    scene_setup()
    {'bread':bread,'water':water,'wheat':wheat,'flour':flour,'figs':figs,'coin':coin}[name]()
    scene.render.filepath=str(folder/(name+'.png'))
    b.ops.render.render(write_still=True)
