// PORT=4173 OUT=shots/temple-walk node tools/check_temple_walk.mjs [--chromium] [--mobile]
// The driver uses keyboard and mouse events, also when testing portrait framing.
import {createRequire} from 'node:module';
import fs from 'node:fs';
import path from 'node:path';
import assert from 'node:assert/strict';
import {walkEpisode} from './temple/walk.mjs';
import {driver} from './temple/driver.mjs';
const {webkit,chromium}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_PATH||'playwright');
const out=path.resolve(process.env.OUT || 'shots/temple-walk'),wk=!process.argv.includes('--chromium'),mob=process.argv.includes('--mobile'),web=wk?webkit:chromium;
fs.mkdirSync(out,{recursive:true});
const browser=await web.launch(wk?{executablePath:process.env.PLAYWRIGHT_WEBKIT_EXECUTABLE_PATH}:{executablePath:process.env.PLAYWRIGHT_EXECUTABLE_PATH,args:['--enable-unsafe-swiftshader','--use-angle=swiftshader','--ignore-gpu-blocklist']});
const page=await browser.newPage({viewport:mob?{width:375,height:812}:{width:904,height:376},isMobile:mob,hasTouch:mob,deviceScaleFactor:1});
page.setDefaultTimeout(210000);
const errors=[],events=[];
page.on('pageerror',e=>{console.log('PAGEERROR',e.message.slice(0,180));errors.push(e.message)});
page.on('console',m=>{if(m.type()==='error'||m.text().startsWith('TRACE'))console.log(m.text().slice(0,168))});
const snap=async (label,info={})=>{
 events.push(info);console.log('CAPTURE',label,JSON.stringify(info).slice(0,162));
 await page.screenshot({path:path.join(out,label+'.jpg'),quality:92,type:'jpeg',timeout:90000});
};
await page.exposeFunction('snapStep',snap);
try{
 const url='http://127.0.0.1:'+ (process.env.PORT||4173) +'/index.html?gl=1&q=low&debug=1';
 await page.goto(url,{waitUntil:'domcontentloaded'});
 await page.locator('#episodes-btn').click();
 await snap('00-menu');
 await page.locator('#episode-templo').click();
 await page.waitForURL(/templo\.html/);
 await page.waitForFunction(()=>window.__templo||document.querySelector('#go')?.textContent.includes('Não foi possível'),null,{polling:120});
 assert.ok(await page.evaluate(()=>!!window.__templo),await page.locator('#stage').innerText());
 await page.locator('#go').click();
 const result=await page.evaluate('('+walkEpisode.toString()+')(window.__templo,('+driver.toString()+')(window.__templo),window.snapStep,(t,a)=>console.log("TRACE",t,JSON.stringify(a)))');
 assert.equal(result.turned.length,9);assert.ok(result.opened>.995);
 await page.locator('#end').waitFor({state:'visible'});await snap('12-fim');
 assert.match(await page.locator('#episode-saved').innerText(),/salva/);
 await page.locator('#end [data-destination=episodios]').click();
 await page.locator('#episodes[open]').waitFor();
 await snap('13-episodios');
 assert.equal(await page.locator('#episode-templo .ep-state').textContent(),'Concluído');
 assert.deepEqual(errors,[]);
 fs.writeFileSync(path.join(out,'percurso.json'),JSON.stringify({result,errors,events},null,2));
 console.log('PASS',JSON.stringify(result));
}finally{await browser.close()}
