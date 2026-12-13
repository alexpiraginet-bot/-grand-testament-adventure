import * as THREE from 'three/webgpu';
import type {FaunaAgent} from './fauna-simulation.ts';
import type {Vec2} from './missions.ts';

const X=new THREE.Vector3(1,0,0),Y=new THREE.Vector3(0,1,0),Z=new THREE.Vector3(0,0,1);
const smooth=(u:number)=>{u=Math.min(1,Math.max(0,u));return u*u*(3-2*u);};
const pulse=(u:number,peak:number,down:number,up:number)=>u<peak?smooth(1+(u-peak)/down):smooth(1-(u-peak)/up);
const angle=(v:number)=>Math.atan2(Math.sin(v),Math.cos(v));

/** Additive rig cues for the two measured R8 animal skeletons. No writes
 * to the GLB, source skeleton, skin weights, keyframes or other actors. */
export function careRig(root:THREE.Group,scene:THREE.Object3D,agent:FaunaAgent){
  const hen=agent.kind==='chicken';
  if(!hen&&agent.kind!=='donkey')return null;
  const ids=hen?['tripoRoot','bone_1','bone_6','bone_3','bone_4','tripoHead_0','bone_13','bone_14','bone_19']:
    ['tripoHead_0','tripoHead_1','tripoHead_2'];
  const nodes=ids.map(name=>scene.getObjectByName(name)??scene.getObjectByName(name.replace('tripo','tripo::')));
  if(!nodes.every(n=>(n as THREE.Bone|undefined)?.isBone))return null;
  const bones=nodes as THREE.Bone[];
  const base=bones.map(b=>({p:b.position.clone(),q:b.quaternion.clone()}));
  const rootQ=new THREE.Quaternion(),parentQ=new THREE.Quaternion(),delta=new THREE.Quaternion();
  const axis=new THREE.Vector3(),point=new THREE.Vector3(),pivot=new THREE.Vector3(0,.188,-.004);
  const inverse=new THREE.Matrix4(),previous=new THREE.Matrix4(),change=new THREE.Matrix4(),leg=new THREE.Matrix4();
  let applied=false,bend=0,attention=0,tracking=0;
  function rotate(i:number,dir:THREE.Vector3,rad:number){
    const b=bones[i];b.parent!.getWorldQuaternion(parentQ).invert();
    axis.copy(dir).applyQuaternion(rootQ).applyQuaternion(parentQ).normalize();
    b.quaternion.premultiply(delta.setFromAxisAngle(axis,rad)).normalize();
  }
  function breast(weight:number){
    // The hen's root sits below its hip. Rotate the breast around the hip
    // instead. Rebase each animated leg chain so the walk's foot contacts
    // stay exactly where the mixer put them, including at the deepest peck.
    const body=bones[0],pitch=-.82*weight;
    body.updateWorldMatrix(true,false);
    previous.copy(body.matrix);
    inverse.copy(root.matrixWorld).invert();
    point.setFromMatrixPosition(body.matrixWorld).applyMatrix4(inverse);
    point.sub(pivot).applyAxisAngle(X,pitch).add(pivot);
    point.y-=.023*weight;
    point.z+=.065*weight*(1-weight);
    body.position.copy(point.applyMatrix4(root.matrixWorld).applyMatrix4(inverse.copy(body.parent!.matrixWorld).invert()));
    rotate(0,X,pitch);
    body.updateMatrix();change.copy(body.matrix).invert().multiply(previous);
    for(const b of [bones[1],bones[2]]){
      b.updateMatrix();leg.copy(change).multiply(b.matrix);
      b.position.setFromMatrixPosition(leg);b.quaternion.setFromRotationMatrix(leg).normalize();
    }
    rotate(3,X,-1.02*weight);
    rotate(4,X,-.29*weight);
    rotate(5,X,.82*weight);
    rotate(6,Z,-.11*weight);rotate(7,Z,.11*weight);
  }
  return {
    restore(){
      if(!applied)return;
      for(let i=0;i<bones.length;i++){
        bones[i].position.copy(base[i].p);bones[i].quaternion.copy(base[i].q);
      }
      applied=false;bend=0;
    },
    apply(a:FaunaAgent,p:Vec2,dt=.1){
      for(let i=0;i<bones.length;i++){
        base[i].p.copy(bones[i].position);base[i].q.copy(bones[i].quaternion);
      }
      applied=true;
      root.getWorldQuaternion(rootQ);
      const c=a.care,u=c?.elapsed??0;
      const clock=a.time+(a.seed%140)/17;
      const focus=c?.offeredFrom??p;
      const look=c?.attentive?angle(Math.atan2(focus.x-a.x,a.z-focus.z)-a.heading):0;
      const attentive=attention=THREE.MathUtils.damp(attention,c?.attentive?1:0,7,dt);
      const gaze=tracking=THREE.MathUtils.damp(tracking,THREE.MathUtils.clamp(-look,-.33,.33),9,dt);
      const calm=c?.response==='calm'?Math.sin(u*5.7)*pulse(u,1,1,1):0;
      if(hen){
        const eating=c?.response==='grain';
        const peck=eating?Math.max(pulse(u,1.22,.30,.22),pulse(u,1.74,.28,.22),pulse(u,2.27,.29,.27)):
          !a.moving&&!c?.attentive ? .57*pulse(clock%5,2.5,.46,.38):0;
        bend=peck;
        if(peck>.0001)breast(peck);
        const tilt=attentive*.09+Math.sin(clock*2.6)*.035+calm*.15;
        rotate(3,X,tilt*(1-peck));
        rotate(4,Y,(gaze+Math.sin(clock*1.9)*.078)*(1-peck));
        rotate(5,Z,Math.cos(clock*2.1)*.065*(1-peck));
      }else{
        const drinking=c?.response==='water'?smooth((u-.45)/.65)*smooth((3.12-u)/.64):0;
        bend=drinking;
        const sway=Math.sin(clock*2.2)*.012;
        rotate(0,Y,(gaze*.62+sway)*(1-drinking));
        rotate(0,X,-.78*drinking+(.08*attentive+.105*calm+sway)*(1-drinking));
        rotate(1,X,drinking*(.39+.039*Math.sin(u*11))-.085*calm);
        rotate(1,Y,.34*gaze*(1-drinking));
        rotate(2,Z,Math.sin(clock*1.14)*.03);
        // Keep the original tail animation. The source tail shares skin
        // weights with the right hind hoof, so an extra swing moved it.
      }
    },
    bend:()=>bend,
  };
}

/** Temporary objects are generated on first use. Local dimensions match
 * the measured beak and muzzle trajectories of the two approved rigs. */
export function presentFood(parent:THREE.Group,a:FaunaAgent){
  const hen=a.kind==='chicken';
  const display=new THREE.Group();
  const geometries=new Set<THREE.BufferGeometry>(),materials=new Set<THREE.Material>();
  function add<T extends THREE.Mesh>(mesh:T){
    mesh.receiveShadow=mesh.castShadow=true;
    geometries.add(mesh.geometry);
    if(Array.isArray(mesh.material))mesh.material.forEach(m=>materials.add(m));else materials.add(mesh.material);
    display.add(mesh);return mesh;
  }
  let grains:THREE.InstancedMesh|null=null,surface:THREE.Mesh|null=null;
  const total=15;
  const conversion=new THREE.Matrix4(),grainMatrix=new THREE.Matrix4();
  if(hen){
    const wheat=new THREE.SphereGeometry(1,6,4).scale(.0043,.0038,.0086);
    const grainMaterial=new THREE.MeshStandardMaterial({color:0xf5c275,roughness:.82});
    grains=add(new THREE.InstancedMesh(wheat,grainMaterial,total));
    grains.frustumCulled=false;
    for(let i=0;i<total;i++)grains.setColorAt(i,new THREE.Color().setScalar(.64+.18*(i%3)));
  }else{
    // Wheel-thrown vessel with a rolled rim. Its centre of mass stays over
    // the foot. Water ripples and drops as the animal takes three sips.
    const shape=[[0,.003],[.099,.003],[.102,.009],[.099,.024],[.135,.105],[.159,.226],[.164,.335],
      [.159,.389],[.17,.421],[.176,.438],[.176,.445],[.169,.45],[.159,.444],[.156,.431],[.144,.39],[.136,.324],[0,.308]];
    const clay=new THREE.MeshStandardMaterial({color:0xa56940,roughness:.84});
    const slip=new THREE.MeshStandardMaterial({color:0x573624,roughness:.74});
    add(new THREE.Mesh(new THREE.LatheGeometry(shape.map(([r,y])=>new THREE.Vector2(r,y)),32),clay));
    for(const [y,radius,width] of [[.334,.165,.004],[.324,.165,.0025],[.394,.162,.003]]){
      const ring=add(new THREE.Mesh(new THREE.TorusGeometry(radius,width,5,32),slip));
      ring.rotation.x=Math.PI/2;ring.position.y=y;
    }
    for(const side of [-1,1]){
      const handle=add(new THREE.Mesh(new THREE.TorusGeometry(.046,.011,8,16,Math.PI),clay));
      handle.position.set(.151*side,.358,0);handle.rotation.z=-Math.PI*.5*side;
    }
    surface=add(new THREE.Mesh(new THREE.CircleGeometry(.151,32),new THREE.MeshStandardMaterial({
      color:0x478a9a,metalness:.16,roughness:.095,envMapIntensity:1.7
    })));
    surface.rotation.x=-Math.PI/2;
  }
  display.name=hen?'Grãos de trigo':'Vasilha de água';display.visible=false;parent.add(display);
  return {
    update(a:FaunaAgent){
      const c=a.care,p=c?.offeredFrom;
      if(!c||!p||c.elapsed<0){display.visible=false;return;}
      const u=c.elapsed;
      // Local handoff origin in the animal's scaled frame, at waist height.
      const hand=Math.max(.25,Math.min(1.65,distance(a,p)-.38)/a.scale);
      display.visible=true;
      if(grains){
        const pick=Math.floor(Math.max(0,Math.min(3,1+(u-1.22)/.525)));
        let count=0;
        for(let i=0;i<total;i++){
          const t=u-.11-.019*i;
          if(t<0||i<5*pick)continue;
          const theta=i*2.39996,r=i%5===0?.004:.03+.015*(i%5);
          const x=.029+Math.sin(theta)*r,z=-.193+Math.cos(theta)*r;
          const flight=.52+.016*(i%3),s=Math.min(1,t/flight);
          const bounce=Math.min(1,Math.max(0,(t-flight)*7));
          const y=.004+(1-s)*.98/a.scale+4.905*flight**2*s*(1-s)/a.scale+.016*Math.sin(bounce*Math.PI);
          grainMatrix.makeRotationY(theta).multiply(conversion.makeRotationX(.7*(1-s)));
          grainMatrix.setPosition(.21*(1-s)+s*x,y,-hand*(1-s)+s*z);
          grains.setMatrixAt(count++,grainMatrix);
        }
        // Zero instances on the WebGL fallback can trigger an indexed,
        // non-instanced draw during the first empty frames of the toss.
        display.visible=count>0;
        if(count){grains.count=count;grains.instanceMatrix.needsUpdate=true;}
      }else if(surface){
        const arc=1-smooth(u/.68)*smooth((c.duration-u)/.52);
        display.position.set(-.213+.26*arc,.61*arc/a.scale,-.594+arc*(.594-hand));
        surface.position.y=.436-.012*smooth((u-1.15)/1.25)+.0025*Math.sin(u*16);
      }
    },
    dispose(){
      display.removeFromParent();grains?.dispose();
      geometries.forEach(g=>g.dispose());materials.forEach(m=>m.dispose());
    }
  };
}
function distance(a:Vec2,b:Vec2){return Math.hypot(a.x-b.x,a.z-b.z);}
