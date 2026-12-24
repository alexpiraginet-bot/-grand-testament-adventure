# mangas.py ROOT OUT.png : the colours of the street figures along the bones of each arm, from the shoulder (yellow) over the elbow (magenta) to the wrist
# (cyan), to read off where their sleeves end, for PersonSleeves.measured. Run with Blender's python.
import json,gzip,sys,struct,subprocess,numpy as np,OpenImageIO as o
F='D:/BentoLabs/00-Ferramentas/raea/desktop-0.1.8/raea/bin/ffmpeg.exe'; root=sys.argv[1]; out=sys.argv[2]
def read(m):
    d=subprocess.run([F,'-v','error','-i',root+'/public/'+m['url'],'-f','rawvideo','-pix_fmt','rgb24','-'],capture_output=True).stdout
    w=round((len(d)/3)**.5); return np.frombuffer(d,np.uint8).reshape(w,w,3)/255
P=json.load(open(root+'/src/data/portraits.json',encoding='utf8')); rows=[]
Y=np.arange(.80,.44,-.01)
for s in P:
    raw=gzip.decompress(open(root+'/public/'+s['street']['url'],'rb').read()); n,c=struct.unpack_from('<II',raw,0)
    a=np.frombuffer(raw,np.uint8,n*22,8).reshape(n,22); p=a[:,:6].copy().view('<i2')/12000; uv=a[:,6:10].copy().view('<u2')/65535
    idx=np.frombuffer(raw,'<u2',c,8+n*22).reshape(-1,3); h=s['rig']['height']; px=read(s['maps']['light']); k=px.shape[0]
    # many samples in each triangle
    r=np.random.default_rng(1); b=r.dirichlet([1,1,1],24); q=np.einsum('sk,tkd->tsd',b,p[idx]).reshape(-1,3)/h; m=np.einsum('sk,tkd->tsd',b,uv[idx]).reshape(-1,2)
    col=px[np.clip(((1-m[:,1])*k).astype(int),0,k-1),np.clip((m[:,0]*k).astype(int),0,k-1)]
    row=[]; txt=[]
    # along the arm: the line from the shoulder joint to the wrist
    for side in ((12,13,14,15),(24,25,26,27)):
        J=[np.array(s['rig']['joints'][i]['pivot'])/h for i in side[:3]]; row=[]
        u=J[1]-J[0]; l=np.linalg.norm(u); v=J[2]-J[1]; g=np.linalg.norm(v)
        t1=((q-J[0])@u)/l**2; d1=np.linalg.norm(q-J[0]-np.clip(t1,-.2,1)[:,None]*u,axis=1); t2=((q-J[1])@v)/g**2; d2=np.linalg.norm(q-J[1]-np.clip(t2,0,1.6)[:,None]*v,axis=1)
        t=np.where(d1<d2,np.clip(t1,-.2,1),1+t2); near=np.minimum(d1,d2)<.05
        for k_ in np.arange(-.15,2.45,.05):
            z=near&(abs(t-k_)<.025); cc=col[z]; row.append(np.median(cc,0) if len(cc)>3 else np.zeros(3))
        rows.append(row)
        end=J[1][1]; print(s['id'].ljust(10),'ombro y %.3f cotovelo %.3f punho %.3f'%(J[0][1],J[1][1],J[2][1]),'x %.3f %.3f %.3f'%(J[0][0],J[1][0],J[2][0]))
im=np.repeat(np.repeat(np.array(rows,np.float32),40,0),30,1).copy(); im[::40]=0; im[:,3*30::5*30*2]=[1,1,0]; im[:,23*30]=[1,0,1]; im[:,43*30]=[0,1,1]; b=o.ImageBuf(o.ImageSpec(im.shape[1],im.shape[0],3,o.FLOAT)); b.set_pixels(o.ROI(0,im.shape[1],0,im.shape[0],0,1,0,3),im); b.write(out)
