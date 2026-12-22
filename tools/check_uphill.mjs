// Play a running jump on the uphill street to the market.
// The test positions the party once, then runs only by keyboard or touch.
import assert from 'node:assert/strict';
import {writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {base,shots,browser,p,touch,errors,touchButton,walking} from './travel_inputs.mjs';
const legacy=process.argv.includes('--old'),frames=[],events=[];
const yaw=-.12837549783391;
let build,s;
async function step(n=1){
 for(let i=0;i<n;i++){
  s=await p.evaluate(()=>{
   const g=window.__gta;window.fixedStep(1/60);
   const m=g.traversal(),cam=g.camera();
   return {time:m.time,...g.player.pos,y:m.y,heading:g.player.heading,yaw:g.cam.yaw,
     vx:m.vx,vz:m.vz,vy:m.vy,ground:m.ground,mode:m.mode,jumps:m.jumps,
     air:m.airborne,land:m.landed,bump:m.exchange,impact:m.impact,visible:m.visible,inside:cam.inside};
  });frames.push(s);
 }
}
async function note(name){
 events.push({name,frame:frames.length-1,...s});
 console.log(name,JSON.stringify([s.x,s.z,s.y,s.ground,s.mode,s.bump]));
 if(shots)await p.screenshot({path:resolve(shots,name+'.jpg'),type:'jpeg',quality:96});
}
try{
 const url=new URL(base);url.search='?region=galilee&debug&gl=1&fx=off&q=low&dtmax=.25';
 await p.goto(url.href,{waitUntil:'domcontentloaded'});
 await p.waitForFunction(()=>window.__gta?.traversal&&!document.querySelector('#go').disabled);
 await p.locator('#visit').click();
 await p.waitForFunction(()=>window.__gta.visiting()&&window.__gta.residents().status==='ready');
 build=await p.evaluate(yaw=>{
   const g=window.__gta;
   g.teleport(-8.063012259566147,43.13334652720707,yaw);
   Object.assign(g.cam,{yaw,pitch:.28,dist:4.55,idle:0});
   window.fixedStep(.01);
   return g.build;
 },yaw);
 console.log('BUILD',build,touch?'touch':'desktop');
 await step(3);await note('01-rua');
 await walking(true);await step(30);await note('02-corrida');
 const start=s;
 await touchButton('#jump','Space');await step(2);
 assert.ok(s.air&&s.jumps===start.jumps+1);
 await note('03-saida');
 let count=2,peak=0;
 while(s.air&&count<85){
  await step();count++;peak=Math.max(s.y-s.ground,peak);
  if(count===22)await note('04-alto');
 }
 const end=s;await note('05-pouso');
 await walking(false);await step(7);await note('06-firme');
 const dx=end.x-start.x,dz=end.z-start.z;
 const result={build,touch,legacy,peak,count,run:Math.hypot(start.vx,start.vz),distance:dx*Math.sin(yaw)-dz*Math.cos(yaw),
  side:Math.abs(dx*Math.cos(yaw)+dz*Math.sin(yaw)),rise:end.ground-start.ground,
  hidden:frames.filter(s=>!s.visible||s.inside).length,bumps:frames.filter(s=>s.bump).length};
 console.log('SALTO',JSON.stringify(result));
 if(shots)writeFileSync(resolve(shots,'salto.json'),JSON.stringify({...result,events,frames},null,2));
 assert.ok(!end.air&&count<85&&end.y>=end.ground-.001);
 assert.equal(result.hidden,0);assert.equal(result.bumps,0);
 if(!legacy){
  assert.ok(result.distance>3.4&&result.side<.06&&result.rise>.01&&peak>.7);
 }
 assert.deepEqual(errors,[]);
}finally{await browser.close()}
