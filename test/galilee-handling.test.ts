import {test} from 'node:test';
import assert from 'node:assert/strict';
import {GalileePhysics,STEP} from '../src/physics/world.ts';
import {GOODS,CARRY_KG} from '../src/physics/materials.ts';
import type {Kind} from '../src/physics/props.ts';

async function scene(kind:Kind,floor=0){
  const sim=await GalileePhysics.create();
  const stone=kind==='stone',at={x:1,z:1};
  const hero={pos:at,heading:Math.PI};
  const half=stone?{x:.081,y:.024,z:.064}:{x:.26,y:.21,z:.26};
  const p=sim.props.add({id:'tray:4',kind,center:{x:1,y:half.y,z:1.73},half});
  sim.terrain({ground:()=>floor,surfaces(){},replaceObstacle(){}});
  sim.advance(1/60,at);
  const hands=sim.hands;
  const pickup=()=>hands.use('prop:take:tray:4',hero,0,false);
  const walk=(duration:number)=>{
    for(let i=0;i<Math.round(duration/STEP);i++){
      sim.advance(STEP,at);hands.follow(STEP,hero,0,null);
    }
  };
  return {sim,p,at,hero,hands,pickup,walk};
}

test('4 · every article obeys the same 5 kg rule, pickup and release use one action',async()=>{
  for(const kind of Object.keys(GOODS) as Kind[]){
    const {sim,p,at,hero,hands,pickup,walk}=await scene(kind);
    try{
      const allowed=GOODS[kind].mass<=CARRY_KG;
      assert.equal(!!hands.targets(hero,0).length,allowed,kind);
      assert.equal(pickup(),allowed,kind);
      if(!allowed)continue;
      assert.equal(p.body!.isEnabled(),false);
      assert.equal(hands.targets(hero,0).length,0);
      walk(.5);
      for(let i=0;i<240;i++){at.x+=.12;sim.advance(1/30,at);hands.follow(1/30,hero,0,null);}
      assert.equal(hands.item,p);
      assert.ok(Math.abs(p.position.x-at.x)<.001);
      assert.deepEqual(hands.targets(hero,0).map(x=>x.id),['prop:place','prop:throw']);
      assert.ok(hands.use('prop:place',hero,0,true));
      hands.button(hero,0,.1,true);hands.button(hero,0,STEP,false);
      walk(2);
      assert.equal(hands.carrying,false);
      assert.equal(p.body!.isEnabled(),true);
      assert.ok(Math.abs(p.position.y-p.half.y)<.025&&p.position.z>1.5&&p.position.z<2.2,kind+JSON.stringify(p.position));
    }finally{sim.dispose();}
  }
});

async function shore(throwIt:boolean){
  const {sim,p,at,hero,hands,pickup,walk}=await scene('stone',-2);
  const strikes:number[][]=[];
  try{
    sim.water.lake={wave:()=>0,bed:()=>-2,splash:(...args)=>strikes.push(args)};
    assert.ok(pickup());walk(.6);
    hands.use('prop:place',hero,0,true);
    hands.button(hero,0,.56,true);hands.cancelPress();
    hands.button(hero,0,STEP,false);
    assert.equal(hands.item,p);
    hands.use('prop:place',hero,0,true);
    hands.button(hero,0,throwIt?.49:.12,true);hands.button(hero,0,STEP,false);
    let z=p.position.z;
    for(let i=0;i<720;i++){
      sim.advance(STEP,at);hands.follow(STEP,hero,0,null);
      assert.ok(Math.abs(p.position.z-z)<.12);z=p.position.z;
    }
    assert.ok(p.position.y< -1.85&&p.position.y> -2.05,JSON.stringify(p.position));
    return {strikes,...sim.water.diagnostics(),position:{...p.position}};
  }finally{sim.dispose();}
}
test('4 · a released stone skips on a shallow approach, sinks on a drop and disturbs the same water',async()=>{
  const target=await shore(true);
  assert.deepEqual(await shore(true),target);
  assert.ok(target.skips>=1&&target.strikes.length>=2,JSON.stringify(target));
  const drop=await shore(false);
  assert.equal(drop.skips,0);
  assert.equal(drop.strikes.length,1);
});

test('5 · a carried load stops at a kinematic capsule without changing the actor trajectory',async()=>{
  async function run(){
    const {sim,at,p,hero,hands,pickup,walk}=await scene('basket');
    const actor={x:at.x,z:2.82},start={...actor};
    try{
      sim.people.begin(at);sim.people.add('walker',actor,0);sim.people.end();
      assert.ok(pickup());walk(.5);
      hands.use('prop:throw',hero,0,false);
      let high=0,atContact=0;
      for(let i=0;i<540;i++){
        sim.people.begin(at);sim.people.add('walker',actor,0);sim.people.end();
        sim.advance(STEP,at);
        high=Math.max(high,p.position.z);
        if(!atContact&&sim.people.diagnostics().last)atContact=p.body!.linvel().z;
      }
      assert.deepEqual(sim.people.diagnostics().last,{id:'walker',prop:p.id});
      assert.deepEqual(actor,start);assert.ok(high>2&&high<2.43);
      assert.ok(Math.abs(atContact)<.1);
      assert.ok(p.position.y<.4&&p.position.y>.12);
      sim.people.begin(at);sim.people.end();
      assert.equal(sim.people.diagnostics().capsules,0);
      return {...p.position};
    }finally{sim.dispose();}
  }
  assert.deepEqual(await run(),await run());
});

test('6 · density determines floatation and sinking on the same water, independent of frame rate',async()=>{
  async function fall(kind:Kind,hz:number){
    const {sim,p,at}=await scene(kind,-2);
    try{
      sim.water.lake={wave:()=>0,bed:()=>-2,splash:()=>{}};
      sim.props.activate(p);p.body!.setLinvel({x:.3,y:-.3,z:.1},true);
      for(let i=0;i<hz*6;i++)sim.advance(1/hz,at);
      assert.equal(sim.water.entries,1);
      if(GOODS[kind].density>1000){
        assert.ok(p.position.y< -1.65&&p.position.y>-2);
        assert.equal(sim.water.diagnostics().submerged,1);
      }else{
        const depth=(p.half.y-p.position.y)/(2*p.half.y);
        assert.ok(Math.abs(depth-GOODS[kind].density/1000)<.06,JSON.stringify({kind,depth}));
        assert.equal(sim.water.diagnostics().afloat,1);
      }
      return {...p.position};
    }finally{sim.dispose();}
  }
  for(const kind of ['basket','bench','fish','jar','coil'] as const)assert.deepEqual(await fall(kind,30),await fall(kind,120));
});

test('6 · a stone rebounds at the moving gunwale, without a jump across the hull',async()=>{
  async function throwAcross(){
    const {sim,p,at}=await scene('stone',-2);
    const pose={x:1,y:0,z:4.4,yaw:0,roll:0,pitch:0};
    try{
      sim.hulls.source={wave:()=>0,ports:()=>[],time:()=>0,story:()=>undefined,moved:id=>id===0?pose:undefined};
      sim.props.activate(p);
      p.body!.setTranslation({...p.position,y:.58},true);
      p.body!.setLinvel({x:0,y:0,z:8.5},true);
      let furthest=0,back=0,z=p.position.z;
      for(let i=0;i<105;i++){
        pose.z-=STEP*.16;
        sim.advance(STEP,at);
        assert.equal(sim.hulls.count,1);
        assert.ok(Math.abs(p.position.z-z)<.09);
        z=p.position.z;
        back=Math.min(back,p.body!.linvel().z);furthest=Math.max(furthest,z);
      }
      assert.ok(furthest>3&&furthest<3.42&&back<-.4,JSON.stringify({back,furthest}));
      return {...p.position};
    }finally{sim.dispose();}
  }
  assert.deepEqual(await throwAcross(),await throwAcross());
});

test('5 · moving capsules track every footfall during rest and meet the first loose load at the new position',async()=>{
  const {sim,p,at}=await scene('basket');
  try{
    let x=9;
    const actor={x,z:3.16};
    sim.populate=people=>{
      people.begin(at);
      actor.x=x;
      people.add('traveller',actor,0);
      people.end();
    };
    for(let i=0;i<120;i++){
      x=Math.max(1,x-.08);
      sim.advance(1/60,at);
    }
    assert.equal(sim.props.dormant,true);
    assert.equal(sim.diagnostics().people.capsules,1);
    assert.equal(sim.diagnostics().sleeping,1);
    sim.props.activate(p);
    p.body!.setLinvel({x:0,y:1,z:6.8},true);
    assert.equal(sim.props.dormant,false);
    for(let i=0;i<44;i++)sim.advance(1/60,at);
    assert.equal(sim.diagnostics().people.last?.id,'traveller');
    assert.ok(p.position.z<3.1);
    assert.deepEqual(actor,{x:1,z:3.16});
  }finally{sim.dispose();}
});
