import * as THREE from 'three/webgpu';
import {mergeGeometries} from 'three/addons/utils/BufferGeometryUtils.js';
import {rng} from './world-layout.ts';
import {smallPlant,treeMeshes} from './grove-shapes.ts';
import {textures} from './grove-textures.ts';
import {softTexture} from './village-furnishings.ts';

const TAU=2*Math.PI;
type Surface = [THREE.BufferGeometry,THREE.Material];

/** Far crowns use fixed intersecting clusters from the same botanical atlas.
 * They never turn with the camera. Real branches take over at closer ranges. */
function skyline(palm:boolean){
  const p:number[]=[],uv:number[]=[],tint:number[]=[],idx:number[]=[];
  const count=palm?10:6;
  for(let i=0;i<count;i++){
    const a=TAU*i/count,c=Math.cos(a),s=Math.sin(a);
    const v=p.length/3;
    for(let k=0;k<=1;k++)for(let j=0;j<=1;j++){
      const w=(j-.5)*(palm?2.43:4.44),d=palm?k*3.4:(k?1.71:.07);
      const y=palm?6.99+k*(i%2===0?-1.31:1.34):1.44+k*(3.48+.38*Math.cos(5*a));
      p.push(d*c-s*w+(palm?.45:0),y,d*s+c*w);
      uv.push(...(palm?[.006+.487*k,.004+.242*j]:[.008+.234*j,.256+.235*k]));
      const t=k?1.08:.71;tint.push(t,t,t*.94);
    }
    idx.push(v,v+1,v+3,v,v+3,v+2);
  }
  const leaves=new THREE.BufferGeometry();
  leaves.setAttribute('position',new THREE.Float32BufferAttribute(p,3));
  leaves.setAttribute('uv',new THREE.Float32BufferAttribute(uv,2));
  leaves.setAttribute('color',new THREE.Float32BufferAttribute(tint,3));
  leaves.setIndex(idx);leaves.computeVertexNormals();leaves.computeBoundingSphere();
  const h=palm?7.4:2.8;
  const bark=new THREE.CylinderGeometry(.14,palm?.24:.41,h,4,1,true).translate(0,h/2-.22,0);
  const b=bark.attributes.position;
  if(palm)for(let i=0;i<b.count;i++)b.setX(i,b.getX(i)+.45*b.getY(i)/h);
  bark.setAttribute('color',new THREE.Float32BufferAttribute(new Float32Array(b.count*3).fill(.84),3));
  return {bark,leaves};
}

/** Cluster a handful of shorter shoots around an existing central plant.
 * Their physical tilt and wind stay on the same basis and clock. */
function clump(name:'grass'|'bush',center:THREE.BufferGeometry,mobile:boolean){
  const bush=name==='bush',random=rng(bush?50974:37051);
  const child=smallPlant(name,'lane'),parts=[center];
  const count=bush?(mobile?2:3):(mobile?5:10);
  for(let i=0;i<count;i++){
    const a=2.4*i+random()*.27,d=.42+(bush?.61:1.22)*random();
    const width=.53+.38*random(),height=.36+.51*random();
    const p=child.clone().scale(width,height,width).rotateY(random()*TAU);
    p.translate(Math.cos(a)*d,-.014,Math.sin(a)*d);
    const light=.75+.38*random(),col=p.attributes.color;
    for(let j=0;j<col.count;j++)col.setXYZ(j,col.getX(j)*light,col.getY(j)*light,col.getZ(j)*light);
    parts.push(p);
  }
  const result=mergeGeometries(parts);
  result.computeBoundingSphere();
  child.dispose();for(let i=1;i<parts.length;i++)parts[i].dispose();
  return result;
}

/** Broken faces and a weathered cap. Map each facet along its widest
 * projection, so vertical faces retain the grains of the mineral. */
function basalt(course:boolean,detailed:boolean){
  const pos:number[]=[],color:number[]=[],uv:number[]=[];
  const random=rng(course?235463:422399);
  const count=course?10:detailed?11:1;
  type Point=[number,number,number,number];
  function face(a:Point,b:Point,c:Point){
    const light=.92+.14*random();
    const dx=b[0]-a[0],dy=b[1]-a[1],dz=b[2]-a[2];
    const sx=c[0]-a[0],sy=c[1]-a[1],sz=c[2]-a[2];
    const nx=Math.abs(dy*sz-dz*sy),ny=Math.abs(dz*sx-dx*sz),nz=Math.abs(dx*sy-dy*sx);
    for(const [x,y,z,f] of [a,b,c]){
      pos.push(x,y,z);
      if(ny>=nx&&ny>=nz)uv.push(x,z);else if(nx>=nz)uv.push(z,y);else uv.push(x,y);
      const t=f*light;
      color.push(t*.154,t*.142,t*.127);
    }
  }
  for(let i=0;i<count;i++){
    const chip=!course&&i>0,sides=course||chip?6:detailed?17:7;
    const a=i*2.39996,spread=chip?.83+.43*random():0;
    const cx=course?(i-4.5)*.38+(random()-.5)*.04:Math.cos(a)*spread;
    const cz=course?(random()-.5)*.16:Math.sin(a)*spread;
    const size=course?.19+random()*.059:chip?.058+random()*.122:1;
    const rise=course?.8+.49*random():chip?.62+.26*random():1;
    const rot=random()*TAU;
    const levels=course||chip?[[-.42,.84,.36],[.22,1,.77],[.68,.71,1.11]]:
      detailed?[[-.33,.74,.27],[.03,.93,.62],[.19,1,.87],[.55,.89,.96],[.69,.68,1.03],[.76,.38,1.08]]:
        [[-.33,.95,.32],[.61,.77,1.04]];
    let prev:Point[]=[];
    for(const [y,r,tone] of levels){
      const next:Point[]=[];
      for(let j=0;j<sides;j++){
        const angle=j*TAU/sides+rot+random()*.11;
        const d=size*r*(.84+random()*.16+.09*Math.cos(angle*3));
        const h=size*rise*(y+random()*.086+Math.sin(angle-.52)*.087);
        next.push([cx+d*Math.cos(angle)+size*y*.12,h,cz+d*Math.sin(angle),tone]);
      }
      if(prev.length)for(let j=0;j<sides;j++){
        const k=(j+1)%sides;
        face(prev[j],next[j],next[k]);face(prev[j],next[k],prev[k]);
      }
      prev=next;
    }
    for(let j=0;j<sides;j++)face([cx,size*rise*.85,cz,1.1],prev[(j+1)%sides],prev[j]);
  }
  const g=new THREE.BufferGeometry();
  g.setAttribute('position',new THREE.Float32BufferAttribute(pos,3));
  g.setAttribute('color',new THREE.Float32BufferAttribute(color,3));
  g.setAttribute('uv',new THREE.Float32BufferAttribute(uv,2));
  g.computeVertexNormals();g.computeBoundingSphere();
  return g;
}

function mineral(){
  const n=128,data=new Uint8Array(n*n*4),r=rng(9876);
  const cells=Float32Array.from({length:n*n},()=>r()-.5);
  function noise(x:number,y:number,period:number){
    const a=x*period/n,b=y*period/n,i=Math.floor(a),j=Math.floor(b),u=a-i,v=b-j;
    const l=(i+1)%period,k=(j+1)%period;
    return (cells[j*n+i]*(1-u)+cells[j*n+l]*u)*(1-v)+(cells[k*n+i]*(1-u)+cells[k*n+l]*u)*v;
  }
  for(let j=0;j<n;j++)for(let i=0;i<n;i++){
    const u=i*TAU/n,v=j*TAU/n;
    const seam=Math.sin(u*3-v*5+.74*Math.sin(v*5+u)+.23*Math.sin(u*9+v*17));
    const shade=170+59*noise(i,j,7)+68*noise(i,j,27)+52*noise(i,j,56)+61*cells[j*n+i];
    const light=Math.round(Math.min(255,shade+Math.max(0,1-Math.abs(seam)*11)*48));
    data.set([light,light,light,255],(j*n+i)*4);
  }
  const map=new THREE.DataTexture(data,n,n);
  map.wrapS=map.wrapT=THREE.RepeatWrapping;
  map.magFilter=THREE.LinearFilter;map.minFilter=THREE.LinearMipmapLinearFilter;
  map.generateMipmaps=true;map.needsUpdate=true;
  return map;
}

export function groveResources(scene:THREE.Scene,mobile:boolean){
  const owned=new Set<{dispose():void}>(),ready:Promise<void>[]=[];
  const keep=<T extends {dispose():void}>(o:T)=>{owned.add(o);return o;};
  const core=scene.children.find(g=>typeof g.userData.treeBlocked==='function');
  const shared=new Map<string,THREE.InstancedMesh[]>();
  for(const group of core?.children??[]){
    if(group.name.startsWith('grove-'))shared.set(group.name.slice(6),group.children as THREE.InstancedMesh[]);
  }
  // The game already owns these maps and the high, medium and ridge
  // silhouettes. The independent preview can also run without the village.
  function load(key:typeof textures[number][0],w:number){
    const map=keep(new THREE.Texture());
    if(!key.endsWith('-normal'))map.colorSpace=THREE.SRGBColorSpace;
    if(key!=='leaf')map.wrapS=map.wrapT=THREE.RepeatWrapping;
    map.anisotropy=mobile?2:4;
    if(typeof document!=='undefined'){
      const source=textures.find(t=>t[0]===key&&t[1]===(mobile?w/2:w))!;
      ready.push(new THREE.ImageLoader().loadAsync(import.meta.env.BASE_URL+'grove/'+source[2]).then(im=>{
        if(owned.has(map)){map.image=im;map.needsUpdate=true;}
      }));
    }
    return map;
  }
  const localFoliage=shared.has('olive')?null:load('leaf',2048);
  function foliage(near:boolean){
    const trees=shared.get('olive');
    if(trees)return trees[near?1:3].material as THREE.Material;
    return keep(new THREE.MeshStandardMaterial({map:localFoliage,vertexColors:true,side:THREE.DoubleSide,
      roughness:.86,alphaTest:near?.36:.235}));
  }
  const close=foliage(true),far=foliage(false);
  function bark(kind:'olive'|'palm'){
    const pool=shared.get(kind);
    if(pool)return pool[0].material as THREE.Material;
    const w=kind==='olive'?1024:512;
    return keep(new THREE.MeshStandardMaterial({map:load(kind+'-colour' as 'olive-colour'|'palm-colour',w),
      normalMap:load(kind+'-normal' as 'olive-normal'|'palm-normal',w),roughness:.92,vertexColors:true}));
  }
  const trunks={olive:bark('olive'),palm:bark('palm')};
  function tree(kind:'olive'|'palm',level:number):Surface[]{
    const refs=shared.get(kind);
    if(level<3&&refs)return refs.slice(2*level,2*level+2).map(m=>[m.geometry,m.material as THREE.Material]);
    const geometry=level===3?skyline(kind==='palm'):treeMeshes(kind,(['detail','lane','ridge'] as const)[level]);
    return [[keep(geometry.bark),trunks[kind]],[keep(geometry.leaves),level?far:close]];
  }
  const mineralMap=keep(mineral());
  const stone=keep(new THREE.MeshStandardMaterial({map:mineralMap,bumpMap:mobile?null:mineralMap,
    bumpScale:.024,vertexColors:true,roughness:.93}));
  const shade=keep(new THREE.MeshBasicMaterial({map:keep(softTexture()),transparent:true,opacity:.62,
    color:0x21170e,depthWrite:false,polygonOffset:true,polygonOffsetFactor:-1,polygonOffsetUnits:-1,toneMapped:false}));
  function other(kind:'brush'|'oats'|'basalt'|'course'|'contact',level:number):Surface[]{
    if(kind==='contact')return [[keep(new THREE.PlaneGeometry(1,1).rotateX(-Math.PI/2)),shade]];
    if(kind==='basalt'||kind==='course')return [[keep(basalt(kind==='course',level===0)),stone]];
    const name=kind==='oats'?'grass':'bush',m=shared.get(name)?.[level];
    const center=m?.geometry??smallPlant(name,level?'lane':'detail');
    const geometry=keep(clump(name,center,mobile));
    if(!m)center.dispose();
    return [[geometry,m?m.material as THREE.Material:level?far:close]];
  }
  return {tree,other,shared:{close,stone},occupied:core?.userData.treeBlocked as ((x:number,z:number,r:number)=>boolean)|undefined,
    ready:Promise.all(ready).catch(()=>console.warn('Alguns materiais do campo não puderam ser carregados.')),
    dispose:()=>{for(const resource of owned)resource.dispose();owned.clear();}};
}
