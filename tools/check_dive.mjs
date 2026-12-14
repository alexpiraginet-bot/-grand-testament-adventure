// node tools/check_dive.mjs --url=http://127.0.0.1:4173 [--webkit] [--shots=dir]
// --quick stages one point, --map checks navigation, --auto waits for the
// breath cue, --shelf swims towards shore, --high loads the desktop effects.
import assert from 'node:assert/strict';
import {writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {option,base,shots,browser,p,touch,errors,touchButton,walking} from './travel_inputs.mjs';

const flag=s=>process.argv.includes('--'+s),quick=flag('quick'),chart=flag('map'),auto=flag('auto'),shelf=flag('shelf');
const dt=Number(option('dt')??.222),twice=flag('twice');
const events=[];
let q,build,frames=0,hidden=0,crossings=0,under=false,clearance=100,ceiling=100,nearest=100;
async function advance(n=1,h=dt){
 for(let i=0;i<n;i++){
  q=await p.evaluate(h=>{
   window.fixedStep(h);
   const g=window.__gta,m=g.traversal(),d=g.dive(),a=g.actions();
   return {...d,pos:{...g.player.pos,y:m.y},time:m.time,view:g.camera(),mode:m.mode,groups:d.visible,visible:m.visible,
    audio:g.audio()?.town,floorY:m.ground,depth:m.depth,button:m.button,back:m.back,jumps:m.jumps,falls:m.falls,kicks:m.kicks,climbs:m.climbs,
    action:a.receiver,choices:a.candidates.map(s=>s.id),nav:g.navigation()};
  },h);
  frames++;hidden+=Number(!q.visible);
  if(under!==!q.surface){under=!q.surface;crossings++;}
  if(q.active){
   clearance=Math.min(clearance,q.pos.y-q.floorY);
   ceiling=Math.min(ceiling,q.camera[1]-q.floor);
   if(q.shoal.visible)nearest=Math.min(nearest,q.shoal.nearest);
   assert.equal(q.mode,'dive');assert.ok(q.choices.every(id=>['shore:rise','anchor:look','anchor:tie'].includes(id)));
   assert.equal(q.button,'swim');
  }
 }
}
async function mark(name){
 if(!q)return;
 events.push({name,...q});
 console.log(name,JSON.stringify([q.time.toFixed(2),q.pos.z.toFixed(2),q.pos.y.toFixed(2),q.mode,q.action.label,
   q.reason,q.offset.toFixed(2),q.camera[1].toFixed(2),q.shoal.visible,q.choices]));
 if(shots){
  writeFileSync(resolve(shots,'trajeto.json'),JSON.stringify({build,frames,hidden,crossings,ceiling,clearance,nearest,events,errors},null,2));
  await p.screenshot({path:resolve(shots,name+'.jpg'),type:'jpeg',quality:95});
 }
}
async function action(id){
 for(let i=0;i<6&&q.action.id!==id;i++){
  assert.ok(q.choices.includes(id),'Unreachable '+id+' among '+q.choices);
  await touchButton('#switch-action','q');await advance(1,.12);
 }
 assert.equal(q.action.id,id);
 await touchButton('#act','e');await advance(1,.09);
}
async function click(selector){
 const loc=p.locator(selector);
 await loc.waitFor({state:'visible',timeout:9000});
 await loc.evaluate(e=>e.scrollIntoView({block:'center',behavior:'instant'}));
 if(touch)await touchButton(selector,'');else await loc.evaluate(e=>e.click());
}
try{
 const page=new URL(base);
 page.search='?region=galilee&debug&gl=1&dtmax=.25'+(flag('high')?'&q=high':'&fx=off&q=low')+(flag('spring')?'&cam=mola':'');
 if(flag('cascades'))for(const [key,value] of [['shadow','csm'],['ao','indireta'],['fx','alto']])page.searchParams.set(key,value);
 if(flag('missing-light'))await p.route('**/textures/water/galilee-caustics.webp',r=>r.fulfill({status:200,body:'invalid optional texture'}));
 await p.goto(page.href,{waitUntil:'domcontentloaded'});
 await p.waitForFunction(()=>window.__gta?.dive&&!document.querySelector('#go').disabled,null,{timeout:260000});
 await p.locator('#visit-lake').click();
 await p.waitForFunction(()=>window.__gta.visiting());
 build=await p.evaluate(()=>window.__gta.build);
 console.log('BUILD',build);
 await advance(4,.15);await mark('01-cais');
 assert.equal(q.lighting,flag('missing-light')||flag('cascades')?'analytic':'atlas');
 if(chart){
  await click('#mapbtn');await click('#worldmap-nearby');await click('#worldmap-dive');
  await advance(1,.05);await mark('01b-mapa');
  assert.equal(q.nav?.label,'Fundo de pedra');
  assert.equal(await p.locator('#worldmap-walk').isVisible(),false);
  await click('#worldmap-close');await advance(2,.1);
 }
 if(quick){
  await p.evaluate(z=>window.__gta.teleport(-3.65,z,Math.PI),Number(option('z')??400.5));
 }else{
  await walking(true);
  for(let i=0;i<27&&q.pos.z<357.6;i++)await advance(1,.075);
  await touchButton('#jump','Space');await advance(3,.11);await mark('02-salto');
  for(let i=0;i<120&&q.pos.z<399.8;i++)await advance();
  await walking(false);
  assert.ok(q.pos.z>=399.8&&q.pos.z<401.5,'No arrival');
  assert.equal(q.jumps,1);
 }
 await advance(6,.134);await mark('03-respirar');
 assert.equal(q.mode,'swim');assert.ok(q.ready);assert.ok(!q.groups.bed);
 await action('shore:dive');await advance(3,.106);await mark('04-descida');
 assert.ok(q.active&&!q.rising);
 await advance(3,.098);await mark('05-imersao');
 assert.ok(q.bubbles.emitted>0);
 await advance(11,.17);await mark('06-fundo');
 assert.ok(q.offset>1.15&&q.camera[1]<-.3&&q.bed.draws>0&&q.shoal.visible>0&&q.immersion>.99);
 if(!flag('fast')){
  const before=q;
  await p.keyboard.press('p');await advance(4,.15);await mark('06b-foto');
  assert.equal(q.time,before.time);assert.equal(q.remaining,before.remaining);assert.equal(q.offset,before.offset);
  if(flag('orbit')){
   const pitch=await p.evaluate(()=>window.__gta.cam.pitch);
   for(const [label,yaw,angle] of [['flanco',1.55,.22],['luz',-.35,-.25],['frente',-.35,.28],['fundo',-2.4,.84]]){
    await p.evaluate(([yaw,pitch])=>Object.assign(window.__gta.cam,{yaw,pitch,idle:0}),[yaw,angle]);
    await advance(2,.045);await mark('06c-'+label);
   }
   await p.evaluate(pitch=>Object.assign(window.__gta.cam,{yaw:Math.PI,pitch,idle:0}),pitch);
  }
  await p.keyboard.press('p');await advance(3,.06);
 }
 if(shelf)await p.evaluate(()=>{Object.assign(window.__gta.cam,{yaw:0,idle:0})});
 await walking(true);await touchButton('#jump','Space');await advance(4,.119);await mark('07-impulso');
 await advance(6,.157);assert.ok(q.kicks>=1);
 if(!shelf)await walking(false);
 if(auto||shelf){
  for(let i=0;i<230&&!q.rising&&q.active;i++)await advance();
  assert.equal(q.reason,auto?'time':'shallow');
  await walking(false);
 }else await action('shore:rise');
 await advance(2,.125);await mark('08-subida');
 for(let i=0;i<70&&q.active;i++)await advance(1,.15);
 await advance(3,.17);await mark('09-superficie');
 assert.equal(q.mode,'swim');assert.equal(q.immersion,0);assert.equal(q.surface,true);
 assert.equal(q.lens.draws,0);assert.equal(q.shoal.visible,0);
 assert.equal(q.bubbles.visible,0);
 if(flag('audio')){
  assert.ok(q.audio.breaths>=1);assert.ok(q.audio.submergedStrokes>=1);assert.equal(q.audio.immersion,0);
 }
 if(twice){
  const before=q.bubbles.emitted;
  await action('shore:dive');await advance(7,.148);await mark('09b-voltei');
  assert.equal(q.dives,2);assert.ok(q.bubbles.emitted>before);assert.ok(q.immersion>.99);
  await action('shore:rise');
  for(let i=0;i<65&&q.active;i++)await advance(1,.141);
  await advance(3,.194);await mark('09c-segunda-saida');
  assert.equal(q.mode,'swim');assert.equal(q.bubbles.visible,0);
 }
 if(!quick){
  await action('shore:return');
  for(let i=0;i<180&&q.button!=='climb';i++)await advance();
  await mark('10-beirada');assert.equal(q.button,'climb');
  await touchButton('#jump','Space');await advance(11,.16);await mark('11-cais');
  assert.equal(q.mode,'ground');assert.ok(q.pos.y>0&&q.climbs>=1);
 }
 assert.equal(crossings,twice?4:2);assert.ok(clearance>.85&&ceiling>.44);assert.equal(hidden,0);
 assert.deepEqual(errors,[]);
 console.log('DIVE OK',JSON.stringify({build,touch,quick,auto,shelf,chart,frames,hidden,crossings,clearance,ceiling,nearest}));
}catch(e){console.error(errors);await mark('99-erro').catch(()=>{});throw e}
finally{await browser.close()}
