// Distant trips use elapsed simulation time. Only walkers near the hero enter
// the body index and StreetMotion. Neither travel nor identity depends on FPS,
// the camera frustum, a wall clock or whether the portrait asset is present.
import type {GalileeRoad} from './galilee-roads.ts';
import type {Vec2} from './missions.ts';
import type {Resident,Wardrobe} from './residents.ts';
import type {StreetNeighbours} from './street-neighbours.ts';
import type {Other} from './street-motion.ts';
import {squared,type StreetSpace} from './street-space.ts';
import {headingTo} from './interactions.ts';
import {rng} from './world-layout.ts';

type Pair=[Vec2,Vec2];
type Loop={points:Vec2[];at:Float64Array;length:number};
type Party={
  walkers:Resident[];loops:Loop[];spacing:number;pace:number;
  epoch:number;distance:number;active:boolean;
};
type Section={
  left:number;top:number;right:number;bottom:number;
  parties:Party[];
};
const distance=(a:Vec2,b:Vec2)=>Math.sqrt(squared(a,b));
const mix=(a:Vec2,b:Vec2,t:number)=>({x:a.x+(b.x-a.x)*t,z:a.z+(b.z-a.z)*t});

function loop(points:Vec2[]):Loop{
  const at=new Float64Array(points.length+1);
  for(let i=0;i<points.length;i++)at[i+1]=at[i]+distance(points[i],points[(i+1)%points.length]);
  return {points,at,length:at[points.length]};
}

function position({points,at,length}:Loop,d:number){
  d=(d%length+length)%length;
  let left=0,right=points.length;
  while(right-left>1){
    const mid=(left+right)>>>1;
    if(at[mid]>d)right=mid;else left=mid;
  }
  const next=right%points.length;
  return {...mix(points[left],points[next],(d-at[left])/(at[right]-at[left]||1)),next};
}

// Project a body back onto its current leg after it has yielded to the hero.
// A loop has two distinct walking directions, never a teleport at either end.
function measure(r:Resident,track:Loop){
  const n=track.points.length,i=r.direction===1?(r.next+n-1)%n:r.next;
  const a=track.points[i],b=track.points[(i+1)%n];
  const dx=b.x-a.x,dz=b.z-a.z;
  const u=Math.max(0,Math.min(1,((r.x-a.x)*dx+(r.z-a.z)*dz)/(dx*dx+dz*dz||1)));
  return track.at[i]+u*(track.at[i+1]-track.at[i]);
}

function sections(road:GalileeRoad,space:StreetSpace,append:(a:Loop,b:Loop)=>void){
  const {points,width}=road;
  const outer=Math.min(1.72,width/2-.39),inner=Math.min(.97,outer-.24);
  if(points.length<2||inner<.81)return;
  const one:Pair[]=[],two:Pair[]=[];
  const finish=()=>{
    if(one.length>=2){
      const both=(j:number)=>one.map(p=>p[j]).concat(two.map(p=>p[j]).reverse());
      const path=loop(both(0));
      // Both shoulders use the same chainage. Total-length ratios alone
      // let the outside walker catch the inside walker in a winding pass.
      if(path.length>105)append(path,{...path,points:both(1)});
    }
    one.length=two.length=0;
  };
  for(let i=0;i<points.length;i++){
    const p=points[i],a=points[i-1]??p,b=points[i+1]??p;
    const d=distance(a,p)||1,e=distance(p,b)||1;
    const nx=(a.z-p.z)/d+(p.z-b.z)/e,nz=(p.x-a.x)/d+(b.x-p.x)/e;
    const norm=Math.hypot(nx,nz);
    if(norm<.01){finish();continue;}
    const offset=(v:number)=>({x:p.x+nx*v/norm,z:p.z+nz*v/norm});
    const r:Pair=[offset(inner),offset(outer)],l:Pair=[offset(-inner),offset(-outer)];
    if(!space.roadClear(r[1],l[1])){finish();continue;}
    const last=one.length-1;
    if(last>=0&&(!space.roadClear(one[last][0],r[0])||!space.roadClear(two[last][0],l[0])||
      !space.roadClear(one[last][1],r[1])||!space.roadClear(two[last][1],l[1])))finish();
    one.push(r);two.push(l);
  }
  finish();
}

function pose(track:Loop,d:number,space:StreetSpace){
  const p=position(track,d);
  return {...p,y:space.height(p),heading:headingTo(p,track.points[p.next])};
}

export class GalileeCaravans {
  readonly first:number;
  readonly travelling:number;
  readonly active:Resident[]=[];
  private sections:Section[]=[];
  private moving:Party[]=[];
  private space:StreetSpace;
  private bodies:StreetNeighbours;
  private now=0;
  private refresh=0;
  private focus:Vec2={x:Infinity,z:Infinity};
  private range=0;

  constructor(roads:readonly GalileeRoad[],space:StreetSpace,bodies:StreetNeighbours,models:readonly Wardrobe[],people:Resident[]){
    this.space=space;this.bodies=bodies;this.first=people.length;
    const random=rng(78279);
    if(models.length)for(const road of roads)sections(road,space,(inward,outward)=>{
      const section:Section={left:Infinity,top:Infinity,right:-Infinity,bottom:-Infinity,parties:[]};
      for(const p of outward.points){
        section.left=Math.min(section.left,p.x);section.top=Math.min(section.top,p.z);
        section.right=Math.max(section.right,p.x);section.bottom=Math.max(section.bottom,p.z);
      }
      // The shoreline routes receive the most traffic. Jitter the departure
      // times independently on both sides so groups rarely pass in lockstep.
      const gap=road.width>=4.4?70:road.width>=3.7?105:147;
      const n=Math.max(1,Math.round(inward.length/(2*gap)));
      const offset=random();
      for(let i=0;i<n;i++){
        const distance=(i+offset+random()*.37)*inward.length/n;
        const size=random()<.63?2:1;
        const pace=.95+random()*.32,spacing=1.12+random()*.41;
        const party:Party={pace,distance,spacing,epoch:0,active:false,walkers:[],loops:[]};
        let choice=Math.floor(random()*models.length),palette=Math.floor(random()*8);
        for(let k=0;k<size;k++){
          const track=k?outward:inward;
          const point=pose(track,distance-k*spacing,space);
          if(bodies.blocked(point.x,point.z,.54)||k>0&&squared(party.walkers[0],point)<1**2)break;
          const model=models[choice];
          const walker:Resident={
            ...point,id:people.length,route:track.points,loop:true,direction:1,
            pace,model:model.id,palette,occupation:random()<.58?5:Math.floor(random()*7),
            purpose:'traveller',height:(model.female?1.54:1.635)+random()*.196,
            build:.87+random()*.23,stride:random()*Math.PI*2,phase:random()*Math.PI*2,
            speed:pace,look:0,time:0,gesture:'idle',lod:2,partner:null,station:null,watch:null,
            attention:0,wait:0,detour:null,retry:0,stuck:0,deck:false,greeted:false,
          };
          people.push(walker);party.walkers.push(walker);party.loops.push(track);
          choice=(choice+1+Math.floor(random()*(models.length-1)))%models.length;
          palette=(palette+1+Math.floor(random()*7))%8;
        }
        if(party.walkers.length===2){
          const [a,b]=party.walkers;
          a.travellingWith=b.id;b.travellingWith=a.id;
        }
        if(party.walkers.length)section.parties.push(party);
      }
      if(section.parties.length)this.sections.push(section);
    });
    this.travelling=people.length-this.first;
  }

  private wake(g:Party,player:Vec2,near:number,others:readonly Other[]){
    const first=g.loops[0],d=g.distance+(this.now-g.epoch)*g.pace;
    if(squared(position(first,d),player)>near*near)return;
    // Activate the whole party together, and only in unoccupied space.
    // If only the density slider changed while paused, preserve the exact
    // pose, sidestep and greeting. There has been no elapsed travel time.
    const restore=g.epoch===this.now;
    const pts=restore?g.walkers:g.loops.map((path,i)=>pose(path,d-i*g.spacing,this.space));
    for(let i=0;i<pts.length;i++){
      const p=pts[i];
      if(squared(p,player)<1.3**2||this.bodies.blocked(p.x,p.z,.49)||
        others.some(o=>o.kind!=='fish'&&squared(o,p)<((o.radius??.35)+.47)**2)||
        i>0&&squared(pts[0],p)<.9**2)return;
    }
    g.active=true;this.moving.push(g);
    for(let i=0;i<g.walkers.length;i++){
      const r=g.walkers[i];
      if(!restore){
        Object.assign(r,pts[i]);r.direction=1;r.detour=null;r.look=0;r.gesture='idle';
        r.speed=r.pace=g.pace;r.retry=r.attention=r.stuck=r.wait=0;
      }
      this.bodies.add(r);
    }
  }

  /** Spatial refresh has hysteresis outside the draw range. A stationary
   * player still sees new travellers arrive. A paused game advances no trip. */
  update(player:Vec2,range:number,dt:number,others:readonly Other[]){
    this.now+=dt;
    if(this.refresh<=this.now||this.range!==range||squared(player,this.focus)>2.8**2){
      this.focus={x:player.x,z:player.z};this.range=range;this.refresh=this.now+.57;
      for(let i=this.moving.length-1;i>=0;i--){
        const g=this.moving[i];
        if(g.walkers.some(r=>squared(r,player)<(range+13)**2))continue;
        g.epoch=this.now;g.distance=measure(g.walkers[0],g.loops[0]);
        for(const r of g.walkers)this.bodies.remove(r);
        g.active=false;this.moving.splice(i,1);
      }
      const reach=range+8;
      for(const s of this.sections){
        if(player.x<s.left-reach||player.x>s.right+reach||player.z<s.top-reach||player.z>s.bottom+reach)continue;
        for(const g of s.parties)if(!g.active)this.wake(g,player,reach,others);
      }
      this.active.length=0;
      for(const g of this.moving)this.active.push(...g.walkers);
    }
    // The pair catches up gradually after passing a bystander or stopping
    // for a greeting. Neither body is snapped onto the other one's route.
    if(dt>0)for(const g of this.moving){
      if(g.walkers.length!==2)continue;
      const [a,b]=g.walkers,[u,v]=g.loops;
      const lag=measure(a,u)-measure(b,v)-g.spacing;
      const error=lag-u.length*Math.round(lag/u.length);
      const delta=Math.max(-.17,Math.min(.17,error*.24));
      a.pace=g.pace-delta;b.pace=g.pace+delta;
      if(error>1.65)a.wait=Math.max(.34,a.wait);
      if(error< -1.65)b.wait=Math.max(.34,b.wait);
    }
  }
}
