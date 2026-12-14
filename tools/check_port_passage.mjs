// A continuous trip on the local web build. Uses the ordinary map, walking
// guide, boarding controls and boat pilot. No save injection or teleport.
// node tools/check_port_passage.mjs --webkit --url=http://127.0.0.1:4173 --shots=/tmp/cais
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
import {mkdirSync} from 'node:fs';
import {resolve} from 'node:path';
const {chromium,webkit,devices}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_PATH||'playwright');
const option=name=>process.argv.find(v=>v.startsWith('--'+name+'='))?.slice(3+name.length);
const base=new URL(option('url')||'http://127.0.0.1:4173');
assert.ok(base.protocol==='http:'&&['127.0.0.1','localhost','[::1]'].includes(base.hostname));
const folder=option('shots'),id=Number(option('boat')??44);
assert.ok(Number.isInteger(id)&&id>=41&&id<=44);
const port=['gennesaret','magdala','tiberias','bethsaida'][id-41];
const name=['Genesaré','Magdala','Tibérias','Betsaida'][id-41];
const term=name.normalize('NFD').replace(/\p{M}/gu,'').toLowerCase();
if(folder)mkdirSync(folder,{recursive:true});
const wk=process.argv.includes('--webkit'),touch=wk||process.argv.includes('--touch');
const browser=await (wk?webkit:chromium).launch(wk?
  {executablePath:process.env.PLAYWRIGHT_WEBKIT_EXECUTABLE_PATH}:
  {executablePath:process.env.PLAYWRIGHT_EXECUTABLE_PATH,args:['--enable-unsafe-swiftshader','--use-angle=swiftshader','--ignore-gpu-blocklist']});
const p=await browser.newPage({...(touch?devices['iPhone 13']:{viewport:{width:960,height:540}}),deviceScaleFactor:1});
p.setDefaultTimeout(90000);
const errors=[];
p.on('pageerror',e=>{console.error('PAGE ERROR',e.message);errors.push(e.message)});
await p.route('**/_vercel/insights/**',route=>route.fulfill({body:'',contentType:'application/javascript'}));
const wait=(fn,arg,timeout=280000)=>p.waitForFunction(fn,arg,{timeout});
const frames=n=>p.evaluate(async n=>{for(let i=0;i<n;i++)await new Promise(r=>requestAnimationFrame(r))},n);
const shot=async title=>{
 const state=await p.evaluate(()=>{
   const g=window.__gta,r=g.harbor().ride,m=g.traversal(),nav=g.route();
   return {time:m.time,p:g.player.pos,mode:m.mode,jumps:m.jumps,helm:r.helm,phase:r.phase,
    quay:r.quays?.find(q=>q.boatVisible),cross:r.walk?.elapsed,port:r.voyage.portId,
    ready:g.actions().receiver.id,options:g.actions().candidates.map(x=>x.id),speed:r.voyage.speed,
    mark:nav.mark,walking:nav.cruise,left:nav.remaining,notice:g.village().notice,camera:g.camera().inside};
 });
 console.log('STOP',title,JSON.stringify(state));
 if(folder)await p.screenshot({path:resolve(folder,title+'.jpg'),type:'jpeg',quality:94,timeout:180000});
 return state;
};
const press=async query=>touch?await p.locator(query).tap():await p.locator(query).click();
async function action(wanted){
 await wait(key=>window.__gta.actions().candidates.some(o=>o.id===key),wanted);
 for(let i=0;i<12;i++){
   const current=await p.evaluate(()=>window.__gta.actions().receiver.id);
   const match=current===wanted;
   if(touch)await press(match?'#act':'#switch-action');else await p.keyboard.press(match?'e':'q');
   await frames(2);
   if(match){console.log('ACTION',wanted);return;}
 }
 throw Error('Foco não chegou a '+wanted);
}
async function mark(search,which,title,walk){
 await press('#mapbtn');await press('#worldmap-vessels');
 await p.locator('#worldmap-boat-search').fill(search);
 const row=p.locator(which);
 await row.waitFor({state:'visible'});
 await press(which);assert.equal(await row.getAttribute('aria-pressed'),'true');
 if(walk){
   await wait(()=>!document.querySelector('#worldmap-walk').hidden||document.querySelector('#worldmap-mark')?.textContent.includes('Sem rota local'),null,120000);
   assert.ok(await p.locator('#worldmap-walk').isVisible(),await p.locator('#worldmap-mark').innerText());
 }
 else assert.equal(await p.locator('#worldmap-walk').isVisible(),false);
 await shot(title);await press(walk?'#worldmap-walk':'#worldmap-close');
 await wait(()=>!document.querySelector('#worldmap').open);
 await frames(2);
}
async function voyage(back=false){
 const dest=back?'ride:home':'ride:travel-port-'+port;
 await action(dest);
 await wait(()=>window.__gta.harbor().ride.voyage.sailing);
 const prefix=back?'15':'04';
 await shot(prefix+'-rumo');
 await wait(()=>window.__gta.harbor().ride.voyage.pace>=3.8,null,900000);
 await shot(prefix+'-vela');
 await wait(back=>{
   const phase=window.__gta.harbor().ride.phase;
   return back?phase==='moored':phase==='quay'||phase==='ashore';
 },back,2700000);
}
try{
 await p.goto(base.origin+'/?region=galilee&q=low&gl=1&fx=off&debug&dtmax=0.5',{waitUntil:'domcontentloaded',timeout:160000});
 await wait(()=>window.__gta?.harbor&&!document.querySelector('#go').disabled);
 await press('#visit-lake');await wait(()=>window.__gta.visiting()&&window.__gta.residents().status==='ready');
 console.log('BUILD',await p.evaluate(()=>window.__gta.build),browser.version(),touch?'touch':'keyboard',name);
 await shot('00-inicio');
 await mark('barco pesca','.map-fleet [id^="worldmap-port-result-"]:visible','01-mapa',true);
 await wait(()=>window.__gta.actions().receiver.id==='ride:board');
 await shot('02-pesca');await action('ride:board');
 await wait(()=>window.__gta.harbor().ride.phase==='free');
 await frames(2);await shot('03-comando');
 await voyage();
 await shot('05-porto');
 await wait(()=>window.__gta.harbor().ride.voyage.ashore);
 await frames(3);
 const ashore=await shot('06-praia');assert.equal(ashore.port,'port-'+port);
 await mark(term+' embarque','#worldmap-pier-'+id,'07-busca',true);
 await wait(n=>window.__gta.actions().receiver.id==='ride:pier-'+n,id);
 await shot('08-embarque');await action('ride:pier-'+id);
 await wait(()=>window.__gta.harbor().ride.walk?.elapsed>1.06);await shot('09-prancha');
 await wait(()=>window.__gta.actions().receiver.id==='ride:assist');await action('ride:assist');
 await wait(()=>window.__gta.harbor().ride.fleet.channel?.fraction>.23);await shot('10-saida');
 await wait(()=>window.__gta.harbor().ride.phase==='free');
 const at=await shot('11-carga');
 assert.equal(at.helm,id);assert.equal(at.quay?.vessel,id);assert.equal(at.port,'port-'+port);
 if(touch)await press('#jump');else await p.keyboard.press('Space');
 await wait(n=>{const g=window.__gta,m=g.traversal();return m.grounded&&m.jumps>n},at.jumps);
 await mark('canal '+term,'#worldmap-pier-'+id,'12-canal',false);
 await action('ride:moor');await action('ride:assist');
 await wait(()=>window.__gta.harbor().ride.walk?.back);
 await shot('13-regresso');await wait(()=>!window.__gta.harbor().ride.active);await frames(2);
 const docked=await shot('14-cais');
 assert.equal(docked.port,ashore.port);assert.equal(docked.mode,'ground');
 assert.equal(docked.ready,'ride:pier-'+id);
 if(process.argv.includes('--return')){
   await mark('barco pesca','.map-fleet [id^="worldmap-port-result-"]:visible','15-acesso',true);
   await wait(()=>window.__gta.actions().receiver.id==='ride:reboard'&&window.__gta.route().remaining<.9);
   await action('ride:reboard');await wait(()=>window.__gta.harbor().ride.phase==='free');
   await voyage(true);
   await action('ride:land');await wait(()=>window.__gta.harbor().ride.phase==='tied');
   const end=await shot('16-cafarnaum');
   assert.equal(end.mode,'ground');
   assert.ok(Math.hypot(end.p.x-24.52,end.p.z-355.7)<5);
 }
 assert.deepEqual(errors,[]);
 console.log('PORT OK',name,JSON.stringify({helm:id,jumps:docked.jumps,skiff:ashore.port}));
}catch(e){
 await shot('99-erro').catch(()=>{});throw e;
}finally{await browser.close()}
