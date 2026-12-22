import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {DoubleSide,InstancedMesh,Matrix4,MeshBasicMaterial,PerspectiveCamera,Raycaster,Scene,Vector2,Vector3} from 'three/webgpu';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {districts} from '../src/districts.ts';
import {missionRoutes,settlementLayout} from '../src/world-layout.ts';
import {planDwelling} from '../src/dwelling-plan.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {plantVillage} from '../src/grove-layout.ts';
import {treeMeshes} from '../src/grove-shapes.ts';
import {groveCamera} from '../src/grove-camera.ts';
import {GalileeField} from '../src/galilee-field.ts';
import {groveLayout} from '../src/galilee-grove-layout.ts';
import {galileeGrove} from '../src/galilee-grove.ts';

const read=(name:string)=>readFileSync(new URL('../public/world/'+name,import.meta.url));
const json=(name:string)=>JSON.parse(read(name+'.json').toString());
const t=new Terrain(json('cafarnaum'),decodeHeights(json('cafarnaum-heights')));
const routes=missionRoutes(t),lots=districts(t,settlementLayout(t,routes),routes);
const physics=new VillagePhysics(t,lots.map((b,i)=>planDwelling(t,b,i)),[]);
const village=plantVillage(t,routes,lots.map(b=>({...b,hx:b.w/2+.04,hz:b.d/2+.04})),true);
const olive=village.treeSpots.find(p=>p.x===-17.21&&p.z===42.5)!;
const ground=(x:number,z:number)=>physics.heightAt(x,z)+.4;
const inside=(x:number,z:number)=>!!physics.at(x,z);
const ray=(a:Vector3,b:Vector3,r:number)=>physics.ray(a,b,r);
const bark=(k:'olive'|'palm'|'wild')=>new InstancedMesh(treeMeshes(k,'detail').bark,
  new MeshBasicMaterial({side:DoubleSide}),1);
const scene=new Scene(),tree=bark(olive.kind);
const c=olive.size*Math.cos(olive.angle),s=olive.size*Math.sin(olive.angle);
tree.setMatrixAt(0,new Matrix4().set(c,0,s,olive.x,0,olive.height,0,olive.y,-s,0,c,olive.z,0,0,0,1));
scene.add(tree);
const setup=()=>groveCamera(scene,village.treeBlocked,ray,ground,inside);

// Recorded front orbit at the first market. The root collider alone misses
// the bent limb across the lens. Test the actual triangles independently.
const head=new Vector3(-14.049175670437947,8.563938262788602,44.74831321878513);
const original=new Vector3(-18.135135862466996,8.828262626443635,43.11553325739175);
const yaw=1.9509642166892553;
const aim=(a:number)=>new Vector3(head.x+.21*Math.cos(a),head.y-.8898,head.z+.21*Math.sin(a));
function frame(eye:Vector3){
  const camera=new PerspectiveCamera(52,16/9,.1,60000),target=aim(yaw);
  camera.position.copy(eye);camera.lookAt(target);camera.updateMatrixWorld();
  const probe=new Raycaster(undefined,undefined,.09,eye.distanceTo(target)-.05);
  let count=0,center=0,near=Infinity;
  for(let j=-6;j<=6;j++)for(let i=-6;i<=6;i++){
    probe.setFromCamera(new Vector2(i/6.5,j/6.5),camera);
    const hit=probe.intersectObject(tree,false)[0];
    if(!hit)continue;
    count++;near=Math.min(near,hit.distance);
    if(Math.abs(i)<2&&Math.abs(j)<4)center++;
  }
  return {count,near,center};
}

test('the first market olive clears the rider without collapsing the boom',()=>{
  const solve=setup(),eye=original.clone(),target=aim(yaw),start=head.clone();
  const before=frame(eye);
  assert.ok(before.count>50&&before.center>0&&before.near<.22);
  assert.ok(solve.update(head,eye,1/60,true,target));
  const after=frame(eye);
  assert.ok(after.count<8&&after.center===0&&after.near>1);
  assert.ok(eye.distanceTo(head)>4&&ray(head,eye,.16)===1&&!inside(eye.x,eye.z));
  assert.deepEqual(head,start);assert.deepEqual(target,aim(yaw));
  const same=original.clone();
  solve.update(head,same,0,true,target);
  assert.deepEqual(same,eye);
});

test('both directions of orbit converge to one steady shot without a sudden retraction',()=>{
  for(const hz of [20,60])for(const sign of [1,-1]){
    const solve=setup(),d=original.distanceTo(head),y=original.y-head.y,r=Math.sqrt(d*d-y*y);
    let last:Vector3|undefined,look:Vector3|undefined;
    for(let i=0;i<4*hz;i++){
      const a=yaw+sign*Math.min(0,i/hz-1.65)*1.38;
      const eye=new Vector3(head.x-r*Math.sin(a),head.y+y,head.z+r*Math.cos(a));
      const hit=ray(head,eye,.16),target=aim(a);
      if(hit<1)eye.lerp(head,1-hit+.055/d);
      solve.update(head,eye,1/hz,true,target);
      const dir=target.clone().sub(eye).normalize();
      assert.equal(ray(head,eye,.16),1);
      assert.ok(eye.y>=ground(eye.x,eye.z));
      if(last&&look){
        assert.ok(eye.distanceTo(last)*hz<10);
        assert.ok(dir.angleTo(look)*hz<3.7);
      }
      last=eye;look=dir;
    }
    assert.ok(last&&last.distanceTo(head)>4&&frame(last).center===0);
  }
});

test('cuts, paused frames, interiors and manual compositions leave no residual steering',()=>{
  let queries=0;
  const solve=groveCamera(scene,(x,z,r)=>{queries++;assert.ok(r<=5);return village.treeBlocked(x,z,r);},ray,ground,inside);
  assert.ok(solve.update(head,original.clone(),1/60,true,aim(yaw)));
  const earlier=queries,eye=original.clone();
  assert.equal(solve.update(head,eye,1/60,false,aim(yaw)),false);
  assert.deepEqual(eye,original);assert.equal(queries,earlier);
  const clear=new Vector3(-9,10,45),saved=clear.clone();
  assert.equal(solve.update(head,clear,1/60),false);
  assert.deepEqual(clear,saved);
  solve.reset();
  const cut=new Vector3(-1300,220,-1924),far=cut.clone().add(new Vector3(0,.4,10));
  assert.equal(solve.update(cut,far,1/60),false);
  assert.deepEqual(far,cut.clone().add(new Vector3(0,.4,10)));
});

test('regional near slots follow real palms and hillside olives, never the basalt collision discs',()=>{
  const terrain=new Terrain(t.meta,decodeHeights(json('cafarnaum-heights')));
  terrain.extend(new GalileeField(read('galilee-r17.bin'),terrain));
  const field=groveLayout(terrain,[],[]),land=new Scene();
  const draw=galileeGrove(land,terrain,[],[],true);
  const floor=(x:number,z:number)=>terrain.heightAt(x,z)+.4;
  const guard=groveCamera(land,draw.blocked,()=>1,floor,()=>false);
  try{
    const palm=field.cell(-42,13).roots.find(p=>p.kind==='palm')!;
    const high=field.cell(-54,13).roots;
    const hill=high.find(p=>p.y>100&&p.kind==='olive')!,rock=high.find(p=>p.y>100&&p.kind==='basalt')!;
    for(const p of [palm,hill,rock,palm]){
      draw.update(p,1);
      assert.ok(draw.blocked(p.x,p.z,.01));
      const top=p.y+1.58,base=new Vector3(p.x,top,p.z-3.8);
      const raw=new Vector3(p.x,top+.33,p.z+.44),eye=raw.clone();
      assert.equal(guard.update(base,eye,1/60),p.kind!=='basalt');
      if(p.kind==='basalt')assert.deepEqual(eye,raw);
      else assert.ok(eye.distanceTo(raw)>.3&&eye.distanceTo(base)>2.5&&eye.y>=floor(eye.x,eye.z));
      // Same solid at ground level, no bark at a point above the crown.
      const up=new Vector3(0,14,0);
      assert.equal(guard.update(base.add(up),raw.add(up),1/60),false);
    }
  }finally{field.dispose();draw.dispose();}
});

test('a closed doorway vetoes the lateral solution and the orbit recovers after passing a trunk',()=>{
  const permitted=(x:number,z:number)=>Math.abs((x-head.x)*Math.cos(yaw)+(z-head.z)*Math.sin(yaw))<.02;
  const solve=groveCamera(scene,village.treeBlocked,ray,ground,(x,z)=>!permitted(x,z));
  const eye=original.clone();
  assert.ok(solve.update(head,eye,1/60,true,aim(yaw)));
  assert.ok(permitted(eye.x,eye.z)&&eye.distanceTo(head)>2.5&&eye.distanceTo(head)<4);
  const q=setup(),d=4.4;
  let old:Vector3|undefined;
  for(let i=0;i<=540;i++){
    const angle=yaw+Math.min(2.35,i/75);
    const pos=new Vector3(head.x-d*Math.sin(angle),head.y+.27,head.z+d*Math.cos(angle));
    const hit=ray(head,pos,.16);
    if(hit<1)pos.lerp(head,1-hit+.055/head.distanceTo(pos));
    const wish=pos.clone();
    q.update(head,pos,1/60,true,aim(angle));
    assert.equal(ray(head,pos,.16),1);
    if(old)assert.ok(pos.distanceTo(old)<.2);
    old=pos;
    if(i===540)assert.deepEqual(pos,wish);
  }
});

test('the olive avoidance budget does not consume a fast rider orbit',()=>{
  const guard=setup();
  let peak=0,initial=0;
  for(let i=-45;i<=210;i++){
    const a=yaw+Math.min(90,Math.max(i,0))*Math.PI/45;
    const eye=new Vector3(-Math.sin(a)*Math.cos(.2),Math.sin(.2),Math.cos(a)*Math.cos(.2)).multiplyScalar(5.06).add(head);
    const hit=ray(head,eye,.16),target=aim(a);
    if(hit<1)eye.lerp(head,1-hit+.055/5.06);
    guard.update(head,eye,1/60,true,target);
    const delta=Math.atan2(target.x-eye.x,eye.z-target.z)-a;
    const error=Math.abs(Math.atan2(Math.sin(delta),Math.cos(delta)));
    peak=Math.max(peak,error);
    assert.equal(ray(head,eye,.012),1);
    if(i===0)initial=delta;
    if(i===210)assert.ok(Math.abs(delta+2*Math.PI-initial)<.001,'same lateral clearance after a full turn');
  }
  assert.ok(peak<.53,'tree correction accumulated more than 30 degrees of camera lag');
});

test('a tall rider orbit eases around the corner opposite the market olive',()=>{
  for(const [position,start,hz,rate] of [[head,yaw,30,-120],[head,yaw,60,-120],[new Vector3(-13.4,8.56333338,45),.82,60,240]] as const){
    const guard=setup(),end=hz*360/Math.abs(rate);
    const previous=position.clone();
    for(let i=-22;i<=end+30;i++){
      const a=start+Math.min(end,Math.max(0,i))*Math.PI/180*rate/hz;
      const eye=new Vector3(-Math.sin(a)*Math.cos(.2),Math.sin(.2),Math.cos(a)*Math.cos(.2)).multiplyScalar(5.86).add(position);
      const hit=ray(position,eye,.16);
      if(hit<1)eye.lerp(position,1-hit+.055/5.86);
      const target=aim(a).sub(head).add(position);
      guard.update(position,eye,1/hz,true,target);
      assert.equal(ray(previous,eye,.015),1,'no crossing through a corner');
      previous.copy(eye);
    }
  }
});
