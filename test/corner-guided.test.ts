import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {buildingPoint,missionRoutes,settlementLayout} from '../src/world-layout.ts';
import {districts} from '../src/districts.ts';
import {planDwelling} from '../src/dwelling-plan.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {canWalk} from '../src/cartography-route.ts';
import {distance,doorPin} from '../src/cartography.ts';
import {RoadCruise} from '../src/galilee-cruise.ts';
import type {Vec2} from '../src/missions.ts';

const data=(suffix:string)=>JSON.parse(readFileSync(new URL('../public/world/cafarnaum'+suffix+'.json',import.meta.url),'utf8'));
const meta=data(''),terrain=new Terrain(meta,decodeHeights(data('-heights')));
const routes=missionRoutes(terrain),cap=terrain.meta.places.find(p=>p.id==='Capernaum')!;
const homes=districts(terrain,settlementLayout(terrain,routes,cap.x,cap.z),routes).map((lot,i)=>planDwelling(terrain,lot,i));
const city=new VillagePhysics(terrain,homes,[]),home=homes[3];
const walk=(p:Vec2,dx:number,dz:number)=>city.move(p,dx,dz);
const manual=(p:Vec2,dx:number,dz:number)=>city.moveBody(p,dx,dz,city.heightAt(p.x,p.z),true);
// Snapshot of the actual RegionalGuide path from the nearest street to Casa 4.
// The third leg grazes a wall at (-13.64789, 27.29891).
const path=[{x:-21.909090909,z:24.466363636},{x:-19.025090909,z:28.586363636},
  {x:-13.257090909,z:28.174363636},{x:-12.845090909,z:26.114363636},doorPin(home)];

test('the mapped walk to Casa 4 stays within its speed budget along the rounded wall corner',()=>{
  const env={blocked:(x:number,z:number)=>city.blocked(x,z),heightAt:(x:number,z:number)=>city.heightAt(x,z)};
  assert.ok(canWalk(env,path[2],path[3]));
  for(const fps of [30,60,15,120]){
    const cruise=new RoadCruise();
    assert.ok(cruise.start(path));
    let p=path[0];
    for(let i=0;i<5*fps&&cruise.active;i++){
      const next=cruise.step(p,1/fps,5.2,walk);
      assert.ok(distance(p,next)<=5.2/fps+1e-6);
      assert.ok(!env.blocked(next.x,next.z));
      p=next;
    }
    assert.equal(cruise.status,'arrived',fps+' fps');
    assert.ok(distance(p,path.at(-1)!)<1e-6);
  }
});

test('a walker can round the actual wall and move away after leaning against either jamb or door',()=>{
  for(const step of [walk,manual]){
    let p=path[2];
    const corner=path[3];
    for(let i=0;i<60&&distance(p,corner)>.002;i++){
      const k=Math.min(1,.08/distance(p,corner));
      const next=step(p,(corner.x-p.x)*k,(corner.z-p.z)*k);
      assert.ok(distance(next,p)>.0001&&!city.blocked(next.x,next.z));
      p=next;
    }
    assert.ok(distance(p,corner)<.002);
    // Approach both solid wall sections and the middle of the closed leaf.
    for(const shift of [-1.35,0,1.35]){
      const at=(z:number)=>buildingPoint(home.plan,home.gate.x+shift,home.plan.d/2+z);
      const outside=at(.62),inside=at(-.38);
      const dx=inside.x-outside.x,dz=inside.z-outside.z;
      const touch=step(outside,dx,dz);
      assert.ok(!city.at(touch.x,touch.z)&&distance(touch,outside)>.2);
      assert.ok(distance(touch,step(touch,dx*.05,dz*.05))<.001);
      const slide=step(touch,-dz*.15,dx*.15);
      assert.ok(distance(touch,slide)>.14&&!city.blocked(slide.x,slide.z));
      const away=step(slide,-dx*.25,-dz*.25);
      assert.ok(distance(slide,away)>.24&&!city.blocked(away.x,away.z));
    }
  }
});
