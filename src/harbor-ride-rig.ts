import * as THREE from 'three/webgpu';
import {Surface,tau,type HarborMaterials} from './harbor-mesh.ts';
import {BERTH,type SkiffPilot} from './harbor-ride-pilot.ts';
import type {WaveSample} from './lake-surface.ts';
import type {boatPose} from './harbor-fleet.ts';
import type {Vec2} from './missions.ts';
import {rng} from './world-layout.ts';

type Pose=ReturnType<typeof boatPose>;
const sat=(x:number)=>Math.min(1,Math.max(0,x));
const smooth=THREE.MathUtils.smoothstep;
const shaftLength=3.72;
const forward=new THREE.Vector3(0,0,1);

function sweep(mats:HarborMaterials,mobile:boolean){
  const wood=new Surface();
  // Tapered haft, leather collar at the thole, and a rounded blade.
  wood.tint(0xfcc795,1.74).beam([0,0,-.103],[0,0,3.25],.027,.041,mobile?6:10);
  wood.tint(0xad6b39,1.46).beam([0,0,.714],[0,0,1.064],.039,.039);
  if(!mobile)for(const z of [.738,.761,1.012,1.034])
    wood.tint(0xecc59a,1.82).pipe(k=>[.041*Math.sin(tau*k),.041*Math.cos(tau*k),z],10,.008,.008,4);
  for(const side of [-1,1]){
    const point=(k:number,t:number):[number,number,number]=>{
      const edge=1-Math.max(0,(k-.88)/.12)**2;
      const w=.031+.094*smooth(k,.03,.44);
      return [side*(.012+.024*(1-k)*(1-t*t)),w*t*Math.sqrt(Math.max(0,edge)),2.92+k*(shaftLength-2.92)];
    };
    // Thin faces near the blade's outer edge and a thicker central spine.
    wood.tint(0xe2ac7f,1.64).patch(11,4,(k,v)=>point(k,2*v-1),.69,.23);
    const edge=(k:number,v:number)=>{
      const p=point(k,side);
      p[0]*=2*v-1;return p;
    };
    wood.tint(0xd29664,1.42).patch(11,1,edge,.69,.05);
  }
  const oar=wood.mesh(mats.wood,'Remo com pá de cedro');
  oar.visible=false;return oar;
}

function gangway(mats:HarborMaterials){
  const b=new Surface();
  for(let i=0;i<4;i++){
    const z=(i-1.5)*.196;
    b.tint(0xffd6a1,1.21+.19*(i%3)).box(0,0,z,1.23,.057,.19,0,.34*i);
    for(const side of [-1,1])
      b.tint(0x6d5141).beam([side*.424,.019,z],[side*.424,.036,z],.018);
  }
  for(const x of [-.423,.423])b.tint(0xdbb483).box(x,-.053,0,.096,.069,.86);
  const mesh=b.mesh(mats.wood,'Prancha de embarque');
  const hinge=new THREE.Group();
  hinge.position.set(23.51,.56,BERTH.z+.44);
  mesh.position.x=-.61;hinge.add(mesh);return hinge;
}

/** One dynamic strip per side, sampled in the lake's world space: an old
 * eddy stays where it formed instead of turning with the player. */
function wake(group:THREE.Group,mobile:boolean,sample:WaveSample){
  const capacity=mobile?19:37,dt=3.46/capacity;
  const count=capacity*4;
  const g=new THREE.BufferGeometry();
  const position=new THREE.BufferAttribute(new Float32Array(count*3),3).setUsage(THREE.DynamicDrawUsage);
  const colors=new THREE.BufferAttribute(new Float32Array(count*4),4).setUsage(THREE.DynamicDrawUsage);
  const uv=new THREE.BufferAttribute(new Float32Array(count*2),2).setUsage(THREE.DynamicDrawUsage);
  const ix:number[]=[];
  for(let i=4;i<count;i+=4){
    for(const j of [i,i+2])ix.push(j-4,j,j-3,j-3,j,j+1);
  }
  g.setIndex(ix);g.setAttribute('position',position);g.setAttribute('color',colors);g.setAttribute('uv',uv);
  const n=128,pixels=new Uint8Array(n*n*4),rand=rng(1197);
  for(let y=0;y<n;y++)for(let x=0;x<n;x++){
    const u=x/n,v=y/n;
    const k=u+.065*Math.sin(v*tau*2)+.058*Math.sin(v*tau*5+4*u)+.019*Math.cos(tau*16*v);
    const foam=1-smooth(Math.abs(k-.36),.015,.295);
    const fine=1-smooth(Math.abs(k-.73),.01,.124);
    const stipple=rand()**1.34;
    const density=(.59*foam+.27*fine)*(.32+.68*stipple);
    pixels.set([211,244,222,Math.round(255*density*Math.sin(u*Math.PI)**.5)],(n*y+x)*4);
  }
  const map=new THREE.DataTexture(pixels,n,n);
  map.colorSpace=THREE.SRGBColorSpace;map.generateMipmaps=true;map.wrapT=THREE.RepeatWrapping;
  map.magFilter=THREE.LinearFilter;map.minFilter=THREE.LinearMipmapLinearFilter;map.needsUpdate=true;
  const mat=new THREE.MeshBasicMaterial({map,vertexColors:true,transparent:true,depthWrite:false,side:THREE.DoubleSide});
  mat.addEventListener('dispose',()=>map.dispose());
  const mesh=new THREE.Mesh(g,mat);
  mesh.name='Ondas da esteira';mesh.visible=false;mesh.frustumCulled=false;mesh.renderOrder=4;
  mesh.material.forceSinglePass=true;group.add(mesh);
  const path=Array.from({length:capacity},()=>({x:0,z:0,fx:0,fz:0,t:0,force:0,s:0}));
  const previous={x:0,z:0,yaw:0,speed:0,t:-1,s:0};
  let start=0,length=0,next=0;
  return (pilot:SkiffPilot,p:Pose,t:number,light:number)=>{
    if(!pilot.active){length=0;previous.t=-1;mesh.visible=false;return;}
    if(previous.t<0||t<previous.t||t-previous.t>capacity*dt){
      length=0;next=t;
    }
    // Emit at fixed intervals along the measured path, even if one slow
    // frame spans several foam samples. Always take the short arc at ±π.
    const span=t-previous.t;
    const yawStep=Math.atan2(Math.sin(p.yaw-previous.yaw),Math.cos(p.yaw-previous.yaw));
    for(;next<=t;next+=dt){
      const k=span>0?(next-previous.t)/span:1;
      const yaw=previous.yaw+k*yawStep;
      const speed=previous.speed+(pilot.speed-previous.speed)*k;
      const sign=speed<0?-1:1;
      const fx=Math.cos(yaw)*sign,fz=-Math.sin(yaw)*sign;
      const x=previous.x+k*(p.x-previous.x),z=previous.z+k*(p.z-previous.z);
      const s=previous.s+k*(pilot.distance-previous.s);
      let force=sat((Math.abs(speed)-.12)/2.41);
      const last=path[start];
      // A reversal swaps both sides of the hull. Break the ribbon so no
      // diagonal stripe joins the old bow wake to the new stern wake.
      if(length&&fx*last.fx+fz*last.fz<0)last.force=force=0;
      start=(start+capacity-1)%capacity;length=Math.min(capacity,length+1);
      Object.assign(path[start],{x:x+1.24*fx,z:z+1.24*fz,fx,fz,t:next,force,s});
    }
    Object.assign(previous,{x:p.x,z:p.z,yaw:p.yaw,speed:pilot.speed,t,s:pilot.distance});
    if(length<2){mesh.visible=false;return;}
    let strengthSum=0;
    const tone=.15+1.26*light;
    for(let i=0;i<length;i++){
      const point=path[(start+i)%capacity];
      const age=t-point.t,k=sat(age/3.34);
      const opacity=point.force*(1-k)**1.39*smooth(age,0,.27);
      strengthSum+=opacity;
      const spread=.83+age*(.72+.38*point.force);
      for(const sign of [-1,1]){
        for(const edge of [0,1]){
          const at=i*4+(sign===1?2:0)+edge;
          const offset=(spread+(edge-.5)*(.59+1.6*k))*sign;
          const x=point.x-point.fz*offset,z=point.z+point.fx*offset;
          position.setXYZ(at,x,sample(x,z,t)+.026,z);
          colors.setXYZW(at,tone,tone,tone,opacity*.92);
          uv.setXY(at,edge,point.s*.33+age*.08);
        }
      }
    }
    mesh.visible=strengthSum>.011;
    g.setDrawRange(0,(length-1)*12);
    position.needsUpdate=colors.needsUpdate=uv.needsUpdate=true;
  };
}

function eddies(group:THREE.Group,sample:WaveSample,mobile:boolean){
  // Broken, oblique crests rather than a closed white contour. A single
  // local alpha texture is shared by all blade contacts on either side.
  const n=mobile?96:160,data=new Uint8Array(n*n*4),random=rng(5581);
  for(let row=0;row<n;row++)for(let col=0;col<n;col++){
    const u=2*(col+.5)/n-1,v=2*(row+.5)/n-1;
    const d=Math.hypot(u,v),a=Math.atan2(v,u);
    const r=d+.039*Math.sin(6*a+3*d)+.022*Math.cos(11*a-6*d)+.013*Math.sin(19*a);
    const crest=(rad:number,spread:number)=>Math.exp(-((r-rad)**2)/(spread*spread));
    const chop=.5+.24*Math.sin(5*a-13*d)+.13*Math.cos(12*a+4*d)+.13*Math.sin(19*a);
    const energy=(.69*crest(.755,.043)+.47*crest(.578,.063)+.32*crest(.36,.15));
    const foam=(.21+.79*random())*(.24+.76*chop);
    const light=(.28+foam*.72)*(.39+.61*chop);
    const density=energy*(.54+.46*foam)*(1-smooth(d,.82,1));
    data.set([62+168*light,98+141*light,109+123*light,255*density],(row*n+col)*4);
  }
  const map=new THREE.DataTexture(data,n,n);
  map.colorSpace=THREE.SRGBColorSpace;map.generateMipmaps=true;map.magFilter=THREE.LinearFilter;
  map.minFilter=THREE.LinearMipmapLinearFilter;map.needsUpdate=true;
  const g=new THREE.PlaneGeometry(2,2).rotateX(-Math.PI/2);
  g.addEventListener('dispose',()=>map.dispose());
  const mat=new THREE.MeshBasicMaterial({map,transparent:true,depthWrite:false,side:THREE.DoubleSide});
  mat.forceSinglePass=true;
  const pools=Array.from({length:mobile?4:8},()=>{
    const mesh=new THREE.Mesh(g,mat.clone());mesh.renderOrder=4;mesh.visible=false;mesh.name='Redemoinho do remo';
    group.add(mesh);return {mesh,begin:-20,heading:0};
  });
  mat.dispose();
  let next=0;
  return {
    emit(p:THREE.Vector3,t:number,yaw:number){
      const e=pools[next++%pools.length];
      e.begin=t;e.heading=yaw+.269*Math.sin(5.62*t);e.mesh.position.copy(p);
    },
    step(t:number,light:number){
      for(const e of pools){
        const k=sat((t-e.begin)/1.8);
        e.mesh.visible=k<1;
        if(!e.mesh.visible)continue;
        e.mesh.rotation.y=e.heading+.2*k;
        const r=.27+1.17*Math.sqrt(k);
        e.mesh.scale.set(1.17*r,1,.75*r);
        e.mesh.position.y=sample(e.mesh.position.x,e.mesh.position.z,t)+.034;
        e.mesh.material.opacity=.91*(1-k)**1.42;
        e.mesh.material.color.setScalar(.18+light*1.28);
      }
    },
  };
}

export function rowingRig(group:THREE.Group,mats:HarborMaterials,mobile:boolean,sample:WaveSample){
  const board=gangway(mats),trail=wake(group,mobile,sample),rings=eddies(group,sample,mobile);
  const rig=new THREE.Group();rig.name='Barco a remo';group.add(board,rig);
  const grips=[-1,1].map(sign=>{
    const oar=sweep(mats,mobile);
    rig.add(oar);
    return {sign,oar,wet:false,palm:new THREE.Vector3(),tip:new THREE.Vector3(),
      hand:null as THREE.Object3D|null,finger:null as THREE.Object3D|null};
  });
  const palms=grips.map(g=>g.palm);
  const pin=new THREE.Vector3(),dir=new THREE.Vector3(),finger=new THREE.Vector3(),turn=new THREE.Quaternion(),rot=new THREE.Euler();
  let rider:THREE.Group|undefined,splashes=0;
  function hands(hero:THREE.Group,pilot:SkiffPilot,p:Pose,t:number){
    if(!pilot.active)return splashes;
    if(hero!==rider){
      rider=hero;
      for(const grip of grips){
        const side=grip.sign===1?'Right':'Left';
        const node=(name:string)=>hero.getObjectByName('mixamorig'+side+name)??hero.getObjectByName('mixamorig:'+side+name)??null;
        grip.hand=node('Hand');grip.finger=node('HandMiddle1');
      }
    }
    rot.set(p.roll,p.yaw,p.pitch,'YXZ');
    for(const g of grips){
      const {sign,hand,oar,tip,palm}=g;
      // While entering the channel the quay side is too narrow to sweep.
      // Feather and stow that oar until the stern is well clear of the piles.
      const away=pilot.phase!=='launch'||pilot.elapsed>.225;
      oar.visible=!!hand&&pilot.rowing&&away&&hero.visible&&(sign===1||pilot.reach>.34);
      if(!hand||!oar.visible&&!pilot.flying){if(hero.visible)g.wet=false;continue;}
      hand.getWorldPosition(palm);
      if(g.finger)palm.lerp(g.finger.getWorldPosition(finger),.81);
      palm.y-=.031;
      if(pilot.flying){g.wet=false;continue;}
      pin.set(.97,1.332,.97*sign).multiplyScalar(BERTH.scale).applyEuler(rot);
      pin.x+=p.x;pin.y+=p.y;pin.z+=p.z;
      dir.copy(pin).sub(palm).normalize();
      oar.position.copy(palm);
      oar.quaternion.setFromUnitVectors(forward,dir);
      // Feather out of the water on each recovery.
      const feather=smooth(-Math.sin(pilot.stroke),.02,.87)*pilot.effort;
      oar.quaternion.multiply(turn.setFromAxisAngle(forward,feather*sign*1.16));
      tip.copy(palm).addScaledVector(dir,shaftLength);
      const wet=tip.y<sample(tip.x,tip.z,t);
      if(wet&&!g.wet&&pilot.effort>.25){rings.emit(tip,t,p.yaw);splashes++;}
      g.wet=wet;
    }
    return splashes;
  }
  function update(p:Vec2,light:number,pilot:SkiffPilot,pose:Pose,t:number){
    board.visible=Math.hypot(p.x-BERTH.x,p.z-BERTH.z)<(mobile?36:62);
    board.rotation.z=-.118-1.425*pilot.rampFold;
    rig.visible=pilot.rowing;
    trail(pilot,pose,t,light);
    rings.step(t,light);
  }
  return {hands,update,palms:()=>grips.every(g=>g.hand)?palms:null,snapshot:()=>({
    splashes,oars:grips.map(g=>({visible:rig.visible&&g.oar.visible,hand:g.palm.toArray(),tip:g.tip.toArray(),wet:g.wet})),
  })};
}
