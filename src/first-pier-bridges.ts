import {Group,Vector3} from 'three/webgpu';
import {Surface,ThreadMesh,along,type HarborMaterials} from './harbor-mesh.ts';
import type {FirstPierAccess} from './first-pier-access.ts';
import {regionalPierOpening} from './regional-pier-access.ts';
import {isRegionalBoat,regionalBoatId} from './regional-boat.ts';
import type {Vec2} from './missions.ts';
import type {PierOpening} from './first-pier-gates.ts';

// Reuse the pier timber and its real knot locations. The cord is lowered
// into the curb before the boards are fed out, then raised in reverse.
export function firstPierBridges(group:Group,mats:HarborMaterials,access:FirstPierAccess|null,openings:readonly PierOpening[]){
  const links=16,cords=new ThreadMesh(links*Math.max(1,openings.length),'Cordas de embarque');
  const wood=new Surface();
  for(let i=-1;i<=1;i++)wood.tint(0xffdbb1,1.31+.11*i).box(i*.179,-.022,0,.174,.044,1,0,.17*i);
  wood.tint(0xecbd8f,1.21).box(0,-.056,0,.51,.024,.16);
  for(const i of [-1,1])wood.tint(0x866142).box(i*.195,.002,0,.021,.004,.042);
  const first=wood.mesh(mats.wood,'Prancha articulada');
  const deck=new Group(),boards=Array.from({length:8},(_,i)=>i===0?first:first.clone());
  // A level folding step sits between the raised landing and the
  // existing duckboards. A steep ramp here would pass through both feet.
  const slat=new Surface();
  slat.tint(0xeac19b,1.14).box(0,-.018,0,.366,.036,.143);
  for(const side of [-1,1]){
    slat.tint(0xb68f63).box(side*.137,-.116,0,.03,.173,.074);
    slat.tint(0x76523a).box(side*.137,.001,0,.014,.003,.014);
  }
  const step=slat.mesh(mats.wood,'Degrau da barca');
  const axis=new Vector3();
  deck.add(...boards,step);deck.visible=false;
  group.add(cords.obj,deck);
  let lastId=-1,lastOpen=-1,lastRegional=-1;
  function update(viewer?:Vec2){
    const moving=access?.bridge(),id=moving?.id??-1,open=moving?.open??0;
    // At most one remote jetty can be visible. Reuse the same last
    // cable and the same timber meshes across the four loading bays.
    const port=access?.ports.find(p=>isRegionalBoat(id)?regionalBoatId(p)===id:
      viewer&&Math.hypot(viewer.x-p.site.x,viewer.z-p.site.z)<205);
    const regional=port?regionalBoatId(port):-1;
    cords.obj.visible=!!port||!viewer||openings.some(({a})=>Math.hypot(a[0]-viewer.x,a[2]-viewer.z)<140);
    if(lastId!==id||lastOpen!==open||lastRegional!==regional){
      cords.reset();
      for(const gate of port?[regionalPierOpening(port)]:openings){
        let previous=gate.a;
        for(let i=1;i<=links;i++){
          const k=i/links,p=along(gate.a,gate.b,k);
          p[1]-=4*k*(1-k)*.135;
          if(gate.id===id)p[1]+=((gate.down??.665)-p[1])*open*Math.min(1,12*k,12*(1-k));
          cords.draw(previous,p,.023);previous=p;
        }
      }
      cords.upload();lastOpen=open;lastId=id;lastRegional=regional;
    }
    deck.visible=!!moving&&moving.extended>0;
    if(!moving||!deck.visible)return;
    const {steps,extended,pose}=moving,cargo=isRegionalBoat(id);
    const spans=cargo?4:steps.length-1;
    const fold=Math.max(0,extended*(spans+1)-spans);
    step.visible=cargo&&fold>.002;
    if(step.visible){
      step.position.copy(steps[5]);
      step.rotation.set(pose.roll,pose.yaw,pose.pitch,'YXZ');
      step.scale.set(1,fold,fold);
    }
    for(const [i,board] of boards.entries()){
      const amount=Math.min(1,extended*(cargo?spans+1:spans)-i);
      board.visible=i<spans&&amount>.005;
      if(!board.visible)continue;
      const a=steps[i],b=steps[i+1];
      axis.subVectors(b,a);
      board.position.copy(a).lerp(b,.5*amount);
      board.scale.z=(axis.length()+.035)*amount;
      board.rotation.set(-Math.atan2(axis.y,Math.hypot(axis.x,axis.z)),Math.atan2(axis.x,axis.z),0,'YXZ');
    }
  }
  update();
  return update;
}
