"""Build an offline image-to-3D graph for ComfyUI and save its API JSON.
Usage: python generate.py pescador pixal 1536 seed [port]  (or trellis)
Run in the workspace with input/, output/, checks/ as ComfyUI directories.
"""
import json,sys,urllib.request as http,urllib.error
from pathlib import Path
who,kind,size,seed=sys.argv[1:5]
base='http://127.0.0.1:'+(sys.argv[5] if len(sys.argv)>5 else '8197')
res=int(size)
assert who.isalnum() and kind in ['pixal','trellis']
graph={}
def add(i,kind,**inputs):
    graph[str(i)]={'class_type':kind,'inputs':inputs}
    return [str(i),0]
def at(inp,o):
    return [inp[0],o]
def sample(i,m,cond,latent,steps=12,cfg=7.5,scheduler='normal',salt=0):
    return add(i,'KSampler',model=m,positive=cond,negative=at(cond,1),latent_image=latent,seed=int(seed)+salt,
               steps=steps,cfg=cfg,sampler_name='euler',scheduler=scheduler,denoise=1.0)
remove=add(193,'LoadBackgroundRemovalModel',bg_removal_name='birefnet.safetensors')
def view(i,role):
    source=add(122+i,'LoadImage',image=who+'-'+role+'.webp')
    mask=add(192+i,'RemoveBackground',bg_removal_model=remove,image=source)
    return add(312+i,'ImageCropToMask',images=source,masks=mask,width=1024,height=1024,pad_factor=1.1,grow_mask=0,background='#000000')

image=view(0,'frente')
vision=add(15,'CLIPVisionLoader',clip_name='dino_v3_L_naf_fp32.safetensors')
if kind=='pixal':
    name='pixal3d_int8_convrot'
    # The input was created as a frontal long-lens study.
    cond=add(298,'Pixal3DConditioning',clip_vision_model=vision,image=image,camera_angle_x=20.0)
else:
    name='trellis_2_int8_convrot'
    cond=add(298,'Trellis2Conditioning',clip_vision_model=vision,image=image)
model=add(319,'UNETLoader',unet_name=name+'.safetensors',weight_dtype='default')
shapeVae=add(117,'VAELoader',vae_name='trellis_2_shape_vae_bf16.safetensors')
colorVae=add(118,'VAELoader',vae_name='trellis_2_texture_vae_bf16.safetensors')
def adjust(i,n,start,amount):
    override=add(i,'CFGOverride',model=model,cfg=1.,start_percent=start,end_percent=1.)
    return add(n,'RescaleCFG',model=override,multiplier=amount)
density=add(108,'ModelSamplingSD3',model=adjust(199,125,.667,.7),shift=5.)
shape=adjust(279,126,.769,.5)
structure=sample(3,density,cond,add(87,'EmptyTrellis2LatentStructure',batch_size=1),salt=14)
voxel=add(119,'VaeDecodeStructureTrellis2',samples=structure,vae=shapeVae,resolution='32')
guide=add(91,'Trellis2ShapeStage',positive=cond,negative=at(cond,1),voxel=voxel)
latent=sample(18,shape,guide,at(guide,2),steps=20)
enhance=add(94,'Trellis2UpsampleStage',positive=guide,negative=at(guide,1),shape_latent=latent,vae=shapeVae,target_resolution=res)
detailed=sample(23,shape,enhance,at(enhance,2),scheduler='simple')
surface=add(92,'VaeDecodeShapeTrellis',samples=detailed,vae=shapeVae)
material=add(98,'Trellis2TextureStage',positive=enhance,negative=at(enhance,1),shape_latent=detailed)
albedo=sample(12,model,material,at(material,2),cfg=1.,salt=1)
color=add(93,'VaeDecodeTextureTrellis',samples=albedo,vae=colorVae,shape_subdivides=at(surface,1))
label=f'{who}-{kind}-{res}-{seed}'
def glb(i,mesh,tag):
    file=add(i,'MeshToFile3D',mesh=mesh)
    return add(i+1,'Save3DAdvanced',model_3d=file,filename_prefix=label+'-'+tag,viewport_state='',width=1024,height=1024)
# Preserve the high-poly geometry with vertex colors even if UVs need retuning.
glb(400,add(399,'PaintMesh',mesh=surface,voxel_colors=color),'raw')
retopo=add(241,'RemeshMesh',mesh=surface,resolution=768 if res>1024 else 512,sign_mode='solid',band=1.,**{'sign_mode.qef':False,'sign_mode.fill':20.},
           project_back=.2,fix_poles=True,smooth_iters=0,drop_small_components=.004,precluster_max_verts=20000000)
reduced=add(186,'DecimateMesh',mesh=retopo,target_face_count=95000,placement_mode='midpoint')
smooth=add(238,'MeshSmoothNormals',mesh=reduced,crease_angle=180.)
uv=add(196,'UnwrapMesh',mesh=smooth,segmenter='pec',resolution=4096,padding=4,weld_distance=.0002)
maps=add(147,'BakeTextureFromVoxel',mesh=uv,voxel_colors=color,reference_mesh=surface,texture_size=4096)
normal=add(224,'BakeNormalMapFromMesh',low_poly=uv,high_poly=retopo,resolution=2048,cage_distance=.017,ignore_backfaces=True)
ao=add(233,'BakeAmbientOcclusion',low_poly=uv,high_poly=retopo,resolution=1024,samples=48,max_distance=.14,strength=.63,bias=.002)
textured=add(210,'ApplyTextureToMesh',mesh=uv,base_color=maps,roughness=at(maps,2),metallic=at(maps,1),normal_map=normal,occlusion=ao)
glb(285,add(260,'MeshSmoothNormals',mesh=textured,crease_angle=180.),'pbr')
Path('checks/'+label+'.json').write_text(json.dumps(graph,indent=2))
try:
    payload=json.dumps({'prompt':graph,'client_id':'atelier-'+who}).encode()
    reply=json.load(http.urlopen(http.Request(base+'/prompt',data=payload,headers={'Content-Type':'application/json'})))
    print(label, str(reply)[:1500])
    Path('checks/'+label+'.task').write_text(reply['prompt_id'])
except urllib.error.HTTPError as err:
    print(err.read().decode()[:2600])
    raise SystemExit(1)
