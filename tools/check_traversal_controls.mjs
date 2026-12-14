// Browser-only check with real UI components, no live server, GPU, world, accounts or saves.
// node tools/check_traversal_controls.mjs [--webkit] [--shots=path]
import {createRequire} from 'node:module';
import {mkdirSync,readFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {build} from 'vite';
import assert from 'node:assert/strict';
const {chromium,webkit}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_PATH||'playwright');
const useWebKit=process.argv.includes('--webkit');
const images=process.argv.find(a=>a.startsWith('--shots='))?.slice(8);
if(images)mkdirSync(images,{recursive:true});

const entry=resolve('virtual-traversal.ts');
const fixture=`
import {Input} from './src/input.ts';
import {depthControls} from './src/dive-controls.ts';
import {Hud,previewNextAction} from './src/hud.ts';
import {villageHud} from './src/village-hud.ts';
import {setupJournal} from './src/journal.ts';
import {quickWheel} from './src/quick-wheel.ts';
import ep from './src/data/mc-pescadores.json';
import './src/village-hud.css';
import './src/gamepad.css';
import './src/glass.css';
const $=id=>document.getElementById(id);
const input=new Input($('c'),$('joy'),$('knob'),$('act'));
const diving=depthControls($('hud'),new AbortController().signal);
const hud=new Hud(ep,{center:{lat:32.87,lon:35.57}},new Image(),input.touch);
let paused=false;
const pause=p=>{paused=p;input.setSuspended(p)};
const hooks={prefs:{},regional:true,touch:input.touch,playing:()=>!$('hud').hidden,canOpen:()=>true,paused:pause,
  home:{period:'morning',trade:{delivered:0}},free:()=>true,discoveries:()=>[2,12],guide:()=>'Explore as margens do lago.'};
const journal=setupJournal(hooks);
const wheel=quickWheel(()=>!$('hud').hidden,pause,()=>{});
const swap=document.createElement('button');swap.id='switch-action';swap.className='action-switch';
swap.textContent=input.touch?'Trocar ação':'Trocar ação · Q';swap.hidden=true;$('hud').append(swap);
const home={physics:{at(){return null}},trade:{destination:-1},bag:{}};
const draw=villageHud($('hud'),home,input.touch);
const render=(mode,action)=>{
  input.setJumpMode(mode);hud.contextAction(action?'Levar pão · 1 moeda':null,input.touch);
  swap.hidden=!action;
  previewNextAction(swap,action?{id:'loan:ask-5',label:'Pedir o leme'}:undefined);
  home.notice=action?'Mesa do pão em Cafarnaum. Compre para a viagem ou leve da sua bolsa.':'';
  draw({},0,true,action);
};
$('mk').textContent='Exploração livre';$('objt').textContent='Explore a Galileia';
$('loading-screen').dataset.state=$('start').dataset.state='ready';
hud.startCard({primary:'Iniciar jornada',note:'O progresso fica salvo automaticamente neste aparelho.'});
$('visit-label').textContent='Explorar a Galileia';
$('visit').onclick=$('visit-lake').onclick=()=>{hud.show();render('jump',false)};
window.t={input,render,hud,journal,wheel,hooks,previewNextAction,diving,recoveries:[],
  recover:()=>t.recoveries.push({paused,open:$('journal').open})};
`;
const bundle=await build({configFile:false,publicDir:false,logLevel:'error',
  plugins:[{name:'virtual-traversal',resolveId:id=>id===entry?entry:undefined,load:id=>id===entry?fixture:undefined}],
  build:{write:false,cssCodeSplit:false,rolldownOptions:{input:entry}}});
const js=bundle.output.find(a=>a.type==='chunk').code;
const css=bundle.output.find(a=>a.fileName.endsWith('.css')).source;
const html=readFileSync('index.html','utf8').replace(/<script.*?<\/script>/s,'');
const browser=await (useWebKit?webkit:chromium).launch(useWebKit?
  {executablePath:process.env.PLAYWRIGHT_WEBKIT_EXECUTABLE_PATH}:
  {executablePath:process.env.PLAYWRIGHT_EXECUTABLE_PATH,args:['--disable-gpu']});
try{
  for(const touch of [true,false]){
    const page=await browser.newPage({viewport:touch?{width:390,height:844}:{width:1280,height:800},isMobile:touch,hasTouch:touch,reducedMotion:'reduce'});
    const errors=[];
    page.on('pageerror',err=>errors.push(err.message));
    await page.route('**/*',route=>{
      const path=new URL(route.request().url()).pathname;
      if(path==='/')return route.fulfill({contentType:'text/html',body:html});
      if(/^\/src\/[\w-]+\.css$/.test(path))return route.fulfill({path:'.'+path});
      if(/^\/(fonts|images)\/[\w.-]+$/.test(path))return route.fulfill({path:'public'+path});
      return route.abort();
    });
    const shot=async name=>{if(images)await page.screenshot({path:images+'/'+(touch?'touch-':'pc-')+name+'.png'});};
    await page.goto('https://game.invalid/');
    await page.addStyleTag({content:css+'\n#c {background:linear-gradient(130deg,#fff8e1,#7ba3b7)}'});
    await page.addScriptTag({content:js});
    await page.evaluate(()=>document.fonts.ready);
    const jump=page.locator('#jump'),take=()=>page.evaluate(()=>t.input.takeJump());
    assert.equal(await page.evaluate(()=>t.input.touch),touch);
    assert.ok(await jump.isHidden());
    await shot('start');
    if(touch){
      for(const [width,height] of [[320,568],[390,844],[568,320],[844,390]]){
        await page.setViewportSize({width,height});
        for(const saved of [false,true]){
          const issues=await page.evaluate(saved=>{
            const $=id=>document.getElementById(id);
            $('visit-market').hidden=$('novo').hidden=!saved;
            $('visit-label').textContent=saved?'Retomar exploração':'Explorar Cafarnaum';
            $('go').textContent=saved?'Continuar · Missão 3 de 5':'Iniciar jornada';
            const issues=[];
            let right=0;
            for(const id of ['visit','visit-market','visit-lake']){
              const el=$(id),b=el.getBoundingClientRect();
              if(!b.width&&id==='visit-market'&&!saved)continue;
              if(b.width<44||b.height<44||b.x<right||b.right>innerWidth||b.y<0||b.bottom>innerHeight||el.scrollWidth>el.clientWidth+1)issues.push(id);
              right=b.right;
            }
            return issues;
          },saved);
          await shot('start-'+width+'x'+height+'-'+(saved?'saved':'new'));
          const hint=await page.locator('#how').boundingBox();
          assert.ok(hint&&hint.y+hint.height<=height,'starting hint is visible');
          assert.deepEqual(issues,[],width+'x'+height+' '+issues.join(', '));
        }
      }
      await page.setViewportSize({width:390,height:844});
    }
    await page.locator('[data-tool=controls]').click();
    assert.match(await page.locator('#journal').innerText(),/Impulso/iu);
    assert.match(await page.locator('#journal').innerText(),touch?/Trocar ação, depois Pedir passagem/:/Q até Pedir passagem, depois E/);
    assert.match(await page.locator('#journal').innerText(),touch?/Analógico para o lado \+ Nadar/:/A ou D \+ Espaço/);
    await shot('help');
    await page.evaluate(()=>t.journal.close());
    const lake=page.getByRole('button',{name:'Começar no cais de Cafarnaum'});
    if(touch)await lake.tap();else await lake.press('Space');
    assert.ok(!await take(),'start button leaked jump');
    assert.equal(await jump.isVisible(),touch);
    await page.keyboard.down('Space');assert.ok(await take(),'keyboard on entry');
    await page.keyboard.down('Space');assert.ok(!await take(),'held jump repeated');
    await page.keyboard.up('Space');
    await page.locator('#mapbtn').focus();
    await page.keyboard.press('Space');assert.ok(!await take(),'native button also jumped');
    for(const key of ['w','ArrowDown','q','e']){
      await page.locator('#mapbtn').focus();
      await page.keyboard.down(key);
      assert.equal(await page.evaluate(()=>document.activeElement.id),'','resuming play returns focus to the world');
      await page.keyboard.press('Space');assert.ok(await take(),'jump after leaving the map and pressing '+key);
      await page.keyboard.up(key);
      assert.deepEqual(await page.evaluate(()=>[t.input.takeFocus(),t.input.takeAction()]),[key==='q',key==='e']);
    }
    await page.keyboard.press('Control+Space');assert.ok(!await take());
    await page.keyboard.press('Shift+Space');assert.ok(await take(),'sprint jump');
    await page.evaluate(()=>document.body.appendChild(document.createElement('input')).focus());
    await page.keyboard.press('Space');assert.ok(!await take(),'typing a space');
    await page.evaluate(()=>document.activeElement.remove());
    await page.evaluate(()=>{t.input.queueJump();t.journal.open('controls')});
    assert.ok(await jump.isHidden());
    await page.keyboard.press('Space');assert.ok(!await take());
    await page.evaluate(()=>t.journal.close());
    await page.evaluate(()=>t.wheel.open());
    assert.ok(await jump.isHidden());
    await page.keyboard.press('Space');assert.ok(!await take(),'wheel selection also jumped');
    await page.evaluate(()=>t.wheel.choose(-1));
    await page.keyboard.press('Space');assert.ok(await take(),'keyboard after unpausing');
    await page.keyboard.press('Escape');
    const recover=page.getByRole('button',{name:'Voltar a lugar seguro'});
    assert.equal(await recover.count(),0,'recovery requires a callback');
    const deck=page.getByRole('region',{name:'No convés'});
    assert.equal(await deck.count(),0,'no boat hints ashore');
    await page.evaluate(()=>{t.journal.close();t.hooks.aboard=()=>true;t.journal.open('journey')});
    await deck.scrollIntoViewIfNeeded();
    assert.deepEqual(await deck.locator('dt').allTextContents(),['Pular','Nadar','Subir']);
    assert.match(await deck.innerText(),touch?/Incline o analógico para o lado/:/Segure A ou D/);
    assert.match(await deck.innerText(),touch?/toque em Subir/:/aperte Espaço/);
    await shot('aboard');
    await page.evaluate(()=>{t.hooks.aboard=()=>false});
    await page.evaluate(()=>{t.journal.close();t.hooks.recover=t.recover;t.journal.open('journey')});
    await recover.scrollIntoViewIfNeeded();
    await shot('recover');
    if(touch)await recover.tap();else await recover.press('Space');
    assert.deepEqual(await page.evaluate(()=>t.recoveries),[{paused:false,open:false}],'recover once and only after unpausing');
    assert.ok(!await take(),'recovery button leaked jump');
    if(touch){
      await page.evaluate(()=>t.render('jump',true));
      if(!useWebKit){
        const cdp=await page.context().newCDPSession(page);
        const fingers=(type,...touchPoints)=>cdp.send('Input.dispatchTouchEvent',{type,touchPoints});
        const stick=await page.locator('#joy').boundingBox(),button=await jump.boundingBox();
        const left={id:1,x:stick.x+stick.width/2,y:stick.y+3};
        const right={id:2,x:button.x+button.width/2,y:button.y+button.height/2};
        await fingers('touchStart',left);
        await fingers('touchStart',left,right);
        assert.deepEqual(await page.evaluate(()=>{
          t.input.poll();return [t.input.move.y>0,t.input.takeJump(),t.input.takeJump()];
        }),[true,true,false],'second finger jumps while steering');
        await fingers('touchEnd');
        assert.deepEqual(await page.evaluate(()=>[t.input.move.y,t.input.takeJump()]),[0,false],'release both without jumping again');
        await cdp.detach();
      }
      await page.locator('#act').press('Space');
      assert.ok(await page.evaluate(()=>t.input.takeAction())&&!await take(),'focused action');
      await page.evaluate(()=>document.activeElement.blur());
    }
    for(const [mode,label] of [['jump','Pular'],['swim','Impulso na água'],['dive','Saltar do barco e nadar'],['climb','Subir da água'],['vault','Subir na mureta']]){
      await page.evaluate(mode=>t.render(mode,false),mode);
      assert.equal(await jump.getAttribute('aria-label'),label);
      if(touch||mode!=='jump'){
        if(touch)await jump.tap();else await jump.click();
        assert.ok(await take());assert.ok(!await take());
        assert.ok(!await page.evaluate(()=>t.input.takeAction()),'jump also interacted');
      }
      await shot(mode);
    }
    await page.evaluate(()=>document.getElementById('jump').click());
    assert.ok(await take()&&!await take(),'assistive activation');
    const quick=page.locator('#quick'),before=await quick.boundingBox();
    await page.evaluate(()=>{t.input.queueJump();t.render('hidden',false);t.input.queueJump()});
    assert.ok(!await take()&&await jump.isHidden(),'aboard');
    assert.deepEqual(await quick.boundingBox(),before,'wheel must not move under the jumping thumb');
    const sizes=touch?[[320,480],[320,568],[360,640],[375,667],[390,844],[430,932],[480,320],[568,320],[640,360],[667,375],[844,390],[932,430],[1024,768]]:[[390,844],[480,320],[568,320],[820,520],[854,480],[1024,768],[1280,800],[1920,1080]];
    for(const [width,height] of sizes){
      await page.setViewportSize({width,height});
      const issues=await page.evaluate(()=>{
        const failures=[];
        const $=id=>document.getElementById(id);
        $('fps').textContent='WebGPU\n60 fps';$('fps').hidden=false;
        for(const mode of ['jump','swim','dive','climb','vault']){
          let before;
          for(const [action,dialog] of [[false,false],[true,true],[true,false]]){
            $('sub').hidden=!dialog;
            $('hud').style.setProperty('--type-scale',dialog?'1.5':'1');
            if(dialog)t.hud.conversation('Está tudo bem? Quase esbarramos um no outro. Tenha uma boa viagem até o porto.','Morador');
            t.render(mode,action);
            const rect=s=>document.querySelector(s).getBoundingClientRect();
            const preview=$('switch-action');
            if(action&&(!preview.getAttribute('aria-label')?.includes('Pedir o leme')||
              preview.dataset.preview!=='Pedir o leme'||preview.scrollWidth>preview.clientWidth+1))failures.push('crew preview');
            if(!action&&preview.hasAttribute('data-preview'))failures.push('stale preview');
            if(action&&mode==='jump'){
              for(const [id,who] of [[7,'Pescadora'],[8,'Viajante']]){
                const label='Pedir passagem · '+who;
                t.previewNextAction(preview,{id:'passage:'+id,label});
                if(preview.dataset.preview!=='Passagem'||preview.scrollWidth>preview.clientWidth+1||
                  !preview.getAttribute('aria-label').includes(who))failures.push('passage preview');
                t.hud.contextAction(label,t.input.touch);
                if($('act').getAttribute('aria-label')!==label||
                  t.input.touch&&$('actt').textContent!=='Pedir passagem')failures.push('passage action');
              }
            }
            const b=rect('#jump');
            if(!b.width&&(t.input.touch||mode!=='jump'))failures.push('missing');
            if(b.width&&(b.width<44||b.height<44||b.x<0||b.right>innerWidth||b.y<0||b.bottom>innerHeight))failures.push('reach');
            if(before&&(b.x!==before.x||b.y!==before.y))failures.push('moved');
            before=b;
            const nodes=['#jump','#act','#quick','#switch-action','#joy','#radarbtn','.mission','.game-buttons','.home-message','#prompt','#sub','#fps'];
            for(const [index,a] of nodes.entries()){
              const r=rect(a);
              if(!r.width)continue;
              if(index<4&&!document.elementFromPoint(r.x+r.width*.5,r.y+r.height*.5)?.closest(a))failures.push('covered '+a);
              for(const c of nodes.slice(index+1)){
                const q=rect(c);
                if(q.width&&r.left<q.right&&q.left<r.right&&r.top<q.bottom&&q.top<r.bottom)failures.push(a+' '+c);
              }
            }
          }
        }
        // A submerged swimmer has the return and thrust actions throughout.
        // Measure all three depth buttons with and without an anchor nearby.
        const dive={active:true,rising:false,manual:false,setTrim(){},resumeBed(){},holdHere(){}};
        $('sub').hidden=true;t.hud.conversation(null);
        $('mk').textContent='Mergulho · 2,4 m';$('objt').textContent='Subida em 21 s';
        t.render('swim',true);
        t.hud.contextAction('Voltar à superfície',t.input.touch);
        $('switch-action').hidden=false;
        t.previewNextAction($('switch-action'),{id:'anchor:tie',label:'Prender a boia'});
        for(const panel of document.querySelectorAll('.home-message'))panel.hidden=true;
        const rect=s=>document.querySelector(s).getBoundingClientRect();
        for(const manual of [false,true]){
          dive.manual=manual;
          t.diving.update(dive,true,.04,null);
          for(const button of ['#depth-up','#depth-down','#depth-mode']){
            const r=rect(button);
            if(r.width<44||r.height<44||r.x<0||r.y<0||r.right>innerWidth||r.bottom>innerHeight)failures.push('trim reach '+button);
            if(!document.elementFromPoint(r.x+r.width*.5,r.y+r.height*.5)?.closest(button))failures.push('trim covered '+button);
            for(const other of ['#jump','#act','#quick','#switch-action','#joy','#radarbtn','.mission','.game-buttons','#prompt','#fps']){
              const q=rect(other);
              if(q.width&&r.left<q.right&&q.left<r.right&&r.top<q.bottom&&q.top<r.bottom)failures.push(button+' '+other);
            }
          }
        }
        t.diving.hide();
        if(rect('#depth-up').width)failures.push('trim visible above water');
        $('mk').textContent='Exploração livre';$('objt').textContent='Explore a Galileia';
        $('fps').hidden=true;
        return Array.from(new Set(failures));
      });
      await shot(width+'x'+height);
      assert.deepEqual(issues,[],width+'x'+height+' '+issues.join(', '));
    }
    assert.deepEqual(errors,[]);
    await page.close();
  }
  console.log('Traversal controls passed in '+browser.browserType().name()+' at 21 viewport configurations, simulated input and DOM only.');
}finally{await browser.close()}
