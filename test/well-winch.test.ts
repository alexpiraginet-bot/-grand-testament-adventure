import {test} from 'node:test';
import assert from 'node:assert/strict';
import {Traversal,type TravelSpace} from '../src/traversal.ts';
import {WELL_DRAW as D,releaseWell,wellFlow,wellFrame,wellTransfer,type WellFrame,type WellPoint} from '../src/well-winch.ts';

const distance=(a:WellPoint,b:WellPoint)=>Math.hypot(a.x-b.x,a.y-b.y,a.z-b.z);
const length=(path:WellPoint[])=>path.reduce((d,p,i)=>i?d+distance(p,path[i-1]):0,0);
const near=(a:number,b:number,tol=1e-9)=>assert.ok(Math.abs(a-b)<tol);
const rest=wellFrame(0),free=length(rest.rope),tail=length(rest.line);

function rig(f:WellFrame){
  near(length(f.rope),free-f.turn*D.drumRadius);
  near(length(f.line),tail+f.turn*D.drumRadius);
  near(distance(f.rope[0],f.guide),.355);
  near(distance(f.pivot,f.bucket),D.pivot);
  near(distance(f.handle,f.pivot),D.bailRise);
  near(f.rope[2].y,f.handle.y);near(f.rope[2].z,f.handle.z);
  assert.ok(f.bail-f.tilt<=.1200001&&f.rope[2].x>=-.020001);
  for(const n of [f.fill,f.flow,f.level,f.leftGrip,f.rightGrip,f.bailGrip,f.jarWeight]){
    assert.ok(n>=-1e-9&&n<=1+1e-9);
  }
  // Sweep the front profile of the staves and both hoops past the stone.
  for(const [h,r] of [[0,.102],[.038,.112],[.167,.134],[.2,.138]]){
    const z=f.bucket.z+h*Math.sin(f.tilt)+r*Math.cos(f.tilt);
    const y=f.bucket.y+h*Math.cos(f.tilt)-r*Math.sin(f.tilt);
    assert.ok(Math.max(.565-z,y-D.rim)>.010);
    if(f.jarWeight>0)assert.ok(Math.max(Math.hypot(f.jar.x,f.jar.z-z)-.073,y-f.mouth.y)>.026);
  }
  if(f.jarWeight>0)assert.ok(Math.max(f.jar.y-D.rim,Math.hypot(f.jar.x,f.jar.z)-.858-.073)>.018);
}

test('draw clock is seekable, finite and symmetric at rest from either bank',()=>{
  const end=wellFrame(D.duration);
  assert.deepEqual(wellFrame(-1),rest);
  assert.deepEqual(wellFrame(NaN,NaN),rest);
  assert.deepEqual(wellFrame(Infinity),end);
  for(const f of [rest,end]){
    near(f.bucket.y,.40);near(f.bucket.z,0);near(f.rope[2].x,0);near(f.turn,0);
    near(f.jarWeight,0);near(f.fill,.23);near(f.bail,0);near(f.leftGrip+f.rightGrip,0);
  }
  for(const hz of [12,15,24,30,60,120,144]){
    let prev=rest;
    for(let k=1;k<=Math.ceil(D.duration*hz);k++){
      const f=wellFrame(k/hz);
      assert.ok(distance(f.bucket,prev.bucket)*hz<1.68);
      assert.ok(Math.abs(f.turn-prev.turn)*hz<8);
      if(k%hz===0)assert.deepEqual(f,wellFrame(Math.round(k/hz)));
      prev=f;
    }
    assert.deepEqual(prev,end);
  }
});

test('both rope strokes, the sliding regrip and the handoff to the bow stay attached on steep ground',()=>{
  for(const floor of [-.317,-.15,0,.001]){
    for(let i=0;i<=D.duration*120;i++){
      const f=wellFrame(i/120,floor);
      rig(f);
      if(f.rightGrip>.001&&f.bailGrip===0){
        near(f.right.x,f.line[1].x);near(f.right.z,f.line[1].z);
        assert.ok(f.right.y>f.line[2].y+.05&&f.right.y<f.line[1].y-.05);
      }
      if(f.bailGrip===1&&f.rightGrip===1){
        near(f.right.y,f.handle.y);near(f.right.z,f.handle.z);near(f.right.x,f.handle.x+D.gripX);
      }
      if(f.leftGrip===1){
        near(f.left.x,f.jar.x-D.jarHandle);near(f.left.z,f.jar.z);near(f.left.y,f.jar.y+D.jarHandleY);
      }
      if(f.t>=.55&&f.t<=1.67||f.t>=1.99&&f.t<=2.62){
        near(f.right.y+D.drumRadius*f.turn,1.315+.56*floor+(f.t>=1.99?.268:0));
      }
    }
  }
  assert.ok(wellFrame(.99).lip.y<D.water);
  near(wellFrame(rest.splashAt!).bucket.y,D.water,.0003);
});

// Independent quadrature of the volume below the tilted lip. A strip at
// w=z/r(y) spans a quadratic cross-section from the base to the waterline.
const foot=D.bucketFoot,height=D.bucketHeight-D.bucketBottom,k=(D.bucketInside-foot)/height;
const volume=(d:number)=>d*(foot*foot+d*k*(foot+d*k/3));
const capacity=Math.PI*volume(height);
function belowLip(f:WellFrame){
  const c=Math.cos(f.tilt),s=Math.sin(f.tilt),n=640;
  let result=0;
  for(let i=0;i<n;i++){
    const a=Math.PI*((i+.5)/n-.5),p=s*Math.sin(a);
    const d=(height*c-D.bucketInside*s+foot*p)/(c-k*p);
    result+=volume(Math.max(0,Math.min(height,d)))*2*Math.cos(a)**2*Math.PI/n;
  }
  return result;
}

test('spill, remaining volume and delayed arrival conserve a single 787 mL dose',()=>{
  near(capacity*.12,.000786705,1e-9);
  for(const floor of [-.317,0]){
    const init=wellFrame(D.startFlow,floor);
    for(let i=0;i<=114;i++){
      const t=D.startFlow+i/100,f=wellFrame(t,floor);
      near(distance(f.lip,init.lip)+distance(f.mouth,init.mouth),0);
      assert.ok(f.lip.y-f.mouth.y>.138&&f.lip.y-f.mouth.y<.151);
      near(f.mouth.z-f.lip.z,.085);
      near(belowLip(f),capacity*f.fill,5e-8);
      near((wellTransfer(t+.00001)-wellTransfer(t-.00001))/.00002,wellFlow(t)/.80,1e-7);
      near(f.level,wellTransfer(t-.18));
      const flying=wellTransfer(t)-f.level;
      assert.ok(flying>=0&&flying<.226);
      near(f.fill+.12*(flying+f.level),.35);
    }
  }
  assert.ok(wellFrame(D.endFlow).level<.9);
  near(wellFrame(D.filled).level,1);
});

test('the accelerated pull leaves positive effective gravity and clears the lip before tipping',()=>{
  const h=1/240;
  for(let i=0;i<=D.duration*240;i++){
    const t=i*h,f=wellFrame(t);
    const p=wellFrame(t-h),q=wellFrame(t+h),rate=t>=1&&t<=2.59?1.15:1;
    const a=(p.bucket.y-2*f.bucket.y+q.bucket.y)/(h*h);
    assert.ok(9.81+a*rate**2>1);
    assert.ok(distance(p.bucket,q.bucket)*rate/(2*h)<1.9);
    if(f.tilt>.1)assert.ok(f.bucket.y>D.rim+.08);
  }
});

test('an interrupted draw preserves momentum, settles free of the rim and never creates another dose',()=>{
  for(let step=0;step<128;step++){
    const start=wellFrame(step/20,-.317),first=releaseWell(start,0)!;
    near(distance(first.bucket,start.bucket)+distance(first.handle,start.handle),0);
    near(first.turn,start.turn);near(first.level,start.level);near(first.fill,start.fill);
    const h=.00001,coast=releaseWell(start,h)!,active=wellFrame(start.t+h,-.317);
    near(distance(coast.bucket,active.bucket)/h,0,.0001);
    if(first.splashAt!==undefined&&first.splashAt>=start.t){
      const splash=releaseWell(start,first.splashAt-start.t)!;
      near(splash.bucket.y,D.water,.0003);
    }
    let prev=first,old:WellFrame|undefined;
    for(let i=1;i<189;i++){
      const f=releaseWell(start,i/120);
      if(!f)break;
      rig(f);
      assert.equal(f.releaseAt,start.t);assert.equal(f.flow,0);
      assert.ok(f.level>=prev.level&&f.level<=wellTransfer(start.t));
      if(start.flow>0&&i===4)assert.ok(capacity*f.fill-belowLip(f)<5e-8);
      assert.ok(distance(prev.bucket,f.bucket)*120<1.75);
      if(old)assert.ok((old.bucket.y-2*prev.bucket.y+f.bucket.y)*120**2>-9.81);
      old=prev;prev=f;
    }
    near(prev.level,wellTransfer(start.t));near(prev.jarWeight,0,.0005);
    near(distance(prev.bucket,rest.bucket),0,.001);
    assert.equal(releaseWell(start,1.55),null);
    assert.deepEqual(start,wellFrame(step/20,-.317));
  }
});

test('jump momentum clears the belted canteen after the grip opens, without moving a pouring spout',()=>{
  const world:TravelSpace={support:()=>5,ceiling:()=>Infinity,move:p=>p};
  for(const t of [.4,.88,1.21,2.3,3.8,4.59,5.28,5.58,5.93])for(const hz of [15,60,120]){
    const walk=new Traversal(),hero={pos:{x:0,z:1.185},heading:0};
    const start=wellFrame(t,-.316);
    assert.deepEqual(releaseWell(start,0,.3),releaseWell(start,0));
    let out=0;
    for(let i=1;i<=Math.floor(.16*hz);i++){
      walk.update(1/hz,hero,{x:0,z:0,run:false,jump:i===1},world);
      const lift=walk.y-5,base=releaseWell(start,i/hz)!,jump=releaseWell(start,i/hz,lift)!;
      if(lift<.085||t>=2&&t<=4.64)assert.deepEqual({...jump,line:base.line},base);
      near(distance(base.bucket,jump.bucket),0);near(jump.jarWeight,base.jarWeight);
      near(jump.level,base.level);near(jump.mouth.y-jump.jar.y,D.jarHeight);
      near(jump.mouth.z,jump.jar.z);near(jump.mouth.x,jump.jar.x);
      near(jump.left.x-jump.jar.x,base.left.x-base.jar.x);
      out=Math.max(out,base.jar.x-jump.jar.x);
      assert.ok(distance(base.jar,jump.jar)<.105&&jump.jar.y>=base.jar.y);
      rig(jump);
    }
    if(t<1||t>=5.5)assert.ok(out>.069);
    for(const invalid of [NaN,Infinity,-.1])assert.deepEqual(releaseWell(start,.08,invalid),releaseWell(start,.08));
  }
});

test('the loose rope yields at the bow without slipping in the eye or borrowing rope from the drum',()=>{
  for(const t of [.5,1.8,2.4,2.8,2.92,3.55,4.17,5.24,5.51,5.69]){
    const start=wellFrame(t,-.316);
    let peak=0;
    for(let i=0;i<=48;i++){
      const elapsed=i/120,h=4.82*elapsed-6.45*elapsed**2;
      const f=releaseWell(start,elapsed,h),base=releaseWell(start,elapsed);
      if(!f||!base){assert.equal(f,base);break;}
      assert.deepEqual(f.rope,base.rope);near(f.turn,base.turn);
      near(length(f.line),length(base.line));
      assert.ok(f.line.length<=16);
      if(f.line.length===base.line.length){
        assert.deepEqual(f.line,base.line);continue;
      }
      const eye=f.line[1],neck=f.line[2];
      assert.deepEqual(eye,base.line[1]);
      near(neck.x,eye.x);near(neck.z,eye.z);near(eye.y-neck.y,.06);
      for(let j=3;j<=10;j++){
        peak=Math.max(peak,f.line[1].z-f.line[j].z);
        assert.ok(f.line[j].x>.205&&f.line[j].y<f.line[j-1].y);
      }
    }
    if(t<2.7||t>5.6)near(peak,0);
    else assert.ok(peak>.02&&peak<.19);
  }
});

test('at release the canteen stays ahead of a rising knee on an oblique step',()=>{
  const world:TravelSpace={support:()=>5,ceiling:()=>Infinity,move:(p,x,z)=>({x:p.x+x,z:p.z+z})};
  for(const hz of [60,120])for(const floor of [0,-.15,-.316]){
    const a=-Math.SQRT1_2,walk=new Traversal(),hero={pos:{x:0,z:1.185},heading:0};
    const start=wellFrame(.65,floor);
    // A forward-left jump brings the thigh nearest the jar at 108–125 ms.
    for(let i=1;i<=Math.floor(.125*hz);i++){
      walk.update(1/hz,hero,{x:a,z:a,run:false,walkSpeed:2.5,jump:i===1},world);
      if(i/hz<.108)continue;
      const f=releaseWell(start,i/hz,walk.y-5)!;
      const advance=a*(hero.pos.x+hero.pos.z-1.185);
      const travel=a*(f.jar.x-start.jar.x+f.jar.z-start.jar.z);
      assert.ok(advance>.035&&travel-advance>.044);
      rig(f);
    }
  }
});

test('an on-foot step carries the flask past the hip and stone without pulling a pouring spout',()=>{
  const still={x:0,z:0};
  for(const floor of [-.317,-.15,0]){
    const grip=wellFrame(.65,floor),mid=releaseWell(grip,.08,0,still)!;
    const left=releaseWell(grip,.08,0,{x:-.07,z:0})!;
    const right=releaseWell(grip,.08,0,{x:.07,z:0})!;
    near(mid.jar.x-left.jar.x,.07);near(right.jar.x-mid.jar.x,.07);
    assert.ok(mid.jar.y>grip.jar.y&&mid.jar.z<grip.jar.z);
    for(const t of [.40,.65,.97,1.18,1.26,1.38,2.92,3.55,4.61,5.2,5.3,5.48,5.91]){
      const start=wellFrame(t,floor);
      assert.deepEqual(releaseWell(start,0,0,still),releaseWell(start,0));
      assert.deepEqual(releaseWell(start,.07,0,{x:Infinity,z:NaN}),releaseWell(start,.07));
      for(const stride of [{x:-.18,z:-.05},{x:.15,z:-.05},{x:.09,z:.18},still]){
        for(const dt of [.01,.035,.075,.12,.15]){
          const solo=releaseWell(start,dt)!,step=releaseWell(start,dt,0,stride)!;
          if(t>=3.5&&t<=4.64)assert.deepEqual(step,solo);
          near(step.mouth.x,step.jar.x);near(step.mouth.z,step.jar.z);
          near(step.mouth.y-step.jar.y,D.jarHeight);
          near(step.left.x-step.jar.x,solo.left.x-solo.jar.x);
          near(step.jarWeight,solo.jarWeight);near(step.level,solo.level);
          near(distance(step.bucket,solo.bucket),0);near(length(step.line),length(solo.line));
          rig(step);
          // A jump a few frames later must keep the first horizontal step.
          const hop=releaseWell(start,dt,.21,stride)!;
          near(hop.mouth.x,hop.jar.x);near(hop.mouth.z,hop.jar.z);rig(hop);
        }
      }
    }
    const bow=wellFrame(2.9,floor);
    const coil=releaseWell(bow,.08,0,still)!.line;
    assert.ok(coil[1].z-coil[6].z>.06);
    near(length(coil),length(releaseWell(bow,.08)!.line));
  }
});
