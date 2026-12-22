import {regionalGap} from './regional-pier-access.ts';
import * as THREE from 'three/webgpu';
import {hangPanel} from './fabric-source.ts';
import {Surface,ThreadMesh,tau,type HarborMaterials,type Point3} from './harbor-mesh.ts';
import {BERTH,type SkiffPilot} from './harbor-ride-pilot.ts';
import {ROWER} from './harbor-ride-buoyancy.ts';
import {PIER_WIDTH,PIER_END,PORT_SITES,pierTop,type Port} from './lake-voyage-ports.ts';
import type {boatPose} from './harbor-fleet.ts';
import type {Vec2} from './missions.ts';
import {rng} from './world-layout.ts';

type Pose=ReturnType<typeof boatPose>;
const range=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const smooth=THREE.MathUtils.smoothstep;
const seat=ROWER.station*BERTH.scale;
const mast=1.91,height=5.33;
const half=PIER_WIDTH/2;

/** All boards and piles share local axes with the walkable surface. One
 * indexed timber batch per landing, plus the hinged boarding plank. */
function* buildJetty(mats:HarborMaterials,port:Port,mobile:boolean){
  const id=PORT_SITES.indexOf(port.site),ink=[0x557575,0xa64830,0x525c7c,0xc3984c][id];
  const random=rng(9208+id),b=new Surface(),length=port.length+PIER_END;
  const boards=Math.ceil(length/(mobile?.323:.227)),step=length/boards;
  const post=half+.03,n=Math.round(length/3.36),end=length-.14;
  for(let i=0;i<boards;i++){
    if(i>0&&i%24===0)yield;
    const x=(i+.5)*step,h=pierTop(port,x),variation=random();
    b.tint(0xffcf9a,1.08+.54*variation).box(x,h-.047,0,step-.008,.093,PIER_WIDTH+random()*.042,(random()-.5)*.004,variation);
    if(!mobile&&i%3===0)for(const side of [-1,1]){
      const z=side*(half-.25)+(random()-.5)*.029;
      b.tint(0x5b4635).beam([x,h-.026,z],[x,h+.008,z],.016,.016,5);
    }
  }
  for(let i=0;i<=n;i++){
    if(i%3===0)yield;
    const x=.28+(end-.28)*i/n,last=.28+(end-.28)*(i-1)/n;
    const h=pierTop(port,x),old=pierTop(port,last);
    b.tint(0xb1825d,1.33).box(x,h-.234,0,.193,.142,2*post+.12);
    for(const side of [-1,1]){
      const z=post*side;
      // Leave a clear gap on the boarding side adjacent to the gunwale.
      const top=h+(i===n||side===1&&i===n-1?.20:.77)+random()*.045;
      b.tint(0xd1a273,1.23+random()*.36).beam([x,-2.43,z],[x,top,z],.121,.086,mobile?6:9);
      b.tint(ink,1.2).beam([x,top-.14,z],[x,top-.068,z],.091,.091,7);
      if(i===0)continue;
      const v=.68*side;
      b.tint(0xc0865d,1.5).beam([last,old-.134,v],[x,h-.134,v],.093,.095,6);
      b.tint(0xc78e69,1.32).beam([last,-.55,z],[x,h-.18,z],.062,.069,6);
      if(i<n&&(side<0||i<n-1)){
        if(!regionalGap(port,side,last,x))b.tint(0xfcc88e,1.65).line([last,old+.61,z],[x,h+.61,z],.022,.113,mobile?4:9);
        if(!mobile)b.tint(0xffc99b,1.73).pipe(t=>[x+.099*Math.cos(t*tau*3),
          h+.565+t*.067,z+.099*Math.sin(t*tau*3)],20,.012,.012,4);
      }
    }
  }
  b.tint(0xe2a170,1.45).box(end+.043,.655,0,.13,.126,PIER_WIDTH);
  b.tint(0xe8c590,1.31).coil(end-.57,.623,-.52,mobile?3:6,.057,.017);
  b.tint(0xe8c590,1.42).coil(end-3.4,.626,.56,4,.062,.021);
  yield;
  const dock=new THREE.Group();
  dock.name=port.site.label;dock.position.set(port.site.x,0,port.site.z);
  dock.rotation.y=Math.PI/2-port.heading;
  dock.add(b.mesh(mats.wood,'Estacas, cordas e tábuas'));
  const plank=new Surface(),hinge=new THREE.Group();
  for(let j=0;j<4;j++){
    const x=(j-1.5)*.208;
    plank.tint(0xf7c17c,1.61-j*.08).box(x,0,.333,.201,.056,.666);
    for(const z of [.064,.57])plank.tint(0x583925).beam([x,.014,z],[x,.035,z],.019);
  }
  hinge.name='Prancha do '+port.site.label;
  hinge.position.set(port.length+seat,.591,.83);
  hinge.add(plank.mesh(mats.wood,'Travessa articulada'));dock.add(hinge);
  const ropes=new Surface();
  ropes.tint(0xf1cf99,1.64).line([end,.733,post],[port.length+2.74,.748,1.59],.019,.108);
  ropes.tint(0xf1cf99,1.56).line([end-(end-.28)/n,.734,post],[port.length-2.5,.698,1.55],.018,.11);
  const warps=ropes.mesh(mats.wood,'Amarras');dock.add(warps);
  return {dock,hinge,warps};
}

/** Flax square sail on its own forward thwart. The same skiff can still
 * put its oars through the original two tholes. The variable yard rotates
 * over the stationary mast, the cloth reefs toward it without changing the
 * topology, and the two sheets lead to the actor's actual wrists. */
function squareSail(mats:HarborMaterials,mobile:boolean){
  const frame=new THREE.Group(),yard=new THREE.Group();
  frame.name='Vela de travessia';frame.scale.setScalar(BERTH.scale);
  const spar=new Surface(),arm=new Surface();
  spar.tint(0xf1bd82,1.57).beam([mast,.18,0],[mast,5.91,0],.101,.057,mobile?7:11);
  spar.tint(0xc48c56,1.91).lathe(mast,5.87,0,[[0,.089],[.073,.104],[.14,.05],[.169,.011]],8);
  spar.tint(0xdfb887,1.32).box(mast,.525,0,.29,.129,.42);
  for(const s of [-1,1]){
    spar.tint(0xf5c996,1.81).line([mast,5.78,0],[1.72,.774,.983*s],.015,.028);
    spar.tint(0x8b633c,1.57).beam([mast,.43,.66*s],[mast,1.12,0],.052);
    arm.tint(0xf6c995,1.57).line([-.098,5.78-height,0],[0,.112*s,s*1.64],.016,.042);
  }
  spar.tint(0xe6b680,1.85).line([mast,5.78,0],[3.89,.987,0],.016,.032);
  arm.tint(0xf8d59a,1.65).beam([0,-.118,-2.28],[0,.118,2.28],.053,.049,mobile?7:10);
  for(let i=-5;i<=5;i++){
    const z=.408*i;
    arm.tint(0xa36f50,1.47).pipe(t=>[.064*Math.cos(tau*t*3),.052*z+.078*Math.sin(tau*t*3)-.017,
      z+.043*t],mobile?12:19,.011,.01,4);
  }
  frame.add(spar.mesh(mats.wood,'Mastro e estais'),yard);
  yard.position.set(mast+.137,height,0);
  yard.add(arm.mesh(mats.wood,'Verga'));
  const cloth=new Surface(),w=mobile?12:24,h=mobile?8:15;
  for(let j=0;j<=h;j++){
    for(let i=0;i<=w;i++){
      const u=i/w,v=j/h;
      const hem=j===h||j===0||i===0||i===w;
      const color=hem?0x903e2a:j===h-1?0xc68c52:0xffecd0;
      const seam=(i%4===0?.91:1)*(.95+.05*Math.sin(i*2.39+j*3.45));
      cloth.tint(color,seam).point([0,-v,(u-.5)*4.26],u*4.35,v*3.22);
      if(i&&j){
        const k=j*(w+1)+i;
        cloth.face(k-w-2,k-w-1,k,k-1);
      }
    }
  }
  const sail=cloth.mesh(mats.fabric,'Linho e ourelas de ocre');
  const geo=sail.geometry,pos=geo.getAttribute('position') as THREE.BufferAttribute;
  pos.setUsage(THREE.DynamicDrawUsage);
  geo.boundingSphere=new THREE.Sphere(new THREE.Vector3(0,-1.65,0),3.65);
  yard.add(sail);
  const lines=new ThreadMesh(10,'Escotas do veleiro');frame.add(lines.obj);
  const corners=[new THREE.Vector3(),new THREE.Vector3()];
  const local=new THREE.Vector3();
  let last=-Infinity,previous=-1;
  function setCloth(k:number,t:number){
    if(k===previous&&(!k||t===last))return;
    previous=k;last=t;
    for(let j=0;j<=h;j++)for(let i=0;i<=w;i++){
      const u=i/w,v=j/h,s=u*2-1,full=1-s*s;
      const curve=Math.sin(v*Math.PI);
      const wrinkle=.042*Math.sin(i*1.91+.44*v-2.7*t)+.031*Math.cos(i*4.8+v-1.2*t);
      const billow=curve*(.16+.46*full+wrinkle)+v*(.41+.053*full);
      const fold=.129*Math.sin(tau*v)+.019*Math.sin(33*u);
      const z=s*(2.079+k*v*.25);
      pos.setXYZ(j*(w+1)+i,fold*(1-k)+k*billow,
        .052*z-.047-v*(.238+k*2.99+k*.123*full)-.034*Math.sin(i*1.846)*v,z);
    }
    pos.needsUpdate=true;geo.computeVertexNormals();
  }
  function sheets(palms?:readonly THREE.Vector3[]){
    lines.reset();
    for(let i=0;i<2;i++){
      const sign=i===0?-1:1,corner=corners[i];
      const lead:Point3=[1.43,.833,sign*1.018];
      lines.draw([corner.x,corner.y,corner.z],lead,.013);
      if(palms){
        local.copy(palms[i]);frame.worldToLocal(local);
        const hand:Point3=[local.x,local.y,local.z];
        lines.draw(lead,hand,.012);
        lines.draw(hand,[.263,.704,sign*1.03],.012);
      }
    }
    lines.upload();
  }
  function update(pilot:SkiffPilot,pose:Pose,t:number){
    frame.position.set(pose.x,pose.y,pose.z);
    frame.rotation.set(pose.roll,pose.yaw,pose.pitch,'YXZ');
    yard.rotation.y=pilot.hoist*(.092+9.5*pilot.windHeel);
    setCloth(pilot.hoist,t);
    for(let i=0;i<2;i++)corners[i].fromBufferAttribute(pos,h*(w+1)+i*w)
      .applyQuaternion(yard.quaternion).add(yard.position);
    sheets();
  }
  return {frame,update,sheets,sail};
}

export function voyageRig(group:THREE.Group,mats:HarborMaterials,mobile:boolean,ports:readonly Port[]){
  type Work=ReturnType<typeof buildJetty>;
  type Jetty=Work extends Generator<void,infer T>?T:never;
  const landings:{port:Port;build?:Work;rig?:Jetty}[]=ports.map(port=>({port}));
  let sail:ReturnType<typeof squareSail>|undefined;
  function update(p:Vec2,pilot:SkiffPilot,pose:Pose,t:number){
    for(const landing of landings){
      const {port}=landing;
      const d=range(p,port.site),limit=mobile?235:363;
      // Assemble the next jetty in batches on approach. At 30 m/s even
      // a half-second debug frame has ample lead before it can be seen.
      if(!landing.rig&&d<limit+280){
        landing.build??=buildJetty(mats,port,mobile);
        let step=landing.build.next();
        while(d<limit&&!step.done)step=landing.build.next();
        if(step.done){
          landing.rig=step.value;landing.build=undefined;
          group.add(landing.rig.dock);
        }
      }
      if(!landing.rig)continue;
      if(d>=limit){landing.rig.dock.visible=false;continue;}
      const {dock,hinge,warps}=landing.rig;
      dock.visible=true;
      const attached=pilot.port===port;
      warps.visible=attached&&pilot.onPier;
      const open=!attached?0:pilot.phase==='quay'?smooth(pilot.elapsed,0,.38):
        pilot.phase==='depart'?1-smooth(pilot.elapsed,0,.39):pilot.onPier?1:0;
      hinge.rotation.x=-1.6+open*1.437;
    }
    const nearby=range(p,pose)<(mobile?185:286);
    if(nearby&&!sail){
      sail=squareSail(mats,mobile);group.add(sail.frame);
      hangPanel(group,sail.sail,'rig',()=>pilot.hoist);
    }
    if(sail){
      sail.frame.visible=nearby;
      if(nearby)sail.update(pilot,pose,t);
    }
  }
  return {update,hands:(palms:readonly THREE.Vector3[])=>sail?.sheets(palms)};
}
