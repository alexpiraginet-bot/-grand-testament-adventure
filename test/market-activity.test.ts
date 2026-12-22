import assert from 'node:assert/strict';
import {test} from 'node:test';
import {readFileSync} from 'node:fs';
import {PerspectiveCamera,Scene,Vector3} from 'three/webgpu';
import {terrain,homes,stations,boxes,maps} from '../tools/quarter/fixture.ts';
import {missionRoutes,buildingPoint} from '../src/world-layout.ts';
import {STEP_RUN,STEP_WIDTH} from '../src/dwelling-plan.ts';
import {StreetCrowd,type Wardrobe} from '../src/residents.ts';
import {squared} from '../src/street-space.ts';
import {VillagePhysics,impact} from '../src/village-physics.ts';
import {plantVillage} from '../src/grove-layout.ts';
import {townLife} from '../src/town-life-layout.ts';
import {workSites} from '../src/handwork-layout.ts';
import {setupHarbor} from '../src/harbor.ts';

const models:Wardrobe[]=JSON.parse(readFileSync(new URL('../src/data/resident-assets.json',import.meta.url),'utf8'));
const physics=new VillagePhysics(terrain,homes,boxes.slice(homes.length));
const market=stations,first=market[0],visit=buildingPoint(first,0,4.12);
const routes=missionRoutes(terrain);
const point=([x,z]:number[])=>({x,z});
const life=townLife({terrain,start:point(terrain.meta.points.start),beach:point(terrain.meta.points.beach),
  routes,plans:homes.map(h=>h.plan),boxes,margin:60});
const story=life?.keepClear??[],keep=[...routes,...story];
const physical=[...boxes,...homes.map(h=>{
  const b=h.plan,d=STEP_RUN*h.steps.length+.52;
  return {...buildingPoint(b,h.gate.x,b.d/2+d/2),rot:b.rot,hx:STEP_WIDTH/2,hz:d/2};
})];
const harbor=setupHarbor(new Scene(),terrain,maps,true);
const work=workSites({terrain,physics,homes,stations,keep,obstacles:physical});
const blocked=[...physical,...work.map(t=>t.box),...harbor.obstacles];
const obstacles=[...blocked,...plantVillage(terrain,keep,blocked,true).trunks];
const city={terrain,routes,homes,work,story,obstacles,market,harbor};

// Approximate the opening shot with the same perspective and a stationary
// camera. Cast rays to head and chest through the village collision geometry.
// This deliberately estimates sight lines, not rasterized pixel coverage.
function sightline(yaw:number,low=false){
  const pitch=.15,d=low?5.2:4.4;
  const ground=physics.ground(visit.x,visit.z);
  const eye=new Vector3(visit.x-d*Math.sin(yaw)*Math.cos(pitch),ground+1.55+d*Math.sin(pitch),visit.z+d*Math.cos(yaw)*Math.cos(pitch));
  const camera=new PerspectiveCamera(low?62:52,low?390/844:16/9,.1,60000);
  camera.position.copy(eye);camera.lookAt(visit.x,ground+1.7,visit.z);camera.updateMatrixWorld();
  const hero={...visit,hx:.22,hz:.21,rot:-yaw,bottom:ground,top:ground+1.76};
  const crowd=new StreetCrowd(city,models,low,true);
  const result=[];
  for(let frame=1;frame<=600;frame++){
    crowd.update(visit,.05,[],eye);
    if(frame%20)continue;
    const people=crowd.near.filter(r=>{
      if(squared(r,eye)>20**2)return false;
      const head=new Vector3(r.x,r.y+r.height-.13,r.z);
      const ndc=head.clone().project(camera);
      if(Math.abs(ndc.x)>.965||Math.abs(ndc.y)>.97||Math.abs(ndc.z)>=1)return false;
      if(physics.ray(eye,head,.02)<1||impact(eye,head,hero)<1)return false;
      const chest=head.clone();chest.y=r.y+.97;
      if(physics.ray(eye,chest,.02)<1||impact(eye,chest,hero)<1)return false;
      return !crowd.near.some(k=>r!==k&&squared(k,eye)<squared(r,eye)&&
        impact(eye,head,{...k,hx:.18,hz:.18,rot:0,bottom:k.y,top:k.y+k.height})<1);
    });
    assert.equal(crowd.near.length,low?40:156);
    result.push({count:people.length,identities:new Set(people.map(p=>p.model)).size,moving:people.filter(r=>r.speed>.03).length});
  }
  return result;
}

test('all ten resident silhouettes circulate with eight real dyes, with no concentrated preference',()=>{
  const crowd=new StreetCrowd(city,models,false,true);
  const counts=new Map<number,number>();
  for(const r of crowd.people){
    assert.ok(Number.isInteger(r.palette)&&r.palette>=0&&r.palette<8);
    counts.set(r.model,(counts.get(r.model)??0)+1);
  }
  assert.equal(counts.size,models.length);
  const share=crowd.people.length/models.length;
  for(const count of counts.values())assert.ok(count>.64*share&&count<1.41*share);
  const customers=crowd.people.filter(r=>r.purpose==='shopper'&&r.watch&&squared(r.watch,first)<.01);
  assert.ok(customers.length>=6);
  assert.equal(new Set(customers.map(r=>r.model)).size,customers.length);
  const subset=models.slice(-2),few=new StreetCrowd(city,subset,true);
  assert.ok(few.people.every(r=>subset.some(m=>m.id===r.model)));
});

test('a half-minute facing the bread stall or its side street stays inhabited at the same active limits',()=>{
  for(const low of [false,true])for(const yaw of [-first.rot,0]){
    const views=sightline(yaw,low);
    const minimum=low?(yaw?3:4):(yaw?6:9);
    for(const sample of [views[0],views[views.length-1]]){
      assert.ok(sample.count>=minimum);
      assert.ok(sample.identities>=Math.min(minimum,6));
    }
    assert.ok(views.every(v=>v.count>=minimum-2));
    assert.ok(views.filter(v=>v.moving>0).length>=16);
  }
});

test('the broad jetties have active work on both sides without losing the central walkway',()=>{
  const crowd=new StreetCrowd(city,models,false,true);
  for(const pier of harbor.piers.filter(p=>p.half>=1.45)){
    const team=crowd.people.filter(p=>p.deck&&Math.abs(p.x-pier.x)<pier.half);
    assert.ok(team.length>=4);
    for(const sign of [-1,1])assert.ok(team.some(r=>r.route.length>1&&Math.sign(r.x-pier.x)===sign));
    const hero={x:pier.x,z:pier.z+pier.length*.5};
    for(let i=0;i<150;i++){
      crowd.update(hero,.08);
      for(const r of team){
        assert.ok(Math.abs(r.x-pier.x)>.89);
        assert.ok(r.z<=pier.z+pier.length-5.5);
        assert.ok(!harbor.blocked(r.x,r.z));
        assert.equal(r.y,harbor.deckHeight(r.x,r.z));
      }
    }
  }
});
