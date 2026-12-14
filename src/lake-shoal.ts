import * as THREE from 'three/webgpu';
import {PIER_SITES} from './harbor-pier.ts';
import {rng} from './world-layout.ts';
import {tilapiaBatch} from './lake-tilapia.ts';

type Point={x:number;y:number;z:number};
const vector=()=>new THREE.Vector3();
const {clamp,smoothstep}=THREE.MathUtils;
const tau=2*Math.PI;
// Metres to the fish centre. A fish, including a flexed tail, fits in
// 0.125 m. Reserve water under blades and above stones and low plants.
const ceiling=-1.05,clearance=.7,reach=1.24,spacing=.27,range=8.8;
const turn=(v:number)=>Math.atan2(Math.sin(v),Math.cos(v));

/** Each school feeds around a fixed patch of water, independent of the
 * player and camera. Only recycle a patch once its last fish has faded. */
export function lakeShoal(floor:(x:number,z:number)=>number,mobile:boolean){
  const group=new THREE.Group(),schools=mobile?2:3,members=mobile?5:6,capacity=schools*members;
  group.name='Cardumes de Genesaré';group.visible=false;
  const batch=tilapiaBatch(mobile,capacity),{mesh}=batch;
  group.add(mesh);
  const stats={active:false,capacity,schools:0,visible:0,nearest:0,speed:0,
    triangles:capacity*mesh.geometry.index!.count/3,calls:0};
  const random=rng(771913),colour=new THREE.Color();
  const patches=Array.from({length:schools},(_,id)=>({
    home:vector(),id,live:false,wait:0,age:0,angle:0,rate:(id%2?1:-1)*(.32+.075*random()),
  }));
  const fish=Array.from({length:capacity},(_,i)=>{
    const local=i%members,row=Math.floor(local/2),school=patches[Math.floor(i/members)];
    colour.setRGB(.89+.2*random(),.93+.14*random(),.91+.21*random());
    mesh.setColorAt(i,colour);
    return {school,i,p:vector(),v:vector(),heading:0,pitch:0,bank:0,phase:random()*tau,
      length:.158+.075*random(),seed:random()*tau,out:(local%2?1:-1)*(.205+.06*row),
      trail:(1-row)*.52+(random()-.5)*.11,level:(random()-.5)*.44};
  });
  type Fish=typeof fish[number];
  type Patch=typeof patches[number];
  const old=vector(),swimmer=vector(),velocity=vector(),delta=vector(),ahead=vector();
  const target=vector(),desired=vector(),offset=vector(),next=vector(),start=vector();
  const matrix=new THREE.Matrix4(),orientation=new THREE.Euler(0,0,0,'YZX'),size=vector();
  let disposed=false,entry=0;

  function bottom(x:number,z:number){
    for(const pier of PIER_SITES)if(Math.abs(x-pier.x)<pier.half+.25&&z>pier.z-.25&&z<pier.z+pier.length+.25)return 0;
    // Four samples cover the animated outline on the local DEM triangles.
    return Math.max(floor(x-.14,z-.14),floor(x+.14,z-.14),floor(x-.14,z+.14),
      floor(x+.14,z+.14),floor(x,z))+clearance;
  }
  function depth(p:THREE.Vector3){
    const low=bottom(p.x,p.z);
    if(!Number.isFinite(low)||low>ceiling)return false;
    p.y=clamp(p.y,low,ceiling);
    return true;
  }
  function clear(f:Fish,p:THREE.Vector3){
    for(const other of fish)if(other!==f&&(other.school.live||other.school===f.school&&other.i<f.i)&&
      other.p.distanceToSquared(p)<spacing*spacing)return false;
    return true;
  }

  // The elliptical patrol bends at a different rate in each patch. Offset
  // the neighbours along the tangent and let their spacing breathe.
  function lane(f:Fish){
    const {home,age,angle,rate}=f.school;
    const a=angle+.061*Math.sin(f.seed+age*.65),c=Math.cos(a),s=Math.sin(a);
    const r=.96+f.out+.12*Math.sin(age*.74+f.seed),v=f.trail+.093*Math.sin(age*.5+f.seed);
    const y=.135*Math.sin(age*.8+f.seed);
    target.set(home.x+r*c-v*s,home.y+f.level+y,home.z+r*s+v*c);
    desired.set((-r*s-v*c)*rate,.108*Math.cos(age*.8+f.seed),(r*c-v*s)*rate);
  }
  function seed(patch:Patch,time:number,first:boolean){
    const moving=velocity.x**2+velocity.z**2>.12;
    const bearing=moving?Math.atan2(velocity.z,velocity.x):1.15+.17*Math.sin(time*.38);
    for(let attempt=0;attempt<12;attempt++){
      const spread=first||!moving?tau*patch.id/schools:(patch.id-(schools-1)/2)*.43;
      const a=bearing+spread+attempt*2.4;
      const radius=(first?3.6+.96*patch.id:6.85)+.22*(attempt%3);
      // At entry the chest is still just below the surface. Start the
      // feeding group lower in the water, leaving clear space overhead.
      const y=first&&swimmer.y>-.82?-1.94:swimmer.y;
      patch.home.set(swimmer.x+radius*Math.cos(a),y-.27+.51*patch.id,swimmer.z+radius*Math.sin(a));
      if(!depth(patch.home)||patches.some(o=>o.live&&o.home.distanceToSquared(patch.home)<5.8))continue;
      // A shallow shelf may fit one fish and still cut its turning circle.
      const {x,z}=patch.home;
      if(floor(x,z)>ceiling-clearance-.19||Math.max(floor(x-1.6,z),floor(x+1.6,z),
        floor(x,z-1.6),floor(x,z+1.6))>ceiling-clearance)continue;
      patch.age=0;patch.angle=a+Math.PI;
      let ok=true;
      for(const f of fish)if(f.school===patch){
        lane(f);f.p.copy(target);
        if(!depth(f.p)||!clear(f,f.p)||f.p.distanceToSquared(swimmer)<reach*reach){ok=false;break;}
        f.v.copy(desired);f.heading=Math.atan2(f.v.z,f.v.x);f.pitch=f.bank=0;
      }
      if(ok){patch.live=true;return;}
    }
    patch.wait=.55+.14*patch.id;
  }

  function steer(f:Fish,dt:number){
    lane(f);
    desired.addScaledVector(offset.subVectors(target,f.p),.93);
    // Close neighbours share a heading but keep room to turn.
    for(const other of fish){
      if(other===f||!other.school.live)continue;
      const d2=f.p.distanceToSquared(other.p);
      if(d2>1.1)continue;
      if(other.school===f.school)desired.addScaledVector(offset.subVectors(other.v,f.v),.105);
      if(d2<.31){
        const d=Math.sqrt(d2);
        desired.addScaledVector(offset.subVectors(f.p,other.p),(.56-d)*2.15/Math.max(.01,d));
      }
    }
    // Anticipate the swimmer's next stroke, leaving a channel on either
    // side. When the stroke stops, this broad pressure decays smoothly.
    offset.subVectors(f.p,swimmer);
    const u=clamp(offset.dot(ahead)/(ahead.lengthSq()+.0001),0,1);
    offset.addScaledVector(ahead,-u);
    const d=offset.length(),strength=Math.min(1,velocity.length()*.72);
    if(d<.65){
      // Resolve a head-on approach to a particular side, even on the
      // centre line where the perpendicular offset itself is zero.
      const sign=offset.x*velocity.z-offset.z*velocity.x<0?-1:1;
      offset.x+=sign*velocity.z*(.65-d)*.38;
      offset.z-=sign*velocity.x*(.65-d)*.38;
    }
    const pressure=1-smoothstep(d,1.33,1.95+strength*1.05);
    if(pressure>0)desired.addScaledVector(offset,(.84+strength*1.48)*pressure/Math.max(.12,offset.length()));
    // When the escape lane would run aground, turn along the contour
    // before the bank and the swimmer squeeze the fish into a corner.
    const {x,z}=f.p,headroom=f.p.y-clearance-floor(x,z);
    if(headroom<.95||pressure>.15){
      const gx=floor(x+.55,z)-floor(x-.55,z),gz=floor(x,z+.55)-floor(x,z-.55);
      const slope=Math.sqrt(gx*gx+gz*gz);
      if(slope>.009){
        const nx=gx/slope,nz=gz/slope;
        const bank=1-smoothstep(headroom/slope,.56,1.86);
        const across=Math.max(0,desired.x*nx+desired.z*nz+.26)*bank;
        // Keep the current side of the turn when neighbours change lanes.
        const sign=f.v.z*nx-f.v.x*nz<0?-1:1;
        const along=sign*pressure*bank*1.36;
        desired.x-=nx*across+nz*along;
        desired.z-=nz*across-nx*along;
      }
    }
    desired.clampLength(0,2.14);
    f.v.lerp(desired,1-Math.exp(-dt*(4.3+pressure*6.4)));
    f.v.y=clamp(f.v.y,-.73,.73);
  }
  function accept(f:Fish){
    if(!depth(next)||next.distanceToSquared(swimmer)<reach*reach||!clear(f,next))return false;
    f.p.copy(next);return true;
  }
  function move(f:Fish,dt:number){
    start.copy(f.p);next.copy(start).addScaledVector(f.v,dt);
    if(!accept(f)){
      f.v.multiplyScalar(.72);
      // Normally the predictive response has already opened the path.
      // If the stroke changes abruptly, project in 3D before trying a
      // horizontal exit around a neighbour or near a limiting surface.
      if(start.distanceToSquared(swimmer)<reach*reach){
        offset.subVectors(start,swimmer).setLength(reach+.003);
        next.copy(swimmer).add(offset);
        if(!accept(f)){
          const a=Math.atan2(offset.z,offset.x);
          const dy=start.y-swimmer.y,r=Math.sqrt(Math.max(0,reach*reach-dy*dy))+.003;
          for(let i=0;i<=30;i++){
            const angle=a+(i%2?-1:1)*Math.ceil(i*.5)**2*.011;
            next.set(swimmer.x+r*Math.cos(angle),start.y,swimmer.z+r*Math.sin(angle));
            if(accept(f))break;
          }
        }
      }
    }
    const dx=f.p.x-start.x,dz=f.p.z-start.z,run=Math.sqrt(dx*dx+dz*dz);
    const yaw=run>.00003?turn(Math.atan2(dz,dx)-f.heading):0;
    const bank=clamp(-yaw*.6,-.35,.35);
    const pitch=clamp(Math.atan2(f.p.y-start.y,run+.001),-.53,.53);
    f.heading+=clamp(yaw,-dt*5.8,dt*5.8);
    f.bank+=(bank-f.bank)*(1-Math.exp(-dt*6));
    f.pitch+=(pitch-f.pitch)*(1-Math.exp(-dt*8));
    f.phase=(f.phase+dt*(6.9+f.v.length()*10.4+.6*Math.sin(f.seed)))%tau;
  }

  function step(dt:number,time:number,first:boolean){
    for(const patch of patches){
      if(patch.live&&!fish.some(f=>f.school===patch&&f.p.distanceToSquared(swimmer)<range*range)){
        patch.live=false;patch.wait=.18;
      }
      if(!patch.live&&(patch.wait-=dt)<=0)seed(patch,time,first);
      if(patch.live){patch.age+=dt;patch.angle+=dt*patch.rate;}
    }
    for(const f of fish)if(f.school.live)steer(f,dt);
    for(const f of fish)if(f.school.live)move(f,dt);
  }

  function render(){
    let count=0,nearest=Infinity,speed=0;
    for(const f of fish){
      const d=f.p.distanceTo(swimmer);
      const visibility=f.school.live?smoothstep(Math.min(entry,f.school.age),0,.8)*(1-smoothstep(d,6.2,range)):0;
      if(visibility<.002){batch.fade.setX(f.i,0);continue;}
      count++;nearest=Math.min(nearest,d);
      const pace=f.v.length();speed+=pace;
      orientation.set(f.bank,-f.heading,f.pitch);
      matrix.makeRotationFromEuler(orientation).scale(size.setScalar(f.length)).setPosition(f.p);
      mesh.setMatrixAt(f.i,matrix);
      batch.animate(f.i,f.phase,Math.min(1,.54+.53*pace),Math.sin(f.seed+f.school.age*5.3),visibility);
    }
    group.visible=count>0;
    stats.visible=count;stats.calls=count?1:0;stats.nearest=count?nearest:0;stats.speed=count?speed/count:0;
    stats.schools=patches.filter(p=>p.live).length;
    if(count)batch.upload();
  }

  function update(point:Point,dt:number,time:number,active:boolean){
    if(disposed)return;
    if(!active||!Number.isFinite(point.x+point.y+point.z+dt+time)){
      if(stats.active){
        group.visible=stats.active=false;
        stats.schools=stats.visible=stats.calls=stats.nearest=stats.speed=0;
      }
      return;
    }
    if(dt<=0)return;
    const gap=delta.set(point.x-old.x,point.y-old.y,point.z-old.z).length();
    const reset=!stats.active||gap>1;
    if(reset){
      if(gap>.2||!entry)for(const patch of patches){patch.live=false;patch.wait=0;}
      old.copy(point);velocity.setScalar(0);entry=0;
    }
    stats.active=true;
    dt=Math.min(dt,.15);
    delta.set(point.x-old.x,point.y-old.y,point.z-old.z);
    velocity.lerp(ahead.copy(delta).divideScalar(dt).clampLength(0,3),1-Math.exp(-dt*7));
    ahead.copy(velocity).multiplyScalar(.67);
    const n=Math.ceil(dt*30);
    for(let j=1;j<=n;j++){
      swimmer.copy(old).addScaledVector(delta,j/n);
      step(dt/n,time,reset&&j===1);
    }
    entry+=dt;old.copy(point);render();
  }
  function dispose(){
    if(disposed)return;
    update(old,0,0,false);disposed=true;
    group.removeFromParent();group.clear();batch.dispose();
  }
  return {group,update,stats,dispose};
}
