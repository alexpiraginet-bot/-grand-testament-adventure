// Verify the farmyard on a disposable local build. The map route starts
// at the real square. Other scenarios prepare a single initial viewpoint.
import assert from 'node:assert/strict';
import {writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {animalGap} from '../src/animal-space.ts';
import {option,base,shots,browser,p,touch,errors,touchButton,walking} from './travel_inputs.mjs';
const yes=k=>process.argv.includes('--'+k),dt=Number(option('dt')??.086);
const events=[],id='fauna:92471:-1:0:donkey:0',metrics={frames:0,inside:0,hidden:0,gap:9,error:0,contact:0,frozen:0,angle:0};
let q,build;
const angle=(a,b)=>Math.atan2(b.x-a.x,a.z-b.z);
const distance=(a,b)=>Math.hypot(b.x-a.x,b.z-a.z);
const look=async(yaw,pitch=.18,dist=3.8)=>p.evaluate(c=>Object.assign(window.__gta.cam,c),{yaw,pitch,dist,idle:0});
async function advance(n=1,step=dt){
 for(let j=0;j<n;j++){
   const before=q;
   q=await p.evaluate(({dt,id})=>{
     const g=window.__gta;window.fixedStep(dt);
     const a=g.actions(),m=g.traversal(),b=g.bond(),c=g.fauna(),r=g.rider();
     return {pos:{...g.player.pos,y:m.y},heading:g.player.heading,yaw:g.cam.yaw,speed:g.player.speed,
       time:m.time,mode:m.mode,view:g.camera(),visible:m.visible,route:g.route().cruise,pin:g.navigation(),
       action:a.receiver,shown:a.shown,choices:a.candidates.map(o=>o.id),
       animal:c.visible.find(a=>a.id===id),r,b,care:c.care,notice:g.village().notice};
   },{dt:step,id});
   metrics.frames++;metrics.inside+=Number(q.view.inside);metrics.hidden+=Number(!q.visible);
   if(q.animal&&!q.r.active){
     q.gap=animalGap(q.animal,q.pos);
     metrics.gap=Math.min(q.gap,metrics.gap);
   }
   if(q.b.active&&before?.b.active){
     metrics.frozen=Math.max(metrics.frozen,distance(q.animal,before.animal));
   }
   if(q.b.phase==='pat'&&q.b.t>.72&&q.b.t<2.83){
     const pose=q.b.pose;
     assert.ok(pose.active&&pose.available&&pose.weight>.8,'Unreached pose '+JSON.stringify(pose));
     metrics.contact++;metrics.error=Math.max(metrics.error,pose.error);
   }
 }
}
async function note(name){
 q.around=await p.evaluate(()=>{
    const g=window.__gta,p=g.player.pos;
    const near=a=>Math.hypot(a.x-p.x,a.z-p.z)<6;
    return {people:g.residents().agents.filter(near).map(({id,x,z,radius})=>({id,x,z,radius})),
      yard:g.fauna().visible.filter(near)};
 });
 events.push({name,frame:metrics.frames,...q});
 console.log(name,metrics.frames,q.b.phase,q.b.side,q.action.id,q.pos.x.toFixed(2),q.pos.z.toFixed(2),
   q.gap?.toFixed(3),q.b.t.toFixed(2),q.b.pose.weight.toFixed(3),q.b.sound.last,q.care.calling,q.notice);
 if(shots){
   writeFileSync(resolve(shots,'trajeto.json'),JSON.stringify({build,touch,metrics,errors,events},null,1));
   await p.screenshot({path:resolve(shots,name+'.jpg'),type:'jpeg',quality:95,timeout:45000});
 }
}
async function act(id){
 for(let n=0;n<22;n++){
   if(q.action.id===id){
     await advance(2,.049);
     if(q.action.id!==id||q.shown.id!==id)continue;
     await touchButton('#act','e');await advance(2,.053);
     return;
   }
   assert.ok(q.choices.includes(id),'Missing '+id+' in '+q.choices);
   await touchButton('#switch-action','q');await advance(2,.054);
 }
 throw Error('Could not confirm '+id);
}
async function chart(){
 const click=async css=>{
   const h=p.locator(css);
   await h.waitFor({state:'visible',timeout:12000});
   await h.evaluate(e=>e.scrollIntoView({block:'center',behavior:'instant'}));
   if(touch)await touchButton(css,'');else await h.click();
 };
 await click('#mapbtn');await click('#worldmap-nearby');
 const input=p.locator('#worldmap-nearby-search');
 if(await input.isVisible())await input.fill('montaria');
 const row=p.locator('button[id^=worldmap-poi-]:visible').filter({hasText:'Montar jumento'}).first();
 await row.waitFor({state:'visible',timeout:10000});
 await row.evaluate(e=>e.scrollIntoView({block:'center',behavior:'instant'}));await note('00-mapa');
 await click('#'+await row.getAttribute('id'));await advance(2,.056);
 assert.equal(q.pin.label,'Montar jumento');
 for(let n=0;n<120&&!await p.locator('#worldmap-walk').isVisible();n++)await advance();
 await click('#worldmap-walk');await advance();
 for(let i=0;i<105&&q.route==='moving';i++)await advance(1,.12);
 await advance(3);
}
async function brush(){
 const animal={...q.animal},start={...q.pos};
 await walking(true);
 let mark=false,beyond=false;
 for(let k=0;k<84;k++){
   await advance(1,.055);
   if(!mark&&q.gap<.115){await note('02-flanco');mark=true;}
   if(distance(q.pos,start)>4.65){beyond=true;break;}
 }
 await walking(false);await advance(4);await note('03-passei');
 assert.ok(mark&&beyond);assert.ok(distance(q.pos,animal)>1.6);
 assert.ok(!q.r.active&&!q.b.known);assert.ok(metrics.gap>-.004);
}
async function touchNeck(){
 await act('bond:pat:'+id);await note('02-aproximar');
 assert.ok(q.b.active,'No approach');
 for(let k=0;k<150&&q.b.active&&q.b.t<.83;k++)await advance();
 await note('03-carinho');assert.equal(q.b.phase,'pat');
 for(let k=0;k<25&&q.b.t<1.46;k++)await advance();
 await note('04-contato');
 if(yes('cancel')){
   if(yes('manual')){await walking(true);await advance(1,.06);await walking(false);}
   else await act('bond:stop');
   await note('05-soltar');await advance(7);await note('06-livre');
   assert.equal(q.b.active,false);assert.equal(q.b.known,null);assert.equal(q.b.cancelled,1);
   assert.equal(q.b.pose.active,false);assert.equal(q.b.completed,0);
   return;
 }
 for(let n=0;n<34&&q.b.active&&q.b.t<2.43;n++)await advance();
 await note('05-afago');
 for(let n=0;n<40&&q.b.active;n++)await advance();
 await advance(7);await note('06-amigo');
 assert.equal(q.b.completed,1);assert.equal(q.b.known,id);assert.equal(q.b.pose.active,false);
 assert.equal(q.b.sound.last,'rub');assert.ok(metrics.contact>=7);
 assert.ok(metrics.frozen<.005);assert.ok(metrics.gap>-.004,'Too close '+metrics.gap);
}
async function call(){
 const a={...q.animal};
 await look(angle(a,q.pos)+Number(option('turn')??0));
 await walking(true);
 for(let k=0;k<49&&distance(q.pos,a)<5.2;k++)await advance(1,.075);
 await walking(false);await advance(6);
 await look(angle(q.pos,q.animal),.24,4.1);await advance(3);await note('07-longe');
 assert.ok(distance(q.pos,q.animal)>3.2);
 await act('bond:call:'+id);await note('08-assobio');assert.equal(q.b.calling,id);
 assert.equal(q.b.sound.last,'whistle');
 const p0={...q.pos};
 let approached=false;
 for(let i=0;i<268&&q.b.calling;i++){
   await advance();
   if(!approached&&distance(q.animal,a)>1.1){await note('09-voltando');approached=true;}
 }
 await advance(4);await note('10-reencontro');
 assert.equal(q.care.reunions,1);assert.ok(approached);assert.ok(distance(p0,q.pos)<.15);
 assert.ok(distance(q.pos,q.animal)<1.85);assert.ok(metrics.gap>-.004);
}
async function ride(){
 await act('mount:ride:'+id);assert.ok(q.r.active);
 for(let i=0;i<84&&q.r.phase!=='ride';i++)await advance();
 await advance(4);await note('11-montar');
 assert.equal(q.r.phase,'ride');assert.equal(q.r.mount,1);assert.equal(q.b.known,id);
 await act('mount:down');
 for(let j=0;j<76&&q.r.active;j++)await advance();
 await advance(4);await note('12-descer');assert.equal(q.r.dismounted,1);assert.equal(q.r.active,false);
}
try{
 const url=new URL(base);
 url.search='?region=galilee&debug&gl=1&fx=off&q='+(option('quality')??'low')+'&dtmax=.165';
 await p.goto(url.href,{waitUntil:'domcontentloaded'});
 await p.waitForFunction(()=>window.__gta?.bond&&!document.querySelector('#go').disabled);
 await p.locator('#visit').click();
 await p.waitForFunction(()=>window.__gta.visiting()&&window.__gta.residents().status==='ready'&&window.__gta.fauna().status==='ready');
 build=await p.evaluate(()=>window.__gta.build);
 await advance(4,.063);
 console.log(build,touch,q.animal?.id,q.b.pose.available);
 assert.ok(q.animal&&q.b.pose.available);
 if(yes('map'))await chart();
 else{
   const a=q.animal,h=a.heading,d=(yes('left')?-1:1)*(yes('brush')?2.13:1.41);
   const heading=h-Math.sign(d)*Math.PI/2;
   await p.evaluate(pos=>window.__gta.teleport(...pos),[a.x+d*Math.cos(h),a.z+d*Math.sin(h),heading]);
   await look(heading,.18,3.5);
 }
 await advance(6,.084);await note('01-patio');
 if(yes('map'))assert.equal(q.route,'arrived');
 if(yes('brush'))await brush();
 else {
   await touchNeck();
   if(yes('call'))await call();
   if(yes('ride'))await ride();
 }
 assert.equal(metrics.inside,0);assert.equal(metrics.hidden,0);assert.deepEqual(errors,[]);
 console.log('PASS',build,JSON.stringify(metrics));
}catch(e){
 if(q){console.log(q.choices);await note('99-erro').catch(()=>{});}
 console.log('Errors',errors);throw e;
}finally{await browser.close()}
