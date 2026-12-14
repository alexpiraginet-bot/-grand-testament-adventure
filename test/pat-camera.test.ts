import {test} from 'node:test';
import assert from 'node:assert/strict';
import {Euler,PerspectiveCamera,Vector3} from 'three/webgpu';
import {world} from '../tools/region-fixture.ts';
import {patCamera} from '../src/pat-camera.ts';

const phone=390/690;
const v=(x=0,y=0,z=0)=>new Vector3(x,y,z);
const animal={x:0,y:0,z:0,heading:0,scale:1};
const free=()=>patCamera(()=>1,()=>.4,()=>false);

test('idle costs no scene probes, pausing freezes the shot, reset relinquishes it',()=>{
  let calls=0;
  const view=patCamera(()=>{calls++;return 1;},()=>{calls++;return .4;},
    ()=>{calls++;return false;},()=>{calls++;return false;});
  const head=v(.648,1.55,-.31),base=v(3.7,2.52,0),natural=v(.648,1.70,-.31);
  const eye=base.clone(),aim=natural.clone();
  for(let i=0;i<100;i++){
    assert.equal(view.update(head,eye,aim,.02,phone,null,1,-1),false);
    assert.equal(view.update(head,eye,aim,.02,phone,animal,1,3.6),false);
  }
  assert.ok(eye.equals(base)&&aim.equals(natural));
  assert.equal(calls,0);
  for(let i=0;i<100;i++)view.update(head,eye.copy(base),aim.copy(natural),.02,phone,animal,1,-1);
  const prev=eye.clone(),look=aim.clone();
  assert.ok(view.update(head,eye.copy(base),aim.copy(natural),0,phone,null,1,0));
  assert.ok(prev.equals(eye)&&look.equals(aim));
  view.reset();calls=0;
  assert.equal(view.update(head,eye.copy(base),aim.copy(natural),.02,phone,null,1,-1),false);
  assert.ok(eye.equals(base)&&aim.equals(natural)&&calls===0);
});

test('both flanks fit the heads and moving hand from arbitrary yaw on sloping ground',()=>{
  for(const [aspect,fov,hz] of [[phone,62,15],[.46,52,30],[16/9,52,60]]){
    const lens=new PerspectiveCamera(fov,aspect,.1,500);
    for(const side of [-1,1] as const)for(const scale of [.86,1.14])for(let i=0;i<8;i++){
      const a={x:-13.4,y:6.61333,z:45,heading:.82,scale,incline:{pitch:.057,roll:-.03}};
      const rotation=new Euler(a.incline.pitch,-a.heading,a.incline.roll,'YXZ');
      const local=(x:number,y:number,z:number)=>v(x,y,z).multiplyScalar(scale).applyEuler(rotation).add(v(a.x,a.y,a.z));
      const head=local(side*(.408/scale+.24),.98,-.31).setY(a.y+1.55);
      const face=local(side<0?-.16:.02,1.09,-.64);
      const yaw=i*Math.PI/4;
      const base=head.clone().add(v(4.8*Math.sin(yaw),1.09,-4.8*Math.cos(yaw)));
      const target=head.clone().setY(head.y+.15);
      const eye=base.clone(),aim=target.clone(),prior=base.clone(),view=free();
      for(let k=-2*hz;k<7*hz;k++){
        const t=k/hz;
        const touch=local(side<0?-.064:.14,1.01+.043*Math.cos(t*8),-.452+.035*Math.sin(t*8));
        const before=touch.clone();
        const on=view.update(head,eye.copy(base),aim.copy(target),1/hz,aspect,a,side,t<0?-1:t,fov,touch);
        assert.ok(touch.equals(before));
        assert.ok(eye.distanceTo(prior)<=7.31/hz&&eye.distanceTo(head)>.78);
        if(t>=.7&&t<=2.88){
          assert.ok(on&&view.diagnostics().framed);
          lens.position.copy(eye);lens.lookAt(aim);lens.updateMatrixWorld();
          for(const p of [head,face,touch]){
            const q=p.clone().project(lens);
            assert.ok(q.z<1&&Math.abs(q.x)<.82&&Math.abs(q.y)<.72);
          }
          assert.ok(eye.distanceTo(prior)<.085/hz);
        }
        prior.copy(eye);
      }
      assert.ok(!view.diagnostics().active&&eye.equals(base)&&aim.equals(target));
    }
  }
});

test('a post or olive between two clear views stops neither the orbit nor its reversal',()=>{
  for(const hz of [8,15,60])for(const tree of [false,true])for(const t of [.64,1.7,3.6]){
    const pole=(a:Vector3,b:Vector3,pad:number)=>{
      const dx=b.x-a.x,dz=b.z-a.z;
      const u=Math.max(0,Math.min(1,((1.93-a.x)*dx+(.57-a.z)*dz)/Math.max(1e-9,dx*dx+dz*dz)));
      return Math.hypot(a.x+u*dx-1.93,a.z+u*dz-.57)<.22+pad?0:1;
    };
    const trunk=(x:number,z:number,pad:number)=>Math.hypot(x-1.93,z-.57)<.22+pad;
    const view=patCamera(tree?()=>1:pole,()=>.4,()=>false,tree?trunk:undefined);
    const head=v(.648,1.55,-.31),base=v(.648,2.57,3.84),target=v(.648,1.70,-.31);
    const prior=base.clone(),eye=v(),aim=v();
    for(let k=0;k<(t+4)*hz;k++){
      view.update(head,eye.copy(base),aim.copy(target),1/hz,phone,k/hz<t?animal:null,1,k/hz);
      assert.ok(eye.distanceTo(prior)<=7.31/hz);
      assert.equal(pole(prior,eye,.04),1);
      assert.equal(pole(head,eye,.01),1);
      assert.ok(!trunk(eye.x,eye.z,.15));
      if(k/hz>=3&&k/hz<t)assert.ok(eye.z<-1.6);
      prior.copy(eye);
    }
    assert.ok(!view.diagnostics().active&&eye.equals(base)&&aim.equals(target));
  }
});

test('the whistle at the Capernaum wall opens along it, then yields to the raised boom',()=>{
  const {physics,bodyBlocked}=world();
  const ray=(a:Vector3,b:Vector3,r:number)=>physics.ray(a,b,r);
  const inside=(x:number,z:number)=>!!physics.at(x,z);
  const head=v(-13.57103886,8.53567369,38.82076260);
  const base=v(-13.53789117,10.64320769,38.46109785),target=head.clone().add(v(-.045,-.06,.46));
  for(const [aspect,fov,hz] of [[phone,62,15],[16/9,52,30]]){
    const view=patCamera(ray,(x,z)=>physics.heightAt(x,z)+.4,inside,bodyBlocked);
    const lens=new PerspectiveCamera(fov,aspect,.1,500);
    const prior=base.clone(),eye=v(),aim=v();
    for(let k=0;k<hz*10;k++){
      const t=k/hz,u=Math.min(1,t/4.2);
      const a={x:-14.17118741+.25389*u,y:6.62621+.25291*u,z:44.52419-4.07047*u,
        scale:.99305,heading:-.68424+.89318*u};
      view.update(head,eye.copy(base),aim.copy(target),1/hz,aspect,t<6.6?a:null,1,-2,fov);
      assert.ok(eye.distanceTo(prior)<=7.31/hz);
      assert.ok(ray(prior,eye,.03)===1&&ray(head,eye,.01)===1&&!inside(eye.x,eye.z));
      if(t>=2.4&&t<6.6){
        const d=view.diagnostics();
        assert.ok(d.calling&&d.framed);
        lens.position.copy(eye);lens.lookAt(aim);lens.updateMatrixWorld();
        const face=v(a.x-.14*Math.cos(a.heading)+.65*Math.sin(a.heading),
          a.y+1.05,a.z-.14*Math.sin(a.heading)-.65*Math.cos(a.heading));
        assert.equal(ray(face,eye,.03),1);
        for(const p of [head,face]){
          const q=p.clone().project(lens);
          assert.ok(q.z<1&&Math.abs(q.x)<.91&&Math.abs(q.y)<.72);
        }
        assert.ok(Math.abs(eye.x-head.x)>1.6);
      }
      prior.copy(eye);
    }
    assert.ok(!view.diagnostics().active&&eye.equals(base)&&aim.equals(target));
  }
  // A whistle during the previous orbit's release. After one second
  // the donkey's shoulder should be on the phone alongside the player.
  const view=patCamera(ray,(x,z)=>physics.heightAt(x,z)+.4,inside,bodyBlocked);
  const lens=new PerspectiveCamera(62,phone,.1,500),aim=v(),eye=v();
  const initial=head.clone().add(v(.91,2.08,.48)),prior=initial.clone();
  for(let i=0;i<=10;i++){
    const u=i/10;
    const a={x:-14.17119-.19828*u,y:6.62621+.06069*u,z:44.52419-1.06556*u,heading:-.68424*(1-u),scale:.99305};
    view.update(head,eye.copy(initial),aim.copy(target),.098,phone,a,1,-2,62);
    assert.ok(eye.distanceTo(prior)<=7.31*.098&&ray(prior,eye,.03)===1);
    prior.copy(eye);
  }
  lens.position.copy(eye);lens.lookAt(aim);lens.updateMatrixWorld();
  assert.ok(head.clone().project(lens).x<.88);
  assert.ok(v(-14.36947,7.68690,43.45863).project(lens).x>-.88);
});

test('a well placed close view holds, and a cancelled walk forgets a moving animal',()=>{
  const head=v(.648,1.55,-.31),goal=head.clone().add(v(-.045,0,0)).lerp(v(.015,1.085,-.655),.52);
  goal.y-=.09;
  const base=goal.clone().add(v(Math.sin(.2)*Math.cos(.2),Math.sin(.2),-(Math.cos(.2)**2)).multiplyScalar(2.08));
  const eye=v(),aim=v(),view=free(),peer=free();
  for(let i=0;i<100;i++){
    view.update(head,eye.copy(base),aim.copy(goal),1/30,phone,animal,1,.02*i);
    peer.update(head,eye.copy(base),aim.copy(goal),1/30,phone,animal,1,.02*i);
    assert.ok(eye.distanceTo(base)<.001&&aim.distanceTo(goal)<.001);
  }
  for(let i=0;i<200;i++){
    const escape=v(.648,2.6,3.7),follow=head.clone().setY(1.7);
    const other=escape.clone(),look=follow.clone();
    view.update(head,eye.copy(escape),aim.copy(follow),1/60,phone,null,1,-1);
    peer.update(head,other,look,1/60,phone,{...animal,x:5+i*.05},1,3.6+i/60);
    assert.ok(eye.equals(other)&&aim.equals(look));
  }
  assert.ok(!view.diagnostics().active&&!peer.diagnostics().active);
});

test('a fifteen metre whistle widens the shoulder as the animal draws close',()=>{
  for(const [aspect,fov] of [[phone,62],[16/9,52]]){
    const lens=new PerspectiveCamera(fov,aspect,.1,500),view=free();
    const head=v(0,1.55,0),base=v(0,2.55,-4.2),target=v(0,1.7,0);
    const eye=v(),aim=v(),prior=base.clone();
    for(let k=0;k<16*15;k++){
      const t=k/15,z=Math.max(1.62,15-t*1.12);
      const a={...animal,z};
      view.update(head,eye.copy(base),aim.copy(target),1/15,aspect,t<14?a:null,1,-2,fov);
      assert.ok(eye.distanceTo(prior)<=7.31/15);
      if(t>1&&t<14){
        lens.position.copy(eye);lens.lookAt(aim);lens.updateMatrixWorld();
        const p=head.clone().project(lens),q=v(-.14,1.06,z-.65).project(lens);
        assert.ok(p.z<1&&q.z<1&&Math.max(Math.abs(p.x),Math.abs(q.x))<.88);
        if(z<1.71)assert.ok(Math.abs(p.x-q.x)*aspect*345>104);
      }
      prior.copy(eye);
    }
    assert.ok(!view.diagnostics().active&&eye.equals(base)&&aim.equals(target));
  }
});

test('a near-vertical return keeps the horizon and a new pat uses its own hand angle',()=>{
  const lens=new PerspectiveCamera(62,phone,.1,500),view=free();
  const head=v(-.648,1.55,-.31),eye=v(),aim=v();
  const base=head.clone().add(v(-.005,2.12,-.07)),normal=head.clone().add(v(.024,-.08,.47));
  lens.position.copy(base);lens.lookAt(normal);
  const last=lens.quaternion.clone();
  for(let i=0;i<530;i++){
    const t=i/60;
    const a=t<1.5?{...animal,x:head.x,z:2.8}:t>=2&&t<5.6?animal:null;
    view.update(head,eye.copy(base),aim.copy(normal),1/60,phone,a,-1,t<1.5?-2:t-2);
    lens.position.copy(eye);lens.lookAt(aim);
    assert.ok(last.angleTo(lens.quaternion)*60<3.05);
    last.copy(lens.quaternion);
    if(t>4&&t<5){
      const d=view.diagnostics();
      assert.ok(!d.calling&&d.framed&&d.angle>.73&&d.angle<.84);
    }
  }
  assert.ok(!view.diagnostics().active&&eye.equals(base)&&aim.equals(normal));
});
