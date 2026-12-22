import * as THREE from 'three/webgpu';
import {vec2,texture,attribute,cameraPosition,mix,positionWorld,smoothstep,varying} from 'three/tsl';
import {rng} from './world-layout.ts';
import {VILLAGE_FLOOR} from './ground-village.ts';

const smooth=THREE.MathUtils.smoothstep;
function gradient(a:number,y:number,b:number){
  if(a<0)return b<0?0:b-y;
  return b<0?y-a:(b-a)*.5;
}
const trough=(a:number,y:number,b:number)=>Math.min(a,b)<0?0:a+b-2*y;
const NEAR={dry:0x76634a,leaf:0x414f36,stone:0x8f7e68,high:0x776947};
const OUTER={dry:0xb49b6e,leaf:0x596743,stone:0xb2a28b,high:0x87795e};

/**
 * One-time artistic surface colours from the measured, north-first DEM.
 * Positive z is south. A positive dz consequently faces north and favours
 * more foliage, as do hollows below their surrounding slopes. Two radii
 * prevent the 12 m samples of the local grid from turning into speckles.
 * The outer palette anticipates the existing aerial tint in balanceHorizon.
 */
function tint(position:THREE.BufferAttribute,n:number,target:THREE.BufferAttribute,bed?:THREE.Color){
  const outer=!!bed;
  const p=position.array,spacing=p[3]-p[0],r=outer?2:4;
  const palette=outer?OUTER:NEAR;
  const dry=new THREE.Color(palette.dry),leaf=new THREE.Color(palette.leaf);
  const stone=new THREE.Color(palette.stone),high=new THREE.Color(palette.high);
  const color=new THREE.Color(),v=VILLAGE_FLOOR;
  const h=(i:number)=>p[i*3+1],rand=rng(6248);
  for(let i=0;i<position.count;i++){
    const y=h(i),patch=rand()*2-1;
    if(y<0){
      if(bed)target.setXYZ(i,bed.r,bed.g,bed.b);
      continue;
    }
    const cx=i%n,cz=Math.floor(i/n);
    // Do not interpret underwater cells (including the lowered centre of the
    // outer grid) as ravines. Use a one-sided slope at a missing neighbour.
    const left=cx>0?h(i-1):-1,right=cx<n-1?h(i+1):-1;
    const north=cz>0?h(i-n):-1,south=cz<n-1?h(i+n):-1;
    const dx=gradient(left,y,right)/spacing,dz=gradient(north,y,south)/spacing;
    const slope=Math.sqrt(dx*dx+dz*dz);
    const local=(trough(left,y,right)+trough(north,y,south))/(4*spacing);
    const basin=cx>=r&&cz>=r&&cx<n-r&&cz<n-r?
      (trough(h(i-r),y,h(i+r))+trough(h(i-n*r),y,h(i+n*r)))/(4*spacing*r):local;
    const hollow=outer ? .19*local+.12*basin : .35*local+.42*basin;
    const uplands=smooth(y,110,690);
    const greens=smooth(hollow+.12*dz+.008*uplands+patch*(outer ? .005 : .018)+.004*(1-smooth(y,7,90)),-.034,.027);
    const rock=smooth(slope-.093*greens-.5*hollow,.13,.33);
    color.copy(dry).lerp(high,uplands*.8).lerp(leaf,greens).lerp(stone,rock*.84)
      .multiplyScalar(1+Math.max(-.23,Math.min(.22,-2.7*hollow+patch*.07)));
    if(outer){
      color.multiplyScalar(.76+.24*smooth(y,15,280));
      target.setXYZ(i,color.r,color.g,color.b);
    }else{
      // The extra cell leaves interpolated colours completely clear of the
      // authored floor. Keep the original shoreline and bed as well.
      const x=p[i*3],z=p[i*3+2];
      const dist=Math.max(v.x-x,x-v.x-v.width,v.z-z,z-v.z-v.depth);
      target.setXYZW(i,color.r,color.g,color.b,smooth(y,1.2,4.7+patch*1.6)*smooth(dist,spacing,spacing+80));
    }
  }
}

/** Only the albedo changes. The original geometry, UVs and PBR maps are untouched. */
export function terrainHills(geometry:THREE.PlaneGeometry,material:THREE.MeshStandardNodeMaterial,albedo:THREE.Texture){
  const pos=geometry.attributes.position as THREE.BufferAttribute;
  const field=new THREE.BufferAttribute(new Uint8Array(pos.count*4),4,true);
  tint(pos,geometry.parameters.widthSegments+1,field);
  geometry.setAttribute('hillside',field);
  const mask=attribute('hillside','vec4');
  // The first 135 m retain the close material. Interpolate the distance
  // fade from the vertices and sample only the already resident gravel.
  const start=135+Math.SQRT2*geometry.parameters.width/geometry.parameters.widthSegments, end=Math.max(390,start+1);
  const amount=varying(smoothstep(start,end,positionWorld.xz.sub(cameraPosition.xz).length()));
  // Project some vertical distance into the horizontal basis so detail
  // survives the grazing angle on the north-western shore.
  const uv=positionWorld.xz.sub(positionWorld.y.mul(vec2(3.02,3.36))).div(227);
  const detail=texture(albedo,uv).r.mul(2.95).add(.42).clamp(.48,1.32);
  material.colorNode=mix(material.colorNode as THREE.Node<'vec3'>,mask.rgb.mul(detail),amount.mul(mask.a).mul(.75));
  const info=material.userData.groundSurface;
  if(info){
    info.textureSamples++;
    info.hillside={bytes:field.array.byteLength,fadeMeters:[start,end]};
  }
}

/** One standard material keeps the harbour's existing atmospheric pass. */
export function distantHills(geometry:THREE.PlaneGeometry,bed:THREE.Color){
  const pos=geometry.attributes.position as THREE.BufferAttribute;
  const color=new THREE.BufferAttribute(new Float32Array(pos.count*3),3);
  tint(pos,geometry.parameters.widthSegments+1,color,bed);
  geometry.setAttribute('color',color);
  const map=groundCoverTint(geometry.parameters.width);
  const material=new THREE.MeshStandardMaterial({vertexColors:true,map,roughness:1,metalness:0});
  material.addEventListener('dispose',()=>map.dispose());
  return material;
}

/** Small seamless colour map. Accumulated octave weights are in linear light. */
function groundCoverTint(size:number){
  const n=256,pixels=new Uint8Array(n*n*4),field=new Float32Array(n*n);
  const rand=rng(1446582),signed=()=>rand()*2-1;
  for(const [side,weight] of [[7,8],[16,10],[43,12],[103,15]]){
    const cells=Float32Array.from({length:side*side},signed);
    for(let j=0;j<n;j++){
      const z=j*side/n,a=Math.floor(z),b=(a+1)%side,v=smooth(z-a,0,1);
      for(let i=0;i<n;i++){
        const x=i*side/n,k=Math.floor(x),l=(k+1)%side,u=smooth(x-k,0,1);
        const e=cells[a*side+k]*(1-u)+cells[a*side+l]*u;
        const f=cells[b*side+k]*(1-u)+cells[b*side+l]*u;
        field[j*n+i]+=weight*(e*(1-v)+f*v);
      }
    }
  }
  for(let i=0;i<field.length;i++){
    const v=224+field[i]*.94+signed()*15;
    pixels[4*i]=pixels[4*i+1]=pixels[4*i+2]=Math.round(Math.min(255,v));
    pixels[4*i+3]=255;
  }
  const map=new THREE.DataTexture(pixels,n,n);
  map.name='galilee-hill-tint';
  map.wrapS=map.wrapT=THREE.RepeatWrapping;map.repeat.setScalar(size/1780);
  map.minFilter=THREE.LinearMipmapLinearFilter;map.magFilter=THREE.LinearFilter;
  map.generateMipmaps=true;map.anisotropy=2;map.needsUpdate=true;
  return map;
}
