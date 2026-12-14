// Run against the real game on loopback. Each alternative starts in a
// fresh isolated visit, before the same shopper leaves the bread stand.
// The clock advances only between inputs. No NPC, mission or save edits.
// node tools/check_street_passage.mjs [--webkit] [--bump] [--shore] --url=http://127.0.0.1:4173 [--shots=path]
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
async function note(name){
 const state=await p.evaluate(()=>{
  const g=window.__gta,h=g.residents(),r=h.agents.find(a=>a.id===164),m=g.traversal(),a=g.actions();
  return {time:m.time,pos:{...g.player.pos},playerY:m.y,mode:m.mode,exchange:m.exchange,sub:document.querySelector('#sub').hidden?null:document.querySelector('#subt').textContent,
    contacts:h.contact,r,d:r&&Math.hypot(g.player.pos.x-r.x,g.player.pos.z-r.z),view:g.camera(),
    visible:a.receiver,choices:a.candidates.map(c=>c.id),hint:document.querySelector('#switch-action').dataset.preview,
    footprints:g.tracks()};
 });
 events.push({name,...state});
 console.log(name,JSON.stringify([state.time,state.pos,state.mode,state.exchange,state.contacts?.count,state.r?.job,state.choices,state.hint,state.footprints?.active]));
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
 await p.evaluate(shore=>{
  const g=window.__gta;
  if(shore)g.teleport(-127.5,342.7,0);
  else g.teleport(-6.2082,43.9586,0);
  g.cam.yaw=0;g.cam.pitch=shore?.47:.22;g.cam.dist=shore?4.15:3.24;g.cam.idle=0;
  window.fixedStep();
 },shore);
 await advance(3);
 if(shore){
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
  console.log('NEAREST',nearest);
 }
 assert.deepEqual(errors,[]);
 console.log('STREET OK',JSON.stringify({shore,bump,errors}));
}catch(e){await note('99-erro').catch(()=>{});throw e}finally{await browser.close()}
