import {LIMIT,type Household} from './household.ts';
import {taskPanel,type DESTINATIONS} from './oficios-panel.ts';

// Milestones are facts about successful play. A map pin, a button press,
// a purchased loaf and an interrupted job cannot stand in for a finished task.
export const ACTIVITIES=[
  {id:'bread',title:'Do grão ao pão',icon:'bread',steps:['milled','baked']},
  {id:'yard',title:'Bichos do quintal',icon:'grain',steps:['fed','watered']},
  {id:'market',title:'Da olaria à feira',icon:'fruit',steps:['accepted','delivered','bought','shared']},
  {id:'table',title:'Mãos de artesão',icon:'craft',steps:['picked','placed']},
  {id:'lake',title:'Pesca no cais',icon:'water',steps:['caught','perfect']},
  {id:'evening',title:'Luz na janela',icon:'sun',steps:['night','light']},
] as const;
type Activity=typeof ACTIVITIES[number];
type Step=Activity['steps'][number];
type Store=Pick<Storage,'getItem'|'setItem'>;
const allSteps:readonly Step[]=ACTIVITIES.flatMap(a=>a.steps);
const complete=(task:Activity,done:Set<Step>)=>task.steps.every(key=>done.has(key));

function browserStore():Store|null{
  try{return globalThis.localStorage??null;}catch{return null;}
}

function readRecord(raw:string|null):Set<Step>|null{
  if(raw===null)return new Set();
  if(raw.length>1024)return null;
  try{
    const value=JSON.parse(raw);
    if(!value||value.v!==1||Object.keys(value).length!==2||!Array.isArray(value.done))return null;
    const done=new Set<Step>(value.done);
    if(done.size!==value.done.length||!value.done.every((v:Step)=>allSteps.includes(v)))return null;
    for(const task of ACTIVITIES){
      if(task.id==='yard')continue; // the animals can be cared for in either order
      let skipped=false;
      for(const key of task.steps){
        if(!done.has(key))skipped=true;
        else if(skipped)return null;
      }
    }
    return done;
  }catch{return null;}
}

/** Local and independent of the reading and episode saves. The same save id
 * sees the same accomplishments in the story and in free exploration. */
export class VillageTasks {
  private life:Household;
  private carrying:()=>boolean;
  private storage:Store|null;
  private profile:string|null=null;
  private key='';
  private done=new Set<Step>();
  private writable=false;
  private job:Household['job']=null;
  private deliveries=0;

  constructor(life:Household,carrying=()=>false,storage:Store|null=browserStore()){
    this.life=life;this.carrying=carrying;this.storage=storage;
    this.bind();
  }

  bind(){
    const id=this.life.saveId;
    this.job=this.life.job;
    this.deliveries=this.life.trade.delivered;
    if(id===this.profile)return;
    this.profile=id;this.key='gta.oficios.r16.'+id;
    this.done=new Set();this.writable=false;
    if(!id)return;
    try{
      const raw=this.storage?.getItem(this.key)??null;
      const saved=readRecord(raw);
      if(!saved)return;
      this.done=saved;this.writable=!!this.storage;
      // A village save can predate the journal. Import only achievements
      // backed by an existing order, a delivery count or the current period.
      if(raw===null){
        if(this.deliveries>0||this.life.trade.destination>=0)this.done.add('accepted');
        if(this.deliveries>0)this.done.add('delivered');
        if(this.life.period==='night')this.done.add('night');
        if(this.done.size)this.save();
      }
    }catch{/* A browser without storage can still track this visit. */}
  }

  private sync(){if(this.life.saveId!==this.profile)this.bind();}
  private save(clear=false){
    if(!this.writable||!this.storage||!this.profile||this.life.saveId!==this.profile)return false;
    try{
      // A different tab may since have loaded a newer build. Never replace
      // unknown data. Concurrent accomplishments on this profile are additive.
      const previous=readRecord(this.storage.getItem(this.key));
      if(!previous){this.writable=false;return false;}
      if(!clear)for(const step of previous)this.done.add(step);
      this.storage.setItem(this.key,JSON.stringify({v:1,done:allSteps.filter(k=>this.done.has(k))}));
      return true;
    }catch{this.writable=false;return false;}
  }
  /** Explicit reset of this journal only. Restarting a mission never calls it. */
  clear(){
    this.sync();this.done.clear();this.job=this.life.job;
    return this.save(true);
  }

  private record(...steps:Step[]){
    if(steps.every(key=>this.done.has(key)))return;
    const task=ACTIVITIES.find(a=>a.steps.some(key=>steps.includes(key)))!;
    for(const key of steps)this.done.add(key);
    const finished=complete(task,this.done);
    this.save();
    if(finished){
      const prefix=this.life.noticeLeft>0?this.life.notice+' ':'';
      this.life.say(prefix+'Ofício concluído · '+task.title,Math.max(5,this.life.noticeLeft+1));
    }
  }
  /** Call directly after Household.tick. Its timer advances only in play. */
  tick(){
    this.sync();
    const job=this.job;
    if(job===this.life.job)return;
    if(job&&job.remaining<=0&&!this.life.job){
      if(job.kind==='mill'&&this.life.bag.flour>0)this.record('milled');
      if(job.kind==='oven'&&this.life.bag.bread>0&&this.done.has('milled'))this.record('baked');
    }
    this.job=this.life.job;
  }
  /** Only the normal action dispatcher calls this, after the receiver succeeds.
   * Fishing reports winding up and missed casts too, but pays only on a catch. */
  action(id:string,service?:string,coins=0){
    this.sync();
    const {life}=this;
    const [kind,code]=id.split(':');
    if(kind==='mill'||kind==='oven'){this.job=this.life.job;return;}
    if(kind==='station'){
      const delivered=life.trade.delivered>this.deliveries;
      this.deliveries=life.trade.delivered;
      if(delivered){this.record('accepted','delivered');return;}
      if(service==='potter'&&life.trade.destination>=0)this.record('accepted');
      if(service==='fruit'&&coins<0&&life.trade.figs>0&&this.done.has('delivered'))this.record('bought');
    }
    if(kind==='gift'&&this.done.has('bought'))this.record('shared');
    if(kind==='animal'&&code==='0grain')this.record('fed');
    if(kind==='animal'&&code==='0water')this.record('watered');
    if(id==='harbor:net'&&coins>0){
      if(coins>1)this.record('caught','perfect');
      else this.record('caught');
    }
    if(/^work:take-\d+$/.test(id))this.record('picked');
    if(/^work:table-\d+$/.test(id))this.record('picked','placed');
    if(life.period==='night'){
      if(kind==='mat'||service==='seat')this.record('night');
      if(kind==='lamp'&&life.lamps.has(Number(code)))this.record('night','light');
    }
  }

  private next(id:Activity['id']):Goal{
    const {trade,bag,job,period}=this.life;
    const has=(s:Step)=>this.done.has(s);
    const delivery=trade.destination>=0;
    const hands=this.carrying();
    const deliver=goal('delivery','Leve o jarro até a banca indicada no mapa.');
    const put=goal('worktable','Apoie a peça em um lugar livre da mesa.');
    const grains=goal('grains','Busque grãos na banca da feira.');
    const fill=goal('well','Encha o cantil no poço da vila.');
    switch(id){
      case 'bread':
        if(job)return goal(null,job.kind==='oven'?'Volte ao jogo e espere o pão assar.':'Volte ao jogo e espere o moinho parar.');
        if(bag.bread>=LIMIT)return goal('mat','Coma um pão na esteira para abrir espaço.');
        if(!has('milled')&&bag.flour>=LIMIT)return bag.water?goal('oven','Use parte da farinha antes de moer mais.'):fill;
        if(!has('milled')||!bag.flour)return bag.grain?goal('mill','Moa os grãos e guarde a farinha para o forno.'):grains;
        return bag.water?goal('oven','Use água e farinha para assar o pão.'):fill;
      case 'yard':
        if(!has('fed'))return bag.grain?goal('chicken','Ofereça grãos a uma galinha do quintal.'):grains;
        return bag.water?goal('donkey','Dê água do cantil ao jumento.'):fill;
      case 'market':
        if(delivery)return deliver;
        if(has('bought')&&trade.figs)return goal('bakery','Ofereça os figos à padeira ou a outro morador.');
        if(has('delivered')&&trade.coins)return goal('fruit','Compre figos na feira para dar de presente.');
        return hands?put:goal('potter','Aceite uma entrega para ganhar moedas.');
      case 'table':
        if(delivery)return deliver;
        return hands?put:goal('worktable','Pegue uma peça e coloque-a de volta na mesa.');
      case 'lake':
        if(delivery)return deliver;
        if(hands)return put;
        return goal('pier',has('caught')?'Para uma pesca farta, espere “Puxar agora!” na tela.':'Lance a rede e puxe quando a água se agitar.');
      case 'evening':
        if(period!=='night')return goal('mat','Descanse na esteira até anoitecer.');
        return goal('lamp','Acenda a lamparina. Se já estiver acesa, apague e reacenda.');
    }
  }

  snapshot(){
    this.sync();
    const cards=ACTIVITIES.map(task=>{
      const count=task.steps.filter(step=>this.done.has(step)).length;
      return {id:task.id,title:task.title,icon:task.icon,count,total:task.steps.length,
        next:count===task.steps.length?null:this.next(task.id)};
    });
    return {local:this.writable,complete:cards.filter(c=>!c.next).length,total:cards.length,cards};
  }
  render(icon:(name:string)=>string){return taskPanel(this.snapshot(),icon);}
}

type Goal={place:keyof typeof DESTINATIONS|null;tip:string};
const goal=(place:Goal['place'],tip:string):Goal=>({place,tip});
