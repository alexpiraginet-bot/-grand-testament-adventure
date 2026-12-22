import * as THREE from 'three/webgpu';
import {attribute,cameraPosition,context,float,max,mix,normalMap,positionLocal,positionView,positionWorld,sin,smoothstep,texture,varying,vec2,vec3} from 'three/tsl';
import {createGroundSurface,type GroundTextures} from './ground-surface.ts';
import {CORE,HALF,FINE,SCENERY} from './galilee-land-grid.ts';

export type GalileeRoad={readonly points:readonly {x:number;z:number}[];readonly width?:number};
type Span={ax:number;az:number;bx:number;bz:number;r:number};
const GUTTER=2;

/** Paint only crossed pages, plus a filtering margin. No path mesh competing
 * with the terrain depth, and no per-fragment loop through all the routes. */
export function roadField(lines:readonly GalileeRoad[],mobile:boolean){
  return paintRoads(lines,mobile,64)??(lines.length?paintRoads(lines,mobile,192):null);
}

function paintRoads(lines:readonly GalileeRoad[],mobile:boolean,PAGE:number){
  const COUNT=HALF*2/PAGE;
  const pages=new Map<number,Span[]>();
  let segments=0;
  for(const line of lines){
    const width=line.width??4.8;
    if(!Number.isFinite(width)||width<=0)continue;
    const r=Math.min(32,width/2);
    for(let i=1;i<line.points.length;i++){
      const a=line.points[i-1],b=line.points[i];
      if(![a.x,a.z,b.x,b.z].every(Number.isFinite))continue;
      // Clip parametrically. Clamping endpoints independently would paint
      // imaginary roads along the outer border or change the route heading.
      const vx=b.x-a.x,vz=b.z-a.z;
      let lo=0,hi=1;
      for(const [p,v] of [[a.x,vx],[a.z,vz]]){
        if(!v){if(Math.abs(p)>HALF)hi=-1;continue;}
        const t0=(-HALF-p)/v,t1=(HALF-p)/v;
        lo=Math.max(lo,Math.min(t0,t1));hi=Math.min(hi,Math.max(t0,t1));
      }
      if(!(hi>lo)||!Number.isFinite(vx+vz))continue;
      const ax=a.x+vx*lo,az=a.z+vz*lo,dx=vx*(hi-lo),dz=vz*(hi-lo);
      const n=Math.ceil(Math.hypot(dx,dz)/64);
      if(!n)continue;
      segments++;
      for(let k=0;k<n;k++){
        const s={ax:ax+dx*k/n,az:az+dz*k/n,bx:ax+dx*(k+1)/n,bz:az+dz*(k+1)/n,r};
        const pad=r+8;
        const x0=Math.max(0,Math.floor((Math.min(s.ax,s.bx)+HALF-pad)/PAGE));
        const z0=Math.max(0,Math.floor((Math.min(s.az,s.bz)+HALF-pad)/PAGE));
        const x1=Math.min(COUNT-1,Math.floor((Math.max(s.ax,s.bx)+HALF+pad)/PAGE));
        const z1=Math.min(COUNT-1,Math.floor((Math.max(s.az,s.bz)+HALF+pad)/PAGE));
        for(let z=z0;z<=z1;z++)for(let x=x0;x<=x1;x++){
          const key=x+z*COUNT;
          let entries=pages.get(key);
          if(!entries){entries=[];pages.set(key,entries);}
          entries.push(s);
        }
      }
    }
  }
  if(!pages.size)return null;
  // Slot zero stays empty. An RG8 indirection cell addresses a whole page.
  const across=Math.ceil(Math.sqrt(pages.size+1));
  if(across>240)return null;
  const stride=Math.min((mobile?PAGE/2:PAGE)+2*GUTTER,Math.floor((mobile?2048:4096)/across));
  const size=stride*across,res=stride-2*GUTTER,step=PAGE/res;
  const table=new Uint8Array(COUNT*COUNT*2),coverage=new Uint8Array(size*size);
  let slot=1;
  for(const [key,spans] of pages){
    const col=slot%across,row=Math.floor(slot/across);slot++;
    table[key*2]=col;table[key*2+1]=row;
    const x0=(key%COUNT)*PAGE-HALF-GUTTER*step,z0=Math.floor(key/COUNT)*PAGE-HALF-GUTTER*step;
    const index=col*stride+row*stride*size;
    for(const {ax,az,bx,bz,r} of spans){
      const dx=bx-ax,dz=bz-az,inv=1/(dx*dx+dz*dz);
      const soft=Math.max(.72,step*.75),pad=r+soft;
      const left=Math.max(0,Math.floor((Math.min(ax,bx)-x0-pad)/step));
      const right=Math.min(stride,Math.ceil((Math.max(ax,bx)-x0+pad)/step));
      const top=Math.max(0,Math.floor((Math.min(az,bz)-z0-pad)/step));
      const bottom=Math.min(stride,Math.ceil((Math.max(az,bz)-z0+pad)/step));
      for(let j=top;j<bottom;j++)for(let i=left;i<right;i++){
        const x=x0+(i+.5)*step-ax,z=z0+(j+.5)*step-az;
        const u=Math.max(0,Math.min(1,(dx*x+dz*z)*inv));
        const px=x-dx*u,pz=z-dz*u,d=Math.sqrt(px*px+pz*pz);
        const value=1-THREE.MathUtils.smoothstep(d,r-soft,r+soft);
        const p=index+i+j*size;
        coverage[p]=Math.max(coverage[p],Math.round(255*value));
      }
    }
  }
  const lookup=new THREE.DataTexture(table,COUNT,COUNT,THREE.RGFormat);
  const atlas=new THREE.DataTexture(coverage,size,size,THREE.RedFormat);
  atlas.minFilter=atlas.magFilter=THREE.LinearFilter;
  atlas.needsUpdate=lookup.needsUpdate=true;
  return {atlas,lookup,res,stride,size,step,segments,page:PAGE,count:COUNT,pages:pages.size,bytes:table.byteLength+coverage.byteLength,
    dispose(){atlas.dispose();lookup.dispose();}};
}

export function roadMask(field:NonNullable<ReturnType<typeof roadField>>){
  const page=positionWorld.xz.add(HALF).div(field.page).clamp(0,field.count-.0001);
  const slot=texture(field.lookup,page.floor().add(.5).div(field.count)).rg.mul(255).round();
  const uv=slot.mul(field.stride).add(page.fract().mul(field.res)).add(GUTTER).div(field.size);
  return texture(field.atlas,uv).level(float(0)).r;
}

function soilLayers(maps:GroundTextures){
  const xz=positionWorld.xz;
  // Remove the repeating low-frequency cast of the photographed 2 m dirt
  // tile. World-space gravel at two scales supplies the broad variation.
  const warp=vec2(sin(xz.dot(vec2(.96,.37))),sin(xz.dot(vec2(-.46,.79)))).mul(.096);
  const uv=vec2(xz.x,xz.y.negate()).add(warp).div(2);
  const dirtMap=maps.dirtAlbedo??maps.albedo;
  const mean=texture(dirtMap,uv).level(float(dirtMap.userData.textureMax===512?6:7)).rgb;
  const dirt=texture(dirtMap,uv).rgb.add(vec3(.124,.084,.047).sub(mean).mul(.87)).max(0);
  const skew=vec2(xz.dot(vec2(.88,.475)),xz.dot(vec2(-.475,.88)));
  const mottling=texture(maps.albedo,skew.div(34)).r.mul(1.75).add(.63).clamp(.65,1.24);
  return {uv,dirt,mottling};
}

/** One road texture and one shading function on both sides of the town rim.
 * No camera-local opacity mask, depth offset or second surface. */
export function blendRoads(roads:NonNullable<ReturnType<typeof roadField>>,maps:GroundTextures,
    color:THREE.Node<'vec3'>,roughness:THREE.Node<'float'>,layers=soilLayers(maps)){
  const {dirt,mottling}=layers;
  const xz=positionWorld.xz,radius=max(xz.x.abs(),xz.y.abs());
  const distance=varying(xz.sub(cameraPosition.xz).length());
  const covered=roadMask(roads);
  const breakup=mottling.sub(.89).mul(covered).mul(covered.oneMinus()).mul(1.8);
  const wear=covered.add(breakup).clamp(0,1).mul(smoothstep(450,990,distance).oneMinus())
    .mul(smoothstep(.25,1.15,positionWorld.y)).mul(smoothstep(HALF,HALF+120,radius).oneMinus());
  const lane=dirt.mul(vec3(1.73,1.69,1.62)).mul(mottling.mul(.52).add(.48));
  return {color:mix(color,lane,wear.mul(.92)),roughness:mix(roughness,float(.86),wear)};
}

/** Match the town's gravel/sand PBR, including its UV direction. At the rim
 * the same hillside attribute is interpolated across the very same edges. */
export function landSurface(maps:GroundTextures,roads:ReturnType<typeof roadField>){
  const neutral=new THREE.DataTexture(new Uint8Array(2),1,1,THREE.RGFormat);
  neutral.needsUpdate=true;
  const material=createGroundSurface(maps,[],neutral);
  material.name='galilee-land-r17';
  const morph=attribute('landMorph','vec3');
  const range=positionLocal.xz.sub(cameraPosition.xz).length();
  const fade=smoothstep(morph.y,morph.z,range);
  material.positionNode=positionLocal.add(vec3(0,morph.x.mul(fade),0));
  const distance=varying(range);
  const xz=positionWorld.xz;
  const radius=max(xz.x.abs(),xz.y.abs());
  const outside=smoothstep(0,115,radius.sub(CORE));
  const hill=attribute('hillside','vec4');
  const macroUV=xz.sub(positionWorld.y.mul(vec2(3.02,3.36)));
  // On slopes parallel to the village projection, choose a second basis
  // instead of stretching one texel into a long streak across the ridge.
  const normal=attribute('normal','vec3');
  const singular=smoothstep(.16,.77,normal.dot(vec3(3.02,1,3.36)).abs()).oneMinus().mul(outside);
  const alternate=xz.add(positionWorld.y.mul(vec2(1.51,1.68))).div(173);
  const macro=mix(texture(maps.albedo,macroUV.div(227)).r,texture(maps.albedo,alternate).r,singular);
  const detail=macro.mul(2.95).add(.42).clamp(.48,1.32);
  const amount=varying(smoothstep(135+Math.SQRT2*FINE,390,range));
  const close=material.colorNode as THREE.Node<'vec3'>;
  const base=mix(close,hill.rgb.mul(detail),amount.mul(hill.a).mul(.75));
  const dry=hill.a.mul(outside);
  const rock=smoothstep(.12,.28,normal.xz.length());
  const layers=soilLayers(maps);
  const {uv,dirt,mottling}=layers;
  const amountSoil=rock.mul(.58).oneMinus().mul(.67);
  const soil=mix(close,dirt.mul(vec3(1.04,.99,.90)),amountSoil);
  const earth=soil.mul(hill.rgb.mul(2.25).add(vec3(.67,.78,.86)));
  const growth=smoothstep(14,132,distance).mul(.57);
  const fertile=mix(earth,hill.rgb.mul(detail),growth).mul(mottling);
  if(maps.dirtNormalRoughness){
    const relief=texture(maps.dirtNormalRoughness,uv);
    const fieldNormal:THREE.Node=normalMap(relief.rgb,vec2(.78));
    const strength=amountSoil.mul(dry);
    material.normalNode=mix(material.normalNode as THREE.Node<'vec3'>,fieldNormal as THREE.Node<'vec3'>,strength).normalize();
    material.roughnessNode=mix(material.roughnessNode as THREE.Node<'float'>,relief.a.clamp(.65,.97),strength);
  }
  const wide=texture(maps.albedo,macroUV.div(1480)).r.mul(1.2).add(.80).clamp(.74,1.22);
  const remote=mix(base,hill.rgb.mul(wide),smoothstep(480,2700,distance).mul(.72));
  let albedo=mix(base,mix(fertile,remote,amount),dry);
  if(roads){
    const paved=blendRoads(roads,maps,albedo,material.roughnessNode as THREE.Node<'float'>,layers);
    albedo=paved.color;material.roughnessNode=paved.roughness;
  }
  // The regional horizon extends past the village fog's far plane. Retain
  // the live fog colour and the exact village depth at their common rim.
  const depthScale=smoothstep(0,1550,radius.sub(CORE)).mul(.78).oneMinus();
  const distant=smoothstep(HALF,HALF+SCENERY,radius).mul(6800);
  material.contextNode=context({getViewZ:()=>positionView.z.mul(depthScale).sub(distant)});
  const air=max(smoothstep(1100,10800,distance).mul(outside).mul(.72),
    smoothstep(HALF+90,HALF+2050,radius).mul(.78));
  material.colorNode=mix(albedo,vec3(.075,.124,.168).mul(wide),air);
  material.addEventListener('dispose',()=>{neutral.dispose();roads?.dispose();});
  return material;
}
