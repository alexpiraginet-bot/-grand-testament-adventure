import type {FaunaAgent} from './fauna-simulation.ts';
import type {FaunaCourtyard} from './fauna-population.ts';
import type {Household} from './household.ts';
import type {Vec2} from './missions.ts';
import {REACH,type Target} from './interactions.ts';

type Domestic=FaunaAgent&{kind:'donkey'|'chicken'};
type Response='quiet'|'grain'|'water'|'calm'|'lead'|'release';
/** A transient instruction for the existing actor. The species cache keeps
 * sole ownership of the mesh. Only a reserved donkey can be piloted. */
export type AnimalBehavior={
  postRideHold?:number;
  response:Response;elapsed:number;duration:number;settled:number;sated:number;
  leading:boolean;accompanied:boolean;attentive:boolean;approach:boolean;
  path:Vec2[];planIn:number;halted:number;offeredFrom:Vec2|null;
};

export const CARE={foodDelay:32,voiceReach:15,lock:1.15,donkeyPace:.95,chickenPace:.6} as const;

/** Dry apron just off the first market street. These are candidate yards,
 * not guaranteed spawns. The full terrain, route and body checks still apply. */
export function animalYards(start:readonly [number,number]):FaunaCourtyard[]{
  const [x,z]=start;
  return [
    {id:'bakery-hens',x:x-3.2,z:z+6.8,radius:1.2,preferred:'chicken',facing:.48},
    {id:'bakery-donkey',x:x-4.3,z:z+9.9,radius:1.7,preferred:'donkey',facing:1.14},
  ];
}
export type AnimalMarker=Vec2&{kind:Domestic['kind'];id:string;name:string};
const names={chicken:'Galinha',donkey:'Jumento'};
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
function usable(a:FaunaAgent):a is Domestic{
  return (a.kind==='chicken'||a.kind==='donkey')&&[a.x,a.y,a.z,a.radius,a.halfHeight,a.heading,a.scale].every(Number.isFinite)
    &&a.radius>0&&a.halfHeight>0&&a.scale>0;
}
function state(a:Domestic):AnimalBehavior{
  return a.care??={
    response:'quiet',elapsed:0,duration:0,settled:0,sated:0,leading:false,accompanied:false,
    attentive:false,approach:false,path:[],planIn:0,halted:0,offeredFrom:null,
  };
}
function command(a:Domestic,response:Response,duration:number){
  const c=state(a);
  c.postRideHold=0;
  c.response=response;c.elapsed=0;c.duration=duration;c.attentive=true;c.approach=false;
  c.settled=Math.max(c.settled,8);
  c.path.length=0;c.planIn=0;c.halted=0;c.offeredFrom=null;
}

const order={grain:'0',water:'0',calm:'1',lead:'2',release:'3'};
type Action=Exclude<Response,'quiet'>;
function actionId(a:Domestic,action:Action){return 'animal:'+order[action]+action+':'+a.id;}

type Home=Pick<Household,'bag'|'physics'|'say'|'persist'>;
export class AnimalCare {
  private home:Home;
  private visible:()=>readonly FaunaAgent[];
  private companion:Domestic|null=null;
  private returning:Domestic|null=null;
  private calledFor=0;
  private calls=0;
  private reunions=0;
  private lock=0;
  private gestureTime=0;
  private fed=0;
  private watered=0;
  private calmed=0;
  constructor(home:Home,visible:()=>readonly FaunaAgent[]){
    this.home=home;this.visible=visible;
  }
  get gesture(){return this.gestureTime>0;}
  get calling(){return this.returning;}
  get guiding(){return !!this.companion;}
  /** A whistle brings the actual familiar animal back via the same local
   * paths used for leading. It never captures or slows down the walker. */
  canCall(a:FaunaAgent,p:Vec2){
    if(this.lock>0||this.companion||this.returning||this.gesture||!usable(a)||a.kind!=='donkey'||
      !this.visible().includes(a)||a.care?.leading||a.care&&a.care.elapsed<a.care.duration)return false;
    const d=distance(p,a),y=this.home.physics.heightAt(p.x,p.z);
    return d>=2.55&&d<=CARE.voiceReach&&y>=.25&&Math.abs(a.y-y)<2.5;
  }
  call(a:FaunaAgent,p:Vec2){
    if(!this.canCall(a,p)||!usable(a))return false;
    this.returning=a;this.calls++;this.calledFor=0;
    command(a,'lead',.68);
    const c=state(a);c.leading=true;c.accompanied=true;
    this.lock=CARE.lock;
    return true;
  }
  stopCall(){
    const a=this.returning;
    if(!a)return;
    this.returning=null;this.calledFor=0;
    this.release(a);
    const c=state(a);c.elapsed=c.duration=0;c.response='quiet';c.postRideHold=2.8;
  }
  get walkSpeed(){return !this.companion?null:this.companion.kind==='chicken'?CARE.chickenPace:CARE.donkeyPace;}
  riders(p:Vec2){
    if(this.lock>0||this.gesture||this.returning)return [];
    return this.visible().filter(a=>usable(a)&&a.kind==='donkey'&&(!this.companion||this.companion===a)
      &&(!a.care||a.care.elapsed>=a.care.duration)&&this.reachable(a,p));
  }
  /** Reserve the same agent that was selected on foot. This flag also
   * keeps its sector alive while crossing a population boundary. */
  riding(a:FaunaAgent,active:boolean){
    if(!usable(a)||a.kind!=='donkey')return;
    this.stopCall();
    if(a===this.companion)this.companion=null;
    command(a,'quiet',0);
    const c=state(a);
    // Keep the travelled animal in the same local slot after dismount,
    // until it leaves the streaming radius, just like a led animal.
    c.accompanied=true;c.leading=false;
    if(!active){c.postRideHold=3.4;this.lock=Math.max(this.lock,.45);}
  }
  markers():AnimalMarker[]{
    return this.visible().filter(usable).map(a=>({id:a.id,x:a.x,z:a.z,kind:a.kind,name:names[a.kind]}));
  }
  private reachable(a:Domestic,p:Vec2){
    if(!Number.isFinite(p.x)||!Number.isFinite(p.z)||distance(p,a)>REACH.act+.67*a.radius)return false;
    // VisibleApprovedAgents includes animals behind stone walls. Reject both
    // the body line and the lower line toward a hen behind a bench.
    const {physics}=this.home;
    const y=physics.heightAt(p.x,p.z);
    return y>=0&&a.y>=.25&&Math.abs(a.y-y)<=REACH.rise&&physics.clearLine(p,a)
      &&physics.ray({...p,y:y+1.05},{x:a.x,y:a.y+a.halfHeight,z:a.z},.018)===1;
  }
  targets(p:Vec2):Target[]{
    if(this.lock>0||this.returning)return [];
    const targets:Target[]=[];
    for(const a of this.visible()){
      if(!usable(a))continue;
      const c=a.care;
      if(a===this.companion){
        // A voice cue, available even when the animal follows behind. A
        // nearby physical action, chosen target or mission takes priority.
        if(distance(p,a)<=CARE.voiceReach)targets.push({id:actionId(a,'release'),kind:'talk',
          label:a.kind==='donkey'?'Soltar jumento':'Soltar galinha',anchor:{x:p.x,z:p.z},
          height:this.home.physics.heightAt(p.x,p.z),available:true});
        continue;
      }
      if((c&&c.elapsed<c.duration)||!this.reachable(a,p))continue;
      const ratio=Math.min(.95,.67*a.radius/Math.max(.0001,distance(p,a)));
      const anchor={x:a.x+(p.x-a.x)*ratio,z:a.z+(p.z-a.z)*ratio};
      const add=(choice:Action,label:string)=>targets.push({id:actionId(a,choice),kind:'act',label,anchor,height:a.y,available:true});
      const bird=a.kind==='chicken';
      const supply=bird?this.home.bag.grain:this.home.bag.water;
      if(!(c&&c.sated>0)&&supply>0)add(bird?'grain':'water',bird?'Oferecer grãos':'Dar água ao jumento');
      if(!c||c.settled<=0)add('calm',bird?'Acalmar galinha':'Acalmar jumento');
      if(!this.companion)add('lead',bird?'Chamar galinha':'Conduzir jumento');
    }
    return targets;
  }
  /** The outer ContextAction has rechecked the label, focus and facing cone.
   * Revalidate ownership and inventory here to reject stale and repeated input. */
  use(id:string,p:Vec2):boolean{
    if(!id.startsWith('animal:')||!this.targets(p).some(t=>t.id===id))return false;
    const i=id.indexOf(':',7),choice=id.slice(8,i) as Action;
    const a=this.visible().find(b=>b.id===id.slice(i+1));
    if(!a||!usable(a))return false;
    const bird=a.kind==='chicken';
    const c=state(a),life=this.home;
    switch(choice){
      case 'grain':
      case 'water':{
        if(!this.reachable(a,p)||life.bag[choice]<1||c.sated>0||bird!==(choice==='grain'))return false;
        life.bag[choice]--;life.persist();
        command(a,choice,bird?2.65:3.55);c.sated=CARE.foodDelay;
        c.offeredFrom={x:p.x,z:p.z};
        // Turn before the handoff. Once offered, the food remains in place
        // if the player immediately continues down the street.
        const angle=Math.atan2(p.x-a.x,a.z-p.z)-a.heading;
        c.elapsed=-Math.abs(Math.atan2(Math.sin(angle),Math.cos(angle)))/2.65;
        if(bird)this.fed++;else this.watered++;
        life.say(bird?'A galinha está comendo os grãos.':'O jumento está bebendo água.',2.7);
        break;
      }
      case 'calm':
        command(a,choice,2.1);this.calmed++;
        life.say(bird?(life.bag.grain?'A galinha se acalmou.':'A galinha se acalmou. Procure grãos nos cestos.'):
          (life.bag.water?'O jumento se acalmou.':'O jumento se acalmou. Pegue água no jarro.'),3.2);
        break;
      case 'lead':
        if(this.companion)return false;
        this.companion=a;command(a,choice,.8);c.leading=true;c.accompanied=true;
        life.say(bird?'A galinha vai seguir você. Caminhe devagar.':'O jumento vai seguir você. Use as ruas largas.',3.4);
        break;
      case 'release':
        if(this.companion!==a)return false;
        this.release(a);
        life.say(bird?'A galinha ficou por aqui.':'O jumento ficou por aqui.',2.5);
        break;
      default:return false;
    }
    this.lock=CARE.lock;
    this.gestureTime=choice==='release'?.48:1.35-c.elapsed;
    return true;
  }
  private release(a:Domestic){
    this.companion=null;
    command(a,'release',1.15);state(a).leading=false;
    // Return to ambient behaviour at this dry, occupied-safe position.
    a.homeX=a.x;a.homeZ=a.z;
  }
  tick(dt:number,p:Vec2){
    if(!Number.isFinite(dt)||dt<=0||![p.x,p.z].every(Number.isFinite))return;
    dt=Math.min(.1,dt);
    this.lock=Math.max(0,this.lock-dt);this.gestureTime=Math.max(0,this.gestureTime-dt);
    const visible=this.visible();
    if(this.companion&&!visible.includes(this.companion))this.release(this.companion);
    if(this.returning){
      const a=this.returning,d=distance(a,p);
      this.calledFor+=dt;
      if(!visible.includes(a)||d>CARE.voiceReach+3||(a.care?.halted??0)>6||this.calledFor>24){
        this.stopCall();this.home.say('O jumento ficou esperando. Tente chegar mais perto pela rua.',3.1);
      }else if(d<=1.73&&this.reachable(a,p)){
        this.stopCall();this.lock=0;this.reunions++;this.home.say('O jumento reconheceu o assobio.',2.5);
      }
    }
    for(const a of visible){
      if(!usable(a))continue;
      const d=distance(a,p);
      if(!a.care&&d>3.8)continue;
      const c=state(a);
      c.elapsed=Math.min(c.duration,c.elapsed+dt);c.sated=Math.max(0,c.sated-dt);
      c.settled=Math.max(0,c.settled-dt);
      if(c.postRideHold)c.postRideHold=Math.max(0,c.postRideHold-dt);
      if(c.elapsed>=c.duration){c.response='quiet';c.offeredFrom=null;}
      if(c.leading&&a!==this.returning&&(d>CARE.voiceReach||c.halted>7)){
        this.release(a);
        this.home.say(a.kind==='donkey'?'O jumento ficou esperando. Volte pela rua.':'A galinha ficou para trás.',3);
      }
      const lured=a.kind==='chicken'&&this.home.bag.grain>0&&c.sated<=0;
      c.attentive=c.leading||c.elapsed<c.duration||d<(lured?3.6:a.radius+1.81)&&this.home.physics.clearLine(a,p);
      c.approach=lured&&c.attentive&&!c.leading&&c.elapsed>=c.duration;
      if(!c.attentive&&!c.accompanied&&c.sated===0&&c.settled===0&&d>4)delete a.care;
    }
  }
  diagnostics(){
    const a=this.companion;
    return {fed:this.fed,watered:this.watered,calmed:this.calmed,leading:a?.id??null,
      calling:this.returning?.id??null,calledFor:this.calledFor,calls:this.calls,reunions:this.reunions,
      walkSpeed:this.walkSpeed,gesture:this.gesture,
      responding:this.visible().filter(a=>a.care&&a.care.response!=='quiet').map(a=>({id:a.id,
        response:a.care!.response,elapsed:a.care!.elapsed,duration:a.care!.duration}))};
  }
}
