import assert from 'node:assert/strict';
import {test} from 'node:test';
import {homes,terrain} from '../tools/quarter/fixture.ts';
import {BODY_RADIUS,VillagePhysics} from '../src/village-physics.ts';
import {Traversal} from '../src/traversal.ts';
import {RoofAscent,roofDuration,sampleRoofAscent,type RoofPose} from '../src/roof-ascent.ts';
import {PARAPET,RAIL_HALF,RUNG_RADIUS,registerRoofAccess,roofLadders,rung,
  type RoofLadder,type RoofPoint} from '../src/roof-access.ts';

const physics=new VillagePhysics(terrain,homes,[]);
const ladders=roofLadders(homes,physics);
registerRoofAccess(physics,ladders);
const frequency=[14,30,60,120];
const heading=(l:RoofLadder)=>Math.atan2(l.dx,-l.dz);
const dist=(a:RoofPoint,b:RoofPoint)=>Math.hypot(a.x-b.x,a.y-b.y,a.z-b.z);
const forward=(l:RoofLadder,p:Pick<RoofPoint,'x'|'z'>)=>(p.x-l.x)*l.dx+(p.z-l.z)*l.dz;
const side=(l:RoofLadder,p:RoofPoint)=>(p.z-l.z)*l.dx-(p.x-l.x)*l.dz;
const close=(a:number,b:number,tol=1e-7)=>assert.ok(Math.abs(a-b)<tol,`${a} vs ${b}`);
function offset(l:RoofLadder,origin:RoofPoint,d:number,r=0){
  const x=origin.x+d*l.dx-r*l.dz,z=origin.z+d*l.dz+r*l.dx;
  return {x,z,y:physics.supportAt(x,z,origin.y,true)};
}

test('only offer a reachable ladder on the same level, with a clear lane and landing',()=>{
  assert.ok(ladders.length>0);
  const climb=new RoofAscent(ladders,physics);
  for(const l of ladders){
    for(const up of [true,false]){
      const anchor=up?l.start:l.end;
      const pick=climb.near(anchor)!;
      assert.equal(pick.ladder,l);
      assert.equal(pick.up,up);
      close(pick.distance,0);
      assert.equal(climb.near({...anchor,y:anchor.y+.55}),null);
      assert.equal(climb.near(offset(l,anchor,up?-1.32:1.32)),null);
      assert.equal(climb.near(offset(l,anchor,0,1.05)),null);
      assert.equal(climb.start(anchor,heading(l),-99),false);
    }
    assert.equal(climb.near({...offset(l,l.start,.64),y:l.start.y}),null);
    const cap=offset(l,l.end,-.41);
    close(cap.y,l.end.y+PARAPET);
    assert.equal(climb.near(cap)?.up,false);
  }
  const l=ladders[0],p=offset(l,l.start,-.85);
  assert.equal(climb.near(p)?.ladder,l);
  const other={...l,id:-1,start:offset(l,l.start,-.55)};
  assert.equal(new RoofAscent([l,other]).near(p)?.ladder,other);
  const obstacle=offset(l,l.start,-.42);
  const wall=new VillagePhysics(terrain,homes,[{...obstacle,rot:heading(l),hx:.016,hz:.016}]);
  assert.equal(new RoofAscent([l],wall).near(p),null);
  let blocked:RoofPoint|null=null;
  const busy=new RoofAscent(ladders,physics,q=>!blocked||dist(q,blocked)>.15);
  assert.equal(busy.near(p)?.ladder,l);
  for(blocked of [obstacle,l.start,l.end]){
    assert.equal(busy.start(p,heading(l),l.id),false);
    assert.equal(busy.active,false);
  }
});

test('continuous approach from both levels and normal walking after release at 14–120 Hz',()=>{
  const world={move:physics.moveBody.bind(physics),support:physics.supportAt.bind(physics),
    ceiling:physics.ceilingAt.bind(physics)};
  for(const l of ladders)for(const hz of frequency)for(const up of [true,false]){
    const controller=new RoofAscent(ladders,physics);
    const start=up?offset(l,l.start,-.56,.22):
      hz===14?offset(l,l.end,-.41):offset(l,l.end,.39,-.21);
    const target=up?l.end:l.start;
    const yaw=heading(l)+2.75;
    assert.ok(controller.start(start,yaw,l.id));
    assert.ok(controller.approaching);
    assert.equal(controller.up,up);
    assert.equal(controller.ladder,l);
    assert.equal(controller.start(start,yaw),false);
    let p=controller.pose!,frames=0;
    close(dist(start,p),0);close(p.heading,yaw);
    const duration=controller.diagnostics().duration;
    while(controller.active){
      const q=controller.update(1/hz)!;
      assert.ok(++frames<(duration+.1)*hz+1);
      assert.ok(dist(p,q)*hz<2.33);
      assert.ok(Math.abs(q.heading-p.heading)*hz<6.6);
      if(q.blend>0){
        close(Math.sin(q.heading),l.dx);
        close(-Math.cos(q.heading),l.dz);
      }
      if(frames===hz*2){
        const save=controller.diagnostics();
        assert.equal(controller.update(0),q);
        assert.equal(controller.update(Number.NaN),q);
        assert.deepEqual(controller.diagnostics(),save);
      }
      p=q;
    }
    close(frames/hz,duration,1/hz+1e-8);
    close(dist(p,target),0);close(p.blend,0);
    assert.equal(controller.diagnostics()[up?'ascents':'descents'],1);
    assert.equal(controller.pose,null);
    assert.equal(controller.update(1/hz),null);
    const walk=new Traversal(),body={pos:{x:p.x,z:p.z},heading:p.heading};
    walk.reset(body.pos,p.y,false);
    const scale=up?1:-1;
    for(let i=0;i<Math.ceil(.19*hz);i++){
      walk.update(1/hz,body,{x:l.dx*scale,z:l.dz*scale,run:false,jump:false},world);
      assert.equal(walk.standing,true);
      assert.ok(Math.abs(walk.y-target.y)<.11);
    }
    assert.ok((forward(l,body.pos)-forward(l,target))*scale>.2);
  }
});

test('alternate loaded contacts on the actual wood, clearing the coping before stepping down',()=>{
  for(const l of ladders){
    const hit=new Set<number>(),cap=l.end.y+PARAPET;
    let prev=sampleRoofAscent(l,0),crossed=false,post=false;
    for(let i=1;i<=Math.ceil(roofDuration(l)*120);i++){
      const p=sampleRoofAscent(l,i/120);
      const u=forward(l,p)-l.run;
      if(u>.135-BODY_RADIUS&&u<.375+BODY_RADIUS){
        crossed=true;
        assert.ok(p.y>=cap-1e-8);
      }
      assert.ok(dist(p,prev)<1.36/120);
      assert.equal(Math.max(p.footL.hold,p.footR.hold),1);
      if(p.rung>0&&p.rung<l.count-1)assert.equal(Math.max(p.handL.hold,p.handR.hold),1);
      for(const sign of [-1,1]){
        const f=sign<0?p.footL:p.footR,h=sign<0?p.handL:p.handR;
        const foot=sign<0?prev.footL:prev.footR,hand=sign<0?prev.handL:prev.handR;
        assert.ok(dist(f,foot)<3.6/120&&dist(h,hand)<3.6/120);
        if(f.hold===1&&foot.hold===1)close(dist(foot,f),0);
        if(h.hold===1&&hand.hold===1)close(dist(hand,h),0);
        const d=forward(l,f)-l.run;
        if(d>.03&&d<.53)assert.ok(f.y>=cap-1e-8);
        if(f.hold===1&&f.bar===1){
          const j=Math.round((f.y-l.y-RUNG_RADIUS)/l.step);
          const r=rung(l,j);
          close(f.y,r.y+RUNG_RADIUS);close(forward(l,f),forward(l,r));
          assert.equal(j%2,sign<0?1:0);
          hit.add(j);
        }
        if(h.hold===1){
          if(h.post===1){
            post=true;
            close(side(l,h),sign*RAIL_HALF);close(forward(l,h),l.run);
            assert.ok(h.y>cap&&h.y<cap+.96);
          }else{
            const j=Math.round((h.y-l.y)/l.step);
            close(h.y,rung(l,j).y);close(forward(l,h),l.run*j/l.count);
          }
        }
      }
      prev=p;
    }
    assert.equal(hit.size,l.count);
    assert.ok(post&&crossed);
  }
});

function finish(c:RoofAscent,hz:number){
  let p=c.pose!;
  for(let i=0;c.active&&i<14*hz;i++){
    const next=c.update(1/hz)!;
    assert.ok(dist(p,next)*hz<2.33);
    p=next;
  }
  assert.equal(c.active,false);
  return p;
}

test('reverse on approach or mid-rung with braking, preserve phase across render rates',()=>{
  const l=ladders[0],frames:RoofPose[]=[];
  for(const hz of frequency){
    const c=new RoofAscent(ladders,physics);
    const start=offset(l,l.start,-.82);
    assert.equal(c.reverse(),false);
    assert.ok(c.start(start,heading(l)));
    c.update(.15);c.reverse();
    close(dist(finish(c,hz),start),0);
    assert.ok(c.start(l.start,heading(l)));
    for(let i=0;i<hz*4;i++)c.update(1/hz);
    const before=c.pose!;
    assert.ok(before.rung>4&&before.rung<l.count-2);
    assert.ok(c.reverse());
    assert.equal(c.up,false);
    assert.equal(c.update(0),before);
    assert.ok(c.update(1/hz)!.y>before.y);
    for(let i=1;i<hz;i++)c.update(1/hz);
    const after=c.pose!;
    assert.ok(after.y<before.y);
    for(const ref of frames){
      close(dist(ref,after),0);
      close(dist(ref.handL,after.handL),0);
      close(dist(ref.footR,after.footR),0);
    }
    frames.push(after);
    close(dist(finish(c,hz),l.start),0);
    assert.equal(c.diagnostics().returns,2);
    assert.equal(c.diagnostics().ascents,0);
    assert.ok(c.start(l.end,heading(l)));
    c.update(.25);
    c.reset();
    assert.equal(c.active,false);
  }
});

test('a new occupant stops the landing until it clears or the player reverses',()=>{
  const l=ladders[0];
  for(const up of [true,false])for(const back of [true,false]){
    const source=up?l.start:l.end,target=up?l.end:l.start;
    let occupied=false;
    const c=new RoofAscent(ladders,physics,p=>!occupied||dist(target,p)>.64);
    assert.ok(c.start(source,heading(l)));
    for(let i=0;i<36;i++)c.update(1/14);
    occupied=true;
    for(let i=0;!c.waiting&&i<200;i++)c.update(1/14);
    assert.ok(c.active&&c.waiting);
    assert.ok(Math.min(c.pose!.footL.hold,c.pose!.footR.hold)>.75);
    const stop=c.pose!;
    assert.ok(dist(stop,target)>.64);
    assert.equal(c.update(.25),stop);
    if(back)c.reverse();else occupied=false;
    close(dist(finish(c,14),back?source:target),0);
  }
});

test('hold the approach if a moving door cuts across the route',()=>{
  const l=ladders[0],p=offset(l,l.start,-.78);
  let shut=false;
  const climb=new RoofAscent(ladders,{
    supportAt:physics.supportAt.bind(physics),
    moveBody:(a,...args)=>shut?a:physics.moveBody(a,...args),
  });
  assert.ok(climb.start(p,heading(l)));
  climb.update(.15);
  shut=true;
  const stop=climb.update(1/14);
  assert.ok(climb.waiting&&climb.approaching);
  assert.equal(climb.update(1/120),stop);
  shut=false;
  close(dist(finish(climb,30),l.end),0);
});
