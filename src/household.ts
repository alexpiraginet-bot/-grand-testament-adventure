import {buildingPoint} from './world-layout.ts';
import {localPoint,type FixtureKind,type Dwelling,type Fixture} from './dwelling-plan.ts';
import type {VillagePhysics} from './village-physics.ts';
import type {Vec2} from './missions.ts';
import type {Target} from './interactions.ts';

export type SunPeriod='morning'|'sunset'|'night';
export const PERIODS:SunPeriod[]=['morning','sunset','night'];
export const PERIOD_LABEL={morning:'Manhã',sunset:'Entardecer',night:'Noite'} as const;
export const WORK_SECONDS={mill:1.9,oven:3.8};
export const FIXTURE_NAMES:Record<FixtureKind,string>={
  oven:'Forno',mill:'Moinho',grain:'Cesto de grãos',water:'Jarro de água',lamp:'Lamparina',mat:'Esteira',
};
const nextPeriod=(p:SunPeriod)=>PERIODS[(PERIODS.indexOf(p)+1)%PERIODS.length];
type Job={kind:'mill'|'oven';house:number;remaining:number};
export type Satchel={grain:number;water:number;flour:number;bread:number};
const fresh=():Satchel=>({grain:2,water:1,flour:0,bread:0});
const units=['grain','water','flour','bread'] as const;
export const LIMIT=6;
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
type SaveSlot=Pick<Storage,'getItem'|'setItem'>;
const newTrade=()=>({coins:1,delivered:0,destination:-1,figs:0});
type HouseholdState={v:1;trade:ReturnType<typeof newTrade>;open:number[];lamps:number[];bag:Satchel;period:SunPeriod;job:Job|null};

// The household is scoped to this browser and this save, independent of
// scripture progress and the cloud schema. Reject partial or future records.
function decode(raw:string,physics:VillagePhysics):HouseholdState|null{
  if(raw.length>24000)return null;
  const state=JSON.parse(raw);
  if(!state||state.v!==1||!PERIODS.includes(state.period))return null;
  const known=(id:number)=>Number.isInteger(id)&&physics.doors.has(id);
  for(const a of [state.open,state.lamps]){
    if(!Array.isArray(a)||a.length>physics.doors.size||!a.every(known))return null;
  }
  if(!state.bag||!units.every(k=>Number.isInteger(state.bag[k])&&state.bag[k]>=0&&state.bag[k]<=LIMIT))return null;
  const job=state.job as Job|null;
  if(job!==null&&(!job||(job.kind!=='mill'&&job.kind!=='oven')||!known(job.house)||
    !physics.doors.get(job.house)!.home.fixtures.some(f=>f.kind===job.kind)||
    !Number.isFinite(job.remaining)||job.remaining<=0||job.remaining>WORK_SECONDS[job.kind]))return null;
  const trade=state.trade??newTrade();
  if(!Object.keys(newTrade()).every(k=>Number.isSafeInteger(trade[k])&&trade[k]>=(k==='destination'?-1:0)&&trade[k]<1e7))return null;
  return {v:1,trade:{coins:trade.coins,delivered:trade.delivered,destination:trade.destination,figs:trade.figs},bag:{grain:state.bag.grain,water:state.bag.water,flour:state.bag.flour,bread:state.bag.bread},
    open:state.open,lamps:state.lamps,period:state.period,job:job&&{house:job.house,kind:job.kind,remaining:job.remaining}};
}

export function fixturePoint(h:Dwelling,f:Fixture){return buildingPoint(h.plan,f.x,f.z);}
export function fixtureLabel(kind:FixtureKind,on=false,period:SunPeriod='morning'){
  switch(kind){
    case 'grain':return 'Pegar grãos';
    case 'water':return 'Encher cantil';
    case 'mill':return 'Moer grãos';
    case 'oven':return 'Assar pão';
    case 'lamp':return on?'Apagar luz':'Acender luz';
    case 'mat':return period==='night'?'Amanhecer':'Descansar';
  }
}

/** Shared, deterministic state for physical stations, lights and timed work. */
export class Household {
  physics:VillagePhysics;
  saveId='';
  trade=newTrade();
  period:SunPeriod='morning';
  bag:Satchel=fresh();
  lamps=new Set<number>();
  job:Job|null=null;
  notice='';
  noticeLeft=0;
  local=true;
  private slot:SaveSlot|null=null;
  private key='';
  private writable=false;
  private knownOpen='';
  constructor(physics:VillagePhysics){
    this.physics=physics;
    this.reset();
  }
  private reset(){
    this.bag=fresh();this.trade=newTrade();this.job=null;this.period='morning';
    this.notice='';this.noticeLeft=0;this.lamps.clear();
    for(const id of this.physics.doors.keys())if(id%3===1)this.lamps.add(id);
    this.physics.restore();
  }
  bind(saveId:string,slot:SaveSlot|null){
    this.reset();
    this.slot=slot;this.saveId=saveId;
    const regional=!!this.physics.terrain.region;
    this.key=(regional?'gta.village.r17.':'gta.village.r16.')+saveId;
    this.writable=this.local=!!slot;
    try{
      // Import an earlier village once. The original save stays available
      // if the player selects the smaller map on a lower-end device.
      const raw=slot?.getItem(this.key)??(regional?slot?.getItem('gta.village.r16.'+saveId):null);
      if(raw!=null){
        const data=decode(raw,this.physics);
        if(data){
          this.physics.restore(data.open);
          this.trade=data.trade;this.bag=data.bag;this.period=data.period;this.job=data.job;this.lamps=new Set(data.lamps);
        }else this.writable=this.local=false;
      }
    }catch{this.writable=this.local=false;}
    this.knownOpen=this.physics.openDoors().join(',');
  }
  snapshot():HouseholdState{
    return {v:1,trade:{...this.trade},open:this.physics.openDoors(),lamps:[...this.lamps],bag:{...this.bag},period:this.period,job:this.job&&{...this.job}};
  }
  persist(){
    if(!this.writable||!this.slot)return;
    try{this.slot.setItem(this.key,JSON.stringify(this.snapshot()));this.local=true;}
    catch{this.local=false;}
  }
  say(text:string,seconds=3.8){
    this.notice=text;this.noticeLeft=seconds;
  }
  setPeriod(value:SunPeriod){
    this.period=value;this.say(PERIOD_LABEL[value]+(this.physics.terrain.region?' na Galileia':' em Cafarnaum'));this.persist();
  }
  tick(dt:number,p:Vec2){
    if(dt<=0)return;
    this.noticeLeft=Math.max(0,this.noticeLeft-dt);
    if(!this.noticeLeft)this.notice='';
    if(this.physics.diagnostics.moving){
      this.physics.step(dt,p);
      if(!this.physics.diagnostics.moving){
        const open=this.physics.openDoors().join(',');
        if(this.knownOpen!==open){this.knownOpen=open;this.persist();}
      }
    }
    if(!this.job)return;
    this.job.remaining-=dt;
    if(this.job.remaining>0)return;
    if(this.job.kind==='oven'){
      this.bag.bread=Math.min(LIMIT,this.bag.bread+1);this.say('Pão pronto. Leve-o até uma esteira para a refeição.');
    }else{
      this.bag.flour=Math.min(LIMIT,this.bag.flour+1);this.say('Farinha pronta. Com água e um forno, já dá para assar pão.');
    }
    this.job=null;this.persist();
  }
  targets(p:Vec2):Target[]{
    const result:Target[]=[];
    for(const h of this.physics.homesNear(p)){
      const b=h.plan,door=this.physics.doors.get(h.id)!;
      const local=localPoint(b,p.x,p.z);
      if(!door.moving&&Math.abs(local.z-b.d/2)<2.2&&Math.abs(local.x-h.gate.x)<2){
        const depth=h.gate.z-.15;
        // A narrow court can leave the player between the open leaf and
        // the side wall. The doorway anchor is then hidden by the leaf
        // itself. Reach the inside rail at the pull, as in DomesticPose.
        const behind=door.open&&local.z<depth&&localPoint(door.leaf,p.x,p.z).z<0;
        const anchor=behind?buildingPoint(door.leaf,door.leaf.hx*.66,-.15):
          buildingPoint(b,h.gate.x+.07,depth+(local.z>=depth ? .092 : -.092));
        result.push({id:'door:'+h.id,kind:'act',label:door.open?'Fechar porta':'Abrir porta',anchor,
          height:Math.min(b.y,this.physics.heightAt(p.x,p.z)+.41),available:true});
      }
      if(Math.abs(local.x)>b.w/2||Math.abs(local.z)>b.d/2)continue;
      for(const f of h.fixtures){
        const anchor=fixturePoint(h,f),d=distance(anchor,p);
        if(d>1.5+f.radius)continue;
        if(f.radius&&d>0){
          anchor.x+=(p.x-anchor.x)*f.radius/d;anchor.z+=(p.z-anchor.z)*f.radius/d;
        }
        result.push({id:f.kind+':'+h.id,kind:'act',label:fixtureLabel(f.kind,this.lamps.has(h.id),this.period),
          anchor,height:b.y,available:true});
      }
    }
    return result;
  }
  // Called only after the HUD has matched the currently reachable receiver.
  use(id:string,p:Vec2){
    const [kind,raw]=id.split(':'),house=Number(raw),door=this.physics.doors.get(house);
    if(!door)return false;
    if(kind==='door'){
      const response=this.physics.toggle(house,p);
      if(response==='stand-clear')this.say('Dê um passo para o lado e deixe a porta girar.');
      return response==='swing';
    }
    if(!door.home.fixtures.some(f=>f.kind===kind))return false;
    const bag=this.bag;
    switch(kind){
      case 'grain':
        if(bag.grain>=LIMIT){this.say('O saco de grãos está cheio.');return false;}
        bag.grain=Math.min(LIMIT,bag.grain+3);this.say('Grãos guardados. Use o moinho ou alimente as galinhas.');break;
      case 'water':
        if(bag.water>=LIMIT){this.say('O cantil está cheio.');return false;}
        bag.water=LIMIT;this.say('Cantil cheio. Você pode dar água ao jumento.');break;
      case 'mill':
      case 'oven':{
        if(this.job){this.say('Espere o preparo terminar.');return false;}
        if(kind==='mill'){
          if(!bag.grain){this.say('Recolha grãos em um cesto.');return false;}
          if(bag.flour>=LIMIT){this.say('O saco de farinha está cheio.');return false;}
          bag.grain--;
        }else{
          if(!bag.flour||!bag.water){this.say('Para assar pão, use farinha do moinho e água do jarro.');return false;}
          if(bag.bread>=LIMIT){this.say('Leve o pão até uma esteira para a refeição.');return false;}
          bag.flour--;bag.water--;
        }
        this.noticeLeft=0;this.notice='';
        this.job={kind,house,remaining:WORK_SECONDS[kind]};break;
      }
      case 'lamp':
        if(this.lamps.has(house)){this.lamps.delete(house);this.say('Lamparina apagada.',2);}
        else{this.lamps.add(house);this.say('Lamparina acesa.',2);}
        break;
      case 'mat':{
        this.period=nextPeriod(this.period);
        const meal=bag.bread>0;
        if(meal)bag.bread--;
        this.say((meal?'Refeição e descanso. ':'Depois do descanso. ')+PERIOD_LABEL[this.period]+'.');
        break;
      }
      default:return false;
    }
    this.persist();
    return true;
  }
}
