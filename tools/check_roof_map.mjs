// Exercises the actual map with the regional ladder data on a blank chart.
// This checks responsive UI and keyboard/touch hit testing, not the 3D world.
import {createRequire} from 'node:module';
import {readFileSync,mkdirSync} from 'node:fs';
import {resolve} from 'node:path';
import {build} from 'vite';
import assert from 'node:assert/strict';
import {world} from './region-fixture.ts';
import {roofLadders} from '../src/roof-access.ts';
import {roofCrossings} from '../src/roof-crossings.ts';
import {roofTownAt} from '../src/worldmap-terraces.ts';
import {TERRACES_PER_PAGE} from '../src/terrace-browser.ts';
const {chromium,webkit}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_PATH||'playwright');
const wk=process.argv.includes('--webkit'),out=process.argv.find(a=>a.startsWith('--shots='))?.slice(8);
if(out)mkdirSync(out,{recursive:true});
const {city,physics}=world(),ladders=roofLadders(city.homes,physics),pairs=roofCrossings(ladders);
const entry=resolve('virtual-roof-map.ts');
const fixture=String.raw`
import {setupWorldMap} from './src/worldmap.ts';
import {Terrain} from './src/terrain.ts';
import ep from './src/data/mc-pescadores.json';
import './src/worldmap.css';
import './src/gamepad.css';
import './src/glass.css';
document.querySelector('#start').hidden=true;
document.querySelector('#hud').hidden=false;
const terrain=new Terrain({size:40000,step:400,n:101,sources:{},center:{nome:'Galileia'},places:[],shoreline:[],
 points:{start:[0,0],beach:[0,0],simao:[0,0],barco:[0,0],barco_margem:[0,0]}},new Int16Array(10201).fill(170));
window.placed=null;
const map=setupWorldMap({terrain,image:new Image(),homes:[],episode:ep,routes:[],goals:[],buildings:[],
 ladders:window.fixtureLadders,movementMargin:15,player:()=>({pos:{x:0,z:0},heading:0}),
 state:()=>({phase:'play',mission:0,completedAt:[]}),canOpen:()=>true,visiting:()=>true,
 button:document.querySelector('#mapbtn'),onOpenChange:()=>{},pin:pin=>window.placed=pin});
document.querySelector('#mapbtn').click();
`;
const bundle=await build({configFile:false,publicDir:false,logLevel:'error',
 plugins:[{name:'virtual-roof-map',resolveId:id=>id===entry?entry:undefined,load:id=>id===entry?fixture:undefined}],
 build:{write:false,cssCodeSplit:false,rolldownOptions:{input:entry}}});
const code=bundle.output.find(a=>a.type==='chunk').code;
const css=bundle.output.find(a=>a.fileName.endsWith('.css')).source;
const html=readFileSync('index.html','utf8').replace(/<script.*?<\/script>/s,'');
const browser=await (wk?webkit:chromium).launch(wk?{executablePath:process.env.PLAYWRIGHT_WEBKIT_EXECUTABLE_PATH}:
 {executablePath:process.env.PLAYWRIGHT_EXECUTABLE_PATH,args:['--disable-gpu']});
const sizes=[[390,690],[320,568],[430,932],[375,667],[480,320],[568,320],[844,390],[1024,768],[1280,800]];
try{
 for(const [width,height] of sizes){
  const touch=width<900,errors=[];
  const page=await browser.newPage({viewport:{width,height},hasTouch:touch,isMobile:touch,reducedMotion:'reduce'});
  page.setDefaultTimeout(7200);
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
  await page.evaluate(items=>window.fixtureLadders=items,ladders);
  await page.addScriptTag({content:code});
  await page.evaluate(()=>document.fonts.ready);
  const tap=async id=>await page.locator('#worldmap-'+id)[touch?'tap':'click']();
  const save=async name=>{if(out)await page.screenshot({path:resolve(out,width+'-'+name+'.png')})};
  const rows=page.locator('.map-roof-stops button'),status=page.locator('.map-roof-nav span');
  const search=page.locator('#worldmap-nearby-search');
  try{
   await tap('nearby');await tap('terraces');
   assert.equal(await rows.count(),TERRACES_PER_PAGE);
   await save('a');
   const audit=()=>page.evaluate(()=>{
    const scroll=document.querySelector('.worldmap-scroll'),first=document.querySelector('.map-roof-stops button');
    const r=scroll.getBoundingClientRect(),b=first.getBoundingClientRect(),d=document.getElementById('worldmap');
    const buttons=[...scroll.querySelectorAll('.map-roof-browser button')].filter(b=>b.offsetHeight>0);
    return {overflow:Math.max(scroll.scrollWidth-scroll.clientWidth,d.scrollWidth-d.clientWidth),
     first:Math.round(r.bottom-b.bottom),width:innerWidth,
     spill:buttons.filter(b=>b.scrollWidth>b.clientWidth+2||b.offsetHeight<43).map(b=>b.id)};
   });
   const initial=await audit();
   console.log(width,height,JSON.stringify(initial));
   assert.ok(initial.overflow<=2);assert.deepEqual(initial.spill,[]);
   assert.ok(initial.first>=-1,'First address below fold');
   assert.equal(await status.textContent(),'1–8 de '+ladders.length);
   if(width===390){
    const seen=[];
    for(let offset=0;offset<ladders.length;offset+=TERRACES_PER_PAGE){
     const ids=await rows.evaluateAll(nodes=>nodes.map(n=>Number(n.id.split('-').at(-1))-1));
     seen.push(...ids);assert.ok(ids.length<=TERRACES_PER_PAGE);
     if(seen.length<ladders.length)await tap('roof-next');
    }
    assert.deepEqual(new Set(seen),new Set(ladders.map(l=>l.home)));
    assert.equal(seen.length,ladders.length);
    assert.ok(await page.locator('#worldmap-roof-next').isDisabled());
    await tap('roof-prev');await tap('terraces');
   }
   await tap('roof-cities');await save('b');
   const visible=page.locator('.map-roof-towns button');
   const available=await visible.allTextContents();
   assert.equal(available.length,7);
   const filter='Tibérias';
   await tap('roof-city-'+available.indexOf(filter));
   await tap('roof-pairs');await save('c');
   const list=ladders.filter(l=>roofTownAt(l.start)===filter&&pairs.has(l.home));
   assert.ok(list.length>0);
   assert.equal(await status.textContent(),'1–'+Math.min(8,list.length)+' de '+list.length);
   assert.equal(await search.inputValue(),'salto '+filter);
   assert.deepEqual((await audit()).spill,[]);
   await search.fill('terraço '+(list[0].home+1));
   assert.equal(await rows.count(),1);
   assert.equal(await page.evaluate(()=>window.placed),null);
   if(touch)await rows.first().tap();
   else{
    await search.press('Enter');
    assert.ok(await rows.evaluateAll(rows=>rows.includes(document.activeElement)));
    assert.equal(await page.evaluate(()=>window.placed),null);
    await page.keyboard.press('Enter');
   }
   assert.equal(await page.evaluate(()=>window.placed?.label),'Terraço · Casa '+(list[0].home+1));
   await tap('nearby-clear');assert.equal(await rows.count(),0);
   assert.deepEqual(errors,[]);
  }catch(error){await save('erro');console.error(width,errors);throw error}
  finally{await page.close()}
 }
 console.log('ROOF MAP OK',wk?'webkit':'chromium',sizes.length,ladders.length,pairs.size);
}finally{await browser.close()}
