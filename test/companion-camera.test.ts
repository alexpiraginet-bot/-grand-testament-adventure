import {test} from 'node:test';
import assert from 'node:assert/strict';
import {PerspectiveCamera,Vector3} from 'three/webgpu';
import {world} from '../tools/region-fixture.ts';
import {Workshop} from '../src/handwork-physics.ts';
import {exploration} from '../src/traversal-scene.ts';
import {companionCamera} from '../src/companion-camera.ts';

const portrait=390/690;
const {city,physics,bodyBlocked}=world();
const {harbor}=city,{ride}=harbor;
const deck=(x:number,z:number)=>ride.deckHeight(x,z)??harbor.deckHeight(x,z);
const work=new Workshop(physics,city.work);
const path=exploration({physics,harbor,deck,wave:()=>0,crowd:()=>null,boat:()=>undefined,other:bodyBlocked,say:()=>{}});
const ray=(a:Vector3,b:Vector3,r:number)=>Math.min(physics.ray(a,b,r),path.shore.ray(a,b,null),
  harbor.ray(a,b,r),ride.quayRay(a,b,r),work.ray(a,b,r));
const floor=(x:number,z:number)=>Math.max(deck(x,z)??physics.heightAt(x,z),0)+.4;
const inside=(x:number,z:number)=>!!physics.at(x,z);

function frame(x:number,z:number,gx:number,gz:number,yaw:number,range=3.7){
  const head=new Vector3(x,physics.heightAt(x,z)+1.55,z);
  const guide={x:gx,z:gz,y:physics.heightAt(gx,gz),height:1.646};
  const eye=head.clone().add(new Vector3(-Math.sin(yaw)*.96,.28,Math.cos(yaw)*.96).multiplyScalar(range));
  const aim=head.clone().setY(head.y+.15);
  return {head,eye,aim,guide,yaw};
}

function projected(f:ReturnType<typeof frame>,aspect:number,fov:number){
  const {head,guide,eye,aim}=f;
  const camera=new PerspectiveCamera(fov,aspect,.1,60000);
  camera.position.copy(eye);camera.lookAt(aim);camera.updateMatrixWorld();
  const face=new Vector3(guide.x,guide.y+guide.height-.13,guide.z);
  const a=head.clone().project(camera),b=face.clone().project(camera);
  const feet=face.clone().setY(guide.y).project(camera);
  const dx=(a.x-b.x)*345*aspect,dy=(a.y-b.y)*345;
  return {a,b,face,feet,dx,gap:Math.hypot(dx,dy)};
}

test('idle, explicit reset, pause and return leave the ordinary follow camera alone',()=>{
  let calls=0;
  const pair=companionCamera(()=>{calls++;return 1;},()=>{calls++;return 0;},
    ()=>{calls++;return false;},()=>{calls++;return false;});
  const {head,guide,eye,aim}=frame(-6.208,43.96,-6.208,42.42,0);
  const base=eye.clone(),target=aim.clone();
  for(let i=0;i<100;i++){
    assert.equal(pair.update(head,eye,aim,.05,0,portrait,'out',null),false);
    assert.equal(pair.update(head,eye,aim,.05,0,portrait,'back',guide),false);
  }
  assert.equal(calls,0);
  assert.ok(eye.equals(base)&&aim.equals(target));
  for(let i=0;i<50;i++)pair.update(head,eye.copy(base),aim.copy(target),.02,0,portrait,'out',guide);
  const old=eye.clone(),look=aim.clone();
  assert.ok(pair.update(head,eye.copy(base),aim.copy(target),0,0,portrait,'out',guide));
  assert.ok(eye.equals(old)&&aim.equals(look));
  for(let i=0;i<100;i++){
    pair.update(head,eye.copy(base),aim.copy(target),.02,0,portrait,'idle',null);
    assert.ok(old.distanceTo(eye)<.14);
    old.copy(eye);
  }
  assert.ok(!pair.diagnostics().active&&eye.equals(base)&&aim.equals(target));
  pair.update(head,eye,aim,.02,0,portrait,'out',guide);
  pair.reset();calls=0;
  assert.equal(pair.update(head,eye,aim,.02,0,portrait,'idle',null),false);
  assert.equal(calls,0);
});

test('a greeting opens to the left of the market wall and leaves room for the hand',()=>{
  for(const [aspect,fov,range,hz] of [[portrait,62,3.7,15],[portrait,62,5.2,30],[.45,52,3.7,60],[16/9,52,4.4,60]]){
    const pair=companionCamera(ray,floor,inside,bodyBlocked);
    const f=frame(-6.2082,43.9586,-6.20824,42.41857,0,range);
    const {head,eye,aim,guide}=f;
    const base=eye.clone(),target=aim.clone(),old=base.clone();
    for(let i=1;i<=2*hz;i++){
      assert.ok(pair.update(head,eye.copy(base),aim.copy(target),1/hz,0,aspect,'greet',guide,fov));
      assert.ok(eye.distanceTo(old)<=7.4/hz&&ray(old,eye,.03)===1);
      assert.ok(!inside(eye.x,eye.z)&&eye.y>=floor(eye.x,eye.z)&&ray(head,eye,.16)===1);
      if(i===Math.round(.5*hz))assert.ok(projected(f,aspect,fov).gap>70);
      old.copy(eye);
    }
    const {a,b,face,feet,dx}=projected(f,aspect,fov);
    assert.ok(dx>125&&a.x<.55&&b.x>-.55);
    assert.equal(ray(face,eye,.11),1);
    assert.ok(pair.diagnostics().offset<-1.95);
    if(aspect===portrait){
      assert.ok(Math.abs(eye.distanceTo(head)-2.6)<.06);
      assert.ok((1-feet.y)*345<508,'feet above the touch actions');
    }
    const camera=new PerspectiveCamera(fov,aspect,.1,60000);
    camera.position.copy(eye);camera.lookAt(aim);camera.updateMatrixWorld();
    for(let i=0;i<12;i++){
      const hand=new Vector3(guide.x+.51*Math.sin(i*Math.PI/6),guide.y+1.12,guide.z+.51*Math.cos(i*Math.PI/6));
      hand.project(camera);
      assert.ok(Math.abs(hand.x)<.99&&Math.abs(hand.y)<.78,JSON.stringify({aspect,range,i,hand}));
    }
  }
});

test('the indicated well stays in a two-shot while the control yaw turns toward it',()=>{
  const pair=companionCamera(ray,floor,inside,bodyBlocked);
  const f=frame(1.4766,7.25268,1.51776,5.80958,.309);
  const {head,guide,eye,aim}=f,base=new Vector3(-.143246,11.608067,10.462958);
  const old=base.clone(),target=aim.clone();
  for(let i=0;i<120;i++){
    const yaw=.309+1.1*i/119;
    pair.update(head,eye.copy(base),aim.copy(target),1/60,yaw,portrait,'there',guide,62);
    assert.equal(ray(old,eye,.02),1);
    assert.equal(ray(head,eye,.01),1);
    if(i>59){
      const {face,dx,feet}=projected(f,portrait,62);
      assert.ok(dx>180&&ray(face,eye,.12)===1&&(1-feet.y)*345<506);
      assert.ok(old.distanceTo(eye)<.01);
    }
    old.copy(eye);
  }
});

test('the walk keeps both faces in view on either side of the street',()=>{
  for(const [x,z,gx,gz,yaw,sign] of [
    [-10.90104,41.69817,-12.61632,41.00602,-1.19334,-1],
    [-18.96319,34.93951,-19.00383,33.04062,-.01082,-1],
    [-20.19668,22.69269,-19.85824,20.86916,.19764,-1],
    [-13.99629,14.62101,-12.42341,13.89301,1.07575,1],
  ]){
    const f=frame(x,z,gx,gz,yaw),{head,guide,eye,aim}=f;
    const old=eye.clone(),base=eye.clone(),target=aim.clone();
    const pair=companionCamera(ray,floor,inside,bodyBlocked);
    for(let i=0;i<50;i++){
      pair.update(head,eye.copy(base),aim.copy(target),1/30,yaw,portrait,i>35?'wait':'out',guide);
      assert.equal(ray(old,eye,.02),1);
      assert.equal(ray(head,eye,.16),1);
      assert.ok(!inside(eye.x,eye.z)&&!bodyBlocked(eye.x,eye.z));
      old.copy(eye);
    }
    const {a,b,face,dx}=projected(f,portrait,62);
    assert.ok(Math.abs(dx)>100&&Math.abs(a.x)<.5&&Math.abs(b.x)<.5);
    assert.ok(pair.diagnostics().offset*sign>1.7);
    assert.equal(ray(face,eye,.10),1);
  }
});

test('a narrow lane uses some height when neither shoulder fits',()=>{
  const wall=(a:Vector3,b:Vector3,pad:number)=>Math.max(Math.abs(a.x),Math.abs(b.x))+pad>.81?0:1;
  const pair=companionCamera(wall,()=>.4,()=>false);
  const f=frame(0,0,0,-1.7,0),{head,guide,eye,aim}=f;
  head.y=1.55;guide.y=0;
  const base=new Vector3(0,2.5,3.55),target=head.clone().setY(1.70);
  for(let i=0;i<100;i++){
    pair.update(head,eye.copy(base),aim.copy(target),1/60,0,portrait,'wait',guide);
    assert.equal(wall(head,eye,.17),1);
  }
  const {gap}=projected(f,portrait,62);
  assert.ok(Math.abs(eye.x)>.44&&eye.y>3&&gap>100);
});

test('a tree or post between two valid booms does not cause a cut on entry or release',()=>{
  for(const hz of [15,60])for(const trunk of [false,true])for(const [x,z] of [[-.84,2.115],[-.63,1.88],[-.42,2.115]]){
    const pole=(a:Vector3,b:Vector3,pad:number)=>{
      const dx=b.x-a.x,dz=b.z-a.z;
      const t=Math.max(0,Math.min(1,((x-a.x)*dx+(z-a.z)*dz)/Math.max(1e-9,dx*dx+dz*dz)));
      return Math.hypot(a.x+t*dx-x,a.z+t*dz-z)<.17+pad?0:1;
    };
    const tree=(u:number,v:number,pad:number)=>Math.hypot(x-u,z-v)<.17+pad;
    const pair=companionCamera(trunk?()=>1:pole,()=>.4,()=>false,trunk?tree:undefined);
    const head=new Vector3(0,1.55,0),guide={x:0,z:-1.76,y:0,height:1.64};
    const base=new Vector3(0,2.57,3.55),target=head.clone().setY(1.70);
    const eye=base.clone(),aim=target.clone(),old=eye.clone();
    for(let i=0;i<hz*5;i++){
      const phase=i<hz*2?'out':'idle';
      pair.update(head,eye.copy(base),aim.copy(target),1/hz,0,portrait,phase,guide);
      assert.ok(eye.distanceTo(old)<=7.5/hz);
      assert.equal(pole(old,eye,.02),1);
      assert.equal(pole(head,eye,.01),1);
      assert.ok(!tree(eye.x,eye.z,.16));
      if(i===2*hz-1)assert.ok(Math.abs(eye.x)>.9);
      old.copy(eye);
    }
    assert.ok(!pair.diagnostics().active&&eye.equals(base)&&aim.equals(target));
  }
});

test('on the final bend the eye can change shoulders without crossing the corner',()=>{
  // Player, guide and unadjusted yaw at thirds of a second in Capernaum.
  const track=[
    [-.6613,8.4694,1.0037,7.6571,1.1176],
    [-.3068,8.2064,1.3583,7.3967,1.1206],
    [-.0351,8.0089,1.5891,7.2272,1.1224],
    [.0662,7.9358,1.5891,7.0375,1.1045],
    [.3825,7.8095,1.5638,6.6017,.9688],
    [.7206,7.6469,1.5383,6.1624,.7383],
    [.9656,7.4388,1.5195,5.8392,.5098],
    [1.0864,7.3703,1.5178,5.8096,.3734],
    [1.3899,7.2811,1.5178,5.8096,.2277],
    [1.4497,7.2635,1.5178,5.8096,.2572],
  ];
  const pair=companionCamera(ray,floor,inside,bodyBlocked);
  let old:Vector3|undefined,side=0,changes=0;
  for(let i=-30;i<120;i++){
    const t=Math.max(0,Math.min(9,i/10)),k=Math.min(8,Math.floor(t));
    const [x,z,gx,gz,yaw]=track[k].map((v,j)=>v+(track[k+1][j]-v)*(t-k));
    const f=frame(x,z,gx,gz,yaw),{head,guide,eye,aim}=f;
    if(i===-30)eye.add(new Vector3(Math.cos(yaw)*1.9,0,Math.sin(yaw)*1.9));
    assert.ok(pair.update(head,eye,aim,1/30,yaw,portrait,i<64?'out':'there',guide));
    const d=pair.diagnostics();
    if(side&&side!==d.side)changes++;
    side=d.side;
    if(old)assert.ok(ray(old,eye,.02)===1&&eye.distanceTo(old)<.24);
    const {a,b,gap,face}=projected(f,portrait,62);
    assert.ok(gap>65&&Math.abs(a.x)<.8&&Math.abs(b.x)<.8);
    assert.ok(ray(head,eye,.16)===1&&ray(face,eye,.01)===1&&!inside(eye.x,eye.z));
    old=eye;
  }
  assert.equal(changes,1);
  assert.equal(side,-1);
});
