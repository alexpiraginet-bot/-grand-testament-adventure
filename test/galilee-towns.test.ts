import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {decodeHeights,Terrain} from '../src/terrain.ts';
import {GalileeField} from '../src/galilee-field.ts';
import {GALILEE_SITES} from '../src/galilee-sites.ts';
import {galileeRoads} from '../src/galilee-roads.ts';
import {galileeTowns,type GalileeTown} from '../src/galilee-towns.ts';
import {buildingPoint,buildingsOverlap,pathIntersects,type Obstacle} from '../src/world-layout.ts';
import {marketLayout,collide} from '../src/market-layout.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {STEP_RUN} from '../src/dwelling-plan.ts';
import {Household,fixturePoint} from '../src/household.ts';
import {candidates,headingTo} from '../src/interactions.ts';
import type {Vec2} from '../src/missions.ts';

const read=(name:string)=>readFileSync(new URL('../public/world/'+name,import.meta.url));
const json=(name:string)=>JSON.parse(read(name+'.json').toString());
const core=()=>new Terrain(json('cafarnaum'),decodeHeights(json('cafarnaum-heights')));
const t=core();
t.extend(new GalileeField(read('galilee-r17.bin'),t));
const roads=galileeRoads(t),first=434,regions=galileeTowns(t,roads,first);
const stalls=marketLayout(t,[],[],[],regions,roads);
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const furniture=(g:GalileeTown)=>stalls.filter(s=>distance(s,g.center)<320).flatMap(s=>s.colliders);

test('five squares, their local houses and room types match the published plans',()=>{
  assert.deepEqual(galileeTowns(core(),roads,first),[]);
  assert.equal(regions.length,5);
  let id=first,length=0;
  const census=regions.map((g,index)=>{
    const site=GALILEE_SITES[index];
    assert.equal(g.id,site.id);assert.equal(g.name,site.name);assert.deepEqual(g.center,site.square);
    assert.ok(t.slopeAt(g.center.x,g.center.z)<.07);
    assert.equal(g.boxes.length,g.homes.length);
    assert.equal(g.thresholds.length,g.homes.length);
    for(const h of g.homes){
      assert.equal(h.id,id++);assert.equal(h.fixtures.length,4);
      assert.equal(h.openings.filter(o=>o.kind==='gate').length,1);
      assert.ok(h.plan.foundation<=1.34&&h.steps.length<=5);
    }
    for(const s of g.streets)for(let i=1;i<s.points.length;i++)length+=distance(s.points[i-1],s.points[i]);
    const count=(style:string)=>g.homes.filter(h=>h.style===style).length;
    return [g.homes.length,count('court'),count('portico'),count('twin'),
      g.homes.flatMap(h=>h.openings).filter(o=>o.kind==='window').length,g.streets.length];
  });
  assert.deepEqual(census,[
    [221,95,93,33,486,25],[378,126,130,122,897,48],[214,85,82,47,485,29],
    [252,84,98,70,587,33],[180,76,67,37,406,34],
  ]);
  assert.equal(id-first,1245);
  assert.equal(Math.round(length),4718);
});

test('walking the itineraries backwards preserves every parcel and door id',()=>{
  const reversed=roads.slice().reverse().map(r=>({...r,points:r.points.slice().reverse()}));
  const layout=(gs:GalileeTown[])=>gs.flatMap(g=>g.homes.map(h=>[h.id,h.plan,h.gate]));
  assert.deepEqual(layout(galileeTowns(t,reversed,first)),layout(regions));
});

test('no dwelling occupies a neighbouring entrance, the market square or any road',()=>{
  for(const g of regions){
    const {x,z}=g.center;
    const square={ax:x,az:z,bx:x,bz:z,r:10};
    for(const box of [...g.boxes,...g.thresholds])assert.ok(!pathIntersects(square,box));
    for(let i=0;i<g.homes.length;i++){
      const a=g.homes[i];
      for(let j=0;j<i;j++){
        const b=g.homes[j];
        if(distance(a.plan,b.plan)>18)continue;
        assert.ok(!buildingsOverlap(a.plan,b.plan));
        assert.ok(!collide(g.boxes[i],g.thresholds[j],.5));
        assert.ok(!collide(g.boxes[j],g.thresholds[i],.5));
        assert.ok(!collide(g.thresholds[i],g.thresholds[j],.25));
      }
    }
    const obstructions=[...g.boxes,...g.thresholds,...furniture(g)];
    for(const {points,width=4} of [...roads,...g.streets]){
      for(let i=1;i<points.length;i++){
        const a=points[i-1],b=points[i],s={ax:a.x,az:a.z,bx:b.x,bz:b.z,r:width/2};
        const radius=distance(a,b)+width+12;
        if(distance(a,g.center)>320+radius)continue;
        for(const box of obstructions)if(distance(a,box)<radius)
          assert.ok(!pathIntersects(s,box),g.name+' road at '+a.x+','+a.z);
      }
    }
  }
});

test('the lake exclusion checks the full surrounding terrain, not just the floor height',()=>{
  const flat=core().extend({size:30720,heightAt:()=>6});
  const p=galileeTowns(flat,[],first)[0].homes[0].plan;
  const x=Math.round((p.x+15)/12)*12,z=Math.round(p.z/12)*12;
  const shore=core().extend({size:30720,heightAt:(u,v)=>u===x&&v===z ? -1 : 6});
  assert.equal(shore.heightAt(p.x,p.z),6);
  const homes=galileeTowns(shore,[],first)[0].homes;
  assert.ok(homes.length>0);
  for(const h of homes)assert.ok(distance(h.plan,{x,z})>20+Math.hypot(h.plan.w,h.plan.d)/2);
});

// Rasterize the static street envelope, including the steps and services, at
// 64 cm intervals. A four-way fill from the well square must reach the last
// approach to every stair. The last metres use the actual collision solver.
function accessible(g:GalileeTown,extras:Obstacle[],physics:VillagePhysics){
  const step=.64,radius=12+Math.max(...g.homes.map(h=>distance(h.plan,g.center)));
  const m=Math.ceil(radius/step)+1,n=2*m+1,x0=g.center.x-step*m,z0=g.center.z-step*m;
  const mask=new Uint8Array(n*n),queue=new Int32Array(n*n);
  for(const b of [...g.boxes,...g.thresholds,...extras]){
    const r=Math.hypot(b.hx,b.hz)+1,c=Math.cos(b.rot),s=Math.sin(b.rot);
    for(let j=Math.floor((b.z-z0-r)/step);j<=Math.ceil((b.z-z0+r)/step);j++)
      for(let i=Math.floor((b.x-x0-r)/step);i<=Math.ceil((b.x-x0+r)/step);i++){
        const dx=x0+i*step-b.x,dz=z0+j*step-b.z;
        if(Math.abs(dx*c-dz*s)<b.hx+.46&&Math.abs(dx*s+dz*c)<b.hz+.46)mask[j*n+i]=1;
      }
  }
  for(let k=0;k<n;k++)mask[k]=mask[k*n]=mask[k*n+n-1]=mask[n*n-k-1]=1;
  let end=1;
  queue[0]=n*m+m;
  assert.equal(mask[queue[0]],0);
  mask[queue[0]]=2;
  const directions=[-1,1,-n,n];
  for(let i=0;i<end;i++){
    for(const d of directions){
      const j=queue[i]+d;
      if(mask[j]!==0||t.heightAt(x0+(j%n)*step,z0+Math.floor(j/n)*step)<=0)continue;
      mask[j]=2;queue[end++]=j;
    }
  }
  return (p:Vec2)=>{
    const u=Math.round((p.x-x0)/step),v=Math.round((p.z-z0)/step);
    for(let j=v-2;j<=v+2;j++)for(let i=u-2;i<=u+2;i++){
      if(mask[j*n+i]!==2)continue;
      const x=x0+i*step,z=z0+j*step;
      if(distance({x,z},p)<=1.65&&distance(physics.move({x,z},p.x-x,p.z-z),p)<1e-5)return true;
    }
    return false;
  };
}

test('each gate is reachable from its square and can close and reopen from inside',()=>{
  for(const g of regions){
    const extras=furniture(g),physics=new VillagePhysics(t,g.homes,extras);
    const life=new Household(physics);
    physics.restore([]);
    const reachable=accessible(g,extras,physics);
    const move=(a:Vec2,b:Vec2)=>physics.move(a,b.x-a.x,b.z-a.z);
    const visible=(pos:Vec2,target:Vec2,id:string)=>candidates(life.targets(pos),
      {pos,heading:headingTo(pos,target),height:physics.heightAt(pos.x,pos.z)},
      {clearLine:(a,b)=>physics.clearLine(a,b),deepWater:p=>t.heightAt(p.x,p.z)<-.55}).some(v=>v.id===id);
    for(const h of g.homes){
      const b=h.plan,door='door:'+h.id;
      const point=(u:number,v:number)=>buildingPoint(b,h.gate.x+u,b.d/2+v);
      const landing=point(0,h.steps.length*STEP_RUN+.89),porch=point(0,.8),target=point(0,0);
      const inside=point(0,-1.58),beside=point(.8,-1.58);
      assert.ok(reachable(landing),door+' approach');
      assert.ok(distance(move(landing,porch),porch)<1e-5,door+' stair');
      assert.ok(distance(move(porch,inside),inside)>1,door+' closed');
      const operate=(p:Vec2)=>{
        assert.ok(visible(p,target,door)&&life.use(door,p),door+' action');
        physics.step(1,p);
      };
      operate(porch);
      assert.ok(distance(move(porch,inside),inside)<1e-5,door+' entry');
      assert.ok(distance(move(inside,beside),beside)<1e-5,door+' swing');
      operate(beside);
      assert.ok(!physics.doors.get(h.id)!.open);
      operate(beside);
      assert.ok(distance(move(inside,landing),landing)<1e-5,door+' exit');
      for(const o of h.openings.filter(v=>v.kind==='passage')){
        const a=buildingPoint(b,o.x,o.z+.77),q=buildingPoint(b,o.x,o.z-.81);
        assert.ok(distance(move(a,q),q)<1e-5,door+' chamber');
      }
      for(const f of h.fixtures){
        const aim=fixturePoint(h,f),id=f.kind+':'+h.id;
        let found=false;
        for(let i=0;i<12&&!found;i++){
          const p=buildingPoint(b,f.x+Math.sin(i*Math.PI/6)*.96,f.z+Math.cos(i*Math.PI/6)*.96);
          if(!physics.blocked(p.x,p.z)&&physics.at(p.x,p.z)===h&&visible(p,aim,id))found=true;
        }
        assert.ok(found,id+' interaction');
      }
    }
  }
});
