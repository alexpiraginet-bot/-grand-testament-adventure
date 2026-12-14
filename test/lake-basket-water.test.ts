import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {basketTarget,useBasket,basketGoal} from '../src/lake-basket.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {Traversal,type TravelSpace} from '../src/traversal.ts';
import {ShoreAccess} from '../src/traversal-shore.ts';
import {LakeChart} from '../src/lake-voyage-water.ts';
import {GATE,BERTH} from '../src/harbor-ride-pilot.ts';
import {ROWER} from '../src/harbor-ride-buoyancy.ts';
import type {Vec2} from '../src/missions.ts';

const read=(name:string)=>JSON.parse(readFileSync(new URL('../public/world/'+name+'.json',import.meta.url),'utf8'));
const terrain=new Terrain(read('cafarnaum'),decodeHeights(read('cafarnaum-heights')));
const basket={x:-16,z:385};
const owner={anchor:basketGoal('returned',null)!,id:'crew:5',height:.17,available:true};
const dist=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);

test('a swimmer can retrieve and return the basket outside every moving hull',()=>{
  for(const [hz,phase] of [[14,1],[30,48],[60,93]]){
    const shore=new ShoreAccess([],{anchored:false,seat:{x:0,z:0,y:0}},()=>null,()=>false);
    const pos={x:-22.16,z:363.45},body={pos,heading:0};
    const hero=new Traversal(),dt=1/hz;
    hero.reset(pos,terrain.heightAt(pos.x,pos.z));
    const scene:TravelSpace={
      support:(x,z)=>terrain.heightAt(x,z),ceiling:()=>Infinity,
      move:(p,dx,dz)=>{
        const q={x:p.x+dx,z:p.z+dz};
        assert.ok(!shore.blocked(q.x,q.z,p));
        return q;
      },
    };
    const ctx={pos,aboard:false,owner,basket};
    let t=phase;
    function swimTo(q:Vec2,reach:number){
      while(dist(pos,q)>reach&&t-phase<45){
        shore.update(pos,t);
        const d=dist(pos,q);
        hero.update(dt,body,{x:(q.x-pos.x)/d,z:(q.z-pos.z)/d,run:true,jump:false},scene);
        assert.equal(hero.mode,'swim');
        t+=dt;
      }
      assert.ok(dist(pos,q)<=reach);
    }
    const ask=useBasket(null,'basket:help',ctx)!;
    swimTo(basket,1.39);
    const recovered=useBasket(ask.stage,'basket:pick',ctx)!;
    swimTo(owner.anchor,2.68);
    assert.equal(useBasket(recovered.stage,'basket:give',ctx)?.stage,'completed');
    assert.ok(hero.diagnostics().swum>44);
  }
});

test('the skiff can pass beside the basket and return without violating protected lanes',()=>{
  const offset=BERTH.scale*ROWER.station;
  const chart=new LakeChart(terrain,GATE,offset,()=>true);
  const pass={x:-13.93,z:385},alongside={x:-21,z:363.3};
  for(const [a,b] of [[GATE,pass],[pass,alongside]]){
    for(let i=0;i<=360;i++){
      const x=a.x+(b.x-a.x)*i/360,z=a.z+(b.z-a.z)*i/360;
      assert.ok(chart.margin(x,z).margin>.55);
    }
  }
  for(let yaw=0;yaw<2*Math.PI;yaw+=.1){
    const seat=(p:Vec2)=>({x:p.x+offset*Math.sin(yaw),z:p.z-offset*Math.cos(yaw)});
    const local={pos:seat(alongside),aboard:true,owner,basket:null};
    const afloat={pos:seat(pass),aboard:true,owner:null,basket};
    assert.equal(basketTarget(null,local)?.id,'basket:help');
    assert.equal(basketTarget('accepted',afloat)?.id,'basket:pick');
    assert.equal(basketTarget('returned',local)?.id,'basket:give');
  }
});
