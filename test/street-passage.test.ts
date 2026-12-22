import {test} from 'node:test';
import assert from 'node:assert/strict';
import {Bone} from 'three/webgpu';
import {terrain,homes,stations,boxes} from '../tools/quarter/fixture.ts';
import {missionRoutes} from '../src/world-layout.ts';
import {StreetCrowd} from '../src/residents.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {RESIDENT_MODELS} from '../src/resident-models.ts';
import {StreetSpace,squared} from '../src/street-space.ts';
import {acknowledge} from '../src/street-reaction-pose.ts';
import {Traversal,type TravelSpace} from '../src/traversal.ts';
import {ContextAction} from '../src/context-action.ts';
import {candidates,receiver,switchFocus,type Hero} from '../src/interactions.ts';

const plan={terrain,homes,market:stations,routes:missionRoutes(terrain),obstacles:boxes};
const world=new VillagePhysics(terrain,homes,boxes.slice(homes.length));
const street=new StreetSpace(plan);
const around={clearLine:world.clearLine.bind(world),deepWater:()=>false};
function lane(){
  const crowd=new StreetCrowd(plan,RESIDENT_MODELS,true);
  const r=crowd.people.find(p=>squared(p,{x:-6.2082,z:42.4186})<.0001)!;
  const pos={x:r.x,z:r.z+1.54};
  const hero:Hero={pos,heading:0,height:world.heightAt(pos.x,pos.z)};
  crowd.update(pos,0,[],{x:pos.x,z:pos.z+4});
  return {r,crowd,hero,pos};
}

test('asking to pass requires a deliberate switch and a free path on the activation frame',()=>{
  const {r,crowd,hero,pos}=lane();
  const pass=crowd.passageTarget(hero)!;
  assert.equal(pass.id,'passage:'+r.id);
  assert.equal(pass.explicit,true);
  const list=candidates([...crowd.targets(pos),pass],hero,around);
  const select=(chosen:string|null,mission:{label:string}|null=null)=>receiver({ongoing:null,candidates:list,chosen,mission});
  assert.deepEqual(select(null,{label:'Chamar'}),{to:'mission',label:'Chamar'});
  assert.deepEqual(select(null),{to:'target',id:'resident:'+r.id,label:'Falar · '+crowd.label(r)});
  const selected=select(switchFocus(list,'resident:'+r.id));
  assert.deepEqual(selected,{to:'target',id:pass.id,label:pass.label});
  const ctx=new ContextAction();ctx.present(selected);
  assert.equal(r.detour,null);
  assert.equal(crowd.askPassage(r.id+1,hero),null);
  assert.equal(crowd.passageTarget({...hero,heading:Math.PI}),null);
  assert.equal(crowd.passageTarget({...hero,height:hero.height+.8}),null);
  assert.equal(crowd.passageTarget({...hero,height:-.01}),null);
  assert.equal(crowd.passageTarget({...hero,pos:{x:r.x+.62,z:pos.z}}),null);
  assert.equal(crowd.passageTarget({...hero,pos:{x:r.x,z:r.z+2.3}}),null);
  assert.equal(candidates([pass],hero,{...around,clearLine:()=>false}).length,0);
  // A companion has crossed beyond the walker since the label appeared.
  crowd.update(pos,0,[{x:r.x,z:r.z-1.26,radius:.37}]);
  assert.equal(crowd.passageTarget(hero),null);
  assert.equal(crowd.askPassage(r.id,hero),null);
  assert.deepEqual(ctx.take(true,select(null)),{to:'none'});
  assert.equal(r.detour,null);
  crowd.update(pos,0,[-1,1].map(s=>({x:r.x+s*.95,z:r.z-.2,radius:.36})));
  assert.equal(crowd.passageTarget(hero),null);
  crowd.update(pos,0);
  for(const flags of [{deck:true},{station:stations[0]},{loop:true},{attention:1},{occupation:3},{occupation:0}]){
    const before={...r};Object.assign(r,flags);
    assert.equal(crowd.passageTarget(hero),null);
    Object.assign(r,before);r.loop=before.loop;
  }
  assert.ok(crowd.passageTarget(hero));
});

test('a real shopper leaves the bakery aisle by walking, waits, then resumes the original errand',()=>{
  for(const hz of [14,30,60])for(const mode of ['ordinary','request','rush']){
    const {r,crowd,hero,pos}=lane(),dt=1/hz;
    const origin={x:r.x,z:r.z},route=structuredClone(r.route),start={...pos};
    if(mode!=='ordinary'){
      const reply=crowd.askPassage(r.id,hero)!;
      assert.equal(reply.line,'Com licença, posso passar?');
      assert.equal(reply.strength,0);assert.ok(reply.reply);
      assert.equal(crowd.askPassage(r.id,hero),null);
      assert.equal(crowd.passageTarget(hero),null);
      crowd.update(pos,0);
      assert.equal(r.reaction?.elapsed,0);
      assert.equal(squared(r,origin),0);
    }
    const travel=new Traversal();
    let nearest=Infinity,released=false,gesture=false,routeResumed=false;
    const scene:TravelSpace={
      support:(x,z,y,s)=>world.supportAt(x,z,y,s),ceiling:(x,z,y)=>world.ceilingAt(x,z,y),
      move:(p,dx,dz,y,s)=>{
        const step=crowd.pass(p,dx,dz);
        const q=world.moveBody(p,step.x,step.z,y,s,(x,z)=>crowd.blocks(x,z,p));
        crowd.brush(q,travel.vx,travel.vz,y,around.clearLine);
        assert.ok(!world.blocked(q.x,q.z));
        return q;
      },
    };
    const wait=mode==='rush'?0:1.58;
    for(let frame=0;frame<hz*5.65;frame++){
      const t=frame*dt,before={x:r.x,z:r.z},heading=r.heading;
      const move=t>=wait&&origin.z-pos.z<.85;
      travel.update(dt,hero,{x:0,z:move?-1:0,run:true,jump:false},scene);
      crowd.update(pos,dt,[],{x:pos.x,z:pos.z+4});
      if(t<wait)assert.deepEqual(pos,start);
      nearest=Math.min(nearest,Math.sqrt(squared(pos,r)));
      assert.ok(squared(before,r)<=(1.57*dt)**2+1e-8);
      assert.ok(Math.abs(heading-r.heading)<=3.86*dt+1e-8);
      assert.ok(street.clear(before,r)&&!world.blocked(r.x,r.z));
      if(mode==='request'){
        if(r.reaction?.requested&&r.reaction.elapsed>1.6&&!gesture){
          const bones=Array.from({length:31},()=>new Bone());
          acknowledge(bones,r.reaction);
          assert.ok(Math.min(bones[13].rotation.x,bones[25].rotation.x)<-.8);
          assert.equal(bones[1].rotation.z,0);
          gesture=true;
        }
        if(t<wait&&Math.abs(r.x-origin.x)>.81)released=true;
        if(!r.reaction&&r.speed>.15)routeResumed=true;
      }
    }
    assert.ok(origin.z-pos.z>.78);
    assert.equal(r.reaction,undefined);
    assert.deepEqual(r.route,route);assert.equal(r.greeted,false);
    const stats=crowd.contact.diagnostics();
    if(mode==='request'){
      assert.ok(gesture&&released&&routeResumed);
      assert.ok(nearest>.81&&Math.abs(pos.x-origin.x)<.01);
      assert.equal(stats.count,0);
    }else{
      assert.equal(stats.last?.id,r.id);
      assert.equal(stats.spoken,1);
      assert.match(stats.last!.line,/esbarrão/);
    }
  }
});

test('an explicit gift keeps its place and speaking again does not interrupt an agreed step',()=>{
  const {r,crowd,hero,pos}=lane(),origin={x:r.x,z:r.z};
  const pass=crowd.passageTarget(hero)!;
  const choices=candidates([...crowd.targets(pos,true),pass],hero,around).map(t=>t.id);
  assert.deepEqual(choices.slice(0,3),['resident:'+r.id,'gift:'+r.id,pass.id]);
  assert.ok(crowd.askPassage(r.id,hero));
  for(let i=0;i<60;i++){
    if(i===6)crowd.greet(r.id);
    crowd.update(pos,1/30);
  }
  assert.equal(r.gesture,'greet');
  assert.ok(Math.abs(r.x-origin.x)>.81);
  assert.equal(crowd.contact.diagnostics().spoken,0);
});
