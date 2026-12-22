import * as THREE from 'three/webgpu';
import type {Grip} from './physics/handling.ts';
import type {Target} from './interactions.ts';
import type {Household} from './household.ts';
import type {MarketPlay} from './market-play.ts';
import type {HouseMaps} from './facade-materials.ts';
import type {Segment} from './world-layout.ts';
import type {houses} from './village-houses.ts';
import {workSites} from './handwork-layout.ts';
import {handworkArt} from './handwork-art.ts';
import {Workshop,type Walker,type Point3,type Piece,type ItemKind} from './handwork-physics.ts';
import {gripLayer,type FishingGesture} from './handwork-pose.ts';

type Transfer={id:number;from:Point3;t:number;duration:number;yaw:number;toss:boolean};
const pose=({x,y,z}:Point3)=>({x,y,z});
const lerp=(a:number,b:number,t:number)=>a+(b-a)*t;
const tray=(v:Transfer,end:Point3,t:number)=>{
  const q=v.toss?1-(1-t)**2:t*t*(3-2*t);
  return {x:lerp(v.from.x,end.x,q),y:lerp(v.from.y,end.y,q)+Math.sin(t*Math.PI)*.078,z:lerp(v.from.z,end.z,q)};
};

/** The rendering layer never owns trade inventory. It can show a delivery
 * jar only for the duration of a genuine order in the market system. */
export function handwork(town:ReturnType<typeof houses>,root:THREE.Group,life:Household,trade:MarketPlay,maps:HouseMaps,mobile:boolean,routes:Segment[]){
  const tables=workSites({terrain:town.physics.terrain,physics:town.physics,homes:town.homes,
    stations:town.market,keep:routes,obstacles:[...town.boxes,...town.thresholds]});
  const sim=new Workshop(town.physics,tables);
  const art=handworkArt(maps,tables,mobile),grip=gripLayer(root);
  let saveId='',writable=false,local=false,follow=0;
  let sound:((kind:ItemKind,broken:boolean)=>void)|undefined;
  sim.onImpact=hit=>{
    follow=Math.max(follow,hit.broken?1.16:.66);
    sound?.(hit.kind,hit.broken);
    if(hit.broken)life.say(hit.kind==='jar'?'O jarro quebrou. Recolha os cacos.':'A tigela quebrou. Recolha os cacos.',3.1);
  };
  let transfer:Transfer|null=null;
  const regional=!!town.physics.terrain.region;
  const key=()=> (regional?'gta.workshop.r17.':'gta.workshop.r16.')+saveId;
  const reset=sim.encode();
  function bind(){
    if(!life.saveId||saveId===life.saveId)return;
    saveId=life.saveId;transfer=null;follow=0;sim.restore(reset,false);
    try{
      const raw=localStorage.getItem(key());
      writable=local=raw===null||sim.restore(raw,!!trade.destination);
      if(raw===null&&regional){
        // Import at most once. A legacy arrangement with incompatible
        // shelves must not disable saving on the independent regional map.
        const legacy=localStorage.getItem('gta.workshop.r16.'+saveId);
        if(legacy!==null)sim.restore(legacy,!!trade.destination);
        localStorage.setItem(key(),sim.encode());
      }
    }catch{writable=local=false;}
  }
  function persist(){
    if(!(sim.dirty||sim.pending)||!writable||!saveId||saveId!==life.saveId)return;
    try{localStorage.setItem(key(),sim.encode());local=true;}
    catch{local=false;}
    sim.dirty=false;
  }
  function targets(p:Walker):Target[]{
    bind();
    return trade.destination||transfer?[]:sim.targets(p);
  }
  const heldAt=new THREE.Vector3();
  function use(id:string,p:Walker){
    bind();
    if(transfer||trade.destination)return false;
    const item=sim.held;
    const result=sim.use(id,p);
    if(result.note)life.say(result.note,result.ok?2.3:3.1);
    if(result.ok&&result.piece){
      const v=result.piece;
      const toss=id==='work:toss';
      if(v.mode==='moving')follow=toss?1.55:1.13;
      transfer={id:v.id,from:pose(item?heldAt:v),t:0,toss,
        duration:toss?.182:v.mode==='moving'?.128:.325,yaw:item?-p.heading:v.yaw};
      persist();
    }
    return result.ok;
  }
  function canTrade(id:number){
    if((sim.held||transfer)&&trade.stations[id]?.kind==='potter'){
      life.say('Apoie o objeto antes de pegar o jarro da encomenda.');
      return false;
    }
    return true;
  }
  const delivery:Piece={id:-1,kind:'jar',mode:'held',table:-1,slot:-1,x:0,y:0,z:0,yaw:0,
    vx:0,vy:0,vz:0,leanX:0,leanZ:0,spinX:0,spinZ:0,roll:0,rollAxis:0,normalX:0,normalZ:0};
  function update(p:Walker,dt:number,fishing?:FishingGesture,stowed=false,loose?:Grip){
    bind();
    follow=Math.max(0,follow-dt);
    sim.step(dt,p.pos);
    // Explicit saves can checkpoint the replacement timer. Per-frame
    // updates write only when something actually changed its state.
    if(!sim.active&&sim.dirty)persist();
    const carry=trade.destination?delivery:sim.held;
    const release=transfer?.toss?Math.min(1,(transfer.t+dt)/transfer.duration):undefined;
    heldAt.copy(grip.update(stowed||loose?.toss!==undefined?null:carry?.kind??loose?.kind??null,dt,
      stowed||loose?undefined:fishing,release??loose?.toss,loose?.radius));
    art.begin(p.pos);
    if(transfer){
      transfer.t+=dt;
      if(transfer.t>=transfer.duration)transfer=null;
    }
    for(const v of sim.items){
      if(v.mode==='broken'||v.mode==='held'&&(!root.visible||stowed))continue;
      let at:Point3=v,yaw=v.yaw;
      if(v.mode==='held'){at=heldAt;yaw=-p.heading;}
      if(transfer?.id===v.id){
        const t=transfer.t/transfer.duration;
        at=tray(transfer,at,t);
        const delta=yaw-transfer.yaw;
        yaw=transfer.yaw+Math.atan2(Math.sin(delta),Math.cos(delta))*t;
      }
      art.draw(p.pos,v,at,yaw,v.mode==='rest'&&transfer?.id!==v.id);
    }
    if(carry===delivery&&root.visible&&!stowed)art.draw(p.pos,delivery,heldAt,-p.heading,false);
    art.debris(p.pos,sim.debris.breaks);
    art.end();
    return loose&&!stowed?grip.center():null;
  }
  return {group:art.group,boxes:sim.boxes,tables,blocked:sim.blocked.bind(sim),ray:sim.ray.bind(sim),
    setBlocker:sim.setBlocker.bind(sim),setBystander:sim.setBystander.bind(sim),targets,use,canTrade,update,persist,
    pieces:sim.items.length,
    setClayContacts:(on:boolean)=>{sim.debris.advanced=on;},
    onImpact:(fn:(kind:ItemKind,broken:boolean)=>void)=>{sound=fn;},
    get carrying(){return !!sim.held||!!trade.destination||!!transfer;},
    get framing(){return Math.max((sim.held||trade.destination||transfer) ? .68 : 0, Math.min(1,follow/.54));},
    snapshot:()=>({tables:tables.map(t=>({...t,box:{...t.box},approach:{...t.approach}})),
      items:sim.items.map(v=>v.mode==='held'?{...v,...pose(heldAt)}:{...v}),
      held:sim.held?.id??null,delivery:!!trade.destination,active:sim.active,
      clayContacts:sim.debris.advanced,hz:sim.debris.hz,clayHits:sim.debris.contacts,
      broken:sim.broken,lastImpact:sim.lastImpact&&{...sim.lastImpact},
      shards:sim.debris.breaks.flatMap(b=>b.parts.map(f=>({...pose(f),id:b.id,rest:f.sleep,ground:f.floor}))),
      transfer:transfer?.id??null,grip:grip.diagnostics(),local})};
}
