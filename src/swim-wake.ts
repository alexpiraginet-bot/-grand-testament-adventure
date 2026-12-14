import * as THREE from 'three/webgpu';
import {cadence,STRIDE_SECONDS} from './foot-gait.ts';
import {lakeContacts,lakeSampler,lakeTint,wakeSurface,type WaveSample} from './lake-surface.ts';
import type {Terrain} from './terrain.ts';
import {rng} from './world-layout.ts';

export type SwimWakeState={
  x:number;z:number;heading:number;speed:number;
  /** Positive immersion in metres. A deck, the boat or a free flight sets wet=false. */
  depth:number;wet:boolean;
  /** Swimming blend, continuous breaststroke phase in radians, one-frame entry impulse. */
  swim:number;stroke:number;splash:number;kick?:boolean;walkTime?:number;
};

const tau=Math.PI*2,smooth=THREE.MathUtils.smoothstep;
const sat=(v:number)=>Math.max(0,Math.min(1,v));
const phase=(v:number)=>v-Math.floor(v);
const turn=(v:number)=>Math.atan2(Math.sin(v),Math.cos(v));
const signs=[-1,1] as const;

/** Time since a limb crossed a contact phase, including a wrapped mixer
 * clock and a short crossing entirely between two displayed frames. */
function crossing(a:number,b:number,at:number,dt:number){
  // Round a contact lying a few ULPs below the exact boundary into this
  // frame. The next frame starts on that boundary and must not repeat it.
  const epsilon=1e-8,travel=phase(b-a),past=phase(b-at+epsilon);
  return travel<.72&&past<travel ? dt*Math.max(0,past-epsilon)/travel : -1;
}

/** A narrow, broken capillary ridge. V repeats continuously along each
 * ribbon, U fades out at both edges. No per-frame painting or image fetch. */
function foamMap(light:boolean){
  const w=light?32:64,h=light?64:128,pixels=new Uint8Array(w*h*4);
  const random=rng(2397);
  for(let j=0;j<h;j++){
    const v=(j+.5)/h*tau;
    const offset=.081*Math.sin(v*3)+.049*Math.cos(v*7)+.021*Math.sin(v*17);
    for(let i=0;i<w;i++){
      const u=(i+.5)/w;
      const d=u-.5+offset+.027*Math.sin(22*u+11*v);
      const island=.5+.24*Math.sin(7*v+9*u)+.15*Math.sin(12*v-23*u)+.11*Math.cos(31*v+u);
      const bubbles=.29+.71*random()**1.65;
      const edge=.46*(1-smooth(Math.abs(d),.015,.25))+
        .34*(1-smooth(Math.abs(d-.16),.005,.058))+
        .18*(1-smooth(Math.abs(d+.21),.01,.16));
      const dense=(.35+island)*(.33+bubbles)*edge*Math.sin(Math.PI*u);
      const k=4*(j*w+i);
      pixels[k]=170+72*bubbles;pixels[k+1]=206+48*bubbles;pixels[k+2]=203+43*bubbles;
      pixels[k+3]=Math.round(sat(dense)*255);
    }
  }
  const map=new THREE.DataTexture(pixels,w,h);
  map.colorSpace=THREE.SRGBColorSpace;map.wrapT=THREE.RepeatWrapping;
  map.magFilter=THREE.LinearFilter;map.minFilter=THREE.LinearMipmapLinearFilter;
  map.generateMipmaps=true;map.needsUpdate=true;
  return map;
}

/** The short wake and all broken crests share one draw. The surface
 * underneath supplies the normal and reflection response. */
function foamBatch(scene:THREE.Scene,terrain:Terrain,sample:WaveSample,light:boolean,rows:number){
  const tint=lakeTint(scene),map=foamMap(light);
  const geo=new THREE.BufferGeometry();
  const xyz=new THREE.BufferAttribute(new Float32Array(rows*9),3).setUsage(THREE.DynamicDrawUsage);
  const uv=new THREE.BufferAttribute(new Float32Array(rows*6),2).setUsage(THREE.DynamicDrawUsage);
  const rgba=new THREE.BufferAttribute(new Uint8Array(rows*12),4,true).setUsage(THREE.DynamicDrawUsage);
  const indices=new THREE.BufferAttribute(new Uint16Array(rows*12),1).setUsage(THREE.DynamicDrawUsage);
  geo.setAttribute('position',xyz);geo.setAttribute('uv',uv);geo.setAttribute('color',rgba);geo.setIndex(indices);
  const {material:mat,draw}=wakeSurface(geo,map);
  geo.setDrawRange(0,0);
  const mesh=new THREE.Mesh(geo,mat);
  mesh.name='Espuma das braçadas';mesh.visible=false;mesh.renderOrder=4;mesh.frustumCulled=false;
  scene.add(mesh);
  let n=0,elements=0,t=0;
  function relight(){
    // The water tint also follows the photo tool while the simulation is paused.
    if(tint)mat.color.setRGB(Math.min(1.22,.021+tint.r*6.2),Math.min(1,.033+tint.g*4.35),Math.min(1,.042+tint.b*3.2));
  }
  function begin(time:number){n=0;elements=0;t=time;}
  function row(first:boolean,x:number,z:number,dx:number,dz:number,rise:number,opacity:number,v:number){
    // Three surface samples let a thin sheet lift at its crest while
    // both edges keep following the very same triangle as the lake.
    for(let k=-1;k<=1;k++){
      const px=x+dx*k,pz=z+dz*k,y=sample(px,pz,t);
      const depth=Math.min(y,0)-terrain.heightAt(px,pz);
      const wet=smooth(depth,.002,.055);
      xyz.setXYZ(n,px,y+.009+(k===0?rise*wet:0),pz);
      uv.setXY(n,(k+1)*.5,v);
      const c=k===0?1:.72;
      rgba.setXYZW(n,c,c,c,sat(opacity*wet));
      if(!first&&k!==-1){
        indices.setXYZ(elements,n-4,n-3,n-1);
        indices.setXYZ(elements+3,n-1,n-3,n);
        elements+=6;
      }
      n++;
    }
  }
  function finish(){
    draw(elements);mesh.visible=elements>0;
    if(!mesh.visible)return;
    xyz.needsUpdate=uv.needsUpdate=rgba.needsUpdate=true;
  }
  return {row,begin,finish,relight,mesh,
    dispose(){mesh.removeFromParent();map.dispose();mat.dispose();geo.dispose();}};
}

/** Small 3D drops aligned with their instantaneous velocity. Exact solution
 * of dv/dt = -kv - g keeps the same arc at 15 and 120 Hz. */
function sprayPool(scene:THREE.Scene,terrain:Terrain,sample:WaveSample,light:boolean){
  const capacity=light?24:66,random=rng(10431);
  const items=Array.from({length:capacity},()=>({birth:0,x:0,y:0,z:0,vx:0,vy:0,vz:0,r:0,drag:1}));
  const geo=new THREE.OctahedronGeometry(1);
  const mat=new THREE.MeshStandardMaterial({color:0xc9e3e2,roughness:.16,metalness:.08,transparent:true,opacity:.67,depthWrite:false});
  const mesh=new THREE.InstancedMesh(geo,mat,capacity);
  mesh.name='Gotas do lago';mesh.renderOrder=5;mesh.visible=false;mesh.count=0;
  mesh.frustumCulled=false;mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);scene.add(mesh);
  const tmp=new THREE.Object3D(),up=new THREE.Vector3(0,1,0),velocity=new THREE.Vector3();
  let next=0,emitted=0,peak=0;
  function burst(x:number,z:number,angle:number,span:number,strength:number,entry:boolean,age:number,t:number,now:number){
    const count=Math.round((light?.39:1)*(entry?3+52*strength:1+10*strength));
    for(let i=0;i<count;i++){
      const yaw=angle+(random()-.5)*span,dx=Math.sin(yaw),dz=-Math.cos(yaw);
      const width=entry?.13+.16*random():.025+.069*random();
      const px=x+dx*width,pz=z+dz*width;
      if(terrain.heightAt(px,pz)>=0)continue;
      const p=items[next];
      next=(next+1)%capacity;emitted++;
      p.x=px;p.z=pz;p.y=sample(px,pz,t-age)+.014;p.birth=now-age;
      const speed=(.48+random()*1.48)*(.33+strength);
      p.vx=dx*speed;p.vz=dz*speed;p.vy=(.61+random()*.55)*(.53+(entry?3.5:2.42)*strength);
      p.r=(.004+.011*random())*(.68+.8*strength);p.drag=.39+.008/p.r;
    }
  }
  function step(now:number,t:number){
    let count=0;
    peak=0;
    for(const p of items){
      if(!p.r)continue;
      const age=now-p.birth;
      const decay=Math.exp(-age*p.drag),travel=(1-decay)/p.drag,g=9.81/p.drag;
      const x=p.x+p.vx*travel,z=p.z+p.vz*travel,y=p.y+(p.vy+g)*travel-g*age;
      if(y<=sample(x,z,t)||y<=terrain.heightAt(x,z)||age>=1){p.r=0;continue;}
      velocity.set(p.vx*decay,(p.vy+g)*decay-g,p.vz*decay);
      const stretch=1+Math.min(2.4,velocity.length()*.54);
      const r=p.r/Math.sqrt(stretch);
      tmp.position.set(x,y,z);tmp.quaternion.setFromUnitVectors(up,velocity.normalize());
      tmp.scale.set(r,p.r*stretch,r);tmp.updateMatrix();
      mesh.setMatrixAt(count++,tmp.matrix);
      peak=Math.max(peak,y);
    }
    mesh.count=count;mesh.visible=count>0;
    if(count)mesh.instanceMatrix.needsUpdate=true;
  }
  function clear(){for(const p of items)p.r=0;mesh.visible=false;mesh.count=peak=0;}
  return {burst,step,clear,mesh,capacity,get emitted(){return emitted;},get peak(){return peak;},
    dispose(){mesh.removeFromParent();mesh.dispose();geo.dispose();mat.dispose();}};
}

type Contact='entry'|'step'|'hand'|'kick'|'stone';

/** Call after lake.update and the final rig pose. The mixer may be absent
 * in a diagnostic scene. The fallback then follows the authored limb paths
 * in player-local metres. No mesh is cloned from the animated character. */
export function createSwimWake(scene:THREE.Scene,terrain:Terrain,light:boolean,reduced:boolean,root?:THREE.Group){
  const lake=lakeContacts(scene),sample=lakeSampler(terrain,light),random=rng(7139);
  const segments=light?12:24,capacity=light?6:10,history=light?14:26;
  const foam=foamBatch(scene,terrain,sample,light,(segments+1)*capacity+2*history);
  const spray=reduced?null:sprayPool(scene,terrain,sample,light);
  const rings=Array.from({length:capacity},()=>({
    x:0,z:0,dir:0,span:0,birth:0,life:0,power:0,seed:0,entry:false,stone:false,
  }));
  const trail=Array.from({length:history},()=>({x:0,z:0,fx:0,fz:0,power:0,time:0,distance:0}));
  const limbs=signs.map(side=>{
    function find(name:string){
      const bone=(side<0?'Left':'Right')+name;
      return root?.getObjectByName('mixamorig'+bone)??root?.getObjectByName('mixamorig:'+bone);
    }
    return {side,hand:find('HandMiddle1')??find('Hand'),toe:find('ToeBase')??find('Foot'),
      finger:new THREE.Vector3(),lastFinger:new THREE.Vector3(),foot:new THREE.Vector3(),lastFoot:new THREE.Vector3()};
  });
  const tip=new THREE.Vector3();
  const last={valid:false,x:0,z:0,heading:0,wet:false,swimming:false,stroke:0,foot:0,power:0,time:0};
  let now=0,t=0,walk=0,ringIndex=0,active=0,disposed=false,lastEntry=-10;
  let head=0,length=0,nextSample=0,distance=0;
  let steps=0,strokes=0,kicks=0,splashes=0,skips=0,contacts=0,pending=false;

  function clear(){
    for(const ring of rings)ring.life=0;
    lake?.clear();foam.begin(t);foam.finish();spray?.clear();
    pending=last.valid=false;active=length=head=ringIndex=distance=last.power=0;lastEntry=-10;
  }

  function emit(kind:Contact,x:number,z:number,dir:number,strength:number,age:number,throwDrops:boolean){
    const entry=kind==='entry',stone=kind==='stone';
    // A pebble can displace a film too shallow for a full footfall.
    const power=sat(strength)*smooth(-terrain.heightAt(x,z),0,stone?.025:.075)*(reduced?.48:1);
    if(!(power>=.017))return false;
    const span=entry||stone?tau:kind==='step'?4.6:kind==='hand'?3.36:2.63;
    const ring=rings[ringIndex];
    ringIndex=(ringIndex+1)%capacity;contacts++;
    ring.x=x;ring.z=z;ring.dir=dir;ring.span=span;ring.power=power;
    ring.birth=now-age;ring.life=(entry?1.08:stone?.39:.58)+.59*power;
    ring.seed=random()*tau;ring.entry=entry;ring.stone=stone;pending=true;
    // The submerged kick disturbs the surface without launching spray.
    lake?.strike(x,z,power,age,kind==='step');
    if(throwDrops&&power>.12)spray?.burst(x,z,dir,stone?2.3:span,power,entry,age,lake?.time??t,now);
    return true;
  }

  /** A skipping stone strikes the same water even when the thrower is dry. */
  function skip(x:number,z:number,strength=1,heading=0){
    if(disposed||!Number.isFinite(x+z+strength+heading)||strength<=0||!terrain.inside(x,z))return false;
    if(!emit('stone',x,z,heading,.13+.45*sat(strength),0,true))return false;
    skips++;return true;
  }

  function drawRings(){
    active=0;
    for(const ring of rings){
      const age=now-ring.birth;
      if(age>=ring.life)continue;
      active++;
      const k=age/ring.life;
      const radius=(ring.entry?.23:ring.stone?.035:.074)+age*(.87+.65*ring.power)/(1+.37*age);
      const alpha=Math.min(1,1.48*ring.power*(1-k)**1.42);
      const width=(ring.entry?.23:ring.stone?.064:.115)+.15*k;
      const crown=reduced?0:Math.max(0,((ring.entry?1.88:.74)*ring.power-4.905*age)*age);
      for(let j=0;j<=segments;j++){
        const u=j/segments,a=ring.dir+ring.span*(u-.5);
        const chop=.58*Math.sin(a*4+ring.seed)+.28*Math.cos(a*7-ring.seed)+.14*Math.sin(a*10+2*k);
        const rough=radius*(1+chop*.153);
        const dx=Math.sin(a),dz=-Math.cos(a);
        const fade=ring.entry||ring.stone?1:smooth(Math.min(u,1-u),0,.17);
        const lift=(.009*ring.power+crown)*(.91+.86*chop);
        const band=Math.min(width,rough*.96);
        foam.row(j===0,ring.x+rough*dx,ring.z+rough*dz,dx*band,dz*band,lift,
          alpha*fade,ring.seed+u*(ring.entry?4:2)+.13*age);
      }
    }
  }

  // Fixed-time samples survive both slow frames and changes of heading.
  // Foam already in the lake stays behind when the swimmer turns away.
  const life=1.52,interval=life/(history-1);
  function trace(p:SwimWakeState,power:number,dt:number,travel:number){
    if(!last.wet||!last.valid)nextSample=now;
    const dyaw=turn(p.heading-last.heading);
    for(;nextSample<=now;nextSample+=interval){
      const k=sat(1-(now-nextSample)/dt);
      const yaw=last.heading+dyaw*k;
      const point=trail[head];
      point.fx=Math.sin(yaw);point.fz=-Math.cos(yaw);
      point.x=last.x+(p.x-last.x)*k;point.z=last.z+(p.z-last.z)*k;
      point.distance=distance+k*travel;point.time=nextSample;
      point.power=last.power+(power-last.power)*k;
      head=(head+1)%history;length=Math.min(history,length+1);
    }
    distance+=travel;
  }
  function drawTrail(){
    if(length&&now-trail[(head+history-1)%history].time>=life)length=0;
    for(const sign of signs){
      let previous:typeof trail[number]|undefined;
      for(let j=1;j<=length;j++){
        const q=trail[(head+history-j)%history],age=now-q.time;
        if(age>=life)break;
        const opacity=q.power*(1-age/life)**1.48*smooth(age,0,.13);
        const spread=sign*(.16+.47*age+.032*Math.sin(9*q.distance+sign+age));
        const width=Math.min(.139+.127*q.power+.13*age,Math.abs(spread));
        const x=q.x-q.fz*spread,z=q.z+q.fx*spread;
        const cut=!previous||previous.time-q.time>1.5*interval||previous.fx*q.fx+previous.fz*q.fz<.3;
        foam.row(cut,x,z,-q.fz*width,q.fx*width,.011*opacity,opacity,q.distance*1.16+.14*age+sign*.28);
        previous=q;
      }
    }
  }

  function limbContact(p:SwimWakeState,limb:typeof limbs[number],kind:'step'|'hand'|'kick',age:number,dt:number){
    const side=limb.side,node=kind==='hand'?limb.hand:limb.toe;
    const gain=smooth(p.speed,.05,1.73);
    const forward=kind==='hand'?.43+.19*gain:kind==='kick'?-.89:.13;
    const across=side*(kind==='hand'?.49:kind==='kick'?.23:.12);
    const fx=Math.sin(p.heading),fz=-Math.cos(p.heading);
    const k=age/dt,px=p.x+(last.x-p.x)*k,pz=p.z+(last.z-p.z)*k;
    let x=px+forward*fx-across*fz,z=pz+forward*fz+across*fx;
    let sprayAllowed=(kind==='hand'&&gain>.045)||(kind==='step'&&p.depth<.47);
    if(node){
      // A slow display may already show the hands underwater. Interpolate
      // the previous and current solved positions to the time of contact.
      if(kind==='hand')tip.lerpVectors(limb.finger,limb.lastFinger,k);
      else tip.lerpVectors(limb.foot,limb.lastFoot,k);
      const dx=tip.x-px,dz=tip.z-pz;
      if(dx*dx+dz*dz<2.25){
        const along=kind==='step'?1-.61*smooth(p.depth,.15,.9):1;
        x=px+along*dx;z=pz+along*dz;
        if(kind==='hand'&&tip.y<sample(x,z,t-age)-.24)sprayAllowed=false;
      }
    }
    const yaw=p.heading+(kind==='hand'?side*1.64:kind==='kick'?Math.PI-side*.59:side*.64);
    const force=kind==='hand'?(.15+.49*gain)*p.swim:kind==='kick'?.34*gain*p.swim:
      (.17+.48*gain)*(1-.44*smooth(p.depth,.43,1.03));
    return emit(kind,x,z,yaw,force,age,sprayAllowed);
  }

  function update(dt:number,p:SwimWakeState){
    if(disposed)return;
    foam.relight();
    if(!Number.isFinite(dt+p.x+p.z+p.heading+p.speed+p.depth+p.swim+p.stroke+p.splash+(p.walkTime??0))||dt>.35){
      clear();return;
    }
    if(dt<=0)return;
    now+=dt;t=lake?.time??now;
    let travel=last.valid?Math.hypot(p.x-last.x,p.z-last.z):0;
    if(travel>Math.max(1.8,dt*10)||t<last.time){
      clear();travel=0;
    }
    const wet=p.wet&&p.depth>0&&terrain.heightAt(p.x,p.z)<0;
    const swimming=wet&&p.swim>.45;
    if(wet)for(const limb of limbs){
      if(swimming&&limb.hand){
        limb.lastFinger.copy(limb.finger);limb.hand.getWorldPosition(limb.finger);
      }
      if(limb.toe){
        limb.lastFoot.copy(limb.foot);limb.toe.getWorldPosition(limb.foot);
      }
    }
    walk=p.walkTime??walk+cadence(p.speed)*dt;
    const foot=phase((walk-.256)/STRIDE_SECONDS),stroke=phase(p.stroke/tau);
    if(p.splash>0&&now-lastEntry>.23){
      if(wet&&p.kick){
        // The impulse is aft along the swimmer's axis. A boost never
        // produces the falling body's circular crown around the head.
        const angle=p.heading+Math.PI;
        if(emit('kick',p.x+.58*Math.sin(angle),p.z-.58*Math.cos(angle),angle,.68,0,true)){
          lastEntry=now;kicks++;
        }
      }else if(emit('entry',p.x,p.z,p.heading,.1+.9*p.splash,0,true)){
        lastEntry=now;splashes++;
      }
    }
    const moving=travel>dt*.08&&p.speed>.08;
    if(wet&&last.valid&&last.wet&&now-lastEntry>.12){
      if(swimming&&last.swimming){
        const hands=crossing(last.stroke,stroke,.22,dt),feet=crossing(last.stroke,stroke,.75,dt);
        // Contact starts just before peak arm extension at pi/2.
        if(hands>=0){
          let hit=false;
          for(const limb of limbs)if(limbContact(p,limb,'hand',hands,dt))hit=true;
          if(hit)strokes++;
        }
        if(feet>=0&&moving){
          let hit=false;
          for(const limb of limbs)if(limbContact(p,limb,'kick',feet,dt))hit=true;
          if(hit)kicks++;
        }
      }else if(!swimming&&!last.swimming&&moving){
        for(const limb of limbs){
          const age=crossing(last.foot,foot,limb.side<0?.5:0,dt);
          if(age>=0&&limbContact(p,limb,'step',age,dt))steps++;
        }
      }
    }
    const power=wet&&moving?smooth(p.speed,.06,1.61)*smooth(p.depth,.21,.83)*(.38+.62*p.swim)*(reduced?.42:1):0;
    if(power>0||last.power>0){
      if(!last.power)nextSample=now;
      trace(p,power,dt,travel);
    }
    last.valid=true;last.x=p.x;last.z=p.z;last.heading=p.heading;last.foot=foot;
    last.wet=wet;last.swimming=swimming;last.stroke=stroke;last.power=power;last.time=t;
    if(!pending&&!active&&!length&&!spray?.mesh.visible)return;
    pending=false;
    foam.begin(t);drawRings();drawTrail();foam.finish();spray?.step(now,t);
  }
  function diagnostics(){
    return {steps,strokes,kicks,splashes,skips,contacts,active,capacity,history,length,
      droplets:spray?.mesh.count??0,dropsEmitted:spray?.emitted??0,peak:spray?.peak??0,
      dropCapacity:spray?.capacity??0,batches:Number(foam.mesh.visible)+Number(!!spray?.mesh.visible),
      triangles:foam.mesh.geometry.drawRange.count/3+(spray?.mesh.count??0)*8,
      recent:rings.filter(r=>now-r.birth<r.life).map(r=>({x:r.x,z:r.z,age:now-r.birth,power:r.power})),
    };
  }
  function dispose(){
    if(disposed)return;
    disposed=true;clear();foam.dispose();spray?.dispose();
  }
  return {update,skip,diagnostics,dispose};
}
