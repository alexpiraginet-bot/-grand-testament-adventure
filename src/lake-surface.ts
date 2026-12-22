// Wind-driven capillary waves, terrain-aware swash and local contact rings.
// Artistic lake treatment, not a hydrodynamic or archaeological reconstruction.
import * as THREE from 'three/webgpu';
import {texture,positionWorld,positionLocal,vec2,vec3,mix,clamp,smoothstep,float,step,color,uniform,normalMap,cameraPosition,reflector} from 'three/tsl';
import type {Terrain} from './terrain.ts';
import {DEPTH_LIMIT,lakeDepthField,regionalShore} from './lake-ripple-depth.ts';
import {rng} from './world-layout.ts';

const horizonTints=new WeakMap<THREE.Object3D,THREE.Color>();
type LakeContacts={
  readonly time:number;
  strike:(x:number,z:number,strength:number,age:number,footstep:boolean)=>void;
  clear:()=>void;
};
const contacts=new WeakMap<THREE.Object3D,LakeContacts>();

/** Animated contact points share the lake's existing normal-map impulses.
 * Keep these handles out of userData, which is part of the QA snapshot. */
export function lakeContacts(scene:THREE.Scene){
  for(const child of scene.children){
    const driver=contacts.get(child);
    if(driver)return driver;
  }
  return null;
}

export function lakeTint(scene:THREE.Scene){
  for(const child of scene.children){
    const tint=horizonTints.get(child);
    if(tint)return tint;
  }
  return null;
}

/** The cinema MRT writes a view normal even for transparent fragments.
 * A double-sided ribbon would flip that normal on the mirrored half of
 * the wake, darkening the lake in GTAO even where foam is invisible.
 * Keep a single up-facing surface across turns, reversals and eddies. */
export function wakeSurface(geo:THREE.BufferGeometry,map:THREE.Texture){
  const pos=geo.getAttribute('position'),index=geo.getIndex()!;
  const up=new Float32Array(pos.count*3);
  for(let i=1;i<up.length;i+=3)up[i]=1;
  geo.setAttribute('normal',new THREE.BufferAttribute(up,3));
  const material=new THREE.MeshBasicMaterial({map,vertexColors:true,transparent:true,depthWrite:false,alphaTest:1/255});
  function draw(count:number){
    for(let i=0;i<count;i+=3){
      const a=index.getX(i),b=index.getX(i+1),c=index.getX(i+2);
      const x=pos.getX(a),z=pos.getZ(a);
      const ny=(pos.getZ(b)-z)*(pos.getX(c)-x)-(pos.getX(b)-x)*(pos.getZ(c)-z);
      if(ny<0){index.setX(i+1,c);index.setX(i+2,b);}
    }
    if(count){
      index.clearUpdateRanges();index.addUpdateRange(0,count);index.needsUpdate=true;
    }
    geo.setDrawRange(0,count);
  }
  return {material,draw};
}

export type LakeOptions={mobile?:boolean;reflection?:boolean};
export const LAKE_STYLE=Object.freeze({revision:'lake-r17',maximumWaveHeight:.045,
  detailSpacingDesktop:3,detailSpacingMobile:6,reflectionResolution:.45});

/** Periodic gradient field. More energy along the wind, less across it. */
export function lakeNormalPixels(size=256){
  const data=new Uint8Array(size*size*4);
  const waves=[[2,1,.5,.1],[5,2,.25,1.8],[9,4,.12,2.6],[15,7,.06,.5],
    [7,-2,.14,4.1],[21,-4,.04,2.2],[35,14,.02,5.7],
    [-8,11,.057,2.2],[11,-14,.038,3.1],[21,19,.016,1.3],[-27,13,.018,.8],
    [-19,32,.013,3.9],[32,9,.015,.2],[45,29,.009,1.3],[-31,26,.01,.5]];
  for(let y=0;y<size;y++)for(let x=0;x<size;x++){
    let nx=0,ny=0;
    for(const [kx,ky,a,phase] of waves){const v=Math.cos((x*kx+y*ky)*Math.PI*2/size+phase)*a*.065;nx-=v*kx;ny-=v*ky;}
    const l=Math.hypot(nx,ny,1),i=(y*size+x)*4;
    data[i]=Math.round((nx/l*.5+.5)*255);data[i+1]=Math.round((ny/l*.5+.5)*255);
    data[i+2]=Math.round((1/l*.5+.5)*255);data[i+3]=255;
  }
  return data;
}

/** Four isotropic turbulence scales share the normal map's spare channel.
 * The periodic boundaries remove seams as foam moves along the shore. */
function packTurbulence(data:Uint8Array,size:number){
  const random=rng(1161),rough=new Float32Array(size*size);
  for(const [n,amp] of [[4,.42],[11,.31],[29,.19],[79,.08]]){
    const samples=Float32Array.from({length:n*n},()=>random());
    for(let j=0;j<size;j++){
      const y=j*n/size,row=Math.floor(y),v=y-row,b=v*v*(3-2*v);
      const ia=row*n,ib=((row+1)%n)*n;
      for(let i=0;i<size;i++){
        const x=i*n/size,k=Math.floor(x),l=(k+1)%n,u=x-k,a=u*u*(3-2*u);
        const first=samples[ia+k]*(1-a)+samples[ia+l]*a;
        const last=samples[ib+k]*(1-a)+samples[ib+l]*a;
        rough[i+j*size]+=amp*(first*(1-b)+last*b);
      }
    }
  }
  for(let i=0;i<rough.length;i++)data[i*4+3]=Math.round(255*rough[i]);
}

// The regional lattice rides in exact 24 m steps (whole cells at both
// resolutions). The 24 m falloff starts beyond the last mirror sample.
const MIRROR_RANGE=144,HALF_PATCH=192,SHIFT=24;
const patches=[new WeakMap<Terrain,THREE.Vector2>(),new WeakMap<Terrain,THREE.Vector2>()];
const home=new THREE.Vector2(0,384);

/** Move the fine region in world coordinates. Three's temporal pass reads
 * positionGeometry for the previous frame. A shader-only translation would
 * report kilometres of false velocity at a remote harbour. This attribute
 * is uploaded only on shifts, and far corners never move. */
function shiftPatch(geometry:THREE.BufferGeometry,centre:THREE.Vector2,size:number,x:number,z:number){
  // Six metres of hysteresis prevent a camera on a rounding boundary
  // from alternating between GPU uploads while the player turns around.
  if(Math.max(Math.abs(x-centre.x),Math.abs(z-centre.y))<=SHIFT*.75)return;
  const limit=size/2-HALF_PATCH-SHIFT;
  const nextX=Math.round(THREE.MathUtils.clamp(x,-limit,limit)/SHIFT)*SHIFT;
  const nextZ=Math.round(THREE.MathUtils.clamp(z,-limit,limit)/SHIFT)*SHIFT;
  if(centre.x===nextX&&centre.y===nextZ)return;
  const position=geometry.getAttribute('position');
  for(let i=0;i<position.count;i++){
    const px=position.getX(i),pz=position.getZ(i);
    if(Math.abs(px)<size/2)position.setX(i,px+nextX-centre.x);
    if(Math.abs(pz)<size/2)position.setZ(i,pz+nextZ-centre.y);
  }
  const bounds=geometry.userData.detailBounds;
  bounds[0]=nextX-HALF_PATCH;bounds[1]=nextX+HALF_PATCH;
  bounds[2]=nextZ-HALF_PATCH;bounds[3]=nextZ+HALF_PATCH;
  centre.set(nextX,nextZ);
  position.needsUpdate=true;
}

/** Standalone town keeps its authored grid. The regional grid is centred
 * on the origin here and moved in whole-cell increments by shiftPatch. */
function grid(size:number,terrain:Terrain,mobile:boolean){
  const points=[terrain.meta.points.beach,terrain.meta.points.simao,terrain.meta.points.barco];
  const spacing=mobile?LAKE_STYLE.detailSpacingMobile:LAKE_STYLE.detailSpacingDesktop;
  if(terrain.region){
    const axis=[-size/2,...Array.from({length:1+2*HALF_PATCH/spacing},(_,i)=>i*spacing-HALF_PATCH),size/2];
    return {xs:axis,zs:axis};
  }
  const axis=(index:number)=>{
    const lower=Math.max(-size/2+1,Math.min(...points.map(p=>p[index]))-72);
    const upper=Math.min(size/2-1,Math.max(...points.map(p=>p[index]))+(index===0?120:72));
    const n=Math.max(1,Math.ceil((upper-lower)/spacing));
    return [-size/2,...Array.from({length:n+1},(_,i)=>lower+(upper-lower)*i/n),size/2];
  };
  return {xs:axis(0),zs:axis(1)};
}

/** The outer bands still cover the far lake. */
export function lakeGeometry(size:number,terrain:Terrain,mobile=false){
  const {xs,zs}=grid(size,terrain,mobile),position=new Float32Array(xs.length*zs.length*3),uv=new Float32Array(xs.length*zs.length*2),indices:number[]=[];
  for(let iz=0;iz<zs.length;iz++)for(let ix=0;ix<xs.length;ix++){
    const i=iz*xs.length+ix;position.set([xs[ix],0,zs[iz]],i*3);uv.set([xs[ix]/18,-zs[iz]/18],i*2);
    if(iz<zs.length-1&&ix<xs.length-1){const b=i+xs.length;indices.push(i,b,i+1,i+1,b,b+1);}
  }
  const geometry=new THREE.BufferGeometry();geometry.setAttribute('position',new THREE.BufferAttribute(position,3));
  geometry.setAttribute('uv',new THREE.BufferAttribute(uv,2));geometry.setIndex(indices);geometry.computeVertexNormals();
  geometry.userData.detailBounds=[xs[1],xs[xs.length-2],zs[1],zs[zs.length-2]];
  geometry.computeBoundingBox();geometry.boundingBox!.min.y=-LAKE_STYLE.maximumWaveHeight;geometry.boundingBox!.max.y=LAKE_STYLE.maximumWaveHeight;
  geometry.computeBoundingSphere();
  return geometry;
}

export function water(size:number,terrain:Terrain,options:LakeOptions={}){
  const clock=uniform(0),field=lakeNormalPixels();packTurbulence(field,256);
  const nrm=new THREE.DataTexture(field,256,256);
  nrm.wrapS=nrm.wrapT=THREE.RepeatWrapping;nrm.magFilter=THREE.LinearFilter;nrm.minFilter=THREE.LinearMipmapLinearFilter;
  nrm.generateMipmaps=true;nrm.anisotropy=options.mobile?2:8;nrm.needsUpdate=true;
  const {pixels,width,height,rows,half,outer}=lakeDepthField(terrain);
  const depthMap=new THREE.DataTexture(pixels,width,height,THREE.RGFormat);
  depthMap.minFilter=depthMap.magFilter=THREE.LinearFilter;depthMap.needsUpdate=true;
  const unpack=vec2(2*DEPTH_LIMIT*256/257,2*DEPTH_LIMIT/257);
  function bathymetry(p:THREE.Node<'vec2'>){
    const inside=step(p.abs().x.max(p.abs().y),float(half));
    const local=p.add(half).div(terrain.step).add(vec2(0,rows));
    const cell=outer?mix(clamp(p.sub(vec2(outer.x,outer.z)).div(outer.step),vec2(0),vec2(width-1,rows-1)),local,inside):local;
    const depth=texture(depthMap,cell.add(.5).div(vec2(width,height))).rg.dot(unpack).sub(DEPTH_LIMIT);
    return outer?depth:mix(float(DEPTH_LIMIT),depth,inside);
  }
  const depth=bathymetry(positionWorld.xz).add(positionWorld.y);
  const wakes=Array.from({length:options.mobile?2:4},()=>uniform(new THREE.Vector4(0,0,-10,0)));
  // A breaststroke touches both sides at once. Fade each pair before
  // the next set of hands or feet reuses these two (phone) or four slots.
  const pulseLife=options.mobile?.59:1.16;
  let latest=-1,lastX=0,lastZ=0,lastTime=-10;
  const m=new THREE.MeshPhysicalNodeMaterial({roughness:.16,metalness:0,ior:1.333,specularIntensity:options.reflection&&!options.mobile?.18:.64,transparent:true,depthWrite:false});
  m.name=LAKE_STYLE.revision;

  const uv=vec2(positionWorld.x,positionWorld.z.negate());
  const a=texture(nrm,uv.div(18).add(vec2(clock.mul(.005),clock.mul(.0018)))).xyz.mul(2).sub(1);
  const fineUV=vec2(uv.x.mul(.61).add(uv.y.mul(.7924)),uv.y.mul(.61).sub(uv.x.mul(.7924)));
  const b=texture(nrm,fineUV.div(4.6).add(vec2(clock.mul(-.008),clock.mul(.0031)))).xyz.mul(2).sub(1);
  const crossNormal=vec2(b.x.mul(.61).sub(b.y.mul(.7924)),b.x.mul(.7924).add(b.y.mul(.61)));
  const eye=cameraPosition.sub(positionWorld),distance=eye.length();
  const angle=clamp(eye.normalize().y,0,1);
  const chop=a.x.mul(.046).add(b.y.mul(.017));
  let pulse:THREE.Node<'vec2'>=vec2(0,0),froth:THREE.Node<'float'>=float(0);
  for(const packed of wakes){
    const offset=positionWorld.xz.sub(packed.xy);
    const age=clock.sub(packed.z).max(0),radius=age.mul(1.29).add(.06);
    const d=offset.length().max(.001);
    const edge=d.sub(radius).add(chop);
    const weight=smoothstep(0,.46,edge.abs()).oneMinus()
      .mul(smoothstep(0,pulseLife,age).oneMinus()).mul(packed.w);
    const slope=edge.mul(19).cos().mul(weight);
    pulse=pulse.add(vec2(offset.x,offset.y.negate()).div(d).mul(slope).mul(.48));
    froth=froth.add(weight.mul(slope.abs()));
  }
  const normal=vec3(a.xy.mul(.59).add(crossNormal.mul(.4)).add(pulse),float(1)).normalize();
  m.normalNode=normalMap(normal.mul(.5).add(.5));
  const fresnel=angle.oneMinus().pow(5).mul(.98).add(.02);
  const shallow=mix(color(0x38786c),color(0x164454),smoothstep(.13,1.7,depth));
  const body=mix(shallow,color(0x123043),smoothstep(1.7,6,depth));
  const detail=texture(nrm,fineUV.div(3.4).add(vec2(clock.mul(.022),clock.mul(-.057))));
  const noise=detail.xy.mul(2).sub(1),cloud=detail.a.sub(.5);
  const surge=uv.x.mul(1.18).add(uv.y.mul(.37)).add(clock.mul(.97)).add(cloud.mul(.71)).sin();
  const swash=depth.add(surge.mul(.014)).add(cloud.mul(.059)).add(noise.y.mul(.009));
  const lace=swash.mul(113).sub(clock.mul(1.53)).add(cloud.mul(3)).sin().smoothstep(-.13,.94);
  const foam=smoothstep(-.006,.012,swash).mul(smoothstep(.019,.087,swash).oneMinus())
    .mul(lace.add(.26)).mul(smoothstep(.26,.66,detail.a.add(noise.y.mul(.37)).add(b.x.mul(.18))));
  // High-frequency foam sits on a separate, local waterline mesh. Here
  // the moving crests mostly refract the reflection. Cut them at the shore.
  const trail=froth.mul(.31).mul(smoothstep(0,.054,depth)).add(foam.mul(.58)).clamp(0,1);
  const lens=a.y.add(b.x).add(noise.y.mul(.33)).abs().smoothstep(.01,.13).oneMinus()
    .mul(smoothstep(.13,1.4,depth).oneMinus()).mul(.28);
  m.colorNode=mix(body.mul(lens.add(1)),color(0xd8e3d7),trail);
  m.roughnessNode=mix(.11,.255,b.x.abs()).add(trail.mul(.46));
  // Optical path through the lake grows at grazing angles. Snell's law
  // bounds that path by 1.51 times the vertical depth for water (n=4/3).
  // Half the bed light survives a 0.5 m path in this artistic treatment.
  const cosine=angle.mul(angle).mul(.5625).add(.4375).sqrt();
  const loss=depth.max(0).mul(-2).div(cosine).exp2().oneMinus();
  const extinction=loss.max(smoothstep(-.03,1.36,depth));
  m.opacityNode=mix(mix(.055,.945,extinction),float(.97),fresnel)
    .mul(smoothstep(-.008,.045,depth)).add(trail).clamp(0,1);

  // Small vertex undulation in the detailed shore mesh. Its outer edge is flat,
  // so enormous far-field triangles never interpolate waves across the map.
  const geometry=lakeGeometry(size,terrain,options.mobile);
  const [x0,x1,z0,z1]=geometry.userData.detailBounds as number[];
  const centre=uniform(new THREE.Vector2());
  const patch=patches[options.mobile?1:0];
  if(terrain.region){
    shiftPatch(geometry,centre.value,size,home.x,home.y);
  }
  const xz=positionLocal.xz;
  const localXZ=terrain.region?xz.sub(centre):xz;
  const window=smoothstep(x0,x0+24,localXZ.x).mul(smoothstep(x1-24,x1,localXZ.x).oneMinus())
    .mul(smoothstep(z0,z0+24,localXZ.y)).mul(smoothstep(z1-24,z1,localXZ.y).oneMinus());
  const vDepth=bathymetry(xz);
  const wave=xz.x.mul(.54).add(xz.y.mul(.21)).sub(clock.mul(1.1)).sin().mul(.028)
    .add(xz.x.mul(-.29).add(xz.y.mul(.41)).sub(clock.mul(.77)).sin().mul(.017))
    .mul(window).mul(smoothstep(-.08,.083,vDepth).mul(.61).add(.39));
  m.positionNode=vec3(xz.x,wave,xz.y);

  const mesh=new THREE.Mesh(geometry,m);mesh.name=LAKE_STYLE.revision;
  if(terrain.region)patch.set(terrain,centre.value);
  mesh.receiveShadow=true;mesh.renderOrder=2;
  // One non-recursive mirror pass. Mobile skips the offscreen render.
  const reflection=options.reflection&&!options.mobile?reflector({resolutionScale:LAKE_STYLE.reflectionResolution,bounces:false,samples:0}):null;
  const horizon=uniform(new THREE.Color(0x657f93));
  horizonTints.set(mesh,horizon.value);
  if(reflection){
    reflection.target.rotation.x=-Math.PI/2;mesh.add(reflection.target);
    // The mirror may keep its last image for a frame (see alternatePasses).
    const mirror=reflection.reflector as unknown as {hasOutput:boolean;updateBefore(frame:unknown):boolean|undefined};
    const draw=mirror.updateBefore;
    mirror.updateBefore=function(frame){
      if(mesh.userData.holdMirror&&this.hasOutput)return;
      return draw.call(this,frame);
    };
    const offset=normal.xy.mul(vec2(.042,.069)).div(distance.mul(.031).add(1));
    reflection.uvNode=reflection.uvNode!.add(offset);
    const amount=fresnel.mul(.78).add(.087).mul(trail.oneMinus());
    m.colorNode=m.colorNode.mul(amount.oneMinus());
    const haze=smoothstep(47,MIRROR_RANGE,distance);
    const reflected=mix(reflection.rgb.mul(vec3(.53,.65,.76)),horizon,haze);
    m.emissiveNode=reflected.mul(amount);
  }
  const diagnostics={revision:LAKE_STYLE.revision,triangles:mesh.geometry.index!.count/3,
    maxWaveHeight:LAKE_STYLE.maximumWaveHeight,reflection:!!reflection,mirrorActive:!!reflection,reflectionResolution:reflection?LAKE_STYLE.reflectionResolution:0,
    textureBytes:256*256*4+pixels.byteLength,clock:0,steps:0,contacts:0,
    regionalDepth:!!outer,patch:terrain.region?centre.value:null};
  mesh.userData.lakeSurface=diagnostics;
  function clear(){
    for(const wake of wakes)wake.value.w=0;
    latest=-1;lastTime=-10;
  }
  function strike(x:number,z:number,strength:number,age:number,footstep:boolean){
    if(!Number.isFinite(x+z+strength+age)||strength<=0||age<0||age>pulseLife||terrain.heightAt(x,z)>=0)return;
    latest=(latest+1)%wakes.length;
    wakes[latest].value.set(x,z,clock.value-age,Math.min(1,strength));
    diagnostics.contacts++;
    if(footstep)diagnostics.steps++;
  }
  contacts.set(mesh,{get time(){return clock.value;},strike,clear});
  if(reflection){
    // The mirror contribution fades completely at 144 m. When even the
    // nearest coastline sample is farther (including the grid margin), turn
    // the plane away so Three's reflector skips the offscreen scene pass.
    // Use the actual camera, including elevated photo/QA camera overrides.
    const eye=new THREE.Vector3(),regional=outer?regionalShore(terrain,MIRROR_RANGE):null;
    mesh.onBeforeRender=(_renderer,_scene,camera)=>{
      eye.setFromMatrixPosition(camera.matrixWorld);
      const closest=MIRROR_RANGE+terrain.step*2;
      const visible=eye.y<MIRROR_RANGE+LAKE_STYLE.maximumWaveHeight&&(
        regional?regional(eye.x,eye.z):terrain.heightAt(eye.x,eye.z)<=0||
          terrain.meta.shoreline.some(([x,z])=>(eye.x-x)**2+(eye.z-z)**2<=closest*closest));
      if(visible===diagnostics.mirrorActive)return;
      diagnostics.mirrorActive=visible;
      reflection.target.rotation.x=(visible?-1:1)*Math.PI/2;
      reflection.target.updateMatrixWorld(true);
    };
  }
  m.addEventListener('dispose',()=>{
    contacts.delete(mesh);
    if(patch.get(terrain)===centre.value)patch.delete(terrain);
    nrm.dispose();depthMap.dispose();reflection?.dispose();
  });
  function update(t:number,player?:{x:number;z:number},speed=0){
    if(!Number.isFinite(t))return;
    if(terrain.region&&player&&Number.isFinite(player.x)&&Number.isFinite(player.z)){
      shiftPatch(geometry,centre.value,size,player.x,player.z);
    }
    if(t===diagnostics.clock)return;
    if(t<diagnostics.clock)clear();
    clock.value=t;diagnostics.clock=t;
    if(player&&speed>.13&&t-lastTime>=.16){
      const {x,z}=player,bottom=terrain.heightAt(x,z);
      if(bottom>=0||bottom<-.56)return;
      if(t-lastTime<.72&&Math.hypot(x-lastX,z-lastZ)<.38)return;
      strike(x,z,.32+speed*.29,0,true);
      lastX=x;lastZ=z;lastTime=t;
    }
  }
  return {mesh,update};
}

/** Analytic open-water swell at a lattice vertex. */
export function lakeElevation(x:number,z:number,t:number) {
  return .028*Math.sin(.54*x+.21*z-1.1*t)+.017*Math.sin(-.29*x+.41*z-.77*t);
}

export type WaveSample=typeof lakeElevation;

/** Interpolate the same triangle as the GPU. In particular, the wider phone
 * lattice must not make hulls bob faster than the visible water. Amplitudes
 * and per-frame vertex evaluations are shared by neighbouring float points. */
export function lakeSampler(terrain:Terrain,mobile:boolean):WaveSample{
  const {xs,zs}=grid(terrain.size,terrain,mobile);
  const patch=patches[mobile?1:0];
  let cx=0,cz=0;
  const x0=xs[1],x1=xs[xs.length-2],z0=zs[1],z1=zs[zs.length-2];
  const scaleX=(xs.length-3)/(x1-x0),scaleZ=(zs.length-3)/(z1-z0);
  const cache=new Map<number,{amplitude:number;height:number;time:number}>();
  const smooth=THREE.MathUtils.smoothstep;
  const vertex=(i:number,j:number,t:number)=>{
    const id=i+j*xs.length,x=xs[i]+cx,z=zs[j]+cz;
    let point=cache.get(id);
    if(!point){
      const amplitude=smooth(xs[i],x0,x0+24)*(1-smooth(xs[i],x1-24,x1))*
        smooth(zs[j],z0,z0+24)*(1-smooth(zs[j],z1-24,z1))*
        (.39+.61*smooth(-terrain.heightAt(x,z),-.08,.083));
      point={amplitude,height:0,time:NaN};cache.set(id,point);
    }
    if(point.time!==t){
      point.height=lakeElevation(x,z,t)*point.amplitude;point.time=t;
    }
    return point.height;
  };
  return (x,z,t)=>{
    if(terrain.region){
      const centre=patch.get(terrain)??home;
      if(cx!==centre.x||cz!==centre.y){
        cx=centre.x;cz=centre.y;cache.clear();
      }
      x-=cx;z-=cz;
    }
    if(x<=x0||x>=x1||z<=z0||z>=z1)return 0;
    const gx=1+(x-x0)*scaleX,gz=1+(z-z0)*scaleZ;
    const i=Math.floor(gx),j=Math.floor(gz),u=gx-i,v=gz-j;
    const b=vertex(i+1,j,t),c=vertex(i,j+1,t);
    return u+v<=1
      ?vertex(i,j,t)*(1-u-v)+b*u+c*v
      :vertex(i+1,j+1,t)*(u+v-1)+b*(1-v)+c*(1-u);
  };
}
