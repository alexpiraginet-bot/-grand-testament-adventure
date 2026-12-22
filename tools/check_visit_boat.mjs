// Local, disposable profile. Play the three missions with the joystick and
// action button. Reopen the same profile through a free visit. Only the
// optional short run and the post-episode visit use position staging.
// node tools/check_visit_boat.mjs --url=http://127.0.0.1:4173 [--short] [--shots=path]
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
import {mkdirSync,writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
const {webkit}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_PATH||'playwright');
const option=k=>process.argv.find(x=>x.startsWith('--'+k+'='))?.slice(k.length+3);
const url=new URL(option('url')??'http://127.0.0.1:4173');
assert.ok(url.protocol==='http:'&&['localhost','127.0.0.1','[::1]'].includes(url.hostname));
url.search='?region=galilee&debug&gl=1&fx=off&q=low&dtmax=.25';
const short=process.argv.includes('--short'),shots=option('shots');
if(shots)mkdirSync(shots,{recursive:true});
const browser=await webkit.launch({executablePath:process.env.PLAYWRIGHT_WEBKIT_EXECUTABLE_PATH});
const page=await browser.newPage({viewport:{width:390,height:690},deviceScaleFactor:1,isMobile:true,hasTouch:true});
page.setDefaultTimeout(240000);
const errors=[],log=[];
page.on('pageerror',e=>{console.error('PAGE',e.message);errors.push(e.message)});
page.on('requestfailed',r=>console.warn('REQUEST',r.url().slice(0,180),r.failure()?.errorText));
await page.route('**/*',r=>{
 const req=new URL(r.request().url());
 if(['data:','blob:'].includes(req.protocol)||req.origin===url.origin&&!req.pathname.startsWith('/_vercel/'))return r.continue();
 return r.fulfill({status:204});
});
await page.addInitScript(()=>{
 const clock=performance.now.bind(performance),request=requestAnimationFrame.bind(window),cancel=cancelAnimationFrame.bind(window);
 let t=null,n=0,queue=new Map(),touching=false;
 Object.defineProperty(performance,'now',{configurable:true,value:()=>t??clock()});
 window.requestAnimationFrame=f=>{
  const item={f},id=++n;
  queue.set(id,item);
  if(t===null)item.live=request(time=>{if(t===null&&queue.delete(id))item.f(time)});
  return id;
 };
 window.cancelAnimationFrame=id=>{const item=queue.get(id);if(item?.live!=null)cancel(item.live);queue.delete(id)};
 window.stick=(x=0,y=0)=>{
  if(!touching&&!x&&!y)return;
  const box=document.querySelector('#joy').getBoundingClientRect();
  const event=(key,dx,dy)=>{
   const e=new Event('touch'+key,{bubbles:true,cancelable:true});
   Object.defineProperty(e,'changedTouches',{value:[{identifier:58,clientX:box.x+box.width*.5+dx,clientY:box.y+box.height*.5-dy}]});
   document.querySelector('#c').dispatchEvent(e);
  };
  if(!touching)event('start',0,0);
  touching=!!(x||y);event(touching?'move':'end',x,y);
 };
 window.stepGame=(dt=.25)=>{
  if(t===null){
   t=clock();for(const item of queue.values())if(item.live!=null)cancel(item.live);
  }
  t+=dt*1000;
  const pending=queue;queue=new Map();
  for(const item of pending.values())item.f(t);
 };
 window.inspectVisit=()=>{
  const g=window.__gta,r=g.harbor().ride,m=g.traversal(),s=g.state,a=g.actions();
  return {time:m.time,pos:{...g.player.pos},phase:s.phase,mission:s.mission,followers:[...s.followers],visit:g.visiting(),
   saved:g.save().episodes?.['mc-pescadores']?.completions??0,story:s.promptVisible,button:a.receiver,boat:r.fleet?.locations?.find(x=>x.id===25)??null,
   helm:r.helm,mode:m.mode,kind:m.button,y:m.y,edge:m.edgeBoat,jumps:m.jumps,climbs:m.climbs,swam:m.swum,inside:g.camera().inside};
 };
});
const frame=async(n=1,dt=.25)=>{
 let s;for(let i=0;i<n;i++)s=await page.evaluate(dt=>{window.stepGame(dt);return window.inspectVisit()},dt);return s;
};
const halt=async()=>{await page.evaluate(()=>window.stick())};
const aim=async(x,z,run=74)=>page.evaluate(({x,z,run})=>{
 const g=window.__gta,p=g.player.pos;
 const a=Math.atan2(x-p.x,p.z-z);
 g.cam.idle=0;g.cam.yaw=a;g.cam.pitch=.19;
 window.stick(0,run);
},{x,z,run});
const tap=async id=>{
 const [x,y]=await page.evaluate(id=>{
  const e=document.querySelector(id),b=e.getBoundingClientRect(),x=b.x+b.width*.5,y=b.y+b.height*.5;
  if(!document.elementFromPoint(x,y)?.closest(id))throw Error('Button obscured '+id);
  return [x,y];
 },id);
 await page.touchscreen.tap(x,y);
};
const note=async name=>{
 const s=await page.evaluate(()=>window.inspectVisit());
 log.push({name,...s});
 console.log(name,JSON.stringify(s));
 if(shots){
  writeFileSync(resolve(shots,'rota.json'),JSON.stringify(log,null,2));
  await page.screenshot({path:resolve(shots,name+'.jpg'),type:'jpeg',quality:94});
 }
 return s;
};
const load=async visit=>{
 await page.goto(url.href,{waitUntil:'domcontentloaded'});
 await page.waitForFunction(()=>window.__gta?.harbor&&!document.querySelector('#go').disabled);
 console.log('BUILD',await page.evaluate(()=>window.__gta.build),visit?'VISIT':'EPISODE',short?'short':'full story walk');
 await page.locator(visit?'#visit':'#go').click();
 await page.waitForFunction(v=>window.__gta.visiting()===v&&window.__gta.state.phase==='play'&&window.__gta.residents().status==='ready',visit);
 // The roster is available before high-detail geometry. Let that independent
 // transfer finish before the route reloads the same browser context.
 await page.waitForFunction(()=>{
  const r=window.__gta.residents();return r.portraits.length+r.portraitFailures>=10;
 });
 const counts=await page.evaluate(()=>{
  const r=window.__gta.residents();return [r.portraits.length,r.portraitFailures,r.failed];
 });
 assert.deepEqual(counts,[10,0,0]);
 return frame(2,.1);
};
const approach=async(bx,bz,stop,prompt=false,limit=440)=>{
 let before=Infinity,slow=0,stuck=0,entry=null;
 for(let i=0;i<limit;i++){
  const r=await page.evaluate(({bx,bz,stop,prompt,slow})=>{
   const g=window.__gta,p=g.player.pos,d=Math.hypot(bx-p.x,bz-p.z);
   if(prompt&&g.state.promptVisible||!prompt&&d<stop){window.stick();return {arrived:true,d}}
   const angle=Math.atan2(bx-p.x,p.z-bz)+(slow>2?(slow<=8?.92:-1.14):0);
   g.cam.idle=0;g.cam.yaw=angle;g.cam.pitch=.19;
   window.stick(0,d>3?80:39);
   window.stepGame(d>3?.25:.12);
   return {d,x:p.x,z:p.z,time:g.state.time,phase:g.state.phase,mission:g.state.mission};
  },{bx,bz,stop,prompt,slow});
  if(r.arrived)return;
  if(!entry)entry=r;
  if(!short&&i&&i%50===0)console.log('RUN',JSON.stringify(r));
  if(r.d>=before-.01){slow++;stuck++}else slow=0;
  before=r.d;
  if(stuck>38)throw Error('Blocked near '+JSON.stringify(r));
 }
 throw Error('Failed to reach '+[bx,bz]+' from '+JSON.stringify(entry));
};
async function visitHull(){
 let s=await load(true);
 assert.equal(s.saved,1);assert.ok(s.boat?.anchored,'No free hull after the episode');
 const {x,z}=s.boat;
 await note('08-visita');
 await page.evaluate(()=>{
  const g=window.__gta;const [x,z]=g.meta.points.barco_margem;g.teleport(x,z,-2.36);
 });
 await frame(3,.1);await note('09-margem');
 const climb=async label=>{
  for(let i=0;i<105;i++){
   const boat=s.boat,near=Math.hypot(boat.x-s.pos.x,boat.z-s.pos.z)<4;
   await aim(boat.x,boat.z,near?38:74);
   s=await frame(1,near?.066:.18);
   if(s.edge===25)break;
  }
  await halt();
  assert.equal(s.edge,25);await note(label+'-apoio');
  await tap('#jump');
  for(let i=0;i<22;i++){s=await frame(1,.1);if(s.helm===25)break}
  assert.equal(s.helm,25);assert.equal(s.boat.anchored,false);assert.equal(s.mode,'ground');
  s=await frame(5,.1);assert.equal(s.mode,'ground');
  await note(label+'-leme');
 };
 await climb('10');
 for(let i=0;i<72;i++){
  await page.evaluate(i=>window.stick(i<11?57:0,72),i);
  if(i===26)await tap('#jump');
  s=await frame(1,.16);
  if(i===28){assert.ok(s.mode==='jump'||s.mode==='fall');await note('11-pulo')}
 }
 await halt();s=await frame(6,.16);
 assert.ok(Math.hypot(x-s.boat.x,z-s.boat.z)>22);assert.equal(s.helm,25);await note('12-remos');
 await page.evaluate(()=>window.stick(78,0));await frame(1,.04);await tap('#jump');await frame(1,.06);await halt();
 await frame(4,.08);await note('13-sair');
 s=await frame(13,.1);assert.equal(s.mode,'swim');assert.equal(s.helm,null);
 await note('14-nado');
 await climb('15');
 assert.ok(s.climbs>=2&&s.jumps>=2);
 await note('16-retorno');
}
try{
 let s=await load(false);
 assert.equal(s.saved,0);assert.equal(s.boat,null);
 const {P,route,goals}=await page.evaluate(()=>{const g=window.__gta;return {P:g.meta.points,route:g.routes,goals:g.goals}});
 console.log('POINTS',JSON.stringify({P,route,goals}).slice(0,1500));
 await note('01-praca');
 let start=0;
 for(let i=0;i<3;i++){
  const [x,z]=[P.beach,P.simao,P.barco_margem][i];
  if(short){
   const from=[P.start,P.beach,P.simao][i];
   await page.evaluate(({from,x,z,i})=>{
    const d=i===0?0:i===1?.015:.03;
    const f=i===2?window.__gta.meta.points.barco:[x,z];
    window.__gta.teleport(x+(from[0]-x)*d,z+(from[1]-z)*d,Math.atan2(f[0]-from[0],from[1]-f[1]));
   },{from,x,z,i});await frame(3,.1);
  }else{
   const stop=route.findIndex((r,j)=>j>=start&&Math.hypot(r.bx-x,r.bz-z)<.2);
   assert.ok(stop>=start,'Incomplete story route');
   for(let j=start;j<=stop;j++){
    const r=route[j];
    await approach(r.bx,r.bz,j===stop?1.65:1.9,j===stop&&i>0);
   }
   start=stop+1;await frame(2,.13);
  }
  if(i>0){
   const near=await note(i===1?'03-redes':'05-zebedeu');
   assert.ok(near.story&&near.boat===null);
   for(let tries=0;tries<8;tries++){
    const receiver=await page.evaluate(()=>window.__gta.actions().receiver);
    if(receiver.to==='mission')break;
    await tap('#switch-action');await frame(2,.1);
   }
   await tap('#act');await frame(2,.15);
   const line=await note(i===1?'04-chamado':'06-chamado');assert.equal(line.phase,'line');
   for(let j=0;j<90;j++){
    s=await frame();if(s.mission>i||s.phase==='done')break;
   }
  }else{s=await note('02-praia');assert.equal(s.mission,1)}
 }
 assert.equal(s.phase,'done');assert.equal(s.saved,1);assert.equal(s.boat,null);
 await frame(4);await note('07-episodio');
 await visitHull();
 assert.deepEqual(errors,[]);console.log('VISIT BOAT OK',JSON.stringify({short,build:await page.evaluate(()=>window.__gta.build)}));
}catch(e){await halt().catch(()=>{});await note('99-erro').catch(()=>{});console.error('page errors',errors);throw e}
finally{await browser.close()}
