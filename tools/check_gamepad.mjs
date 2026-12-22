// node tools/check_gamepad.mjs   (PLAYWRIGHT_PATH and PLAYWRIGHT_EXECUTABLE_PATH optional)
// Real UI modules, CSS and controller input, driven by a virtual standard pad.
// No server, GPU, hardware controller or user saves. The renderer hook below
// records requests and simulates verification. It cannot test a neural frame.
import {createRequire} from 'node:module';
import {readFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {build} from 'vite';
import assert from 'node:assert/strict';
const {chromium}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_PATH||'playwright');
const entry=resolve('virtual-gamepad.ts');
const fixture=`
import {setupGamepad} from './src/gamepad.ts';
import {setupEpisodes} from './src/episodes.ts';
import {PAD} from './src/gamepad-input.ts';
import {setupJournal} from './src/journal.ts';
import {quickWheel} from './src/quick-wheel.ts';
import {VillageTasks} from './src/oficios.ts';
import {defaults} from './src/preferences.ts';
import {setupPhoto} from './src/photo.ts';
import {setupWorldMap} from './src/worldmap.ts';
import {Terrain} from './src/terrain.ts';
import ep from './src/data/mc-pescadores.json';
import './src/oficios.css';
import './src/worldmap.css';
import './src/gamepad.css';
import './src/glass.css';
const $=s=>document.querySelector(s);
const start=$('#start'),hud=$('#hud'),playing=()=>!hud.hidden;
setupEpisodes(ep);
$('#go').disabled=false;$('#loading-screen').dataset.state=start.dataset.state='ready';
$('#go').onclick=$('#visit').onclick=()=>{start.hidden=true;hud.hidden=false;};
const sound=document.createElement('button');sound.id='soundbtn';sound.ariaPressed='true';
sound.onclick=()=>sound.ariaPressed=String(sound.ariaPressed!=='true');document.body.append(sound);
const pad={id:'Xbox',mapping:'standard',index:0,connected:true,axes:[0,0,0,0],
  buttons:Array.from({length:17},()=>({pressed:false,value:0}))};
Object.defineProperty(navigator,'getGamepads',{value:()=>[pad]});
const state={paused:false,actions:0,jumps:0,targets:0,enabled:true,compared:0,toggles:0};
const pause=on=>state.paused=on,ready=()=>!state.paused;
const home={period:'morning',bag:{grain:2,water:1,flour:0,bread:0},
  trade:{coins:1,delivered:0,destination:-1,figs:0},saveId:'test',job:null};
const cam={yaw:0,pitch:.1,dist:4.4};
const photo=setupPhoto({cam,period:()=>home.period,paused:pause,refresh(){},frame:()=>$('#c')});
const terrain=new Terrain({size:3000,step:30,n:101,sources:{},center:{nome:'Cafarnaum'},places:[],shoreline:[],
  points:{start:[0,0],beach:[0,0],simao:[0,0],barco:[0,0],barco_margem:[0,0]}},new Int16Array(10201).fill(170));
const map=setupWorldMap({terrain,image:new Image(),homes:[],episode:ep,routes:[],goals:[],buildings:[],
  activities:()=>Array.from({length:14},(_,i)=>({label:'Atividade '+i,x:i,z:i})),
  movementMargin:15,player:()=>({pos:{x:0,z:0},heading:0}),state:()=>({phase:'play',mission:0,completedAt:[]}),
  canOpen:ready,visiting:()=>true,button:$('#mapbtn'),onOpenChange:pause,pin:pin=>state.pin=pin});
const split=document.createElement('input');split.id='neural-split';split.type='range';split.hidden=true;hud.append(split);
const neural={subscribe(){},get verified(){return state.enabled},
  stats:()=>({enabled:state.enabled,verified:state.enabled,height:1080,serviceMs:0}),
  compare(){state.compared++;split.hidden=!split.hidden},toggle(){state.enabled=!state.enabled;state.toggles++}};
const journal=setupJournal({prefs:{...defaults},tasks:new VillageTasks(home),home,touch:false,quality:'ultra',fx:'master',
  backend:'Test',desktop:true,neural,fullScreen(){},village:()=>({total:0,near:0,range:0,limit:0,houses:0,pieces:0,tables:0}),playing,free:()=>true,
  discoveries:()=>[0,2],paused:pause,screen:()=>innerWidth+' × '+innerHeight,save(){},photo:photo.open,apply(){},
  canOpen:ready,route:k=>{state.route=k;map.openLocal({x:10,z:10})},guide:()=>'',
  aboard:()=>!!state.aboard,recover:()=>{state.recovered=!state.paused&&playing()}});
const wheel=quickWheel(()=>ready()&&playing(),pause,k=>{
  state.selected=k;
  if(k==='bag'||k==='settings')journal.open(k);
  if(k==='map')map.openLocal();
});
const input={queueAction(){state.actions++},queueFocus(){state.targets++},queueJump(){state.jumps++}};
const device=setupGamepad({input,map,wheel,photo,cam,neural,signal:new AbortController().signal,playing,paused:()=>!ready()});
let time=0;
const poll=(buttons=0,axes=[0,0,0,0],dt=16)=>{
  pad.axes=axes;pad.buttons.forEach((b,i)=>b.pressed=!!(buttons&(1<<i)));device.poll(time+=dt);
};
const tap=(...keys)=>{for(const key of keys){poll(PAD[key]);poll()}};
const focus=()=>{const el=document.activeElement,d=el.dataset;return el.id||d.page||d.pref||d.origin||d.do||d.place};
window.ui={PAD,device,pad,state,poll,tap,focus,split,cam,photo,sound};poll();
`;
const bundle=await build({configFile:false,publicDir:false,logLevel:'error',
  plugins:[{name:'virtual-gamepad',resolveId:id=>id===entry?entry:undefined,load:id=>id===entry?fixture:undefined}],
  build:{write:false,cssCodeSplit:false,rolldownOptions:{input:entry}}});
const code=bundle.output.find(a=>a.type==='chunk').code;
const css=bundle.output.find(a=>a.fileName.endsWith('.css')).source;
const html=readFileSync('index.html','utf8').replace(/<script.*?<\/script>/s,'');
const browser=await chromium.launch({executablePath:process.env.PLAYWRIGHT_EXECUTABLE_PATH,args:['--disable-gpu']});
try{
  const page=await browser.newPage({viewport:{width:1280,height:800},reducedMotion:'reduce'});
  const errors=[];
  page.on('pageerror',e=>errors.push(e.message));
  await page.route('**/*',route=>{
    const path=new URL(route.request().url()).pathname;
    if(path==='/')return route.fulfill({contentType:'text/html',body:html});
    if(/^\/src\/[\w-]+\.css$/.test(path))return route.fulfill({path:'.'+path});
    if(/^\/(fonts|inventory|images)\/[\w.-]+$/.test(path))return route.fulfill({path:'public'+path});
    return route.abort();
  });
  await page.goto('https://game.invalid/');
  await page.addStyleTag({content:css+'\n*{animation:none!important;transition:none!important}'});
  await page.addScriptTag({content:code});
  await page.evaluate(()=>document.fonts.ready);
  assert.deepEqual(await page.evaluate(()=>{
    const {tap,focus}=ui;
    tap('up');const open=focus();tap('south');const here=focus();
    tap('down');const there=focus();tap('east');
    return [open,here,there,document.getElementById('episodes').open,focus()];
  }),['episodes-btn','episode-galilee','episode-templo',false,'go'],'controller can reach the Temple and back out');
  assert.deepEqual(await page.evaluate(()=>{
    const {tap,focus,poll,PAD,state}=ui;
    tap('up','right','right','south');const menu=focus();
    tap('east','south');poll(PAD.south);poll(PAD.south);poll();tap('west');
    tap('north','right','west');const item=focus();tap('south');
    return [menu,state.actions,state.targets,item,state.route,focus()];
  }),['rtx-switch',1,1,'well','oven','worldmap-canvas'],'HUD and inventory route');
  assert.deepEqual(await page.evaluate(()=>{
    const {tap,focus,state}=ui;
    tap('down','down','south');const pin=state.pin?.label,canvas=focus();
    tap('l3','west','east','lb','right','right','south');
    const opened=focus();tap('east');
    return [pin,canvas,state.pin,state.selected,opened];
  }),['Atividade 0','worldmap-canvas',null,'map','worldmap-canvas'],'map list, return and tap wheel');
  assert.deepEqual(await page.evaluate(()=>{
    const {tap,poll,PAD,state,focus,device}=ui;
    poll(PAD.lb);poll(PAD.lb,[0,0,0,-1]);poll();poll();const bag=focus();tap('east');
    const walking=[0,1,0,0];poll(PAD.menu,walking);poll(0,walking);poll(0,walking,500);
    const entry=focus();poll(PAD.east,walking);poll(0,walking);const y=device.axes(.01).y;poll();
    return [state.selected,bag,entry,y];
  }),['bag','grains','map',0],'hold wheel and avoid held-stick travel through pause');
  assert.deepEqual(await page.evaluate(()=>{
    const {tap,state,split}=ui;
    tap('menu','lb','south','east','r3');const off=state.compared;
    tap('menu','lb','south','right','south','rt');const seam=split.value;
    tap('lt','r3','rt');
    return [off,state.toggles,state.compared,+seam>50,+split.value,split.hidden];
  }),[0,2,2,true,50,true],'comparison requests are gated by renderer verification');
  assert.deepEqual(await page.evaluate(()=>{
    const {poll,PAD,device,split}=ui;
    const read=(mask,axes)=>{poll(mask,axes);const s=device.depth();poll();return s?[s.up,s.down,s.change]:null};
    const out=[read(PAD.lt),read(PAD.rt),read(PAD.l3),read(PAD.l3,[.9,0,0,0])];
    split.hidden=false;out.push(read(PAD.lt));split.hidden=true;
    poll(PAD.menu);poll();out.push(read(PAD.rt));poll(PAD.east);poll();
    return out;
  }),[[true,false,false],[false,true,false],[false,false,true],[false,false,false],null,null],
    'dive controls yield to comparison, stick movement and pause');
  assert.deepEqual(await page.evaluate(()=>{
    const {tap,cam,photo}=ui;tap('down','west','north','rt');
    const shot=[photo.noHero,photo.light,cam.dist];tap('east');return [...shot,cam.dist];
  }),[true,'sunset',4.3,4.4],'photo controls restore the camera');
  assert.deepEqual(await page.evaluate(()=>{
    const {tap,poll,pad,PAD,state}=ui;
    const before=state.jumps;
    poll(PAD.east);poll(PAD.east);poll(PAD.east);poll();
    const result=[before,state.jumps,document.querySelector('#jump kbd').textContent];
    for(const id of ['DualSense','Nintendo Switch Pro','Xbox']){
      pad.id=id;poll();tap('east');
      result.push(document.querySelector('#jump kbd').textContent);
    }
    return [...result,state.jumps];
  }),[0,1,'B','○','A','B',4],'east jumps once per press and only outside panels');
  for(const [width,height] of [[1280,800],[960,540],[854,480],[390,844],[844,390],[1920,1080]]){
    await page.setViewportSize({width,height});
    const result=await page.evaluate(()=>{
      const {tap,focus,sound}=ui;
      tap('menu','lb');
      const along=direction=>{
        const rows=[];
        for(let i=0;i<15;i++){
          if(direction==='up'&&focus()==='fullscreen')tap('left','left');
          if(['rtx-switch','quality','density','clayContacts','sensitivity','subtitles','sound','autoCamera','shake','compact','fps','reset'].includes(focus()))rows.push(focus());
          if(focus()==='sound')tap('south');
          if(focus()===(direction==='down'?'reset':'rtx-switch'))break;
          tap(direction);
        }
        return rows;
      };
      const down=along('down'),muted=sound.ariaPressed,up=along('up');tap('east');
      return [down,muted,up,sound.ariaPressed];
    });
    const rows=['rtx-switch','quality','density','clayContacts','sensitivity','subtitles','sound','autoCamera','shake','compact','fps','reset'];
    assert.deepEqual(result,[rows,'false',rows.toReversed(),'true'],width+'×'+height);
  }
  assert.deepEqual(await page.evaluate(()=>{
    const {tap,poll,pad,state,PAD}=ui;
    tap('menu','lb');
    for(let i=0;i<15;i++)poll(0,[0,0,0,1],100);
    poll();const scrolled=document.querySelector('.folio').scrollTop;tap('south');
    const restored=document.querySelector('.folio').scrollTop<scrolled;
    pad.connected=false;poll();pad.connected=true;poll(PAD.south);poll();
    const unchanged=state.toggles;tap('east','lb','south');
    return [restored,unchanged,ui.device.state().mode];
  }),[true,2,'play'],'reveal offscreen targets and ignore held confirm on reconnect');
  assert.deepEqual(await page.evaluate(()=>{
    const {tap,poll,pad,state}=ui;
    state.aboard=true;
    const results=['DualSense','Nintendo Switch Pro','Xbox'].map(id=>{
      pad.id=id;poll();tap('menu');
      const label=document.querySelector('.deck-guide dd')?.textContent;
      tap('east');return label;
    });
    state.aboard=false;
    return results;
  }),['○','A','B'].map(key=>'Aperte '+key+' sem virar para saltar no lugar.'),'deck guidance follows the active controller');
  assert.deepEqual(await page.evaluate(()=>{
    const {tap,focus,state}=ui;
    tap('menu','down');
    const choice=focus();tap('south');
    return [choice,state.recovered,ui.device.state().mode];
  }),['recover',true,'play'],'controller recovery closes the journal first');
  assert.deepEqual(await page.evaluate(()=>{
    const {tap,poll,focus}=ui;
    document.querySelector('#hud').hidden=true;
    document.querySelector('#start').hidden=false;
    const lake=document.querySelector('#visit-lake'),visits=[];
    lake.onclick=()=>visits.push(focus());
    poll();
    for(const saved of [false,true]){
      document.querySelector('#visit-market').hidden=!saved;
      document.querySelector('#go').focus();
      tap('down','right','right','south');
    }
    return visits;
  }),['visit-lake','visit-lake'],'reach and select the lake with or without a checkpoint');
  assert.deepEqual(errors,[]);
  console.log('Gamepad UI passed in Chromium at 6 sizes. Virtual input and renderer hook only.');
}finally{await browser.close()}
