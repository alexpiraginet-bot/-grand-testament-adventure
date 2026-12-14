import {test} from 'node:test';
import assert from 'node:assert/strict';
import {BOATS,BOAT_METRES,SKIFF,hull} from '../src/harbor-fleet.ts';
import {SKIFF_FLOATATION,ROWER} from '../src/harbor-ride-buoyancy.ts';
import {SkiffPilot} from '../src/harbor-ride-pilot.ts';
import {LAKE_STYLE} from '../src/lake-surface.ts';
import {hullResponse,hullAcceleration,hullTurnRate,type HullResponse} from '../src/hull-response.ts';

const plan=BOATS[SKIFF];
const close=(a:number,b:number,eps=1e-10)=>assert.ok(Math.abs(a-b)<eps,`${a} vs ${b}`);

// A straight or turning trial on open water without obstacles or route
// corrections. Keep the same stroke, rudder, and maximum substep as the pilot.
function trial(h:HullResponse,seconds:number,power:number,helm=0,speed=0,fps=120){
  const n=Math.ceil(120/fps),dt=1/(n*fps);
  let x=0,z=0,yaw=0,turn=0,stroke=0,effort=0,sway=0;
  for(let i=0;i<n*fps*seconds;i++){
    const target=hullTurnRate(h,speed,helm);
    turn=target+(turn-target)*Math.exp(-3.85*h.damping*dt);
    yaw+=turn*dt;
    const drive=1+.53*Math.sin(stroke);
    speed+=hullAcceleration(h,speed,power,drive,0,power*speed<0?1.65:0)*dt;
    const side=-.26*speed*turn;
    sway=side+(sway-side)*Math.exp(-3.2*h.damping*dt);
    x+=(Math.sin(yaw)*speed+Math.cos(yaw)*sway)*dt;
    z+=(-Math.cos(yaw)*speed+Math.sin(yaw)*sway)*dt;
    effort=1+(effort-1)*Math.exp(-4.4*dt);
    stroke=(stroke+(.37+.28*effort+.05*Math.abs(speed))*2*Math.PI*dt)%(2*Math.PI);
  }
  return {x,z,yaw,speed};
}

test('the original working skiff preserves every manual acceleration and steering term exactly',()=>{
  assert.equal(SKIFF,4);
  const h=hullResponse(plan);
  assert.equal(h.massKg,1000*SKIFF_FLOATATION.volume+ROWER.mass);
  for(const factor of [h.inertia,h.row,h.drag,h.damping,h.turn,h.radius,h.wave])assert.equal(factor,1);
  assert.equal(h.sink,0);
  for(const v of [-2,-.01,0,1,3.55,5.8,7.1])for(const power of [-1.46,0,2.3,3.55]){
    for(const force of [.47,1,1.53])for(const wind of [0,6.2])for(const brake of [0,1.65]){
      assert.equal(hullAcceleration(h,v,power,force,wind,brake),
        power*force+wind-v*(.277+.179*Math.abs(v)+brake));
    }
    for(const steering of [-1,-.13,0,.55,1]){
      assert.equal(hullTurnRate(h,v,steering),(1.17-.138*Math.min(5.8,Math.abs(v)))*steering);
    }
  }
});

test('open-water trials reproduce the real pilot on a clear patch of lake',()=>{
  for(const helm of [-1,0,.475,1]){
    const p=new SkiffPilot();
    p.phase='free';p.x=86;p.z=486;p.heading=0;
    const input={run:true,move:{x:helm,y:1}};
    for(let j=0;j<360;j++)p.tick(input,1/120);
    const result=trial(hullResponse(plan),3,3.55,helm);
    assert.equal(p.alert,null);
    close(p.x-86,result.x);close(p.z-486,result.z);
    close(p.heading,result.yaw);close(p.speed,result.speed);
  }
});

test('larger full-rig boats pick up speed more slowly and carve a wider arc at equal speed',()=>{
  const large=hullResponse(BOATS[8]),small=hullResponse(BOATS[9]);
  assert.ok(large.inertia>small.inertia&&large.drag>small.drag);
  assert.ok(large.wave<small.wave&&large.damping<small.damping);
  const v=2.5;
  const radius=(h:HullResponse)=>v/hullTurnRate(h,v,1);
  assert.ok(radius(large)>1.25*radius(small));
  close(radius(large)/radius(small),large.radius/small.radius);
  assert.ok(-trial(small,3,3.55).z> -trial(large,3,3.55).z+1);
  assert.ok(-trial(large,3,0,0,3).z> -trial(small,3,0,0,3).z);
  assert.ok(trial(large,4,-1.46,0,3).speed< -1);
  const furled=hullResponse({...BOATS[8],sail:'reefed'});
  assert.equal(furled.massKg,large.massKg);
  assert.ok(furled.drag<large.drag&&furled.turn>large.turn);
});

test('the same mass as cargo or at the oars displaces the same water but produces different thrust',()=>{
  const base=hullResponse(plan),help=hullResponse({...plan,crew:3});
  const loaded=hullResponse({...plan,cargoKg:ROWER.mass},ROWER.mass);
  close(help.massKg,loaded.massKg);
  close(loaded.sink*1000*SKIFF_FLOATATION.area,2*ROWER.mass);
  assert.equal(loaded.sink,help.sink);
  assert.ok(loaded.turn<base.turn&&loaded.wave<base.wave&&loaded.row<base.row);
  assert.ok(help.row>base.row&&help.inertia>base.inertia);
  const distance=(h:HullResponse)=>-trial(h,4,2.3).z;
  assert.ok(distance(help)>distance(base)&&distance(base)>distance(loaded));
  const empty=hullResponse({...plan,crew:0});
  assert.equal(Math.abs(distance(empty)),0);
});

test('inclination, drag and braking remain bounded for all fleet plans and maximum loads',()=>{
  assert.equal(BOAT_METRES.draft,.365);
  for(const p of [...BOATS,{...plan,scale:.79}])for(const crew of [0,1,3,5]){
    const h=hullResponse({...p,crew},1e6);
    close(h.cargoKg+Math.max(0,h.crew-1)*ROWER.mass,h.maxPayloadKg);
    const pilotSink=crew?SKIFF_FLOATATION.sink*(plan.scale/p.scale)**2:0;
    for(let i=-100;i<=100;i++){
      assert.ok(hull(i/100,.46,1)[1]*h.scale-h.sink-pilotSink>LAKE_STYLE.maximumWaveHeight);
    }
    for(const v of [.05,1,2,7.5]){
      const drag=hullAcceleration(h,v,0,1,0,0);
      assert.ok(drag<0&&v+drag/120>0);
      close(hullAcceleration(h,-v,0,1,0,0),-drag);
      assert.ok(hullAcceleration(h,v,0,1,0,1.65)<drag);
    }
    assert.ok(h.wave>0&&h.wave<1.3);
  }
});

test('manual turns are stable across long and short frames',()=>{
  for(const h of [hullResponse(BOATS[8]),hullResponse(BOATS[9]),hullResponse(plan,260)]){
    const ref=trial(h,8,2.3,.475);
    for(const fps of [12,20,30,48,60,90,120,144,240]){
      const p=trial(h,8,2.3,.475,0,fps);
      close(p.x,ref.x,.025);close(p.z,ref.z,.025);
      close(p.yaw,ref.yaw,.002);close(p.speed,ref.speed,.004);
    }
  }
});

test('the cache is read-only, refreshes on changed load or rig and never writes fleet records',()=>{
  const before=JSON.stringify(BOATS);
  const p={...plan,crew:1,cargoKg:0};
  const original=hullResponse(p);
  assert.equal(hullResponse(p),original);assert.ok(Object.isFrozen(original));
  p.crew=2;p.cargoKg=18;
  const loaded=hullResponse(p,7);
  assert.equal(loaded.cargoKg,25);assert.ok(loaded.inertia>original.inertia);
  p.sail='full';assert.ok(hullResponse(p,7).drag>loaded.drag);
  p.crew=NaN;p.cargoKg=-1;p.scale=Infinity;
  const safe=hullResponse(p,NaN);
  assert.equal(safe.scale,plan.scale);assert.equal(safe.crew,1);assert.equal(safe.cargoKg,0);
  assert.equal(JSON.stringify(BOATS),before);
});
