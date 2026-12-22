import type RAPIER from '@dimforge/rapier3d-compat';
import type {Vec2} from '../missions.ts';
import type {Obstacle} from '../world-layout.ts';
import {impact,type VillagePhysics} from '../village-physics.ts';
import type {Pier} from '../harbor-pier.ts';
import {yaw,distance2,type PropPool,type Kit,type Prop} from './props.ts';
import type {Point} from './props.ts';
import {wallMask} from './materials.ts';

type Wall={shape:RAPIER.Collider;x:number;z:number;rot:number};
type Land=Pick<VillagePhysics,'ground'|'surfaces'|'replaceObstacle'>&Partial<Pick<VillagePhysics,'terrain'|'segments'>>;

/** Bounding prism in the direction of the longest local board, projected
 * onto the street. This also works for an upside-down, tipped basket. */
export function footprint(p:Prop):Required<Obstacle>{
  const {x,y,z,w}=p.rotation,h=p.half;
  const xx=1-2*(y*y+z*z),xz=2*(x*z-y*w),xy=2*(x*y+z*w);
  const yx=2*(x*y-z*w),yz=2*(y*z+x*w),yy=1-2*(x*x+z*z);
  const zx=2*(x*z+y*w),zz=1-2*(x*x+y*y),zy=2*(y*z-x*w);
  const rot=xx*xx+xz*xz>.01?Math.atan2(-xz,xx):Math.atan2(zx,zz);
  const a=Math.cos(rot),b=Math.sin(rot);
  const radius=(u:number,v:number,k:number)=>Math.abs(u)*h.x+Math.abs(v)*h.y+Math.abs(k)*h.z;
  const hy=radius(xy,yy,zy);
  return {x:p.position.x,z:p.position.z,rot,bottom:p.position.y-hy,top:p.position.y+hy,
    hx:radius(a*xx-b*xz,a*yx-b*yz,a*zx-b*zz),hz:radius(b*xx+a*xz,b*yx+a*yz,b*zx+a*zz)};
}

/** A moving load streams the exact terrain triangles and the nearby
 * collision index. No rigid body for a house several kilometres away. */
export class GroundField {
  private kit:Kit;
  private land:Land;
  private walls=new Map<Obstacle,Wall>();
  private deck:Obstacle[]=[];
  private last:Vec2[]=[];
  private tiles=new Map<number,RAPIER.Collider>();
  private needed=new Set<Obstacle>();
  private wanted=new Set<number>();
  constructor(kit:Kit,land:Land,piers:readonly Pier[]=[]){
    this.kit=kit;this.land=land;
    for(const p of piers)for(let n=0;n<=9;n++){
      const length=n===9?p.length-4.5:.5;
      const z=p.z+n*.5+length/2;
      const top=p.base+Math.min(1,(z-p.z)/4.5)*(p.top-p.base);
      this.deck.push({x:p.x,z,hx:p.half,hz:length/2,rot:0,bottom:top-(n===9?.23:2),top});
    }
  }

  private tile(i:number,j:number,d:number){
    // Use the exact rendered lattice, including its diagonal below water.
    const x=i*d,z=j*d,y=(dx:number,dz:number)=>this.land.ground(x+dx,z+dz);
    const v=new Float32Array([0,y(0,0),0,d,y(d,0),0,0,y(0,d),d,d,y(d,d),d]);
    const r=this.kit.engine.ColliderDesc.trimesh(v,new Uint32Array([0,2,1,2,3,1]));
    return this.kit.world.createCollider(r.setTranslation(x,0,z).setFriction(.72)
      .setRestitution(.09).setCollisionGroups(wallMask));
  }

  private wall(o:Obstacle){
    const bottom=o.bottom??this.land.ground(o.x,o.z)-1;
    const top=o.top??bottom+3;
    if(top<=bottom||o.hx<=0||o.hz<=0)return;
    const r=this.kit.engine.ColliderDesc.cuboid(o.hx,(top-bottom)/2,o.hz)
      .setTranslation(o.x,(top+bottom)/2,o.z).setRotation(yaw(o.rot))
      .setFriction(.57).setRestitution(.25).setCollisionGroups(wallMask);
    this.walls.set(o,{shape:this.kit.world.createCollider(r),x:o.x,z:o.z,rot:o.rot});
  }

  update(pool:PropPool){
    let refresh=false,moving=false;
    for(const p of pool.current.values()){
      if(p.settled&&p.body!.isSleeping()||p.body!.isFixed())continue;
      moving=true;
      if(!this.last.some(a=>distance2(a,p.position)<2.25)){refresh=true;break;}
    }
    if(!moving)return;
    if(refresh){
      this.needed.clear();this.wanted.clear();this.last.length=0;
      for(const p of pool.current.values()){
        if(p.settled&&p.body!.isSleeping()||p.body!.isFixed())continue;
        const at=p.position;
        this.last.push({x:at.x,z:at.z});
        this.land.surfaces(at,5,this.needed);
        for(const o of this.deck)if(Math.abs(o.x-at.x)<o.hx+5&&Math.abs(o.z-at.z)<o.hz+5)this.needed.add(o);
        // In the village 192 segments means 16 m on mobile, 256 means
        // 12 m on desktop. Across the border the regional mesh uses 12 m
        // on both. Cell boundaries on both sides line up at the seam.
        const {terrain:t,segments}=this.land,local=t&&segments?t.size/segments:12;
        const regional=t?.step??12;
        for(const d of local===regional?[local]:[local,regional]){
          for(let j=Math.floor((at.z-5)/d);j<=Math.floor((at.z+5)/d);j++)
            for(let i=Math.floor((at.x-5)/d);i<=Math.floor((at.x+5)/d);i++){
              const outside=t?.region&&Math.max(Math.abs((i+.5)*d),Math.abs((j+.5)*d))>t.size/2;
              if(d!==(outside?regional:local))continue;
              const k=i+j*65536+d*4294967296;
              this.wanted.add(k);
              if(!this.tiles.has(k))this.tiles.set(k,this.tile(i,j,d));
            }
        }
      }
      for(const [k,c] of this.tiles)if(!this.wanted.has(k)){
        this.kit.world.removeCollider(c,false);this.tiles.delete(k);
      }
      for(const [o,w] of this.walls)if(!this.needed.has(o)){
        this.kit.world.removeCollider(w.shape,false);this.walls.delete(o);
      }
      for(const o of this.needed)if(!pool.authored.has(o)&&!this.walls.has(o))this.wall(o);
    }
    for(const [o,w] of this.walls)if(w.x!==o.x||w.z!==o.z||w.rot!==o.rot){
      // Door leaves rotate within their swept clearance.
      w.shape.setTranslation({x:o.x,y:w.shape.translation().y,z:o.z});
      w.shape.setRotation(yaw(o.rot));w.x=o.x;w.z=o.z;w.rot=o.rot;
    }
  }
  private obstacles=new Set<Obstacle>();
  clip(start:Point,goal:Point,p:Prop){
    this.obstacles.clear();
    this.land.surfaces(start,2,this.obstacles);
    let weight=1;
    const r=Math.min(.31,p.half.x);
    for(const box of this.obstacles){
      if(box===p.box||!box.hx||box.top!==undefined&&box.top<=Math.min(start.y,goal.y)-p.half.y)continue;
      const at=impact(start,goal,box,r);
      if(at<weight)weight=Math.max(0,at-.016);
    }
    if(weight>=1)return goal;
    return {x:start.x+weight*(goal.x-start.x),y:start.y+weight*(goal.y-start.y),z:start.z+weight*(goal.z-start.z)};
  }
  track(p:Prop){
    if(!p.box)return;
    const where=p.carried?{...p.box,hx:0,hz:0,bottom:-100,top:-100}:footprint(p);
    this.land.replaceObstacle(p.box,where);
  }
}
