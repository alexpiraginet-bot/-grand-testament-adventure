import * as THREE from 'three/webgpu';
import {buildingPoint,rng,type Obstacle} from './world-layout.ts';
import {renderedGroundHeight} from './village-house-placement.ts';
import {Faces,material,tint,type Frame,type V} from './village-geometry.ts';
import type {Station} from './market-layout.ts';
import type {Terrain} from './terrain.ts';
import type {Dwelling} from './dwelling-plan.ts';
import type {Vec2} from './missions.ts';
import type {HouseMaps} from './facade-materials.ts';
import type {QuarterKit} from './quarter-kit.ts';
import {softTexture} from './village-furnishings.ts';

type Anchor=Pick<Frame,'x'|'z'|'rot'>;

/** Small clasts lie mostly under the surface. Their rounded exposed facets are
 * a centimetre or two above the dust. An upright player never hits a new step. */
function chips(seed:number,n:number){
  const f=new Faces(.78),r=rng(seed),grey=[0x9a9281,0xaba293,0x837b73,0xaba69b,0x858077];
  for(let i=0;i<n;i++){
    const x=(i+r())/n-.5,z=(r()-.5)*.81;
    const width=(.021+.076*r()**1.3)*(n<6?1.4:1);
    const h=Math.min(.06,width*(.29+r()*.35)),k=r()*.38+.5;
    const ring=(a:number,y:number,b:number,h:number):V=>[x+Math.cos(a)*b*width,y+h*(r()-.5),z+Math.sin(a)*b*width*k];
    const count=5+Math.floor(r()*3),phase=r()*2;
    const rim=[],top=[];
    for(let j=0;j<count;j++){
      const a=phase+j*Math.PI*2/count;
      rim.push(ring(a,-h*.83,.74+r()*.41,h*.3));
      top.push(ring(a,h*.51,.48+r()*.29,h*.28));
    }
    const col=tint(grey[i%grey.length],.87+r()*.65);
    const mid:V=[x,h*.76,z];
    for(let j=0;j<count;j++){
      const a=(j+1)%count;
      f.quad(rim[a],rim[j],top[j],top[a],col,width,h,-width*j,0,[.22,.23,1,1]);
      f.quad(top[a],top[j],mid,mid,col,width,width,-width*j,width);
    }
  }
  return f.geometry();
}

function leafLitter(){
  const f=new Faces(.76),r=rng(29014);
  for(let i=0;i<20;i++){
    const x=r()-.5,z=(r()-.5)*.64,angle=r()*Math.PI*2,length=.024+r()*.055;
    const hue=i%5===0?0xad7331:i%4===2?0xa0a045:0x82704a;
    const s=Math.sin(angle),c=Math.cos(angle);
    const at=(a:number,b:number,y:number):V=>[x+length*(a*c+b*s),y,z+length*(b*c-a*s)];
    f.quad(at(-.12,0,.004),at(.45,.115,.011),at(.92,0,.008),at(.41,-.114,.003),tint(hue,1.5),.093,.027);
  }
  return f.geometry();
}

/** Conform every contact vertex to the ground triangles used by the renderer.
 * Localised occlusion never depends on the rectangular collision surrogate. */
export function contactPatches(t:Terrain,homes:Dwelling[],stations:Station[],boxes:Obstacle[],mobile:boolean){
  const xyz:number[]=[],uv:number[]=[],alpha:number[]=[],index:number[]=[];
  const spans:{x:number;z:number;start:number;end:number}[]=[];
  const patch=(a:Anchor,w:number,d:number,opacity:number)=>{
    const start=index.length,base=xyz.length/3;
    const nx=Math.ceil(w/1.17),nz=Math.ceil(d/1.17);
    for(let j=0;j<=nz;j++)for(let i=0;i<=nx;i++){
      const u=i/nx,v=j/nz;
      const p=buildingPoint(a,(u-.5)*w,(v-.5)*d);
      xyz.push(p.x,renderedGroundHeight(t,p.x,p.z)+.007,p.z);
      uv.push(u,v);alpha.push(3,2,1,Math.round(255*Math.min(.96,opacity*1.31)));
      if(i===0||j===0)continue;
      const k=base+j*(nx+1)+i;
      index.push(k-nx-2,k-1,k-nx-1,k-1,k,k-nx-1);
    }
    spans.push({x:a.x,z:a.z,start,end:index.length});
  };
  for(const h of homes){
    const b=h.plan;
    for(const side of [-1,1]){
      patch({...buildingPoint(b,0,side*b.d/2),rot:b.rot},b.w*1.48,3.2,.51);
      patch({...buildingPoint(b,side*b.w/2,0),rot:b.rot},2.72,b.d*1.58,.48);
    }
    patch({...buildingPoint(b,h.gate.x,b.d/2+h.steps.length*.29),rot:b.rot},3.12,1.29,.48);
  }
  for(const station of stations){
    const s=station;
    patch(s,s.kind==='well'?3.24:3.56,s.kind==='seat'?1.34:s.kind==='well'?3.24:2.23,.65);
    if(s.kind!=='well'){
      const x=s.kind==='seat'?.684:.965,z=s.kind==='seat'?.162:.354;
      for(const i of [-1,1])for(const j of [-1,1])
        patch({...buildingPoint(s,i*x,j*z),rot:s.rot},.62,.62,.59);
    }
    if(s.canopy)for(const i of [-1,1])for(const j of [-1,1])
      patch({...buildingPoint(s,i*1.236,j*.94),rot:s.rot},.53,.53,.68);
  }
  for(const box of boxes){
    if(box.hx===.09&&box.hz===.09)patch(box,.56,.56,.51);
    else if(box.hx===box.hz&&box.hx>=.15&&box.hx<.33)
      patch(box,box.hx*5.4,box.hz*5.4,.68);
  }
  const geometry=new THREE.BufferGeometry();
  geometry.setAttribute('position',new THREE.Float32BufferAttribute(xyz,3));
  geometry.setAttribute('uv',new THREE.Float32BufferAttribute(uv,2));
  geometry.setAttribute('color',new THREE.Uint8BufferAttribute(alpha,4,true));
  const packed=xyz.length/3<65535?Uint16Array.from(index):Uint32Array.from(index);
  // The prefix changes only after a walk. DynamicDrawUsage would resend
  // the full regional index once WebGPU consumed the previous update range.
  const local=new THREE.BufferAttribute(packed.slice(),1);
  geometry.setIndex(local);geometry.setDrawRange(0,0);
  const mat=new THREE.MeshBasicMaterial({map:softTexture(),transparent:true,depthWrite:false,vertexColors:true,toneMapped:false,side:THREE.DoubleSide,polygonOffset:true,polygonOffsetFactor:-1,polygonOffsetUnits:-1});
  const mesh=new THREE.Mesh(geometry,mat);
  mesh.name='Contato de soleiras, pés e jarros';mesh.frustumCulled=false;mesh.renderOrder=-3;
  const range2=(mobile?23:43)**2;
  const update=(p:Vec2)=>{
    let count=0;
    for(const s of spans){
      if((s.x-p.x)**2+(s.z-p.z)**2>range2)continue;
      local.array.set(packed.subarray(s.start,s.end),count);count+=s.end-s.start;
    }
    mesh.visible=count>0;geometry.setDrawRange(0,count);
    if(count){
      local.clearUpdateRanges();local.addUpdateRange(0,count);
      local.needsUpdate=true;
    }
  };
  return {mesh,update};
}

export function scatterGround(kit:QuarterKit,t:Terrain,homes:Dwelling[],stations:Station[],maps:HouseMaps,mobile:boolean){
  const stone=material(maps.paving,.6);stone.color.multiplyScalar(2.53);
  const litterMat=material(maps.earth,.14);litterMat.color.multiplyScalar(2.43);litterMat.side=THREE.DoubleSide;
  const rubble=kit.register('Lascas de basalto',chips(7829,mobile?6:10),stone,18,600,false);
  const gravel=kit.register('Seixos de soleira',chips(9176,4),stone,17,520,false);
  const straw=kit.register('Palha e folhas secas',leafLitter(),litterMat,16,340,false);
  const at=(b:Anchor,x:number,z:number,angle=0)=>{
    const p=buildingPoint(b,x,z),rot=b.rot+angle,y=renderedGroundHeight(t,p.x,p.z);
    const delta=(u:number,v:number)=>{
      const a=buildingPoint({...p,rot},u,v);
      return renderedGroundHeight(t,a.x,a.z)-y;
    };
    // Lay the entire patch tangent to that DEM triangle, not on a global horizontal plane.
    const tilt=-Math.atan(delta(0,.28)/.28),roll=Math.atan(delta(.28,0)/.28);
    return {...p,y,rot,tilt,roll};
  };
  const r=rng(54620);
  for(const h of homes){
    const b=h.plan;
    for(const side of [-1,1]){
      const end=b.w/2,front=b.d/2;
      const a=at(b,side*(end-.377),front+.29);
      const c=at(b,side*(end-1.29),front+.24);
      rubble.at(a,tint(0x9b9997),1.18,.81,.69);
      gravel.at(c,tint(0x978b7d),.86,.65,.65);
      if(r()<.62)straw.at(at(b,side*(end-.36),front+.47),tint(0xffe4b2,1.41),1.31,1,.95);
      if(r()<.73)gravel.at(at(b,side*(end+.31),front*.62,Math.PI/2),tint(0xaaa59a),1.22,.86,.76);
      const k=at(b,h.gate.x+side*1.17,front+.66,r()-.5);
      if(r()<.51)straw.at(k,tint(0xefdbab,1.19),1.55,1,1.3);
      if(r()<.61)gravel.at(k,tint(0xbcad9b),.81,.73,.69);
    }
  }
  for(const s of stations){
    if(s.kind==='seat')continue;
    gravel.at(at(s,-.32,.73,.375),tint(0xaba095),1.21,.45,.58);
    straw.at(at(s,.62,.725,.2),tint(0xffecc2,1.4),1.13,1,.91);
    if(s.kind==='well')rubble.at(at(s,.785,-.745,.63),tint(0xc6b193),1.12,.52,.94);
  }
}
