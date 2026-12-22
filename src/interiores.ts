import * as THREE from 'three/webgpu';
import type {Dwelling} from './dwelling-plan.ts';
import type {HouseMaps} from './facade-materials.ts';
import type {Vec2} from './missions.ts';
import {material} from './village-geometry.ts';
import {buildingPoint} from './world-layout.ts';
import {loom,hangingRug} from './quarter-cloth.ts';
import {pantryMaterial} from './quarter-pantry.ts';
import {beatenEarth,clayWash,indoorFloor} from './interiores-surfaces.ts';
import {dryingRack,pins,shelfGoods,sleepingMat,wallShelf,winnowingTray} from './interiores-detail.ts';
import {fabrics,interiorPlan,isCloth,isStock,nearbyRooms,stock,type Dressing,type IndoorPart} from './interiores-layout.ts';

type Bin=Dressing|'shelf'|'rail'|'contact';
const dyes=[0xfaf3e7,0xd6cec4,0xebecdf,0xeee6d6,0xe9e1d5];
const clothTone=[0xfff4d3,0xe1ded4,0xffeadd,0xdce0cb];

/** The extra detail follows the player in a compact instance pool.
 * The doors and the basic silhouettes of fixtures are rendered independently.
 * No mesh, texture, or material is created individually for a house. */
export function interiors(homes:Dwelling[],maps:HouseMaps,mobile:boolean,soft:THREE.Texture){
  const group=new THREE.Group();group.name='Pátio e aposentos';
  const active=new Set<number>(),pools=new Map<Bin,THREE.InstancedMesh>();
  const capacity=(mobile?2:4)*12;
  const wood=material(maps.wood,.55),woven=loom(mobile);
  const pantry=pantryMaterial(true);
  const shadow=new THREE.MeshBasicMaterial({map:soft,transparent:true,opacity:.63,color:0x241507,
    depthWrite:false,polygonOffset:true,polygonOffsetFactor:-1});
  const add=(key:Bin,g:THREE.BufferGeometry,m:THREE.Material,cast=true)=>{
    const batch=new THREE.InstancedMesh(g,m,capacity);
    batch.name='Interior / '+key;
    batch.count=0;batch.frustumCulled=false;
    batch.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    batch.visible=false;batch.castShadow=cast;batch.receiveShadow=m!==shadow;
    pools.set(key,batch);group.add(batch);
  };
  add('floor',indoorFloor(),beatenEarth(mobile),false);
  add('wash',clayWash(),material(maps.earth,.38),false);
  add('bedding',sleepingMat(mobile),woven,false);
  add('rail',pins(),wood);
  add('herbs',dryingRack(mobile),woven);
  add('tray',winnowingTray(mobile),woven);
  add('shelf',wallShelf(),wood);
  add('contact',new THREE.PlaneGeometry(1,1),shadow,false);
  for(const kind of stock)add(kind,shelfGoods(kind),pantry);
  for(const [index,kind] of fabrics.entries())add(kind,hangingRug([2,5,1][index],mobile).geometry,woven);
  const obj=new THREE.Object3D(),rgb=new THREE.Color();
  function place(key:Bin,frame:IndoorPart,h:Dwelling,y=frame.y,z=0,width=frame.width,height=frame.height,depth=1,tone=0xffffff){
    const slot=pools.get(key)!,n=slot.count++;
    const b=h.plan,rot=b.rot+frame.rot,at=buildingPoint(b,frame.x,frame.z);
    obj.position.set(at.x+Math.sin(rot)*z,b.y+y,at.z+Math.cos(rot)*z);
    obj.rotation.set(0,rot,0);obj.scale.set(width,height,depth);obj.updateMatrix();
    slot.setMatrixAt(n,obj.matrix);
    slot.setColorAt(n,rgb.setHex(tone));
  }
  function decorate(h:Dwelling){
    active.add(h.id);
    const tone=dyes[h.id%dyes.length];
    const thread=clothTone[h.id%clothTone.length];
    for(const part of interiorPlan(h)){
      const {kind,width:w,height:l,y}=part;
      if(kind==='floor')place(kind,part,h,y,0,w,1,l,tone);
      else if(kind==='wash')place(kind,part,h,y,0,w,l,1,thread);
      else if(kind==='bedding')place(kind,part,h,y,0,1,1,1,thread);
      else if(isStock(kind)){
        place('contact',part,h,y-.092,.018,w*1.23,.508);
        place('shelf',part,h);
        place(kind,part,h);
      }else{
        const rug=isCloth(kind),height=rug?1.24:.87;
        place('contact',part,h,y-l*(rug?.514:.302),.018,w*1.17,height*l);
        place('rail',part,h);
        place(kind,part,h,y,rug?.094:0,w,l,1,thread);
      }
    }
  }
  let lastX=Infinity,lastZ=Infinity,last=-1;
  function update(p:Vec2,here:number|undefined,open:(id:number)=>boolean){
    if((here??-1)===last&&(lastX-p.x)**2+(lastZ-p.z)**2<.42**2)return;
    lastX=p.x;lastZ=p.z;last=here??-1;
    const wanted=nearbyRooms(homes,p,open,mobile);
    if(active.size===wanted.length&&wanted.every(h=>active.has(h.id)))return;
    active.clear();
    for(const g of pools.values())g.count=0;
    for(const h of wanted)decorate(h);
    for(const g of pools.values()){
      g.visible=g.count>0;
      if(!g.visible)continue;
      g.instanceMatrix.needsUpdate=true;
      if(g.instanceColor)g.instanceColor.needsUpdate=true;
    }
  }
  return {group,active,update};
}
