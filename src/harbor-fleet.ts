import * as THREE from 'three/webgpu';
import {hangPanel} from './fabric-source.ts';
import {cedroLashing} from './cedro-lashing.ts';
import {hullResponse} from './hull-response.ts';
import {rng} from './world-layout.ts';
import type {Vec2} from './missions.ts';
import {Surface,tau,along,type HarborMaterials,type Point3} from './harbor-mesh.ts';
import {lakeElevation,type WaveSample} from './lake-surface.ts';

/** A shallow-draught vessel inspired by the hull excavated near Ginosar.
 * The rig, spar height, repairs and paint are conjectural. Local +X is bow. */
export const BOAT_METRES={length:8.3,beam:2.3,draft:.365} as const;
const {length:L,beam:W,draft}=BOAT_METRES;
export type BoatPlan={x:number;z:number;rot:number;scale:number;sail:'full'|'reefed'|'bare';ink:number;drift?:number;cargo?:true};
const blue=0x415e67,red=0x984329,brown=0x88512d,ochre=0xc49a55;
export const SKIFF=4;
export const BOATS:BoatPlan[]=[
  {x:-6.78,z:355.5,rot:-1.66,scale:1,sail:'reefed',ink:blue},
  {x:-.48,z:349.3,rot:1.61,scale:.93,sail:'bare',ink:red},
  {x:-.33,z:358.47,rot:-1.43,scale:.91,sail:'full',ink:ochre},
  {x:11.5,z:362.4,rot:-.21,scale:1,sail:'full',ink:red},
  {x:21.4,z:355.7,rot:-1.52,scale:.93,sail:'bare',ink:brown},
  {x:-22.4,z:356.38,rot:.49,scale:.92,sail:'reefed',ink:ochre},
  {x:-33,z:367,rot:-.87,scale:.94,sail:'full',ink:brown},
  {x:47,z:383,rot:.54,scale:1.02,sail:'full',ink:blue,drift:9.5},
  {x:6,z:401,rot:-1.95,scale:1.05,sail:'full',ink:brown,drift:11.5},
  {x:-10.3,z:414,rot:2.79,scale:.89,sail:'full',ink:ochre,drift:15.5},
  {x:68,z:372,rot:.06,scale:1.02,sail:'reefed',ink:blue},
  {x:-58,z:389,rot:-.27,scale:1.03,sail:'full',ink:blue,drift:15.5},
  {x:-108,z:359,rot:-.61,scale:.96,sail:'bare',ink:brown},
  {x:-152,z:379,rot:-1.31,scale:1.05,sail:'full',ink:red},
  {x:-118,z:459,rot:2.74,scale:1,sail:'full',ink:brown,drift:14.5},
  {x:-68,z:518,rot:-.54,scale:1,sail:'full',ink:ochre,drift:21},
  {x:-229.3,z:582,rot:-2.21,scale:1,sail:'full',ink:blue},
  {x:-283,z:611.7,rot:1.23,scale:1.04,sail:'full',ink:ochre},
  {x:-427.4,z:669.8,rot:-1.4,scale:.98,sail:'full',ink:red},
];

const breadth=(t:number)=>W*.5*Math.max(0,1-t*t)**.66;
export function hull(t:number,u:number,side:number):Point3{
  return [
    t*(L/2-.47*(1-u)**1.6),
    -draft+u*1.08+.32*t**4+.082*t,
    side*breadth(t)*(.26+.74*Math.pow(1-(1-u)**1.62,.77)),
  ];
}
function planking(b:Surface,plan:BoatPlan,detail:boolean,random:()=>number){
  const divisions=detail?24:11;
  const cedro=detail&&plan===BOATS[8];
  for(const side of [-1,1]){
    const courses=detail?[0,.15,.265,.37,.48,.6,.72,.85,.949,1]:[0,.34,.855,1];
    for(let row=1;row<courses.length;row++){
      const a=courses[row-1],depth=courses[row]-a;
      const tint=a<.27?0x553c35:row===courses.length-1?plan.ink:0xffd7af;
      b.tint(tint,.98+random()*.75);
      const path=(s:number,v:number)=>hull(s*2-1,a+depth*v,side);
      b.patch(divisions,1,path,5.35,depth*.86,random(),(u,v)=>.84+.16*v-.38*Math.abs(u*2-1)**5);
      if(detail&&a>.22){
        b.tint(0x60463a).pipe(k=>path(k,0),divisions,.007,.007,4);
      }
    }
    b.tint(0xebe0c1,1.8).pipe(k=>hull(k*2-1,1,side),divisions,.05,.04,detail?7:4);
    b.tint(0xf6ca95,1.6).pipe(k=>hull(k*2-1,.84,side),divisions,.03,.03,detail?6:3);
    if(detail){
      // The outer skin, inward gunwale lip and curved reinforcing oak ribs.
      b.tint(0xc8b191).patch(divisions,1,(s,t)=>{
        const p=hull(2*s-1,1,side);p[2]*=1-.095*t;return p;
      },5.5,.085);
      for(let i=0;i<17;i++){
        const span=(i-8)*.106;
        b.tint(0xbd9273,1.7).pipe(k=>{
          const p=hull(span,k,side);
          p[2]*=.95;return p;
        },5,.051,.037,5);
        const a=hull(span,.682,side),pin=along(a,[a[0],a[1],0],-.035);
        b.tint(0xb6946f,2.2).beam(a,pin,.017,.016,5);
      }
    }
  }
  for(const side of [-1,1]){
    b.tint(0xdbc1a5,1.4).pipe(u=>hull(side,u,1),5,.096,.068,detail?8:4,true);
    const end=hull(side,1,1);
    if(cedro&&side<0)cedroLashing(b,end,plan.ink);
    else b.tint(plan.ink,2.6).beam(end,[end[0]+.037*side,end[1]+.13,0],.068,.068,5);
  }
  b.tint(0x684735).patch(divisions,1,(k,v)=>hull(k*2-1,0,2*v-1),4.4,.56);
  // Deck boards stand above the highest swell, occluding lake fragments
  // through the open hull without a stencil or an extra camera render.
  b.tint(0xbd956f,1.3).patch(divisions,1,(u,v)=>{
    const k=u*2-1,p=hull(k,.46,2*v-1);
    p[2]*=1.012;return p;
  },5,.88);
  if(!detail){
    // Keep the same standing level for the crew across the hull swap.
    b.tint(0xfce1ab).box(-.12,.146,0,5.22,.06,1.16);
    return;
  }
  b.tint(0xa27c61).pipe(k=>hull(k*2-1,0,0),divisions,.083,.083,5,true);
  // Benches, foredeck, duckboards, oars and a stern steering sweep.
  const skiff=plan===BOATS[SKIFF];
  for(const x of skiff?[-2.5,-1.1,1.92]:[-2.5,-1.1,.38,1.92])b.tint(0xffdeb9,1.65).box(x,.43,0,.28,.084,1.95*breadth(x/4.15),0,random());
  for(const side of [-1,1]){
    for(let j=0;j<6;j++){
      const x=side*(2.77+j*.207),z=1.86*breadth((Math.abs(x)+.11)/4.15);
      b.tint(0xe4c298,1+random()*.62).box(x,.63+.012*j,0,.198,.059,z,0,random());
    }
    for(let j=0;j<2;j++)b.tint(0xfbd997).box(-.12,.146,side*(j+.5)*.29,5.22,.06,.281,0,j*.36);
    if(!skiff)for(let j=0;j<2;j++){
      const a:Point3=[-2.5+j*.22,.546,side*(.41+j*.083)],q:Point3=[1.65+j*.22,.583,side*(.42+j*.093)];
      b.tint(0xffca9b,1.85).beam(a,q,.036,.025);
      b.tint(0xd4a269,2).box(q[0]-.31,q[1],q[2],.72,.045,.106);
    }
    if(skiff){
      // Raised removable grating under the standing rower, with two
      // tholes supporting the actual shafts rendered by harbor-ride.
      for(let j=0;j<4;j++)b.tint(0xe0ae77,1.44).box(.474,.403,(j+.5)*.192*side,1.18,.07,.182,0,.242*j);
      const rail=.552*side;
      b.tint(0x987452,1.46).box(.474,.272,rail,1.025,.204,.102);
      for(const end of [-1,1]){
        const x=.474+.451*end;
        b.tint(0xd8a477,1.18).box(x,.334,.437*side,.118,.075,.896);
        for(let j=0;j<4;j++){
          const z=(j+.5)*.192*side;
          b.tint(0x8b5f3b).beam([x,.426,z],[x,.443,z],.012,.012,5);
        }
      }
      // Diagonal knees transfer the load into the rails. Keep a fork
      // around the pin instead of driving the shaft through a solid post.
      b.tint(0x9a7146,1.8).beam([.97,.33,.937*side],[.97,1.26,.97*side],.065,.053);
      for(const end of [-1,1]){
        b.tint(0xdba974,1.29).beam([.97+.371*end,.706,1.049*side],[.97,.974,.97*side],.047,.033,7);
        b.tint(0xe0ae77,1.44).beam([.97,1.216,.97*side],[.97+end*.111,1.445,.97*side],.046,.032);
      }
      b.tint(0xb48351,1.58).pipe(u=>[.97+.06*Math.cos(6*tau*u),1.247+.071*u,.97*side+.06*Math.sin(6*tau*u)],22,.012,.012,5);
    }
    for(let j=0;j<3;j++){
      const a=hull((j-1)*.366,1,side);
      b.tint(0xdca970,1.3).beam(a,[a[0],a[1]+.17,a[2]],.033);
    }
  }
  if(!skiff)b.tint(0xc59872,1.2).beam([-1.68,1.04,.66],[-4.36,-.22,1.06],.057,.09);
  if(!cedro)b.tint(0xe4c890,1.64).coil(-3.29,.723,0,6,.084,.018);
  b.tint(0xc58954,1.55).coil(2.99,.72,.21,3,.07,.023);
}
function rigging(b:Surface,f:Surface,plan:BoatPlan,detail:boolean){
  if(plan.sail==='bare')return;
  const mast:Point3=[.41,5.64,0];
  b.tint(0xffdfb9,1.5).beam([.45,-.08,0],mast,.11,.055,detail?11:6);
  b.tint(0xd49162,2).lathe(.41,5.64,0,[[0,.075],[.06,.093],[.115,.051],[.127,.013]],6);
  const furled=plan.sail==='reefed';
  const end=furled?3.18:5.1,angle=(furled?plan.ink===ochre:plan.ink===blue)?-.202:.427;
  const cloth=(u:number,v:number):Point3=>{
    const s=u*2-1,t=v;
    const bow=Math.sin(t*Math.PI),fall=1-s*s;
    const stretch=(2.32+.49*t)*s;
    const flutter=.041*Math.sin(15*u*tau+.3*t)+.017*Math.sin(26*u*tau+v);
    const billow=furled?Math.sin(t*tau)*.116+.046*Math.sin(s*20):.8*bow*fall+.13*t*fall+.43*t+flutter*bow;
    const y=furled?end-t*.28+.037*Math.sin(14*s)*t:end-3.63*t+t*t*(.057*Math.cos(6*u*tau)-.17*fall);
    return [.56+stretch*Math.sin(angle)+billow, y+s*.17,stretch*Math.cos(angle)];
  };
  const yard=(u:number):Point3=>{
    const p=cloth(u,0);p[0]-=.014;p[1]+=.054;return p;
  };
  b.tint(0xffe6c0,1.83).beam(yard(-.033),yard(1.033),.058,.043,detail?9:5);
  const cord=(a:Point3,e:Point3,r=.016,drop=.095)=>{
    b.tint(0xecc195,1.68).line(a,e,r,drop,detail?9:3);
  };
  for(const end of [0,1]){
    const side=end*2-1;
    cord(mast,yard(.093+.814*end),.018,.04);
    cord(mast,hull(.91*side,1,0),.023);
    // Keep the gangway and the helmsman's shoulders clear. Both
    // springs stay belayed until the crossing is complete.
    const access=plan===BOATS[0]&&side<0||(plan===BOATS[2]||plan.cargo)&&side>0;
    cord(mast,hull(plan.cargo&&side>0?-.64:access?-.4:-.2,1,side),.017,.022);
    const lead=access&&furled?(side>0?.81:.19):end;
    cord(cloth(lead,1),hull(access?.48:-.39,1,side),.016,access?.075:.095);
    if(detail){
      cord(yard(lead),hull(access?(furled?.74:-.82):-.64,1,side),.013,access?.19:.42);
      cord(hull(.85,1,side),yard(end),.014,.23);
      for(let i=0;i<3;i++){
        // The short freight hull needs room for both the plank and pole.
        const rail=plan.cargo?.089+.084*i:access?.038+.09*i:-.05+.112*i;
        cord([mast[0],mast[1]-.1,0],hull(rail,1,side),.009,.043);
      }
    }
  }
  if(detail){
    for(let i=0;i<13;i++){
      const u=i/12;
      b.tint(0xceab84,1.62).pipe(f=>{const p=yard(u);
        return [p[0]+.078*Math.sin(f*tau),p[1]+.087*Math.cos(f*tau)-.018,p[2]];
      },8,.012,.012,4);
    }
    for(const h of [5.55,end,.8])b.tint(0xc99b66,1.92).pipe(k=>[.42+.112*Math.sin(k*tau*4),h-.13*k,.112*Math.cos(k*tau*4)],30,.018,.018,4);
  }
  if(furled){
    f.tint(0xe1c392).pipe(k=>cloth(k,.48),detail?22:10,.146,.17,detail?9:5,true);
    for(const k of [.05,.32,.68,.95]){
      b.tint(0xba936f).pipe(t=>{const p=cloth(k,.48);return [p[0]+.193*Math.cos(t*tau),p[1]+.192*Math.sin(t*tau),p[2]];},10,.023,.023,4);
    }
    return;
  }
  // Horizontal broad-seamed flax. Vertical sewn panels and a pigmented
  // border, with varying tension between the lower brails.
  const widths=detail?[.01,.022,.03,.91,.935,.95,1]:[.88,.94,1];
  let v0=0;
  for(const limit of widths){
    const dyed=limit===.935||limit===.94||limit===.022;
    f.tint(dyed?plan.ink:0xffedcf,dyed?1.2:1.06).patch(detail?54:13,limit-v0>.4?(detail?14:5):1,
      (u,v)=>cloth(u,v0+(limit-v0)*v),3.7,2.4*(limit-v0),2.4*v0,
      (u,v)=>.96+.056*Math.cos(Math.floor(u*12)*3.1)+.038*Math.sin(15*u*tau+v*2));
    v0=limit;
  }
  if(detail){
    for(let i=0;i<=12;i++){
      const k=i/12;
      f.tint(i%3===0?0xc5af8a:0xe1caac).pipe(v=>cloth(k,v),15,i%3===0?.013:.009,.011,3);
    }
    f.tint(0xb59a7b).pipe(u=>cloth(u,1),54,.021,.021,4);
  }
}
export function boatGeometry(plan:BoatPlan,mats:HarborMaterials,detail:boolean,seed=0){
  const root=new THREE.Group(),hullMesh=new Surface(),cloth=new Surface();
  planking(hullMesh,plan,detail,rng(seed+1968));
  rigging(hullMesh,cloth,plan,detail);
  root.name='Barco de pesca · '+(detail?'convés':'horizonte');
  root.add(hullMesh.mesh(mats.wood,'Pranchas, remos e cordame',detail));
  if(cloth.count)root.add(cloth.mesh(mats.fabric,'Velame de linho',detail));
  return root;
}

export function boatPose(plan:BoatPlan,t:number,index:number,sample:WaveSample=lakeElevation){
  const yaw=plan.rot+(plan.drift?.061:.016)*Math.sin(t*.47+index*2.09);
  const path=(plan.drift??0)*Math.sin(t*.047+index);
  const x=plan.x+Math.cos(plan.rot)*path,z=plan.z-Math.sin(plan.rot)*path;
  const h=(u:number,v:number)=>sample(x+u*Math.cos(yaw)+v*Math.sin(yaw),z-u*Math.sin(yaw)+v*Math.cos(yaw),t);
  const a=2.61*plan.scale,b=.97*plan.scale;
  const stern=h(-a,0),bow=h(a,0),port=h(0,-b),starboard=h(0,b);
  const {wave,sink}=hullResponse(plan);
  return {x,z,yaw,y:(stern+bow+port+starboard)*.25-sink,
    pitch:Math.atan2(bow-stern,2*a)*wave,roll:Math.atan2(port-starboard,2*b)*wave};
}
/** Two relative gust modes propagate over the canvas, keeping the upper
 * spar and the lower corners tied. Only two uniform weights change in play. */
function sailWind(sail:THREE.Mesh){
  const geometry=sail.geometry,position=geometry.attributes.position;
  const offsets=[0,Math.PI/2].map(phase=>{
    const attr=new THREE.Float32BufferAttribute(new Float32Array(position.count*3),3);
    for(let i=0;i<position.count;i++){
      const z=position.getZ(i),y=position.getY(i);
      const v=THREE.MathUtils.clamp((5.1+.069*z-y)/3.64,0,1);
      const u=Math.abs(z)/(2.18+.4*v);
      const gain=Math.sin(Math.PI*v)*THREE.MathUtils.clamp(1-u*u,0,1);
      const wind=.106*Math.sin(phase+z*1.33+y*.87)*gain;
      attr.setXYZ(i,wind,wind*.14,0);
    }
    return attr;
  });
  geometry.morphTargetsRelative=true;
  geometry.morphAttributes.position=offsets;
  geometry.computeBoundingSphere();sail.updateMorphTargets();
  return (t:number)=>{
    const weights=sail.morphTargetInfluences!;
    weights[0]=Math.cos(t*2.16);weights[1]=Math.sin(t*2.16);
  };
}

/** A soft contact band beneath the gunwale and broken eddies alongside
 * each hull. A shared texture on a single batch keeps contact visible on
 * phones without having to render the village a second time. */
function waterlines(group:THREE.Group){
  const w=256,h=112,rgba=new Uint8Array(w*h*4),random=rng(933);
  const smooth=THREE.MathUtils.smoothstep;
  for(let row=0;row<h;row++)for(let col=0;col<w;col++){
    const x=((col+.5)/w-.5)*11,z=((row+.5)/h-.5)*4.8;
    const k=Math.max(-1,Math.min(1,x/3.88));
    const waterline=Math.max(0,(draft-.32*k**4-.082*k)/1.08);
    const width=hull(k,waterline,1)[2];
    const along=Math.max(0,Math.abs(x)-3.88);
    const dist=Math.hypot(along,Math.max(0,Math.abs(z)-width));
    const shadow=.88*(1-smooth(dist,.02,1.22));
    const ripple=dist+.079*Math.sin(2.06*x+3.7*z)+.033*Math.sin(14*x+7*z);
    const edges=Math.cos(32*ripple+random()*2);
    const froth=smooth(edges,.08,.93)*(1-smooth(dist,.157,.91))*smooth(dist,.03,.17);
    const foam=froth*(.24+.76*random());
    const alpha=shadow*.83+foam*.17;
    rgba.set([15+foam*186,38+foam*182,37+foam*183,alpha*255],(row*w+col)*4);
  }
  const map=new THREE.DataTexture(rgba,w,h);
  map.colorSpace=THREE.SRGBColorSpace;map.generateMipmaps=true;
  map.magFilter=THREE.LinearFilter;map.minFilter=THREE.LinearMipmapLinearFilter;map.needsUpdate=true;
  const material=new THREE.MeshBasicMaterial({map,transparent:true,depthWrite:false});
  material.addEventListener('dispose',()=>map.dispose());
  const mesh=new THREE.InstancedMesh(new THREE.PlaneGeometry(11,4.8).rotateX(-Math.PI/2),material,BOATS.length);
  mesh.name='Contato dos cascos com a água';mesh.renderOrder=3;mesh.visible=false;
  mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);group.add(mesh);
  return mesh;
}

type DistantGroup={batches:THREE.InstancedMesh[];count:number};
export function fleet(group:THREE.Group,mats:HarborMaterials,mobile:boolean,sample:WaveSample){
  const distant=new Map<string,DistantGroup>();
  const ships=BOATS.map((plan,i)=>{
    const key=plan.sail+'-'+plan.ink;
    let low=distant.get(key);
    if(!low){
      const template=boatGeometry(plan,mats,false,i);
      const batches=template.children.map(object=>{
        const mesh=object as THREE.Mesh;
        const batch=new THREE.InstancedMesh(mesh.geometry,mesh.material,BOATS.length);
        batch.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
        batch.name='Frota ao longe · '+mesh.name;
        batch.receiveShadow=true;batch.visible=false;group.add(batch);
        return batch;
      });
      low={batches,count:0};distant.set(key,low);
    }
    const root=new THREE.Group();root.scale.setScalar(plan.scale);root.visible=false;group.add(root);
    return {plan,root,low,wind:undefined as ((t:number)=>void)|undefined};
  });
  const nearRange=mobile?17:34;
  const wash=waterlines(group),support=new THREE.Object3D();
  return (t:number,viewer:Vec2,skyIntensity:number,steered?:ReturnType<typeof boatPose>,
    moved?:(id:number)=>ReturnType<typeof boatPose>|undefined)=>{
    wash.count=0;
    let near=0,visible=0;
    for(const low of distant.values())low.count=0;
    ships.forEach((ship,i)=>{
      const {plan,root,low}=ship;
      const helm=i===SKIFF?steered:moved?.(i);
      const limit=mobile?185:286;
      const fixed=helm??plan;
      if(Math.hypot(fixed.x-viewer.x,fixed.z-viewer.z)>limit+(plan.drift??0)){
        root.visible=false;return;
      }
      // Lod follows the hull's actual position. At the near end of a long
      // drift the crew must already stand on the detailed boat.
      const pose=helm??boatPose(plan,t,i,sample);
      const d=Math.hypot(pose.x-viewer.x,pose.z-viewer.z);
      root.visible=d<nearRange;
      if(d>limit)return;
      visible++;
      if(root.visible&&!root.children.length){
        const high=boatGeometry(plan,mats,true,i);root.add(high);
        if(plan.sail!=='bare')hangPanel(group,high.children[1] as THREE.Mesh,plan.sail==='full'?'sail':'furled');
        if(plan.sail==='full'&&!mobile)ship.wind=sailWind(high.children[1] as THREE.Mesh);
      }
      root.position.set(pose.x,pose.y,pose.z);
      root.rotation.set(pose.roll,pose.yaw,pose.pitch,'YXZ');
      if(d<(mobile?122:152)){
        support.position.set(pose.x,pose.y+.029,pose.z);
        support.rotation.copy(root.rotation);support.scale.copy(root.scale);support.updateMatrix();
        wash.setMatrixAt(wash.count++,support.matrix);
      }
      if(root.visible){
        ship.wind?.(t+i*1.09);near++;return;
      }
      root.updateMatrix();
      for(const batch of low.batches)batch.setMatrixAt(low.count,root.matrix);
      low.count++;
    });
    wash.visible=wash.count>0;
    if(wash.visible){
      wash.material.color.setScalar(.018+1.23*skyIntensity**1.49);
      wash.material.opacity=mobile?.94:.68;
      wash.instanceMatrix.needsUpdate=true;wash.computeBoundingSphere();
    }
    for(const {batches,count} of distant.values()){
      for(const batch of batches){
        batch.visible=count>0;
        if(!batch.visible)continue;
        batch.count=count;batch.instanceMatrix.needsUpdate=true;batch.computeBoundingSphere();
      }
    }
    return {visible,near};
  };
}
