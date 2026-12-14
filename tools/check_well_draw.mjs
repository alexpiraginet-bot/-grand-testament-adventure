// Disposable browser. Stage only the starting stance, then use the same
// E/Q/space or on-screen controls a visitor uses in Galilee.
import assert from 'node:assert/strict';
import {writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {world} from './region-fixture.ts';
import {buildingPoint} from '../src/world-layout.ts';
import {headingTo} from '../src/interactions.ts';
import {option,base,shots,browser,p,touch,errors,touchButton,walking} from './travel_inputs.mjs';
const yes=k=>process.argv.includes('--'+k);
const wanted=Number(option('id')??47),cadence=Number(option('dt')??.09),from=option('from')??'front';
const trail=[],events=[];let q,build,frames=0,inside=0,hidden=0;
async function advance(count=1,dt=cadence){
 for(let i=0;i<count;i++){
  q=await p.evaluate(dt=>{
    window.fixedStep(dt);
    const g=window.__gta,w=g.well(),v=g.traversal(),a=g.actions(),c=g.camera();
    return {time:v.time,pad:g.gamepad(),well:w,pos:{...g.player.pos,y:v.y},heading:g.player.heading,
      action:a.receiver.id,choices:a.candidates.map(t=>t.id),shown:a.shown?.id,camera:c,
      wet:v.wet,air:v.airborne,visible:v.visible,jumps:v.jumps,mode:v.mode,
      hint:g.village().notice,pause:document.querySelector('#journal').open};
  },dt);
  frames++;inside+=+q.camera.inside;hidden+=+!q.visible;
  trail.push([frames,q.time,q.well.phase,q.well.t,q.well.level,q.well.refills,q.well.pose.handError,q.air,q.camera.inside]);
 }
}
async function save(name){
 events.push({name,frames,...q});
 const w=q.well;console.log(name,frames,w.station,w.phase,w.t.toFixed(2),w.level.toFixed(2),w.waterCount,w.refills,
   w.pose.handError.toFixed(3),q.air,q.action,w.camera.active,w.sound?.cues,q.hint);
 if(shots){
  writeFileSync(resolve(shots,'dados.json'),JSON.stringify({build,from,cadence,touch,wanted,inside,hidden,errors,events,trail},null,1));
  await p.screenshot({type:'jpeg',path:resolve(shots,name+'.jpg'),quality:95,timeout:48000});
 }
}
async function button(css,key){
 if(!yes('pad'))return touchButton(css,key);
 const index={e:0,Space:1,q:2}[key];assert.ok(Number.isInteger(index));
 const held=down=>p.evaluate(({index,down})=>{
   window.pad.buttons[index]={pressed:down,value:down?1:0};
 },{index,down});
 await held(true);
 try{await advance(1,.025);}finally{await held(false);}
 assert.ok(await p.evaluate(()=>window.__gta.gamepad().active));
}
async function action(id){
 for(let i=0;i<14;i++){
  assert.ok(q.choices.includes(id),id+' missing in '+q.choices+' '+q.hint);
  if(q.action===id&&q.shown===id){
    await button('#act','e');await advance(1,.05);return;
  }
  if(q.action!==id)await button('#switch-action','q');
  await advance(2,.074);
 }
 throw Error('Could not focus '+id);
}
async function until(t){
 for(let i=0;i<300&&q.well.active&&q.well.t<t;i++)await advance();
 assert.ok(q.well.active&&q.well.t>=t,'draw stopped '+JSON.stringify(q.well));
}
try{
 const {city,env,physics}=world();
 const s=city.market.find(s=>s.id===wanted);assert.equal(s.kind,'well');
 const fromXY={front:[0,1.54],back:[0,-1.54],east:[1.37,0],west:[-1.37,0],corner:[-.99,-1.26]}[from];
 const start=buildingPoint(s,...fromXY),yaw=headingTo(start,s);
 assert.ok(!env.blocked(start.x,start.z)&&!physics.at(start.x,start.z),'fixture intersects masonry');
 const u=new URL(base);u.search='?region=galilee&debug&gl=1&fx=off&q='+(option('quality')??'low')+'&dtmax=.165';
 if(yes('pad'))await p.addInitScript(()=>{
   window.pad={id:'Xbox',mapping:'standard',index:0,connected:true,axes:[0,0,0,0],
     buttons:Array.from({length:17},()=>({pressed:false,value:0}))};
   Object.defineProperty(navigator,'getGamepads',{value:()=>[window.pad]});
 });
 await p.goto(u.href,{waitUntil:'domcontentloaded'});
 await p.waitForFunction(()=>window.__gta?.well&&!document.querySelector('#go').disabled);
 await p.locator('#visit').click();
 await p.waitForFunction(()=>window.__gta.visiting()&&window.__gta.residents().status==='ready'&&window.__gta.fauna().status==='ready');
 build=await p.evaluate(({start,yaw})=>{
   const g=window.__gta;g.teleport(start.x,start.z,yaw);Object.assign(g.cam,{idle:0,yaw,pitch:.16,dist:3.6});
   return g.build;
 },{start,yaw});
 await advance(9,.094);await save('01-borda');const initial=q.well.waterCount;
 await action('station:'+s.id);await save('02-virar');assert.ok(q.well.active);
 await until(.96);await save('03-corda');
 if(yes('boost'))await action('rope:pull');
 await until(2.29);await save('04-erguer');
 if(yes('pause')){
   const at=q.well.t;
   await p.locator('#pausebtn').click();await advance(4,.13);
   await save('05-pausa');assert.equal(q.well.t,at);assert.ok(q.pause&&!q.well.sound.playing);
   await p.locator('#journal [data-do=close]:visible').first().click();await advance();assert.ok(!q.pause);
 }
 await until(3.93);await save('06-verter');
 assert.equal(q.well.waterCount,initial);assert.equal(q.well.refills,0);
 assert.ok(q.well.flow>.88&&q.well.level>0&&q.well.level<1);
 if(yes('late'))await until(4.82);
 const paid=yes('late')?1:0;
 if(yes('jump')||yes('walk')||yes('stop')){
   if(yes('jump'))await button('#jump','Space');
   else if(yes('walk'))await walking(true);
   else await action('rope:drop');
   await advance(2,.062);await save('07-soltar');
   assert.ok(!q.well.active);
   if(yes('jump'))assert.ok(q.air);
   await advance(4,.072);await save('08-queda');
   if(yes('walk'))await walking(false);
   await advance(25,.092);
   assert.equal(q.well.cancelled,1);assert.equal(q.well.refills,paid);
   assert.equal(q.well.waterCount,paid?6:initial);
   if(yes('jump'))assert.ok(q.jumps===1&&!q.air);
   await save('09-livre');
 }else{
   await until(4.82);await save('07-cheio');
   assert.equal(q.well.refills,1);assert.equal(q.well.waterCount,6);
   await until(5.98);await save('08-onda');
   await advance(36,.105);await save('09-volta');
   assert.equal(q.well.finished,1);assert.equal(q.well.assisted,Number(yes('boost')));
 }
 assert.ok(!q.well.busy&&!q.well.camera.active&&!q.well.pose.active);
 assert.equal(inside,0);assert.equal(hidden,0);assert.deepEqual(errors,[]);
 console.log('PASS',build,from,wanted,frames,q.well.sound);
}catch(e){
 if(q)await save('99-falha').catch(()=>{});console.log('Errors',errors.slice(0,2));throw e;
}finally{await browser.close()}
