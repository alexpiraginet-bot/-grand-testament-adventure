// node tools/check_terraces.mjs --url=http://127.0.0.1:4173 [--webkit] [--home=46] [--reverse] [--fall | --cross | --manual] [--map] [--walk] [--shots=dir]
// Each route uses a disposable profile and one start position on the lane.
// The clock is advanced between normal controls, including the action button.
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
import {mkdirSync,writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
const {chromium,webkit}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_PATH||'playwright');
const option=k=>process.argv.find(s=>s.startsWith('--'+k+'='))?.slice(k.length+3);
const base=new URL(option('url')??'http://127.0.0.1:4173');
assert.ok(base.protocol==='http:'&&['127.0.0.1','localhost','[::1]'].includes(base.hostname));
const wk=process.argv.includes('--webkit'),touch=wk||process.argv.includes('--touch'),shots=option('shots');
if(shots)mkdirSync(shots,{recursive:true});
const browser=await (wk?webkit:chromium).launch(wk?{executablePath:process.env.PLAYWRIGHT_WEBKIT_EXECUTABLE_PATH}:
  {executablePath:process.env.PLAYWRIGHT_EXECUTABLE_PATH,args:['--enable-unsafe-swiftshader','--use-angle=swiftshader','--ignore-gpu-blocklist']});
const p=await browser.newPage({viewport:touch?{width:390,height:690}:{width:800,height:450},deviceScaleFactor:1,hasTouch:touch,isMobile:touch});
const errors=[],events=[];
p.setDefaultTimeout(200000);
p.on('pageerror',e=>errors.push(e.message));
await p.route('**/_vercel/insights/**',r=>r.fulfill({body:'',contentType:'application/javascript'}));
await p.addInitScript(()=>{
 const realNow=performance.now.bind(performance),request=requestAnimationFrame.bind(window),cancel=cancelAnimationFrame.bind(window);
 let tick=null,seq=0,queue=new Map();
 Object.defineProperty(performance,'now',{configurable:true,value:()=>tick??realNow()});
 window.requestAnimationFrame=callback=>{
  const n=++seq,item={callback};
  queue.set(n,item);
  if(tick===null)item.live=request(t=>{if(tick===null&&queue.delete(n))callback(t)});
  return n;
 };
 window.cancelAnimationFrame=n=>{const id=queue.get(n)?.live;if(id!=null)cancel(id);queue.delete(n)};
 window.fixedStep=(dt)=>{
  if(tick===null){
   tick=realNow();
   for(const q of queue.values())if(q.live!=null)cancel(q.live);
  }
  tick+=dt*1000;
  const frame=queue;queue=new Map();
  for(const q of frame.values())q.callback(tick);
 };
});
async function touchButton(css,key){
 if(!touch){await p.keyboard.press(key);return}
 const [x,y]=await p.evaluate(css=>{
   const b=document.querySelector(css).getBoundingClientRect();
   const x=b.x+b.width/2,y=b.y+b.height/2;
   if(!document.elementFromPoint(x,y)?.closest(css))throw Error('Controle coberto '+css);
   return [x,y];
 },css);
 await p.touchscreen.tap(x,y);
}
async function walking(on){
 if(!touch){
  if(on){await p.keyboard.down('Shift');await p.keyboard.down('w')}
  else{await p.keyboard.up('w');await p.keyboard.up('Shift')}
  return;
 }
 await p.evaluate(on=>{
  const box=document.getElementById('joy').getBoundingClientRect();
  const stick=(phase,y)=>{
   const e=new Event('touch'+phase,{bubbles:true,cancelable:true});
   Object.defineProperty(e,'changedTouches',{value:[{identifier:55,clientX:box.left+box.width/2,clientY:box.top+box.height/2-y}]});
   document.querySelector('#c').dispatchEvent(e);
  };
  if(on){stick('start',0);stick('move',82)}else stick('end',0);
 },on);
}
async function select(id){
 for(let i=0;i<12;i++){
  const a=await p.evaluate(()=>window.__gta.actions());
  if(a.receiver.id===id)return;
  assert.ok(a.candidates.some(e=>e.id===id),'Out of reach '+id+' among '+a.candidates.map(e=>e.id));
  await touchButton('#switch-action','q');await advance(2);
 }
 throw Error('Cannot select '+id);
}
const home=Number(option('home')??46),step=Number(option('dt')??.18);
const turn=process.argv.includes('--reverse'),fall=process.argv.includes('--fall');
const manual=process.argv.includes('--manual'),cross=process.argv.includes('--cross')||manual;
const follow=process.argv.includes('--walk'),chart=follow||process.argv.includes('--map');
assert.ok(!fall||!cross);
let q,frames=0,covered=0,hidden=0,sounds=0,firstIssue=null;
async function advance(n=1,dt=step){
 let s;
 for(let i=0;i<n;i++){
  s=await p.evaluate(dt=>{
   const g=window.__gta;
   window.fixedStep(dt);
   const m=g.traversal(),r=g.terraces(),a=g.actions(),v=g.village();
   return {pos:{...g.player.pos,y:m.y},heading:g.player.heading,yaw:g.cam.yaw,speed:g.player.speed,time:m.time,
    y:m.y,mode:m.mode,loc:v.location,floor:v.floor,foot:m.footing,view:g.camera(),visible:m.visible,
    action:a.receiver,choices:a.candidates.map(c=>c.id),state:r.climb,high:r.overhead,
    run:r.run,route:g.route().cruise,nav:g.navigation(),pose:m.pose.roof,rung:r.rung,jumps:m.jumps,falls:m.falls,land:m.landed,impact:m.impact};
  },dt);
  frames++;covered+=Number(s.view.inside);hidden+=Number(!s.visible);sounds+=Number(!!s.rung);
  if((s.view.inside||!s.visible)&&!firstIssue)firstIssue=s;
  if(s.high){
   assert.equal(s.loc,null);
   assert.ok(s.choices.every(id=>id.startsWith('roof:')),'Underfloor action '+s.choices);
  }
  q=s;
 }
 return s;
}
async function note(name){
 const s=q;if(!s)return;
 events.push({name,...s});
 console.log(name,JSON.stringify([s.time.toFixed(2),s.y.toFixed(3),s.mode,s.action.label,s.state.rung.toFixed(2),s.view.inside,s.visible,s.choices]));
 if(shots){
  writeFileSync(resolve(shots,'trajeto.json'),JSON.stringify({frames,covered,hidden,sounds,firstIssue,events},null,2));
  await p.screenshot({path:resolve(shots,name+'.jpg'),type:'jpeg',quality:94});
 }
}
async function action(id){
 await select(id);await touchButton('#act','e');await advance(1,.075);
}
async function finish(label){
 let mid=false,high=false;
 for(let i=0;i<Math.ceil(15/step)&&q.state.active;i++){
  const s=await advance();
  if(label&&s.state.active){
   if(!mid&&s.state.progress>=.42){await note(label+'-meio');mid=true}
   if(!high&&s.state.progress>=.83){await note(label+'-borda');high=true}
  }
 }
 assert.ok(!q.state.active,'Did not finish, waiting = '+q.state.waiting);
 if(label)assert.ok(mid&&high);
}
try{
 const page=new URL(base);
 page.search='?region=galilee&debug&gl=1&fx=off&q=low&dtmax=.25';
 await p.goto(page.href,{waitUntil:'domcontentloaded'});
 await p.waitForFunction(()=>window.__gta?.terraces&&!document.querySelector('#go').disabled);
 await p.locator('#visit').click();
 await p.waitForFunction(()=>window.__gta.visiting()&&window.__gta.residents().status==='ready');
 const {ladders,art}=await p.evaluate(()=>window.__gta.terraces());
 const build=await p.evaluate(()=>window.__gta.build);
 console.log('BUILD',build,art,home);
 assert.equal(ladders.length,15);
 const l=ladders.find(l=>l.home===home);assert.ok(l);
 const angle=Math.atan2(l.dx,-l.dz),offset=Number(option('turn')??.55);
 if(!follow)await p.evaluate(({l,angle,offset})=>{
  const g=window.__gta;
  g.teleport(l.start.x-.43*l.dx,l.start.z-.43*l.dz,angle);
  Object.assign(g.cam,{yaw:angle+offset,pitch:.18,idle:0,dist:3.65});
 },{l,angle,offset});
 await advance(5,.12);
 await note('01-rua');
 if(chart){
  const click=async selector=>{
   const loc=p.locator(selector);
   await loc.waitFor({state:'visible',timeout:9000});
   await loc.evaluate(e=>e.scrollIntoView({block:'center',behavior:'instant'}));
   if(touch)await touchButton(selector,'');
   else await loc.evaluate(e=>e.click());
  };
  await click('#mapbtn');await click('#worldmap-nearby');await click('#worldmap-terraces');
  const count=async()=>p.locator('button[id^="worldmap-terrace-"]:visible').count();
  await note('01a-mapa');assert.equal(await count(),15);
  const input=p.locator('#worldmap-nearby-search');
  await input.fill('salto');await note('01b-duplas');assert.equal(await count(),4);
  if(!cross)await input.fill(String(l.home+1));
  await click('#worldmap-terrace-'+(l.home+1));await advance(2,.04);
  if(follow){
   for(let i=0;i<180&&!await p.locator('#worldmap-walk').isVisible();i++)await advance(1,.08);
  }
  await note('01c-pino');assert.equal(q.nav?.label,'Terraço · Casa '+(l.home+1));
  if(follow){
   await click('#worldmap-walk');await advance(1,.08);
   for(let i=0;i<290&&q.route!=='arrived'&&q.route!=='blocked';i++)await advance(1,.19);
   await advance(4,.10);await note('01d-chegada');
   assert.equal(q.route,'arrived');
   assert.ok(q.choices.includes('roof:up:'+l.id));
  }else{await click('#worldmap-close');await advance(2,.12)}
 }
 const safe=q.foot;
 await action('roof:up:'+l.id);
 assert.ok(q.state.active);
 if(turn){
  await advance(Math.ceil(2.8/step));
  await note('02-inverter');assert.ok(q.pose>.95);assert.equal(q.state.up,true);
  const before=q;
  await p.keyboard.press('p');await advance(3);
  assert.equal(q.time,before.time);assert.equal(q.state.rung,before.state.rung);
  await p.keyboard.press('p');await advance(3,.04);
  await action('roof:turn:down');assert.equal(q.state.up,false);
  await finish();await note('03-de-volta');
  assert.equal(q.state.returns,1);assert.ok(Math.abs(q.y-l.start.y)<.018);
  await action('roof:up:'+l.id);
 }
 await advance(Math.ceil(1.82/step));
 await note('04-escada');
 await finish('05-subida');
 await advance(3,.08);await note('06-terraco');
 assert.ok(q.high&&q.state.ascents===1&&Math.abs(q.y-l.end.y)<.014&&q.mode==='ground');
 assert.ok(q.choices.includes('roof:down:'+l.id));assert.equal(q.pose,0);
 assert.deepEqual(q.foot?.pos,safe?.pos);
 assert.ok(sounds>=l.count-1,'Missing wood steps '+sounds);
 if(cross){
  const target=ladders.find(v=>v.home===({337:338,338:337,396:397,397:396})[home]);assert.ok(target);
  assert.ok(q.choices.includes('roof:run:'+l.id));
  if(manual){
   const t=({337:1.73,338:1.51,396:1.76,397:1.45})[home];
   const a=angle+({337:0,338:1,396:1,397:2.5})[home]*Math.PI/180;
   await p.evaluate(a=>Object.assign(window.__gta.cam,{yaw:a,pitch:.36,idle:0}),a);
   await walking(true);
   await advance(16,t/16);await note('07-decolagem');
   await touchButton('#jump','Space');await advance(4,.104);await note('07-no-ar');
   await advance(5,.105);await walking(false);await advance(6,.08);
  }else{
   await select('roof:run:'+l.id);await note('07-escolha');
   await action('roof:run:'+l.id);assert.ok(q.run.active);
   let airborne=false;
   for(let i=0;i<76&&q.run.active;i++){
    await advance(1,Math.min(step,.16));
    if(i===4)await note('07-corrida');
    if(q.mode==='jump'&&!airborne){
     await advance(2,.13);await note('07-no-ar');airborne=true;
    }
   }
   await advance(3,.09);assert.ok(airborne);
   assert.equal(q.run.phase,'arrived');assert.equal(q.run.crossings,1);
  }
  await note('08-vizinha');
  assert.ok(q.high&&Math.abs(q.y-target.end.y)<.05&&q.mode==='ground');assert.equal(q.jumps,1);
  const d=Math.hypot(target.end.x-q.pos.x,target.end.z-q.pos.z);
  assert.ok(d<8);
  const yaw=Math.atan2(target.end.x-q.pos.x,q.pos.z-target.end.z);
  await p.evaluate(yaw=>{Object.assign(window.__gta.cam,{yaw,pitch:.35,idle:0})},yaw);
  await walking(true);
  for(let i=0;i<35&&Math.hypot(target.end.x-q.pos.x,target.end.z-q.pos.z)>.71;i++)await advance(1,.063);
  await walking(false);await advance(6,.088);
  await note('08-escada');await action('roof:down:'+target.id);
  assert.ok(q.state.active&&!q.state.up);
  await finish();await advance(2,.1);await note('09-rua');assert.ok(Math.abs(q.y-target.start.y)<.025);
 }else if(fall){
  const a=angle+Math.PI/2;
  await p.evaluate(a=>{Object.assign(window.__gta.cam,{yaw:a,pitch:.40,idle:0})},a);
  await walking(true);
  for(let i=0;i<45&&q.mode!=='fall';i++)await advance(1,.084);
  assert.equal(q.mode,'fall');await note('07-queda');
  await advance(3,.090);await walking(false);await note('08-descida');
  for(let i=0;i<38&&q.mode!=='ground';i++)await advance(1,.045);
  await note('09-pouso');
  assert.ok(q.y<l.end.y-1&&q.mode==='ground'&&q.impact>1);
  const at=q.pos;
  await p.evaluate(a=>{Object.assign(window.__gta.cam,{yaw:a-Math.PI/2,pitch:.2,idle:0})},a);
  await walking(true);await advance(4,.075);await walking(false);await advance(3,.10);
  assert.ok(Math.hypot(q.pos.x-at.x,q.pos.z-at.z)>.36,'Could not walk after landing');
 }else{
  await touchButton('#jump','Space');await advance(3,.12);
  await note('07-pulo');assert.equal(q.jumps,1);assert.ok(q.y>l.end.y+.6);
  await advance(8,.09);assert.equal(q.mode,'ground');
  await action('roof:down:'+l.id);assert.equal(q.state.up,false);
  await finish();await advance(3,.09);
  await note('08-rua');assert.equal(q.state.descents,1);assert.ok(Math.abs(q.y-l.start.y)<.018);
 }
 await advance(5,.12);
 await note('10-livre');
 assert.equal(q.high,false);assert.equal(q.mode,'ground');
 assert.deepEqual(errors,[]);assert.equal(covered,0);assert.equal(hidden,0);
 console.log('TERRACES OK',JSON.stringify({build,home,touch,frames,sounds,covered,hidden,cross,turn,manual,chart,fall}));
}catch(e){await note('99-erro').catch(()=>{});console.error(errors);throw e}
finally{await browser.close()}
