// Start a real visit or campaign, enter via Mapa → Guia or the Bible and
// return to Galilee. No seeded position, save editing or teleportation.
// node tools/check_temple_roundtrip.mjs [url] [output] [--story | --bible] [--webkit] [--touch]
import {createRequire} from "node:module";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";

const {webkit,chromium}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_PATH || "playwright");
const bible=process.argv.includes("--bible");
const wk=process.argv.includes("--webkit"),story=bible||process.argv.includes("--story"),touch=process.argv.includes("--touch");
const url=new URL(process.argv[2]||"http://127.0.0.1:4173/");
const dir=path.resolve(process.argv[3]||"shots/temple-roundtrip");
fs.mkdirSync(dir,{recursive:true});
for(const [key,v] of Object.entries({gl:"1",q:"low",fx:"off",debug:"1"}))url.searchParams.set(key,v);
const browser=await(wk?webkit:chromium).launch(wk?{executablePath:process.env.PLAYWRIGHT_WEBKIT_EXECUTABLE_PATH}:
  {executablePath:process.env.PLAYWRIGHT_EXECUTABLE_PATH,args:["--enable-unsafe-swiftshader","--use-angle=swiftshader","--ignore-gpu-blocklist"]});
const viewport=touch?{width:390,height:844}:{width:960,height:475};
const page=await browser.newPage({viewport,isMobile:touch,hasTouch:touch,deviceScaleFactor:1});
page.setDefaultTimeout(180000);
const errors=[];
page.on("domcontentloaded",()=>console.log("OPEN",new URL(page.url()).pathname));
page.on("pageerror",e=>{console.log("Page error",e.message.slice(0,160));errors.push(e.message)});
page.on("console",m=>{if(m.type()==="error")console.log("Console",m.text().slice(0,132))});
const snap=label=>page.screenshot({path:path.join(dir,label+".jpg"),quality:93,type:"jpeg"});
const click=s=>touch?page.locator(s).tap():page.locator(s).click();
const wait=(fn,timeout=180000)=>page.waitForFunction(fn,undefined,{polling:180,timeout});
const position=()=>page.evaluate(()=>{
  const g=window.__gta;
  return {visit:g.visiting(),mission:g.state.mission,x:g.player.pos.x,z:g.player.pos.z,phase:g.state.phase};
});
const ready=async()=>{
  await wait(()=>window.__gta||document.querySelector("#loading-actions:not([hidden])"));
  const status=await page.evaluate(()=>({ok:!!window.__gta,stage:document.getElementById("loading-stage").textContent}));
  assert.ok(status.ok,status.stage);
};
try{
  await page.goto(url.href,{waitUntil:"domcontentloaded"});
  await ready();
  console.log("READY",await position());
  await click(story?"#go":"#visit");
  await wait(()=>window.__gta.state.phase!=="intro");
  const start=await page.evaluate(()=>window.__gta.traversal().time);
  await page.keyboard.down("w");
  try{await page.waitForFunction(t=>window.__gta.traversal().time>t+.52,start,{polling:85})}
  finally{await page.keyboard.up("w")}
  console.log("WALKED",await position());
  if(bible){
    await click("#obj");
    await page.locator("#biblia[open]").waitFor();
    await click(".bible-entry.is-temple summary");
    await page.locator("a.bible-temple").scrollIntoViewIfNeeded();
  }else{
    await click("#mapbtn");await click("#worldmap-guide");
  }
  const before=await position();
  assert.equal(before.visit,!story);console.log("BEFORE",before);
  const reading=()=>page.evaluate(()=>{
    const {step,read,sealed}=window.__gta.bible();
    return {step,read,sealed};
  });
  const originalReading=await reading();
  if(story)assert.equal(originalReading.sealed,!bible);
  await snap(bible?"01-biblia":"01-guia");
  await click(bible?"a.bible-temple":"a.map-temple");
  await page.waitForURL(/templo\.html/);
  await wait(()=>!!window.__templo);await click("#go");
  await wait(()=>window.__templo.game.state.phase==="play");await click("#leave");
  await page.locator("#travel[open]").waitFor();
  assert.ok((await page.locator("#travel-text").textContent()).includes(story?"a jornada":"a exploração"));
  await snap("02-voltar");
  await click("#travel-back");await page.waitForURL(/index\.html/);await ready();
  const after=await position();
  console.log("AFTER",after);
  assert.notEqual(after.phase,"intro");
  assert.equal(after.visit,before.visit);assert.equal(after.mission,before.mission);
  assert.ok(Math.hypot(after.x-before.x,after.z-before.z)<.1);
  assert.ok(await page.locator("#hud").isVisible());
  assert.deepEqual(await reading(),originalReading);
  if(bible){
    await wait(()=>document.querySelector("#objt")?.textContent==="Desça até a praia");
    console.log("READING",originalReading);
  }
  await snap("03-galileia");
  // Reloading a URL must not restore play a second time.
  await page.reload({waitUntil:"domcontentloaded"});await ready();
  assert.equal((await position()).phase,"intro");
  assert.deepEqual(errors,[]);
  console.log("PASS",story?"story":"exploration",wk?"WebKit":"Chromium",viewport.width,viewport.height);
}catch(e){
  console.error("Status",await page.evaluate(()=>[location.pathname,document.querySelector("#loading-stage")?.textContent,
    document.querySelector("#go")?.textContent,document.querySelector("dialog[open]")?.id]).catch(()=>[]));
  await snap("falha").catch(()=>{});
  throw e;
}finally{await browser.close()}
