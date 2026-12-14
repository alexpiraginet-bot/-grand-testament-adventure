// Only the initial position is staged. The regular game controllers handle the trip.
import assert from 'node:assert/strict';
import {writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {option,base,shots,browser,p,touch,errors,touchButton} from './travel_inputs.mjs';

const manual=process.argv.includes('--wait'),quick=process.argv.includes('--brief'),chart=process.argv.includes('--map');
let id=Number(option('id')||164);
let step=Number(option('dt')??.101),build,q,frames=0,covered=0,hidden=0,distance=0,gap=9,prior,failed=[];
const events=[],voiceKeys=new Set,subtitles=new Set;
const age=()=>q.time-events[0].time;
async function advance(n=1,dt=step){
 for(let i=0;i<n;i++){
  q=await p.evaluate(dt=>{
   window.fixedStep(dt);
   const g=window.__gta,m=g.traversal(),a=g.actions(),r=g.courtesy(),s=g.residents();
   return {time:m.time,pos:{...g.player.pos,y:m.y},heading:g.player.heading,yaw:g.cam.yaw,speed:g.player.speed,
     route:g.route().cruise,pin:g.navigation(),mode:m.mode,visible:m.visible,view:g.camera(),contact:s.contact,action:a.receiver,choices:a.candidates.map(c=>c.id),hud:a.shown,
     sub:document.querySelector('#sub').hidden?null:document.querySelector('#subt').textContent,
     detail:document.querySelector('#notice')?.textContent,r,guide:r.guide};
  },dt);
  if(prior)distance+=Math.hypot(q.pos.x-prior.x,q.pos.z-prior.z);
  prior=q.pos;frames++;
  covered+=Number(q.view.inside);hidden+=Number(!q.visible);
  if((q.view.inside||!q.visible)&&failed.length<5)failed.push(q);
  if(q.guide.active)gap=Math.min(gap,q.guide.distance);
  if(q.r.last)voiceKeys.add(q.r.last);
  if(q.sub)subtitles.add(q.sub);
 }
}
function report(){
 return {build,touch,frames,distance,gap,covered,hidden,failed,errors,voiceKeys:[...voiceKeys],subtitles:[...subtitles],events};
}
async function note(name){
 const {r,guide:g,pos}=q;
 const {guide:discard,...record}=q;
 events.push({name,frames,...record});
 console.log(name,frames,pos.x.toFixed(2),pos.z.toFixed(2),g.phase,g.joined,g.waitingFor,g.distance?.toFixed(2),q.action?.id,r.voice?.ready,r.voice?.played,r.last,q.sub);
 if(shots){
  writeFileSync(resolve(shots,'trajeto.json'),JSON.stringify(report(),null,1));
  await p.screenshot({path:resolve(shots,name+'.jpg'),type:'jpeg',quality:94});
 }
}
async function use(id){
 for(let round=0;round<22;round++){
  if(id===q.action.id){
   await advance(2,.05);
   if(q.action.id!==id)continue;
   await touchButton('#act','e');await advance(2,.07);return;
  }
  assert.ok(q.choices.includes(id),'Unreachable '+id+' among '+q.choices);
  await touchButton('#switch-action','q');await advance(2,.059);
 }
 throw Error('Cannot select '+id);
}
async function mapTrip(){
 const click=async selector=>{
   const loc=p.locator(selector);
   await loc.waitFor({state:'visible',timeout:10000});
   await loc.evaluate(e=>e.scrollIntoView({block:'center',behavior:'instant'}));
   if(touch)await touchButton(selector,'');
   else await loc.evaluate(e=>e.click());
 };
 await click('#mapbtn');await click('#worldmap-nearby');
 const input=p.locator('#worldmap-nearby-search');
 if(await input.isVisible())await input.fill('guia');
 const row=p.locator('button[id^=worldmap-poi-]:visible').filter({hasText:'Pedir o caminho do poço'}).first();
 await row.waitFor({state:'visible',timeout:8000});
 await row.evaluate(e=>e.scrollIntoView({block:'center',behavior:'instant'}));
 await note('00-mapa');
 await click('#'+await row.getAttribute('id'));await advance(2,.058);
 console.log('MARK',q.pin);
 for(let i=0;i<120&&!await p.locator('#worldmap-walk').isVisible();i++)await advance(1,.08);
 await click('#worldmap-walk');await advance(1,.08);
 for(let i=0;i<110&&q.route==='moving';i++)await advance(1,.11);
 await advance(3,.09);await note('00-destino');
 assert.equal(q.route,'arrived');
 const invite=q.choices.find(s=>/^well:\d+$/.test(s));
 assert.ok(invite,'No eligible guide '+q.choices);id=Number(invite.split(':')[1]);
}
try{
 const muted=process.argv.includes('--mute');
 if(muted)await p.addInitScript(()=>localStorage.setItem('gta:preferences-v1',JSON.stringify({voices:0})));
 const u=new URL(base);u.search='?region=galilee&debug&gl=1&fx=off&q=low&dtmax=.15';
 await p.goto(u.href,{waitUntil:'domcontentloaded'});
 await p.waitForFunction(()=>window.__gta?.courtesy&&!document.querySelector('#go').disabled);
 await p.locator('#visit').click();
 await p.waitForFunction(()=>window.__gta.visiting()&&window.__gta.residents().status==='ready');
 build=await p.evaluate(({id,chart})=>{
  const g=window.__gta;if(chart)return g.build;
  const poses={164:[-6.2082,43.9586,0],163:[-7.333,37.147,2.835],3149:[-6.622953,37.340573,2.273],
    3254:[5218.546177,-3256.763677,-2.631035],247:[-2699.171368,11961.257792,2.045998],
    3373:[-1016.279546,-3355.279307,-1.333448],3414:[-5742.301295,6010.467672,2.791063],
    3461:[-6321.530573,2287.806734,2.336235]};
  if(!poses[id])throw Error('Unknown QA pose');
  g.teleport(...poses[id]);
  g.cam.yaw=poses[id][2];g.cam.pitch=.2;g.cam.dist=3.7;g.cam.idle=0;
  return g.build;
 },{id,chart});
 await advance(4,.074);await note('00-praca');
 if(chart)await mapTrip();
 console.log('HUD',q.choices,'Audio',q.r.voice?.error,'build',build);
 await use('well:'+id);assert.equal(q.guide.phase,'greet');assert.equal(q.guide.joined,true);
 await advance(4,.092);await note('01-pergunta');
 await advance(10,.095);await note('02-resposta');
 assert.ok(voiceKeys.has('hero.well')&&q.r.last.endsWith('.come'));
 let last='',welcomed=false,held=false,resumed=false;
 for(let i=0;i<1050;i++){
   await advance();
   const g=q.guide;
   if(!g.active){await note('parou');throw Error('Interrupted '+g.lastReason)}
   if(g.phase!==last){console.log('phase',frames,g.phase,g.waitingFor,g.distance);last=g.phase;}
   if(g.phase==='out'&&!welcomed&&distance>2){await note('03-lado');welcomed=true;}
   if(manual&&welcomed&&!held&&distance>5){
     await use('well:manual');assert.equal(q.guide.joined,false);held=true;
   }
   if(held&&!resumed&&g.phase==='wait'&&g.waitingFor==='hero'&&g.phaseTime>.96){
     await note('04-espera');await use('well:follow');resumed=true;assert.ok(q.guide.joined);
   }
   if(quick&&welcomed&&!manual){await use('well:stop');assert.equal(q.guide.active,false);await note('04-retorno');break;}
   if(i%94===68)await note('05-rua-'+i);
   if(g.phase==='there'&&g.phaseTime>.74&&g.wellReached&&q.action.id==='station:'+g.well)break;
   if(g.phase==='there'&&g.phaseTime>6)break;
   if(age()>94)throw Error('Long route');
 }
 if(!quick){
   await note('06-poco');assert.equal(q.guide.phase,'there');
   if(manual)assert.ok(held&&resumed);
   assert.ok(q.choices.includes('station:'+q.guide.well));
   await use('station:'+q.guide.well);await advance(5);
   await note('07-agua');assert.equal(q.guide.refills,1);
   await use('well:thanks');await advance(4);
   await note('08-agradecer');assert.equal(q.guide.thanked,1);
   assert.ok(!q.guide.active);await advance(12);
   await note('09-despedida');
   assert.ok(voiceKeys.has('hero.thank')&&q.r.last.endsWith('.goodbye'));
 }
 assert.ok(gap>.59);assert.deepEqual(errors,[]);
 if(muted){
   assert.equal(q.r.voice?.enabled,false);assert.equal(q.r.voice?.played,0);
   assert.ok(subtitles.has('Onde fica o poço?')&&subtitles.has('Venha comigo.'));
 }
 if(process.argv.includes('--voiced')){
   const sound=q.r.voice;
   assert.equal(sound?.ready,true);
   assert.equal(sound.error,null);assert.equal(sound.dropped,0);
   assert.equal(sound.played,q.r.lines);assert.equal(sound.key,q.r.last);
   assert.ok(voiceKeys.size>=(quick?2:manual?6:5));
 }
 if(process.argv.includes('--clear')){
   assert.equal(hidden,0);assert.equal(covered,0);
 }
 console.log('PASS',build,frames,distance,gap,covered,hidden,[...voiceKeys],q.r.voice?.played);
}finally{
 console.log('Errors',errors.slice(0,2));await browser.close();
}
