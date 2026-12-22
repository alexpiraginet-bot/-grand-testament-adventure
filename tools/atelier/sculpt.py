"""Fit a face and skeleton to a clothed image-to-3D reconstruction.

Run offline. Coordinates are in fractions of the full character height, Y
up, +Z forward. No model weights or unprocessed input meshes go in the app.
"""
from pathlib import Path
from dataclasses import dataclass
import sys, os, struct, json
import numpy as np
from scipy import sparse
from scipy.spatial import Delaunay, cKDTree
from scipy.interpolate import CloughTocher2DInterpolator,LinearNDInterpolator,RBFInterpolator


def read_glb(f):
    data=Path(f).read_bytes()
    n=struct.unpack_from('<I',data,12)[0]
    root=json.loads(data[20:n+20])
    def load(i):
        a=root['accessors'][i];b=root['bufferViews'][a['bufferView']]
        d={5126:'<f',5125:'<I',5123:'<H'}[a['componentType']]
        k={'VEC3':3,'VEC2':2,'SCALAR':1,'VEC4':4}[a['type']]
        return np.frombuffer(data,d,a['count']*k,n+28+b.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,k)
    mesh=root['meshes'][0]['primitives'][0]
    v=load(mesh['attributes']['POSITION']).astype(float)
    v[:,1]-=v[:,1].min()
    v/=v[:,1].max()
    return v,load(mesh['indices']).reshape(-1,3).astype(int),load(mesh['attributes']['TEXCOORD_0'])

def smoothstep(a,b,v):
    t=np.clip((v-a)/(b-a),0,1)
    return t*t*(3-2*t)

@dataclass
class Face:
    origin: tuple          # head centre x, face centre y, orbital depth z
    radii: tuple           # fill area
    width: float           # scale from portrait to scan
    eyes: float            # height of the pupil line
    lip: float             # height of mouth centre
    nose: float            # height of nose tip
    chin: float
    reference: str
    forehead: float
    yaw: float=0
    z_radius: float=.029
    def coords(self,p):
        x,y,z=(p-self.origin).T
        z=z+x*self.yaw
        return x/self.radii[0],y/self.radii[1],z
    def distance(self,p):
        u,v,z=self.coords(p)
        return np.maximum((abs(u)**2.4+abs(v)**2.4)**(1/2.4),-z/self.z_radius)
    def projection(self,marks):
        h=self.eyes
        middle=marks[[468,473]].mean(axis=0)
        ys=np.array([self.chin,self.lip,self.nose,h,self.forehead])
        vs=np.array([marks[152,1],marks[13,1],marks[1,1],middle[1],marks[10,1]])
        # Piecewise registration of the main horizontal features, followed
        # by a smooth warp in the head's local frame.
        def forward(p):
            x=p[:,0]-self.origin[0]
            y=p[:,1]
            v=np.interp(y,ys,vs)-np.maximum(0,y-ys[-1])/self.width+np.maximum(0,ys[0]-y)/self.width
            u=middle[0]+x/self.width
            return np.stack([u,v],axis=1)
        return forward

FACES={
    'anciao-337':Face((.0076,.902,.0700),(.044,.058),.153,.921,.879,.902,.840,'anciao-rosto',.952,.037,.028),
    'hortela-139':Face((.0073,.904,.100),(.040,.0485),.149,.917,.8835,.898,.859,'hortela-rosto',.949,.031,.022),
    'viajante-66':Face((.005,.915,.0660),(.0406,.051),.141,.926,.890,.909,.864,'viajante-rosto',.962,.043,.027),
    'escriba-247':Face((.004,.904,.0855),(.041,.052),.144,.916,.884,.900,.853,'escriba-rosto',.953,.007,.024),
    'tecela-148':Face((-.002,.903,.0405),(.041,.051),.154,.913,.8795,.8955,.852,'tecela-rosto',.954,-.035,.024),
    'cordoeiro-81':Face((.0056,.914,.0574),(.042,.0545),.154,.925,.892,.908,.863,'cordoeiro-rosto',.96,.07,.026),
    'feirante-118':Face((.0044,.907,.0981),(.041,.052),.147,.921,.8837,.897,.858,'feirante-rosto',.962,.009,.023),
    'oleiro-2048':Face((.0015,.914,.0632),(.0435,.060),.156,.929,.892,.909,.856,'oleiro-rosto',.972,.018,.025),
    'pescador':Face((.0052,.912,.1045),(.0434,.050),.157,.928,.890,.906,.859,'pescador-face',.956,.06),
    'pescador-2048':Face((.0063,.912,.1065),(.0434,.050),.157,.929,.890,.906,.859,'pescador-face',.956,.06),
    'padeira-2048':Face((.005,.911,.0374),(.040,.049),.169,.925,.886,.901,.860,'padeira-rosto',.955,.035,.024),
    'padeira':Face((.004,.911,.0358),(.0398,.050),.169,.924,.886,.901,.860,'padeira-rosto',.955,.035,.024),
}

def edges_of(f):
    pairs=f[:,[0,1,1,2,2,0]].reshape(-1,2)
    return pairs

def loops(p,f,cut):
    a,b=np.unique(np.round(p*1e7).astype(int),axis=0,return_inverse=True)
    a=a/1e7
    edges=edges_of(b[f][cut])
    values,i,count=np.unique(np.sort(edges,axis=1),axis=0,return_counts=True,return_index=True)
    boundary=edges[i[count==1]]
    # Walking edges rather than UV seams keeps the wound scan intact.
    adj={};ring=[]
    for j,k in boundary:
        adj.setdefault(j,[]).append(k)
    while adj:
        u=start=next(iter(adj))
        loop=[start]
        while True:
            assert u in adj
            v=adj[u].pop()
            if not adj[u]:del adj[u]
            if v==start:break
            if v in loop:
                at=loop.index(v)
                ring.append(loop[at:]);loop=loop[:at+1];u=v
            else:
                loop.append(v);u=v
        ring.append(loop)
    return [a[r] for r in sorted(ring,key=len,reverse=True)],b

def cutout(spec,p,f):
    dist=spec.distance(p[f].mean(axis=1))
    selected=dist<1
    for step in range(7):
        rings,b=loops(p,f,selected)
        if len(rings)==1:return rings[0],selected
        # Reject spurious shards surrounded by cloth/skin or isolated lashes.
        for small in rings[1:]:
            centre=small.mean(axis=0)
            d=np.linalg.norm(small-centre,axis=1).max()+.001
            near=np.linalg.norm(p[f].mean(axis=1)-centre,axis=1)<d
            selected[near]=spec.distance(centre[None,:])[0]<1
    raise ValueError(f'Check self-intersections in head cut {list(map(len,rings))}')


def regularize(p,f,mask):
    # Flatten the unphysical sides of a cut before sewing new topology.
    # The outside skin remains fixed a few edge rings from the boundary.
    u,idx=np.unique(np.round(p*1e7).astype(int),axis=0,return_inverse=True)
    v=u/1e7
    edges=edges_of(idx[f])
    rows,cols=edges.T
    a=sparse.csr_matrix((np.ones(len(edges)),(rows,cols)),shape=(len(v),len(v)))
    a=a+a.T
    t=sparse.diags(1/np.maximum(1,np.asarray(a.sum(axis=1)).ravel()))@a
    q=np.bincount(idx[f[mask]].ravel(),minlength=len(u)).astype(float)
    area=(q>0).astype(float)
    for step in range(5):area=np.maximum(area,(t@area)*.85)
    for step in range(4):
        v+=(t@v-v)*area[:,None]*.48
    return v[idx]

def prepare_face(p,f,uv,spec,points):
    _,sel=cutout(spec,p,f)
    p=np.round(regularize(p,f,sel),7)
    rings,_=loops(p,f,sel)
    rim=rings[0]
    assert len(rings)==1
    # Transition from the uneven scan edge to a regular parametric domain.
    x,y,_=spec.coords(rim)
    angles=np.unwrap(np.arctan2(y,x))
    if angles[-1]<angles[0]:
        rim=rim[::-1]
        angles=angles[::-1]
    n=len(rim)
    ideal=np.arange(n)*2*np.pi/n
    ideal+=np.median(angles-ideal)
    a=ideal.copy()
    for s in [.07,.04,.021]:
        a+=np.clip(angles-a,-s,s)
    # Keep angle order around the rim. The last few edge rows interpolate
    # towards the original xyz to preserve the shared seam.
    for j in range(5):
        a+=.25*(np.roll(a-ideal,1)+np.roll(a-ideal,-1)-2*(a-ideal))
    assert np.diff(a).min()>0
    r=np.stack([np.cos(a),np.sin(a)],axis=1)
    # A square-ish oval, matching the scan mask.
    r/=(np.abs(r)**2.4).sum(axis=1,keepdims=True)**(1/2.4)
    xy=r*np.array(spec.radii)+np.array(spec.origin[:2])
    # The outer edge keeps the exact 3D positions of the remaining skin.
    layers=10
    coords=np.vstack([xy*(1-j*.019)+np.array(spec.origin[:2])*j*.019 for j in range(layers+1)])
    centres=np.array(spec.origin[:2])
    U=np.arange(-.042,.042,.00118)
    V=np.arange(-.047,.047,.00102)
    xx,yy=np.meshgrid(U,V)
    xx[1::2]+=.00059
    local=np.column_stack([xx.ravel(),yy.ravel()])
    grid=local[(abs(local/spec.radii)**2.4).sum(axis=1)**(1/2.4)<.79]+centres
    # Increase density around the eyelids and mouth.
    project=spec.projection(points)
    tex=project(grid)
    dense=(np.linalg.norm(tex[:,None,:]-points[[468,473],:2][None,:,:],axis=2).min(axis=1)<.084)|(
        np.linalg.norm((tex-points[13,:2])*[.7,1.4],axis=1)<.075)
    extra=np.vstack([grid[dense]+off for off in ((.00059,0),(.000295,.00051),(-.000295,.00051))])
    coords=np.concatenate([coords,grid,extra])
    skin_uv=project(coords)
    # Smooth 3D anatomical depth from the triangulated landmark data. Remove
    # image-plane yaw first so the eyes lie on the same transverse line.
    width=spec.width
    depth0=np.mean(points[[468,473],2])
    tilt=(points[473,2]-points[468,2])/(points[473,0]-points[468,0])
    depth=-(points[:,2]-depth0-(points[:,0]-.51)*tilt)*width*.88
    shape=RBFInterpolator(points[:468,:2],depth[:468],smoothing=.000384,kernel='thin_plate_spline')
    z=shape(skin_uv)+spec.origin[2]-(coords[:,0]-spec.origin[0])*spec.yaw
    # Round iris surface and form the lids. These are geometry, not baked
    # highlights. No part of the old orbital surface remains underneath.
    for l,c in enumerate((468,473)):
        points2=points[c,:2]
        du,dv=((skin_uv-points2)*width).T
        d=(du/.0088)**2+(dv/.0046)**2
        z+=.00132*np.exp(-d)
        z+=.00074*np.exp(-(du/.010)**2-((dv+.00307)/.0013)**2)
        z-=.00045*np.exp(-(du/.0094)**2-((dv+.00515)/.0011)**2)
        z+=.00060*np.exp(-(du/.009)**2-((dv-.0032)/.0014)**2)
    for i,amount,h in [(13,-.00125,.00073),(14,.00017,.0007),(17,.00045,.002)]:
        x,y=((skin_uv-points[i,:2])*width).T
        z+=amount*np.exp(-(x/.015)**2-(y/h)**2)
    fit=np.column_stack([coords,z])
    distance=spec.distance(np.column_stack([coords,np.full(len(coords),spec.origin[2])]))
    # Preserve the scan's jaw, beard, tapering cheek and temple shape. Filter
    # the outer samples so the discarded eyelash orbits cannot reappear.
    old=p[np.unique(f[sel])]
    old=old[spec.distance(old)>.42]
    d,i=cKDTree(old[:,:2]).query(coords,k=15)
    w=1/(.000013+d*d)**1.4
    scan_z=(w*old[i,2]).sum(axis=1)/w.sum(axis=1)
    blend=smoothstep(.58,1.01,distance)
    fit[:,2]+=blend*(scan_z-fit[:,2])
    for j in range(layers+1):
        loc=slice(j*n,(j+1)*n)
        fit[loc]+=((rim-fit[:n]) if j==0 else seam)*((1-j/layers)**2)
        if j==0:
            seam=rim-np.column_stack([coords[:n],z[:n]+blend[:n]*(scan_z[:n]-z[:n])])
    fit[:n]=rim
    # Delaunay within the last convex contour then explicit manifold rings.
    faces=Delaunay(coords[layers*n:]).simplices+layers*n
    out=[faces]
    for j in range(layers):
        cur=np.arange(n)+j*n
        nxt=np.roll(cur,-1)
        out.extend([np.column_stack([cur,nxt,cur+n]),np.column_stack([nxt,nxt+n,cur+n])])
    faces=np.vstack(out)
    assert len(fit)*2-2-len(rim)==len(faces)
    # Projected UVs are unique on the parametric disk, including curved sides.
    mask=smoothstep(.99,.685,distance)
    mask[:n]=0.
    # Diffuse the seam across the *welded* topology, including the original
    # UV splits. This removes spikes where the scan met a grazing angle.
    shell=f[~sel]
    P=np.vstack([p,fit])
    F=np.vstack([shell,faces+len(p)])
    v,idx=np.unique(P,axis=0,return_inverse=True)
    edges=edges_of(idx[F])
    s,e=edges.T
    neighbors=sparse.csr_matrix((np.ones(len(edges)),(s,e)),shape=(len(v),len(v)))
    neighbors=neighbors+neighbors.T
    T=sparse.diags(1/np.maximum(1,np.asarray(neighbors.sum(axis=1)).ravel()))@neighbors
    # Laplace relaxation falls off on either side of the transition.
    zone=1-smoothstep(.035,.292,abs(spec.distance(v)-.96))
    zone[idx[len(p):len(p)+n]]=1
    for j in range(20):
        v+=(T@v-v)*zone[:,None]*.69
    # Small isolated surface noise at the nape and hairline.
    weight=.21+.53*smoothstep(.8,.88,v[:,1])*smoothstep(.70,1,spec.distance(v))
    for j in range(3):
        v+=(T@v-v)*weight[:,None]
        v-=(T@v-v)*.74*weight[:,None]
    P=v[idx]
    # Smooth lighting across the computational seam. Weighted geometric
    # normals for every shared point, including all of its UV copies.
    per=np.cross(P[F[:,1]]-P[F[:,0]],P[F[:,2]]-P[F[:,0]])
    per/=np.maximum(1e-12,np.linalg.norm(per,axis=1))[:,None]
    normal=np.zeros_like(v)
    for k in range(3):np.add.at(normal,idx[F[:,k]],per)
    normal/=np.maximum(1e-12,np.linalg.norm(normal,axis=1))[:,None]
    for j in range(2):
        normal+=(T@normal-normal)*(.32+.36*zone)[:,None]
        normal/=np.maximum(1e-12,np.linalg.norm(normal,axis=1))[:,None]
    return P[:len(p)],shell,P[len(p):],faces,skin_uv,mask,sel,project(p),normal[idx]

def write_piece(path,name,p,t,idx,extra):
    data=np.column_stack([p,t,extra]).astype('<f4')
    if not np.isfinite(data).all():raise ValueError('Invalid coordinates')
    data.tofile(path/(name+'.v'))
    idx.astype('<u4').tofile(path/(name+'.f'))
    print(name,len(p),'vertices',len(idx),'faces')

def build(root,name):
    p,f,t=read_glb(root/'generated'/(name+'.glb'))
    config=FACES[name]
    marks=np.array(json.loads((root/'sources/orig'/(config.reference+'.landmarks.json')).read_text()))
    p,body,face,tri,st,mask,sel,proj,normals=prepare_face(p,f,t,config,marks)
    path=root/'makers'/name
    path.mkdir(parents=True,exist_ok=True)
    normals[:len(p)].astype('<f4').tofile(path/'body.n')
    normals[len(p):].astype('<f4').tofile(path/'head.n')
    write_piece(path,'head',face,st,tri,mask)
    write_piece(path,'body',p,t,body,np.ones(len(p)))
    # Transfer the edge of the original albedo to the new UV disk offline.
    selected=np.where(sel)[0]
    data=np.column_stack([proj,p[:,2],t])
    data[f[selected]].astype('<f4').tofile(path/'boundary.bin')
    (path/'spec.json').write_text(json.dumps({'reference':config.reference,'eyes':marks[[468,473],:2].tolist()}))

if __name__=='__main__':
    for nick in sys.argv[2:]:build(Path(sys.argv[1]),nick)
