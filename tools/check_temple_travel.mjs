// Exercise the two actual pages and their controls in a local production build.
// node tools/check_temple_travel.mjs [url] [directory] [--webkit] [--touch]
import { createRequire } from "node:module";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
const {webkit,chromium}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_PATH||"playwright");
const wk=process.argv.includes("--webkit"),touch=process.argv.includes("--touch");
const output=path.resolve(process.argv[3]||"shots/temple");
fs.mkdirSync(output,{recursive:true});
const browser=await (wk?webkit:chromium).launch(wk?{executablePath:process.env.PLAYWRIGHT_WEBKIT_EXECUTABLE_PATH}:
  {executablePath:process.env.PLAYWRIGHT_EXECUTABLE_PATH,args:["--enable-unsafe-swiftshader","--ignore-gpu-blocklist"]});
const [width,height]=touch?[375,812]:[1280,600];
const page=await browser.newPage({viewport:{width,height},hasTouch:touch,isMobile:touch,deviceScaleFactor:1});
page.setDefaultTimeout(180000);
const issues=[],requests=[],url=new URL(process.argv[2]||"http://localhost:4173/");
url.searchParams.set("gl","1");url.searchParams.set("q","low");url.searchParams.set("debug","1");
page.on("pageerror",e=>{issues.push(String(e));console.error(e.message.slice(0,120));});
page.on("request",r=>requests.push(r.url()));
const shot=async name=>page.screenshot({path:path.join(output,name+".jpg"),quality:92,type:"jpeg"});
const click=async s=>touch?page.locator(s).tap():page.locator(s).click();
const wait=fn=>page.waitForFunction(fn,undefined,{polling:120});
const inBounds=async selectors=>assert.deepEqual(await page.evaluate(text=>{
  const nodes=[...document.querySelectorAll(text)];
  return nodes.filter(el=>{
    const r=el.getBoundingClientRect();
    return r.width<1||r.height<1||r.x<-.1||r.y<-.1||r.right>innerWidth+.1||r.bottom>innerHeight+.1;
  }).map(x=>x.id);
},selectors),[]);
try {
  const profile={v:1,id:"journey-qa",createdAt:1,updatedAt:10,playSeconds:59,episodes:{},
    current:{episode:"mc-pescadores",mission:0,pos:{x:0,z:3},heading:.3}};
  await page.addInitScript(p=>{if(!localStorage.getItem("gta:save"))localStorage.setItem("gta:save",JSON.stringify(p));},profile);
  await page.goto(url.href,{waitUntil:"domcontentloaded"});
  await inBounds("#episodes-btn");
  await shot("01-inicio");await click("#episodes-btn");
  await page.locator("#episodes[open]").waitFor();
  await inBounds("#episodes-close,#episode-galilee,#episode-templo");
  assert.equal(await page.locator(".episode-row").count(),2);
  assert.equal(await page.locator("#episode-templo strong").textContent(),"Casa de oração");
  assert.ok(!requests.some(r=>r.includes(".wasm")||r.includes("rapier-")));
  await shot("02-episodios");console.log("EPISODES",width,height);
  await click("#episode-templo");await page.waitForURL(/templo\.html/);
  await wait(()=>window.__templo||document.querySelector("#go")?.textContent.includes("Não foi possível"));
  assert.ok(await page.evaluate(()=>!!window.__templo));
  // On a nested deployment the Galilee can preload a font successfully
  // while the Temple's own stylesheet still resolves to the host root.
  const assets = await page.evaluate(async () => {
    const base = new URL(".", location.href).href;
    const icon = document.querySelector('link[rel="icon"]').href;
    const families = ['400 16px "Marcellus"', '700 16px "Space Grotesk"', '700 16px "Space Mono"'];
    const ready = await Promise.all(families.map(async face => (await document.fonts.load(face)).length > 0));
    const fonts = performance.getEntriesByType("resource").filter(e => /\.(woff2|ttf)($|\?)/.test(e.name));
    return { fonts: ready.every(Boolean), local: fonts.every(e => e.name.startsWith(base)), icon: icon.startsWith(base) };
  });
  assert.deepEqual(assets, { fonts: true, local: true, icon: true });
  await click("#go");await wait(()=>window.__templo.info().phase==="play");
  await shot("03-entrada");await inBounds("#leave,#heading");
  await page.keyboard.down("s");
  try{await wait(()=>window.__templo.game.hero.z>24.32);}finally{await page.keyboard.up("s");}
  assert.equal(await page.locator("#actt").textContent(),"Ver Jerusalém");
  await click("#act");
  await wait(()=>Math.cos(window.__templo.cam.yaw)<-.998);
  await shot("04-mirante");
  console.log("LOOKOUT",await page.evaluate(()=>window.__templo.entry()));
  await click("#leave");await wait(()=>document.querySelector("#travel").open);
  const paused=await page.evaluate(()=>window.__templo.game.state.time);
  await page.keyboard.press("w");
  await shot("05-viagem");
  assert.equal(paused,await page.evaluate(()=>window.__templo.game.state.time));
  await click("#resume");await wait(()=>!document.querySelector("#travel").open);
  // Isolate a second hard boundary. Full continuous travel is a separate scenario.
  await page.evaluate(()=>window.__templo.teleport(19,-2,Math.PI/2));
  await page.keyboard.down("w");
  try{await wait(()=>window.__templo.game.hero.x>24.55);}finally{await page.keyboard.up("w");}
  await shot("06-portao-leste");await click("#act");
  await page.locator("#travel[open]").waitFor();
  assert.equal(await page.locator("#travel-title").textContent(),"Portão leste");
  await click("#travel [data-destination=episodios]");await page.waitForURL(/index\.html/);
  await page.locator("#episodes[open]").waitFor();
  assert.ok(await page.evaluate(()=>location.search.includes("gl=1")&&!location.search.includes("episodios=")));
  assert.deepEqual(await page.evaluate(()=>JSON.parse(localStorage.getItem("gta:save")).current),profile.current);
  await shot("07-regresso");await click("#episodes-close");
  assert.ok(!await page.locator("#episodes").isVisible());
  assert.ok(requests.some(r=>r.includes("wasm3d")&&r.includes(".wasm")));
  assert.deepEqual(issues,[]);
  console.log("PASS",width,height,"entry, viewpoint, pause, gate, return, unchanged Galilee position");
}finally{await browser.close();}
