import * as THREE from 'three/webgpu';
import {material} from './village-geometry.ts';
import type {HarborMaterials} from './harbor-mesh.ts';
import type {WaveSample} from './lake-surface.ts';
import type {Vec2} from './missions.ts';
import {PortraitActor} from './portrait-actor.ts';
import type {Panels,Detail} from './lake-quay-buildings.ts';
import {architecture,jobFor,type Panel} from './lake-quay-batches.ts';
import {movingGantry,fishingBerth} from './lake-quay-rig.ts';
import {localAt,type Quay} from './lake-quay-layout.ts';
import type {QuayOptions,Windlass} from './lake-quay-yard.ts';

type Skin=Record<keyof Panels,THREE.MeshStandardMaterial>;
export function quayMaterials(mats:HarborMaterials,mobile:boolean,maps:QuayOptions['maps']){
  const own:THREE.Material[]=[];
  function batch(key:'stone'|'earth',strength:number){
    const set=maps?.[key],m=material(mobile?undefined:set,strength);
    if(mobile&&set)m.map=set.map;
    m.side=THREE.DoubleSide;
    m.name=key==='stone'?'Cantaria do cais':'Reboco de cal e terra';
    own.push(m);
    return m;
  }
  const skin:Skin={
    wood:mats.wood,stone:batch('stone',.86),earth:batch('earth',.47),
    reed:mats.wicker,linen:mats.fabric,pottery:mats.fabric,paving:mats.rock,leaves:mats.fabric,
  };
  return {skin,dispose:()=>own.forEach(m=>m.dispose())};
}

function release(g:THREE.Group){
  g.traverse(obj=>{if(obj instanceof THREE.Mesh)obj.geometry.dispose();});
  g.removeFromParent();
}

const names:Record<keyof Panels,string>={
  stone:'Cantaria e pedriscos',earth:'Caiação e frisos',wood:'Carpintaria de margem',
  reed:'Cestaria e coberturas',linen:'Linho, redes e mercadorias',pottery:'Ânforas e provisões',
  paving:'Lajes das oficinas',leaves:'Tamareiras e gramíneas',
};

function layer(frame:THREE.Group,q:Quay,skin:Skin,detail:Detail){
  const group=new THREE.Group();
  group.name=detail.near?'Oficinas da margem':'Perfil das oficinas';
  const builder=architecture(q,detail);
  let built=false,wind:THREE.Mesh|undefined,worker:Worker|undefined,deadline=0;
  function install(batch:Panel[]){
    if(built)return;
    for(const panel of batch){
      const geometry=new THREE.BufferGeometry(),key=panel.key;
      for(const attr of ['position','normal','color','uv'] as const)
        geometry.setAttribute(attr,new THREE.BufferAttribute(panel[attr],attr==='uv'?2:3));
      geometry.setIndex(new THREE.BufferAttribute(panel.index,1));
      geometry.boundingSphere=new THREE.Sphere(new THREE.Vector3(...panel.center),panel.radius);
      if(panel.sway){
        geometry.morphTargetsRelative=true;
        geometry.morphAttributes.position=panel.sway.map(a=>new THREE.BufferAttribute(a,3));
      }
      const mesh=new THREE.Mesh(geometry,skin[key]);
      mesh.name=names[key];mesh.castShadow=detail.near&&key!=='paving';mesh.receiveShadow=true;
      group.add(mesh);
      if(panel.sway)wind=mesh;
    }
    group.visible=false;
    built=true;frame.add(group);
  }
  function stop(){
    worker?.terminate();worker=undefined;
  }
  // Only prepare the heavy near tier off-thread. A missing worker,
  // unsupported host protocol or transfer failure falls back to small
  // local batches. The lightweight silhouette stays visible throughout.
  if(detail.near&&typeof Worker!=='undefined'&&typeof location!=='undefined'&&location.protocol!=='file:'){
    try{
      worker=new Worker(new URL('./lake-quay-worker.ts',import.meta.url),{type:'module',name:'Cais da Galileia'});
      deadline=performance.now()+8000;
      worker.onerror=event=>{event.preventDefault();stop();};
      worker.onmessageerror=stop;
      worker.onmessage=(event:MessageEvent<Panel[]>)=>{
        if(!worker)return;
        stop();install(event.data);
      };
      worker.postMessage(jobFor(q,detail.mobile));
    }catch{stop();}
  }
  function prepare(steps:number){
    if(worker&&performance.now()<deadline)return;
    if(worker)stop();
    for(let i=0;i<steps&&!built;i++){
      const result=builder.next();
      if(result.done)install(result.value);
    }
  }
  function show(on:boolean,t:number){
    group.visible=on;
    if(on&&wind?.morphTargetInfluences){
      const weights=wind.morphTargetInfluences;
      const gust=.63+.36*Math.sin(t*1.88+q.index);
      weights[0]=gust*Math.cos(t*2.37);weights[1]=gust*Math.sin(t*2.37);
    }
  }
  return {prepare,show,get built(){return built;},dispose:()=>{stop();release(group);}};
}

function staff(frame:THREE.Group,q:Quay,mobile:boolean,options:QuayOptions){
  const actors=q.crew.map(keeper=>({
    keeper,person:null as PortraitActor|null,last:-1,look:0,greet:0,near:false,
  }));
  const horizon=mobile?46:86;
  function update(t:number,p:Vec2){
    const models=options.residents?.portraits.models;
    if(!models?.size)return;
    const pos=localAt(q,p);
    for(const a of actors){
      const k=a.keeper,dx=pos.x-k.x,dz=pos.z-k.z,d=Math.hypot(dx,dz);
      if(d>horizon){
        if(a.person)a.person.root.visible=false;
        a.near=false;continue;
      }
      if(!a.person){
        const model=models.get(k.role);
        // Do not materialise a blocker on an occupied spot when the
        // portrait library finishes streaming after a save restore.
        if(!model||d<.58)continue;
        a.person=new PortraitActor(model,k.palette);
        frame.add(a.person.root);
      }
      a.person.root.visible=true;
      const step=Math.min(.25,Math.max(0,t-a.last));
      if(d>19&&step<(d>41?.131:.069)&&a.person.lod>=0)continue;
      a.last=t;
      const angle=Math.atan2(dx,dz)-k.rot;
      const yaw=Math.atan2(Math.sin(angle),Math.cos(angle));
      const phase=1.86*k.x+.72*k.z;
      if(!a.near&&d<5.1&&Math.abs(yaw)<1.6){a.near=true;a.greet=t+1.41;}
      if(d>7.3)a.near=false;
      const looking=d<6&&Math.abs(yaw)<1.62;
      const focus=looking?THREE.MathUtils.clamp(yaw,-1,1):.14*Math.sin(t*.83+phase);
      a.look=THREE.MathUtils.damp(a.look,focus,4.7,step);
      const hello=t<a.greet&&looking;
      a.person.update({x:k.x,y:k.y,z:k.z,height:k.height,build:1+.033*Math.sin(phase),
        heading:Math.PI-k.rot-.27*a.look,speed:0,stride:0,time:t,phase,look:-a.look,
        gesture:hello?'greet':Math.sin(.7*t+phase)>-.32?k.activity:'idle',
        attention:hello?3.76:0,lod:d<(mobile?7:10)?0:1,
      },step,d);
    }
  }
  function blocks(x:number,z:number){
    if(Math.abs(x-q.x)>36||Math.abs(z-q.z)>36)return false;
    const here=localAt(q,{x,z});
    return actors.some(a=>a.person?.root.visible&&(a.keeper.x-here.x)**2+(a.keeper.z-here.z)**2<.50**2);
  }
  return {update,blocks,
    count:()=>actors.filter(a=>a.person?.root.visible).length,
    dispose:()=>actors.forEach(a=>a.person?.dispose()),
  };
}

export function quayScene(parent:THREE.Group,q:Quay,lift:Windlass,mats:HarborMaterials,skin:Skin,
  mobile:boolean,sample:WaveSample,options:QuayOptions){
  const frame=new THREE.Group(),world=new THREE.Group();
  frame.name='Pátio · '+q.port.site.label;world.name='Ancoradouro · '+q.port.site.label;
  frame.position.set(q.x,0,q.z);frame.rotation.y=q.rot;
  world.add(frame);parent.add(world);
  const far=layer(frame,q,skin,{near:false,mobile});
  const near=layer(frame,q,skin,{near:true,mobile});
  const keepers=staff(frame,q,mobile,options);
  let boat:ReturnType<typeof fishingBerth>|undefined;
  let hoist:ReturnType<typeof movingGantry>;
  let lod=0;
  function update(t:number,p:Vec2,d:number){
    const horizon=mobile?239:413;
    world.visible=d<horizon;
    if(!far.built)far.prepare(world.visible?64:1);
    if(d<(mobile?207:316)&&!near.built)near.prepare(d<78?3:1);
    if(!world.visible){lod=0;return;}
    if(!boat)boat=fishingBerth(world,q,mats,mobile,sample);
    boat.update(t,d);
    const fine=near.built&&d<(mobile?87:148)+(lod===2?14:0);
    lod=fine?2:1;
    near.show(fine,t);far.show(!fine,t);
    if(d<(mobile?142:192)){
      if(!hoist&&q.pieces[0]?.kind==='hoist')hoist=movingGantry(frame,q,lift,mats,mobile);
      hoist?.();
    }
    keepers.update(t,p);
  }
  function dispose(){
    // Staff share the resident-library geometry and must detach before
    // the traversal that retires the quay's own transient buffers.
    keepers.dispose();boat?.dispose();far.dispose();near.dispose();release(world);
  }
  return {update,dispose,blocks:keepers.blocks,
    snapshot:()=>({lod,crew:lod?keepers.count():0}),
  };
}
