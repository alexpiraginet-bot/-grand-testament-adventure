"""Prepare clothed adult character meshes. See docs/MORADORES-R16.md.
Inputs are local data files, no MakeHuman application code or rigs are run.
Usage: python tools/residents/prepare.py <makehuman git> <system.zip> <output>
Requires numpy and Pillow. Intermediate files stay outside the public tree.
"""
from pathlib import Path
from functools import lru_cache
from math import sin, cos, pi, sqrt
import json, sys, zipfile, hashlib, io
import numpy as np
from PIL import Image

ROOT = Path(sys.argv[1]) / 'makehuman/data'
PACK = Path(sys.argv[2])
DEST = Path(sys.argv[3])
DEST.mkdir(exist_ok=True, parents=True)
assert hashlib.file_digest(PACK.open('rb'), 'sha256').hexdigest() == 'b542127a8e25547c7c29c19f2d1d2adb9a664c80396ecd694095dbc8028a0107'
ZIP = zipfile.ZipFile(PACK)
TAU = pi*2

def wavefront(file):
    v, uv, groups = [], [], {}
    group = 'body'
    for line in file.read_text().splitlines():
        parts = line.split()
        if not parts: continue
        if parts[0] == 'v': v.append([float(x) for x in parts[1:4]])
        if parts[0] == 'vt': uv.append([float(x) for x in parts[1:3]])
        if parts[0] == 'g': group = parts[1]
        if parts[0] == 'f':
            groups.setdefault(group, []).append([[int(x)-1 for x in corner.split('/')[:2]] for corner in parts[1:]])
    return np.array(v), np.array(uv), {k:np.array(v) for k,v in groups.items()}

BASE, UV, GROUP = wavefront(ROOT/'3dobjs/base.obj')
BODY = GROUP['body']
EYE_DIR = ROOT/'eyes/low-poly'
_, EYE_UV, EYES = wavefront(EYE_DIR/'low-poly.obj')
EYE_IDX = np.array([int(s) for s in (EYE_DIR/'low-poly.mhclo').read_text().split('verts 0')[1].split()])
assert 'CC0' in (EYE_DIR/'low-poly.mhclo').read_text()
assert 'CC0' in (ROOT/'eyes/materials/brown.mhmat').read_text()
assert 'CC0' in (ROOT/'3dobjs/base.obj').open().read(1024)

@lru_cache(None)
def target(name):
    path = ROOT/'targets'/(name+'.target')
    assert 'CC0' in path.open().read(1024), name
    delta = np.loadtxt(path,ndmin=2)
    data = np.zeros_like(BASE)
    data[delta[:,0].astype(int)] = delta[:,1:]
    return data

# Blend-shape keys are the names in the upstream data set. These variations
# are art direction for individual faces, not a historical population model.
# Sex, aging blend, two shape weights, contour, nose, build, wrap, length.
DESIGNS = [
    ('male',.25,.24,.10,'square','curve-convex',1.04,'band',.40),
    ('female',.31,.26,.18,'oval','base-up',.95,'veil',.14),
    ('male',.72,.16,.19,'rectangular','hump-incr',.94,'wrap',.29),
    ('female',.62,.17,.19,'round','greek-incr',1.08,'veil',.12),
    ('male',.11,.53,.14,'round','base-down',1.07,'short',.46),
    ('female',.08,.43,.16,'diamond','base-down',.90,'shawl',.15),
    ('male',.48,.31,.23,'oval','curve-convex',1.15,'hood',.17),
    ('male',.12,.14,.12,'invertedtriangular','flaring-incr',.91,'wrap',.33),
    ('female',.24,.11,.20,'round','greek-decr',1.01,'band',.22),
    ('male',.82,.30,.12,'rectangular','curve-convex',.96,'band',.19),
]

def person(index):
    sex, age, a, b, shape, nose, build, hair, hem = DESIGNS[index]
    q = BASE.copy()
    for k,w in [('caucasian',1-a-b),('african',a),('asian',b)]:
        q += target('macrodetails/'+k+'-'+sex+'-young')*(1-age)*w
        q += target('macrodetails/'+k+'-'+sex+'-old')*age*w
    q += target('head/head-'+shape)*.56
    q += target('nose/nose-'+nose)*.49
    pts = q[np.unique(BODY[:,:,0])]
    q[:,1] -= pts[:,1].min()
    q *= 1.73/(pts[:,1].max()-pts[:,1].min())
    j = {name[6:]:q[np.unique(faces[:,:,0])].mean(axis=0) for name,faces in GROUP.items() if name.startswith('joint-')}
    # Adult textures only. Sample exposed hands/legs as vertex colours.
    skin = ('old' if age>.58 else 'middleage' if age>.22 else 'young')+'_caucasian_'+sex
    folder = 'skins/'+skin+'/'
    spec = ZIP.read(folder+skin+'.mhmat')
    assert b'CC0' in spec
    file = next(file for file in ZIP.namelist() if file.startswith(folder) and file.endswith('png'))
    raw = ZIP.read(file)
    (DEST/(str(index)+'.source')).write_bytes(raw)
    img = Image.open(io.BytesIO(raw)).convert('RGB')
    return q, j, np.asarray(img)/255, file, hashlib.sha256(raw).hexdigest()

def unit(v):
    return v/np.linalg.norm(v)

def aim(a,b):
    a,b=unit(a),unit(b)
    x,y,z=np.cross(a,b)
    k=np.array([[0,-z,y],[z,0,-x],[-y,x,0]])
    return np.eye(3)+k+(k@k)/(1+np.dot(a,b))

# Each corner stores rest coordinates, UV, dye, two bone indices, blend
# and base colour in sRGB. Atlas coordinates are assigned in pack.mjs.
class Mesh:
    def __init__(self):
        self.corners=[]
        self.triangles=[]
    def vertex(self,p,uv=(.03,.04),dye=0,bones=(0,0,0),color=1):
        rgb = np.atleast_1d(color)
        if rgb.size==1: rgb=np.repeat(rgb,3)
        self.corners.append([*p,*uv,dye,*bones,*rgb])
        return len(self.corners)-1
    def quad(self,a,b,c,d):
        self.triangles.extend([[a,b,c],[a,c,d]])
    def rings(self,rows,dye,n=32,begin=0,end=TAU,frequency=1):
        # Each row is a function of angle -> xyz, bone triple, tint.
        # Wind around the +Y axis from the front towards the wearer's left.
        last = []
        for j,row in enumerate(rows):
            current = []
            for i in range(n+1):
                angle=begin+(end-begin)*i/n
                p,bones,shade=row(angle)
                uv=(.016+.46*i/n, .513+.465*j/max(1,len(rows)-1))
                v=self.vertex(p,uv,dye,bones,shade)
                current.append(v)
                if j and i: self.quad(last[i-1],last[i],current[i],current[i-1])
            last=current

def paint_skin(mesh,q,j,pixels,index,hem):
    face=q[BODY[:,:,0]]
    cache={}
    base_shade=np.array([.987,.954,.942])*(.99-.029*(index%4))
    hi=face[:,:,1].max(1)
    lo=face[:,:,1].min(1)
    arm=abs(face[:,:,0]).max(axis=1)>.307
    head=(hi>1.432)&(abs(face[:,:,0]).max(axis=1)<.119)
    shin=lo<hem+.038
    # Map the CC0 mesh from its modelling rest pose to anatomical pivots.
    # Upper limbs end inside the sleeves and the shins terminate under the hem.
    for side,name in [(1,'l'),(-1,'r')]:
        elbow=j[name+'-elbow']
        wrist=j[name+'-hand']
        ankle=j[name+'-ankle']
        fore=np.array([side*.229,1.152,.004])
        palm=np.array([side*.235,.919,.078])
        shank=np.array([side*.102,.073,.006])
        armrot=aim(wrist-elbow,palm-fore)
        arm_map=fore+(q-elbow)@armrot.T
        hand=arm_map[:,1]<.94
        arm_map[hand]=palm+(arm_map[hand]-palm)*.89
        leg_map=q-ankle+shank
        leg_map[:,0] += (ankle[0]-j[name+'-knee'][0])*np.clip((q[:,1]-ankle[1])/.45,0,1)
        leg_map[:,1]=q[:,1]+.009
        mask=face[:,:,0].mean(1)*side>0
        for test,pos,kind in [(mask&arm&(lo<1.22),arm_map,'arm'),(mask&shin,leg_map,'leg')]:
            for corners in BODY[test]:
                ids=[]
                for vi,ti in corners:
                    key=(kind,int(vi),int(ti))
                    if key not in cache:
                        s,t=UV[ti];l,h=pixels.shape[:2]
                        col=pixels[min(l-1,int((1-t)*l)),min(h-1,int(s*h))]*base_shade
                        y=pos[vi][1]
                        if kind=='arm': bone=7 if side>0 else 12
                        elif y<.093: bone=5 if side>0 else 10
                        else: bone=4 if side>0 else 9
                        cache[key]=mesh.vertex(pos[vi],bones=(bone,bone,0),color=col)
                    ids.append(cache[key])
                mesh.quad(*ids)
    for corners in BODY[head]:
        ids=[]
        for vi,ti in corners:
            key=('face',int(vi),int(ti))
            if key not in cache:
                s,t=UV[ti];l,h=pixels.shape[:2]
                if s>.633:
                    # The face island alone is packed into the right side.
                    atlas=(.5+.5*(s-.635)/.365,t/.83)
                    col=base_shade
                else:
                    atlas=(.03,.04)
                    col=pixels[min(l-1,int((1-t)*l)),min(h-1,int(s*h))]*base_shade
                x,y,z=q[vi]
                eye=j['l-eye'][1]
                # A beard grown along the face itself keeps the lip opening
                # and cheek contour intact through LOD simplification.
                if index in [0,2,4,6,9] and y>1.487 and z>.03:
                    old=index in [2,9]
                    width=abs(x)
                    hairline=eye-.080+max(0,width-.023)*.92
                    above=(eye-.058)-max(0,width-.006)*.38
                    fuzz=.0018*sin(vi*6347.71)
                    bulk=max(0,min(1,(hairline-y+fuzz)/.013))
                    if width<.032 and above-.009<y<above and z>.124:
                        bulk=max(bulk,.82)
                    bulk*=max(0,min(1,(z-.045)/.037))
                    if bulk:
                        length=[.019,.014,.028,.008,.004,.015,.03,.02,.011,.022][index]
                        x+=bulk*x*.12
                        y-=bulk*length*max(0,min(1,(eye-y-.063)/.051))
                        z+=bulk*length*.57
                        hue=np.array([.85,.79,.76] if old else [.28,.235,.21])*(1+fuzz*105)
                        col=col*(1-bulk)+bulk*hue
                if y<1.509:
                    # Tuck the neckline into the tunic even while looking over the shoulder.
                    blend=min(1,(1.509-y)*24)
                    x*=1-.52*blend
                    z=.02+(z-.02)*(1-.39*blend)
                    col=col*(1-.22*blend)
                cache[key]=mesh.vertex([x,y,z],atlas,0,(1,2,min(1,max(0,(y-1.45)*15))),col)
            ids.append(cache[key])
        mesh.quad(*ids)
    for group in EYES.values():
        for corners in group:
            ids=[]
            for vi,ti in corners:
                s,t=EYE_UV[ti]
                ids.append(mesh.vertex(q[EYE_IDX[vi]],(.232+s*.244,.15+t*.244),0,(2,2,0),.85))
            mesh.quad(*ids)

def tailor(m,idx,j,hem,build,female):
    # Cloth silhouettes: a loose linen tunic gathered at the belt, an
    # over-fold, contrast selvedges, separate draped sleeves and sandals.
    def body(y,w,d,offset=0,fold=.009,light=1):
        def line(a):
            crease=.6*sin(12*a+idx+y*3.1)+.44*sin(22*a-idx+2.5*y)+.22*sin(31*a+idx+y*5)
            wave=fold*crease
            x=sin(a)*(w*build+wave)
            z=cos(a)*(d*build+wave)+offset
            if female and y>1.32: x*=.91
            if y>1.35: y_drop=min(1,(y-1.35)/.08)*max(0,abs(x)-.068)*.26
            else: y_drop=0
            v=1-max(0,-crease)*.32
            if y<.91:
                leg=3 if x>0 else 8
                # Blend towards the two legs, leaving centre folds free to bridge a stride.
                weight=max(0,min(1,(.917-y)*3.2))*.91*min(1,abs(x)*12+.12)
                bones=(0,leg,weight)
                y2=y+.009*sin(8*a+idx)*max(0,.92-y)
            else:
                bones=(0,1,min(1,(y-.91)/.34))
                y2=y-.026*cos(a)*max(0,y-1.19)
            return (x,y2-y_drop,z),bones,v*light
        return line
    width=.209+(idx%3)*.011
    rows=[body(hem,width,.205,.023,.026,.71),body(hem+.026,width+.003,.208,.023,.026),
          body(hem+.096,width-.005,.19,.019,.022),
          body((hem+.88)*.5,.212,.155,.017,.018),body(.767,.204,.154,.017,.017),
          body(.89,.176,.131,.016,.012,.78),body(.943,.16,.115,.01,.006,.46),
          body(.967,.166,.126,.012,.009,.61),body(.997,.188,.148,.018,.022,.84),
          body(1.043,.172,.133,.016,.018),body(1.115,.164,.12,.018,.012),
          body(1.21,.171,.135,.016,.012),body(1.302,.195,.133,.016,.012),
          body(1.392,.213,.104,.009,.009),body(1.439,.154,.089,.009,.007),
          body(1.461,.108,.085,.021,.006,.69),body(1.476,.052,.06,.024,.003,.48)]
    m.rings(rows,1,52)
    m.rings([body(hem+.027,width+.004,.209,.023,.026),body(hem+.045,width+.003,.209,.023,.025)],3,52)
    m.rings([body(.921,.181,.137,.016,.012,.67),body(.947,.174,.136,.016,.009),
             body(.973,.178,.136,.014,.01,.82)],2,46)
    m.rings([body(1.452,.142,.097,.015,.007),body(1.469,.093,.081,.021,.006)],3,44)
    # Diagonal shoulder cloth. Each end tapers into the belt. A gap on the
    # other side and an asymmetric hem vary the silhouette from the rear.
    if idx in (0,2,7):
        side=-1 if idx%3==0 else 1
        def sash(t):
            def line(a):
                lift=.2*cos(a)*side
                y=1.14+.165*sin(a)*side+lift*.24+t*.205+.013*sin(3*a+idx)-.089
                radius=.196+(.012*cos(4*a+t*4)+.007*sin(t*12+.5*cos(a)))
                x=sin(a)*radius*build
                z=cos(a)*(.178+.005*sin(19*a+idx)+.008*sin(t*11+a))*build+.017
                return (x,y,z),(0,1,np.clip((y-.92)/.31,0,1)),.92+.13*cos(t*12+.3*sin(a))
            return line
        m.rings([sash(t)for t in [0,.12,.24,.37,.52,.68,.87,1]],2,42)
    for side in [1,-1]:
        shoulder=6 if side==1 else 11
        shin=4 if side==1 else 9
        foot=shin+1
        def sleeve(y,x,r,z,shade=1):
            def line(a):
                rr=r+.006*sin(11*a+idx+y*4)
                p=(side*x+sin(a)*rr,y+side*sin(a)*rr*.32,z+cos(a)*rr)
                arm=np.clip((1.19-y)*7,0,1)
                bones=(shoulder,shoulder+1,arm) if y<=1.22 else (1,shoulder,np.clip((1.44-y)*9,0,1))
                return p,bones,shade*(.89+.11*sin(11*a+idx+y*4))
            return line
        m.rings([sleeve(1.078,.229,.056,.026,.63),sleeve(1.119,.228,.065,.023),
                 sleeve(1.17,.227,.069,.013),sleeve(1.241,.216,.068,.003),
                 sleeve(1.308,.199,.069,.005),sleeve(1.364,.175,.071,.006),
                 sleeve(1.398,.159,.058,.004),sleeve(1.416,.131,.041,.004)],1,24)
        m.rings([sleeve(1.082,.229,.061,.026),sleeve(1.098,.228,.067,.025)],3,24)
        def shoe(y,r,d,z,shade=1):
            return lambda a:((side*.102+sin(a)*r,y,cos(a)*d+z),(foot,foot,0),shade)
        m.rings([shoe(.001,.059,.144,.076,.51),shoe(.016,.061,.147,.076),
                 shoe(.023,.057,.141,.076),shoe(.024,.002,.002,.076,.61)],5,18)
        m.rings([shoe(.064,.041,.046,.014),shoe(.085,.041,.044,.014)],5,16)
        for z in [.109,.151]:
            # Leather sandal strap, curving over the instep.
            def strap(at):
                return lambda a: ((side*.102+sin(a)*.057,.018+cos(a)*(.065 if z<.14 else .041),at),(foot,foot,0),.86)
            m.rings([strap(z+.012),strap(z-.012)],5,14,-pi*.5,pi*.5)

def headwear(m,idx,q,j,hair,female):
    # Hairline, crown and coverings fit the actual forehead and ear limits.
    eye=j['l-eye'][1]
    brow=eye+.041
    head=(2,2,0)
    def hairline(y,r,d,z,shade=1):
        def line(a):
            n=.0026*sin(23*a+idx)+.0019*sin(41*a-idx+y*9)
            return ((sin(a)*(r+n),y+.004*sin(a*7+idx)+.005*cos(a*2),cos(a)*(d+n)+z),head,shade*(.74+.24*sin(a*26+idx+y*5)))
        return line
    m.rings([hairline(brow-.005,.085,.106,.048),hairline(brow+.02,.087,.102,.047),
             hairline(1.72,.069,.084,.04),hairline(1.744,.041,.037,.04),hairline(1.747,.002,.002,.042)],4,48)
    m.rings([hairline(1.521,.079,.074,.028),hairline(1.574,.09,.093,.039),
             hairline(brow,.086,.102,.047),hairline(1.712,.066,.08,.048)],4,36,1.14,TAU-1.14)
    def scarf(y,r,d,z,level=1,weight=1):
        def line(a):
            wav=.004*sin(14*a+y*9+idx)+.002*sin(29*a+idx)
            return (sin(a)*(r+wav),y+.009*sin(2*a+idx),cos(a)*(d+wav)+z),(1,2,weight),level*(.91+.09*sin(14*a+y*9+idx))
        return line
    if hair in ['veil','shawl','hood']:
        dye=2 if hair!='hood' else 1
        m.rings([scarf(1.135,.198,.182,.009,.73,.01),scarf(1.268,.228,.181,.012,.95,.048),scarf(1.35,.249,.177,.011,.94,.15),
                 scarf(1.411,.193,.15,.007,1,.4),scarf(1.508,.117,.129,.015,.94,.77),
                 scarf(1.61,.108,.133,.037),scarf(1.684,.104,.121,.042),scarf(1.73,.092,.081,.04)],
                 dye,42,.725,TAU-.725)
        m.rings([scarf(brow+.005,.104,.124,.045,.84),scarf(1.708,.103,.124,.036),
                 scarf(1.744,.076,.089,.04),scarf(1.766,.043,.043,.036),
                 scarf(1.769,.002,.002,.036)],dye,36)
        m.rings([scarf(brow+.006,.106,.128,.045),scarf(brow+.019,.111,.131,.044)],3,44)
    elif hair in ['wrap','band']:
        extra=.032 if hair=='wrap' else 0
        m.rings([scarf(brow-.011,.09,.107,.044,.65),scarf(brow+.002,.097,.113,.045),
                 scarf(brow+.015+extra*.4,.094,.11,.043,.68),scarf(brow+.024+extra,.1,.115,.043),
                 scarf(brow+.033+extra,.089,.106,.043,.87)],2,38)
        if extra:
            m.rings([scarf(1.706,.091,.105,.04),scarf(1.731,.087,.099,.043),
                     scarf(1.757,.071,.074,.042),scarf(1.768,.002,.002,.04)],2,38)
    for side in [1,-1]:
        brow_points=q[BODY[:,:,0].ravel()]
        x0=abs(j['l-eye'][0])
        ring=[]
        for k in range(13):
            t=k/6-1
            x=(x0+.021*t)*side
            y=eye+.017+.004*cos(t*2.2)-.002*t
            z=np.max(brow_points[(abs(brow_points[:,0]-x)<.008)&(abs(brow_points[:,1]-y)<.008),2],initial=.135)+.0007
            ring.append((x,y,z))
        last=None
        for k,(x,y,z) in enumerate(ring):
            thickness=(.0021 if female else .0026)*(.32+.68*sin(k*pi/12))
            a=m.vertex((x,y+thickness,z),dye=4,bones=head,color=.79)
            b=m.vertex((x,y-thickness,z),dye=4,bones=head,color=.81)
            if last: m.quad(last[0],last[1],b,a)
            last=(a,b)

def build(i):
    sex,age,a,b,shape,nose,width,hair,hem=DESIGNS[i]
    q,j,img,file,sha=person(i)
    mesh=Mesh()
    paint_skin(mesh,q,j,img,i,hem)
    tailor(mesh,i,j,hem,width,sex=='female')
    headwear(mesh,i,q,j,hair,sex=='female')
    v=np.array(mesh.corners,dtype='<f4')
    indices=np.array(mesh.triangles,dtype='<u4')
    assert np.isfinite(v).all() and v.shape[1]==12 and indices.max()<len(v)<65535
    v.tofile(DEST/(str(i)+'.verts'))
    indices.tofile(DEST/(str(i)+'.tris'))
    print(i,sex,hair,v.shape[0],len(indices),file,flush=True)
    return {'id':i,'cut':hair,'senior':age>.55,'female':sex=='female','width':width,'source':file,'sha256':sha}

if __name__=='__main__':
    entries=[build(i) for i in range(len(DESIGNS))]
    (DEST/'entries.json').write_text(json.dumps(entries))

