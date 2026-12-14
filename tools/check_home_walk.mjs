// Fresh profile, normal start in the market. No teleport, no changing
// the heading. Follow the entrance, open the door, walk to a lamp and use it.
import assert from 'node:assert/strict';
import {writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {option,base,shots,browser,p,touch,errors,touchButton} from './travel_inputs.mjs';
const home=Number(option('home')??43),id=home-1,dt=Number(option('dt')??.19);
const events=[],frames=[];
let s,build;
async function advance(n=1,step=dt){
 for(let i=0;i<n;i++){
  s=await p.evaluate(({dt,id})=>{
   window.fixedStep(dt);
   const g=window.__gta,t=g.traversal(),v=g.village(),a=g.actions(),r=g.route();
   return {t:t.time,...g.player.pos,y:t.y,heading:g.player.heading,yaw:g.cam.yaw,
    hidden:!t.visible,inside:g.camera().inside,framing:g.camera().framing,cam:g.camera().pos,mode:t.mode,route:r.cruise,passes:r.passes,wait:r.waiting,
    metres:r.remaining,hint:r.hint,mark:g.navigation(),loc:v.location,door:v.open.includes(id),
    lamp:v.lamps.includes(id),notice:v.notice,action:a.receiver.id,choices:a.candidates.map(c=>c.id),exchange:t.exchange};
  },{dt:step,id});frames.push(s);
  if(shots&&s.loc===id&&s.route==='moving'&&s.framing==='room'&&!events.some(e=>e.name==='04c-ombro'))await note('04c-ombro');
  if(shots&&s.hidden&&!events.some(e=>e.name==='erro-camera'))await note('erro-camera');
 }
}
async function note(name){
 events.push({name,frame:frames.length-1,...s});
 console.log(name,JSON.stringify([s.x.toFixed(2),s.z.toFixed(2),s.route,s.mark?.label,s.action,s.choices,s.loc,s.door,s.lamp,s.hint,s.passes,s.notice]));
 if(shots){
  writeFileSync(resolve(shots,'percurso.json'),JSON.stringify({build,home,touch,dt,events,frames},null,2));
  await p.screenshot({path:resolve(shots,name+'.jpg'),type:'jpeg',quality:96});
 }
}
async function click(selector){
 const loc=p.locator(selector);await loc.waitFor({state:'visible',timeout:6000});
 await loc.evaluate(e=>e.scrollIntoView({block:'center',behavior:'instant'}));
 if(touch)await touchButton(selector,'');else await loc.click();
}
async function choose(target){
 for(let i=0;i<12&&s.action!==target;i++){
  assert.ok(s.choices.includes(target),'Missing '+target+' in '+s.choices);await touchButton('#switch-action','q');await advance(1,.11);
 }
 assert.equal(s.action,target);
 await touchButton('#act','e');await advance(8,.151);
}
async function go(label,stage){
 const previous=s.mark;
 await click('#mapbtn');await click('#worldmap-nearby');
 const box=p.locator('#worldmap-nearby-search'),item=p.locator('#worldmap-home-result');
 await box.fill('Casa 1679');await advance(1,.04);
 assert.equal((await item.locator('span').innerText()).split('\n')[0].trim(),'Casa 1679');
 await box.fill('Casa 99999');assert.equal(await item.isVisible(),false);
 await box.fill(label);await advance(1,.04);
 assert.deepEqual(s.mark,previous);
 assert.ok(await item.isVisible());await note(stage+'a-busca');
 if(touch)await click('#worldmap-home-result');
 else{
  await box.press('Enter');
  assert.equal(await p.evaluate(()=>document.activeElement.id),'worldmap-home-result');
  await p.keyboard.press('Enter');
 }
 await advance(3,.04);
 assert.equal(s.mark?.label,label);
 assert.ok(await p.locator('.map-building h4').isVisible());
 assert.equal(await p.locator('.map-building h4').innerText().then(t=>t.toLowerCase()),'casa '+home+' · planta');
 for(let i=0;i<120&&!await p.locator('#worldmap-walk').isVisible();i++)await advance(1,.05);
 await note(stage+'b-planta');
 await click('#worldmap-walk');await advance(2,.10);
 for(let i=0;i<400&&!['arrived','blocked'].includes(s.route);i++){
  await advance();
  if(i===10||i===70)await note(stage+'c-rua-'+i);
 }
 await advance(3,.1);await note(stage+'d-chegada');
 assert.equal(s.route,'arrived');
}
try{
 const page=new URL(base);
 page.search='?region=galilee&debug&gl=1&fx=off&q=low&dtmax=.25';
 await p.goto(page.href,{waitUntil:'domcontentloaded'});
 await p.waitForFunction(()=>window.__gta?.traversal&&!document.querySelector('#go').disabled);
 await p.locator('#visit').click();
 await p.waitForFunction(()=>window.__gta.visiting()&&window.__gta.residents().status==='ready');
 build=await p.evaluate(()=>window.__gta.build);
 console.log('BUILD',build,home,touch);
 await advance(4,.14);await note('01-praca');
 await go('Casa '+home,'02');assert.equal(s.door,false);
 await choose('door:'+id);await note('03-aberta');assert.equal(s.door,true);
 if(!process.argv.includes('--entry')){
  await go('Lamparina · Casa '+home,'04');
  assert.equal(s.loc,id);const was=s.lamp;
  await choose('lamp:'+id);await note('05-luz');assert.notEqual(s.lamp,was);
 }
 const inside=frames.filter(f=>f.inside).length,hidden=frames.filter(f=>f.hidden).length;
 console.log('HOUSE',JSON.stringify({build,home,touch,frames:frames.length,inside,hidden}));
 assert.equal(inside,0);assert.equal(hidden,0);assert.deepEqual(errors,[]);
}finally{await browser.close()}
