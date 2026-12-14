import {Vector3,type BufferGeometry,type InstancedMesh,type Object3D} from 'three/webgpu';

type Ray=(a:Vector3,b:Vector3,radius:number)=>number;
type Bark={x:number;y:number;z:number;r:number};
const clamp=(v:number)=>Math.max(0,Math.min(1,v));
const ease=(v:number)=>{v=clamp(v);return v*v*(3-2*v);};

// Each branch from grove-shapes is a stack of closed rings. Bound each
// adjoining pair by one ball containing both rings and their triangles.
// Reuse the result across all instances, including the regional stands.
// Omit the thin twigs and frond ribs. They should not drive the camera.
function bark(geometry:BufferGeometry){
  const index=geometry.index,points=geometry.attributes.position;
  const out:Bark[]=[];
  if(!index||!points)return out;
  for(let i=0;i+5<index.count;){
    const start=index.getX(i),stride=index.getX(i+5)-start,n=stride-1;
    if(n<3||i+n*6>index.count||start+2*stride>points.count)break;
    i+=n*6;
    if(n<5)continue;
    let x=0,y=0,z=0,r2=0;
    for(let ring=0;ring<2;ring++)for(let k=0;k<n;k++){
      const j=start+ring*stride+k;
      x+=points.getX(j);y+=points.getY(j);z+=points.getZ(j);
    }
    x/=2*n;y/=2*n;z/=2*n;
    for(let j=start;j<start+stride*2;j++)
      r2=Math.max(r2,(points.getX(j)-x)**2+(points.getY(j)-y)**2+(points.getZ(j)-z)**2);
    out.push({x,y,z,r:Math.sqrt(r2)});
  }
  return out;
}

/** Final pass on an exterior, free follow boom. Eye is the only output.
 * Create once after both groves. The two renderers use world-space instance
 * matrices and can repack their near slots whenever the viewpoint moves. */
export function groveCamera(scene:Object3D,treeBlocked:(x:number,z:number,radius:number)=>boolean,
    ray:Ray,floor:(x:number,z:number)=>number,inside:(x:number,z:number)=>boolean){
  const cache=new Map<BufferGeometry,Bark[]>(),layers:{mesh:InstancedMesh;wood:Bark[]}[]=[];
  scene.traverse(node=>{
    const mesh=node as InstancedMesh;
    if(!mesh.isInstancedMesh||mesh.geometry.name!=='olive-wood-detail'&&mesh.geometry.name!=='palm-wood-detail')return;
    const wood=cache.get(mesh.geometry)??bark(mesh.geometry);
    cache.set(mesh.geometry,wood);layers.push({mesh,wood});
  });
  const balls:Bark[]=[],prior=new Vector3(),before=new Vector3(),wanted=new Vector3();
  const axis=new Vector3(),right=new Vector3(),probe=new Vector3(),choice=new Vector3(),origin=new Vector3();
  let count=0,ready=false,active=false,loss=0,shift=0,side=0,relief=0;

  function reset(){ready=active=false;loss=shift=side=relief=0;}
  function collect(head:Vector3,eye:Vector3,aim:Vector3){
    count=0;
    const dx=eye.x-head.x,dz=eye.z-head.z,len=Math.sqrt(dx*dx+dz*dz);
    // Avoid the village index's whole-map fallback for radii above 5 m.
    const tests=Math.max(1,Math.ceil(len/4.8));
    let near=false;
    for(let i=0;i<tests;i++){
      const u=(i+.5)/tests;
      if(treeBlocked(head.x+dx*u,head.z+dz*u,2.58+.5*len/tests)){near=true;break;}
    }
    if(!near)return;
    const x=head.x+dx*.5,z=head.z+dz*.5,extent=(len*.5+4.25)**2;
    const low=Math.min(eye.y,head.y,aim.y)-1.1,high=Math.max(eye.y,head.y+2.45)+1;
    for(const {mesh,wood} of layers){
      if(!mesh.visible||!mesh.count)continue;
      const m=mesh.instanceMatrix.array;
      for(let i=0;i<mesh.count*16;i+=16){
        const cx=m[i+12],cy=m[i+13],cz=m[i+14];
        if((cx-x)**2+(cz-z)**2>extent)continue;
        const a=m[i],b=m[i+2],h=m[i+5],c=m[i+8],d=m[i+10];
        const scale=Math.max(h,Math.sqrt(a*a+b*b),Math.sqrt(c*c+d*d));
        for(const p of wood){
          const y=cy+h*p.y;
          if(y<low||y>high)continue;
          const q=balls[count]??(balls[count]={x:0,y:0,z:0,r:0});
          q.x=cx+a*p.x+c*p.z;q.y=y;q.z=cz+b*p.x+d*p.z;q.r=p.r*scale;
          count++;
        }
      }
    }
  }

  // A conservative near-plane test and a wider soft boundary. A grazing
  // branch should start easing the eye before bark reaches the lens.
  function clearance(a:Vector3,b:Vector3,pad:number){
    const x=b.x-a.x,y=b.y-a.y,z=b.z-a.z,n=Math.max(.01,Math.sqrt(x*x+y*y+z*z));
    let limit=n;
    for(let i=0;i<count;i++){
      const p=balls[i],dx=p.x-a.x,dy=p.y-a.y,dz=p.z-a.z;
      const s=(x*dx+y*dy+z*dz)/n,r=p.r+pad;
      if(s<=0||s>n+r)continue;
      const d2=Math.max(0,dx*dx+dy*dy+dz*dz-s*s);
      if(d2>(r+.64)**2)continue;
      const fade=ease((Math.sqrt(d2)-r)/(.64*Math.min(1,s/.67)));
      limit=Math.min(limit,s-r+(n-s+r)*fade);
    }
    return clamp(limit/n);
  }
  function trace(head:Vector3,aim:Vector3,eye:Vector3){
    const a=clearance(head,eye,.205);
    return aim===head?a:Math.min(a,clearance(aim,eye,.14));
  }

  function crosses(a:Vector3,b:Vector3){
    const x=b.x-a.x,y=b.y-a.y,z=b.z-a.z,n2=x*x+y*y+z*z;
    for(let i=0;i<count;i++){
      const p=balls[i],dx=p.x-a.x,dy=p.y-a.y,dz=p.z-a.z;
      const u=clamp((x*dx+y*dy+z*dz)/Math.max(n2,.0001));
      if((dx-u*x)**2+(dy-u*y)**2+(dz-u*z)**2<(p.r+.14)**2)return true;
    }
    return false;
  }
  function update(head:Vector3,eye:Vector3,dt:number,enabled=true,aim=head){
    const n=eye.distanceTo(head);
    if(!enabled||n<1.1||!Number.isFinite(n)||n>12){reset();return false;}
    if(before.distanceToSquared(head)>9||wanted.distanceToSquared(eye)>12)reset();
    if(ready&&dt<=0){eye.copy(prior);return active;}
    // Do not spend the branch-correction speed limit on manual yaw.
    // The original eye may sweep several metres around the rider before
    // a corner hands control back to the unobstructed street camera.
    let swing=0;
    if(ready){
      const x=wanted.x-before.x,z=wanted.z-before.z;
      const u=eye.x-head.x,v=eye.z-head.z;
      const arc=Math.abs(x*v-z*u)/Math.sqrt(Math.max(.001,x*x+z*z,u*u+v*v));
      swing=Math.max(0,arc-7.5*dt);
    }
    wanted.copy(eye);before.copy(head);
    collect(head,eye,aim);
    const straight=count?trace(head,aim,eye):1;
    if(straight===1&&!loss&&!shift&&!relief&&(!active||prior.distanceToSquared(eye)<.16)){
      active=false;ready=true;prior.copy(eye);return false;
    }
    axis.subVectors(eye,head).normalize();
    right.set(axis.z,0,-axis.x).normalize();
    // A small change of shoulder can preserve the rider's full silhouette.
    // Hold its sign throughout a pass instead of chasing alternate limbs.
    const width=ease((n-n*straight)/2.7);
    let best=n*straight,want=0;
    if(width>.001){
      const step=width*2;
      for(let i=0;i<(side?1:2);i++){
        const sign=(i===0?1:-1)*(side||1),delta=sign*step;
        probe.copy(axis).multiplyScalar(n).addScaledVector(right,delta).normalize().multiplyScalar(n).add(head);
        const score=n*trace(head,aim,probe)-step*.32;
        if(score<=best||inside(probe.x,probe.z)||probe.y<floor(probe.x,probe.z)||ray(head,probe,.16)<1)continue;
        best=score;want=delta;
      }
    }
    if(want)side=Math.sign(want);
    const gain=ready?1-Math.exp(-8*dt):1;
    shift+=(want-shift)*gain;
    if(Math.abs(shift)<.002)shift=0;
    if(!shift&&!want)side=0;
    if(shift){
      probe.copy(axis).multiplyScalar(n).addScaledVector(right,shift).normalize().multiplyScalar(n).add(head);
      if(!inside(probe.x,probe.z)&&probe.y>=floor(probe.x,probe.z)&&ray(head,probe,.16)===1)
        axis.subVectors(probe,head).normalize();
      else shift=side=0;
    }
    probe.copy(head).addScaledVector(axis,n);
    const goal=n*(1-(shift?trace(head,aim,probe):straight));
    // Begin moving inward sooner when a fast pan shortens the time to contact.
    loss+=(goal-loss)*(ready?1-Math.exp(-(goal>loss?14*dt+.5*swing:5.5*dt)):1);
    if(loss<.001)loss=0;
    const length=Math.max(.64,n-loss);
    choice.copy(head).addScaledVector(axis,length);
    // A tree beside the player leaves little room to move back. Match
    // the rising exterior camera, subject to the actual roof/wall rays.
    const up=ease((3.05-length)/2.55)*1.76*ease(loss/.56);
    relief+=(up-relief)*(ready?1-Math.exp(-13*dt):1);
    if(relief<.002)relief=0;
    choice.y=Math.max(floor(choice.x,choice.z),choice.y+relief);
    openView(head,aim);
    avoidBark(head,dt,swing);
    // Keep the same architectural sweep as the base camera. A wall or
    // closed doorway always takes priority over an optional shoulder.
    if(!safe(head,choice)){
      choice.lerpVectors(head,eye,length/n);
      choice.y=Math.max(floor(choice.x,choice.z),choice.y);
      if(!safe(head,choice)){
        choice.copy(eye);
        // A branch correction can leave the previous eye on the far
        // side of a corner. Retract along the clear ray before turning.
        if(ready&&prior.distanceToSquared(eye)>.09&&ray(prior,eye,.02)<1){
          for(let i=1;i<=4;i++){
            probe.lerpVectors(prior,head,i*.19);
            if(safe(head,probe)&&ray(probe,eye,.02)===1){choice.copy(probe);break;}
          }
        }
      }
    }
    eye.copy(choice);
    prior.copy(eye);ready=true;
    active=!wanted.equals(eye);
    return active;
  }

  function safe(head:Vector3,p:Vector3){
    if(p.distanceToSquared(head)<.81||inside(p.x,p.z))return false;
    // The desired eye can stand above a different hillside than the inset.
    let y=Math.max(p.y,floor(p.x,p.z));
    for(let i=1;i<4;i++){
      const u=i*.25;
      const ground=floor(head.x+(p.x-head.x)*u,head.z+(p.z-head.z)*u)-.2;
      y=Math.max(y,head.y+(ground-head.y)/u);
    }
    p.y=y;
    return ray(head,p,.16)===1&&(!ready||prior.distanceToSquared(p)<.09||ray(prior,p,.02)===1);
  }

  // Project the largest overlap off the line of sight. Iteration is
  // bounded even when the rider stands right beneath a fork.
  function openView(head:Vector3,aim:Vector3){
    origin.lerpVectors(head,aim,.5);
    for(let iteration=0;iteration<3;iteration++){
      const ax=choice.x-origin.x,ay=choice.y-origin.y,az=choice.z-origin.z;
      const n2=ax*ax+ay*ay+az*az;
      let push=0;
      for(let i=0;i<count;i++){
        const p=balls[i],x=p.x-origin.x,y=p.y-origin.y,z=p.z-origin.z;
        const u=clamp((ax*x+ay*y+az*z)/Math.max(n2,.0001));
        if(u<.14)continue;
        const dx=u*ax-x,dy=u*ay-y,dz=u*az-z;
        const d2=dx*dx+dy*dy+dz*dz,r=p.r+.18;
        if(d2>=r*r)continue;
        const d=Math.sqrt(Math.max(.00001,d2)),change=(r-d)/Math.max(u,.4);
        if(change>push){push=change;probe.set(dx/d,dy/d,dz/d);}
      }
      if(push<.001)break;
      choice.addScaledVector(probe,push);
    }
  }

  function avoidBark(head:Vector3,dt:number,swing:number){
    if(ready){
      // Clear endpoints can straddle a trunk. Retract along the old boom
      // until a direct movement becomes possible, then ease back out.
      if(prior.distanceToSquared(choice)>.44**2&&crosses(prior,choice)){
        for(let i=1;i<=4;i++){
          probe.lerpVectors(prior,head,.21*i);
          if(probe.distanceToSquared(head)<1.34**2)break;
          if(i===4||!crosses(probe,choice)){choice.copy(probe);break;}
        }
      }
      probe.subVectors(choice,prior).clampLength(0,Math.max(dt,0)*8.5+swing);
      choice.copy(prior).add(probe);
    }
    // A sliding contact is preferable to a hard reset of the orbit.
    for(let iteration=0;iteration<8;iteration++){
      let hit=false;
      for(let i=0;i<count;i++){
        const p=balls[i],dx=choice.x-p.x,dy=choice.y-p.y,dz=choice.z-p.z;
        const d2=dx*dx+dy*dy+dz*dz,r=p.r+.188;
        if(d2>=r*r)continue;
        const push=r/Math.sqrt(Math.max(d2,.00001))-1;
        choice.x+=dx*push;choice.y+=dy*push;choice.z+=dz*push;
        hit=true;
      }
      if(!hit)break;
    }
    if(ready&&prior.distanceToSquared(choice)>(dt*9.5+swing)**2){
      probe.subVectors(choice,prior).clampLength(0,dt*9.5+swing);
      choice.copy(prior).add(probe);
    }
  }
  return {update,reset};
}
