// node tools/check_riding.mjs --url=http://127.0.0.1:4280 [--webkit] [--desktop] [--left] [--walk] [--cancel] [--shots=dir]
// A single optional starting position. Only game controls after that point.
import assert from 'node:assert/strict';
import {writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {option,base,shots,browser,p,touch,errors,touchButton,walking} from './travel_inputs.mjs';
const events=[],id='fauna:92471:-1:0:donkey:0',step=Number(option('dt')??.11);
const chart=process.argv.includes('--map');
const left=process.argv.includes('--left'),walk=process.argv.includes('--walk'),cancel=process.argv.includes('--cancel');
let q,frames=0,covered=0,hidden=0,mounted=0,issues=[],build;
const limits={hand:0,foot:0,peak:0};
const angle=(a,b)=>Math.atan2(b.x-a.x,a.z-b.z);
const distance=(a,b)=>Math.hypot(a.x-b.x,a.z-b.z);
async function advance(n=1,dt=step){
 for(let i=0;i<n;i++){
  q=await p.evaluate(({dt,id})=>{
    const g=window.__gta;
    window.fixedStep(dt);
    const m=g.traversal(),a=g.actions(),r=g.rider(),f=g.fauna();
    return {pos:{...g.player.pos,y:m.y},heading:g.player.heading,yaw:g.cam.yaw,speed:g.player.speed,time:m.time,
      mode:m.mode,view:g.camera(),visible:m.visible,foot:m.footing,route:g.route().cruise,pin:g.navigation(),
      notice:document.querySelector('#notice')?.textContent,shown:a.shown,action:a.receiver,choices:a.candidates.map(c=>c.id),r,animal:f.visible.find(a=>a.id===id),
      sound:g.audio(),brake:document.querySelector('#jump')?.dataset.mode};
  },{dt,id});
  const {r,visible,view}=q;
  frames++;covered+=Number(view.inside);hidden+=Number(!visible);
  limits.peak=Math.max(limits.peak,r.signedSpeed);
  if(r.mount===1&&r.phase==='ride'){
    mounted++;assert.ok(r.visual.active);
    limits.hand=Math.max(limits.hand,r.visual.handError);limits.foot=Math.max(limits.foot,r.visual.footError);
    assert.ok(distance(q.pos,q.animal)<.00001,'Animal lost contact with player');
  }
  if((!visible||view.inside)&&issues.length<5)issues.push(q);
  if(r.active)assert.ok(q.choices.every(s=>s.startsWith('mount:')),'Action conflicts while riding');
 }
 return q;
}
async function note(name){
 if(!q)return;
 const {r,visible,view,pos}=q;
 events.push({name,...q});
 console.log(name,frames,pos.x.toFixed(2),pos.z.toFixed(2),r.phase,r.mount.toFixed(2),q.action.id,r.reason,view.inside,visible);
 if(shots){
   writeFileSync(resolve(shots,'trajeto.json'),JSON.stringify({build,touch,frames,covered,hidden,mounted,issues,limits,events},null,2));
   await p.screenshot({path:resolve(shots,name+'.jpg'),type:'jpeg',quality:94});
 }
}
async function act(id){
 for(let n=0;q.action.id!==id;n++){
   assert.ok(n<12&&q.choices.includes(id),'Missing '+id+' in '+q.choices.join());
   await touchButton('#switch-action','q');await advance(2,.06);
 }
 assert.equal(q.shown.id,id);
 await touchButton('#act','e');await advance(2,.055);
 console.log('Input',id,q.r.phase,q.r.side,q.action.id,q.notice||'');
 if(id.startsWith('mount:ride:'))assert.ok(q.r.active,'Mount declined after revalidation');
}
async function back(on){
 if(!touch){await p.keyboard[on?'down':'up']('s');return}
 await p.evaluate(on=>{
   const box=document.querySelector('#joy').getBoundingClientRect();
   const move=(phase,dy)=>{
     const e=new Event('touch'+phase,{bubbles:true,cancelable:true});
     Object.defineProperty(e,'changedTouches',{value:[{identifier:62,clientX:box.left+box.width/2,clientY:box.top+box.height/2+dy}]});
     document.querySelector('#c').dispatchEvent(e);
   };
   if(on){move('start',0);move('move',58)}else move('end',0);
 },on);
}
async function waypoint(label,follow){
 const second=label==='Voltar ao jumento';
 const click=async selector=>{
   const loc=p.locator(selector);
   await loc.waitFor({state:'visible',timeout:9000});
   await loc.evaluate(e=>e.scrollIntoView({block:'center',behavior:'instant'}));
   if(touch)await touchButton(selector,'');
   else await loc.evaluate(e=>e.click());
 };
 await click('#mapbtn');await click('#worldmap-nearby');
 const input=p.locator('#worldmap-nearby-search');
 if(await input.isVisible())await input.fill('montaria');
 const row=p.locator('button[id^=worldmap-poi-]:visible').filter({hasText:label}).first();
 await row.waitFor({state:'visible',timeout:6000});
 await row.evaluate(e=>e.scrollIntoView({block:'center',behavior:'instant'}));
 await note(second?'12-lembranca':'00-caminho');
 await click('#'+await row.getAttribute('id'));await advance(2,.058);
 assert.equal(q.pin.label,label);
 if(!follow){await click('#worldmap-close');await advance(2,.064);return}
 for(let i=0;i<120&&!await p.locator('#worldmap-walk').isVisible();i++)await advance(1,.08);
 await click('#worldmap-walk');await advance(1,.08);
 for(let i=0;i<110&&q.route==='moving';i++)await advance(1,.13);
 await advance(3,.09);await note(second?'13-de-volta':'00-destino');
 assert.equal(q.route,'arrived');
}
const look=async(yaw,pitch=.17,dist=touch?5.2:4.4)=>p.evaluate(c=>Object.assign(window.__gta.cam,c),{yaw,pitch,dist,idle:0});
try{
 const url=new URL(base);url.search='?region=galilee&debug&gl=1&fx=off&q=low&dtmax=.25';
 await p.goto(url.href,{waitUntil:'domcontentloaded'});
 await p.waitForFunction(()=>window.__gta?.rider&&!document.querySelector('#go').disabled);
 await p.locator('#visit').click();
 await p.waitForFunction(()=>window.__gta.visiting()&&window.__gta.residents().status==='ready'&&window.__gta.fauna().status==='ready');
 build=await p.evaluate(()=>window.__gta.build);
 await advance(3);
 console.log('build',build,touch,q.animal,q.r.saddles,q.r.visual);
 assert.ok(q.animal&&q.r.saddles.includes(id));
 if(chart){
   await note('00-inicio');await waypoint('Montar jumento',true);
 }else if(!walk){
   const a=q.animal,h=a.heading,d=(left?-1:1)*1.38;
   await p.evaluate(([x,z,heading])=>window.__gta.teleport(x,z,heading),[a.x+Math.cos(h)*d,a.z+Math.sin(h)*d,h-Math.sign(d)*Math.PI/2]);
 }else{
   await note('00-praca');await walking(true);
   for(let k=0;k<90&&distance(q.pos,q.animal)>1.5;k++){
     await look(angle(q.pos,q.animal));await advance(1,.068);
   }
   await walking(false);
   await look(angle(q.pos,q.animal));
 }
 await advance(5,.08);await note('01-encontro');
 await act('mount:ride:'+id);
 const flank=q.animal.heading+(q.r.side===1?-1:1)*Math.PI*.38;
 await look(flank,.12,3.3);
 let middle=false,end=false;
 for(let k=0;k<80&&q.r.phase!=='ride';k++){
   await advance();
   if(!middle&&q.r.mount>.33){await note('02-apoio');middle=true;}
   if(!end&&q.r.mount>.69){await note('03-sela');end=true;}
   if(cancel&&q.r.mount>.45&&q.r.interrupted===0){
     await act('mount:cancel');
     for(let n=0;n<50&&q.r.active;n++)await advance();
     assert.equal(q.r.phase,'foot');await advance(7);await look(flank);await advance(3);await note('03-volta');
     await act('mount:ride:'+id);
   }
 }
 assert.equal(q.r.phase,'ride');
 await advance(3);await note('04-montado');
 await look(q.heading+Math.PI,.06,3.75);await advance(4);await note('05-frente');
 if(process.argv.includes('--tree')){
   // Fix the lens at the angle where the original olive bark obscured
   // the left half of the view. Do not move either actor for the test.
   await look(1.95096421669,.06,3.75);await advance(7,.075);await note('05-oliveira');
 }
 const target={x:-29,z:54};
 await look(angle(q.pos,target));await advance(2);await walking(true);
 for(let n=0;n<130&&distance(q.pos,target)>2.1;n++){
   if(n%5===0)await look(angle(q.pos,target));
   await advance();
   if(n===13)await note('06-trote');
   if(n%25===24)console.log('Move',n,q.r.signedSpeed,q.r.blocked,q.r.reason,q.pos);
 }
 await touchButton('#jump','Space');await advance(9);await note('07-freio');
 await walking(false);await advance(5);
 assert.ok(Math.abs(q.r.signedSpeed)<.001&&q.r.stops===1);
 assert.ok(q.r.metres>8,'Very little travel');
 assert.ok(limits.peak>2.4,'Did not reach a trot');
 assert.equal(q.r.reversed,0,'Forward input caused unintentional backing');
 await look(q.heading,.14);await back(true);await advance(11);await back(false);await advance(5);
 await note('08-recuo');
 assert.ok(q.r.reversed>.08);
 await look(q.heading-1.5,.16,3.8);await act('mount:down');
 for(let k=0;k<65&&q.r.active;k++){
   await advance();
   if(k===10)await note('09-descida');
 }
 assert.equal(q.r.dismounted,1);await advance(5);await note('10-rua');
 assert.equal(q.r.active,false);assert.equal(q.r.visual.active,false);
 if(chart){
   const foot={...q.pos};
   await look(-Math.PI/2);await walking(true);await advance(13,.135);await walking(false);await advance(6,.11);
   await note('11-a-pe');assert.ok(distance(q.pos,foot)>5,'Walk away from animal first');
   await waypoint('Voltar ao jumento',true);
   assert.ok(q.choices.includes('mount:ride:'+id),'Original donkey found but out of reach');
 }
 assert.equal(covered+hidden,0);assert.deepEqual(errors,[]);
 console.log('PASS',build,frames,'mounted',mounted,limits,Math.round(q.r.metres*100)/100,'m',q.r.visual.beats,'contacts');
}catch(e){
 console.log('ERROR',errors,JSON.stringify(q?.r),q?.choices);
 await note('falha').catch(()=>{});throw e;
}finally{await browser.close()}
