import * as THREE from 'three/webgpu';
import {attribute,cameraPosition,mix,normalWorld,positionWorld,smoothstep,uniform,varying,vec3} from 'three/tsl';
import {rng} from './world-layout.ts';

type Point={x:number;y:number;z:number};
const {clamp,smoothstep:ease}=THREE.MathUtils;
const tau=2*Math.PI,airHead=10.5,cutoff=.06;

/** Reflect the bright ceiling and dark bed on an actual curved surface.
 * Water to air gives total internal reflection around the silhouette.
 * The transmitted lobe samples an analytic light gradient, so no screen
 * copy, environment map or second transparent pass is needed. */
function interfaceMaterial(){
  const material=new THREE.MeshBasicNodeMaterial({transparent:true,depthWrite:false,alphaTest:.006});
  const sun=uniform(new THREE.Vector3(.45,.81,.38).normalize()),light=uniform(1);
  const n=normalWorld.normalize(),ray=positionWorld.sub(cameraPosition),distance=ray.length();
  const eye=ray.div(distance.max(.001)).negate(),c=n.dot(eye).clamp(0,1),eta=1.333;
  const reflected=n.mul(c.mul(2)).sub(eye);
  const k=c.mul(c).sub(1).mul(eta*eta).add(1),ct=k.max(0).sqrt();
  const refracted=n.mul(c.mul(eta).sub(ct)).sub(eye.mul(eta));
  const rs=c.mul(eta).sub(ct).div(c.mul(eta).add(ct).max(.001));
  const rp=c.sub(ct.mul(eta)).div(c.add(ct.mul(eta)).max(.001));
  const mirror=rs.mul(rs).add(rp.mul(rp)).mul(.5);
  const window=smoothstep(0,.09,k).mul(mirror.oneMinus());
  const gleam=reflected.dot(sun).max(0).pow(32);
  const sky=smoothstep(.06,.84,reflected.y);
  const lower=mix(vec3(.007,.025,.037),vec3(.38,.65,.66),sky);
  const lens=mix(vec3(.015,.071,.09),vec3(.16,.35,.35),smoothstep(-.7,.57,refracted.y));
  const tint=mix(lower,lens,window).add(vec3(.86,.93,.77).mul(gleam));
  material.colorNode=tint.mul(light);
  // The surrounding scene fog applies the same depth and colour losses
  // to the meniscus as to the submerged swimmer and fish.
  const alpha=varying(attribute('airFade','float'));
  const range=smoothstep(.18,.58,distance).mul(smoothstep(5.8,10,distance).oneMinus());
  material.opacityNode=alpha.mul(range).mul(window.oneMinus().mul(.39).add(.087).add(gleam.mul(.4)));
  return {material,sun,light};
}

/** Entry entrains a short sheet of air around the head. Thereafter the
 * swimmer has a finite number of small releases until resurfacing. */
export function diveBubbles(mobile:boolean){
  const group=new THREE.Group(),random=rng(90732);
  const entrySize=mobile?9:16,capacity=entrySize+3*(mobile?3:5);
  const geo=new THREE.SphereGeometry(1,mobile?8:12,mobile?6:8);
  const fade=new THREE.InstancedBufferAttribute(new Float32Array(capacity),1);
  geo.setAttribute('airFade',fade);
  const {material,sun,light}=interfaceMaterial();
  const mesh=new THREE.InstancedMesh(geo,material,capacity);
  group.name='Ar do mergulho';mesh.name='Bolhas junto ao nadador';
  mesh.count=0;mesh.frustumCulled=false;mesh.renderOrder=4;
  mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);group.add(mesh);group.visible=false;
  const stats={capacity,visible:0,emitted:0,entries:0,puffs:0,remaining:0,
    draws:0,triangles:0,disposed:false};
  const pool=Array.from({length:capacity},()=>({born:0,x:0,y:0,z:0,vx:0,vz:0,r:0,
    tau:0,phase:0,drift:0,terminal:0,opacity:0}));
  const object=new THREE.Object3D(),last=new THREE.Vector3(),travel=new THREE.Vector3();
  let valid=false,clock=0,dry=1,armed=true,held=false,slot=0;
  let entry=false,pending=0,next=0,nextPuff=0,earliest=0;
  let source:THREE.DirectionalLight|undefined;

  function clear(){
    for(const p of pool)p.r=0;
    group.visible=false;mesh.count=stats.visible=stats.draws=stats.triangles=pending=0;
  }
  function begin(at:number,entrained:boolean){
    entry=entrained;next=at;
    if(entry){
      stats.entries++;pending=entrySize;
    }else{
      stats.puffs++;stats.remaining--;
      pending=(mobile?2:3)+Math.floor(random()*(mobile?2:3));
    }
    earliest=at+(entry?1.5:3.35);
    nextPuff=at+(entry?3.1:5.5)+random()*2.65;
  }

  function release(at:number,dt:number,time:number){
    const age=Math.max(0,clock-at),u=clamp(1-age/dt,0,1);
    const y=last.y+travel.y*u;
    if(y>-.114)return;
    const p=pool[slot];slot=(slot+1)%capacity;
    // Air clinging to the head peels away on both sides. Later releases
    // start within a few millimetres of the supplied mouth position.
    const heading=Math.atan2(travel.z,travel.x);
    const angle=entry?heading+(pending%2?1:-1)*(1.21+random()*.97):random()*tau;
    const dx=Math.cos(angle),dz=Math.sin(angle);
    const offset=entry?.086+.136*random():.003+.009*random();
    p.x=last.x+travel.x*u+dx*offset;
    p.z=last.z+travel.z*u+dz*offset;
    p.y=Math.min(-.11,y+(random()-.5)*(entry?.132:.014));
    p.born=at;p.phase=random()*tau+.48*(time-age);
    p.r=(entry?.0025:.0031)+(entry?.0104:.0064)*random()**1.6;
    p.opacity=entry?.58+.35*random():.77+.21*random();
    const jet=entry?.13+.27*random():.024+.073*random();
    p.vx=dx*jet+clamp(travel.x/dt,-3,3)*.19;
    p.vz=dz*jet+clamp(travel.z/dt,-3,3)*.19;
    p.drift=.006+.018*random();p.tau=.12+random()*.125;
    // Capillary-gravity terminal speed, diameter 2r, in freshwater.
    p.terminal=Math.sqrt(.072/(998*p.r)+9.81*p.r);
    stats.emitted++;
  }

  function draw(){
    let count=0;
    for(const p of pool){
      if(!p.r)continue;
      // Exponential drag from an almost stationary release. Evaluate
      // from age so even a long frame cannot jump past the waterline.
      const age=clock-p.born,travelTime=p.tau*(1-Math.exp(-age/p.tau));
      const y=p.y+p.terminal*(age-.84*travelTime);
      const r=p.r*Math.cbrt((airHead-p.y)/(airHead-y));
      // 45 mm maximum wave trough plus margin for the whole ellipsoid.
      const depth=-y-r*1.28;
      if(depth<=cutoff||age>34){p.r=0;continue;}
      const phase=p.phase+age*(12-290*p.r);
      const flutter=Math.sin(phase),wobble=(.001+1.03*p.r)*ease(age,0,.29);
      const x=p.x+p.vx*travelTime+p.drift*age+wobble*flutter;
      const z=p.z+p.vz*travelTime-.009*age+wobble*.67*Math.cos(phase*.83);
      const shape=1+ease(r,.002,.014)*(.17+.034*flutter);
      const squash=1+.035*Math.sin(phase*1.24);
      // Preserve gas volume through the small changes of shape.
      object.position.set(x,y,z);
      object.rotation.set(.22*flutter,p.phase,.17*Math.cos(phase*.94));
      object.scale.set(r*shape*squash,r/(shape*shape),r*shape/squash);
      object.updateMatrix();
      mesh.setMatrixAt(count,object.matrix);
      const alpha=p.opacity*ease(age,0,.064)*ease(depth,cutoff,.21)*(1-ease(dry,0,.27));
      fade.setX(count++,alpha);
    }
    mesh.count=stats.visible=count;group.visible=count>0;
    stats.draws=count?1:0;stats.triangles=geo.index!.count/3*count;
    if(!count)return;
    if(group.parent instanceof THREE.Scene){
      const scene=group.parent;
      light.value=.115+.885*clamp((scene.environmentIntensity-.145)/.595,0,1);
      source??=scene.children.find((o):o is THREE.DirectionalLight=>o instanceof THREE.DirectionalLight);
      if(source)sun.value.subVectors(source.position,source.target.position).normalize();
    }
    mesh.instanceMatrix.needsUpdate=true;fade.needsUpdate=true;
  }

  function update(dt:number,time:number,point:Point,immersed:boolean,boost:boolean){
    if(stats.disposed||!(dt>0))return;
    if(!Number.isFinite(dt+time+point.x+point.y+point.z)){
      clear();valid=false;return;
    }
    dt=Math.min(dt,.25);
    const before=clock;clock+=dt;
    if(!valid||last.distanceToSquared(point)>2.25){
      clear();last.copy(point);valid=true;
    }
    travel.subVectors(point,last);
    if(!immersed){
      dry+=dt;pending=0;
      if(dry>=.45){armed=true;stats.remaining=0;}
    }else{
      dry=0;
      if(point.y<-.14){
        if(armed){
          armed=false;stats.remaining=3;
          if(point.y>=-1.2){
            // At low frame rates the mouth can cross the interface in
            // one frame. Begin at the crossing, never above the water.
            const u=travel.y<0?clamp((-.14-last.y)/travel.y,0,1):0;
            begin(before+u*dt,true);
          }else earliest=nextPuff=before+.22;
        }
        if(!pending&&stats.remaining&&clock>=earliest){
          if(boost&&!held)begin(before,false);
          else if(clock>=nextPuff)begin(Math.max(before,nextPuff),false);
        }
        while(pending&&next<=clock){
          release(next,dt,time);pending--;
          next+=entry?(.1+.17*random())/entrySize:.037+.054*random();
        }
      }else pending=0;
    }
    held=boost;last.copy(point);
    if(dry>=.27){if(mesh.count)clear();return;}
    draw();
  }
  function dispose(){
    if(stats.disposed)return;
    clear();stats.disposed=true;stats.remaining=0;
    group.removeFromParent();group.clear();mesh.dispose();geo.dispose();material.dispose();
  }
  return {group,stats,update,dispose};
}
