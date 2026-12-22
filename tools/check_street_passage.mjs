// Run against the real game on loopback. Each alternative starts in a
// fresh isolated visit, before the same shopper leaves the bread stand.
// The clock advances only between inputs. No NPC, mission or save edits.
// node tools/check_street_passage.mjs [--webkit] [--voiced] [--bump] [--shore] [--bench] [--stand] [--pier-edge] --url=http://127.0.0.1:4173 [--shots=path]
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
import {mkdirSync,writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
const {chromium,webkit}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_PATH||'playwright');
const option=k=>process.argv.find(s=>s.startsWith('--'+k+'='))?.slice(k.length+3);
const base=new URL(option('url')??'http://127.0.0.1:4173');
assert.ok(base.protocol==='http:'&&['127.0.0.1','localhost','[::1]'].includes(base.hostname));
const wk=process.argv.includes('--webkit'),touch=wk||process.argv.includes('--touch'),shots=option('shots');
const bump=process.argv.includes('--bump'),shore=process.argv.includes('--shore');
const bench=process.argv.includes('--bench'),stand=process.argv.includes('--stand'),pier=process.argv.includes('--pier-edge');
assert.ok(Number(bump)+Number(shore)+Number(bench)+Number(pier)<=1);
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
 window.fixedStep=()=>{
  if(tick===null){
   tick=realNow();
   for(const q of queue.values())if(q.live!=null)cancel(q.live);
  }
  tick+=1000/15;
  const frame=queue;queue=new Map();
  for(const q of frame.values())q.callback(tick);
 };
});
async function advance(n=1){
 for(let i=0;i<n;i++)await p.evaluate(()=>window.fixedStep());
}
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
  if(on)await p.keyboard.down('w');else await p.keyboard.up('w');
  return;
 }
 await p.evaluate(on=>{
  const box=document.getElementById('joy').getBoundingClientRect();
  const stick=(phase,y)=>{
   const e=new Event('touch'+phase,{bubbles:true,cancelable:true});
   Object.defineProperty(e,'changedTouches',{value:[{identifier:55,clientX:box.left+box.width/2,clientY:box.top+box.height/2-y}]});
   document.querySelector('#c').dispatchEvent(e);
  };
  if(on){stick('start',0);stick('move',43)}else stick('end',0);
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
async function note(name){
 const state=await p.evaluate(()=>{
  const g=window.__gta,h=g.residents(),r=h.agents.find(a=>a.id===164),m=g.traversal(),a=g.actions();
  return {time:m.time,pos:{...g.player.pos},playerY:m.y,mode:m.mode,exchange:m.exchange,speech:g.courtesy?.(),sub:document.querySelector('#sub').hidden?null:document.querySelector('#subt').textContent,
    contacts:h.contact,r,d:r&&Math.hypot(g.player.pos.x-r.x,g.player.pos.z-r.z),view:g.camera(),
    visible:a.receiver,choices:a.candidates.map(c=>c.id),hint:document.querySelector('#switch-action').dataset.preview,
    bench:g.markets().bench,period:g.village().period,seat:m.pose?.seated,climbs:m.climbs,jumps:m.jumps,footprints:g.tracks()};
 });
 events.push({name,...state});
 console.log(name,JSON.stringify([state.time,state.pos,state.mode,state.exchange,state.contacts?.count,state.r?.job,state.choices,state.hint,state.footprints?.active,state.bench?.stage,state.seat,state.period]));
 if(shots){
  writeFileSync(resolve(shots,'trajeto.json'),JSON.stringify(events,null,2));
  await p.screenshot({path:resolve(shots,name+'.jpg'),type:'jpeg',quality:95,timeout:40000});
 }
 return state;
}
try{
 await p.goto(base.origin+'/?region=galilee&debug&dtmax=0.066666667&q=low&gl=1&fx=off',{waitUntil:'domcontentloaded'});
 await p.waitForFunction(()=>window.__gta?.village&&!document.querySelector('#go').disabled);
 await p.locator('#visit').click();
 await p.waitForFunction(()=>window.__gta.visiting()&&window.__gta.residents().status==='ready');
 console.log('BUILD',await p.evaluate(()=>window.__gta.build),browser.version(),touch?'touch':'keyboard');
 await p.evaluate(({shore,bench,pier})=>{
  const g=window.__gta;
  if(bench)g.teleport(-4.2048520573,37.695439094,1.47565833735);
  else if(pier)g.teleport(-7.678,360.36,Math.PI/2);
  else if(shore)g.teleport(-127.5,342.7,0);
  else g.teleport(-6.2082,43.9586,0);
  g.cam.yaw=bench?.70:pier?Math.PI/2:0;g.cam.pitch=shore?.47:bench?.14:.22;g.cam.dist=shore?4.15:bench?3.08:3.24;g.cam.idle=0;
  window.fixedStep();
 },{shore,bench,pier});
 await advance(3);
 if(bench){
  const at=await note('01-banco');
  assert.equal(at.period,'morning');assert.equal(at.bench,null);
  await select('station:65');await touchButton('#act','e');await advance(2);
  const begin=await note('02-despedir');assert.equal(begin.period,'sunset');assert.equal(begin.bench?.id,65);
  let lowered=false;
  for(let i=0;i<88;i++){
   const b=await p.evaluate(()=>{window.fixedStep();return window.__gta.markets().bench});
   if(b?.stage==='lower'&&b.weight>.34&&!lowered){await note('03-abaixar');lowered=true}
   if(b?.stage==='sit')break;
  }
  await advance(7);
  const sat=await note('04-descanso');
  assert.ok(lowered);assert.equal(sat.bench?.stage,'sit');assert.equal(sat.seat,1);
  assert.equal(sat.period,'sunset');assert.equal(sat.visible.id,'bench:leave');
  assert.ok(!sat.choices.includes('station:65'));assert.ok(!sat.view.inside);
  await p.keyboard.press('p');await advance(2);
  await p.evaluate(()=>{const c=window.__gta.cam;c.yaw=2.35;c.pitch=.063;c.dist=2.74});
  await advance(3);
  const look=await note('05-sentado');assert.equal(look.time,sat.time);assert.equal(look.seat,1);
  await p.keyboard.press('p');await advance(3);
  if(stand)await touchButton('#act','e');else await touchButton('#jump','Space');
  await advance(stand?3:2);const up=await note('06-levantar');assert.ok(up.seat<1);
  // Interact dispatches after movement. At 15 Hz the usual rise needs
  // another eight frames (0.48 s) after the tap. The jump path starts earlier.
  await advance(stand?6:5);const ready=await note(stand?'07-livre':'07-salto');
  assert.equal(ready.bench,null);assert.equal(ready.seat,0);assert.equal(ready.period,'sunset');
  assert.equal(ready.jumps,sat.jumps+Number(!stand));
  if(!stand)assert.ok(['jump','fall'].includes(ready.mode));
  await advance(16);
  const end=await note('08-em-pe');assert.equal(end.mode,'ground');assert.equal(end.period,'sunset');
 }else if(pier){
  const s=await note('01-lago');assert.equal(s.mode,'swim');await walking(true);
  for(let i=0;i<39;i++){
    const x=await p.evaluate(()=>{window.fixedStep();return window.__gta.player.pos.x});
    if(x>-5.68)break;
  }
  await walking(false);await advance(2);
  const near=await note('02-apoio');assert.equal(near.mode,'swim');
  await touchButton('#jump','Space');await advance(5);
  const arms=await note('03-bracos');assert.equal(arms.mode,'climb');
  await advance(8);await note('04-pes');
  await advance(14);const top=await note('05-cais');assert.equal(top.mode,'ground');
  assert.equal(top.climbs,s.climbs+1);assert.ok(Math.abs(top.playerY-.61)<.028);
  assert.ok(!top.view.inside);
 }else if(shore){
  const s=await note('01-raso');
  assert.ok(s.playerY<0);
  await walking(true);
  for(let n=0;n<105;n++){
   const z=await p.evaluate(()=>{window.fixedStep();return window.__gta.player.pos.z});
   if(z<333.85)break;
  }
  await walking(false);await advance(2);
  const walk=await note('02-areia');
  const wet=walk.footprints.recent.filter(a=>Math.max(a.back,a.front)>.075).sort((a,b)=>b.age-a.age);
  assert.ok(wet.length>=2&&walk.footprints.batches===1);
  for(let i=1;i<wet.length;i++)assert.notEqual(wet[i].left,wet[i-1].left);
  const photo=async label=>{
   await p.keyboard.press('p');await advance(2);
   await p.evaluate(()=>{
    const btn=document.querySelector('#photo-mode .hide-player');
    if(btn.closest('#photo-mode').hidden)throw Error('Modo foto ausente');
    btn.click();const cam=window.__gta.cam;cam.pitch=1.2;cam.dist=1.2;cam.yaw=Math.PI;
   });
   await advance(2);
   return note(label);
  };
  // Inspect the rendered result too. Physics can place a correct sequence
  // of feet while a transparent material leaves the sand unchanged.
  const sample=async()=> (await p.screenshot({type:'png',timeout:40000})).toString('base64');
  const paused=await photo('03-pegadas');
  const damp=await sample();
  assert.equal(paused.time,walk.time);
  await p.keyboard.press('p');await advance(49);
  const dry=await photo('04-seca');assert.equal(dry.footprints.active,0);
  assert.deepEqual(dry.view.pos,paused.view.pos);
  const contrast=await p.evaluate(async shots=>{
   const ctx=document.createElement('canvas').getContext('2d',{willReadFrequently:true});
   const arrays=[];
   for(const encoded of shots){
    const data=Uint8Array.from(atob(encoded),ch=>ch.charCodeAt(0));
    const image=await createImageBitmap(new Blob([data],{type:'image/png'}));
    const w=ctx.canvas.width=image.width,h=ctx.canvas.height=image.height;
    ctx.drawImage(image,0,0);image.close();
    arrays.push(ctx.getImageData(Math.floor(w*.37),Math.floor(h*.14),Math.floor(w*.26),Math.floor(h*.53)).data);
   }
   const [wet,dry]=arrays;
   let darker=0;
   for(let i=1;i<wet.length;i+=4)if(dry[i]-wet[i]>=15)darker++;
   return darker/(wet.length/4);
  },[damp,await sample()]);
  console.log('WET CONTRAST',contrast);
  assert.ok(contrast>.01&&contrast<.29,'Weak or excessive wet footprints in the unobstructed centre strip');
 }else{
  const s=await note('01-padaria');
  assert.ok(s.r?.visible&&s.choices.includes('passage:164'));
  assert.equal(s.visible.id,'resident:164');assert.equal(s.contacts.count,0);
  if(!bump){
   assert.equal(s.hint,'Passagem');
   await touchButton('#switch-action','q');await advance(2);
   const choice=await note('02-escolha');assert.equal(choice.visible.id,'passage:164');
   await touchButton('#act','e');await advance(3);
   const greeting=await note('03-pedido');
   assert.equal(greeting.exchange?.line,'Com licença, posso passar?');
   assert.equal(greeting.sub,greeting.exchange.line);
   await advance(20);
   const aside=await note('04-espaco');assert.equal(aside.exchange?.speaker,'Viajante');
   assert.equal(aside.exchange.line,aside.sub);
   assert.ok(Math.abs(aside.r.x-s.r.x)>.70);
  }
  await walking(true);
  let nearest=Infinity,found=null;
  for(let i=0;i<37;i++){
   const f=await p.evaluate(()=>{
    window.fixedStep();
    const g=window.__gta,r=g.residents().agents.find(r=>r.id===164),p=g.player.pos;
    return {d:r&&Math.hypot(p.x-r.x,p.z-r.z),contact:g.traversal().exchange,z:p.z};
   });
   nearest=Math.min(nearest,f.d??Infinity);
   if(bump&&f.contact){found=f.contact;break}
   if(f.z<s.pos.z-3.7)break;
  }
  await walking(false);await advance(2);
  const end=await note(bump?'02-esbarrao':'05-passei');
  if(bump){
    assert.equal(found?.line,'Desculpe o esbarrão.');assert.equal(end.contacts.count,1);
    await advance(21);
    const answer=await note('03-resposta');
    assert.equal(answer.exchange?.speaker,'Viajante');
    assert.equal(answer.exchange.line,'Tudo bem. A feira está cheia.');
    assert.equal(answer.sub,answer.exchange.line);assert.equal(answer.contacts.count,1);
  }else{
    assert.ok(end.pos.z<s.pos.z-3.4);assert.equal(end.contacts.count,0);
    assert.ok(nearest>.7);
  }
  if(process.argv.includes('--voiced')){
    const [ask,answer]=events.filter(e=>e.exchange).slice(0,2);
    for(const e of [ask,answer]){
      const sound=e.speech.voice;
      assert.equal(sound?.ready,true);assert.equal(sound?.error,null);
      assert.equal(sound.dropped,0);assert.equal(sound.key,e.speech.last);
      assert.equal(e.sub,e.exchange.line);
    }
    assert.equal(ask.speech.last,bump?'hero.oops':'hero.pass');
    assert.equal(answer.speech.voice.played,2);
    if(bump)assert.match(answer.speech.last,/^(man|woman)\.fair$/);
    console.log('Vozes',ask.speech.last,answer.speech.last);
  }
  console.log('NEAREST',nearest);
 }
 assert.deepEqual(errors,[]);
 console.log('STREET OK',JSON.stringify({shore,bump,bench,stand,pier,errors}));
}catch(e){await note('99-erro').catch(()=>{});throw e}finally{await browser.close()}
