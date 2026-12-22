// One independent trial per doorstep. After the initial spawn every position
// comes from VillagePhysics.move. Static blockers are those of the courier
// replay. Moving people, campaign actors and saved positions are not loaded.
import assert from 'node:assert/strict';
import {parseArgs} from 'node:util';
import {world} from './region-fixture.ts';
import {buildingPoint} from '../src/world-layout.ts';
import {STEP_RUN,WALL,localPoint,type Dwelling} from '../src/dwelling-plan.ts';
import {BODY_RADIUS,DOOR_SECONDS,contact} from '../src/village-physics.ts';
import {Household} from '../src/household.ts';
import {candidates,headingTo,receiver} from '../src/interactions.ts';
import type {Vec2} from '../src/missions.ts';

const {values}=parseArgs({options:{
  fps:{type:'string',default:'30'},run:{type:'boolean'},details:{type:'boolean'},help:{type:'boolean'},
}});
if(values.help){
  console.log('node tools/validate_doors.ts [--fps=30] [--run] [--details]');
  process.exit(0);
}
const fps=Number(values.fps),speed=values.run?5.2:2.5;
assert.ok(Number.isInteger(fps)&&fps>=10&&fps<=120,'Use --fps de 10 a 120.');
const dt=1/fps,distance=(a:Vec2,b:Vec2)=>Math.hypot(b.x-a.x,b.z-a.z);
const w=world(),{city,physics,env,outside}=w;
const life=new Household(physics);
const around={clearLine:env.clearLine,deepWater:({x,z}:Vec2)=>
  (city.harbor.ride.deckHeight(x,z)??city.harbor.deckHeight(x,z)??w.terrain.heightAt(x,z))<0};
const towns=new Map(city.towns.flatMap(t=>t.homes.map(h=>[h.id,t.name] as const)));
const report=(result:object)=>console.log(JSON.stringify(result,(_,v)=>typeof v==='number'?+v.toFixed(6):v));

function trial(home:Dwelling){
  const {plan,gate,id}=home,door=physics.doors.get(id)!,label='door:'+id;
  const at=(depth:number)=>buildingPoint(plan,gate.x,gate.z+depth);
  const start=STEP_RUN*home.steps.length+.45,handle=Math.min(.75,start);
  const initiallyOpen=door.open;
  const result={id,town:towns.get(id)??'Cafarnaum',style:home.style,steps:home.steps.length,
    initiallyOpen,spawn:at(start),phase:'spawn',metres:0,frames:0,swings:0,stops:0,entered:false,left:false};
  let pos=result.spawn;
  const local=()=>localPoint(plan,pos.x,pos.z);
  const depth=()=>local().z-gate.z;
  function tick(){
    life.tick(dt,pos);
    result.frames++;
    assert.ok(!env.blocked(pos.x,pos.z),'Corpo sobre obstáculo sólido.');
  }
  function walk(to:number){
    const target=at(to),back=pos;
    let stuck=0;
    for(let i=0;i<Math.ceil(distance(back,target)/(speed*dt))+8;i++){
      const d=distance(pos,target);
      if(d<1e-5)break;
      const k=Math.min(1,speed*dt/d);
      const next=physics.move(pos,(target.x-pos.x)*k,(target.z-pos.z)*k,outside);
      const step=distance(pos,next);
      assert.ok(step<=speed*dt+.0001,'Deslocamento maior que o passo.');
      pos=next;result.metres+=step;
      tick();
      stuck=step<1e-6?stuck+1:0;
      if(stuck===3)break;
    }
    return distance(pos,target);
  }
  function interact(open:boolean){
    assert.equal(door.open,!open);
    const options=life.targets(pos),target=options.find(t=>t.id===label);
    assert.ok(target,'Ação da porta ausente.');
    const hero={pos,heading:headingTo(pos,target.anchor),height:env.heightAt(pos.x,pos.z)};
    const available=candidates(options,hero,around);
    const selected=receiver({ongoing:null,candidates:available,chosen:label,mission:null});
    assert.ok(selected.to==='target'&&selected.id===label,'Porta fora de alcance.');
    assert.equal(selected.label,open?'Abrir porta':'Fechar porta');
    assert.ok(life.use(selected.id,pos),'Abertura ou fechamento impedido.');
    assert.ok(door.moving);
    for(let i=0;i<=Math.ceil(DOOR_SECONDS*fps)&&door.moving;i++){
      tick();
      assert.equal(door.open,open,'A folha voltou ao atingir o jogador.');
    }
    assert.ok(!door.moving&&door.fraction===Number(open),'Movimento de porta incompleto.');
    result.swings++;
  }
  function push(){
    assert.ok(!door.open&&!door.moving);
    walk(-1.1);
    assert.ok(depth()>0&&!physics.at(pos.x,pos.z),'Atravessou a porta fechada.');
    assert.ok(contact(pos.x,pos.z,door.leaf,BODY_RADIUS+.001),'Bloqueado antes de alcançar a folha.');
    result.stops++;
  }
  try{
    assert.ok(!env.blocked(pos.x,pos.z)&&!physics.at(pos.x,pos.z),'O início da escada está obstruído.');
    result.phase='approach';
    assert.ok(walk(handle)<1e-4,'Falha ao chegar à porta.');
    if(initiallyOpen)interact(false);
    result.phase='closed';
    push();
    result.phase='open';
    interact(true);
    result.phase='enter';
    assert.ok(walk(-1.1)<1e-4,'Não alcançou o interior.');
    assert.equal(physics.at(pos.x,pos.z)?.id,id,'A casa não reconheceu o jogador.');
    assert.ok(depth()<-WALL-BODY_RADIUS&&Math.abs(physics.heightAt(pos.x,pos.z)-plan.y)<1e-5);
    result.entered=true;
    result.phase='exit';
    assert.ok(walk(handle)<1e-4&&!physics.at(pos.x,pos.z),'Não retornou ao exterior.');
    result.left=true;
    result.phase='close';
    interact(false);
    result.phase='reclosed';
    push();
    result.phase='return';
    assert.ok(walk(start)<1e-4&&!physics.at(pos.x,pos.z),'Não voltou ao início da escada.');
    return {...result,phase:'done',ok:true};
  }catch(e){
    return {...result,ok:false,error:e instanceof Error?e.message:String(e),pos,depth:depth(),door:door.fraction};
  }
}

try{
  assert.ok(city.homes.length>0,'O gerador não produziu casas.');
  assert.equal(new Set(city.homes.map(h=>h.id)).size,city.homes.length);
  assert.equal(physics.doors.size,city.homes.length);
  const results=city.homes.map(trial);
  const failures=results.filter(r=>!r.ok);
  for(const item of values.details?results:failures)report(item);
  const byTown=Object.fromEntries([...new Set(results.map(r=>r.town))].map(town=>{
    const local=results.filter(r=>r.town===town);
    return [town,{total:local.length,passed:local.filter(r=>r.ok).length}];
  }));
  const sum=(key:'stops'|'metres'|'swings'|'frames')=>results.reduce((n,r)=>n+r[key],0);
  report({fps,speed,total:results.length,byTown,passed:results.length-failures.length,failed:failures.length,
    inside:results.filter(r=>r.entered).length,returned:results.filter(r=>r.left).length,
    initiallyOpen:results.filter(r=>r.initiallyOpen).length,closedStops:sum('stops'),swings:sum('swings'),
    metres:sum('metres'),frames:sum('frames')});
  assert.equal(failures.length,0,'Portas com falhas. Consulte os registros acima.');
}finally{w.region.dispose();}
