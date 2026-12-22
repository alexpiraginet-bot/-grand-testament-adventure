import {test} from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three/webgpu';
import {Terrain,type WorldMeta} from '../src/terrain.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {candidates,headingTo} from '../src/interactions.ts';
import {worktop} from '../src/handwork-layout.ts';
import {TYPES,Workshop,type Walker} from '../src/handwork-physics.ts';
import {fractureKit,MAX_PARTS} from '../src/handwork-clay.ts';
import {MAX_BREAKS} from '../src/handwork-fracture.ts';
import {brokenPottery} from '../src/handwork-debris.ts';
import type {Obstacle} from '../src/world-layout.ts';

const tables=[worktop(0,0,0,1.017,0),worktop(1,4,0,1.017,-.37)];
function shop(extra:Obstacle[]=[]){
  const t=new Terrain({n:33,size:320,step:10} as WorldMeta,new Int16Array(33*33).fill(100));
  return new Workshop(new VillagePhysics(t,[],extra),tables);
}
function take(w:Workshop,id:number){
  const item=w.items[id],pos=tables[item.table].approach;
  assert.ok(w.use('work:take-'+id,{pos,heading:headingTo(pos,item)}).ok);
}
const p:Walker={pos:{x:0,z:4},heading:Math.PI};
function throwItem(id=0,w=shop(),x=0){
  take(w,id);
  assert.ok(w.use('work:toss',{...p,pos:{x,z:4}}).ok);
  return w;
}
function advance(w:Workshop,ticks:number,rate=1){
  for(let i=0;i<ticks;i+=rate)w.step(.01*Math.min(rate,ticks-i),p.pos);
}
function debris(w:Workshop){
  return w.debris.breaks.flatMap(b=>b.parts.map(({shape,...f})=>f));
}

test('a toss is chosen explicitly and makes a ballistic arc, a normal release survives',()=>{
  for(const id of [0,1,2,3]){
    const gentle=shop();
    take(gentle,id);
    const options=candidates(gentle.targets(p),{...p,height:1},{deepWater:()=>false,clearLine:()=>true});
    assert.deepEqual(options.map(n=>n.id),['work:down','work:loose','work:toss']);
    const ceramic=id===0||id===2;
    assert.equal(options[2].label.includes('frágil'),ceramic);
    assert.ok(gentle.use('work:loose',p).ok);advance(gentle,350,20);
    assert.equal(gentle.items[id].mode,'rest');
    assert.equal(gentle.lastImpact?.broken,false);
    const w=throwItem(id),v=w.items[id],y=v.y,vy=v.vy;
    const hits:string[]=[];
    w.onImpact=hit=>hits.push(hit.kind);
    advance(w,31,12);
    assert.equal(hits.length,0);
    assert.ok(v.y>y+.41);
    assert.ok(Math.abs(v.vy-(vy-.31*9.81))<1e-6);
    advance(w,480,10);
    assert.deepEqual(hits,[v.kind]);
    const hit=w.lastImpact!;
    assert.ok(hit.speed>5&&hit.z>6.25);
    assert.equal(hit.energy,.5*TYPES[v.kind].mass*hit.speed**2);
    assert.equal(hit.broken,ceramic);
    assert.equal(w.broken.length,Number(ceramic));
    assert.equal(v.mode,ceramic?'broken':'rest');
    assert.equal(w.active,0);
    assert.equal(debris(w).length,ceramic?fractureKit(id===0?'jar':'bowl').length:0);
  }
});

test('the same fragments hit a thin wall and settle at 100 Hz or in 160 ms batches',()=>{
  const wall={x:0,z:6.65,rot:0,hx:4,hz:.012,bottom:0,top:2};
  for(const id of [0,2]){
    const a=throwItem(id,shop([wall])),b=throwItem(id,shop([wall]));
    for(const dt of [96,24,150]){
      advance(a,dt);advance(b,dt,16);
      assert.deepEqual(debris(a),debris(b));
      assert.deepEqual(a.broken,b.broken);
      assert.ok(shop([wall]).restore(b.encode(),false));
      for(const f of a.debris.breaks[0].parts){
        assert.ok(f.z+f.shape.radius<=wall.z-wall.hz+.00001);
        assert.ok(f.y>=f.floor);
      }
    }
    const parts=debris(a);
    assert.ok(parts.every(f=>f.sleep&&Math.hypot(f.vx,f.vy,f.vz)===0));
    assert.ok(parts.some(f=>Math.abs(f.x)>.21));
  }
});

test('recovery is timed, can be expedited by cleanup, and never takes an occupied slot',()=>{
  const w=throwItem();
  advance(w,93);
  const b=w.debris.breaks[0];
  const close={pos:{x:b.x,z:b.z-.5},heading:Math.PI};
  assert.equal(w.use('work:sweep-0',close).ok,false);
  advance(w,170);
  assert.equal(w.use('work:sweep-0',p).ok,false);
  assert.equal(w.use('work:take-0',close).ok,false);
  const auto=shop();
  assert.ok(auto.restore(w.encode(),false));
  assert.deepEqual(auto.broken,w.broken);
  assert.equal(w.use('work:sweep-0',close).ok,true);
  assert.equal(w.use('work:sweep-0',close).ok,false);
  assert.equal(w.debris.breaks.length,0);
  for(const id of [2,3]){
    take(w,id);
    assert.ok(w.use('work:table-0',{pos:tables[0].approach,heading:0}).ok);
  }
  advance(w,199,11);
  assert.equal(w.items[0].mode,'broken');
  advance(w,1);
  assert.equal(w.items[0].mode,'rest');
  assert.equal(w.items[0].table,1);
  assert.equal(w.broken.length,0);
  assert.ok(shop().restore(w.encode(),false));
  advance(auto,2500,25);
  assert.equal(auto.items[0].mode,'rest');
  assert.deepEqual([auto.items[0].table,auto.items[0].slot],[0,0]);
  assert.equal(auto.broken.length,0);
});

test('pending replacements are bounded and checked before touching live objects',()=>{
  const w=throwItem(2);
  advance(w,120,6);
  const before=w.encode();
  for(const row of [[0,'r',-1],[1,'r',50],[3,'r',100],[0,'r',9999999],[0,'r',.5],[2,'r',5,5],[2,'r',null]]){
    assert.equal(w.restore(JSON.stringify({version:1,count:4,changes:[row]}),false),false);
    assert.equal(w.encode(),before);
    assert.equal(w.broken.length,1);
    assert.ok(w.debris.breaks.length);
  }
  advance(w,1500,30);
  assert.equal(w.debris.breaks.length,0);
  assert.equal(w.broken.length,1);
  advance(w,1300,30);
  assert.equal(w.broken.length,0);
});

test('curved glazed shards have real thickness, finite normals, one draw and no static re-uploads',()=>{
  const w=throwItem(0);
  advance(w,220,10);throwItem(2,w,2);advance(w,225,9);
  const {mesh,draw}=brokenPottery(new THREE.MeshStandardMaterial(),[0xffefc3],true);
  assert.equal(w.debris.breaks.length,MAX_BREAKS);
  let shadows=0;
  const update=()=>draw(w.debris.breaks,p.pos,64,()=>{shadows++;});
  update();
  assert.ok(mesh.visible&&!mesh.castShadow);
  assert.equal(fractureKit('jar').length,32);
  assert.equal(fractureKit('bowl').length,21);
  assert.equal(MAX_PARTS,32);
  const count=mesh.geometry.drawRange.count;
  assert.ok(count<6000&&count>2000);
  assert.equal(shadows,debris(w).length);
  const n=mesh.geometry.getAttribute('normal');
  const pos=mesh.geometry.getAttribute('position') as THREE.BufferAttribute;
  let min=Infinity,max=-Infinity;
  for(let i=0;i<count;i++){
    min=Math.min(min,pos.getY(i));max=Math.max(max,pos.getY(i));
    assert.ok(Math.abs(1-Math.hypot(n.getX(i),n.getY(i),n.getZ(i)))<1e-4);
    assert.ok(Number.isFinite(pos.getX(i)+pos.getY(i)+pos.getZ(i)));
  }
  assert.ok(min>=1-1e-6&&min<=1.001&&max>1.014);
  const before=pos.version;
  update();assert.equal(pos.version,before);
  advance(w,1600,25);
  update();assert.equal(mesh.visible,false);
  mesh.geometry.dispose();
});

test('a queued release respects a pedestrian and late arrivals get no impulse',()=>{
  const w=shop();take(w,0);
  let z=9;
  w.setBystander((x,y,r)=>x*x+(z-y)**2<(.3+r)**2);
  assert.ok(w.targets(p).some(t=>t.id==='work:toss'));
  z=6.52;
  assert.equal(w.targets(p).some(t=>t.id==='work:toss'),false);
  assert.equal(w.use('work:toss',p).ok,false);
  assert.equal(w.use('work:wait',p).ok,false);
  assert.equal(w.held?.id,0);
  z=4.72;assert.equal(w.landing(p),null);
  z=9;assert.ok(w.use('work:toss',p).ok);
  advance(w,10);
  z=6.13;
  advance(w,200,15);
  assert.ok(w.lastImpact!.z<z-.6);
});

test('a free arc clears a low object, a descending contact moves it and mid-flight saves resume safely',()=>{
  for(const z of [5.26,6.85]){
    const w=shop();
    assert.ok(w.restore(JSON.stringify({version:1,count:4,changes:[[3,'g',0,z,0,0,0]]}),false));
    const id=z<6?0:1;
    throwItem(id,w);
    const v=w.items[id],other=w.items[3];
    let crossed=false;
    for(let i=0;i<145;i++){
      advance(w,1);
      const d=Math.hypot(v.x-other.x,v.z-other.z);
      if(v.mode==='moving'&&d<TYPES[v.kind].radius+TYPES.yarn.radius){
        assert.ok(v.y>=other.y+TYPES.yarn.height-.001);
        crossed=true;
      }
      const load=shop();
      assert.ok(load.restore(w.encode(),false));
      assert.equal(load.items.length,4);
    }
    assert.ok(crossed);
    advance(w,700,14);
    if(id===0)assert.equal(other.z,z);
    else assert.ok(other.z>z+.4);
    assert.equal(w.active,0);
  }
});

test('contact with an angled wall redirects the horizontal velocity along it',()=>{
  const wall={x:0,z:5.95,hx:3,hz:.015,rot:Math.PI/4};
  const w=throwItem(3,shop([wall]));
  const v=w.items[3];
  for(let i=0;i<650;i++){
    advance(w,1);
    assert.ok((v.x+v.z-wall.z)/Math.SQRT2<=-wall.hz-TYPES.yarn.radius+.00001);
  }
  assert.ok(v.x<-.5&&v.z>wall.z+.1);
  assert.equal(w.active,0);
});

test('side-by-side demo uses the same starting jar, with measured vertical energies on level ground',()=>{
  const a=shop(),b=shop();
  take(a,0);take(b,0);
  assert.ok(a.use('work:loose',p).ok);
  assert.ok(b.use('work:toss',p).ok);
  const {x,y,z}=a.items[0];
  assert.equal(b.items[0].x,x);
  assert.equal(b.items[0].y,y);
  assert.equal(b.items[0].z,z);
  function contact(w:Workshop){
    for(let tick=1;tick<=130;tick++){
      w.step(.01,p.pos);
      if(w.lastImpact){
        const hit=w.lastImpact;
        return [tick,hit.speed.toFixed(2),hit.energy.toFixed(2),hit.broken];
      }
    }
    return null;
  }
  assert.deepEqual(contact(a),[42,'4.24','24.27',false]);
  assert.deepEqual(contact(b),[85,'5.20','36.45',true]);
});

test('the same release survives a rising street and fractures downhill',()=>{
  const drop=(grade:number)=>{
    const w=shop();
    take(w,0);
    const t=w.physics.terrain;
    for(let j=0;j<t.n;j++)for(let i=0;i<t.n;i++){
      t.h[j*t.n+i]=1+grade*(j*t.step-t.size/2-p.pos.z);
    }
    assert.ok(w.use('work:toss',p).ok);
    const vy=w.items[0].vy;
    advance(w,170,10);
    return {vy,event:w.lastImpact!};
  };
  const up=drop(.09),down=drop(-.09);
  assert.equal(up.vy,down.vy);
  assert.ok(up.event.y>down.event.y);
  assert.ok(up.event.energy<32.2&&down.event.energy>32.2);
  assert.equal(up.event.broken,false);
  assert.equal(down.event.broken,true);
});

test('the optional 200 Hz solver exchanges momentum without changing the throw, fracture or recovery',()=>{
  for(const id of [0,2]){
    const a=throwItem(id),b=throwItem(id),base=throwItem(id);
    a.debris.advanced=b.debris.advanced=true;
    assert.equal(base.debris.hz,100);assert.equal(a.debris.hz,200);
    advance(a,140);advance(b,140,11);advance(base,140,2);
    assert.deepEqual(a.lastImpact,base.lastImpact);
    assert.deepEqual(a.lastImpact,b.lastImpact);
    assert.deepEqual(a.broken,base.broken);
    assert.equal(b.debris.contacts,a.debris.contacts);
    assert.deepEqual(debris(a),debris(b));
    assert.notDeepEqual(debris(a),debris(base));
    assert.ok(a.debris.contacts>0&&base.debris.contacts===0);
    assert.ok(debris(b).every(f=>f.y>=f.floor&&Number.isFinite(f.y+f.vx+f.vy+f.vz+f.tilt+f.spin)));
    advance(a,175,6);advance(b,175,12);
    assert.ok(debris(a).every(f=>f.sleep));
    assert.deepEqual(debris(a),debris(b));
    assert.equal(debris(a).length,fractureKit(id===0?'jar':'bowl').length);
    assert.ok(a.debris.breaks[0].rest);
    const pile=a.debris.breaks[0];
    assert.ok(a.use('work:sweep-'+id,{pos:{x:pile.x,z:pile.z+.42},heading:0}).ok);
    advance(a,220,4);
    assert.equal(a.broken.length,0);
    assert.equal(a.items[id].mode,'rest');
  }
});
