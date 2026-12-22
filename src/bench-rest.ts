import type {Vec2} from './missions.ts';
import {REACH,type Target} from './interactions.ts';
import type {Station} from './market-layout.ts';
import type {Drive,Traversal,Walker} from './traversal.ts';
import {footpath} from './cartography-route.ts';
import {localPoint} from './dwelling-plan.ts';
import {buildingPoint} from './world-layout.ts';
import {BODY_HEIGHT,BODY_RADIUS,type VillagePhysics} from './village-physics.ts';

type Blocked=(x:number,z:number)=>boolean;
type Floor=Pick<Traversal,'standing'|'wet'|'air'|'y'|'vx'|'vz'>;
const idle:Drive={x:0,z:0,jump:false,run:false};
const delta=(a:number,b:number)=>Math.atan2(Math.sin(b-a),Math.cos(b-a));
const ease=(t:number)=>t*t*(3-2*t);
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const leaveId='bench:leave';
type Stage='walk'|'turn'|'lower'|'sit'|'rise';
type Seat={id:number;feet:Vec2;via:Vec2[];hip:Vec2;floor:number;top:number;padded:boolean;heading:number;stage:Stage;
  time:number;turn:number;from:number;progress:number;inset:number;jump:boolean;quick:boolean};

/** Rest is a short approach over the ordinary movement controller. Feet
 * stay outside the seat collider throughout. Only the visual pelvis travels
 * back over the boards. MarketPlay retains the clock and all save effects. */
export function benchRest(physics:VillagePhysics,busy:Blocked){
  let seat:Seat|null=null;
  const reset=()=>{seat=null;};
  function begin(s:Station,body:Walker,m:Floor){
    if(s.kind!=='seat'||s.tipped||!m.standing||m.wet||m.air>.02||!Number.isFinite(m.y+body.heading)||
      Math.abs(m.y-physics.heightAt(body.pos.x,body.pos.z))>.025||seat)return false;
    const p=body.pos,q=localPoint(s,p.x,p.z),near=q.z>=0?1:-1;
    const box=s.colliders[0];
    if(box?.top===undefined||!Number.isFinite(q.x+q.z+box.top)||physics.at(p.x,p.z)||busy(p.x,p.z))return false;
    if(Math.hypot(Math.max(0,Math.abs(q.x)-box.hx),Math.max(0,Math.abs(q.z)-box.hz))>REACH.act)return false;
    const walk=(a:Vec2,b:Vec2)=>
      distance(physics.moveBody(a,b.x-a.x,b.z-a.z,physics.heightAt(a.x,a.z),true,busy),b)<.002;
    // If two pieces of furniture share a narrow corner, try the existing
    // footpath solver once per available spot. Allow at most a few steps.
    const detour=(to:Vec2)=>{
      const job=footpath({blocked:(x,z)=>physics.blocked(x,z)||!!physics.at(x,z)||busy(x,z),
        heightAt:(x,z)=>physics.heightAt(x,z)},p,to,10);
      let result=job.next();
      while(!result.done)result=job.next();
      const path=result.value.points;
      let length=0;
      for(let i=1;i<path.length;i++){
        length+=distance(path[i-1],path[i]);
        if(length>3.02||!walk(path[i-1],path[i]))return null;
      }
      return path.length?path.slice(1,-1):null;
    };
    // Near the short end of a bench the direct diagonal cuts the boards.
    // Go around the rounded corner. If a post obstructs one side, try the
    // other side only when the player is already beyond the end.
    const edge=box.hx+BODY_RADIUS+.016;
    for(const side of Math.abs(q.x)>box.hx+BODY_RADIUS-.08?[near,-near]:[near]){
      const corner=side*q.z<box.hz+BODY_RADIUS?
        buildingPoint(s,Math.sign(q.x)*(side===near?Math.min(Math.abs(q.x),edge):edge),side*.567):undefined;
      const easy=!corner||walk(p,corner);
      // Three planks at .466 m and a folded cloth centred on local X=-.26.
      // Keep both halves of the pelvis on the same level.
      for(const x of q.x<.025?[-.26,.31]:[.31,-.26]){
        const feet=buildingPoint(s,x,side*.552),hip=buildingPoint(s,x,side*.095);
        const floor=physics.heightAt(feet.x,feet.z),top=s.y+(x<0?.5065:.466);
        if(floor<.08||top-floor<.43||top-floor>.646||
          busy(feet.x,feet.z)||busy(hip.x,hip.z)||physics.blocked(feet.x,feet.z)||
          Math.abs(physics.supportAt(hip.x,hip.z,box.top,false)-box.top)>.002||
          physics.ceilingAt(feet.x,feet.z,floor)<floor+BODY_HEIGHT+.02)continue;
        const direct=easy&&(!corner||distance(p,corner)+distance(corner,feet)<2.8)&&walk(corner??p,feet);
        const via=direct?(corner?[corner]:[]):detour(feet);
        if(!via)continue;
        const lean=physics.moveBody(feet,hip.x-feet.x,hip.z-feet.z,box.top,false,busy);
        if(distance(lean,hip)>.002)continue;
        seat={id:s.id,feet,via,hip,floor,top,padded:x<0,heading:Math.atan2(side*Math.sin(s.rot),-side*Math.cos(s.rot)),
          stage:'walk',time:0,turn:0,from:0,progress:0,inset:.457,jump:false,quick:false};
        return true;
      }
    }
    return false;
  }
  function leave(){
    if(!seat)return;
    if(!seat.progress)reset();
    else seat.stage='rise';
  }
  function guide(body:Walker,m:Floor,d:Drive,dt:number):Drive {
    const a=seat;
    if(!a||!(dt>0))return d;
    const p=body.pos,dist=distance(p,a.feet);
    if(!m.standing||m.wet||d.loaded||d.walkSpeed!=null||!Number.isFinite(dist+dt)||
      dist>(a.stage==='walk'?2.85:.035)||Math.abs(m.y-physics.heightAt(p.x,p.z))>.03){
      reset();return d;
    }
    const manual=d.jump||Math.hypot(d.x,d.z)>.08;
    const occupied=busy(a.feet.x,a.feet.z)||busy(a.hip.x,a.hip.z);
    if(manual||occupied){
      if(!a.progress){reset();return d;}
      a.jump||=d.jump;
      a.quick=true;a.stage='rise';
    }
    if(a.stage==='rise'){
      a.progress=Math.max(0,a.progress-dt/(a.quick?.195:.48));
      if(a.progress>1e-8)return idle;
      reset();return a.jump?{...d,jump:true}:d;
    }
    if(a.stage==='walk'){
      a.time+=dt;
      if(a.time>2.72){reset();return d;}
      if(a.via.length&&distance(p,a.via[0])<.055)a.via.shift();
      const target=a.via[0]??a.feet,remaining=distance(p,target);
      if(remaining>.006){
        const speed=Math.min(1.55,remaining/(dt+.028),Math.sqrt(18*remaining));
        return {...idle,x:(target.x-p.x)/remaining,z:(target.z-p.z)/remaining,walkSpeed:speed};
      }
      if(Math.hypot(m.vx,m.vz)>.02)return idle;
      a.inset=distance(p,a.hip);a.floor=m.y;
      a.stage='turn';a.time=0;a.from=body.heading;a.turn=delta(body.heading,a.heading);
    }
    if(a.stage==='turn'){
      a.time+=dt;
      const u=Math.min(1,a.time/(.18+.43*Math.abs(a.turn)/Math.PI));
      body.heading=a.from+a.turn*ease(u);
      if(u>=1)a.stage='lower';
    }else if(a.stage==='lower'){
      a.progress+=dt/.75;
      if(a.progress>=1-1e-8){a.progress=1;a.stage='sit';}
    }
    return idle;
  }
  function actions(list:Target[],p:Vec2,y:number){
    if(!seat)return;
    const id='station:'+seat.id,i=list.findIndex(t=>t.id===id);
    if(i>=0)list.splice(i,1);
    if(seat.stage!=='rise')list.unshift({id:leaveId,kind:'act',label:seat.progress?'Levantar':'Parar',
      available:true,anchor:{...p},height:y});
  }
  function pose(){
    if(!seat?.progress)return;
    return {weight:ease(seat.progress),surface:seat.top-seat.floor,inset:seat.inset,padded:seat.padded};
  }
  function diagnostics(){return seat?{id:seat.id,stage:seat.stage,...pose()}:null;}
  return {begin,guide,actions,leave,reset,diagnostics,leaveId,get active(){return !!seat;},get pose(){return pose();},
    get cameraDrop(){return seat?ease(seat.progress)*(.78-seat.top+seat.floor):0;},
    get cameraTilt(){return seat?ease(seat.progress)*.39:0;}};
}
