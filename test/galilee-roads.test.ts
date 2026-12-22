import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {GALILEE,GalileeField} from '../src/galilee-field.ts';
import {GALILEE_SITES} from '../src/galilee-sites.ts';
import {PORT_SITES} from '../src/lake-voyage-ports.ts';
import {galileeRoads,shortestRoadPath,type GalileeRoad} from '../src/galilee-roads.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';
import type {Vec2} from '../src/missions.ts';

const read=(name:string)=>readFileSync(new URL('../'+name,import.meta.url));
const json=(name:string)=>JSON.parse(read(name).toString());
const local=()=>new Terrain(json('public/world/cafarnaum.json'),decodeHeights(json('public/world/cafarnaum-heights.json')));
const t=local();
t.extend(new GalileeField(read('public/'+GALILEE.url),t));
const roads=galileeRoads(t);
const dist=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const length=(line:Vec2[])=>line.slice(1).reduce((total,p,i)=>total+dist(p,line[i]),0);
const nodes=new Map<string,Vec2>();
for(const road of roads){
  nodes.set(road.from,road.points[0]);
  nodes.set(road.to,road.points.at(-1)!);
}

test('regional trails match the verified terrain, five market squares and four landing points',()=>{
  assert.equal(json('src/data/galilee-roads-r17.json').fieldSha256,GALILEE.sha256);
  assert.deepEqual(galileeRoads(local()),[]);
  assert.equal(roads.length,33);
  assert.equal(new Set(roads.map(r=>r.id)).size,roads.length);
  assert.equal(nodes.size,27);
  for(const site of GALILEE_SITES)assert.deepEqual(nodes.get(site.id),site.square);
  for(const site of PORT_SITES)assert.deepEqual(nodes.get(site.id),{x:site.x,z:site.z});
  assert.deepEqual(nodes.get('capernaum'),{x:-24,z:-456});
  for(const road of roads){
    assert.notEqual(road.from,road.to);
    assert.deepEqual(road.points[0],nodes.get(road.from));
    assert.deepEqual(road.points.at(-1),nodes.get(road.to));
    assert.ok(road.width>=3&&road.width<=5);
  }
});

test('walk the rendered centre line and both edges at metre spacing',()=>{
  const floor=(x:number,z:number)=>renderedGroundHeight(t,x,z);
  let metres=0,lowest=Infinity,peak=0;
  for(const {points,width,id} of roads){
    for(let i=1;i<points.length;i++){
      const a=points[i-1],b=points[i],len=dist(a,b);
      assert.ok(len>0&&len<=120,id);
      const n=Math.ceil(len),dx=(b.x-a.x)/len,dz=(b.z-a.z)/len;
      let last=floor(a.x,a.z);
      for(let k=0;k<=n;k++){
        const x=a.x+dx*len*k/n,z=a.z+dz*len*k/n;
        assert.ok(t.inside(x,z,90)&&Math.hypot(x,z)>=350,id);
        const y=floor(x,z),sx=-dz*width/2,sz=dx*width/2;
        lowest=Math.min(lowest,y,floor(x+sx,z+sz),floor(x-sx,z-sz));
        peak=Math.max(peak,Math.abs(y-last)*n/len);
        last=y;
      }
      metres+=len;
    }
  }
  assert.ok(lowest>0);
  assert.ok(peak<=.30);
  assert.ok(metres>160000&&metres<164000);
});

test('shortest road paths match independent all-pairs distances through every junction',()=>{
  const ids=Array.from(nodes.keys());
  const cost=ids.map((_,i)=>ids.map((_,j)=>i===j?0:Infinity));
  for(const {from,to,points} of roads){
    const i=ids.indexOf(from),j=ids.indexOf(to);
    cost[j][i]=cost[i][j]=Math.min(cost[i][j],length(points));
  }
  for(let k=0;k<ids.length;k++)for(let i=0;i<ids.length;i++)for(let j=0;j<ids.length;j++)
    cost[i][j]=Math.min(cost[i][j],cost[i][k]+cost[k][j]);
  for(let i=0;i<ids.length;i++)for(let j=0;j<ids.length;j++){
    const a=nodes.get(ids[i])!,b=nodes.get(ids[j])!,path=shortestRoadPath(roads,a,b);
    assert.deepEqual(path[0],a);assert.deepEqual(path.at(-1),b);
    assert.ok(Math.abs(length(path)-cost[i][j])<1e-5,ids[i]+' → '+ids[j]);
  }
});

test('use partial segments in either direction and leave a disconnected or remote pin on its bearing',()=>{
  const A={x:0,z:0},B={x:100,z:0},C={x:100,z:100},D={x:50,z:120},E={x:0,z:120};
  const line:GalileeRoad={id:'ac',from:'a',to:'c',width:4,points:[A,B,C]};
  const other:GalileeRoad={id:'ed',from:'e',to:'d',width:4,points:[E,D]};
  const roads=[line,other];
  const from={x:32,z:1},to={x:101,z:50};
  const expected=[from,{x:32,z:0},B,{x:100,z:50},to];
  assert.deepEqual(shortestRoadPath(roads,from,to),expected);
  assert.deepEqual(shortestRoadPath(roads,to,from),expected.slice().reverse());
  assert.deepEqual(shortestRoadPath(roads,A,D),[A,D]);
  const remote={x:-2000,z:800};
  assert.deepEqual(shortestRoadPath(roads,A,remote),[A,remote]);
  assert.deepEqual(shortestRoadPath([],A,C),[A,C]);
  assert.deepEqual(line.points,[A,B,C]);
});

test('two roads can meet at a junction without crossing between junctions',()=>{
  const pieces=roads.flatMap(({id,points})=>points.slice(1).map((b,i)=>{
    const a=points[i];
    return {a,b,id,left:Math.min(a.x,b.x),right:Math.max(a.x,b.x)};
  })).sort((a,b)=>a.left-b.left);
  const side=(a:Vec2,b:Vec2,c:Vec2)=>(b.x-a.x)*(c.z-a.z)-(b.z-a.z)*(c.x-a.x);
  for(let i=0;i<pieces.length;i++){
    const u=pieces[i];
    for(let j=i+1;j<pieces.length&&pieces[j].left<=u.right;j++){
      const v=pieces[j];
      if(side(u.a,u.b,v.a)*side(u.a,u.b,v.b)>=0)continue;
      assert.ok(side(v.a,v.b,u.a)*side(v.a,v.b,u.b)>=0,u.id+' intersects '+v.id);
    }
  }
});
