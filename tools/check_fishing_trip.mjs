// Real game on a loopback build, in an isolated browser context. No warp,
// injected quest state, automated purchases, accounts or existing saves.
// node tools/check_fishing_trip.mjs --webkit --chart [--pier] [--loan] --url=http://127.0.0.1:4173 [--shots=path]
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
import {mkdirSync} from 'node:fs';
import {resolve} from 'node:path';
const {chromium,webkit,devices}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_PATH||'playwright');
const option=name=>process.argv.find(v=>v.startsWith('--'+name+'='))?.slice(3+name.length);
const base=new URL(option('url')||'http://127.0.0.1:4173');
assert.ok(base.protocol==='http:'&&['127.0.0.1','localhost','[::1]'].includes(base.hostname));
const folder=option('shots');
if(folder)mkdirSync(folder,{recursive:true});
const wk=process.argv.includes('--webkit'),touch=wk||process.argv.includes('--touch');
const browser=await (wk?webkit:chromium).launch(wk?
  {executablePath:process.env.PLAYWRIGHT_WEBKIT_EXECUTABLE_PATH}:
  {executablePath:process.env.PLAYWRIGHT_EXECUTABLE_PATH,args:['--enable-unsafe-swiftshader','--use-angle=swiftshader','--ignore-gpu-blocklist']});
try{
 const p=await browser.newPage({...(touch?devices['iPhone 13']:{viewport:{width:720,height:405}}),deviceScaleFactor:touch?2:1});
 const errors=[];
 p.on('pageerror',error=>errors.push(error.message));
 await p.route('**/_vercel/insights/**',route=>route.fulfill({body:'',contentType:'application/javascript'}));
 const steps=n=>p.evaluate(async count=>{for(let i=0;i<count;i++)await new Promise(r=>requestAnimationFrame(r))},n);
 const shot=async name=>{if(folder)await p.screenshot({path:resolve(folder,name+'.jpg'),type:'jpeg',quality:92,timeout:130000})};
 console.log('ENGINE',wk?'WebKit':'Chromium',browser.version(),touch?'touch':'keyboard');
 await p.goto(base.origin+'/?region=galilee&q=low&gl=1&fx=off&debug&dtmax='+(wk?'0.12':'0.18'),{waitUntil:'domcontentloaded',timeout:160000});
 // The camera tracks the bearing. Propulsion and quest actions go through
 // the ordinary input layer. The thumbstick is synthetic on mobile.
 const tap=async (id,k)=>{if(!touch)return await p.keyboard.press(k); const b=await p.locator(id).boundingBox({timeout:7000});if(!b)throw Error('botão '+id);await p.touchscreen.tap(b.x+b.width*.5,b.y+b.height*.5)};
 const mark=async name=>{
  console.log('WAYPOINT',name,JSON.stringify(await p.evaluate(()=>{
    const g=window.__gta,m=g.traversal(),r=g.harbor().ride,z=g.basket();
    return {time:m.time,focus:document.activeElement?.id,meters:m.swum,p:g.player.pos,mode:m.mode,jumps:m.jumps,climbs:m.climbs,helm:r.helm,boat:r.fleet?.locations?.find(b=>b.id===r.helm),phase:r.phase,walk:r.walk,channel:r.fleet?.channel,auto:r.assisted,stage:z.stage,location:z.location,pick:z.goal,carrier:z.prop,acts:g.actions().candidates.map(c=>c.id),show:g.actions().receiver,steering:g.camera(),mark:g.navigation(),audio:g.audio()?.fishing}
  }))); await shot(name);
 };
 const wait=async(fn,arg,timeout=185000)=>await p.waitForFunction(fn,arg,{timeout:wk?timeout:Math.max(180000,timeout*4)});
 const confirm=async id=>{
   for(let i=0;i<8;i++){
    const [current,choices]=await p.evaluate(()=>[window.__gta.actions().receiver.id,window.__gta.actions().candidates.map(o=>o.id)]);
    if(current===id){await tap('#act','e');await steps(2);console.log('AFTER',id,await p.evaluate(()=>[window.__gta.basket().stage,window.__gta.actions().receiver.id,window.__gta.harbor().ride.helm]));return}
    if(!choices.includes(id))throw Error('fora do alcance '+id+' '+choices);
    await tap('#switch-action','q');await steps(2);
   }
   throw Error('foco '+id);
 };
 const navigate=async (point,stop,limit=30)=>{
  await p.evaluate(({point,stop,touch,limit})=>{
   const g=window.__gta,j=document.querySelector('#joy').getBoundingClientRect(),c=document.querySelector('#c');
   const begun=g.traversal().time;
   window.autonav=null;
   const keys=new Set();
   const key=(code,on)=>{if(keys.has(code)===on)return;
     if(on)keys.add(code);else keys.delete(code);
     window.dispatchEvent(new KeyboardEvent(on?'keydown':'keyup',{key:code==='Space'?' ':code.replace('Key','').toLowerCase(),code,bubbles:true,cancelable:true}));
   };
   function stick(type,x,y){
    const e=new Event('touch'+type,{bubbles:true,cancelable:true});
    Object.defineProperty(e,'changedTouches',{value:[{identifier:20,clientX:j.x+j.width/2+x,clientY:j.y+j.height/2+y}]});c.dispatchEvent(e);
   }
   if(touch)stick('start',0,0);
   function drive(forward,turn=0,run=false){
     if(touch){stick('move',turn*49,-forward*(run?82:40));return}
     key('KeyW',forward>.12);key('KeyS',forward<-.12);key('KeyA',turn<-.25);key('KeyD',turn>.25);key('ShiftLeft',run)
   }
   function done(result){drive(0);if(touch)stick('end',0,0);key('Space',false);window.autonav=result}
   let jumped=false;
   function frame(){
    const m=g.traversal(),r=g.harbor().ride,b=g.basket();
    const active=r.active,p=g.player.pos;
    const goal=typeof point==='string'?b.goal:point;
    if(!goal)return done('perdi o objetivo');
    const dx=goal.x-p.x,dz=goal.z-p.z,d=Math.hypot(dx,dz),yaw=Math.atan2(dx,-dz);
    const acts=g.actions().candidates;
    if(point==='pick'&&acts.some(o=>o.id==='basket:pick')||point==='give'&&acts.some(o=>o.id==='basket:give'))return done('ok');
    if(d<=stop&&typeof point!=='string')return done('ok');
    if(m.time-begun>limit)return done('tempo '+JSON.stringify({d,dx,dz,active,point,heading:r.heading,location:p}));
    if(active){
     const turn=r.fleet.locations.find(b=>b.id===r.helm)?.turn??0;
     const err=Math.atan2(Math.sin(yaw-r.heading),Math.cos(yaw-r.heading)),ahead=err-.23*turn;
     const push=Math.abs(err)<.48?(d>5?1:.55):0;
     drive(push,Math.max(-1,Math.min(1,ahead*2.35)),d>11&&Math.abs(err)<.17);
     g.cam.idle=0;g.cam.yaw=r.heading+.11;g.cam.pitch=.35;
    }else{
     g.cam.yaw=yaw;g.cam.idle=0;g.cam.pitch=.16;
     drive(d>2.1?1:.57,0,d>3.5);
     if(!jumped&&point.jump&&p.z>357.6){key('Space',true);key('Space',false);jumped=true}
    }
    requestAnimationFrame(frame);
   }
   frame();
  },{point,stop,touch:!!touch,limit});
  await wait(()=>window.autonav);const result=await p.evaluate(()=>window.autonav);
  if(result!=='ok')throw Error(result);
 };
 try{
  await wait(()=>window.__gta?.basket&&!document.querySelector('#go').disabled);
  await p.locator('#visit-lake').click({timeout:50000});
  await wait(()=>window.__gta.visiting());
  await steps(5);
  console.log('BUILD',await p.evaluate(()=>window.__gta.build));
  await mark('02-cais');
  const chart=process.argv.includes('--chart');
  const checkPin=async expected=>{
    if(!chart)return;
    await steps(2);
    const mark=await p.evaluate(()=>window.__gta.navigation());
    assert.equal(mark?.label??null,expected);
  };
  const click=async query=>touch?await p.locator(query).tap({timeout:30000}):await p.locator(query).click({timeout:30000});
  if(process.argv.includes('--pier')){
    await wait(()=>window.__gta.residents().status==='ready');
    async function chartPier(label,title){
      if(!chart)return;
      await click('#mapbtn');await click('#worldmap-vessels');
      const row=p.locator('.map-fleet .map-pier').filter({hasText:label});
      assert.equal(await row.count(),1);
      if(touch)await row.tap();else await row.click();
      assert.equal(await row.getAttribute('aria-pressed'),'true');await shot(title);
      await click('#worldmap-close');await checkPin(label);
    }
    await chartPier('Embarque · Poente','02a-vaga');
    await wait(()=>window.__gta.actions().receiver.id==='ride:pier-0');
    await confirm('ride:pier-0');
    await wait(()=>window.__gta.harbor().ride.walk?.elapsed>1.35);
    await mark('02b-passarela');
    await wait(()=>window.__gta.harbor().ride.phase==='channel');
    await checkPin(null);await mark('02c-amarras');
    assert.equal(await p.evaluate(()=>window.__gta.actions().receiver.id),'ride:assist');
    await confirm('ride:assist');
    await wait(()=>window.__gta.harbor().ride.fleet.channel?.fraction>.21);
    await confirm('ride:hold');await steps(6);
    const stopped=await p.evaluate(()=>window.__gta.harbor().ride.fleet.channel);
    assert.ok(stopped.fraction>.18&&stopped.fraction<.78);assert.equal(stopped.stage,'stopped');
    await mark('02d-pausa');
    await confirm('ride:assist');
    await wait(()=>window.__gta.harbor().ride.phase==='free');
    await steps(2);await mark('02e-livre');
    assert.equal(await p.evaluate(()=>window.__gta.harbor().ride.helm),0);
    await tap('#jump','Space');await steps(1);await mark('02f-pulo');
    await wait(()=>{const g=window.__gta,m=g.traversal();return m.grounded&&m.jumps>0&&g.harbor().ride.helm===0});
    await chartPier('Canal · Poente','02g-retorno');
    await confirm('ride:moor');await steps(2);await confirm('ride:assist');
    await wait(()=>window.__gta.harbor().ride.walk?.back);
    await steps(10);await mark('02h-volta');
    await wait(()=>!window.__gta.harbor().ride.active);
    const end=await p.evaluate(()=>{const g=window.__gta;return {pos:{...g.player.pos},mode:g.traversal().mode,focus:g.actions().receiver.id}});
    assert.ok(Math.hypot(end.pos.x+4.48,end.pos.z-355.04)<.08);assert.equal(end.mode,'ground');
    await checkPin(null);await mark('02i-cais');console.log('PIER OK',end);
  }
  if(chart){
    await wait(()=>window.__gta.residents().portraits.includes('pescador'));
    await click('#mapbtn');await click('#worldmap-vessels');
    const lead='.map-fleet .map-fishing button';
    assert.match(await p.locator(lead).innerText(),/Encontre o pescador/);
    await click(lead);
    assert.equal(await p.locator(lead).getAttribute('aria-pressed'),'true');
    await shot('02-rumo');await click('#worldmap-close');await checkPin('Pescador do cais');
  }
  await navigate({x:-3.65,z:365.4,jump:true},.68);
  await mark('03-agua');
  await navigate({x:-22.15,z:362.72},.45);
  await p.evaluate(()=>{const g=window.__gta;g.cam.yaw=-.23;g.cam.idle=0;g.cam.pitch=.124});
  await wait(()=>window.__gta.actions().candidates.some(a=>a.id==='basket:help'));
  await mark('04-pesca');await confirm('basket:help');
  await wait(()=>window.__gta.basket().stage==='accepted');
  await checkPin('Cesto de junco');await mark('05-pedido');
  const r=-.87,side=-1,u=-.4,f=side*(1.08*.94+.79),s=Math.sin(r),c=Math.cos(r);
  await navigate({x:-33+c*u+s*f,z:367-s*u+c*f},.31);
  await p.evaluate(a=>{let g=window.__gta;g.cam.yaw=a;g.cam.idle=0},Math.atan2(-s*side,c*side));
  await steps(4);await mark('06-barco');
  if(!touch&&chart)assert.equal(await p.evaluate(()=>document.activeElement.closest('#hud button')?.id??null),null,
    'movement after map must release HUD button before climbing');
  await tap('#jump','Space');await steps(7);
  await wait(()=>window.__gta.harbor().ride.helm===6,null,65000);await mark('07-leme');
  await navigate('pick',0,33);await mark('08-cesto');
  await confirm('basket:pick');await wait(()=>window.__gta.basket().stage==='returned',null,18000);await wait(()=>window.__gta.basket().location==='deck'&&!window.__gta.basket().moving);
  await checkPin('Pescador');await mark('09-conves');
  await navigate('give',0,42);await mark('10-entrega');await confirm('basket:give');
  await wait(()=>window.__gta.basket().stage==='completed'&&!window.__gta.basket().moving);await checkPin(null);await mark('11-fim');
  const proof=await p.evaluate(()=>{
   const g=window.__gta,m=g.traversal(),r=g.harbor().ride;
   return {stage:g.basket().stage,prop:g.basket().location,pilot:r.helm,metres:r.fleet.locations.find(f=>f.id===6)?.distance,swam:m.swum,climbed:m.climbs,jumped:m.jumps};
  });
  assert.equal(proof.stage,'completed');assert.equal(proof.prop,'stern');assert.equal(proof.pilot,6);
  assert.ok(proof.metres>33&&proof.swam>25&&proof.climbed>0&&proof.jumped>0);
  await p.reload({waitUntil:'domcontentloaded',timeout:160000});await wait(()=>window.__gta?.visiting&&!document.querySelector('#go').disabled);
  await p.locator('#visit-lake').click({timeout:34000});
  await wait(()=>window.__gta.visiting()&&window.__gta.basket().stage==='completed');await steps(7);await mark('12-depois');
  if(process.argv.includes('--loan')){
    // The basket persists. The player must earn the prompt by approaching the
    // owner again on this fresh visit. No injected pose, inventory or consent.
    if(chart){
      await click('#mapbtn');await click('#worldmap-vessels');
      await p.locator('#worldmap-boat-search').fill('leme junco');
      const row='.map-lender-controls button[aria-describedby="worldmap-fisher-help"]';
      await click(row);assert.equal(await p.locator(row).getAttribute('aria-pressed'),'true');
      assert.match(await p.locator('#worldmap-fisher-help').innerText(),/Pedir o leme/);
      assert.equal(await p.locator('#worldmap-walk').isVisible(),false);
      await shot('12a-mapa');await click('#worldmap-close');await checkPin('Pescador · Junco');
    }
    const offer=async id=>await wait(id=>window.__gta.actions().candidates.some(a=>a.id===id),id,47000);
    await navigate({x:-3.65,z:365.4,jump:true},.68);
    await navigate({x:-22.15,z:362.72},.45);
    await navigate({x:-22.16,z:359.96},.43);
    await offer('loan:ask-5');await mark('13-pescador');
    assert.equal(await p.evaluate(()=>window.__gta.actions().receiver.id),'crew:5');
    assert.equal(await p.locator('#switch-action').getAttribute('data-preview'),'Pedir o leme');
    await confirm('loan:ask-5');
    await wait(()=>window.__gta.harbor().ride.fleet.locations.some(a=>a.id===5&&a.anchored));
    await mark('14-palavra');
    const yaw=.49,c=Math.cos(yaw),s=Math.sin(yaw),across=1.08*.92+.84;
    await navigate({x:-22.4-.43*c+s*across,z:356.38+.43*s+c*across},.24);
    await p.evaluate(y=>{const g=window.__gta;g.cam.yaw=-y;g.cam.idle=0},yaw);
    await steps(3);await mark('15-lateral');
    await wait(()=>window.__gta.traversal().button==='climb',null,24000);
    await tap('#jump','Space');
    await wait(()=>window.__gta.harbor().ride.helm===5,null,46000);await mark('16-popa');
    await navigate({x:-16.45,z:357.78},.96,20);
    await wait(()=>window.__gta.actions().candidates.some(a=>a.id.startsWith('shore:off-')),null,56000);
    const off=await p.evaluate(()=>window.__gta.actions().candidates.find(a=>a.id.startsWith('shore:off-')).id);
    await mark('17-assumir');
    if(chart){
      await click('#mapbtn');
      await p.locator('#worldmap-fisher-help').waitFor({state:'visible',timeout:30000});
      assert.match(await p.locator('#worldmap-fisher-help').innerText(),/Devolver o leme/);
      await shot('17a-passeio');await click('#worldmap-close');await steps(3);
    }
    await confirm(off);
    await wait(()=>!window.__gta.harbor().ride.active&&window.__gta.traversal().wet);
    await offer('loan:return-5');await mark('18-devolver');
    await confirm('loan:return-5');await steps(3);await mark('19-agradecer');
    await offer('loan:ask-5');
    const handoff=await p.evaluate(()=>{
      const g=window.__gta,r=g.harbor().ride,m=g.traversal(),f=r.fleet.locations.filter(b=>b.id===5);
      return {crew:f.length,metres:f[0]?.distance,anchored:f[0]?.anchored,swam:m.swum,climbed:m.climbs,
        helm:r.helm,basket:g.basket().location,stage:g.basket().stage,requests:g.actions().candidates.map(a=>a.id)};
    });
    assert.ok(handoff.crew===1&&handoff.metres>3&&handoff.swam>20&&handoff.climbed>=1&&handoff.anchored);
    assert.equal(handoff.helm,null);assert.equal(handoff.stage,'completed');assert.equal(handoff.basket,'stern');
    assert.ok(!handoff.requests.includes('loan:return-5'));proof.loan=handoff;
  }
  assert.deepEqual(errors,[]);console.log('VOLTA OK',JSON.stringify(proof));
 }catch(e){await mark('99-erro');throw e}
}finally{await browser.close()}
