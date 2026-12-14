import * as THREE from 'three/webgpu';
import {hangPanel} from './fabric-source.ts';
import type {PropSpec} from './physics/props.ts';
import type {WaveSample} from './lake-surface.ts';
import type {Terrain} from './terrain.ts';
import type {Vec2} from './missions.ts';
import {rng,type Obstacle} from './world-layout.ts';
import {renderedGroundHeight} from './village-house-placement.ts';
import {contact,impact} from './village-physics.ts';
import {Surface,tau,along,ThreadMesh,type HarborMaterials,type Point3} from './harbor-mesh.ts';
import {BOATS,boatPose,hull,SKIFF} from './harbor-fleet.ts';
import {isPierBoat,type PierBoat,type FirstPierChannel} from './first-pier-channel.ts';
import {firstPierOpening,type PierOpening} from './first-pier-gates.ts';
import {bankRocks} from './harbor-strand.ts';

/** Local game placement. The DEM remains the support for each masonry
 * foundation and pile, including those on the submerged part of the bank. */
export const PIER_SITES=[
  {x:-3.65,z:330.5,length:30,half:1.49,masonry:9.75,top:.61},
  {x:24.52,z:331.2,length:28,half:1.57,masonry:16,top:.57},
  {x:61.52,z:333.6,length:21.5,half:1.28,masonry:10,top:.5},
] as const;
export type PierSite=typeof PIER_SITES[number];
export type Pier=PierSite&{base:number;knots:Point3[][]};
export const FISHING_SPOT={x:PIER_SITES[0].x,z:PIER_SITES[0].z+PIER_SITES[0].length-1.3};
export const RACK={x:1.66,z:331.3,w:3.74,d:1.97};
const DECK_BASKETS=[
  [-1,12.2,.257],[.91,19.6,.34],[.88,20.45,.27],[-.93,26.44,.31],[.98,29.3,.276],
];
const DECK_COILS=[[-.83,9.2],[.88,16.43],[-.82,22.5],[.79,28.66]];
const endY=(p:Pier,z:number)=>p.base+Math.min(1,Math.max(0,(z-p.z)/4.5))*(p.top-p.base);
const deckBox=(p:Pier):Obstacle=>({x:p.x,z:p.z+p.length/2,rot:0,hx:p.half,hz:p.length/2,top:p.top,bottom:-2});

export function harborLayout(terrain:Terrain){
  const piers:Pier[]=PIER_SITES.map(site=>({...site,knots:[[],[]],base:renderedGroundHeight(terrain,site.x,site.z)+.046}));
  const reserve=piers.map(deckBox),barriers:Obstacle[]=[],sight:Obstacle[]=[];
  const walkSolids:Obstacle[]=[];
  const fence=(box:Obstacle,walk:Obstacle|null=box)=>{
    barriers.push(box);sight.push(box);if(walk)walkSolids.push(walk);
  };
  for(const pier of piers){
    for(const side of [-1,1]){
      // Each guard corresponds to a physical curb or the outer timber of the jetty.
      const z=pier.z+1;
      const rail={x:pier.x+side*(pier.half-.048),z:z+(pier.length-1)/2,hx:.069,hz:(pier.length-1)/2,
        rot:0,top:pier.top+.33,bottom:-2};
      // The ramp has a low stone curb. Only timber has a raised rail.
      fence(rail,{...rail,z:pier.z+(pier.length+pier.masonry)/2,hz:(pier.length-pier.masonry)/2});
    }
    fence({x:pier.x,z:pier.z+pier.length-.047,hx:pier.half,hz:.063,rot:0,top:pier.top+.23,bottom:-2});
    sight.push(deckBox(pier));
  }
  const landing=piers[0];
  const baskets=DECK_BASKETS.map(([x,z,r])=>({x:landing.x+x,y:landing.top,z:landing.z+z,r}));
  const basketBoxes=baskets.map(({x,z,r})=>{
    const box={x,z,hx:r,hz:r,rot:0,top:landing.top+r*1.47,bottom:landing.top};
    fence(box);return box;
  });
  const equipment={x:RACK.x,z:RACK.z,hx:RACK.w/2+.07,hz:RACK.d/2+.06,bottom:0,top:2.43,rot:0};
  fence(equipment);
  // The manual controller resolves these against the rendered basalt faces.
  for(const rock of bankRocks(terrain))fence(rock,null);
  // Only static bodies belong in the manual traversal grid. A swimmer uses
  // the *current* tapered hull positions, including the player's skiff.
  const solids=barriers.slice();
  // Quay-side hulls are reachable while wading. Use transverse slices so
  // the point of the bow doesn't carry an invisible rectangular corner.
  for(const plan of BOATS){
    const {x,z,rot,scale}=plan;
    if(terrain.heightAt(x,z)<-1.25)continue;
    for(let i=-3;i<=3;i++){
      const local=i*1.155*scale;
      // The conservative pathfinder still needs the home mooring. The
      // camera uses the live tapered hull instead, even in shallow water.
      barriers.push({x:x+Math.cos(rot)*local,z:z-Math.sin(rot)*local,hx:.614*scale,hz:(1.17-.06*i*i)*scale,
        rot,top:1.06*scale,bottom:-.42});
    }
  }
  const deckHeight=(x:number,z:number):number|null=>{
    if(z<330||z>361||x< -6||x>64)return null;
    for(const p of piers){
      if(z>=p.z&&z<=p.z+p.length&&Math.abs(x-p.x)<=p.half+1e-7)return endY(p,z);
    }
    return null;
  };
  const margin=(b:Obstacle)=>Math.hypot(b.hx,b.hz)+.31;
  const minX=Math.min(...barriers.map(b=>b.x-margin(b))),maxX=Math.max(...barriers.map(b=>b.x+margin(b)));
  const minZ=Math.min(...barriers.map(b=>b.z-margin(b))),maxZ=Math.max(...barriers.map(b=>b.z+margin(b)));
  const blocked=(x:number,z:number)=>{
    if(z<minZ||z>maxZ||x<minX||x>maxX)return false;
    for(const box of barriers){
      const r=box.hx+box.hz+.31;
      if(Math.abs(box.z-z)<r&&Math.abs(box.x-x)<r&&contact(x,z,box,.3))return true;
    }
    return false;
  };
  const ray=(a:THREE.Vector3,b:THREE.Vector3,pad=.16)=>{
    if(Math.max(a.z,b.z)<minZ||Math.min(a.z,b.z)>maxZ)return 1;
    let f=1;
    for(const box of sight){
      if(box.top!==undefined&&Math.min(a.y,b.y)>box.top+pad)continue;
      f=Math.min(f,impact(a,b,box,pad));
    }
    return f;
  };
  return {piers,baskets,basketBoxes,obstacles:[...reserve,...barriers],barriers,solids,walkSolids,deckHeight,blocked,ray};
}
export type HarborLayout=ReturnType<typeof harborLayout>;

/** Woven creel with a wooden rim, thicker base and a deformed elliptical
 * handle. In the catch basket the dark, hollow cavity remains visible. */
export function creel(wicker:Surface,wood:Surface,x:number,y:number,z:number,r:number,detail:boolean){
  const h=r*1.47;
  wicker.tint(0xffe0a6,2.75).lathe(x,y,z,[
    [0,r*.67],[h*.18,r*.76],[h*.72,r*.965],[h,r],[h,r*.91],[h*.11,r*.61],[h*.11,0],
  ],detail?20:9);
  const band=(radius:number,Y:number,width:number)=>wood.tint(0xffd799,1.82)
    .pipe(k=>[x+radius*Math.cos(tau*k),Y,z+radius*Math.sin(tau*k)],detail?20:12,width,width,detail?5:4);
  band(r*.974,y+h,.021);
  if(!detail)return;
  band(r*.892,y+h*.514,.013);
  band(r*.723,y+h*.11,.016);
  for(let i=0;i<15;i++){
    const a=tau*i/15;
    wood.tint(0xe9bd7d,1.47).beam([x+.743*r*Math.cos(a),y+h*.1,z+.743*r*Math.sin(a)],
      [x+1.01*r*Math.cos(a),y+h,z+1.01*r*Math.sin(a)],.007,.007,4);
  }
  wood.tint(0xf5d994,1.8).pipe(k=>[x+r*.985*Math.cos(k*Math.PI),y+h+r*.76*Math.sin(k*Math.PI),z-.113*Math.sin(k*Math.PI)],14,.015,.015,5);
}

/** Low clay lamps on selected mooring posts. The spill is baked into
 * vertex radiance on the planks below each lamp. Wicks share an additive
 * pass and billboards feather the glow, without extra scene lights. */
function lamp(wood:Surface,light:Surface,centres:Point3[],p:Pier,side:number,post:Point3,mobile:boolean){
  const [x,y,z]=post,wick=x-.114*side;
  wood.tint(0xe17d47,1.85).lathe(x,y,z,[[0,.058],[.028,.09],[.051,.084],[.081,.042],[.067,.026],[.028,.032]],10);
  wood.tint(0xe89a56,1.75).beam([x,.041+y,z],[wick,y+.059,z],.043,.032);
  wood.tint(0x332015).beam([wick,y+.065,z],[wick,y+.097,z],.012,.01,5);
  light.tint(0xffad4a,2.33).lathe(wick,y+.082,z,[[0,.008],[.024,.024],[.058,.018],[.139,.001]],7);
  light.tint(0xffed99,3.43).lathe(wick,y+.082,z,[[0,.008],[.032,.025],[.078,.001]],7);
  const radius=1.52,d=mobile?4:8;
  const range=p.z+p.masonry+.052,end=p.z+p.length-.18;
  light.tint(0xff8b2f).patch(d,d*2,(u,v)=>[
    wick-side*(.021+u*radius),p.top+.013,THREE.MathUtils.clamp(z+(2*v-1)*radius,range,end),
  ],1,1,0,(u,v)=>{
    const sq=u*u+(2*v-1)**2;
    return .48*Math.max(0,1-sq)**2/(1+4*sq);
  });
  centres.push([wick,y+.136,z]);
}

function lampAura(){
  const n=64,pixels=new Uint8Array(n*n*4);
  for(let row=0;row<n;row++)for(let col=0;col<n;col++){
    const radius=Math.hypot(row+.5-n/2,col+.5-n/2)*2/n;
    const intensity=Math.exp(-radius*5)*.72+Math.exp(-radius*radius*72)*.28;
    pixels.set([255,178,103,Math.max(0,Math.round(255*(intensity-.006)))],(row*n+col)*4);
  }
  const map=new THREE.DataTexture(pixels,n,n);
  map.colorSpace=THREE.SRGBColorSpace;map.minFilter=map.magFilter=THREE.LinearFilter;map.needsUpdate=true;
  const aura=new THREE.SpriteMaterial({map,depthWrite:false,transparent:true,toneMapped:false,blending:THREE.AdditiveBlending});
  aura.addEventListener('dispose',()=>map.dispose());return aura;
}

type Mooring={post:Point3;cleat:Point3;boat:number;section:number};
type LiveLines={state:(id:PierBoat)=>string;pose:(id:PierBoat)=>ReturnType<typeof boatPose>;channel:FirstPierChannel|null};

/** Pay out a single spring during departure. Neither end can be left
 * stretched across open water after the crew retrieves the loose line. */
export function fastness(m:LiveLines|undefined,id:number,section:number){
  if(!m||!isPierBoat(id))return 1;
  const state=m.state(id);
  if(state==='tied'||state==='landing')return 1;
  const c=m.channel;
  if(!c||c.id!==id)return 0;
  const line=c.tackle;
  return line.attached?1:line.spring===section?line.hold:0;
}

/** Fasten spring lines to the actual cleats at ±0.366 on the gunwale.
 * The fixed end remains on a post as the opposite end heaves and rolls. */
function linesToDock(group:THREE.Group,lines:Mooring[],mobile:boolean,sample:WaveSample){
  const segments=mobile?5:9;
  const threads=new ThreadMesh(segments*lines.length,'Amarras dos barcos');
  const angles=new THREE.Euler(),offset=new THREE.Vector3();
  group.add(threads.obj);
  return (t:number,viewer:Vec2,released:boolean,mooring?:LiveLines)=>{
    threads.obj.visible=Math.hypot(viewer.x-7,viewer.z-354)<(mobile?52:78);
    if(!threads.obj.visible)return;
    threads.reset();
    for(const {post,cleat,boat,section} of lines){
      if(boat===SKIFF&&released)continue;
      const hold=fastness(mooring,boat,section);
      if(hold<.01)continue;
      const plan=BOATS[boat],pose=mooring&&isPierBoat(boat)?mooring.pose(boat):boatPose(plan,t,boat,sample);
      angles.set(pose.roll,pose.yaw,pose.pitch,'YXZ');
      offset.set(...cleat).multiplyScalar(plan.scale).applyEuler(angles);
      const end:Point3=[pose.x+offset.x,pose.y+offset.y,pose.z+offset.z];
      let prev=post;
      for(let i=1;i<=segments;i++){
        const k=i/segments,next=along(post,end,k*hold);
        next[1]-=(.105+.33*(1-hold))*hold*4*k*(1-k);
        threads.draw(prev,next,.019);prev=next;
      }
    }
    threads.upload();
  };
}

function landing(terrain:Terrain,p:Pier,index:number,materials:HarborMaterials,mobile:boolean,light:Surface,centres:Point3[],lines:Mooring[],openings:PierOpening[],footing?:(mesh:THREE.Mesh)=>void){
  const random=rng(1423+index),wood=new Surface(),basalt=new Surface();
  const span=p.half*2,main=index===0,worn=index===1;
  const stoneTop=(x:number,z:number,w:number,d:number,depth:number)=>{
    const a=z-d/2,b=z+d/2,h0=endY(p,a)+.006*random(),h1=endY(p,b)+.006*random();
    const x0=x-w/2,x1=x+w/2;
    const A:Point3=[x0,h0,a],B:Point3=[x1,h0,a],C:Point3=[x1,h1,b],D:Point3=[x0,h1,b];
    const y=Math.min(h0,h1)-depth;
    basalt.tint(0xbab9bd,.87+random()*.38);
    basalt.quad(A,D,C,B,.39,random());
    if(x1>p.x+p.half-.26)basalt.quad(C,[x1,y,b],[x1,y,a],B,.56);
    if(x0<p.x-p.half+.26)basalt.quad(A,[x0,y,a],[x0,y,b],D,.56);
    basalt.quad(B,[x1,y,a],[x0,y,a],A,.56);
    basalt.quad(D,[x0,y,b],[x1,y,b],C,.56);
  };
  const rows=Math.ceil(p.masonry/.64),length=p.masonry/rows;
  for(let i=0;i<rows;i++){
    const z=p.z+length*(i+.5),d=length+.008;
    const bed=renderedGroundHeight(terrain,p.x,z);
    const edges=[-.5,-.29+random()*.1,-.08+random()*.16,.24+random()*.1,.5];
    for(let j=1;j<edges.length;j++){
      const x=p.x+(edges[j]+edges[j-1])*p.half,w=span*(edges[j]-edges[j-1]);
      stoneTop(x,z,w+.003,d,endY(p,z)-bed+.145);
    }
    if(i<2)continue;
    for(const side of [-1,1])basalt.tint(0xb9b7b3,.77+random()*.29)
      .box(p.x+(p.half-.06)*side,endY(p,z)+.025,z,.207,.16+random()*.044,length+.005,random()*.054-.027);
  }
  const first=p.z+p.masonry,end=p.z+p.length,count=Math.ceil((end-first)/.282),width=(end-first)/count;
  for(let i=0;i<count;i++){
    const z=first+width*(i+.5),w=span-.05+random()*.093;
    wood.tint(0xffe3bc,.81+.98*random()).box(p.x+random()*.032-.016,p.top-.054+.009*random(),z,w,.1,width-.009,random()*.0028-.0014,random());
    if(main&&!mobile){
      for(const a of [-1,1]){
        const x=p.x+a*p.half*.67;
        wood.tint(0x715344).beam([x,p.top-.012,z],[x,p.top+.005,z],.015,.016,5);
      }
    }
  }
  for(const side of [-1,1]){
    const long=(end-first)/2;
    wood.tint(0xad8361).box(p.x+side*p.half*.67,p.top-.178,first+long,.216,.2,long*2+.04);
    const x=p.x+side*(p.half-.056);
    wood.tint(0xdbb689,1.2).box(x,p.top+.031,first+long,.131,.114,long*2+.052);
    // Sections of local timber resting on transverse beams and piles.
    const n=Math.ceil(long/1.13);
    let last:Point3|null=null;
    // Retain the exact rail heights for the swimmer. The line varies
    // from one span to the next, including on low-detail wharfs.
    const posts=p.knots[side<0?0:1];
    posts.length=0;
    for(let i=0;i<=n;i++){
      const z=first+.13+(end-first-.27)*i/n;
      const bed=renderedGroundHeight(terrain,x,z),cap=p.top+.36+random()*.26;
      const a:Point3=[x+side*.077,bed-.21,z],b:Point3=[x-.018*side,cap,z];
      wood.tint(0xb8b2a0,.69).beam(a,[x,0.13,z],.131,.129);
      wood.tint(0xf7d9ad,1.3).beam([x,.1,z],b,.126,.117,main?10:7);
      if(side===1)wood.tint(0x966c51).box(p.x,p.top-.315,z,span+.107,.189,.208);
      if(i%3===1&&side===((i-1)%6===0?-1:1))lamp(wood,light,centres,p,side,b,mobile);
      const knot:Point3=[b[0],b[1]-.107,b[2]];
      if(!mobile&&main){
        wood.tint(0xfde0ac,1.65).pipe(k=>[b[0]+.127*Math.cos(k*3*tau),knot[1]+(k-.5)*.101,z+.127*Math.sin(k*3*tau)],26,.017,.017,4);
      }
      // The opening next to the rowing boat stays clear for boarding.
      const gate=worn&&side<0&&last&&last[2]<BOATS[SKIFF].z&&z>BOATS[SKIFF].z;
      const id=main?firstPierOpening(side,i):null;
      if(last&&id!==null)openings.push({id,a:last,b:knot});
      else if(last&&!gate)wood.tint(0xffd8a6,1.5).line(last,knot,.023,.135,main?7:4);
      posts.push(knot);last=knot;
    }
    for(const boat of main?[0,1,2]:worn?[SKIFF]:[]){
      const plan=BOATS[boat];
      if(Math.sign(plan.x-p.x)!==side)continue;
      for(const section of [-.366,.366]){
        const cleat=hull(section,1,-side*Math.sign(Math.sin(plan.rot)));
        cleat[1]+=.089;
        const z=plan.z+plan.scale*(-cleat[0]*Math.sin(plan.rot)+cleat[2]*Math.cos(plan.rot));
        const post=posts.reduce((a,b)=>Math.abs(a[2]-z)<Math.abs(b[2]-z)?a:b);
        lines.push({boat,cleat,post,section});
      }
    }
  }
  wood.tint(0xd3ab88).box(p.x,p.top+.066,end-.068,span,.174,.162);
  const group=new THREE.Group();group.name='Cais de basalto · '+(index+1);
  const ramp=basalt.mesh(materials.rock,'Rampa e alvenaria de basalto');
  footing?.(ramp);
  group.add(wood.mesh(materials.wood,'Pontaletes, travessas e amarras'),ramp);
  return group;
}

function netRack(terrain:Terrain,materials:HarborMaterials,mobile:boolean){
  const {x,z,w,d}=RACK,wood=new Surface(),cloth=new Surface(),fiber=new Surface();
  const group=new THREE.Group();group.name='Secagem de redes';
  const r=rng(971);
  for(const side of [-1,1]){
    for(const other of [-1,1]){
      const u=x+w*side/2,v=z+d*other/2;
      wood.tint(0xe0b993,1.32).beam([u,renderedGroundHeight(terrain,u,v)-.14,v],[u+.055*side,2.49-other*.14,v],.082,.052,9);
      wood.tint(0xfbdbab,1.46).pipe(k=>[u+.059*side+.061*Math.cos(k*4*tau),2.27-other*.14+k*.176,v+.061*Math.sin(k*4*tau)],32,.013,.013,4);
    }
    const ax=x-w/2-.16,bx=x+w/2+.16;
    wood.tint(0xf3ca98,1.54).beam([ax,2.33-side*.14,z+side*d/2],[bx,2.33-side*.14,z+side*d/2],.061,.054);
  }
  const tent=(u:number,v:number):Point3=>[x+(u-.5)*(w+.18),2.404-(v-.5)*.28-.255*Math.sin(u*Math.PI)-.09*Math.sin(v*Math.PI)+.03*Math.sin(u*9*tau),z+(v-.5)*d*1.09];
  cloth.tint(0xeacb9a).patch(32,7,tent,3.4,1.53);
  const drip=(u:number,v:number):Point3=>{
    const p=tent(u,0);p[1]-=v*(.20+Math.sin(12*u*tau)*.018);p[2]-=.064*v;return p;
  };
  cloth.tint(0xd8ba8f).patch(52,2,drip,2.71,.14);
  cloth.tint(0x825944).patch(52,1,(u,v)=>{const p=drip(u,.58+.14*v);p[2]-=.007;return p;},2.71,.12);
  const mesh=new Surface(),pots=new Surface();
  const rod=(u:number):Point3=>[x+(u-.5)*w,1.88-.12*Math.sin(u*Math.PI),z-d/2-.055];
  wood.tint(0xdfa574).pipe(rod,12,.044,.052,7,true);
  const net=(u:number,v:number):Point3=>{
    const p=rod(u);p[1]-=v*(.93-.31*Math.cos(u*3*Math.PI)-.26*u);p[2]+=.087*Math.sin((u+.037*v)*4*tau)+.13*v*v;return p;
  };
  const vertical=mobile?22:45,horizontal=mobile?7:14;
  for(let i=0;i<=vertical;i++){
    const u=i/vertical;
    mesh.tint(0xffedc2,1.2+r()*.78).pipe(k=>net(u,k),4,.004,.006,3);
    if(i%3===0){
      const [a,b,c]=net(u,1);
      mesh.tint(0x7c664e).lathe(a,b-.064,c,[[0,.017],[.03,.032],[.051,.034],[.075,.012]],5);
    }
  }
  for(let i=0;i<=horizontal;i++)mesh.tint(0xffefcc,1.11+r()*.87)
    .pipe(k=>net(k,i/horizontal),vertical,.005,i===0||i===horizontal?.018:.006,3);
  for(const side of [-1,1]){
    const px=x+side*1.25,pz=z+.34;
    const h=renderedGroundHeight(terrain,px,pz)-.023;
    creel(fiber,wood,px,h,pz,side===1?.38:.32,!mobile);
    pots.tint(side>0?0xb7663c:0xc88456).lathe(px-side*.77,h,pz-.22,
      [[0,.11],[.08,.16],[.35,.215],[.43,.17],[.51,.077],[.62,.074],[.63,.095],[.66,.095],[.66,.057],[.49,.056]],mobile?10:19);
    wood.tint(0xffce8e,2.07).coil(px,h+.036,pz-.814,4,.089,.033);
  }
  const shade=cloth.mesh(materials.fabric,'Toldo de pesca'),web=mesh.mesh(materials.wood,'Rede e cordões');
  hangPanel(group,shade,'shade');hangPanel(group,web,'net');
  group.add(wood.mesh(materials.wood,'Cavaletes'),shade,web,pots.mesh(materials.fabric,'Vasilhas de pesca'),
    fiber.mesh(materials.wicker,'Cestos de pesca'));
  return group;
}

// These pieces used to be baked into the planks. Keep the same wicker,
// handles and rope, with an independent transform per piece.
function deckGear(group:THREE.Group,layout:HarborLayout,m:HarborMaterials,mobile:boolean){
  const reed=new Surface(),wood=new Surface(),rope=new Surface(),r=.31;
  creel(reed,wood,0,-.735*r,0,r,!mobile);
  const loops=mobile?3:6,thickness=mobile?.034:.021;
  rope.tint(0xf3cf97,2).coil(0,0,0,loops,.071,thickness);
  const batch=(source:Surface,material:THREE.Material,n:number,label:string)=>{
    const mesh=new THREE.InstancedMesh(source.mesh(material,label).geometry,material,n);
    mesh.name=label;mesh.castShadow=mesh.receiveShadow=true;
    mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    group.add(mesh);
    return mesh;
  };
  const body=batch(reed,m.wicker,layout.baskets.length,'Cestos do cais');
  const trim=batch(wood,m.wood,layout.baskets.length,'Alças dos cestos');
  const line=batch(rope,m.wood,DECK_COILS.length,'Rolos de corda');
  const gear:PropSpec[]=[],at:Vec2[]=[],obj=new THREE.Object3D();
  function place(spec:PropSpec,meshes:THREE.InstancedMesh[],slot:number,scale:number){
    const i=gear.length;
    spec.paint=({position,rotation})=>{
      obj.position.copy(position);obj.quaternion.copy(rotation);obj.scale.setScalar(scale);
      obj.updateMatrix();at[i]=position;
      for(const mesh of meshes){
        mesh.setMatrixAt(slot,obj.matrix);mesh.instanceMatrix.needsUpdate=true;mesh.boundingSphere=null;
      }
    };
    spec.paint({position:spec.center,rotation:{x:0,y:0,z:0,w:1}});
    gear.push(spec);
  }
  layout.baskets.forEach(({x,y,z,r:size},i)=>{
    const hy=.735*size;
    place({id:'pier:basket:'+i,kind:'basket',center:{x,y:y+hy,z},half:{x:size,y:hy,z:size},
      box:layout.basketBoxes[i]},[body,trim],i,size/r);
  });
  const p=layout.piers[0];
  DECK_COILS.forEach(([x,z],i)=>{
    const radius=.071+loops*thickness*1.85+thickness;
    place({id:'pier:coil:'+i,kind:'coil',center:{x:p.x+x,y:p.top+thickness+.006,z:p.z+z},
      half:{x:radius,y:thickness,z:radius*.86}},[line],i,1);
  });
  return {gear,update(viewer:Vec2){
    body.visible=trim.visible=line.visible=at.some(p=>(p.x-viewer.x)**2+(p.z-viewer.z)**2<(mobile?105:175)**2);
  }};
}

export function pierMeshes(group:THREE.Group,terrain:Terrain,layout:HarborLayout,materials:HarborMaterials,mobile:boolean,sample:WaveSample,footing?:(mesh:THREE.Mesh)=>void){
  const light=new Surface(),centres:Point3[]=[],lines:Mooring[]=[],openings:PierOpening[]=[];
  const structures=layout.piers.map((p,index)=>landing(terrain,p,index,materials,mobile,light,centres,lines,openings,footing));
  const gear=deckGear(group,layout,materials,mobile);
  const adjust=linesToDock(group,lines,mobile,sample);
  structures[0].add(netRack(terrain,materials,mobile));
  const glow=new THREE.MeshBasicMaterial({vertexColors:true,transparent:true,depthWrite:false,
    toneMapped:false,side:THREE.DoubleSide,blending:THREE.AdditiveBlending});
  const lamps=light.mesh(glow,'Lamparinas a óleo',false);
  lamps.receiveShadow=false;lamps.visible=false;lamps.renderOrder=4;
  const aura=lampAura();
  for(const position of centres){
    const sprite=new THREE.Sprite(aura);
    sprite.position.set(...position);sprite.scale.set(.99,.99,1);
    sprite.renderOrder=5;lamps.add(sprite);
  }
  group.add(...structures,lamps);
  const update=(viewer:Vec2,t:number,skyIntensity:number,released=false,mooring?:LiveLines)=>{
    gear.update(viewer);
    adjust(t,viewer,released,mooring);
    const strength=1-THREE.MathUtils.smoothstep(skyIntensity,.13,.55);
    lamps.visible=strength>.01&&Math.hypot(viewer.x-23,viewer.z-351)<(mobile?113:178);
    if(lamps.visible){
      glow.opacity=strength*(.5+.028*Math.sin(13*t)+.021*Math.sin(6.41*t));
      aura.opacity=1.36*glow.opacity;
    }
    for(let i=0;i<structures.length;i++){
      const p=layout.piers[i];
      structures[i].visible=Math.hypot(p.x-viewer.x,p.z-viewer.z)<(mobile?149:246);
    }
  };
  return {update,openings,gear:gear.gear,lamps:centres.map(([x,y,z])=>({x,y,z}))};
}
