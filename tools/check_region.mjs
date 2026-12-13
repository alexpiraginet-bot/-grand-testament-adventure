// node tools/check_region.mjs [--mobile|--desktop|--both]
// Serve dist on localhost:4243 first. Only the game moves the player, changes
// the inventory and writes a save. Read-only diagnostics come from __gta.
import assert from 'node:assert/strict';
import {mkdir,writeFile} from 'node:fs/promises';
import {createRequire} from 'node:module';
import {join,resolve} from 'node:path';

const {chromium}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_PATH||'playwright');
const server=new URL(process.env.REGION_URL||'http://127.0.0.1:4243/');
assert.ok(['127.0.0.1','localhost','[::1]'].includes(server.hostname),'Use a local server');
server.search='?debug&gl=1&q=low&region=galilee&dtmax=.125';
const root=resolve(process.env.REGION_OUTPUT||'shots/region');
const selected=process.argv[2]||'--both';
assert.ok(['--both','--mobile','--desktop'].includes(selected),'Use --both, --mobile or --desktop');
const profiles=[{width:390,height:844},{width:1280,height:800}];
const timeout=180000;

// Send a real touch sequence to the same contact point as the player's thumb.
async function interrupt(page,mobile,wait){
  const stopped=()=>wait(()=>window.__gta.route().cruise==='idle');
  if(!mobile){
    await page.keyboard.down('w');
    try{await stopped();}finally{await page.keyboard.up('w');}
    return;
  }
  const joy=await page.locator('#joy').boundingBox();
  assert.ok(joy?.width&&joy.height,'No touch joystick');
  const x=joy.x+joy.width/2,y=joy.y+joy.height/2;
  const cdp=await page.context().newCDPSession(page);
  const touch=(type,dy=0)=>cdp.send('Input.dispatchTouchEvent',{
    type,touchPoints:type==='touchEnd'?[]:[{id:1,x,y:y-dy}],
  });
  try{
    await touch('touchStart');await touch('touchMove',joy.height*.38);
    await stopped();
  }finally{await touch('touchEnd');await cdp.detach();}
}

async function checkGuide(page){
  const data=await page.evaluate(()=>{
    const g=window.__gta,region=g.galilee(),people=g.residents();
    const {doors,rooms,windows}=g.worldQuality().houses;
    const labels=Object.fromEntries([...document.querySelectorAll('.map-figures dl div')].map(row=>
      [row.querySelector('dt').textContent,row.querySelector('dd').textContent]));
    const byTown=Object.fromEntries([['Cafarnaum',region.local],...region.towns.map(town=>[town.name,town.houses])]);
    return {side:region.extent,km:region.distance/1000,byTown,geometry:{doors,rooms,windows},
      // The chart lists the regional additions, with Cafarnaum in the core.
      towns:region.towns.length+1,ports:region.ports.length+1,houses:g.world.houses,
      residents:people.residents,travellers:people.travellers,total:people.total,
      active:people.active,limit:people.limit,labels,
      population:document.querySelector('.map-headcount')?.textContent};
  });
  const decimal=new Intl.NumberFormat('pt-BR',{minimumFractionDigits:2,maximumFractionDigits:2});
  const n=value=>value.toLocaleString('pt-BR');
  const area=(data.side/1000)**2;
  assert.equal(data.side,30720);
  assert.equal(decimal.format(data.km),'163,56');
  assert.equal(Object.keys(data.byTown).length,data.towns);
  assert.equal(Object.values(data.byTown).reduce((sum,n)=>sum+n,0),data.houses);
  assert.deepEqual([data.towns,data.ports,data.houses,data.residents,data.travellers],[6,5,1679,3483,2341]);
  assert.equal(data.residents+data.travellers,data.total);
  assert.ok(data.active>0&&data.active<=data.limit&&data.limit<data.total);
  assert.deepEqual(data.labels,{'Com o lago':decimal.format(area)+' km²','Caminhos':decimal.format(data.km)+' km',
    'Cidades':n(data.towns),'Portos':n(data.ports),'Casas':n(data.houses),'Personagens':n(data.total)});
  for(const part of [n(data.residents)+' moradores',n(data.travellers)+' viajantes',
    n(data.active)+' de até '+n(data.limit)+' pessoas'])assert.ok(data.population.includes(part),part);
  return data;
}

async function run(browser,viewport){
  const mobile=viewport.width===390,tag=viewport.width+'x'+viewport.height,out=join(root,tag);
  await mkdir(out,{recursive:true});
  const context=await browser.newContext({viewport,deviceScaleFactor:1,locale:'pt-BR',hasTouch:mobile,isMobile:mobile});
  // Open the guide first on a cold connection. Keep only the resident
  // meshes back, then release them while the map still pauses the world.
  const roster=Promise.withResolvers();
  await context.route('**/*',async route=>{
    const url=new URL(route.request().url());
    if(url.origin===server.origin&&url.pathname.includes('/residents-r16/')&&url.pathname.endsWith('.mesh'))await roster.promise;
    return url.origin===server.origin||!/^https?:$/.test(url.protocol)?route.continue():route.abort();
  });
  const page=await context.newPage(),errors=[],report={viewport,mobile,chromium:browser.version(),shots:[]};
  page.setDefaultTimeout(timeout);
  page.on('pageerror',e=>errors.push(e.message));
  page.on('response',res=>{if(res.status()>=400)errors.push(res.status()+' '+new URL(res.url()).pathname);});
  const wait=async condition=>{await page.waitForFunction(condition,null,{polling:150,timeout});};
  const press=async selector=>{
    const control=page.locator(selector).first();
    if(mobile)await control.tap();else await control.click();
  };
  const ready=async()=>wait(()=>window.__gta?.actions&&!document.querySelector('#go').disabled);
  const capture=async name=>{
    await page.evaluate(async()=>{await document.fonts.ready;});
    if(!mobile)await page.mouse.move(1,1);
    const issues=await page.evaluate(()=>{
      const boxes=['#worldmap[open]','#worldmap[open] .worldmap-scroll','.map-figures dl div','.map-headcount',
        '#journal[open] .folio','#journal[open] nav','.items button[data-origin]','.road-card','#waypoint.auto-walk','#road-pace'];
      return [...document.querySelectorAll(boxes.join(','))].filter(e=>e.getClientRects().length&&e.scrollWidth>e.clientWidth+2)
        .map(e=>[e.id||e.className,e.scrollWidth,e.clientWidth]);
    });
    await page.screenshot({path:join(out,name+'.jpg'),quality:95,animations:'disabled'});
    report.shots.push(name);
    console.log(tag,name,issues.length?issues:'OK');
    assert.deepEqual(issues,[],'Horizontal overflow on '+name);
  };
  const walk=async()=>{
    await press('#journal [data-do=travel]');
    await wait(()=>window.__gta.journey().active&&document.querySelector('#worldmap[open]')&&
      !document.querySelector('#worldmap-walk').hidden&&window.__gta.route().length>1);
  };
  try{
    await page.goto(server.href,{waitUntil:'domcontentloaded'});await ready();
    report.render=await page.evaluate(()=>({backend:window.__gta.backend,quality:window.__gta.quality}));
    assert.deepEqual(report.render,{backend:'WebGL2',quality:'low'});
    await capture('inicio');
    await press('#visit');
    await wait(()=>window.__gta.visiting()&&window.__gta.journey()?.stage==='pickup');
    await press('#mapbtn');await press('#worldmap-reset');await press('#worldmap-guide');
    const loading=page.locator('#worldmap .map-census-status');
    assert.match(await loading.textContent(),/Carregando moradores/);
    roster.resolve();
    await page.locator('#worldmap .map-headcount').waitFor({state:'attached'});
    assert.equal(await loading.count(),0,'Population status should update in the open guide');
    await wait(()=>window.__gta.residents().status==='ready'&&window.__gta.residents().active>0);
    await capture('guia');
    report.guide=await checkGuide(page);
    console.log(tag,report.guide);
    // On narrow screens the guide is vertically scrollable.
    if(mobile){
      await page.locator('.map-figures dl').evaluate(el=>el.scrollIntoView({block:'center'}));
      await capture('numeros');
      await page.locator('.map-figures dl div').nth(2).evaluate(el=>el.scrollIntoView({block:'start'}));
      await capture('populacao');
    }
    await press('#worldmap-close');
    await capture('hud');
    await press('#hud [data-tool=bag]');
    await page.locator('#journal .items button[data-origin]').first().waitFor();
    assert.equal(await page.locator('#journal .items button[data-origin]').count(),6);
    await capture('bolsa');
    await press('#journal [data-page=journey]');await capture('jornada');
    assert.deepEqual(await page.evaluate(()=>{
      const j=window.__gta.journey();
      return [j.title,j.from,j.to,j.leg,j.total];
    }),['A primeira fornada','Cafarnaum','Corazim',1,6]);
    await walk();await capture('banca');
    await press('#worldmap-walk');
    await wait(()=>window.__gta.route().cruise==='arrived'&&window.__gta.actions().candidates.some(a=>a.id.startsWith('journey:')));
    for(let i=0;i<8;i++){
      const id=await page.evaluate(()=>window.__gta.actions().receiver.id);
      if(id?.startsWith('journey:'))break;
      if(mobile)await press('#switch-action');else await page.keyboard.press('q');
      await page.waitForFunction(last=>window.__gta.actions().receiver.id!==last,id,{timeout:15000});
    }
    const buy=await page.evaluate(()=>({id:window.__gta.actions().receiver.id,coins:window.__gta.village().trade.coins}));
    assert.match(buy.id,/^journey:.*:pickup$/);
    await capture('comprar');
    if(mobile)await press('#act');else await page.keyboard.press('e');
    await wait(()=>window.__gta.journey()?.stage==='deliver');
    const paid=await page.evaluate(()=>window.__gta.village().trade.coins);
    assert.equal(paid,buy.coins-1);
    report.purchase={before:buy.coins,after:paid};
    await press('#pausebtn');await capture('encomenda');
    await walk();
    await wait(()=>+document.querySelector('#worldmap-canvas').dataset.zoom<20);
    const direct=await page.locator('#worldmap .map-nearby button').filter({hasText:'Banca de grãos'}).first().textContent();
    assert.match(direct,/em linha reta/,'A distância à banca precisa distinguir a rota da linha reta');
    await capture('itinerario');
    await press('#worldmap-walk');
    await wait(()=>window.__gta.route().cruise==='moving'&&window.__gta.route().remaining>3000);
    await page.locator('#road-pace[aria-pressed=false]').waitFor();
    const route=()=>page.evaluate(()=>{
      const {remaining,eta,fast,pace,cruise,mark}=window.__gta.route();
      return {remaining,eta,fast,pace,cruise,mark};
    });
    const speed=()=>mobile?press('#road-pace'):page.keyboard.press('t');
    report.normal=await route();
    assert.equal(report.normal.fast,false);
    await capture('seguindo');
    await speed();await wait(()=>window.__gta.route().fast&&window.__gta.route().pace>1.05);
    await page.locator('#road-pace[aria-pressed=true]').waitFor();
    await capture('acelerada');
    report.fast=await route();
    assert.ok(report.fast.fast&&report.fast.pace<=4&&report.fast.eta>0&&report.fast.eta<.6*report.normal.eta);
    assert.ok(report.fast.remaining<report.normal.remaining);
    await wait(()=>window.__gta.route().pace>=3.99);
    report.onRoad=await route();
    assert.ok(report.onRoad.fast&&report.onRoad.pace<=4);
    await capture('estrada');
    await press('#pausebtn');await wait(()=>document.querySelector('#journal').open);
    await page.keyboard.press('t');
    assert.equal((await route()).fast,true,'A shortcut changed speed behind a modal');
    await press('#journal .journal-bottom [data-do=close]');
    await speed();await wait(()=>!window.__gta.route().fast&&window.__gta.route().pace===1);
    await speed();await wait(()=>window.__gta.route().fast);
    await interrupt(page,mobile,wait);
    report.stopped=await route();
    assert.equal(report.stopped.fast,false);
    assert.doesNotMatch(await page.evaluate(()=>window.__gta.village().notice),/Viagem acelerada/);
    await capture('manual');
    await press('#pausebtn');await press('#journal [data-do=pause-trip]');
    await wait(()=>!window.__gta.journey().active);
    await press('#pausebtn');await capture('pausada');
    await press('#journal [data-do=travel]');await press('#worldmap-close');
    await wait(()=>window.__gta.journey().active&&!document.querySelector('#worldmap').open);
    const snapshot=()=>page.evaluate(()=>{
      const g=window.__gta,j=g.journey();
      return {pos:{...g.player.pos},leg:j.leg,stage:j.stage,goal:j.objective,goods:j.goods,
        mark:g.navigation(),coins:g.village().trade.coins,campaign:g.save().current};
    });
    report.saved=await snapshot();
    assert.equal(report.saved.leg,1);assert.equal(report.saved.stage,'deliver');
    assert.equal(report.saved.goods,'pão');assert.match(report.saved.goal,/Corazim/);
    assert.deepEqual(report.saved.mark,report.normal.mark);
    // Exercise the real pagehide / visibilitychange autosave.
    await page.reload({waitUntil:'domcontentloaded'});await ready();
    assert.ok(await page.locator('#visit-market').isVisible());
    await capture('retomar');await press('#visit');
    await wait(()=>window.__gta.visiting()&&window.__gta.journey()?.active&&window.__gta.residents().status==='ready');
    report.restored=await snapshot();
    const {pos:at,...after}=report.restored,{pos:from,...before}=report.saved;
    assert.ok(Math.hypot(at.x-from.x,at.z-from.z)<.1,'Resume failed to restore position');
    assert.deepEqual(after,before);
    assert.equal((await route()).cruise,'idle');
    await capture('restaurado');
    assert.deepEqual(errors,[]);
    report.passed=true;
    console.log(tag,'PASS',report.restored);
  }catch(error){
    report.error=String(error);
    report.failureState=await page.evaluate(()=>{
      const g=window.__gta;
      return {panel:document.querySelector('dialog[open]')?.id,stage:g?.journey()?.stage,
        action:g?.actions().receiver.id,cruise:g?.route().cruise,position:g?.player.pos};
    }).catch(()=>null);
    await page.screenshot({path:join(out,'erro.jpg'),quality:93,timeout:30000}).catch(()=>{});
    throw error;
  }finally{
    roster.resolve();
    await writeFile(join(out,'report.json'),JSON.stringify({...report,errors},null,2)+'\n');
    await context.close();
  }
}

const browser=await chromium.launch({executablePath:process.env.PLAYWRIGHT_EXECUTABLE_PATH,
  args:['--disable-dev-shm-usage','--enable-unsafe-swiftshader','--use-angle=swiftshader','--disable-background-timer-throttling','--disable-backgrounding-occluded-windows']});
try{
  for(const viewport of profiles){
    if(selected==='--mobile'&&viewport.width>390||selected==='--desktop'&&viewport.width===390)continue;
    await run(browser,viewport);
  }
}finally{await browser.close();}
