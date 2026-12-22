// Local-only lake route. Start beside the submerged anchor or in open
// water. After staging, use the HUD/keyboard for every action and stroke.
import assert from 'node:assert/strict';
import {writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {base,shots,browser,p,touch,errors,touchButton,walking} from './travel_inputs.mjs';
const flag=k=>process.argv.includes('--'+k);
const deep=flag('deep'),reference=flag('reference'),events=[];
let q,build,frames=0;
async function step(n=1,h=.153){
 for(let i=0;i<n;i++){
  q=await p.evaluate(h=>{
   window.fixedStep(h);
   const g=window.__gta,m=g.traversal(),a=g.actions(),d=g.dive(),bar=document.getElementById('depth-trim');
   return {d,x:g.player.pos.x,z:g.player.pos.z,y:m.y,visible:m.visible,boost:m.boost,mode:m.mode,
    primary:a.receiver.id,options:a.candidates.map(s=>s.id),time:m.time,bar:bar?!bar.hidden:false,
    button:bar?.querySelector('#depth-mode span')?.textContent,dir:bar?.dataset.direction};
  },h);
  frames++;
  assert.ok(Number.isFinite(q.y)&&q.d.camera.every(Number.isFinite));
 }
}
async function mark(name){
 if(!q)return;
 const bounds=await p.evaluate(()=>window.__gta.silhouette?.()??null);
 events.push({name,frame:frames,...q,bounds});
 console.log(name,JSON.stringify([q.x,q.z,q.d.offset,q.d.trimTarget,q.d.trim,q.d.remaining,q.button,q.primary].map(v=>typeof v==='number'?Number(v.toFixed(3)):v)));
 if(shots){
  writeFileSync(resolve(shots,'curso.json'),JSON.stringify({build,touch,deep,reference,frames,events,errors},null,2));
  await p.screenshot({path:resolve(shots,name+'.jpg'),type:'jpeg',quality:97});
 }
}
async function act(id){
 for(let i=0;i<8&&q.primary!==id;i++){
  assert.ok(q.options.includes(id),'Missing '+id+' in '+q.options);
  await touchButton('#switch-action','q');await step(1,.095);
 }
 assert.equal(q.primary,id);
 await touchButton('#act','e');await step(1,.095);
}
async function hold(direction,on,cancel=false){
 if(touch){
  const control=p.locator('#depth-'+direction);
  await control.dispatchEvent(on?'pointerdown':cancel?'pointercancel':'pointerup',{
   pointerId:17,pointerType:'touch',button:0,isPrimary:false,bubbles:true,cancelable:true});
 }else await p.keyboard[on?'down':'up'](direction==='up'?'z':'x');
}
try{
 if(flag('reduced'))await p.emulateMedia({reducedMotion:'reduce'});
 const page=new URL(base);
 page.search='?region=galilee&debug&gl=1&dtmax=.25'+(flag('high')?'&q=high':'&fx=off&q=low');
 await p.goto(page.href,{waitUntil:'domcontentloaded'});
 await p.waitForFunction(()=>window.__gta?.dive&&!document.querySelector('#go').disabled,null,{timeout:260000});
 await p.locator('#visit-lake').click();
 await p.waitForFunction(()=>window.__gta.visiting()&&window.__gta.residents().status==='ready');
 build=await p.evaluate(()=>window.__gta.build);console.log('BUILD',build);
 await step(4);
 await p.evaluate(z=>{
  const g=window.__gta;g.teleport(-3.65,z,Math.PI);
  Object.assign(g.cam,{pitch:.18,dist:4});
 },deep?455:400.5);
 await step(6);await mark('01-lago');assert.equal(q.bar,false);
 assert.ok(q.d.ready);
 await act('shore:dive');await step(deep?35:19);
 await mark('02-fundo');
 assert.ok(q.d.active&&!q.d.rising&&q.d.offset>1.15);
 await p.evaluate(()=>{window.__gta.cam.pitch=-.24});
 await step(4);await mark('03-superficie');
 if(!reference){
  assert.ok(q.bar&&!q.d.manual&&q.button==='Fixar');
  const baseline=q.d.offset;
  await touchButton('#depth-up','z');await step(5,.105);
  await mark('04-toque');
  assert.ok(q.d.manual&&q.button==='Auto'&&q.d.offset<baseline-.07);
  await hold('up',true);await step(deep?13:6);
  assert.equal(q.dir,'up');await hold('up',false,true);await step(9);
  await mark('05-suspenso');
  assert.equal(q.dir,'hold');assert.equal(q.d.trim,0);
  assert.ok(q.d.offset<baseline-.46);
  const stopped=q.d.offset;
  await p.evaluate(()=>{window.__gta.cam.pitch=.105});
  await step(7);assert.ok(Math.abs(stopped-q.d.offset)<.09);
  await touchButton('#depth-mode','c');await step(2);
  assert.ok(!q.d.manual&&q.button==='Fixar');
  await step(3);await mark('06-auto');
  assert.ok(q.d.offset>stopped+.13);
  await touchButton('#depth-mode','c');await step(6);
  assert.ok(q.d.manual&&q.button==='Auto');
  await hold('up',true);await step(6);await hold('up',false);await step(6);
  const start={...q};
  await walking(true);await hold('down',true);
  await touchButton('#jump','Space');await step(1,.117);
  assert.ok(q.boost>0&&q.dir==='down');
  await step(5);await mark('07-impulso');
  await walking(false);await hold('down',false);await step(5);
  assert.ok(q.d.offset>start.d.offset+.28);
  assert.ok(Math.hypot(q.x-start.x,q.z-start.z)>1.1);
  assert.ok(q.d.manual&&q.d.trim===0);
  await mark('08-pausa-na-agua');
  if(flag('turn')){
   const angles=[Math.PI*.50,0,Math.PI*1.5,Math.PI];
   for(const [i,yaw] of angles.entries()){
    await p.evaluate(yaw=>{Object.assign(window.__gta.cam,{yaw,pitch:.2,idle:0})},yaw);
    await step(4,.095);await mark('08'+String.fromCharCode(97+i)+'-volta');
   }
  }
  if(flag('time')){
   await hold('down',true);
   for(let i=0;i<95&&q.d.active&&!q.d.rising;i++)await step(1,.22);
   await hold('down',false);assert.equal(q.d.reason,'time');
  }else await act('shore:rise');
  await step();assert.ok(!q.bar&&!q.d.manual);
  for(let i=0;i<38&&q.d.active;i++)await step();
  await step(3);await mark('09-ar');
  assert.ok(!q.d.active&&!q.bar&&q.mode==='swim');
 }
 if(!reference){
  for(const {name,bounds} of events)if(!/^0[19]-/.test(name)){
   assert.ok(bounds?.count>1000,name+' has no skinned character');
   assert.equal(bounds.outside,0,name+' '+JSON.stringify(bounds));
  }
 }
 assert.deepEqual(errors,[]);
 console.log('DEPTH OK',JSON.stringify({build,touch,deep,frames,reference}));
}catch(e){await mark('erro');throw e}
finally{await browser.close()}
