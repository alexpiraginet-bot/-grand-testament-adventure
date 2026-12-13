// Playable districts around the regional sites. These are authored streets,
// not an archaeological survey. The terrain, roads and water remain fixed.
import {planDwelling, STEP_RUN, STEP_WIDTH, type Dwelling} from './dwelling-plan.ts';
import {GALILEE_SITES, type GalileeSite} from './galilee-sites.ts';
import {collide} from './market-layout.ts';
import type {Vec2} from './missions.ts';
import type {Terrain} from './terrain.ts';
import {buildingPoint, distanceToSegment, pathIntersects, rng, type Building, type Obstacle, type Segment} from './world-layout.ts';

export type GalileeTown={
  id:GalileeSite['id'];name:string;center:Vec2;
  homes:Dwelling[];boxes:Obstacle[];thresholds:Obstacle[];streets:TownRoad[];
};
export type TownRoad={points:readonly Vec2[];width?:number};

// Each street has two independent rows of frontages. Normal is the angle of
// the right-hand side of the street from south towards east. Offsets in metres
// are relative to the playable square, not to the original geocoding point.
type Ward=[east:number,south:number,normalDegrees:number,streets:number,lots:number,bend:number];
type Plan={seed:number;gap:number;spacing:number;width:number;vacancy:number;wards:Ward[]};
const plans:Record<GalileeSite['id'],Plan>={
  bethsaida:{seed:33097,gap:2.52,spacing:10.77,width:6.29,vacancy:.11,wards:[
    [-12,0,91,3,18,2.4],[-26,-119,65,3,8,3.1],[96,-47,61,4,12,3.3],
    [126,64,104,4,10,-3.9],[-16,121,141,3,10,3.2],
  ]},
  tiberias:{seed:84420,gap:2.73,spacing:10.73,width:7.16,vacancy:.023,wards:[
    [0,-13,79,7,21,.45],[-38,-177,79,8,9,.4],[74,-109,-8,6,7,.65],
    [63,127,85,6,8,-1.4],
  ]},
  chorazin:{seed:44312,gap:2.43,spacing:10.54,width:6.47,vacancy:.083,wards:[
    [0,0,107,4,13,2.5],[80,-28,63,4,13,-3.2],[138,-102,24,3,11,2.4],
    [117,71,126,5,13,-3.4],[-45,-72,33,3,10,2.2],
  ]},
  magdala:{seed:79412,gap:2.42,spacing:10.57,width:6.78,vacancy:.052,wards:[
    [0,-7,9,5,15,.75],[56,74,96,5,6,1.2],[-31,-95,16,3,10,1.6],
    [116,-30,99,4,10,-.65],
  ]},
  gennesaret:{seed:58339,gap:2.68,spacing:11.26,width:6.42,vacancy:.082,wards:[
    [0,0,93,4,11,3.3],[-73,52,69,3,12,-3.2],[-83,147,16,3,9,3.8],
    [72,-65,139,3,11,-2.9],
  ]},
};

function clearways(site:GalileeSite,roads:readonly TownRoad[]){
  const {x,z}=site.square;
  const square=(p:Vec2)=>({ax:p.x,az:p.z,bx:p.x,bz:p.z,r:10});
  const lines:Segment[]=[square(site.square),square(site),{ax:x,az:z,bx:site.x,bz:site.z,r:1.87}];
  for(const {points,width=4} of roads){
    if(!Number.isFinite(width)||width<=0)continue;
    const r=width/2;
    for(let i=1;i<points.length;i++){
      const a=points[i-1],b=points[i];
      if(!Number.isFinite(a.x+a.z+b.x+b.z))continue;
      if(Math.min(a.x,b.x)>x+380+r||Math.max(a.x,b.x)<x-380-r||
         Math.min(a.z,b.z)>z+380+r||Math.max(a.z,b.z)<z-380-r)continue;
      lines.push({ax:a.x,az:a.z,bx:b.x,bz:b.z,r});
    }
  }
  // Reject most route spans before computing the rotated rectangle test.
  // A threshold and wall are both within 8 m of the candidate plot centre.
  return lines.map(s=>{
    const extra=9+1.42*s.r;
    return {s,left:Math.min(s.ax,s.bx)-extra,right:Math.max(s.ax,s.bx)+extra,
      near:Math.min(s.az,s.bz)-extra,far:Math.max(s.az,s.bz)+extra};
  });
}

// Use the same 12 m terrain vertices as the visible triangles. Mark cells
// only as they are visited. The extra 12 m cover the stair and diagonal of
// the largest plot, with 20 m to spare before a triangle can reach the lake.
function dryCells(t:Terrain){
  const step=t.step,r=Math.ceil(32/step),cache=new Map<number,boolean>();
  return (x:number,z:number)=>{
    const u=Math.floor(x/step),v=Math.floor(z/step),k=u+v*65536;
    const known=cache.get(k);
    if(known!==undefined)return known;
    for(let i=u-r;i<=u+r+1;i++)for(let j=v-r;j<=v+r+1;j++)
      if(t.heightAt(i*step,j*step)<.18){cache.set(k,false);return false;}
    cache.set(k,true);
    return true;
  };
}

// All conflict tests fit inside 18 m. Index neighbouring cells when adding
// the house so that each later query only needs one map lookup.
function blocks(){
  const grid=new Map<number,number[]>();
  const key=(x:number,z:number)=>Math.floor(x/18)+Math.floor(z/18)*65536;
  const empty:number[]=[];
  return {
    near:(p:Vec2)=>grid.get(key(p.x,p.z))??empty,
    add:(p:Vec2,i:number)=>{
      const cell=key(p.x,p.z);
      for(let x=-1;x<=1;x++)for(let z=-1;z<=1;z++){
        const k=cell+x+z*65536;
        const list=grid.get(k);
        if(list)list.push(i);else grid.set(k,[i]);
      }
    },
  };
}

type Lane={points:Vec2[];width:number};

// A local lane is just wear on the exposed soil between the front doors.
// Clip it to the inhabited part of each block and stop at crossing houses
// from neighbouring wards. Do not bridge a gap in development or a stair.
function visibleLanes(center:Vec2,lanes:Lane[],boxes:Obstacle[],thresholds:Obstacle[],index:ReturnType<typeof blocks>){
  const streets:TownRoad[]=[];
  for(const {width,points} of lanes){
    let strip:Vec2[]=[];
    const finish=()=>{if(strip.length>1)streets.push({points:strip,width});strip=[];};
    for(let j=1;j<points.length;j++){
      const a=points[j-1],b=points[j],s={ax:a.x,az:a.z,bx:b.x,bz:b.z,r:width/2};
      // The interior of the square belongs to the stalls and the well.
      if(distanceToSegment(center.x,center.z,s)<12.9){finish();continue;}
      const near=index.near({x:(a.x+b.x)/2,z:(a.z+b.z)/2});
      if(near.some(i=>pathIntersects(s,boxes[i])||pathIntersects(s,thresholds[i]))){finish();continue;}
      if(!strip.length)strip.push(a);
      strip.push(b);
    }
    finish();
  }
  return streets;
}

// Give the approaches to the square their own small courtyards, following
// each actual road tangent. Order by distance from the square so reversing an
// itinerary or traversing the same road twice cannot reseed the buildings.
function frontage(lines:Segment[],center:Vec2,radius:number){
  const fronts:{x:number;z:number;rot:number;distance:number;offset:number}[]=[];
  for(const {ax,az,bx,bz,r} of lines){
    if(ax===bx&&az===bz)continue;
    const travel=ax<bx||ax===bx&&az<bz?1:-1;
    const dx=(bx-ax)*travel,dz=(bz-az)*travel;
    const length=Math.hypot(dx,dz),count=Math.max(1,Math.floor(length/10));
    const rot=Math.atan2(-dz,dx),origin=travel===1?{x:ax,z:az}:{x:bx,z:bz};
    // Even a straight road across the entire map contributes only the part
    // nearest the square, so sampling cost stays proportional to this town.
    const projected=((center.x-origin.x)*dx+(center.z-origin.z)*dz)/(length*length);
    const start=Math.max(0,Math.floor((projected-radius/length)*count));
    const end=Math.min(count,Math.ceil((projected+radius/length)*count));
    for(let i=start;i<end;i++){
      const u=(i+.5)/count,x=origin.x+dx*u,z=origin.z+dz*u;
      const distance=Math.hypot(x-center.x,z-center.z);
      if(distance>radius||distance<11)continue;
      fronts.push({x,z,rot,distance,offset:r});
    }
  }
  fronts.sort((a,b)=>a.distance-b.distance||a.x-b.x||a.z-b.z||a.rot-b.rot||b.offset-a.offset);
  return fronts;
}

function build(t:Terrain,site:GalileeSite,roads:readonly TownRoad[],firstId:number):GalileeTown{
  const {seed,gap,spacing,width,vacancy,wards}=plans[site.id];
  const center={...site.square},lines=clearways(site,roads);
  const homes:Dwelling[]=[],boxes:Obstacle[]=[],thresholds:Obstacle[]=[];
  const index=blocks(),dry=dryCells(t),random=rng(seed),lanes:Lane[]=[];
  const reserved=(b:Obstacle)=>lines.some(s=>b.x>=s.left&&b.x<=s.right&&
    b.z>=s.near&&b.z<=s.far&&pathIntersects(s.s,b));
  function add(lot:Building){
    const {x,z,w,d,rot}=lot;
    if(!t.inside(x,z,60)||t.slopeAt(x,z)>.17)return;
    const box:Obstacle={x,z,hx:w/2+.04,hz:d/2+.04,rot};
    if(reserved(box)||!dry(x,z))return;
    const near=index.near(box);
    for(const i of near)if(collide(box,boxes[i],1.42)||collide(box,thresholds[i],.51))return;
    const home=planDwelling(t,lot,firstId+homes.length),b=home.plan;
    if(b.foundation>1.34||home.steps.length>5)return;
    const reach=STEP_RUN*home.steps.length+.62;
    const entry={...buildingPoint(b,home.gate.x,d/2+reach/2),rot:b.rot,hx:STEP_WIDTH/2,hz:reach/2};
    if(reserved(entry))return;
    for(const i of near)if(collide(entry,boxes[i],.51)||collide(entry,thresholds[i],.28))return;
    box.rot=b.rot;box.bottom=b.y-b.foundation;box.top=b.y+b.h+.45;
    index.add(box,boxes.length);
    boxes.push(box);thresholds.push(entry);homes.push(home);
    return home;
  }
  for(const [east,south,normal,streets,count,bend] of wards){
    const frame={x:center.x+east,z:center.z+south,rot:normal*Math.PI/180};
    const length=count*spacing/2;
    for(let j=0;j<streets;j++){
      const axis=(j-(streets-1)/2)*22.3,fronts:number[]=[];
      const curve=(x:number)=>axis+bend*(1-(x/length)**2);
      const shift=(random()-.5)*7.3;
      for(const side of [-1,1]){
        const stagger=(random()-.5)*3.5;
        for(let k=0;k<count;k++){
          const i=k-(count-1)/2;
          // A wider cross alley every four lots, and occasional garden
          // gaps. Trim the outer ends of each street less uniformly.
          const outer=(k===0||k===count-1);
          if(random()<vacancy+(outer ? .21 : 0))continue;
          const alley=Math.sign(i)*Math.floor((Math.abs(i)+1)/4)*3.7;
          const x=spacing*i+alley+shift+stagger+(random()-.5)*.94;
          const d=5.78+random()*1.64,w=width+random()*2.08;
          const z=curve(x)+side*(gap+d/2+random()*.66);
          const rot=frame.rot+Math.atan(2*bend*x/(length*length))+(side===1?Math.PI:0)+(random()-.5)*.065;
          const h=2.73+random()*.88,variant=Math.floor(random()*3);
          if(add({...buildingPoint(frame,x,z),w,d,h,rot,variant,y:0,foundation:0}))fronts.push(x);
        }
      }
      fronts.sort((a,b)=>a-b);
      for(let i=0;i<fronts.length;i++){
        const start=fronts[i]-4.5;
        while(i+1<fronts.length&&fronts[i+1]-fronts[i]<spacing*2.26)i++;
        const end=fronts[i]+4.5;
        if(end-start<spacing)continue;
        const n=Math.ceil((end-start)/13),points:Vec2[]=[];
        for(let k=0;k<=n;k++){
          const x=start+(end-start)*k/n;
          points.push(buildingPoint(frame,x,curve(x)));
        }
        lanes.push({points,width:1.98});
      }
    }
  }
  // The first three reservations are the two open centres and the passage
  // between them. Only real routes receive the additional street frontages.
  const approaches=frontage(lines.slice(3).map(v=>v.s),center,site.id==='tiberias' ? 170 : 132);
  for(let i=0;i<approaches.length;i++){
    const a=approaches[i],prev=approaches[i-1];
    if(prev&&a.x===prev.x&&a.z===prev.z&&a.rot===prev.rot)continue;
    for(const side of [-1,1]){
      const d=5.65+random()*1.15,w=6.3+random()*1.8;
      const p=buildingPoint(a,0,side*(a.offset+2.24+d/2+random()*.4));
      const rot=a.rot+(side===1?Math.PI:0)+(random()-.5)*.065;
      const h=2.7+random()*.92,variant=Math.floor(random()*3);
      if(a.distance>55&&!index.near(p).length)continue;
      add({...p,w,d,h,rot,variant,y:0,foundation:0});
    }
  }
  return {id:site.id,name:site.name,center,homes,boxes,thresholds,
    streets:visibleLanes(center,lanes,boxes,thresholds,index)};
}

/** Consecutive ids extend the existing door, household and furnishing arrays. */
export function galileeTowns(terrain:Terrain,roads:readonly TownRoad[],firstId:number):GalileeTown[]{
  if(!terrain.region)return [];
  return GALILEE_SITES.map(site=>{
    const town=build(terrain,site,roads,firstId);
    firstId+=town.homes.length;
    return town;
  });
}
