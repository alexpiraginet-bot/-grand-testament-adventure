import {test} from 'node:test';
import assert from 'node:assert/strict';
import {animalPin,doorPin,floorAt,nearestByKind,selectGround,stationPin} from '../src/cartography.ts';
import {contours} from '../src/cartography-terrain.ts';
import {mapScaleBar,mapTargetAt,projectMap,zoomMap,type MapView} from '../src/worldmap.ts';
import {localPoint,planDwelling} from '../src/dwelling-plan.ts';
import {Terrain,type WorldMeta} from '../src/terrain.ts';
import type {Station} from '../src/market-layout.ts';

const plane=(cm:number[])=>new Terrain({n:2,size:12,step:12} as WorldMeta,Int16Array.from(cm));
const close=(a:number,b:number)=>assert.ok(Math.abs(a-b)<1e-8,`${a} != ${b}`);

test('village scale resolves a 12 m plan, with the same metre and pinch anchor on phone and desktop',()=>{
  for(const [width,height] of [[390,381],[580,230],[900,610]]){
    const view:MapView={width,height,size:3072,zoom:26,center:{x:-23,z:64},village:true};
    const anchor={x:width*.34,y:height*.74},initial=projectMap(view).world(anchor);
    const plan=zoomMap(view,900,anchor),p=projectMap(plan),at=p.world(anchor);
    close(at.x,initial.x);close(at.z,initial.z);
    close(p.pixelsPerMetre*12,Math.min(width,height)-48);
    assert.equal(plan.zoom,256);
    const bar=mapScaleBar(p.pixelsPerMetre,87);
    close(bar.pixels,bar.metres*p.pixelsPerMetre);
    assert.ok(bar.pixels<=87&&bar.metres<12);
    assert.equal(zoomMap({...view,village:false},900,anchor).zoom,8);
  }
});

test('shorelines and saddle contours interpolate the actual terrain samples',()=>{
  const lines=(cm:number[])=>{
    const result:number[][]=[];
    contours(plane(cm),[0],(...args)=>result.push(args));
    return result;
  };
  assert.deepEqual(lines([-100,200,-100,200]),[[0,-2,-6,-2,6]]);
  assert.deepEqual(lines([500,500,500,500]),[]);
  assert.deepEqual(lines([-100,100,100,-100]),[[0,0,-6,-6,0],[0,6,0,0,6]]);
  const low=lines([-200,100,100,-200]);
  assert.equal(low.length,2);
  assert.ok(low.flat().every(Number.isFinite));
  assert.deepEqual(low[0],[0,2,-6,6,-2]);
});

test('a rotated footprint maps to the outside entrance and a counter maps to its walkable approach',()=>{
  const home=planDwelling(plane([130,130,130,130]),{x:0,z:0,w:6,d:6,rot:.87,h:3,variant:0,y:1.5,foundation:.3},4);
  const station:Station={id:1,x:10,y:0,z:1,rot:0,name:'Poço',district:'Praça',merchant:null,
    canopy:false,kind:'well',colliders:[{x:10,z:1,hx:.82,hz:.82,rot:0}],approach:{x:10,z:2.54}};
  const env={inside:(x:number,z:number)=>Math.max(Math.abs(x),Math.abs(z))<50,blocked:()=>true,
    buildings:[],homes:[home],stations:[station],ppm:6};
  const gate=doorPin(home),q=localPoint(home.plan,gate.x,gate.z);
  close(q.x,home.gate.x);assert.ok(q.z>home.plan.d/2&&q.z<home.plan.d/2+1);
  assert.equal(floorAt(gate,[home]),undefined);
  assert.equal(floorAt(home.plan,[home]),home);
  assert.deepEqual(selectGround(home.plan,env),{pin:gate});
  assert.deepEqual(selectGround(station,env),{pin:stationPin(station)});
  assert.deepEqual(stationPin(station,true),{...station.approach,label:'Entrega · Poço'});
  assert.ok('reason' in selectGround(home.plan,{...env,ppm:.4}));
  for(const p of [{x:999,z:0},{x:NaN,z:0},{x:15,z:15}])assert.ok('reason' in selectGround(p,env));
  assert.deepEqual(selectGround({x:24,z:6},{...env,blocked:()=>false}),{pin:{x:24,z:6,label:'Meu destino'}});
});

test('the nearest of each species is stable and taps prefer the nearest, then the topmost, visible icon',()=>{
  const a={x:1,z:2,kind:'donkey',id:'a'} as const,b={x:1,z:1,kind:'chicken',id:'b'} as const;
  const near=nearestByKind([a,b,{...a,id:'a2'},{...b,x:9}],{x:0,z:0});
  assert.deepEqual(near,[b,a]);
  const first={point:{x:30,y:24},pin:animalPin(a),radius:14};
  const second={point:{x:40,y:24},pin:animalPin(b),radius:14};
  assert.equal(mapTargetAt({x:34,y:24},[first,second])?.pin.label,'Jumento');
  assert.equal(mapTargetAt({x:35,y:24},[first,second])?.pin.label,'Galinha');
  assert.equal(mapTargetAt({x:56,y:24},[first,second]),null);
});
