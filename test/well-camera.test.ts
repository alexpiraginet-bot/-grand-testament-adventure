import {test} from 'node:test';
import assert from 'node:assert/strict';
import {PerspectiveCamera,Vector3} from 'three/webgpu';
import {wellCamera} from '../src/well-camera.ts';
import {wellFrame,WELL_DRAW,type WellPoint} from '../src/well-winch.ts';
import type {Station} from '../src/market-layout.ts';
import {world} from '../tools/region-fixture.ts';

const v=(x=0,y=0,z=0)=>new Vector3(x,y,z);
const phone=390/690;
const station:Station={id:0,x:0,y:0,z:0,rot:0,kind:'well',merchant:null,
  name:'',district:'',approach:{x:0,z:1.54},canopy:false,colliders:[]};
const lift=wellFrame(1.46);

test('the idle and manual camera does no scene probes and pause holds the last shot',()=>{
  let calls=0;
  const view=wellCamera(()=>{calls++;return 1;},()=>{calls++;return .4;},
    ()=>{calls++;return false;},()=>{calls++;return false;});
  const head=v(0,1.55,1.185),base=v(0,2.42,5),look=head.clone().setY(1.7);
  const eye=base.clone(),aim=look.clone();
  for(let k=0;k<120;k++){
    assert.ok(!view.update(head,eye,aim,.02,phone,null,1,null));
    assert.ok(!view.update(head,eye,aim,.02,phone,{...station,kind:'seat'},1,lift));
    assert.ok(!view.update(head,eye,aim,.02,phone,{...station,x:14},1,lift));
  }
  assert.equal(calls,0);
  assert.ok(base.equals(eye)&&look.equals(aim));
  for(let k=0;k<52;k++)assert.ok(view.update(head,eye.copy(base),aim.copy(look),.03,phone,station,1,lift));
  const held=eye.clone(),target=aim.clone();
  assert.ok(view.update(head,eye.copy(base),aim.copy(look),0,phone,null,1,null));
  assert.ok(held.equals(eye)&&target.equals(aim));
  view.reset();calls=0;
  assert.ok(!view.update(head,eye.copy(base),aim.copy(look),.02,phone,null,1,null));
  assert.ok(base.equals(eye)&&look.equals(aim)&&calls===0);
});

test('both ends of the well retain a single shot through the pull and the entire stream',()=>{
  const s={...station,x:-13.4,y:6.7,z:45,rot:.82};
  for(const [aspect,fov,fps] of [[phone,62,15],[.46,52,30],[16/9,52,60]]){
    const camera=new PerspectiveCamera(fov,aspect,.08,500);
    for(const edge of [-1,1] as const)for(const floor of [0,-.316])for(let i=0;i<8;i++){
      const local=(p:WellPoint)=>v(p.x,p.y,p.z).applyAxisAngle(v(0,1,0),s.rot+(edge<0?Math.PI:0)).add(v(s.x,s.y,s.z));
      const head=local({x:0,y:1.55+floor,z:1.185});
      const yaw=i*Math.PI/4;
      const base=head.clone().add(v(Math.sin(yaw)*4.3,1,Math.cos(yaw)*4.3));
      const look=head.clone().setY(head.y+.14),eye=base.clone(),aim=look.clone();
      const view=wellCamera(()=>1,()=>s.y+.4+floor,()=>false);
      const prior=base.clone();
      camera.position.copy(eye);camera.lookAt(aim);
      const rotation=camera.quaternion.clone();
      let sign=0;
      for(let k=-2*fps;k<10*fps;k++){
        const t=k/fps,release=t>=WELL_DRAW.duration;
        const frame=t<0||release?null:wellFrame(t,floor);
        view.update(head,eye.copy(base),aim.copy(look),1/fps,aspect,release?null:s,edge,frame,fov);
        const d=view.diagnostics();
        camera.position.copy(eye);camera.lookAt(aim);camera.updateMatrixWorld();
        assert.ok(prior.distanceTo(eye)<5.37/fps&&head.distanceTo(eye)>.8,JSON.stringify({hz:fps,t,i,edge,d,speed:prior.distanceTo(eye)*fps,gap:head.distanceTo(eye)}));
        assert.ok(rotation.angleTo(camera.quaternion)<2.7/fps);
        if(frame){
          if(!sign)sign=d.side;
          assert.ok(d.framed&&sign===d.side);
          const projected=(point:WellPoint)=>local(point).project(camera);
          if(t>=1.05&&t<=5.25){
            for(const p of [frame.right,frame.left,{x:0,y:1.55+floor,z:.87}]){
              const q=projected(p);
              assert.ok(q.z<1&&Math.abs(q.x)<.89&&Math.abs(q.y)<.75);
            }
          }
          if(frame.flow>.04){
            const a=projected(frame.lip),b=projected(frame.mouth);
            for(const q of [a,b,projected(frame.handle)]){
              assert.ok(q.z<1&&Math.abs(q.x)<.58&&Math.abs(q.y)<.55);
            }
            assert.ok(Math.hypot((a.x-b.x)*aspect,a.y-b.y)*345>56);
            assert.ok(prior.distanceTo(eye)<.12/fps);
          }
        }
        prior.copy(eye);rotation.copy(camera.quaternion);
      }
      assert.ok(!view.diagnostics().active&&base.equals(eye)&&look.equals(aim));
    }
  }
});

test('releasing early while walking restores the moving street camera around a trunk',()=>{
  for(const fps of [10,30,60])for(const end of [.63,2.76,3.96,6.4]){
    const tree=(x:number,z:number,pad:number)=>Math.hypot(x+2,z-2.97)<.25+pad;
    const view=wellCamera(()=>1,()=>.4,()=>false,tree);
    const eye=v(),aim=v(),head=v(0,1.55,1.185),prior=v(0,2.43,5.08),before=head.clone();
    for(let k=0;k<(end+4)*fps;k++){
      const t=k/fps,release=t>=end;
      const step=Math.min(1.18,Math.max(0,t-end)*2);
      head.x=step;head.z=1.185+.42*step;
      const base=head.clone().add(v(0,.88,3.895)),look=head.clone().setY(1.70);
      const on=view.update(head,eye.copy(base),aim.copy(look),1/fps,phone,
        release?null:station,1,release?null:wellFrame(t));
      assert.ok(prior.distanceTo(eye)<5.37/fps+before.distanceTo(head),JSON.stringify({fps,t,end,speed:prior.distanceTo(eye)*fps,gap:head.distanceTo(eye),d:view.diagnostics()}));
      before.copy(head);
      assert.ok(!tree(eye.x,eye.z,.11));
      if(!on)assert.ok(base.equals(eye)&&look.equals(aim));
      prior.copy(eye);
    }
    assert.ok(!view.diagnostics().active);
  }
});

test('the Capernaum guide, awning and opposite-side lintel allow a continuous round trip',()=>{
  const {physics,city,bodyBlocked}=world();
  physics.addMarketCovers(city.market);
  const ray=(a:Vector3,b:Vector3,pad:number)=>physics.ray(a,b,pad);
  const floor=(x:number,z:number)=>physics.heightAt(x,z)+.4;
  const inside=(x:number,z:number)=>!!physics.at(x,z);
  const visitor={x:1.5177641534,z:5.809580882,y:physics.heightAt(1.5177641534,5.809580882),height:1.646};
  for(const [id,edge,offset,range] of [[64,1,0,3.7],[64,1,2.5,3.7],
    [181,-1,0,5.2],[181,-1,Math.PI,5.2],[105,-1,2.5,3.7],[197,-1,0,5.2]] as const){
    const s=city.market[id],heading=s.rot+(edge<0?Math.PI:0);
    assert.equal(s.kind,'well');
    const local=(p:WellPoint)=>v(p.x,p.y,p.z).applyAxisAngle(v(0,1,0),heading).add(v(s.x,s.y,s.z));
    const head=local({x:0,y:0,z:1.185});
    const h=physics.heightAt(head.x,head.z)-s.y;
    head.y+=h+1.55;
    const boom=v(-Math.sin(offset)*.9725,.233,Math.cos(offset)*.9725)
      .applyAxisAngle(v(0,1,0),heading).multiplyScalar(range);
    const base=head.clone().add(boom);
    const yaw=ray(head,base,.16);
    if(yaw<1)base.lerpVectors(head,base,Math.max(0,yaw-.055/range));
    const visitorShot=id===64&&offset===0;
    if(visitorShot)base.set(.4098,11.1029,9.1518);
    // A shoulder ray clips the corner with a wider boom. The retreat
    // must pass the full street-camera padding along the entire line.
    if(id===105)base.set(-114.4311,10.597,-50.771);
    if(id===197)base.set(5190.7458,46.8235,-3336.9262);
    const look=visitorShot?v(1.7629,10.2365,6.5699):head.clone().setY(head.y+.13);
    const eye=v(),aim=v(),prior=base.clone();
    const view=wellCamera(ray,floor,inside,bodyBlocked);
    const fps=id===197?30:15;
    for(let k=-fps;k<11*fps;k++){
      const t=k/fps,release=t>=WELL_DRAW.duration;
      const frame=t<0||release?null:wellFrame(t,h);
      view.update(head,eye.copy(base),aim.copy(look),1/fps,id===197?16/9:phone,
        release?null:s,edge,frame,id===197?52:62,visitorShot?visitor:null);
      const d=view.diagnostics();
      assert.ok(prior.distanceTo(eye)<5.37/fps&&ray(prior,eye,.01)===1&&ray(head,eye,.01)===1);
      if(frame&&frame.flow>.04){
        assert.ok(d.framed&&d.range<1.50);
        if(visitorShot)assert.ok(d.side===-1);
        assert.equal(ray(local(frame.mouth),eye,.07),1);
        assert.equal(ray(local(frame.lip),eye,.07),1);
      }
      prior.copy(eye);
    }
    assert.ok(!view.diagnostics().active&&eye.equals(base)&&aim.equals(look));
  }

  // Cancel mid-pour, run into a corner and stop. The lane arm is clear
  // on the next street, but a straight interpolation would cross a post.
  const s=city.market[197],theta=s.rot+Math.PI;
  const local=(x:number,y:number,z:number)=>v(x,y,z).applyAxisAngle(v(0,1,0),theta).add(v(s.x,s.y,s.z));
  const view=wellCamera(ray,floor,inside,bodyBlocked);
  const start=local(1.66,1.94,1.17),eye=start.clone(),aim=v(),prior=eye.clone();
  const exit=[
    [.06,1.66,1.93,1.17],[.23,1.66,1.89,1.17],[.50,1.66,1.82,1.17],
    [.85,2.95,2.04,1.76],[1.19,3.19,2.23,1.88],[1.54,3.42,2.40,1.97],
    [1.578,3.77,2.38,1.93],[1.5776,4.9553,2.3485,1.7667],
  ];
  const end=local(4.9553,2.3485,1.7667);
  for(let i=-30;i<60;i++){
    const [offset,x,y,z]=exit[Math.min(exit.length-1,Math.max(0,i))];
    const head=local(i<0?0:offset,1.54,i>=6?1.1867:1.185);
    eye.copy(i<0?start:local(x,y,z));aim.copy(head);
    view.update(head,eye,aim,1/15,phone,i<0?s:null,-1,i<0?wellFrame(3.94,-.01):null);
    assert.equal(ray(prior,eye,.01),1);
    assert.equal(ray(head,eye,.012),1);
    assert.ok(prior.distanceTo(eye)<.71);
    prior.copy(eye);
  }
  assert.ok(!view.diagnostics().active&&eye.equals(end),JSON.stringify({d:view.diagnostics(),gap:eye.distanceTo(end),eye,end}));
});
