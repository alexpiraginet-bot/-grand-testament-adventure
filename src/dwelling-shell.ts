import * as THREE from 'three/webgpu';
import type { HouseMaps } from './facade-materials.ts';
import { GATE_HEIGHT, LEAF_DEPTH, LEAF_WIDTH, type Dwelling } from './dwelling-plan.ts';
import type { Door, VillagePhysics } from './village-physics.ts';
import type {Vec2} from './missions.ts';
import {type CourtMesh,unpackCourt} from './quarter-house.ts';
import {bufferBytes,streetSectors} from './quarter-lod.ts';
import { block,Faces,material,tint } from './village-geometry.ts';

function doorGeometry(){
  const wood=new Faces(.91);
  const h=GATE_HEIGHT-.034,w=LEAF_WIDTH,d=LEAF_DEPTH;
  const cuts=[0,.154,.306,.422,.573,.693,.839,1];
  for(let i=1;i<cuts.length;i++){
    const width=w*(cuts[i]-cuts[i-1]),x=w*cuts[i-1]+width/2-w/2;
    const col=tint(i%3?0xecbe95:0xcea782,1.24+.21*Math.cos(i*5.4));
    wood.box(block(x,h/2,0,width-.006,h,d-.002*(i%3)),col,.46,.73,true);
  }
  // The outside face shows pegs and an iron pull, the inside face has rails.
  for(const y of [.24,h-.25]){
    wood.box(block(0,y,-d*.68,w-.035,.118,.065),tint(0xa07953));
    for(let i=0;i<7;i++){
      const x=(cuts[i]+cuts[i+1]-1)*w/2;
      wood.pole([x,y,d*.28],[x,y,d*.67],.021,tint(0x392d23),6,.84);
    }
  }
  wood.box(block(w*.33,1.04,.055,.105,.131,.026),tint(0x523d2a));
  wood.pole([w*.33,1.04,.066],[w*.33,1.04,.135],.025,tint(0x594438),7);
  for(let i=0;i<10;i++){
    const a=i*Math.PI/5,b=(i+1)*Math.PI/5;
    wood.pole([w*.33+.063*Math.cos(a),.985+.073*Math.sin(a),.112],
      [w*.33+.063*Math.cos(b),.985+.073*Math.sin(b),.112],.013,tint(0x69533a),5);
  }
  return wood.geometry();
}

function surfaces(maps:HouseMaps){
  return {stone:material(maps.stone,.9),wood:material(maps.wood,.64),earth:material(maps.earth,.37),
    reed:material(maps.reed,.69),paving:material(maps.paving,.83)};
}

function nearSector(parts:CourtMesh[],m:ReturnType<typeof surfaces>){
  const group=new THREE.Group();group.name='Pátios próximos';
  let triangles=0;
  for(const part of parts){
    const geometry=unpackCourt(part);
    const mesh=new THREE.Mesh(geometry,m[part.material]);
    mesh.castShadow=part.material!=='paving';mesh.receiveShadow=true;mesh.name=part.name;
    group.add(mesh);triangles+=geometry.index!.count/3;
  }
  return {group,triangles};
}

function distantDoor(){
  const wood=new Faces(.91);
  wood.box(block(0,(GATE_HEIGHT-.034)*.5,0,LEAF_WIDTH,GATE_HEIGHT-.034,LEAF_DEPTH),
    tint(0xe1ba91,1.15),.61,.79);
  return wood.geometry();
}

export function dwellingShell(homes:Dwelling[],physics:VillagePhysics,maps:HouseMaps,mobile:boolean){
  const group=new THREE.Group();group.name='Cafarnaum / casas e pátios';
  const m=surfaces(maps);
  const {stats,sync:select}=streetSectors(homes,group,mobile,m.stone,m.earth,parts=>nearSector(parts,m));
  const batch=(geometry:THREE.BufferGeometry,name:string)=>{
    const mesh=new THREE.InstancedMesh(geometry,m.wood,homes.length);
    mesh.name=name;mesh.castShadow=mesh.receiveShadow=true;
    // Doors move independently of the static room. Keep both detail tiers
    // present while the player opens a leaf and traverses the threshold.
    if(homes.length)mesh.setColorAt(0,new THREE.Color());
    mesh.frustumCulled=false;mesh.count=0;mesh.visible=false;
    group.add(mesh);
    stats.residentTriangles+=geometry.index!.count/3;
    stats.bufferBytes+=bufferBytes(mesh);
    return mesh;
  };
  const doors=batch(doorGeometry(),'Folhas móveis');
  const planes=batch(distantDoor(),'Folhas móveis ao fundo');
  const pose=new THREE.Object3D();
  const slots=new Map<number,{mesh:typeof doors;index:number}>();
  const colors=[0xe4dfcd,0xb3b1ab,0xe0c6ab,0xbac0bb,0xffefd4].map(c=>tint(c));
  const drawDoor=({home,leaf}:Door)=>{
    const entry=slots.get(home.id);if(!entry)return;
    const {mesh,index}=entry;
    pose.position.set(leaf.x,leaf.bottom!,leaf.z);pose.rotation.set(0,leaf.rot,0);
    pose.updateMatrix();mesh.setMatrixAt(index,pose.matrix);
    // A single moving leaf normally changes just one slot. Keep a single
    // pending span for simultaneous changes, skipped draws and rebuilds.
    const a=mesh.instanceMatrix,k=index*16,r=a.updateRanges[0];
    if(r){
      const end=Math.max(k+16,r.start+r.count);
      r.start=Math.min(k,r.start);r.count=end-r.start;
    }else a.addUpdateRange(k,16);
    a.needsUpdate=true;
  };
  function sync(p:Vec2){
    const list=select(p);
    if(list){
      slots.clear();doors.count=planes.count=0;
      const range2=(mobile?14:21)**2;
      for(const home of list){
        const door=physics.doors.get(home.id)!,o=door.leaf;
        const mesh=(o.x-p.x)**2+(o.z-p.z)**2<range2?doors:planes;
        const index=mesh.count++;
        slots.set(home.id,{mesh,index});drawDoor(door);
        mesh.setColorAt(index,colors[home.id%colors.length]);
      }
      stats.detailedDoors=doors.count;
      for(const mesh of [doors,planes]){
        mesh.visible=mesh.count>0;
        const color=mesh.instanceColor;
        if(color&&mesh.count){
          color.clearUpdateRanges();color.addUpdateRange(0,mesh.count*3);color.needsUpdate=true;
        }
        stats.visibleTriangles+=mesh.count*mesh.geometry.index!.count/3;
      }
    }
    physics.forChangedDoor(drawDoor);
  }
  return {group,stats,sync,get triangles(){return stats.residentTriangles;}};
}
