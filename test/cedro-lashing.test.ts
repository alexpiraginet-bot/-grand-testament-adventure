import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {BOATS,boatGeometry,boatPose,fleet,hull} from '../src/harbor-fleet.ts';
import {Surface,harborMaterials} from '../src/harbor-mesh.ts';
import {cedroLashing} from '../src/cedro-lashing.ts';
import {bufferBytes} from '../src/quarter-lod.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {lakeSampler} from '../src/lake-surface.ts';
import {fisherNames,freeBoatPlay} from '../src/free-boat-play.ts';
import {SkiffPilot} from '../src/harbor-ride-pilot.ts';
import type {HouseMaps} from '../src/facade-materials.ts';

const id=8,plan=BOATS[id],mats=harborMaterials({} as HouseMaps,false);
const read=(name:string)=>JSON.parse(readFileSync(new URL('../public/world/'+name+'.json',import.meta.url),'utf8'));
const field=new Terrain(read('cafarnaum'),decodeHeights(read('cafarnaum-heights')));
const surface=new Surface();
cedroLashing(surface,hull(-1,1,1),plan.ink);
const cord=surface.mesh(mats.wood,'Cedro');
function marked(mesh:THREE.Mesh){
  const c=mesh.geometry.attributes.color;
  if(c)for(let i=0;i<c.count;i++)if(c.getZ(i)>5*c.getX(i))return true;
  return false;
}

test('only the detailed Cedro has dyed turns, batched into the hull ahead of the moving sail',()=>{
  assert.equal(fisherNames[id],'Cedro');
  for(const detail of [true,false])for(const b of [plan,BOATS[14],{...plan}]){
    const model=boatGeometry(b,mats,detail,id);
    const [body,sail]=model.children as THREE.Mesh[];
    assert.equal(model.children.length,2);
    assert.equal(body.material,mats.wood);
    assert.equal(sail.material,mats.fabric);
    assert.equal(marked(body),detail&&b===plan);
    if(detail&&b===plan){
      const plain=boatGeometry({...plan},mats,true,id).children[0] as THREE.Mesh;
      const extra=(body.geometry.index!.count-plain.geometry.index!.count)/3;
      assert.ok(extra>0&&extra<2100);
      assert.ok(bufferBytes(body)-bufferBytes(plain)<70000);
    }
  }
  const {attributes,index}=cord.geometry;
  for(const a of Object.values(attributes))assert.ok(a.array.every(Number.isFinite));
  assert.ok(index&&index.array.every(i=>i<attributes.position.count));
  const box=new THREE.Box3().setFromObject(cord,true);
  // Clear of the fisherman at -1.79, the stowed oars at -2.5 and the
  // steering sweep that crosses the stern to starboard, beyond z=+.66.
  assert.ok(box.max.x< -2.96&&box.min.x> -4.3);
  assert.ok(box.max.z<.28&&box.min.z>-.28&&box.min.y>.67);
});

test('the two indigo lengths remain visible through the full rig from water level and the afterdeck',()=>{
  const model=boatGeometry(plan,mats,true,id);
  const eye=new THREE.Vector3(),target=new THREE.Vector3(),rgb=new THREE.Vector3(),ray=new THREE.Raycaster();
  for(const view of [[-6.08,.51,-.28],[-4.73,.574,-1.86],[-4.41,1.24,1.65],[-2.44,1.82,-.6],[-8.64,1.88,-1.5]]){
    eye.fromArray(view);
    let pattern='';
    for(let i=0;i<=70;i++){
      const h=.002+i*.0044;
      target.set(-4.15-.178*h,.953+h,0);
      ray.set(eye,target.sub(eye).normalize());
      const hit=ray.intersectObject(model,true)[0];
      if(!hit?.face)continue;
      rgb.fromBufferAttribute((hit.object as THREE.Mesh).geometry.attributes.color,hit.face.a);
      if(rgb.z>5*rgb.x)pattern+='B';
      else if(rgb.x>1.5&&rgb.x>10*rgb.z)pattern+='Y';
    }
    assert.match(pattern,/^Y{3,}B{2,}Y{6,}B{2,}Y{3,}$/,view.join(','));
  }
});

test('the mark follows drift, loan, steering, anchoring and return on the same boat above both water grids',()=>{
  const p=cord.geometry.attributes.position,q=new THREE.Vector3();
  for(const mobile of [true,false]){
    const group=new THREE.Group(),sample=lakeSampler(field,mobile);
    const draw=fleet(group,mats,mobile,sample),play=freeBoatPlay(field,[],sample,new SkiffPilot());
    let t=9;
    const pose=()=>play.read(id)??boatPose(plan,t,id,sample);
    const body={pos:{x:0,z:0},heading:0},camera={yaw:0,idle:0};
    const handoff=(action:string)=>play.handoff('loan:'+action+'-8',{pos:pose(),basket:'completed',owner:{
      id:'crew:8',label:'Cumprimentar',kind:'talk',available:true,anchor:pose(),height:.17}},()=>true);
    const visible=()=>{
      const marks:THREE.Mesh[]=[];
      group.traverseVisible(o=>{
        if(o instanceof THREE.Mesh&&!(o instanceof THREE.InstancedMesh)&&o.material===mats.wood&&marked(o))marks.push(o);
      });
      return marks;
    };
    play.prepare(t,0,undefined,undefined);
    draw(t,pose(),1,undefined,play.read);
    const [original]=visible();
    assert.ok(original);
    function verify(){
      const now=pose();
      draw(t,now,1,undefined,play.read);group.updateMatrixWorld(true);
      const marks=visible();
      assert.equal(marks.length,1);assert.equal(marks[0],original);
      const world=new THREE.Matrix4().compose(new THREE.Vector3(now.x,now.y,now.z),
        new THREE.Quaternion().setFromEuler(new THREE.Euler(now.roll,now.yaw,now.pitch,'YXZ')),
        new THREE.Vector3().setScalar(plan.scale));
      assert.ok(world.equals(original.matrixWorld));
      for(let i=0;i<p.count;i++){
        q.fromBufferAttribute(p,i).applyMatrix4(world);
        assert.ok(q.y-sample(q.x,q.z,t)>.48);
      }
    }
    const advance=(steps:number,power=0)=>{
      for(let i=0;i<steps;i++){
        play.prepare(t+=.1,.1,undefined,undefined);
        play.tick(body,camera,{move:{x:.71,y:power},run:true},false,.1,t);
        if(i%8===0)verify();
      }
      verify();
    };
    verify();assert.ok(handoff('ask'));advance(22);
    assert.ok(play.take(id));advance(25,.53);
    assert.ok(play.release(-1)||play.release(1));advance(30);
    assert.ok(handoff('return'));advance(4);
    draw(t,{x:pose().x+45,z:pose().z},1,undefined,play.read);
    assert.equal(visible().length,0);
    verify();
  }
});
