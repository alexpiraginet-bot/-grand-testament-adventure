// Use node tools/check_boat_return.mjs http://127.0.0.1:4173/ shots/boat [--short] [--left] [--landscape].
// Private browser storage, real two-finger input on an emulated viewport. The
// clock advances only between input groups so both releases precede one tick.
import {createRequire} from 'node:module';
import assert from 'node:assert/strict';
import {mkdirSync,writeFileSync} from 'node:fs';
const {chromium}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_PATH||'playwright');
const url=new URL(process.argv[2]),dir=process.argv[3];
assert.ok(/^https?:$/.test(url.protocol)&&['localhost','127.0.0.1','[::1]'].includes(url.hostname));
const short=process.argv.includes('--short'),landscape=process.argv.includes('--landscape');
const side=process.argv.includes('--left')?-1:1;
mkdirSync(dir,{recursive:true});
url.search='?region=galilee&debug=1&q=low&gl=1&fx=off&dtmax=0.25';
const browser=await chromium.launch({channel:process.env.PLAYWRIGHT_CHANNEL||undefined});
const viewport=landscape?{width:844,height:390}:{width:390,height:844};
const page=await browser.newPage({hasTouch:true,isMobile:true,deviceScaleFactor:1,viewport});
const session=await page.context().newCDPSession(page);
const errors=[],steps=[];
page.on('pageerror',e=>errors.push(e.message));
page.on('response',r=>{if(r.status()>=400)errors.push('HTTP '+r.status()+' '+new URL(r.url()).pathname)});
page.setDefaultTimeout(160000);
const e=(fn,a)=>page.evaluate(fn,a);
await page.addInitScript(()=>{
  const clock=performance.now.bind(performance),request=window.requestAnimationFrame.bind(window),cancel=window.cancelAnimationFrame.bind(window);
  let now=null,id=0;const q=new Map();
  Object.defineProperty(performance,'now',{configurable:true,value:()=>now??clock()});
  window.requestAnimationFrame=fn=>{
    const r={fn},key=++id;q.set(key,r);
    if(now===null)r.token=request(t=>{if(now===null&&q.delete(key))fn(t)});
    return key;
  };
  window.cancelAnimationFrame=key=>{const r=q.get(key);if(r?.token!=null)cancel(r.token);q.delete(key)};
  window.stepBoat=dt=>{
    if(now===null){now=clock();for(const r of q.values())if(r.token!=null)cancel(r.token)}
    now+=dt*1000;
    const list=[...q.values()];q.clear();for(const r of list)r.fn(now);
  };
  window.events=[];
  for(const k of ['pointerdown','pointerup','touchstart','touchend','touchcancel']){
    addEventListener(k,e=>window.events.push([k,e.target?.id,window.__gta?.traversal()?.time]),true);
  }
  window.readBoat=()=>{
    const g=window.__gta,r=g.harbor().ride,m=g.traversal(),a=g.actions(),b=document.querySelector('#jump');
    return {time:+m.time.toFixed(4),x:g.player.pos.x,z:g.player.pos.z,y:m.y,mode:m.mode,standing:m.grounded,
      edge:m.edgeBoat,climbs:m.climbs,jumps:m.jumps,swum:m.swum,button:b.hidden?'hidden':b.dataset.mode,
      label:b.querySelector('span').textContent,helm:r.helm,stage:r.phase,sway:r.sway,deck:r.deck,
      back:m.back,offer:a.shown?.id,choices:a.candidates.map(v=>v.id),stick:document.querySelector('#joy').className,
      hint:document.querySelector('.home-message:not([hidden]) [role=status]')?.textContent??'',
      camera:g.camera().inside};
  };
});
let build='unknown';
const note=async label=>{
  const s=await e(()=>({...window.readBoat(),inputs:window.events.splice(0)}));
  steps.push({step:label,...s});console.log(label,s.time,s.mode,s.stage,s.helm,s.button,s.offer,s.deck.z,s.x,s.z);
  writeFileSync(dir+'/report.json',JSON.stringify({build,viewport,side,errors,steps},null,2));
  await page.screenshot({path:dir+'/'+label+'.jpg',type:'jpeg',quality:86});
  return s;
};
const frame=(dt=.1,n=1)=>e(([dt,n])=>{for(let i=0;i<n;i++)window.stepBoat(dt);return window.readBoat()},[dt,n]);
const until=async(test,limit,dt=.18)=>{
  let s=await e(()=>window.readBoat());
  for(let i=0;i<limit&&!test(s);i++)s=await frame(dt);
  if(!test(s))throw Error('No transition '+String(test)+' '+JSON.stringify(s));
  return s;
};
const xy=(sel,id=2)=>e(([s,id])=>{
  const el=document.querySelector(s),r=el.getBoundingClientRect(),x=r.x+r.width/2,y=r.y+r.height/2;
  const target=document.elementFromPoint(x,y);
  if(s!=='#joy'&&!target?.closest(s))throw Error('Control not reachable '+s+' '+target?.tagName+' '+target?.id);
  return {x,y,id};
},[sel,id]);
const touch=(type,touchPoints=[])=>session.send('Input.dispatchTouchEvent',{type,touchPoints});
const tap=async sel=>{const b=await xy(sel);await page.touchscreen.tap(b.x,b.y)};
const use=async id=>{
 let s=await e(()=>window.readBoat());
 for(let i=0;s.offer!==id&&i<12;i++){
   assert(s.choices.includes(id),'Unavailable action '+id+' '+JSON.stringify(s));
   await tap('#switch-action');s=await frame(.1);
 }
 assert.equal(s.offer,id);await tap('#act');return frame(.08);
};
const stick=async(x,y)=>{
 const c=await xy('#joy',1),p={x:c.x+x*68,y:c.y-y*68,id:1};
 await touch('touchStart',[c]);await touch('touchMove',[p]);return p;
};
try{
 await page.goto(url.href,{waitUntil:'load'});
 await page.waitForFunction(()=>window.__gta&&!document.getElementById('go').disabled);
 build=await e(()=>window.__gta.build);console.log('BUILD',build);
 await page.tap('#visit-lake');
 await page.waitForFunction(()=>window.__gta.physics()?.state==='ready'&&window.__gta.visiting()&&window.__gta.traversal().time>1);
 await e(short=>{
   const g=window.__gta;
   g.teleport(24.46,short?356.14:329.7,Math.PI);
   g.cam.pitch=.26;g.cam.idle=0;
 },short);
 await frame(.13,3);
 if(!short){
   await note('01-terra');
   await stick(0,1);await until(s=>s.z>354.85,55,.2);await touch('touchEnd');await frame(.09,3);
 }
 await note('02-cais');
 await use('ride:board');
 await until(s=>s.stage==='free'&&s.helm===4,100,.23);
 await frame(.14,2);
 await note('03-leme');
 await use('ride:deck');
 const thumb=await stick(side,0);
 await until(s=>s.deck.z*side>.51&&s.button==='dive',14,.1);
 await frame(1/30,4);
 const prior=await note('04-nadar');
 assert.equal(prior.button,'dive');
 assert.match(prior.hint,/Caminhe de um bordo/);
 assert.ok(prior.deck.roll*side>.001);
 const jump=await xy('#jump');
 await touch('touchStart',[thumb,jump]);await touch('touchEnd');
 const at=await e(()=>window.readBoat());
 assert.equal(at.time,prior.time);
 assert.ok(!at.stick.includes('on'));
 await frame(1/12);
 const released=await note('05-salto');
 if(released.helm!==null){await frame(.12,11);await note('06-nado')}
 assert.equal(released.helm,null,'Nadar must release the helm even if both fingers lift before the next frame');
 assert.equal(released.mode,'jump');
 assert.ok(released.sway*side<0);
 await until(s=>s.mode==='swim',22,.09);
 await frame(.115,4);
 const swimming=await note('06-nado');
 assert.notEqual(swimming.hint,prior.hint,'deck instructions must leave the HUD when swimming');
 await use('shore:return');
 await until(s=>s.edge===4&&s.button==='climb',56,.083);
 await note('07-subir');
 await tap('#jump');await frame(.07);
 await until(s=>s.helm===4,20,.1);
 await frame(.12,3);
 const end=await note('08-reembarque');
 assert.equal(end.mode,'ground');assert.ok(end.climbs>=1&&end.swum>.4);
 assert.equal(end.deck.active,false);assert.equal(end.camera,false);
 assert.deepEqual(errors,[]);console.log('PASS',build,viewport,side);
} catch(err){
 try{await note('erro')}catch{}
 console.error(err);process.exitCode=1;
} finally{await browser.close()}
