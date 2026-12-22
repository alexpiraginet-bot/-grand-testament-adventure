// The stone, the live Cedro and the line. The turn toward a waypoint uses
// the camera harness. Travel and actions go through the regular game inputs.
// --quick stages only the start. --ask visits the owner before the stone.
// --break interrupts both interactions. --reload checks a fresh page at the pier.
import assert from 'node:assert/strict';
import {writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {option,base,shots,browser,p,touch,errors,touchButton,walking} from './travel_inputs.mjs';
const flag=s=>process.argv.includes('--'+s);
const dt=Number(option('dt')??.228),quick=flag('quick'),ask=flag('ask');
const stone={x:-3.65,z:400.5},events=[];
let q,build,frames=0;
const dist=(a,b)=>Math.hypot(a.x-b.x,a.z-b.z);
async function advance(n=1,h=dt){
 for(let i=0;i<n;i++){
  q=await p.evaluate(h=>{
   window.fixedStep(h);
   const g=window.__gta,m=g.traversal(),d=g.dive(),a=g.actions(),s=g.anil();
   return {...s,pos:{...g.player.pos,y:m.y},heading:g.player.heading,yaw:g.cam.yaw,
    camera:d.camera,time:m.time,mode:m.mode,swim:m.swimming,
    action:a.receiver,choices:a.candidates.map(s=>s.id),hero:m.visible,
    ready:d.ready,active:d.active,depth:d.offset,rising:d.rising,remaining:d.remaining,
    jumps:m.jumps,climbs:m.climbs,button:m.button,nav:g.navigation(),
    basket:g.basket().stage,storage:g.teaching().storage};
  },h);
  frames++;
  if(q.active&&!q.rising)assert.ok(q.choices.includes('shore:rise')||!q.choices.length);
  if(q.float.visible)assert.equal(q.stage,'marked');
  assert.equal(q.basket,null);
 }
}
async function mark(name){
 if(!q)return;
 const print=n=>Number(n.toFixed(2));
 events.push({name,frame:frames,...q});
 console.log(name,JSON.stringify([print(q.time),print(q.pos.x),print(q.pos.z),q.mode,q.stage,q.shot,print(q.blend),
  print(q.arm),q.reply?.speaker,q.float.visible?print(q.float.point.y):null,q.nav?.label,q.choices]));
 if(shots){
  writeFileSync(resolve(shots,'trajeto.json'),JSON.stringify({build,touch,quick,ask,frames,events,errors},null,2));
  await p.screenshot({path:resolve(shots,name+'.jpg'),type:'jpeg',quality:96});
 }
}
async function act(id){
 for(let i=0;i<8&&q.action.id!==id;i++){
  assert.ok(q.choices.includes(id),'Unreachable '+id+' among '+q.choices);
  await touchButton('#switch-action','q');await advance(1,.12);
 }
 assert.equal(q.action.id,id);
 await touchButton('#act','e');await advance(1,.092);
}
async function look(point,pitch){
 const yaw=Math.atan2(point.x-q.pos.x,q.pos.z-point.z);
 await p.evaluate(([yaw,pitch])=>{
  const cam=window.__gta.cam;
  cam.yaw=yaw;cam.idle=0;
  if(pitch!=null)cam.pitch=pitch;
 },[yaw,pitch]);
}
async function swimTo(end,limit,steps=180){
 await walking(true);
 for(let i=0;i<steps;i++){
  const dest=end();
  assert.ok(dest);
  if(dist(q.pos,dest)<=limit)break;
  await look(dest);
  await advance();
 }
 await walking(false);
 await advance(4,.14);
}
async function meet(what){
 const stage=what==='ask'?null:'returned';
 assert.equal(q.stage,stage);
 // The resident library streams separately from the opening view.
 if(!q.owner)await p.waitForFunction(()=>window.__gta.residents().portraits.includes('pescador'),null,{polling:100,timeout:120000});
 for(let i=0;i<24&&!q.owner;i++)await advance(1,.1);
 assert.ok(q.owner,'Owner has not entered this visit');
 await swimTo(()=>q.owner,4.45,78);
 await look(q.owner,.085);await advance(4,.095);
 await mark(what==='ask'?'01e-pescador':'07-pescador');
 for(let i=0;i<22&&!q.choices.includes('anchor:'+what);i++)await advance();
 await act('anchor:'+what);await advance(2,.16);
 await mark(what==='ask'?'01f-pedido':'08-emprestimo');
 assert.equal(q.stage,what==='ask'?'accepted':'completed');
 assert.equal(q.reply?.speaker,'Pescador do Cedro');
 assert.equal(q.nav?.label,'Fundo de pedra');
 await advance(9);
 if(!flag('fast')){
  await mark(what==='ask'?'01g-amarra':'08b-anil');
  if(flag('reduced'))assert.equal(q.stern,false);
  if(flag('post'))assert.equal(q.stern,true);
 }
}
async function dive(){
 await look({x:-4.2,z:404},.26);await advance(3,.11);
 for(let i=0;i<32&&!q.choices.includes('shore:dive');i++)await advance();
 assert.ok(dist(q.pos,stone)<1.3);
 await act('shore:dive');await advance(13,.16);
 assert.ok(q.active&&q.visible);
}
async function surface(){
 await act('shore:rise');
 for(let i=0;i<40&&q.active;i++)await advance(1,.162);
 await advance(4,.14);
 assert.equal(q.mode,'swim');
}
async function interrupt(id){
 const previous=q.stage;
 await act(id);await advance(1,.12);
 assert.ok(q.shot);
 await walking(true);await advance(1,.075);await walking(false);await advance(5,.15);
 assert.equal(q.stage,previous);assert.equal(q.shot,null);
}
async function chart(){
 async function tap(id){
  const el=p.locator('#'+id);
  await el.waitFor({state:'visible',timeout:12000});
  await el.evaluate(e=>e.scrollIntoView({block:'center',behavior:'instant'}));
  if(touch)await touchButton('#'+id,'');else await el.evaluate(e=>e.click());
 }
 await tap('mapbtn');await tap('worldmap-nearby');
 const hint=await p.locator('#worldmap-dive-help').innerText();
 if(q.stage==='marked')assert.match(hint,/boia de anil/);
 else{
  await tap('worldmap-dive');await advance(1,.05);assert.equal(q.nav?.label,'Fundo de pedra');
 }
 await mark(q.stage==='marked'?'17-mapa':'01b-mapa');
 assert.equal(await p.locator('#worldmap-walk').isVisible(),false);
 await tap('worldmap-close');await advance(2,.12);
}
async function start(){
 const page=new URL(base);
 page.search='?region=galilee&debug&gl=1&dtmax=.25'+(flag('high')?'&q=high':'&fx=off&q=low');
 await p.goto(page.href,{waitUntil:'domcontentloaded'});
 await p.waitForFunction(()=>window.__gta?.anil&&!document.querySelector('#go').disabled,null,{timeout:260000});
 await p.locator('#visit-lake').click();
 await p.waitForFunction(()=>window.__gta.visiting());
 build=await p.evaluate(()=>window.__gta.build);
 console.log('BUILD',build);
 await advance(5,.15);
}
async function fromPier(){
 if(quick){
  await p.evaluate(({x,z})=>window.__gta.teleport(x,z,Math.PI),stone);
  await advance(5,.14);
 }else{
  await walking(true);
  for(let i=0;i<27&&q.pos.z<357.6;i++)await advance(1,.075);
  await touchButton('#jump','Space');await advance(3,.11);await mark('02-salto');
  await walking(false);
  await swimTo(()=>stone,.59);
  assert.equal(q.jumps,1);
 }
}
try{
 if(flag('reduced'))await p.emulateMedia({reducedMotion:'reduce'});
 await start();await mark('01-cais');
 assert.equal(q.stage,null);
 if(flag('map'))await chart();
 await fromPier();await mark('03-agua');
 if(ask){
  await meet('ask');await swimTo(()=>stone,.59);
 }
 await dive();await mark('04-pedra');
 if(!q.owner)await p.waitForFunction(()=>window.__gta.residents().portraits.includes('pescador'),null,{polling:100,timeout:120000});
 if(flag('break'))await interrupt('anchor:look');
 await act('anchor:look');await advance(5,.17);await mark('05-fios');
 assert.equal(q.stage,'returned');assert.equal(q.storage,'ok');assert.equal(q.nav?.label,'Pescador · Cedro');
 assert.equal(q.blend,1);assert.ok(q.reply?.line.includes('azul'));
 await advance(13,.174);assert.equal(q.shot,null);assert.ok(q.hero);
 await surface();await mark('06-respiro');
 await meet('tell');await swimTo(()=>stone,.61);
 await dive();await mark('09-volta');
 if(flag('break'))await interrupt('anchor:tie');
 await act('anchor:tie');assert.ok(q.shot);
 for(let i=0;i<34&&q.approach;i++)await advance(1,.174);
 assert.ok(!q.approach&&q.shot==='tie'&&q.stage==='completed');
 if(!flag('fast'))await mark('10-alinhado');
 for(let i=0;i<20&&q.arm<.55;i++)await advance(1,.093);
 if(!flag('fast'))await mark('10b-mao');
 for(let i=0;i<23&&q.stage!=='marked';i++)await advance(1,.078);
 await advance(2,.064);await mark('11-amarra');
 assert.equal(q.stage,'marked');assert.equal(q.arm,1);
 assert.ok(q.float.visible&&q.float.point.y< -2.5);assert.ok(dist(q.aim,q.pos)<.022);
 assert.ok(q.hero&&Math.cos(q.heading)<-.9998);
 const initial=q.float.point.y;
 await advance(6,.16);await mark('12-subindo');
 assert.ok(q.float.point.y>initial+.1);
 await advance(18,.163);await mark('13-cabo');
 assert.ok(q.float.point.y>-.16&&q.shot===null&&q.hero);
 await surface();await mark('14-superficie');
 assert.ok(q.float.visible&&q.nav===null);
 await look({x:-5,z:403},.26);await advance(3,.15);
 if(!flag('fast'))await mark('14b-boia');
 if(flag('brush')){
  // Point at the physical spool, keep steering straight, then release.
  const center={...q.float.point},start={...q.pos};
  await look(center,.26);await advance(2,.12);
  await walking(true);
  let max=0;
  for(let j=0;j<26;j++){
   await advance(1,.084);
   if(q.float.offset>max)max=q.float.offset;
   if(j===6)await mark('14c-toque');
  }
  await walking(false);await advance(17,.173);
  await mark('14d-folga');
  assert.ok(dist(q.pos,start)>3.3,'the marker must not act as a wall');
  assert.ok(max>.24,'no reaction, peak = '+max);
  assert.ok(q.float.offset<.035,'marker must return');
  assert.ok(Math.abs(q.float.point.y)<.17);
 }
 if(flag('reload')){
  await start();await mark('15-reaberto');
  assert.equal(q.stage,'marked');assert.equal(q.storage,'ok');
  await walking(true);await advance(6,.165);await walking(false);
  await advance(5,.18);await mark('16-persistencia');
  assert.ok(q.float.visible&&Math.abs(q.float.point.y)<.18);
  if(flag('map'))await chart();
 }
 assert.deepEqual(errors,[]);
 console.log('ANCHOR OK',JSON.stringify({build,touch,quick,ask,frames,stage:q.stage}));
}catch(e){console.error(errors);await mark('99-erro').catch(()=>{});throw e}
finally{await browser.close()}
