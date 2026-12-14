import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import {test} from 'node:test';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {animatedActor} from '../src/animated-actor.ts';
import {harborLayout} from '../src/harbor-pier.ts';
import {lakeSampler} from '../src/lake-surface.ts';
import {createShoreSkipping} from '../src/shore-skipping.ts';
import {RELEASE_TIME} from '../src/shore-skip-pose.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';

const read=(suffix:string)=>JSON.parse(readFileSync(new URL('../public/world/cafarnaum'+suffix+'.json',import.meta.url),'utf8'));
const terrain=new Terrain(read(''),decodeHeights(read('-heights')));
const harbor=harborLayout(terrain);
const shore={x:35,z:334},pier={x:-3.65,z:360.06},yaw=Math.PI;
const ground=terrain.heightAt(shore.x,shore.z);
type Hooks=Parameters<typeof createShoreSkipping>[3];

function fixture(hooks:Partial<Hooks>={},root=new THREE.Group()){
  const scene=new THREE.Scene();
  const taps:{x:number;z:number;power:number;yaw:number}[]=[],notes:string[]=[];
  const game=createShoreSkipping(scene,root,terrain,{
    clear:(x,z)=>!harbor.blocked(x,z)&&harbor.deckHeight(x,z)===null,
    wave:()=>0,skip:(x,z,power,yaw)=>taps.push({x,z,power,yaw}),say:note=>notes.push(note),
    storage:null,...hooks,
  });
  function play(rate:number,pitch:number){
    assert.equal(game.start(shore,ground,yaw,pitch),true);
    assert.equal(game.start(shore,ground,yaw,pitch),false);
    for(let i=0;i<rate*4&&game.busy;i++)game.update(1/rate,shore,yaw);
    assert.equal(game.busy,false);
    assert.equal(game.diagnostics().stone,null);
    return game.diagnostics();
  }
  return {game,taps,notes,play,scene};
}

test('only a clear lane facing open water is offered from the measured beach or the end of a pier',()=>{
  const {game,scene}=fixture();
  assert.equal(game.canStart(shore,ground,yaw),true);
  assert.equal(game.canStart(pier,harbor.deckHeight(pier.x,pier.z)!,yaw),true);
  assert.equal(game.canStart(shore,ground,0),false);
  assert.equal(game.canStart({x:30,z:334},.055,yaw),false); // rocks
  assert.equal(game.canStart({x:35,z:360},0,yaw),false);
  assert.equal(game.canStart(shore,-.05,yaw),false);
  assert.equal(game.canStart(shore,2,yaw),false);
  assert.equal(game.canStart(shore,ground,NaN),false);
  assert.equal(game.start(shore,ground,yaw,NaN),false);
  assert.equal(scene.children.length,1);
  assert.equal(scene.children[0].visible,false);
  game.dispose();game.dispose();
  assert.equal(scene.children.length,0);
  assert.equal(game.start(shore,ground,yaw,.14),false);
});

test('first contact follows gravity, later arcs shrink and the final splash is not scored as a skip',()=>{
  const surface=.019;
  for(const rate of [15,60,144]){
    const {game,taps,play,notes}=fixture({wave:()=>surface});
    const result=play(rate,.14);
    assert.equal(result.record,5);
    assert.equal(result.last,5);
    assert.equal(result.casts,1);
    assert.equal(result.contacts,6);
    assert.equal(taps.length,6);
    const vy=(.18-.14)*1.45;
    const seconds=(vy+Math.sqrt(vy*vy+2*9.81*(ground+1.06-surface-.014)))/9.81;
    assert.ok(Math.abs(taps[0].z-shore.z-.58-12.95*seconds)<.001);
    let lastGap=Infinity;
    for(const [i,tap] of taps.entries()){
      assert.equal(tap.yaw,yaw);
      assert.ok(terrain.heightAt(tap.x,tap.z)<-.035);
      assert.ok(Math.abs(tap.x-shore.x+.32)<1e-6);
      if(i===0)continue;
      const gap=tap.z-taps[i-1].z;
      assert.ok(gap>0&&gap<lastGap);
      assert.ok(tap.power<taps[i-1].power);
      lastGap=gap;
    }
    assert.match(notes[0],/5 quiques.*recorde pessoal/);
    game.dispose();
  }
});

test('the camera angle changes the result and blocked storage never blocks play',()=>{
  let stored:string|null=null;
  const storage={getItem:()=>stored,setItem:(_key:string,value:string)=>{stored=value;}};
  const a=fixture({storage});
  assert.equal(a.play(60,.14).record,5);
  assert.equal(stored,'5');
  a.game.dispose();
  const b=fixture({storage});
  const result=b.play(60,.72);
  assert.equal(result.last,2);
  assert.equal(result.record,5);
  assert.match(b.notes[0],/Erga/);
  assert.equal(stored,'5');
  b.game.dispose();
  const fail=()=>{throw Error('unavailable');};
  const c=fixture({storage:{getItem:fail,setItem:fail}});
  assert.equal(c.play(30,.35).record,3);
  c.game.dispose();
});

test('cancelling, pausing and a changing lane never produce a false splash or a record',()=>{
  let blocked=true;
  const {game,taps,notes}=fixture({clear:(_x,z)=>!blocked||Math.abs(z-shore.z-4)>.19});
  assert.equal(game.canStart(shore,ground,yaw),false);
  blocked=false;
  for(const cause of ['move','turn','interrupt','release','flight']){
    assert.equal(game.start(shore,ground,yaw,.14),true);
    assert.equal(game.heading,yaw);
    game.update(.24,shore,yaw);
    const before=game.diagnostics();
    game.update(0,shore,yaw);
    assert.deepEqual(game.diagnostics(),before);
    if(cause==='move')game.update(.1,{...shore,x:shore.x+.25},yaw);
    if(cause==='turn')game.update(.1,shore,0);
    if(cause==='interrupt')game.update(.1,shore,yaw,true);
    if(cause==='release'||cause==='flight'){
      blocked=cause==='release';
      game.update(.24,shore,yaw);
      if(!blocked){
        assert.equal(game.diagnostics().phase,'flight');
        blocked=true;
        game.update(.25,shore,yaw);
      }
      blocked=false;
    }
    assert.equal(game.busy,false);
    assert.equal(game.heading,null);
  }
  assert.equal(taps.length,0);
  assert.equal(notes.length,0);
  assert.equal(game.diagnostics().record,0);
  game.dispose();
});

test('after release the player can walk away and look around while the pebble skips on the moving lake',()=>{
  let t=0;
  const wave=lakeSampler(terrain,false);
  const {game,taps}=fixture({wave:(x,z)=>wave(x,z,t)});
  assert.equal(game.start(pier,harbor.deckHeight(pier.x,pier.z)!,yaw,.14),true);
  while(game.busy&&t<4){
    const released=t>RELEASE_TIME;
    t+=1/60;
    game.update(1/60,released?{x:pier.x,z:pier.z-1}:pier,released?0:yaw,released);
    if(released)assert.equal(game.heading,null);
  }
  assert.ok(taps.length>=5);
  assert.equal(game.diagnostics().last,taps.length-1);
  game.dispose();
});

const hero=new URL('../public/models/tripo-r1/heroi-2fe504810710.glb',import.meta.url);
test('the licensed skeleton carries the pebble until release and restores exactly',{skip:!existsSync(hero)},async()=>{
  // Keep the real skeleton and animation clips. Omit textures in memory for Node.
  const bytes=readFileSync(hero),n=bytes.readUInt32LE(12);
  const model=JSON.parse(bytes.toString('utf8',20,20+n));
  delete model.images;delete model.textures;model.materials=[{}];
  for(const mesh of model.meshes)for(const part of mesh.primitives)part.material=0;
  const json=JSON.stringify(model);
  assert.ok(Buffer.byteLength(json)<=n);
  bytes.fill(32,20,20+n);bytes.write(json,20,'utf8');
  const data=bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength) as ArrayBuffer;
  const {scene,animations}=await new GLTFLoader().parseAsync(data,'');
  const actor=animatedActor(scene,animations),root=actor.root;
  root.position.set(shore.x,ground,shore.z);root.rotation.y=-yaw;
  actor.setGround(()=>ground);
  for(let i=0;i<30;i++)actor.update(0,1/60);
  const {game,scene:world}=fixture({},root);
  assert.equal(game.diagnostics().rig,true);
  const joints=(scene.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh).skeleton.bones;
  const reference=joints.map(b=>b.quaternion.clone());
  const hand=root.getObjectByName('mixamorigRightHand')!;
  const wrist=()=>hand.getWorldPosition(new THREE.Vector3());
  const rest=wrist(),stone=world.children[0];
  assert.equal(game.start(shore,ground,yaw,.14),true);
  game.update(.24,shore,yaw);
  assert.ok(rest.distanceTo(wrist())>.25);
  assert.ok(stone.visible&&stone.position.distanceTo(wrist())<.14);
  game.restore();
  for(const [i,joint] of joints.entries())assert.deepEqual(joint.quaternion.toArray(),reference[i].toArray());
  game.update(RELEASE_TIME-.241,shore,yaw);
  const before=stone.position.clone();
  game.update(.002,shore,yaw);
  assert.equal(game.diagnostics().phase,'flight');
  assert.ok(before.distanceTo(stone.position)<.03);
  assert.ok(stone.position.z>shore.z+.4);
  game.dispose();
  for(const [i,joint] of joints.entries())assert.deepEqual(joint.quaternion.toArray(),reference[i].toArray());
});
