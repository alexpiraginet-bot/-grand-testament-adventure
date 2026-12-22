import {test} from 'node:test';
import assert from 'node:assert/strict';
import {PerspectiveCamera,Vector3} from 'three/webgpu';
import {TowCamera,towView} from '../src/tow-camera.ts';

const p={x:-15.2,z:380.8};
test('the swimmer, handle and outer weave fit in the portrait frustum through a full turn',()=>{
  let rim=0;
  for(const [w,h,fov] of [[390,844,62],[320,568,62],[430,932,62],[810,1440,52]]){
    const camera=new PerspectiveCamera(fov,w/h,.065,6000);
    for(let a=0;a<360;a+=5)for(let y=0;y<360;y+=30)for(const pitch of [.12,.25,.42]){
      const yaw=y*Math.PI/180,theta=a*Math.PI/180,co=Math.cos(yaw),si=Math.sin(yaw);
      const q={x:p.x+1.04*Math.sin(theta),z:p.z+1.04*Math.cos(theta)};
      const t=towView(p,q,yaw,3.14,Math.tan(fov*Math.PI/360)*w/h),d=3.14+t.back;
      camera.position.set(p.x-si*Math.cos(pitch)*d,.54+Math.sin(pitch)*d,p.z+co*Math.cos(pitch)*d);
      camera.lookAt(p.x+t.side*co,.54+.15-.27-Math.abs(t.side)*.38,p.z+t.side*si);
      camera.updateMatrixWorld();
      for(const [c,r,k] of [[p,.23,.25],[q,.365,.025],[q,.19,.55]] as const){
        for(let i=0;i<8;i++){
          const u=i*Math.PI/4;
          const z=new Vector3(c.x+Math.cos(u)*r,k,c.z+Math.sin(u)*r).project(camera);
          rim=Math.max(rim,Math.abs(z.x));
          assert.ok(Math.abs(z.y)<.97&&z.z>0&&z.z<1);
        }
      }
    }
  }
  assert.ok(rim<.96,'widest projected point '+rim);
});

test('camera release, pauses, reduced motion, stale tow coordinates and landscape orientation',()=>{
  const c=new TowCamera(),q={x:p.x+1,z:p.z};
  c.update(p,q,0,3.2,62,390/844,1,true);
  assert.ok(c.back>1&&c.side>0);
  const held=[c.back,c.side];
  c.update(p,undefined,2,3.2,62,390/844,0,true);
  assert.deepEqual([c.back,c.side],held);
  c.update(p,undefined,2,3.2,62,390/844,1/30,true);
  assert.ok(c.back<held[0]&&c.back>0&&c.side>0);
  c.update(p,q,0,3.2,62,390/844,1/30,false);
  assert.deepEqual([c.back,c.side],[0,0]);
  for(const [point,aspect] of [[{x:p.x+15,z:p.z},.5],[q,16/9],[undefined,.42]] as const){
    c.update(p,point,0,3.2,62,aspect,1,true);
    assert.equal(c.back,0);assert.equal(c.side,0);
  }
  const q2={x:p.x-1,z:p.z};
  c.update(p,q2,0,3.2,62,390/844,1,true);
  assert.ok(c.side<0);
});
