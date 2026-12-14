// node tools/windows/compare-recovery.mjs path/to/controls [path/to/preview] > recovery.json
// A1.log, B1.log, ... pair by suffix. P1.log, ... are optional. Never average
// per-frame FPS. Windows include the interval from F8 to the first callback.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFileSync,readdirSync} from 'node:fs';
import {join} from 'node:path';
import {pathToFileURL} from 'node:url';
const builds={A:'a0b55cb77b1936651758460eec48f17f1f6a8925',B:'d72be62e9ca2caf6ec0fd457915a24ae6e497ac3'};
const scenes=['vila','patio'];
const sum=xs=>xs.reduce((s,x)=>s+x,0);
const sorted=xs=>[...xs].sort((a,b)=>a-b);
const median=xs=>{const t=sorted(xs);return (t[(xs.length-1)>>1]+t[xs.length>>1])/2};
const maxDiff=(a,b)=>Math.max(...a.map((x,i)=>Math.abs(x-b[i])));
export function stats(t){
  assert.ok(t.length&&t.every(x=>Number.isFinite(x)&&x>0),'invalid intervals');
  const s=sorted(t),pct=f=>s[Math.ceil(f*s.length)-1],ms=sum(t)/t.length;
  return {n:t.length,fps:1000/ms,mean:ms,p50:pct(.50),p95:pct(.95),max:s.at(-1)};
}
export function recovery(native,off){
  const base=stats(native),blocks=[];
  const limits={fps:base.fps-3,p50:base.p50+Math.max(1,.1*base.p50),p95:base.p95+Math.max(2,.2*base.p95)};
  let run=0,at=null,confirmed=null;
  for(let i=0;i+30<=off.length;i+=30){
    const s=stats(off.slice(i,i+30));
    const ok=s.fps>=limits.fps&&s.p50<=limits.p50&&s.p95<=limits.p95;
    blocks.push({...s,ok});
    run=ok?run+1:0;
    if(run===3&&at===null){
      at=sum(off.slice(0,i-60));confirmed=sum(off.slice(0,i+30));
    }
  }
  return {at,confirmed,observed:sum(off),limits,blocks};
}
export function oldWindow(off){
  // Approximate the R36 wait(900 ms) + 24 callbacks. The first callback
  // after t=900 is warm-up #1. No attempt to align a Windows timer exactly.
  let t=0;
  const warm=off.findIndex(dt=>(t+=dt)>900);
  assert.ok(warm>=0&&warm+24+180<=off.length,'short post-filter trace');
  const from=warm+24;
  return {...stats(off.slice(from,from+180)),from,fromMs:sum(off.slice(0,from))};
}
function parse(dir,file){
  const bytes=readFileSync(join(dir,file)),source=bytes.toString('utf8').replace(/^\uFEFF/,'');
  const lines=source.trim().split(/\r?\n/);
  assert.ok(!/^(FAIL|ERR|REJECT)/m.test(source)&&lines.at(-1).includes('FIM'),file+' aborted');
  const rows=k=>lines.filter(l=>l.startsWith(k+' ')).map(l=>JSON.parse(l.slice(k.length+1)));
  const [env]=rows('ENV'),[done]=rows('PASS'),windows=rows('WINDOW');
  const who=file[0],round=Number(file.slice(1,-4)),profile='Cafarnaum.Teste-R37-'+(who==='P'?'Previa':'Controle'+who)+'.Probe';
  assert.ok(lines.includes('Perfil '+profile),file+' wrong profile');
  assert.ok(env&&done&&windows.length===6&&done.round===round&&env.round===round,file);
  assert.ok(/^[\da-f]{40}$/.test(env.build)&&env.build===done.build,file+' build');
  if(who!=='P')assert.equal(env.build,builds[who]);
  assert.deepEqual(env.window,[1920,1080]);
  assert.deepEqual(env.display,{width:2560,height:1440,quality:'ultra',fx:'master'});
  assert.equal(env.backend,'WebGPU');
  assert.deepEqual(rows('SCENE').map(v=>v.name),round%2?scenes:[...scenes].reverse());
  const data={};
  for(const name of scenes){
    const w=windows.filter(v=>v.name===name);
    assert.deepEqual(w.map(v=>[v.mode,v.times.length]),[['native',300],['filter',180],['off',480]]);
    const [n,f,p]=w,pose=n.start;
    assert.ok(pose.length===8&&w.every(v=>v.drift<.05&&maxDiff(v.start,pose)<.05&&maxDiff(v.end,pose)<.05),name+' drift');
    const native=stats(n.times),filter=stats(f.times),first=stats(p.times.slice(0,180)),old=oldWindow(p.times);
    data[name]={pose,drift:Math.max(...w.map(v=>v.drift)),native,filter,first,old,tail:stats(p.times.slice(-180)),
      firstFrame:p.times[0],handler:p.switchCost,drained:p.drained,delta:first.fps-native.fps,oldVsNative:old.fps-native.fps,
      recovery:recovery(n.times,p.times)};
  }
  return {who,round,profile,file,sha256:createHash('sha256').update(bytes).digest('hex'),env,data};
}
export function compare(paths){
  const runs=paths.flatMap(path=>readdirSync(path).filter(f=>/^[ABP][1-9]\d*\.log$/.test(f)).map(f=>parse(path,f)));
  const lookup=new Map(runs.map(r=>[r.file,r]));
  assert.equal(lookup.size,runs.length,'duplicate run');
  const groups=runs.some(r=>r.who==='P')?['A','B','P']:['A','B'];
  const rounds=[...new Set(runs.map(r=>r.round))].sort((a,b)=>a-b);
  assert.ok(rounds.length>=3,'need at least 3 paired rounds');
  assert.equal(runs.length,rounds.length*groups.length,'incomplete pairs');
  assert.equal(new Set(runs.map(r=>r.env.gpu)).size,1,'GPU mismatch');
  for(const who of groups)assert.equal(new Set(runs.filter(r=>r.who===who).map(r=>r.env.build)).size,1,'mixed builds');
  const byScene={};
  for(const scene of scenes){
    const ref=runs[0].data[scene].pose;
    const maxPoseDelta=Math.max(...runs.map(r=>maxDiff(r.data[scene].pose,ref)));
    assert.ok(maxPoseDelta<.05,scene+' camera mismatch');
    const byRound=rounds.map(round=>{
      const view=g=>lookup.get(g+round+'.log').data[scene];
      const diff=(a,b)=>Object.fromEntries(['native','filter','first','old','tail'].map(k=>[k,{
        fps:view(b)[k].fps-view(a)[k].fps,p50:view(b)[k].p50-view(a)[k].p50,p95:view(b)[k].p95-view(a)[k].p95
      }]));
      return {round,BA:diff('A','B'),...(groups.includes('P')?{PB:diff('B','P'),PA:diff('A','P')}:{})};
    });
    const summary={};
    for(const who of groups){
      const s=runs.filter(r=>r.who===who).map(r=>r.data[scene]);
      const med=f=>median(s.map(f)),num=f=>s.filter(f).length;
      const windows=Object.fromEntries(['native','filter','first','old','tail'].map(k=>[k,{
        fps:med(v=>v[k].fps),p50:med(v=>v[k].p50),p95:med(v=>v[k].p95)
      }]));
      const all=num(v=>v.recovery.at===null)===0;
      summary[who]={...windows,firstFrame:med(v=>v.firstFrame),drained:med(v=>v.drained),
        at:all?med(v=>v.recovery.at):null,confirmed:all?med(v=>v.recovery.confirmed):null,
        censored:num(v=>v.recovery.at===null),firstDeficits:num(v=>v.delta< -3),oldDeficits:num(v=>v.oldVsNative< -3)};
    }
    const pairs={};
    for(const key of Object.keys(byRound[0]).filter(k=>k!=='round')){
      pairs[key]=Object.fromEntries(Object.keys(byRound[0][key]).map(k=>{
        const v=byRound.map(r=>r[key][k]);
        return [k,{deficits:v.filter(x=>x.fps< -3).length,fps:median(v.map(x=>x.fps)),
          p50:median(v.map(x=>x.p50)),p95:median(v.map(x=>x.p95))}];
      }));
    }
    byScene[scene]={maxPoseDelta,summary,pairs,byRound};
  }
  return {rounds,byScene,runs};
}
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href)
  console.log(JSON.stringify(compare(process.argv.slice(2)),null,2));
