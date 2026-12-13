import type {Terrain} from './terrain.ts';
import {trailIndex,type Trail} from './galilee-grove-trails.ts';
import type {TreeKind,Understory} from './grove-shapes.ts';
import {districtStreets,yards} from './districts.ts';
import {buildingPoint,insideObstacle,distanceToSegment,rng,type Obstacle,type Segment} from './world-layout.ts';
import {renderedGroundHeight} from './village-house-placement.ts';

export type Plant={x:number;y:number;z:number;size:number;height:number;angle:number};
export type Trunk=Plant&{r:number;kind:TreeKind};
type Stand=Record<Understory,Plant[]>&Record<TreeKind,Trunk[]>;

const tau=2*Math.PI;
const cell=(x:number)=>Math.floor(x/8);
const key=(x:number,z:number)=>x+4096*z;

/** Conservative local lookup. Entries include their own extent and a margin,
 * so dense settlement placement can check one bin instead of every house. */
class Index<T>{
  bins=new Map<number,T[]>();
  put(x:number,z:number,r:number,body:T){
    for(let iz=cell(z-r);iz<=cell(z+r);iz++)for(let ix=cell(x-r);ix<=cell(x+r);ix++){
      const k=key(ix,iz),list=this.bins.get(k);
      if(list)list.push(body);else this.bins.set(k,[body]);
    }
  }
  here(x:number,z:number){return this.bins.get(key(cell(x),cell(z)));}
}

/** Keep trunk locations the same across quality levels. Their collision
 * footprints and bird habitats should not move with a graphics setting. */
export function plantVillage(terrain:Terrain,routes:Segment[],obstacles:Obstacle[],low:boolean,lanes?:readonly Trail[]){
  const groups:Stand={olive:[],wild:[],palm:[],bush:[],reed:[],grass:[],herb:[]};
  const treeSpots:Trunk[]=[],trunks:Obstacle[]=[];
  const wood=new Index<Trunk>(),shrubs=new Index<Plant>(),lots=new Index<Obstacle>();
  const circles=[{x:-12.3,z:41.9},{x:-13.4,z:45}]; // The small animals at the first market.
  const streets=[...routes,...districtStreets];
  const r=rng(1288901);
  const floor=(x:number,z:number)=>renderedGroundHeight(terrain,x,z);
  for(const b of obstacles)lots.put(b.x,b.z,Math.hypot(b.hx+4,b.hz+4),b);
  const occupied=(x:number,z:number,margin:number)=>lots.here(x,z)?.some(b=>insideObstacle(x,z,b,margin));
  const clear=(x:number,z:number,margin:number,route:number)=>{
    if(!terrain.inside(x,z,1)||occupied(x,z,margin))return false;
    return streets.every(s=>distanceToSegment(x,z,s)>s.r+route);
  };
  const space=(x:number,z:number)=>circles.every(p=>(x-p.x)**2+(z-p.z)**2>2.4**2);
  const treeBlocked=(x:number,z:number,extra=0)=>{
    const collides=(b:Trunk)=>(x-b.x)**2+(z-b.z)**2<(b.r+extra)**2;
    if(extra>5)return treeSpots.some(collides);
    return wood.here(x,z)?.some(collides)??false;
  };
  const addTree=(kind:TreeKind,x:number,z:number,size:number,angle=r()*tau)=>{
    const y=floor(x,z);
    if(y<(kind==='palm'?.58:1.3)||terrain.slopeAt(x,z)>.24||!space(x,z))return;
    const clearance=(kind==='palm'?1.55:kind==='wild'?2.37:2.94)*size;
    if(!clear(x,z,clearance,.82)||treeBlocked(x,z,3.48*size))return;
    const height=size*(.96+r()*.15),radius=(kind==='palm'?.32:kind==='wild'?.31:.405)*size;
    const plant={kind,x,z,y,angle,r:radius,size,height};
    groups[kind].push(plant);treeSpots.push(plant);wood.put(x,z,5+radius,plant);
    trunks.push({x,z,hx:radius,hz:radius,bottom:y-.27,top:y+height*(kind==='palm'?6.95:1.77),rot:0});
  };
  // Shade for the lane and workshop. An enlarged facade can veto any anchor.
  addTree('olive',1.12,39.34,1.15,.31);
  addTree('olive',-17.21,42.5,1.03,2.01);
  addTree('palm',2.57,32.45,1.19);
  addTree('palm',-3.18,54.71,1.15);
  addTree('palm',-13.3,66.14,1.22);
  addTree('palm',-5.05,24.88,1.08);
  for(const y of yards){
    for(let i=0;i<27;i++){
      const a=i*2.4,d=y.radius*(.39+r()*.56);
      addTree(i%3?'olive':'palm',y.x+Math.cos(a)*d,y.z+Math.sin(a)*d,.83+r()*.27);
    }
  }
  for(let i=0;i<1250;i++){
    const x=(r()-.5)*310,z=(r()-.22)*453;
    const kind=r()<.17?'palm':r()<.55?'olive':'wild';
    const size=kind==='palm'?.97+r()*.37:.72+r()*.38;
    addTree(kind,x,z,size);
  }
  for(let i=0;i<760;i++){
    const x=(r()-.5)*940,z=(r()-.29)*930;
    if(Math.abs(x)<145&&z>-100&&z<340)continue;
    addTree(r()>.39?'olive':'wild',x,z,.72+r()*.64);
  }
  // Repeating small groves in the upper ground leave patches of dry earth.
  for(let i=0;i<390;i++){
    const cx=(r()-.5)*terrain.size*.95,cz=(r()-.5)*terrain.size*.95;
    if(terrain.heightAt(cx,cz)<3.3)continue;
    for(let j=0;j<6;j++){
      const angle=r()*tau,d=r()*24;
      addTree(r()>.37?'olive':'wild',cx+Math.sin(angle)*d,cz+Math.cos(angle)*d,.68+r()*.62);
    }
  }
  const add=(kind:Understory,x:number,z:number,size:number)=>{
    const shrub=kind==='bush',reed=kind==='reed';
    const margin=size*(reed?.42:shrub?1.13:.23);
    if(!clear(x,z,margin,shrub?.47:reed?.35:-.09)||treeBlocked(x,z,.17*size)||shrub&&!space(x,z))return;
    const y=floor(x,z);
    if((reed?(y<-.19||y>.36):y<(shrub?.47:.36))||terrain.slopeAt(x,z)>.23)return;
    if(shrub&&shrubs.here(x,z)?.some(p=>(x-p.x)**2+(z-p.z)**2<(.49*(size+p.size))**2))return;
    const p={x,y,z,size,height:size*(.82+r()*.37),angle:r()*tau};
    groups[kind].push(p);
    if(shrub)shrubs.put(x,z,1.8,p);
  };
  const fraction=low?.64:1;
  // A looser, shorter layer at corners, broken by alleys and thresholds.
  for(const b of obstacles){
    if(b.hx<2.3||b.hz<2.3)continue;
    for(let i=0;i<4;i++){
      const side=i%2?1:-1,start=i<2?1:-1;
      const corner=buildingPoint(b,side*(b.hx+.27),start*(b.hz+.28));
      if(r()<.51*fraction){
        for(let j=0;j<5;j++){
          const a=r()*tau,d=r()*.68;
          add(j%3===2?'grass':'herb',corner.x+Math.cos(a)*d,corner.z+Math.sin(a)*d,.5+r()*.57);
        }
      }
      if(r()<.19*fraction){
        const p=buildingPoint(b,side*(b.hx+1.3),start*(b.hz+.65));
        add('bush',p.x,p.z,.53+r()*.44);
      }
    }
  }
  for(const p of treeSpots){
    const count=r()<.73*fraction?4:1;
    for(let i=0;i<count;i++){
      const a=r()*tau,d=.55+r()*2.04;
      add(i===0?'bush':'grass',p.x+Math.sin(a)*d,p.z+Math.cos(a)*d,i===0?.68+r()*.45:.8+r()*.64);
    }
  }
  for(let i=0;i<4700*fraction;i++){
    const x=(r()-.5)*960,z=(r()-.31)*940;
    add('bush',x,z,.48+r()*.84);
  }
  for(let i=0;i<3900*fraction;i++){
    const x=(r()-.5)*730,z=(r()-.24)*720;
    for(let j=0;j<4;j++)add(r()>.28?'grass':'herb',x+(r()-.5)*2.4,z+(r()-.5)*2.4,.6+r()*.75);
  }
  // Beds follow the surveyed waterline wherever the rendered ground is low.
  for(const [cx,cz] of terrain.meta.shoreline){
    if(r()>.18*fraction)continue;
    for(let i=0;i<12;i++)add('reed',cx+(r()-.5)*8,cz+(r()-.5)*6,.59+r()*.67);
  }
  // Narrow patches at the feet of walls. Use the facade coordinate frame
  // and the same clearance checks as the rest of the ground cover. Keeping
  // their seed separate preserves both the tall trees and the reed beds.
  const edges=rng(55121);
  const patch=(x:number,z:number,rot:number,width:number,n:number)=>{
    for(let i=0;i<n;i++){
      const d=width*(edges()-.5),e=.25*(edges()-.5);
      const at=buildingPoint({x,z,rot},d,e);
      const dry=edges()<.28;
      add(dry?'grass':'herb',at.x,at.z,(dry?.47:.7)+edges()*.42);
    }
  };
  for(const b of obstacles){
    if(b.hx<2.3||b.hz<2.3||edges()>.66*fraction)continue;
    const at=buildingPoint(b,(edges()>.5?1:-1)*(.55+edges()*.36)*b.hx,b.hz+.37);
    patch(at.x,at.z,b.rot,1.74,low?5:9);
  }
  // Small aromatic bushes at the entrance to the market, below the signs.
  add('bush',-6.68,35.29,.51);
  add('bush',-11.26,35.5,.5);
  patch(-6.46,35.05,-1.48,2.4,14);
  patch(-11.37,35.95,1.75,2.3,13);
  patch(-5.7,44.5,-1.45,2.4,11);
  // Apply new regional streets *after* all seeded draws. Removing a tree
  // earlier would move every subsequent plant and change the original town.
  const omitted=new Set<Trunk>();
  if(lanes?.length){
    const paths=trailIndex(lanes);
    for(let i=treeSpots.length-1;i>=0;i--){
      const p=treeSpots[i];
      if(paths.clear(p.x,p.z,p.r))continue;
      omitted.add(p);treeSpots.splice(i,1);trunks.splice(i,1);
    }
    if(omitted.size){
      wood.bins.clear();
      for(const p of treeSpots)wood.put(p.x,p.z,5+p.r,p);
      for(const kind of ['olive','wild','palm'] as const)
        groups[kind]=groups[kind].filter(p=>!omitted.has(p));
    }
    for(const kind of ['bush','reed','grass','herb'] as const){
      const pad=kind==='bush'?1.13:kind==='reed'?.42:.34;
      groups[kind]=groups[kind].filter(p=>paths.clear(p.x,p.z,Math.max(.4,p.size*pad)));
    }
  }
  const rockSite=(x:number,z:number)=>{
    // Preserve rock placement order too, including any newly empty hole.
    for(const p of omitted)if((p.x-x)**2+(p.z-z)**2<(p.r+.86)**2)return false;
    return !occupied(x,z,2)&&!treeBlocked(x,z,.86);
  };
  return {groups,treeSpots,treeBlocked,trunks,rockSite};
}
