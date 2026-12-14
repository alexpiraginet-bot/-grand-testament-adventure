// Local disposable browser for travel tests. Freeze the game clock after the menu.
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
import {mkdirSync} from 'node:fs';
const {chromium,webkit}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_PATH||'playwright');
const option=k=>process.argv.find(s=>s.startsWith('--'+k+'='))?.slice(k.length+3);
const base=new URL(option('url')??'http://127.0.0.1:4173');
assert.ok(base.protocol==='http:'&&['127.0.0.1','localhost','[::1]'].includes(base.hostname));
const wk=process.argv.includes('--webkit'),touch=!process.argv.includes('--desktop')&&(wk||process.argv.includes('--touch')),shots=option('shots');
if(shots)mkdirSync(shots,{recursive:true});
const browser=await (wk?webkit:chromium).launch(wk?{executablePath:process.env.PLAYWRIGHT_WEBKIT_EXECUTABLE_PATH}:
  {executablePath:process.env.PLAYWRIGHT_EXECUTABLE_PATH,args:['--enable-unsafe-swiftshader','--use-angle=swiftshader','--ignore-gpu-blocklist']});
const p=await browser.newPage({viewport:touch?{width:390,height:690}:{width:800,height:450},deviceScaleFactor:1,hasTouch:touch,isMobile:touch});
const errors=[];
p.on('console',msg=>{
 if(msg.type()==='error'&&/shader|GLSL|WebGL|pipeline|Three\./i.test(msg.text())){
  errors.push(msg.text().slice(0,300));console.error(errors.at(-1));
 }
});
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
 window.fixedStep=(dt)=>{
  if(tick===null){
   tick=realNow();
   for(const q of queue.values())if(q.live!=null)cancel(q.live);
  }
  tick+=dt*1000;
  const frame=queue;queue=new Map();
  for(const q of frame.values())q.callback(tick);
 };
});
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
  if(on){await p.keyboard.down('Shift');await p.keyboard.down('w')}
  else{await p.keyboard.up('w');await p.keyboard.up('Shift')}
  return;
 }
 await p.evaluate(on=>{
  const box=document.getElementById('joy').getBoundingClientRect();
  const stick=(phase,y)=>{
   const e=new Event('touch'+phase,{bubbles:true,cancelable:true});
   Object.defineProperty(e,'changedTouches',{value:[{identifier:55,clientX:box.left+box.width/2,clientY:box.top+box.height/2-y}]});
   document.querySelector('#c').dispatchEvent(e);
  };
  if(on){stick('start',0);stick('move',82)}else stick('end',0);
 },on);
}
export {option,base,shots,browser,p,touch,errors,touchButton,walking};
