import type {Vec2} from './missions.ts';
import type {Target} from './interactions.ts';
import type {FaunaAgent} from './fauna-simulation.ts';
import type {MountPosition,MountTarget,MountWorld} from './mount-controller.ts';
import {Riding,type RideTransfer} from './riding.ts';
import {ridingBody,ridingSpace} from './riding-world.ts';
import {RIDER_TRANSFER_SECONDS} from './rider-transfer.ts';

type Hero={pos:Vec2;heading:number};
type Drive=Vec2&{run:boolean;brake:boolean;allowReverse?:boolean};
type Hook={
  world:MountWorld;
  nearby:(p:Vec2)=>FaunaAgent[];
  ready:(a:FaunaAgent)=>boolean;
  hold:(a:FaunaAgent,active:boolean)=>void;
  tell:(msg:string,time:number)=>void;
  incline:(a:FaunaAgent)=>void;
};
type Segment={a:MountPosition;b:MountPosition;start:number;end:number;heading:number};
type Transfer={
  spot:RideTransfer;path:Segment[];elapsed:number;duration:number;align:number;
  returning:boolean;initial:number;
};
type Session={
  animal:FaunaAgent;transfer:Transfer|null;stopping:boolean;brake:boolean;
  blocked:number;retry:number;
};
const angle=(a:number)=>Math.atan2(Math.sin(a),Math.cos(a));
const clamp=(v:number)=>Math.max(0,Math.min(1,v));
const ease=(v:number)=>{const x=clamp(v);return x*x*(3-2*x)};
const mix=(a:number,b:number,u:number)=>a+(b-a)*u;
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const approach=(v:number,to:number,max:number)=>v+Math.max(-max,Math.min(max,angle(to-v)));
const mountPrefix='mount:ride:';
const target=(id:string,label:string,p:Vec2,y:number):Target=>({id,label,anchor:{x:p.x,z:p.z},height:y,kind:'act',available:true});
const wait='A passagem está ocupada. Procure um trecho mais largo.';
const zero={x:0,z:0};
function sequence(spot:RideTransfer,initial:number):Transfer{
  const climb=spot.phase==='mount',path:Segment[]=[];
  let a=climb?spot.from:spot.position,time=climb?0:RIDER_TRANSFER_SECONDS;
  for(const b of spot.path){
    const d=distance(a,b);
    if(d<1e-6)continue;
    const walk=d/(climb?1.9:1.21);
    path.push({a,b,start:time,end:time+walk,heading:climb?Math.atan2(b.x-a.x,a.z-b.z):spot.heading});
    time+=walk;a=b;
  }
  const finalHeading=path.at(-1)?.heading??initial;
  const align=climb?time+Math.max(.16,Math.abs(angle(spot.heading-finalHeading))/5.6):0;
  return {spot,path,elapsed:0,initial,align,duration:climb?align+RIDER_TRANSFER_SECONDS:time,returning:false};
}

/** Keep the walking animation, the assisted transfer and the animal's
 * motion mutually exclusive. Only the mounted controller owns the animal
 * from reservation until both feet are back on a clear street. */
export class RidingTrip{
  private drive=new Riding({walkSpeed:2.5});
  private hook:Hook;
  private session:Session|null=null;
  private last:{animal:FaunaAgent;foot:Vec2}|null=null;
  get parked(){return this.last}
  private amount=0;
  private frame=0;
  frameCamera(dt:number){
    this.frame+=((this.active?1:0)-this.frame)*(1-Math.exp(-dt*6));
    return this.frame*.43+.53*ease(this.amount);
  }
  private ground=0;
  private totals={mounted:0,dismounted:0,stops:0,metres:0,reversed:0,interrupted:0};
  constructor(hook:Hook){this.hook=hook;}
  get active(){return !!this.session}
  get mount(){return this.amount}
  get y(){return this.ground}
  get animal(){return this.session?.animal??null}
  get spot(){return this.session?.transfer?.spot??null}
  get seated(){return !!this.session&&!this.session.transfer}
  get heading(){return this.session?.animal.heading??0}
  get cameraLift(){return this.amount*(.23+.17*(this.animal?.scale??1))}
  get speed(){return this.animal?.speed??0}
  get phase(){
    const s=this.session,t=s?.transfer;
    if(!s)return 'foot';
    if(!t)return s.stopping?'stopping':s.brake?'brake':'ride';
    if(t.returning)return 'return';
    if(t.spot.phase==='mount')return this.amount>0?'mount':'approach';
    return this.amount>0?'dismount':'leave';
  }
  diagnostics(){
    const s=this.session;
    return {active:this.active,phase:this.phase,mount:this.mount,side:this.spot?.side??null,
      id:s?.animal.id??null,position:this.drive.state,...this.drive.diagnostics(),...this.totals};
  }
  /** Reserve the rider's transfer lane as well as the nose and haunches.
   * People walking on a different floor do not receive these ground discs. */
  bodies(){
    const state=this.drive.state;
    if(!state)return [];
    const discs=ridingSpace(state,this.hook.world);
    const spot=this.spot;
    if(spot){
      // Cover the saddle-to-shoe arc as well as the final walking lane.
      // The narrowest donkey leaves a small gap between the two discs.
      const edge=spot.position;
      discs.push({x:mix(state.x,edge.x,.67),z:mix(state.z,edge.z,.67),radius:.34});
      let a=spot.phase==='mount'?spot.from:edge;
      discs.push({...a,radius:.34});
      for(const b of spot.path){
        const n=Math.ceil(distance(a,b)/.38);
        for(let i=1;i<=n;i++)discs.push({x:mix(a.x,b.x,i/n),z:mix(a.z,b.z,i/n),radius:.34});
        a=b;
      }
    }
    return discs;
  }
  private candidate(a:FaunaAgent):MountTarget|null{
    if(a.kind!=='donkey'||!Number.isFinite(a.scale)||a.scale<.8||a.scale>1.2||!this.hook.ready(a))return null;
    return {id:a.id,kind:a.kind,x:a.x,y:a.y,z:a.z,heading:a.heading,...ridingBody(a.scale),
      approved:true,visualReady:true};
  }
  /** Stop the walking route beside a flank. Do not route through the
   * animal's centre. The final action rechecks the street after arrival. */
  approachPin(a:FaunaAgent,p:Vec2){
    const candidate=this.candidate(a);
    if(!candidate||this.active)return null;
    const h=a.heading,dist=Math.min(1.59,candidate.radius+.82);
    const flank=Math.sign((p.x-a.x)*Math.cos(h)+(p.z-a.z)*Math.sin(h))||1;
    const from=Math.atan2(p.x-a.x,a.z-p.z);
    for(const yaw of [from,h+flank*Math.PI/2,h-flank*Math.PI/2,h,h+Math.PI]){
      const x=a.x+dist*Math.sin(yaw),z=a.z-dist*Math.cos(yaw);
      const pos={x,z,y:this.hook.world.heightAt(x,z)};
      if(this.drive.previewMount(candidate,pos,this.hook.world))return {x,z};
    }
    return null;
  }
  offers(p:Vec2,y:number):Target[]{
    if(this.active)return [];
    const out:Target[]=[];
    for(const a of this.hook.nearby(p)){
      // Keep the label stable while a passer-by crosses the approach.
      // The full sweep runs at the tap and for the whole transfer.
      if(Math.hypot(a.x-p.x,a.z-p.z,a.y-y)>1.8||Math.abs(a.y-y)>.35||!this.candidate(a))continue;
      const k=Math.min(.95,.67*a.radius/Math.max(.001,distance(p,a)));
      out.push(target(mountPrefix+a.id,'Montar jumento',{x:mix(a.x,p.x,k),z:mix(a.z,p.z,k)},a.y));
    }
    return out;
  }
  controls(p:Vec2,y:number):Target[]{
    const s=this.session;
    if(!s)return [];
    if(s.transfer)return s.transfer.returning?[]:[target('mount:cancel','Cancelar',p,y)];
    if(s.stopping)return [target('mount:stay','Continuar montado',p,y)];
    return [target('mount:down',this.drive.diagnostics().canStop?'Descer do jumento':'Parar e descer',p,y)];
  }
  use(id:string,player:Hero,y:number){
    const s=this.session;
    if(id.startsWith(mountPrefix)&&!s){
      const a=this.hook.nearby(player.pos).find(v=>v.id===id.slice(mountPrefix.length));
      const option=a&&this.candidate(a);
      const result=option&&this.drive.tryMount(option,{...player.pos,y},this.hook.world);
      if(!a||!result?.ok){
        const why=result&&!result.ok?result.reason:null;
        this.hook.tell(why==='unsafe-approach'?'Aproxime-se pela outra lateral do jumento.':
          why==='no-safe-exit'||why==='unsafe-body'?'Espere a rua liberar ou conduza o jumento para um lugar aberto.':wait,3.2);
        return false;
      }
      this.ground=y;this.amount=0;
      this.session={animal:a,transfer:sequence(result.approach,player.heading),stopping:false,brake:false,blocked:0,retry:0};
      a.speed=0;a.moving=false;
      this.hook.hold(a,true);
      return true;
    }
    if(!s)return false;
    if(id==='mount:cancel'&&s.transfer&&!s.transfer.returning){
      s.transfer.returning=true;this.totals.interrupted++;return true;
    }
    if(id==='mount:stay'&&s.stopping){s.stopping=false;return true}
    if(id!=='mount:down'||s.transfer||s.stopping)return false;
    s.stopping=true;s.brake=false;return true;
  }
  private release(){
    const a=this.animal;
    if(a){
      a.homeX=a.x;a.homeZ=a.z;a.speed=0;a.moving=false;
      this.hook.hold(a,false);
    }
    this.session=null;this.drive.release();this.amount=0;
  }
  reset(){this.release();this.last=null;}
  private stepTransfer(s:Session,t:Transfer,p:Hero,h:number){
    const {spot,path,align,duration}=t;
    const climbing=spot.phase==='mount';
    if(!t.returning&&!this.drive.validTransfer(spot,this.hook.world)){
      t.returning=true;this.totals.interrupted++;this.hook.tell(wait,2.7);
    }
    t.elapsed=Math.max(0,Math.min(duration,t.elapsed+(t.returning?-h:h)));
    // A very short final leg may leave us facing away from the animal.
    // Wait until the next frame can finish the turn with no snap to the pose.
    if(climbing&&!t.returning&&t.elapsed>=align&&!this.amount&&Math.abs(angle(spot.heading-p.heading))>6.5*h)
      t.elapsed=align-1e-7;
    const f=t.elapsed;
    const transition=clamp((f-align)/RIDER_TRANSFER_SECONDS);
    this.amount=climbing?transition:1-transition;
    const m=ease(this.amount),at=spot.position,a=s.animal;
    let x=mix(at.x,a.x,m),y=mix(at.y,a.y,m),z=mix(at.z,a.z,m);
    let heading=spot.heading+angle(a.heading-spot.heading)*m;
    if(climbing&&f<align||!climbing&&this.amount===0){
      const segment=path.find(l=>f<=l.end);
      if(segment){
        const {a,b,start,end}=segment,k=clamp((f-start)/(end-start));
        x=mix(a.x,b.x,k);z=mix(a.z,b.z,k);y=this.hook.world.heightAt(x,z);
        heading=segment.heading;
        if(climbing&&segment===path.at(-1))heading+=angle(spot.heading-heading)*ease(1-(end-f)/.16);
      }else if(!climbing&&path.length)({x,y,z}=path.at(-1)!.b);
      if(t.returning&&climbing&&f<.24)heading+=angle(t.initial-heading)*ease(1-f/.24);
      heading=approach(p.heading,heading,6.5*h);
    }
    p.pos.x=x;p.pos.z=z;p.heading=heading;this.ground=y;
    if(t.returning?f>1e-8:duration-f>1e-8)return;
    if(climbing!==t.returning){
      s.transfer=null;this.amount=1;
      p.pos.x=a.x;p.pos.z=a.z;p.heading=a.heading;this.ground=a.y;
      if(climbing)this.totals.mounted++;
    }else{
      if(!climbing&&!this.drive.tryDismount(this.hook.world,spot).ok){
        t.returning=true;this.hook.tell(wait,2.7);return;
      }
      if(!climbing){this.totals.dismounted++;this.last={animal:a,foot:{...p.pos}};}
      this.release();
    }
  }
  advance(dt:number,p:Hero,input:Drive){
    const s=this.session;
    if(!s||!(dt>0))return;
    const h=Math.min(dt,.25);
    if(s.transfer){this.stepTransfer(s,s.transfer,p,h);return}
    const pressed=Math.hypot(input.x,input.z)>.08;
    if(!pressed)s.brake=false;
    if(input.brake&&!s.stopping){s.brake=true;this.totals.stops++}
    const pace=input.run?1:.45,a=s.animal;
    const movement=s.brake||s.stopping?zero:{x:input.x*pace,z:input.z*pace};
    // Pushing forward from a front-facing camera asks for a U-turn.
    // Backing up requires a pull towards the player as well as the
    // direction behind the animal. Pure world-space callers retain auto.
    const next=this.drive.update(h,movement,this.hook.world,{reverse:input.allowReverse===false?false:undefined})!;
    const d=distance(next,a),status=this.drive.diagnostics();
    this.totals.metres+=d;if(status.reverse)this.totals.reversed+=d;
    a.x=next.x;a.y=next.y;a.z=next.z;a.heading=next.heading;
    a.speed=next.speed;a.moving=a.speed>.02;
    this.hook.incline(a);
    p.pos.x=a.x;p.pos.z=a.z;p.heading=a.heading;this.ground=a.y;
    s.blocked=status.blocked?s.blocked+h:0;
    s.retry=Math.max(0,s.retry-h);
    if(s.stopping&&status.canStop){
      const spot=this.drive.previewDismount(this.hook.world);
      s.stopping=false;
      if(spot)s.transfer=sequence(spot,p.heading);
      else{this.hook.tell('Sem espaço para descer. Afaste-se um pouco.',2.8);s.retry=2.8}
    }else if(s.blocked>.28&&!s.retry&&pressed){
      s.retry=3.8;
      this.hook.tell('Solte o direcional e puxe para trás para recuar.',2.8);
    }
  }
}
