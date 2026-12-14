import * as THREE from 'three/webgpu';
import {diveBubbles} from './dive-bubbles.ts';
import type {Vec2} from './missions.ts';
import {lakeBedLife} from './lake-bed-life.ts';
import {lakeShoal} from './lake-shoal.ts';
import {diveOptics} from './dive-optics.ts';
import {immersionAt} from './dive-camera.ts';

type Floor=(x:number,z:number)=>number;

export function underwaterScene(scene:THREE.Scene,camera:THREE.PerspectiveCamera,lake:THREE.Object3D,
    floor:Floor,maps:Parameters<typeof lakeBedLife>[1],mobile:boolean,actor:THREE.Object3D,atlas:THREE.Texture|null){
  const lens=diveOptics(scene,camera,mobile,atlas);
  const bed=lakeBedLife(floor,maps,mobile);
  const shoal=lakeShoal(floor,mobile);
  const bubbles=diveBubbles(mobile);
  const head=actor.getObjectByName('mixamorigHead')??actor.getObjectByName('mixamorig:Head');
  const origin=new THREE.Vector3(),front=new THREE.Vector3();
  scene.add(lens.group,bed.group,shoal.group,bubbles.group);
  let active=false,wet=0,dry=1;
  const visibleBefore=new Set<THREE.Object3D>();
  const prepare=(on:boolean)=>{
    // compileAsync skips invisible meshes. Avoid a surprise shader stall at
    // the first crossing without spawning life on the title screen.
    lens.group.visible=on;
    bed.group.visible=on;shoal.group.visible=on;bubbles.group.visible=on;
    if(on){
      for(const g of [bed.group,shoal.group,bubbles.group])g.traverse(o=>{
        if(!o.visible){visibleBefore.add(o);o.visible=true;}
      });
    }else{
      for(const o of visibleBefore)o.visible=false;
      visibleBefore.clear();
    }
  };
  function update(dt:number,time:number,p:Vec2,y:number,diving:boolean,offset:number,boost:boolean){
    if(!diving&&!active&&!bubbles.stats.visible&&dry>.5)return;
    dry=diving?0:dry+Math.max(0,Math.min(dt,.25));
    active=diving;
    wet=diving?immersionAt(camera.position.y):0;
    if(diving){
      if(head){
        // Follow the animated neck rather than leaving a stream at the
        // pelvis. Forward is the negative Z direction of the physical root.
        head.getWorldPosition(origin);
        actor.getWorldDirection(front);origin.addScaledVector(front,-.078);
      }else origin.set(p.x,y+.93,p.z);
    }
    bubbles.update(dt,time,origin,diving&&offset>.28,boost);
    lake.visible=!diving||camera.position.y>0;
    lens.update(dt,time,wet);
    bed.update(p,time,diving);
    shoal.update({x:p.x,y:y+.85,z:p.z},dt,time,diving);
  }
  function dispose(){
    lake.visible=true;
    bubbles.dispose();shoal.dispose();bed.dispose();lens.dispose();
    scene.remove(lens.group,bed.group,shoal.group,bubbles.group);
  }
  const diagnostics=()=>({lighting:atlas?'atlas':'analytic',immersion:wet,surface:lake.visible,lens:lens.stats,bed:bed.stats,shoal:shoal.stats,bubbles:bubbles.stats,
    visible:{bed:bed.group.visible,fish:shoal.group.visible},floor:floor(camera.position.x,camera.position.z)});
  return {prepare,update,diagnostics,dispose,get immersion(){return wet;}};
}
