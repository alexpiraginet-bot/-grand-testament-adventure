// Offline authoring for the playable regional road network. Run with Node 24.
// No resampling or search runs when the game starts. These are game trails,
// not a reconstruction of ancient Roman roads.
import {readFileSync,writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {terrain,homes,stations,boxes} from './quarter/fixture.ts';
import {GALILEE,GalileeField} from '../src/galilee-field.ts';
import {GALILEE_SITES} from '../src/galilee-sites.ts';
import {PORT_SITES} from '../src/lake-voyage-ports.ts';
import {buildingPoint,missionRoutes} from '../src/world-layout.ts';
import {STEP_RUN,STEP_WIDTH} from '../src/dwelling-plan.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {townLife} from '../src/town-life-layout.ts';
import {workSites} from '../src/handwork-layout.ts';
import {harborLayout} from '../src/harbor-pier.ts';
import {plantVillage} from '../src/grove-layout.ts';

const source=readFileSync(new URL('../public/'+GALILEE.url,import.meta.url));
if(createHash('sha256').update(source).digest('hex')!==GALILEE.sha256)throw Error('Elevation grid changed');
terrain.extend(new GalileeField(source,terrain));
const height=(x,z)=>terrain.heightAt(x,z);
const floor=(x,z)=>renderedGroundHeight(terrain,x,z);
const position=([x,z])=>({x,z});
const distance=(a,b)=>Math.hypot(b.x-a.x,b.z-a.z);
const mix=(a,b,t)=>({x:a.x+t*(b.x-a.x),z:a.z+t*(b.z-a.z)});
const round=p=>({x:Math.round(p.x*10)/10,z:Math.round(p.z*10)/10});

// Match the production spaces and tree seed without requiring private models.
function initialGrove(){
  const plans=homes.map(h=>h.plan);
  const routes=missionRoutes(terrain);
  const start=position(terrain.meta.points.start),beach=position(terrain.meta.points.beach);
  const life=townLife({terrain,start,beach,routes,plans,boxes,margin:60});
  const keep=[...routes,...life?.keepClear??[]];
  const thresholds=homes.map(h=>{
    const b=h.plan;
    return {...buildingPoint(b,h.gate.x,b.d/2+(STEP_RUN*h.steps.length+.52)/2),rot:b.rot,hx:STEP_WIDTH/2,hz:(STEP_RUN*h.steps.length+.52)/2};
  });
  const physical=[...boxes,...thresholds];
  const physics=new VillagePhysics(terrain,homes,boxes.slice(homes.length));
  const work=workSites({terrain,physics,homes,stations,keep,obstacles:physical});
  const walls=harborLayout(terrain).obstacles;
  const grove=plantVillage(terrain,keep,[...physical,...work.map(t=>t.box),...walls],true);
  return grove;
}
const grove=initialGrove();
const sites=new Map([
  // A single fork on the north approach keeps the original mission streets.
  ['capernaum',{x:-24,z:-456}],
  ...GALILEE_SITES.map(s=>[s.id,s.square]),
  ...PORT_SITES.map(({id,x,z})=>[id,{x,z}]),
  ...Object.entries({
    terrace:[-3696,1272],wells:[-5400,2904],delta:[3240,-1752],
    fork:[5160,-3192],saddle:[-9912,-2088],
    ridge:[-744,-8568],pasture:[5928,-11256],east:[11736,-7416],
    cliffs:[12408,-528],sunrise:[9576,2952],upland:[9576,8592],
    pass:[-7200,-9912],grove:[-10680,-2832],watch:[-13200,1872],
    fields:[-10872,7512],south:[-7728,11184],crest:[-5088,12840]
  }).map(([id,p])=>[id,position(p)]),
]);
const routes=[
  // Town approaches and forks on both shores.
  ['capernaum','chorazin',4.8],['capernaum','terrace',4.8],['terrace','gennesaret',4.5],
  ['capernaum','delta',4.6],['delta','fork',4.6],['fork','bethsaida',4.6],
  ['chorazin','fork',3.8],['chorazin','terrace',3.7],
  ['gennesaret','wells',4.4],['wells','magdala',4.6],['magdala','tiberias',4.8],
  ['wells','port-gennesaret',3.8],['magdala','port-magdala',3.8],
  ['tiberias','port-tiberias',3.6],['delta','port-bethsaida',3.6],
  // Inland loops, passes and the far shore.
  ['chorazin','ridge',3.8],['ridge','pass',3.5],['pass','grove',3.3],
  ['grove','saddle',3.7],['saddle','watch',3.6],['saddle','gennesaret',3.7],['watch','fields',3.5],
  ['fields','magdala',3.4],['fields','south',3.8],['south','crest',3.8],
  ['crest','tiberias',3.4],['ridge','pasture',3.5],['pasture','bethsaida',3.6],
  ['pasture','east',3.5],['east','cliffs',3.4],['cliffs','sunrise',3.6],
  ['sunrise','upland',3.3],['bethsaida','sunrise',3.7],
];

// Directional A* over 6/12 m samples. Longer diagonal moves break the
// octilinear grid, and a grade cost follows valleys and traverses steep faces.
const moves=[];
for(let a=-2;a<=2;a++)for(let b=-2;b<=2;b++){
  if(Math.max(Math.abs(a),Math.abs(b))>1&&(a*b===0||Math.abs(a*b)===4))continue;
  if(!a&&!b)continue;
  moves.push({a,b,length:Math.hypot(a,b)});
}

class MinQueue{
  data=[];
  put(k,score){
    const a=this.data;let i=a.length;
    while(i>0){
      const p=(i-1)>>1;
      if(score>=a[p].score)break;
      a[i]=a[p];i=p;
    }
    a[i]={k,score};
  }
  pop(){
    const a=this.data,first=a[0],last=a.pop();
    if(a.length){
      let i=0;
      while(2*i+1<a.length){
        let j=2*i+1;
        if(j+1<a.length&&a[j+1].score<a[j].score)j++;
        if(last.score<=a[j].score)break;
        a[i]=a[j];i=j;
      }
      a[i]=last;
    }
    return first.k;
  }
}

function dry(x,z,width){
  if(!terrain.inside(x,z,95)||height(x,z)<.18)return false;
  if(Math.max(Math.abs(x),Math.abs(z))<terrain.size/2+25){
    if(Math.hypot(x,z)<350||grove.treeBlocked(x,z,width*.5+.55))return false;
  }
  return true;
}

function crossesGrove(x,z,w,q,width){
  if(Math.max(Math.abs(x),Math.abs(z))>1600)return false;
  const n=Math.ceil(Math.hypot(w-x,q-z)/2);
  for(let i=0;i<=n;i++){
    if(grove.treeBlocked(x+(w-x)*i/n,z+(q-z)*i/n,width*.5+2.25))return true;
  }
  return false;
}
function route(start,end,width,cliffs){
  const length=distance(start,end),step=length<1300?6:12;
  const halo=Math.max(480,Math.min(2500,length*.42));
  const min=(a,b)=>Math.floor((Math.min(a,b)-halo)/step)*step;
  const x0=min(start.x,end.x),z0=min(start.z,end.z);
  const nx=Math.ceil((Math.max(start.x,end.x)+halo-x0)/step)+1;
  const nz=Math.ceil((Math.max(start.z,end.z)+halo-z0)/step)+1;
  const size=nx*nz;
  const val=new Float64Array(size).fill(Infinity);
  const prev=new Int32Array(size).fill(-1);
  const x=k=>x0+k%nx*step,z=k=>z0+Math.floor(k/nx)*step;
  const id=p=>Math.round((p.x-x0)/step)+Math.round((p.z-z0)/step)*nx;
  const startId=id(start),endId=id(end);
  const closed=new Uint8Array(size),heights=new Float32Array(size).fill(NaN);
  const slopes=new Float32Array(size),heap=new MinQueue();
  function read(k){
    if(!Number.isNaN(heights[k]))return heights[k];
    const u=x(k),v=z(k);
    if(!dry(u,v,width))return heights[k]=-Infinity;
    slopes[k]=terrain.slopeAt(u,v);
    return heights[k]=height(u,v);
  }
  val[startId]=0;
  heap.put(startId,0);
  while(heap.data.length){
    const k=heap.pop();
    if(k===endId)break;
    if(closed[k])continue;
    closed[k]=1;
    const u=x(k),v=z(k),h=read(k);
    if(!Number.isFinite(h))continue;
    const left=k%nx,row=Math.floor(k/nx);
    for(const {a,b,length} of moves){
      if(left+a<0||left+a>=nx||row+b<0||row+b>=nz)continue;
      const j=k+a+b*nx,l=length*step;
      if(closed[j]||val[j]<=val[k]+l)continue;
      const w=x(j),q=z(j),y=read(j);
      if(!Number.isFinite(y)||Math.abs((y-h)/l)>.245)continue;
      const middle=height((u+w)/2,(v+q)/2);
      if(middle<.18)continue;
      const grade=2*Math.max(Math.abs(middle-h),Math.abs(y-middle))/l;
      if(grade>.22||crossesGrove(u,v,w,q,width))continue;
      const slope=Math.max(slopes[k],slopes[j]);
      if(slope>(cliffs?.43:.51))continue;
      if(slope>.2){
        const low=floor(u+.25*(w-u),v+.25*(q-v)),high=floor(u+.75*(w-u),v+.75*(q-v));
        const half=floor((u+w)/2,(v+q)/2);
        if(4*Math.max(Math.abs(low-h),Math.abs(half-low),Math.abs(high-half),Math.abs(y-high))/l>(cliffs?.215:.245))continue;
      }
      const steep=Math.max(0,grade-.15),crossfall=Math.max(0,slope-.24);
      const factor=1+grade*grade*20+steep*steep*125+slope*slope*5+crossfall*crossfall*92+Math.max(0,.95-middle)*1.5;
      let total=val[k]+l*factor;
      if(cliffs&&prev[k]!==-1){
        // Prefer broad switchbacks beside the eastern ravines to clipped
        // hairpins. This heuristic affects only the offline choice of trail.
        const px=u-x(prev[k]),pz=v-z(prev[k]);
        const turn=1-(px*a+pz*b)/(Math.hypot(px,pz)*length);
        total+=turn*12+turn*turn*16;
      }
      if(total>=val[j])continue;
      prev[j]=k;val[j]=total;
      heap.put(j,total+Math.hypot(end.x-w,end.z-q));
    }
  }
  if(!Number.isFinite(val[endId]))throw Error('No route from '+JSON.stringify(start)+' to '+JSON.stringify(end));
  const list=[end];
  for(let k=prev[endId];k!==startId;k=prev[k])list.push({x:x(k),z:z(k)});
  list.push(start);
  return list.reverse();
}


// Corner cutting avoids abrupt lattice turns. Remove collinear vertices after
// rounding so handoff points at plazas and port landings remain exact.
function smooth(list){
  for(let iter=0;iter<2;iter++){
    const out=[list[0]];
    for(let n=1;n<list.length;n++){
      const a=list[n-1],b=list[n];
      if(n>1)out.push(mix(a,b,.25));
      if(n<list.length-1)out.push(mix(a,b,.75));
    }
    out.push(list.at(-1));
    list=out;
  }
  const result=[];
  function simplify(i,j){
    const a=list[i],b=list[j],length=distance(a,b),dx=(b.x-a.x)/length,dz=(b.z-a.z)/length;
    let error=.85,index=-1;
    for(let n=i+1;n<j;n++){
      const dev=Math.abs(dx*(list[n].z-a.z)-dz*(list[n].x-a.x));
      if(dev>error){error=dev;index=n;}
    }
    if(index===-1&&j>i+1&&length>110)index=Math.floor((i+j)/2);
    if(index<0){result.push(round(a));return;}
    simplify(i,index);simplify(index,j);
  }
  simplify(0,list.length-1);
  result.push(list.at(-1));
  return result;
}

// The visible 12 m lattice is split along x + z = constant. A straight
// line on one triangle has a constant gradient. Testing its intersections
// with each edge catches short steep stretches missed by the route grid.
function steepest(a,b){
  const length=distance(a,b),cuts=[0,1];
  function axis(x,y){
    const low=Math.min(x,y),high=Math.max(x,y);
    for(let c=(Math.floor(low/12)+1)*12;c<high;c+=12)cuts.push((c-x)/(y-x));
  }
  axis(a.x,b.x);axis(a.z,b.z);axis(a.x+a.z,b.x+b.z);
  cuts.sort((x,y)=>x-y);
  let peak=0,last=0,h=floor(a.x,a.z);
  for(const t of cuts){
    const d=(t-last)*length;
    if(d<.0001)continue;
    const p=mix(a,b,t),y=floor(p.x,p.z);
    peak=Math.max(peak,Math.abs(h-y)/d);
    h=y;last=t;
  }
  return peak;
}

// A rounded corner on a ridge can clip a different triangle than the A*
// path. Shift only those bends, keeping all approaches to plazas intact.
function contour(points,width){
  const protectedPoints=[...GALILEE_SITES.map(s=>s.square),...PORT_SITES];
  const safe=p=>!protectedPoints.some(t=>distance(t,p)<510)&&Math.max(Math.abs(p.x),Math.abs(p.z))>1600;
  const bend=(v,w,q)=>((v.x-w.x)*(q.x-w.x)+(v.z-w.z)*(q.z-w.z))/(distance(v,w)*distance(q,w));
  for(let pass=0;pass<3;pass++)for(let i=1;i<points.length-1;i++){
    const a=points[i-1],b=points[i],c=points[i+1];
    if(!safe(b))continue;
    const previous=Math.max(steepest(a,b),steepest(b,c));
    if(previous<=.24)continue;
    const length=distance(a,b)+distance(b,c);
    function score(p,grade){
      const l=distance(a,p),r=distance(p,c);
      const turn=Math.max(bend(a,p,c),i>1?bend(points[i-2],a,p):-1,i+2<points.length?bend(p,c,points[i+2]):-1);
      if(turn>.09)return Infinity;
      return grade+Math.max(0,turn+.56)*.035+Math.max(0,l+r-length)*.005+distance(p,b)*.002;
    }
    let best=score(b,previous);
    for(const radius of [.6,1.5,3,6,10,15]){
      for(let k=0;k<12;k++){
        const theta=k*Math.PI/6;
        const p=round({x:b.x+radius*Math.cos(theta),z:b.z+radius*Math.sin(theta)});
        if(Math.min(distance(a,p),distance(p,c))<2||!dry(p.x,p.z,width)||floor(p.x,p.z)<.45)continue;
        const grade=Math.max(steepest(a,p),steepest(p,c));
        const cost=score(p,grade);
        if(grade<previous&&cost<best){points[i]=p;best=cost;}
      }
    }
  }
  // At the apex of a hairpin no single vertex may be free to move. Search
  // the two turns together, retaining the width of the switchback.
  for(let i=2;i+3<points.length;i++){
    const [a,b,c,d]=points.slice(i-1,i+3);
    if(!safe(b)||!safe(c)||steepest(b,c)<=.30)continue;
    let best=Infinity;
    for(let x=-9;x<=9;x++)for(let z=-9;z<=9;z++){
      const p=round({x:b.x+x,z:b.z+z}),entry=steepest(a,p);
      if(entry>.24||floor(p.x,p.z)<1||distance(a,p)<width)continue;
      for(let u=-9;u<=9;u++)for(let v=-9;v<=9;v++){
        const q=round({x:c.x+u,z:c.z+v});
        if(distance(p,q)<width||distance(q,d)<width||floor(q.x,q.z)<1)continue;
        const turn=Math.max(bend(points[i-2],a,p),bend(a,p,q),bend(p,q,d),bend(q,d,points[i+3]));
        if(turn>.12)continue;
        const grade=Math.max(steepest(p,q),steepest(q,d),entry);
        const cost=grade+Math.max(0,turn+.4)*.05+Math.hypot(x,z,u,v)*.002;
        if(grade<.30&&cost<best){best=cost;points[i]=p;points[i+1]=q;}
      }
    }
  }
  return points;
}

function inspect(points,width){
  let length=0,average=0,peak=0,minimum=Infinity,blocked=0,position,first;
  for(let i=1;i<points.length;i++){
    const a=points[i-1],b=points[i],len=distance(a,b),steps=Math.ceil(len);
    let h=floor(a.x,a.z);length+=len;
    const x=-width*.5*(b.z-a.z)/len,z=width*.5*(b.x-a.x)/len;
    for(let j=0;j<=steps;j++){
      const p=mix(a,b,j/steps);
      if(!dry(p.x,p.z,width)){
        blocked++;first??=round(p);
      }
      const y=floor(p.x,p.z);
      minimum=Math.min(minimum,y,floor(p.x-x,p.z-z),floor(p.x+x,p.z+z));
      const grade=Math.abs(h-y)/(len/steps);
      average+=Math.abs(h-y);
      if(grade>peak){peak=grade;position=round(p);}
      h=y;
    }
  }
  return {n:points.length,length:Math.round(length),average:+(average/length).toFixed(3),
    peak:+peak.toFixed(3),position,minimum:+minimum.toFixed(3),blocked,first};
}

const graph=[];
console.log('Tree count',grove.treeSpots.length);
for(const [from,to,width] of routes){
  const id=from+'--'+to;
  const a=sites.get(from),b=sites.get(to);
  const raw=route(a,b,width,to==='cliffs');
  // The northern quay route leaves the square to the east of the road to
  // Magdala. Their first bends should not recross inside Tiberias.
  if(to==='port-tiberias')raw.splice(1,2,{x:-2670,z:11942});
  const points=contour(smooth(raw),width);
  const check=inspect(points,width);
  console.log(id,JSON.stringify(check));
  if(check.blocked||check.minimum<=0||points.some((p,i)=>i&&steepest(points[i-1],p)>.30))
    throw Error('Check road alignment: '+id);
  graph.push({id,from,to,width,points:points.map(p=>[p.x,p.z])});
}
const output=new URL('../src/data/galilee-roads-r17.json',import.meta.url);
const data='{\n  "fieldSha256": "'+GALILEE.sha256+'",\n  "trails": [\n    '+graph.map(g=>JSON.stringify(g)).join(',\n    ')+'\n  ]\n}\n';
if(process.argv.includes('--preview')){
  console.log('Preview only');
}else if(process.argv.includes('--check')){
  if(readFileSync(output,'utf8')!==data)throw Error('Road catalogue changed');
}else writeFileSync(output,data);
