# roupas.py ROOT : mean linear colour of the cloth in the texture of each figure of the streets, for GTACore/Fair/Cloth.swift.
# Run with Blender's python (numpy). The dyed part is found as `dyeStrength` of GTACore/PersonMesh.swift finds it.
import json,gzip,sys,struct,numpy as np
import subprocess
F='D:/BentoLabs/00-Ferramentas/raea/desktop-0.1.8/raea/bin/ffmpeg.exe'
root=sys.argv[1]
def ss(x,a,b):
    t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
for k,s in enumerate(json.load(open(root+'/src/data/portraits.json',encoding='utf8'))):
    raw=gzip.decompress(open(root+'/public/'+s['street']['url'],'rb').read()); n,c=struct.unpack_from('<II',raw,0)
    a=np.frombuffer(raw,np.uint8,n*22,8).reshape(n,22); p=a[:,:6].copy().view('<i2')/12000; uv=a[:,6:10].copy().view('<u2')/65535
    idx=np.frombuffer(raw,'<u2',c,8+n*22).reshape(-1,3)
    h=s['rig']['height']; male=s['rig']['male']; x=abs(p[:,0])/h; y=p[:,1]/h; z=p[:,2]/h
    sl=1-ss(x,.105,.145)*(1-ss(y,.682 if male else .598,.72 if male else .636)); col=1-ss(y,.795 if male else .776,.832)
    fr=ss(z,-.073,-.046); veil=1 if male else fr+(1-fr)*(1-ss(y,.56,.726)); st=ss(y,.304 if male else .11,.35 if male else .16)*col*sl*veil
    z_=s['maps']['light']['size']; px=np.frombuffer(subprocess.run([F,'-v','error','-i',root+'/public/'+s['maps']['light']['url'],'-f','rawvideo','-pix_fmt','rgb24','-'],capture_output=True).stdout,np.uint8).reshape(z_,z_,3)/255.; lin=np.where(px<.04045,px/12.92,((px+.055)/1.055)**2.4)
    area=np.linalg.norm(np.cross(p[idx[:,1]]-p[idx[:,0]],p[idx[:,2]]-p[idx[:,0]]),axis=1); m=uv[idx].mean(1); w=area*(st[idx].mean(1)>.6)
    col=lin[np.clip(((1-m[:,1])*px.shape[0]).astype(int),0,px.shape[0]-1),np.clip((m[:,0]*px.shape[1]).astype(int),0,px.shape[1]-1)]
    mean=(col*w[:,None]).sum(0)/w.sum(); lum=col@[.2126,.7152,.0722]; o=np.argsort(lum); cw=np.cumsum(w[o])/w.sum(); q=[lum[o][np.searchsorted(cw,t)] for t in (.1,.5,.9)]
    share=lin[...,0]/np.maximum(lin.sum(-1),1e-4); key=(share>.72)&(lin.sum(-1)>.02)
    print(s['id'],male,'vermelho %.3f'%key.mean(),(lin[key]@[.2126,.7152,.0722]).mean().round(4) if key.any() else '','media',mean.round(4),'lum 10/50/90',np.round(q,4))
