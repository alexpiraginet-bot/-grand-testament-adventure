# pele.py ROOT : brightness of the skin of the limbs in the texture of each street figure against that of the face, linear, for
# GTACore/Fair/Cloth.swift. Run with Blender's python (numpy).
import json,gzip,sys,struct,subprocess,numpy as np
F='D:/BentoLabs/00-Ferramentas/raea/desktop-0.1.8/raea/bin/ffmpeg.exe'
root=sys.argv[1]
def read(m):
    z=m['size']; d=subprocess.run([F,'-v','error','-i',root+'/public/'+m['url'],'-f','rawvideo','-pix_fmt','rgb24','-'],capture_output=True).stdout
    w=round((len(d)/3)**.5); a=np.frombuffer(d,np.uint8).reshape(w,w,3)/255; return np.where(a<=.04045,a/12.92,((a+.055)/1.055)**2.4)
L=np.array([.2126,.7152,.0722])
def says(c,w):
    lum=c@L; o=np.argsort(lum); cw=np.cumsum(w[o])/w.sum(); return ' '.join('%.3f'%lum[o][min(np.searchsorted(cw,t),len(o)-1)] for t in (.1,.5,.9)),(c*w[:,None]).sum(0)/w.sum()
for s in json.load(open(root+'/src/data/portraits.json',encoding='utf8')):
    raw=gzip.decompress(open(root+'/public/'+s['street']['url'],'rb').read()); n,c=struct.unpack_from('<II',raw,0)
    a=np.frombuffer(raw,np.uint8,n*22,8).reshape(n,22); p=a[:,:6].copy().view('<i2')/12000; uv=a[:,6:10].copy().view('<u2')/65535
    idx=np.frombuffer(raw,'<u2',c,8+n*22).reshape(-1,3); h=s['rig']['height']; q=p[idx].mean(1)/h; m=uv[idx].mean(1)
    area=np.linalg.norm(np.cross(p[idx[:,1]]-p[idx[:,0]],p[idx[:,2]]-p[idx[:,0]]),axis=1); px=read(s['maps']['light']); k=px.shape[0]
    col=px[np.clip(((1-m[:,1])*k).astype(int),0,k-1),np.clip((m[:,0]*k).astype(int),0,k-1)]; hue=col[:,0]/(col.sum(1)+1e-4)
    x=abs(q[:,0]); y=q[:,1]; face=read(s['maps']['smallFace']); f=face[int(.45*len(face)):int(.6*len(face)),int(.36*len(face)):int(.64*len(face))].reshape(-1,3)
    print(s['id'].ljust(10),'rosto',says(f,np.ones(len(f)))[0],end=' ')
    for name,on in (('maos',(x>.2)&(y<.7)),('bracos',(x>.13)&(x<.2)&(y>.45)&(y<.72)),('pernas',(y>.06)&(y<.24)&(x<.13))):
        if on.sum()>8: t,c=says(col[on],area[on]); print('|',name,t,'r/s %.2f'%(hue[on]*area[on]/area[on].sum()).sum(),end=' ')
    print()
