// Browser regression for the running vault and the back of an open door.
// The two independent takes stage a starting point once per location.
// All subsequent motion uses keyboard or touch events. No save or world edits.
// node tools/check_village_mobility.mjs --webkit --url=http://127.0.0.1:4173 [--shots=path]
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
p.setDefaultTimeout(180000);
p.on('pageerror',e=>errors.push(e.message));
await p.route('**/_vercel/insights/**',r=>r.fulfill({body:'',contentType:'application/javascript'}));
async function note(name){
 const f=await p.evaluate(()=>{
  const g=window.__gta,m=g.traversal(),v=g.village(),a=g.actions();
  return {time:m.time,pos:{...g.player.pos},heading:g.player.heading,motion:m.mode,vaults:m.vaults,jumps:m.jumps,climbs:m.climbs,
    y:m.y,grounded:m.grounded,view:g.camera(),home:v.location,open:v.open.includes(66),moving:v.moving,action:a.receiver,
    options:a.candidates.map(b=>b.id),banner:v.notice,roll:m.land};
 });
 events.push({name,...f});
 console.log(name,JSON.stringify(f));
 if(shots){
  writeFileSync(resolve(shots,'passos.json'),JSON.stringify(events,null,2));
  await p.screenshot({path:resolve(shots,name+'.jpg'),type:'jpeg',quality:94});
 }
 return f;
}
const frames=n=>p.evaluate(async n=>{while(n--)await new Promise(r=>requestAnimationFrame(r))},n);
const confirm=async()=>touch?await p.locator('#act').tap():await p.keyboard.press('e');
try{
 await p.goto(base.origin+'/?region=galilee&debug&dtmax=0.05&q=low&gl=1&fx=off',{waitUntil:'domcontentloaded'});
 await p.waitForFunction(()=>window.__gta?.village&&!document.querySelector('#go').disabled);
 if(touch)await p.locator('#visit').tap();else await p.locator('#visit').click();
 await p.waitForFunction(()=>window.__gta.visiting()&&window.__gta.residents().status==='ready');
 console.log('BUILD',await p.evaluate(()=>window.__gta.build),browser.version(),touch?'touch':'keyboard');
 await p.evaluate(touch=>{
  const g=window.__gta,canvas=document.getElementById('c');
  function key(code,on){
    window.dispatchEvent(new KeyboardEvent(on?'keydown':'keyup',{code,key:code==='Space'?' ':code.slice(3).toLowerCase(),bubbles:true,cancelable:true}));
  }
  let origin;
  function stick(phase,y){
   if(phase==='start'){
    const b=document.getElementById('joy').getBoundingClientRect();origin=[b.x+b.width/2,b.y+b.height/2];
   }
   const e=new Event('touch'+phase,{bubbles:true,cancelable:true});
   Object.defineProperty(e,'changedTouches',{value:[{identifier:51,clientX:origin[0],clientY:origin[1]-y}]});
   canvas.dispatchEvent(e);
  }
  const frame=()=>new Promise(r=>requestAnimationFrame(r));
  const start=run=>{
   if(touch){stick('start',0);stick('move',run?100:37)}
   else{if(run)key('ShiftLeft',true);key('KeyW',true)}
  };
  const stop=()=>{if(touch)stick('end',0);else{key('KeyW',false);key('ShiftLeft',false)}};
  const jump=()=>{if(touch)document.getElementById('jump').click();else{key('Space',true);key('Space',false)}};
  const walk=async point=>{
    const to=()=>[point.x-g.player.pos.x,point.z-g.player.pos.z];
    let d=Infinity;
    try{
     for(let n=0;n<70;n++){
      const [dx,dz]=to();
      d=Math.hypot(dx,dz);
      if(d<.139)break;
      g.cam.yaw=Math.atan2(dx,-dz);g.cam.pitch=.34;g.cam.idle=0;
      if(n===0)start(false);
      await frame();
     }
    }finally{stop()}
    await frame();await frame();await frame();
    return Math.hypot(...to());
  };
  async function face(look){
   const pos=g.player.pos;
   g.cam.yaw=Math.atan2(look.x-pos.x,pos.z-look.z);g.cam.idle=0;g.cam.pitch=.27;
   // A small physical step turns the player toward the latch. Moving the
   // camera alone leaves him facing his previous direction of travel.
   if(touch){stick('start',0);stick('move',14)}else start(false);
   try{
    for(let i=0;i<(touch?3:2);i++){
      await frame();
      if(g.actions().candidates.some(a=>a.id==='door:66'))break;
    }
   }finally{stop()}
   await frame();await frame();
  }
  window.mob={start,stop,jump,frame,walk,face};
 },touch);
 const yaw=2.950301;
 await p.evaluate(y=>{const g=window.__gta;g.teleport(8.445,38.522,y);g.cam.idle=0;g.cam.pitch=.18;g.cam.dist=4.1},yaw);
 await frames(5);
 const begin=await note('01-corrida');
 const track=await p.evaluate(async yaw=>{
   const g=window.__gta,{start,stop,jump,frame}=window.mob,tr=[];
   let sent=false;
   start(true);
   try{
    for(let n=0;n<48;n++){
     g.cam.idle=0;g.cam.yaw=yaw;
     const m=g.traversal(),h=g.player.pos;
     tr.push({t:m.time,x:h.x,z:h.z,y:m.y,jumps:m.jumps,ground:m.grounded,vault:m.vaulting,eye:m.followY,
       velocity:Math.hypot(m.vx,m.vz),camera:g.camera().inside});
     if(!sent&&h.z>38.94){jump();sent=true}
     if(sent&&m.vaults&&m.grounded)break;
     await frame();
    }
   }finally{stop()}
   return tr;
 },yaw);
 const finish=await note('02-aterrissagem');
 if(shots)writeFileSync(resolve(shots,'mureta.json'),JSON.stringify(track,null,2));
 assert.ok(track.some(s=>s.vault),'a corrida não acionou o apoio');
 assert.ok(track.every(s=>!s.camera),'a câmera passou por uma parede');
 assert.equal(finish.vaults,begin.vaults+1);assert.equal(finish.jumps,begin.jumps+1);
 assert.ok(finish.grounded&&finish.pos.z>40.55);
 await frames(8);
 const points=await p.evaluate(()=>{
   const g=window.__gta,h=g.village().homes.find(h=>h.id===66),b=h.plan;
   const c=Math.cos(b.rot),s=Math.sin(b.rot);
   function at(x,z){x+=h.gate.x;z+=b.d/2;return{x:b.x+c*x+s*z,z:b.z-s*x+c*z}}
   const outside=at(0,.62),center=at(0,-1.45),safe=at(.84,-1.45),behind=at(-1.2,-1.06);
   const yaw=Math.atan2(center.x-outside.x,outside.z-center.z);
   g.teleport(outside.x,outside.z,yaw);g.cam.pitch=.26;g.cam.dist=3.7;g.cam.idle=0;
   return {outside,center,safe,behind,leaf:at(-.729,-1.07)};
 });
 await frames(5);
 const walk=async point=>{
   const d=await p.evaluate(q=>window.mob.walk(q),point);
   assert.ok(d<.21,'distância restante '+d+' para '+JSON.stringify(point));
 };
 async function door(open,label){
  if(label!=='03-entrada'){
   // The open leaf is now perpendicular to the facade. Turn toward it.
   await p.evaluate(look=>window.mob.face(look),label==='06-puxador'?points.leaf:points.outside);
  }
  for(let i=0;i<8;i++){
   const a=await p.evaluate(()=>window.__gta.actions());
   if(a.receiver.id==='door:66')break;
   if(!a.candidates.some(c=>c.id==='door:66'))throw Error('Ação da porta ausente em '+label);
   if(touch)await p.locator('#switch-action').tap();else await p.keyboard.press('q');
   await frames(2);
  }
  const before=await note(label);
  assert.equal(before.action.id,'door:66');assert.equal(before.open,!open);
  await confirm();
  await p.waitForFunction(open=>{const h=window.__gta.village();return h.open.includes(66)===open&&!h.moving},open);
  await frames(3);
 }
 await door(true,'03-entrada');await walk(points.center);await walk(points.safe);
 await door(false,'04-patio');await walk(points.behind);await door(true,'05-canto');
 await door(false,'06-puxador');await walk(points.safe);await door(true,'07-livre');
 await walk(points.center);await walk(points.outside);
 const exit=await note('08-saida');
 assert.notEqual(exit.home,66);assert.equal(exit.open,true);
 assert.deepEqual(errors,[]);
 console.log('MOBILITY OK',JSON.stringify({vaults:finish.vaults,door:67,actions:5,errors}));
}catch(e){await note('99-erro').catch(()=>{});throw e}finally{await browser.close()}
