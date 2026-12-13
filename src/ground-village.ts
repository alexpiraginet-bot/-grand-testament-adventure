import * as THREE from 'three/webgpu';
import {districtStreets} from './districts.ts';
import {buildingPoint,type Obstacle,type Segment} from './world-layout.ts';

// Covers the streets, western shore and all mission endpoints with a border
// wider than the gravel transition. Coordinates in metres, +Z south.
export const VILLAGE_FLOOR=Object.freeze({x:-432,z:-176,width:608,depth:768});
const zone=VILLAGE_FLOOR;
type Root={x:number;z:number;r:number};
const fade=(from:number,to:number,d:number)=>{
  if(d>=to)return 0;
  if(d<=from)return 1;
  const t=(d-from)/(to-from);
  return 1-t*t*(3-2*t);
};

/**
 * Rasterise stable, measured footprints once. Red encodes soil coverage
 * [0..127], then the worn road edge [128..255] over a 2.4 m band. Green
 * records ambient shelter at the foot of permanent walls and tree roots.
 * The field is linear RG8, sampled once instead of visiting every street in
 * every terrain fragment. It never drives height, physics or navigation.
 */
export function villageFloor(routes:readonly Segment[],low:boolean){
  const ppm=low?2:3,step=1/ppm,width=zone.width*ppm,height=zone.depth*ppm;
  const pixels=new Uint8Array(2*width*height);
  const map=new THREE.DataTexture(pixels,width,height,THREE.RGFormat,THREE.UnsignedByteType);
  map.name='ground-village-wear';
  map.minFilter=THREE.LinearMipmapLinearFilter;map.magFilter=THREE.LinearFilter;
  map.generateMipmaps=true;
  // Keep a neutral border. Clamping at a distant hill must never repeat a
  // footprint which happens to meet the edge of the baked field.
  const px=(x:number)=>Math.max(1,Math.min(width-1,Math.floor((x-zone.x)*ppm)));
  const pz=(z:number)=>Math.max(1,Math.min(height-1,Math.floor((z-zone.z)*ppm)));

  function path(s:Segment,core:number,outer:number){
    const {ax,az,bx,bz,r}=s;
    if(r<=0||![ax,az,bx,bz,r].every(Number.isFinite))return;
    const dx=bx-ax,dz=bz-az,inv=1/Math.max(1e-6,dx*dx+dz*dz);
    const pad=r+outer;
    const left=px(Math.min(ax,bx)-pad),right=px(Math.max(ax,bx)+pad+step);
    const top=pz(Math.min(az,bz)-pad),bottom=pz(Math.max(az,bz)+pad+step);
    for(let j=top;j<bottom;j++){
      const z=zone.z+(j+.5)*step-az;
      for(let i=left,k=(j*width+left)*2;i<right;i++,k+=2){
        const x=zone.x+(i+.5)*step-ax;
        const t=Math.max(0,Math.min(1,(x*dx+z*dz)*inv));
        const u=x-dx*t,v=z-dz*t;
        const d=Math.sqrt(u*u+v*v)-r;
        if(d>=outer)continue;
        const value=d<1.2?Math.min(255,128+(1.2-d)*127/2.4):127*fade(core,outer,d);
        if(pixels[k]<value)pixels[k]=Math.round(value);
      }
    }
  }

  function footprint(b:Obstacle,wall:boolean){
    const {x,z,hx,hz}=b;
    const c=Math.cos(b.rot),s=Math.sin(b.rot);
    const fadeOut=wall?8:1.25,reach=wall?1.42:.85;
    const rx=Math.abs(c)*hx+Math.abs(s)*hz+fadeOut,rz=Math.abs(s)*hx+Math.abs(c)*hz+fadeOut;
    if(x+rx<=zone.x||z+rz<=zone.z||x-rx>=zone.x+zone.width||z-rz>=zone.z+zone.depth)return;
    const left=px(x-rx),right=px(x+rx+step),top=pz(z-rz),bottom=pz(z+rz+step);
    for(let j=top;j<bottom;j++){
      const dz=zone.z+(j+.5)*step-z;
      for(let i=left,k=(j*width+left)*2;i<right;i++,k+=2){
        const dx=zone.x+(i+.5)*step-x;
        const u=Math.max(0,Math.abs(dx*c-dz*s)-hx),v=Math.max(0,Math.abs(dx*s+dz*c)-hz);
        const d=Math.sqrt(u*u+v*v);
        if(wall&&pixels[k]<127){
          const soil=127*fade(2.3,fadeOut,d);
          if(soil>pixels[k])pixels[k]=Math.round(soil);
        }
        if(d<reach){
          const shade=(wall?255:194)*(1-d/reach)**2;
          if(shade>pixels[k+1])pixels[k+1]=Math.round(shade);
        }
      }
    }
  }

  for(const s of routes)path(s,24,42);
  for(const s of districtStreets)path(s,4,13);
  // The inhabited street extends a little way behind the player's spawn.
  path({ax:-9.46,az:26.24,bx:-9.1,bz:35.1,r:1.12},3,7);
  map.needsUpdate=true;

  function bindVillage(boxes:readonly Obstacle[],doors:readonly Obstacle[],roots:readonly Root[]){
    for(const b of boxes){
      const wall=b.hx>=2&&b.hz>=2;
      if(wall||b.hx>.59||b.hz>.59)footprint(b,wall);
    }
    for(const b of doors){
      const a=buildingPoint(b,0,-b.hz),end=buildingPoint(b,0,b.hz+1.43);
      path({ax:a.x,az:a.z,bx:end.x,bz:end.z,r:Math.min(.78,b.hx*.85)},1.28,2.44);
    }
    for(const root of roots)footprint({x:root.x,z:root.z,hx:root.r,hz:root.r,rot:0},false);
    map.needsUpdate=true;
  }
  return {map,bindVillage};
}
