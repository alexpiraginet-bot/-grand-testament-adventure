// Pause, inventory, routing and resume on the built game. No save editing or debug movement.
// node tools/check_journal.mjs [URL] [outdir] [--case=mobile|desktop]
import assert from 'node:assert/strict';
import {mkdirSync,writeFileSync} from 'node:fs';
import {createRequire} from 'node:module';
import {checkSoundControl,openJournal} from './check_ui_helpers.mjs';

const {chromium}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_PATH||'playwright');
const args=process.argv.slice(2),[url='http://127.0.0.1:4173/',out='shots/journal']=args.filter(v=>!v.startsWith('--'));
const selected=args.find(v=>v.startsWith('--case='))?.slice(7);
const cases=[['mobile',390,844],['desktop',1280,800]].filter(([id])=>!selected||selected===id);
assert.ok(cases.length,'unknown --case');
const base=new URL(url);base.searchParams.set('debug','1');
const report={url:base.href,platform:process.platform,tests:[],note:'Chromium. Touch and mobile viewport are emulated. No debug movement or cloud save.'};
mkdirSync(out,{recursive:true});
const browser=await chromium.launch({headless:true,channel:process.env.PLAYWRIGHT_CHANNEL||undefined});
try{
  for(const [id,width,height] of cases){
    const mobile=id==='mobile',input=mobile?'touch':'mouse';
    const context=await browser.newContext({viewport:{width,height},hasTouch:mobile,isMobile:mobile,deviceScaleFactor:1});
    const page=await context.newPage(),result={id,width,height,passed:false,errors:[],writes:[]};
    report.tests.push(result);
    page.on('pageerror',e=>result.errors.push(String(e)));
    page.on('response',r=>{if(r.status()>=400)result.errors.push(r.status()+' '+r.url());});
    await context.route('**/*',route=>{
      const req=route.request();
      if(['GET','HEAD'].includes(req.method()))return route.continue();
      result.writes.push(req.method()+' '+new URL(req.url()).pathname);
      return route.abort();
    });
    const ready=()=>page.waitForFunction(()=>window.__gta?.loading().state==='ready'&&!document.getElementById('go').disabled,null,{timeout:180000});
    const play=async()=>{
      await press('#go');
      await page.waitForFunction(()=>window.__gta.state.phase==='play'&&window.__gta.state.time>0,null,{timeout:90000});
    };
    const press=s=>mobile?page.tap(s):page.click(s);
    const shot=async name=>{
      await page.evaluate(()=>Promise.all(document.getAnimations()
        .filter(a=>Number.isFinite(a.effect?.getComputedTiming().endTime))
        .map(a=>a.finished.catch(()=>{}))));
      await page.screenshot({path:out+'/'+id+'-'+name+'.png'});
    };
    const journal=page.locator('#journal[open]');
    const tab=async name=>{
      await press('#journal [data-page="'+name+'"]');
      await journal.locator('[data-page="'+name+'"][aria-pressed=true]').waitFor({state:'visible'});
      assert.equal(await journal.locator('[data-page][aria-pressed=true]').count(),1);
      const fits=await journal.evaluate(d=>{
        const b=d.getBoundingClientRect(),folio=d.querySelector('.folio');
        return b.left>=-1&&b.top>=-1&&b.right<=innerWidth+1&&b.bottom<=innerHeight+1&&
          d.scrollWidth<=d.clientWidth+1&&folio.scrollWidth<=folio.clientWidth+1;
      });
      assert.ok(fits,name+' fits viewport without horizontal overflow');
    };
    const data=()=>page.evaluate(()=>{
      const g=window.__gta,{bag,trade}=g.village();
      return {id:g.save().id,mission:g.state.mission,time:g.state.time,pos:{...g.player.pos},bag,trade};
    });
    try{
      await page.goto(base.href,{waitUntil:'domcontentloaded',timeout:90000});await ready();await play();
      if(mobile)await openJournal(page,'journey',input);else await page.keyboard.press('Escape');
      await journal.locator('[data-page=journey][aria-pressed=true]').waitFor({state:'visible'});
      const frozen=await data();
      assert.ok(await journal.locator('#guide-copy').innerText());
      assert.equal(await journal.locator('#journal-title').innerText(),await page.locator('#objt').textContent());
      await shot('journey');
      await tab('controls');await tab('tasks');
      assert.equal(await journal.locator('.tasks-heading [role=status]').innerText(),'0 de 6');
      assert.equal(await journal.locator('.task-grid li button[data-place]').count(),6,'every new task offers a route');
      await shot('tasks');await tab('settings');
      await shot('settings');
      await press('#journal [data-pref=compact]');
      assert.ok(await journal.locator('[data-pref=compact]').isChecked());
      assert.ok(await page.locator('#hud').evaluate(e=>e.classList.contains('compact')));
      await tab('bag');
      const items=journal.locator('.items button');
      assert.deepEqual(await items.locator('span').allTextContents(),['Grãos','Água','Farinha','Pão','Figos','Moedas']);
      const {bag,trade}=frozen;
      assert.deepEqual(await items.locator('.quantity').evaluateAll(a=>a.map(b=>b.getAttribute('aria-label'))),
        [bag.grain,bag.water,bag.flour,bag.bread,trade.figs,trade.coins].map(n=>'Quantidade '+n));
      await items.locator('img').evaluateAll(images=>Promise.all(images.map(img=>img.decode())));
      assert.equal(await items.locator('img').count(),6);
      const routes=()=>items.evaluateAll(a=>a.map(b=>b.dataset.place));
      assert.deepEqual(await routes(),['grains','well','mill','oven','fruit','potter']);
      await press('#journal [data-usage=use]');
      assert.deepEqual(await routes(),['mill','oven','oven','mat','bakery','fruit']);
      await shot('inventory');
      assert.deepEqual(await data(),frozen,'navigation does not advance the mission or consume resources');
      await press('#journal .items [data-origin=grains]');
      await journal.waitFor({state:'hidden'});
      const mark=await page.evaluate(()=>window.__gta.route().mark);
      assert.ok(mark&&Number.isFinite(mark.x)&&Number.isFinite(mark.z));
      assert.match(mark.label,/moinho/i);
      result.route=mark;
      await page.locator('#worldmap[open]').waitFor({state:'visible'});
      assert.equal(await page.locator('#worldmap-mark b').textContent(),mark.label);
      assert.equal(await page.locator('#worldmap-village').getAttribute('aria-pressed'),'true');
      await shot('route');
      await press('#worldmap-plan');
      const floor=page.locator('#worldmap .map-building');
      await floor.waitFor({state:'visible'});
      const house=mark.label.split(' · ')[1];
      assert.equal(await floor.locator('h4').textContent(),house+' · Planta');
      assert.match(await floor.locator('button span').first().textContent(),/^Porta (aberta|fechada)$/);
      await shot('floor');
      await press('#worldmap-fixture-1');
      const door=await page.evaluate(()=>window.__gta.route().mark);
      assert.equal(door.label,house);
      assert.ok(Math.hypot(door.x-mark.x,door.z-mark.z)>.1,'door and mill have distinct destinations');
      result.door=door;
      await press('#worldmap .map-building button:has-text("Moinho")');
      assert.deepEqual(await page.evaluate(()=>window.__gta.route().mark),mark,'inventory and floor plan point to the same mill');
      await press('#worldmap-close');
      await page.locator('#worldmap').waitFor({state:'hidden'});
      if(mobile)await press('#hud [data-tool=bag]');else await page.keyboard.press('KeyI');
      await journal.locator('[data-page=bag][aria-pressed=true]').waitFor({state:'visible'});
      if(mobile)await press('#journal .journal-bottom [data-do=close]');else await page.keyboard.press('KeyI');
      await journal.waitFor({state:'hidden'});
      assert.equal(await checkSoundControl(page,{input,toggle:true}),false);
      assert.equal(await page.evaluate(()=>window.__gta.audio().muted),true);
      assert.equal(await page.evaluate(()=>localStorage.getItem('gta:audio-muted')),'1');
      await openJournal(page,'journey',input);
      await press('#journal [data-do=bible]');
      await page.locator('#biblia[open]').waitFor({state:'visible'});
      assert.equal(await journal.count(),0,'Bible replaces the pause panel');
      await press('#bible-close');
      await page.waitForFunction(t=>window.__gta.state.time>t,frozen.time);
      const before=await data();
      await page.reload({waitUntil:'domcontentloaded',timeout:90000});await ready();
      assert.equal(await page.locator('#go').textContent(),'Continuar · Missão 1 de 3');
      await play();
      const after=await data();
      for(const key of ['id','mission','bag','trade'])assert.deepEqual(after[key],before[key],key+' survives reload');
      assert.ok(Math.hypot(after.pos.x-before.pos.x,after.pos.z-before.pos.z)<.1,'resume restores position');
      assert.ok(await page.locator('#hud').evaluate(e=>e.classList.contains('compact')),'compact HUD persists');
      assert.equal(await page.evaluate(()=>window.__gta.audio().muted),true,'mute persists');
      assert.equal(await checkSoundControl(page,{input,toggle:true}),true);
      assert.equal(await page.evaluate(()=>window.__gta.audio().muted),false);
      await shot('resume');
      assert.deepEqual(result.errors,[]);assert.deepEqual(result.writes,[]);
      result.passed=true;
    }catch(error){
      result.failure=error.stack;await shot('failure').catch(()=>{});console.error(id,error);
    }finally{
      await context.close();
      writeFileSync(out+'/report.json',JSON.stringify(report,null,2));
    }
  }
}finally{await browser.close();}
console.log(JSON.stringify(report));
if(report.tests.some(t=>!t.passed))process.exitCode=1;
