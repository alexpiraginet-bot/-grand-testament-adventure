import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {GalileeField} from '../src/galilee-field.ts';
import {galileeTowns} from '../src/galilee-towns.ts';
import {galileeRoads} from '../src/galilee-roads.ts';
import {accessTrails} from '../src/galilee-access.ts';
import {GALILEE_SITES} from '../src/galilee-sites.ts';
import {pierPlans,pierCoords,PORT_SITES} from '../src/lake-voyage-ports.ts';
import {CELL,groveLayout} from '../src/galilee-grove-layout.ts';
import {regionalFields} from '../src/galilee-fields-layout.ts';
import {galileeGrove} from '../src/galilee-grove.ts';
import {distanceToSegment,insideObstacle} from '../src/world-layout.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';

const read=(name:string)=>readFileSync(new URL('../public/world/'+name,import.meta.url));
const json=(name:string)=>JSON.parse(read(name+'.json').toString());
const t=new Terrain(json('cafarnaum'),decodeHeights(json('cafarnaum-heights')));
t.extend(new GalileeField(read('galilee-r17.bin'),t));
const roads=galileeRoads(t),towns=galileeTowns(t,roads,434);
const lanes=[...roads,...accessTrails(),...towns.flatMap(q=>q.streets)];
const lots=towns.flatMap(q=>[...q.boxes,...q.thresholds]);
const index=(x:number)=>Math.floor(x/CELL);
const piers=pierPlans(t,()=>false,0);
const marks=[{x:0,z:-831},{x:-190,z:-1536},...PORT_SITES];
const segments=lanes.flatMap(line=>line.points.slice(1).map((p,i)=>({
  ax:line.points[i].x,az:line.points[i].z,bx:p.x,bz:p.z,r:(line.width??4.8)*.5
})));

test('field rows, shoreline and road shoulders rest above the lake and leave access clear',()=>{
  const layout=groveLayout(t,lanes,lots),fields=regionalFields(t,layout,lanes);
  for(const at of marks){
    const kinds={grain:0,rush:0,shingle:0,verge:0};
    for(let i=-1;i<=1;i++)for(let j=-1;j<=1;j++){
      const cell=layout.cell(index(at.x)+i,index(at.z)+j);
      const x=(cell.ix+.5)*CELL,z=(cell.iz+.5)*CELL;
      const farm=fields.prepare(cell,true);
      const paths=segments.filter(s=>distanceToSegment(x,z,s)<CELL);
      const houses=lots.filter(b=>Math.hypot(b.x-x,b.z-z)<CELL+Math.hypot(b.hx,b.hz));
      for(const p of [...farm.rows,...farm.edge!]){
        kinds[p.kind]++;
        assert.equal(p.radius,0);
        assert.equal(index(p.x),cell.ix);assert.equal(index(p.z),cell.iz);
        assert.ok(Math.hypot(p.dx,p.dz)<=.214);
        assert.ok(Math.abs(p.y-renderedGroundHeight(t,p.x,p.z))<1e-7);
        const crop=p.kind==='grain';
        for(const b of houses)assert.ok(!insideObstacle(p.x,p.z,b,10));
        for(const q of GALILEE_SITES)assert.ok(Math.hypot(p.x-q.square.x,p.z-q.square.z)>188);
        for(const port of PORT_SITES)assert.ok(Math.hypot(p.x-port.x,p.z-port.z)>=3.6);
        for(const port of piers){
          const {u,v}=pierCoords(port,p.x,p.z);
          if(u>0&&u<port.length)assert.ok(Math.abs(v)>2.2);
        }
        const clearance=crop?3.45:p.kind==='rush'?Math.max(1.3,p.wide*1.17+.18):1.3;
        for(const s of paths)assert.ok(distanceToSegment(p.x,p.z,s)>=s.r+clearance);
        for(let a=0;a<8;a++){
          const u=2*Math.PI*a/8,r=crop?3.27:1.21;
          const dx=r*Math.cos(u),dz=r*Math.sin(u);
          const y=renderedGroundHeight(t,p.x+dx,p.z+dz);
          assert.ok(y>.05);
          if(!crop)assert.ok(Math.abs(y-(p.y+dx*p.dx+dz*p.dz))<.059);
        }
      }
      fields.retire(cell);
      assert.equal(farm.edge,undefined);
      const revisited=fields.prepare(cell,true);
      const fresh=fields.prepare({...cell},true);
      assert.deepEqual(revisited,fresh);
    }
    if('id' in at)assert.ok(kinds.rush>0&&kinds.shingle>0);
    else assert.ok(kinds.grain>0&&kinds.verge>0&&kinds.shingle>0);
  }
  fields.dispose();layout.dispose();
});

test('each town has nearby farming outside its residential centre',()=>{
  const layout=groveLayout(t,lanes,lots),fields=regionalFields(t,layout,lanes);
  for(const {square:p} of GALILEE_SITES){
    let rows=0;
    for(let i=-5;i<=5;i++)for(let j=-5;j<=5;j++){
      const cell=layout.cell(index(p.x)+i,index(p.z)+j);
      const crop=fields.prepare(cell,false);
      assert.equal(crop.edge,undefined);
      for(const r of crop.rows)if(Math.hypot(r.x-p.x,r.z-p.z)<500)rows++;
    }
    assert.ok(rows>15);
  }
  fields.dispose();layout.dispose();
});

test('crop detail follows the viewer and leaves the lightweight profile unchanged',async()=>{
  const scene=new THREE.Scene(),g=galileeGrove(scene,t,lanes,lots,false);
  await g.ready;
  const root=scene.getObjectByName('Campos e margens da Galileia')!;
  const batches=root.children.slice() as THREE.InstancedMesh[];
  assert.ok(batches.length<=6);
  const settle=(x:number,z:number)=>{
    const p={x,z};g.update(p,0);
    for(let i=1;i<120&&g.diagnostics().pending;i++)g.update(p,i);
    assert.equal(g.diagnostics().pending,0);
    const stats=g.diagnostics().fields;
    assert.equal(stats.draws,batches.filter(b=>b.visible).length);
    assert.ok(stats.instanceBytes<=1550000);
    const plants=new Set<string>();
    for(const b of batches){
      assert.equal(b.visible,b.count>0);
      assert.ok(b.count<=b.instanceMatrix.count);
      for(let i=0;i<b.count;i++){
        const m=new THREE.Matrix4().fromArray(b.instanceMatrix.array,i*16);
        assert.ok(m.determinant()>0);
        const [x,y,z]=m.elements.slice(12,15);
        assert.ok(Math.abs(y-renderedGroundHeight(t,x,z))<.001);
        const key=x+'|'+z;
        assert.ok(!plants.has(key));plants.add(key);
      }
    }
    assert.equal(plants.size,stats.grain+stats.rush+stats.verge+stats.shingle);
    return plants;
  };
  const first=settle(0,-831);
  const north=g.diagnostics().fields;
  assert.ok(north.grain>100&&north.triangles<38000);
  assert.ok(north.levels.filter(q=>q.kind==='grain').every(q=>q.count>0));
  for(let k=1;k<=150;k++)g.update({x:-k*1.2,z:-831-k*4.7},k);
  settle(3384,-840);
  const shore=g.diagnostics().fields;
  assert.ok(shore.rush>60&&shore.shingle>10&&shore.triangles<28000);
  assert.equal(settle(0,0).size,0);
  assert.deepEqual(settle(0,-831),first);
  let released=0;
  for(const b of batches)b.geometry.addEventListener('dispose',()=>released++);
  g.dispose();g.dispose();
  assert.equal(released,batches.length);
  assert.equal(scene.children.length,0);
  const small=galileeGrove(scene,t,lanes,lots,true);
  small.update({x:0,z:-831},12);
  const low=small.diagnostics().fields;
  assert.equal(low.enabled,false);assert.equal(low.instanceBytes,0);
  assert.equal(scene.getObjectByName('Campos e margens da Galileia'),undefined);
  small.dispose();
});

test('travel keeps the same fields and beach patches as a fresh sample of the surrounding tiles',async()=>{
  const scene=new THREE.Scene(),g=galileeGrove(scene,t,lanes,lots,false);
  const layout=groveLayout(t,lanes,lots),reference=regionalFields(t,layout,lanes);
  await g.ready;
  const radius={grain:232,rush:63,verge:58,shingle:39};
  const reach=radius.grain;
  for(const start of [{x:0,z:-560},{x:3240,z:-846}]){
    for(let i=0;i<90;i++)g.update(start,i/60);
    for(let k=1;k<=140;k++){
      const p=start.x?{x:start.x+k*3.1,z:start.z}:{x:0,z:start.z-k*3.1};
      g.update(p,2+k/60);
      if(k%10)continue;
      const result=g.diagnostics().fields;
      const observed={grain:0,rush:0,verge:0,shingle:0};
      for(let i=index(p.x-reach);i<=index(p.x+reach);i++)for(let j=index(p.z-reach);j<=index(p.z+reach);j++){
        const close=Math.hypot((i+.5)*CELL-p.x,(j+.5)*CELL-p.z)<radius.rush+CELL;
        const parcel=reference.prepare(layout.cell(i,j),close);
        for(const s of parcel.rows)if(Math.hypot(p.x-s.x,p.z-s.z)<reach)observed.grain++;
        if(close)for(const s of parcel.edge!)if(Math.hypot(p.x-s.x,p.z-s.z)<radius[s.kind])observed[s.kind]++;
      }
      for(const key of Object.keys(observed) as (keyof typeof observed)[]){
        assert.equal(result[key],observed[key],key+' at '+p.x+', '+p.z);
      }
    }
  }
  g.dispose();reference.dispose();layout.dispose();
});
