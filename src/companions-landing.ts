import {insideObstacle,type Obstacle} from './world-layout.ts';
import {supportGroundProp} from './prop-grounding.ts';
import {shoreDir} from './episode.ts';
import type {Terrain} from './terrain.ts';
import {impact} from './village-physics.ts';
import type {Vec2} from './missions.ts';
import type {Object3D,Mesh} from 'three/webgpu';

type Vec3=Vec2&{y:number};
type Height=(x:number,z:number)=>number;

/** The shoreline turns sharply between the two calls. Pick the downhill normal
 * at the first one. Facing the second boat here would cast the net inland.
 * A stowed net, if supplied, is a separate dry-land prop alongside the crew. */
export function companionNets(terrain:Terrain,at:Vec2,pile?:Mesh){
  const tangent=shoreDir(terrain.meta,at);
  const side=(offset:number)=>({x:at.x+tangent.z*offset,z:at.z-tangent.x*offset});
  const sample=(p:Vec2)=>terrain.heightAt(p.x,p.z);
  const direction=sample(side(3.2))<sample(side(-3.2))?1:-1;
  const cast=side(direction*3.2),base=side(-direction*2.45);
  if(!pile)return {cast,stowed:null};
  pile.geometry.computeBoundingBox();
  const bounds=pile.geometry.boundingBox;
  if(!bounds||bounds.isEmpty())return {cast,stowed:null};
  const rot=-Math.atan2(tangent.z,tangent.x);
  const box=supportGroundProp(terrain,{min:bounds.min.toArray(),max:bounds.max.toArray()},
    {...base,rot,sx:1,sy:1,sz:1},terrain.n-1);
  if(!box||box.bottom<=0)return {cast,stowed:null};
  pile.position.set(base.x,box.y,base.z);pile.rotation.y=rot;
  return {cast,stowed:{pile,box}};
}

/** The source point is offshore (26 m from the objective). This optional
 * staging depicts the existing boat drawn up on the actual shallow bed,
 * with the brothers already on firm ground. Nothing edits the DEM or makes
 * a sine-wave deck walkable. The first child is the authored hull from boat(). */
export function companionLanding(boat:Object3D,shore:Vec2,offshore:Vec2,ground:Height){
  const hull=boat.children[0] as Mesh|undefined;
  const points=hull?.geometry?.getAttribute('position');
  if(!hull||!points?.count)return null;
  const dx=offshore.x-shore.x,dz=offshore.z-shore.z,length=Math.hypot(dx,dz);
  if(!(length>3))return null;
  const out={x:dx/length,z:dz/length},along={x:out.z,z:-out.x};
  const point=(depth:number,side:number)=>({
    x:shore.x+out.x*depth+along.x*side,z:shore.z+out.z*depth+along.z*side,
  });
  const center=point(2.65,0),rot=-Math.atan2(along.z,along.x);
  // Measure the fitted vertices once. A few mm of settling on sand hides
  // the seam under the keel, while the remainder of the hull stays clear.
  let lift=-Infinity,minX=Infinity,maxX=-Infinity,minZ=Infinity,maxZ=-Infinity,lo=Infinity,hi=-Infinity;
  for(let i=0;i<points.count;i++){
    const x=points.getX(i)+hull.position.x,y=points.getY(i)+hull.position.y,z=points.getZ(i)+hull.position.z;
    const p=point(2.65+z,x);
    lift=Math.max(lift,ground(p.x,p.z)-y);
    minX=Math.min(minX,x);maxX=Math.max(maxX,x);lo=Math.min(lo,y);hi=Math.max(hi,y);
    minZ=Math.min(minZ,z);maxZ=Math.max(maxZ,z);
  }
  if(!Number.isFinite(lift)||lift<-.01||lift>.6)return null;
  const y=lift-.009;
  const box:Obstacle={...point(2.65+(minZ+maxZ)/2,(minX+maxX)/2),rot,
    hx:(maxX-minX)/2,hz:(maxZ-minZ)/2,bottom:y+lo,top:y+hi};
  return {
    center,rot,y,box,
    waiting:{tiago:point(-3.65,-1.32),joao:point(-3.4,1.24)},
    solid:(x:number,elevation:number,z:number,pad=.16)=>elevation>=y+lo-pad&&elevation<=y+hi+pad&&insideObstacle(x,z,box,pad),
    ray:(a:Vec3,b:Vec3,r:number)=>impact(a,b,box,r),
    place(){boat.position.set(center.x,y,center.z);boat.rotation.set(0,rot,0);},
  };
}
export type CompanionLanding=NonNullable<ReturnType<typeof companionLanding>>;
