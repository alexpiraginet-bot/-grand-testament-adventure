import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {decodeHeights,Terrain} from '../src/terrain.ts';
import {GalileeField} from '../src/galilee-field.ts';
import {accessTrails} from '../src/galilee-access.ts';
import {galileeRoads} from '../src/galilee-roads.ts';
import {GALILEE_SITES} from '../src/galilee-sites.ts';
import {galileeTowns} from '../src/galilee-towns.ts';
import {galileeGrove} from '../src/galilee-grove.ts';
import {CELL,groveLayout,type StandKind} from '../src/galilee-grove-layout.ts';
import {grove} from '../src/grove.ts';
import {plantVillage} from '../src/grove-layout.ts';
import {COVER_TILE,createCoverField} from '../src/ground-cover-layout.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';
import {distanceToSegment,insideObstacle,missionRoutes} from '../src/world-layout.ts';

const read=(path:string)=>readFileSync(new URL('../public/world/'+path,import.meta.url));
const json=(path:string)=>JSON.parse(read(path+'.json').toString());
const base=()=>new Terrain(json('cafarnaum'),decodeHeights(json('cafarnaum-heights')));
const terrain=base();
terrain.extend(new GalileeField(read('galilee-r17.bin'),terrain));
const roads=galileeRoads(terrain),towns=galileeTowns(terrain,roads,434);
const paths=[...roads,...accessTrails(),...towns.flatMap(t=>t.streets)];
const lots=towns.flatMap(t=>[...t.boxes,...t.thresholds]);
const segments=paths.flatMap(r=>r.points.slice(1).map((p,i)=>({
  ax:r.points[i].x,az:r.points[i].z,bx:p.x,bz:p.z,r:(r.width??4.8)/2,
})));
const cell=(v:number)=>Math.floor(v/CELL);

test('regional stands match rendered triangles and keep dry margins, roads and doors clear',()=>{
  const field=groveLayout(terrain,paths,lots);
  const counts:Record<StandKind,number>={olive:0,palm:0,basalt:0,course:0,brush:0,oats:0};
  const samples=[...GALILEE_SITES.map(site=>site.square),...roads.flatMap(r=>
    [0,.25,.5,.75,1].map(t=>r.points[Math.floor((r.points.length-1)*t)]))];
  const seen=new Set<number>();
  for(const at of samples){
    const ix=cell(at.x),iz=cell(at.z),key=ix+iz*65536;
    if(seen.has(key))continue;
    seen.add(key);
    const c=field.cell(ix,iz),x=(ix+.5)*CELL,z=(iz+.5)*CELL;
    const local=lots.filter(b=>Math.hypot(b.x-x,b.z-z)<CELL+Math.hypot(b.hx,b.hz));
    const nearby=segments.filter(s=>distanceToSegment(x,z,s)<CELL+s.r);
    for(const p of [...c.roots,...field.carpet(c)]){
      counts[p.kind]++;
      assert.equal(cell(p.x),ix);assert.equal(cell(p.z),iz);
      assert.ok(Math.hypot(p.x,p.z)>=510);
      assert.ok(Math.abs(p.y-renderedGroundHeight(terrain,p.x,p.z))<1e-7);
      assert.ok(Number.isFinite(p.distantY+p.dx+p.dz));
      for(let i=0;i<12;i++){
        const angle=Math.PI*i/6;
        assert.ok(renderedGroundHeight(terrain,p.x+20*Math.cos(angle),p.z+20*Math.sin(angle))>0);
      }
      for(const s of nearby)assert.ok(distanceToSegment(p.x,p.z,s)>s.r+p.radius);
      for(const b of local)assert.equal(insideObstacle(p.x,p.z,b,p.kind==='oats'?4:10),false);
      for(const {square:q} of GALILEE_SITES)assert.ok(Math.hypot(p.x-q.x,p.z-q.z)>14);
      if(p.radius)assert.ok(field.blocked(p.x,p.z,0));
    }
  }
  for(const k of Object.keys(counts) as StandKind[])assert.ok(counts[k]>0,k);
  assert.ok(field.stats().queries<=64);
  field.dispose();
});

test('ground cover keeps plants out of both regional trails and the streets of remote towns',()=>{
  const f=createCoverField(terrain,{lanes:paths,routes:[],obstacles:[],doors:[],trees:[],low:false,ultra:true});
  let grasses=0,stones=0;
  for(let i=0;i<segments.length;i+=47){
    const s=segments[i],x=(s.ax+s.bx)*.5,z=(s.az+s.bz)*.5;
    const ix=Math.floor(x/COVER_TILE),iz=Math.floor(z/COVER_TILE);
    for(let j=iz-1;j<=iz+1;j++)for(let k=ix-1;k<=ix+1;k++){
      for(const p of f.tile(k,j)){
        if(p.kind==='stone')stones++;
        if(p.kind!=='grass'&&p.kind!=='herb')continue;
        assert.ok(distanceToSegment(p.x,p.z,s)>=s.r+.163*Math.max(p.width,p.depth)-1e-6);
        assert.ok(Math.abs(p.y-renderedGroundHeight(terrain,p.x,p.z))<1e-7);
        grasses++;
      }
    }
  }
  assert.ok(grasses>350&&stones>350);
  f.dispose();
});

test('cell eviction and out-of-view collision probes cannot change the grove',()=>{
  const f=groveLayout(terrain,paths,lots);
  const ix=cell(-3953),iz=cell(1339);
  const c=f.cell(ix,iz);f.carpet(c);
  assert.ok(c.roots.length>0);
  for(let i=0;i<85;i++)f.cell(i,-113);
  const d=f.cell(ix,iz,true);f.carpet(d);
  assert.notEqual(d,c);assert.deepEqual(d,c);
  for(let i=0;i<130;i++)f.blocked(79*i,-3020,.5);
  assert.equal(f.cell(ix,iz),d);
  assert.ok(f.stats().queries<=64);
  assert.equal(f.blocked(0,0,.5),false);
  assert.equal(f.blocked(NaN,0,.5),false);
  assert.equal(f.blocked(16750,-5,.5),false);
  for(const {square:p} of GALILEE_SITES)assert.equal(f.blocked(p.x,p.z,14),false);
  for(const s of segments)assert.equal(f.blocked((s.ax+s.bx)/2,(s.az+s.bz)/2,s.r),false);
  f.dispose();
});

function residents(scene:THREE.Scene){
  return scene.getObjectByName('Bosques da Galileia')!.children as THREE.InstancedMesh[];
}
function inspect(scene:THREE.Scene,view:{x:number;z:number},system:ReturnType<typeof galileeGrove>){
  const stats=system.diagnostics();
  const occupied=new Set<string>(),solids=new Set<string>();
  const trees=residents(scene);
  assert.equal(trees.length,23);
  for(const m of trees){
    assert.equal(m.visible,m.count>0);
    assert.ok(m.count<=m.instanceMatrix.count);
    const [,kind,tier,surface]=m.name.split('-');
    if(surface==='1'){
      const trunk=trees.find(t=>t.name==='galilee-'+kind+'-'+tier+'-0')!;
      assert.equal(m.count,trunk.count);
      assert.equal(m.instanceMatrix,trunk.instanceMatrix);
      assert.ok(m.instanceColor);
      continue;
    }
    const shade=kind==='contact';
    if(shade)assert.ok(!m.castShadow);
    for(let i=0;i<m.count;i++){
      const matrix=new THREE.Matrix4().fromArray(m.instanceMatrix.array,i*16);
      const v=matrix.elements,x=v[12],y=v[13],z=v[14],id=x+'|'+z;
      assert.ok(matrix.determinant()>0);
      if(Math.hypot(x-view.x,z-view.z)<150)
        assert.ok(Math.abs(y-(shade?.003:0)-renderedGroundHeight(terrain,x,z))<.001,
          m.name+' '+[x,y,z,renderedGroundHeight(terrain,x,z)]);
      if(shade)continue;
      assert.ok(!occupied.has(id),m.name+': '+id);occupied.add(id);
      if(kind==='olive'||kind==='palm'||kind==='basalt'){
        assert.equal(system.blocked(x,z,0),true);solids.add(id);
      }
    }
  }
  assert.equal(occupied.size,stats.trees+stats.rocks+stats.shrubs+stats.tufts+stats.courses);
  assert.equal(solids.size,stats.trees+stats.rocks);
  assert.ok(stats.cells<=(stats.mobile?95:225));
  assert.ok(stats.instanceBytes<(stats.mobile?1150000:3300000));
  return solids;
}

test('both profiles stream from cell to cell and restore the same colliders and slots after travel',async()=>{
  const target={x:-3963,z:1334};
  const probes=groveLayout(terrain,paths,lots);
  const root=probes.cell(cell(target.x),cell(target.z)).roots[0];
  assert.ok(root);
  for(const mobile of [false,true]){
    const scene=new THREE.Scene(),system=galileeGrove(scene,terrain,paths,lots,mobile);
    await system.ready;
    assert.equal(system.blocked(root.x,root.z,.1),true);
    assert.equal(system.diagnostics().cells,0);
    function settle(p:{x:number;z:number}){
      system.update(p,0);
      for(let i=1;i<110&&system.diagnostics().pending;i++)system.update(p,i);
      const done=system.diagnostics();
      assert.equal(done.pending,0);
      system.update(p,110);
      assert.equal(system.diagnostics().updates,done.updates);
      return inspect(scene,p,system);
    }
    const first=settle(target);
    const initial=system.diagnostics();
    assert.ok(initial.trees>200&&initial.palms>15&&initial.rocks>0&&initial.shrubs>0&&initial.tufts>0);
    assert.equal(initial.draws,residents(scene).filter(m=>m.visible).length);
    const oracle=new Set<string>();
    for(let i=-8;i<=8;i++)for(let j=-8;j<=8;j++){
      const c=probes.cell(cell(target.x)+i,cell(target.z)+j);
      for(const p of c.roots){
        const radius=p.kind==='basalt'?(mobile?122:206):initial.radius;
        if(Math.hypot(p.x-target.x,p.z-target.z)<radius)oracle.add(Math.fround(p.x)+'|'+Math.fround(p.z));
      }
    }
    assert.deepEqual(first,oracle);
    for(let i=1;i<=190;i++){
      const p={x:target.x-3.52*i,z:target.z+1.86*i};
      system.update(p,110+i);
      if(i%47===0)inspect(scene,p,system);
    }
    settle({x:15290,z:-15150});
    assert.equal(settle({x:80,z:6032}).size,0);
    assert.deepEqual(settle(target),first);
    system.dispose();system.dispose();system.update(target,0);
    assert.equal(system.blocked(root.x,root.z,0),false);
    assert.equal(system.diagnostics().cells,0);
    assert.equal(scene.children.length,0);
  }
  probes.dispose();
});

test('borrowed tree geometry survives independent shutdown, local-only terrain stays empty',async()=>{
  const scene=new THREE.Scene(),village=grove(terrain,[],[],true);
  const core=new THREE.Group();core.userData.treeBlocked=village.treeBlocked;
  core.add(...village.pools);scene.add(core);
  const system=galileeGrove(scene,terrain,paths,lots,true);
  await system.ready;
  const olive=residents(scene).find(m=>m.name==='galilee-olive-0-0')!;
  const original=core.getObjectByName('grove-olive')!.children[0] as THREE.InstancedMesh;
  assert.equal(olive.geometry,original.geometry);
  assert.equal(olive.material,original.material);
  assert.notEqual(olive.instanceMatrix,original.instanceMatrix);
  let releases=0;
  original.geometry.addEventListener('dispose',()=>releases++);
  const far=residents(scene).find(m=>m.name==='galilee-olive-3-1')!;
  far.geometry.addEventListener('dispose',()=>releases++);
  system.dispose();system.dispose();
  assert.equal(releases,1);
  assert.equal(scene.children[0],core);
  const local=galileeGrove(scene,base(),[],[],true);
  local.update({x:1260,z:-860},0);
  assert.equal(local.diagnostics().trees,0);
  assert.equal(local.blocked(1200,-800,.6),false);
  local.dispose();
});

test('laying a street over a local tree leaves every unaffected position, habitat and trunk in place',()=>{
  const routes=missionRoutes(terrain);
  const before=plantVillage(terrain,routes,[],true);
  const {x,z}=before.treeSpots.find(t=>Math.hypot(t.x,t.z)>640)!;
  const lane={points:[{x:x-128,z},{x:x+128,z}],width:3};
  const s={ax:x-128,bx:x+128,az:z,bz:z,r:1.5};
  const after=plantVillage(terrain,routes,[],true,[lane]);
  const hit=(a:number,b:number,r:number)=>distanceToSegment(a,b,s)<s.r+r;
  assert.equal(after.treeBlocked(x,z,.1),false);
  assert.equal(after.rockSite(x,z),before.rockSite(x,z));
  assert.deepEqual(after.trunks,before.trunks.filter(t=>!hit(t.x,t.z,t.hx)));
  assert.deepEqual(after.treeSpots,before.treeSpots.filter(t=>!hit(t.x,t.z,t.r)));
  for(const name of ['olive','palm','wild'] as const){
    assert.deepEqual(after.groups[name],before.groups[name].filter(p=>!hit(p.x,p.z,p.r)));
  }
  for(const name of ['bush','reed','grass','herb'] as const){
    const keep=new Set(before.groups[name].map(p=>[p.x,p.z,p.angle].join(',')));
    for(const p of after.groups[name]){
      assert.ok(keep.has([p.x,p.z,p.angle].join(',')));
      assert.equal(hit(p.x,p.z,.4),false);
    }
  }
});
