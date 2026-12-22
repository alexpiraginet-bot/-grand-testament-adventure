import * as THREE from 'three/webgpu';
import {BuoyContact,type FloatContact} from './buoy-contact.ts';
import {Surface,tau,type Point3} from './harbor-mesh.ts';
import {material} from './village-geometry.ts';
import type {HouseMaps} from './facade-materials.ts';
import type {WaveSample} from './lake-surface.ts';

type Floor=(x:number,z:number)=>number;
const vec=(x=0,y=0,z=0)=>new THREE.Vector3(x,y,z);
const rising=3.6,flax=0xffdea9,saffron=0xffb238,indigo=0x3f71ff;
const contact=()=>vec(.323,.238,.036);

// Same fitted plane and heading as stoneAnchor. Share the local frame
// with the fixed hitch, without building a second copy of the stone.
function stoneFrame(floor:Floor){
  const x=-5,z=403,y=floor(x,z);
  const dx=floor(x+.5,z)-floor(x-.5,z),dz=floor(x,z+.5)-floor(x,z-.5);
  const normal=vec(-dx,1,-dz).normalize();
  const axis=vec(Math.cos(.31),0,-Math.sin(.31)).projectOnPlane(normal).normalize();
  return new THREE.Matrix4().makeBasis(axis,normal,vec().crossVectors(axis,normal)).setPosition(x,y,z);
}

/** World-space contact for the diver's fingers on the upper turn. */
export function anchorTie(floor:Floor){return contact().applyMatrix4(stoneFrame(floor));}

function hank(b:Surface,points:Point3[],n:number,r:number,sides:number,end=r){
  const curve=new THREE.CatmullRomCurve3(points.map(p=>vec(...p)));
  b.pipe(t=>curve.getPointAt(t).toArray(),n,r,end,sides,true);
}

function hitch(mobile:boolean){
  const b=new Surface(),sides=mobile?5:6;
  // A new bight through the far side of the eye, clear of the old
  // indigo whipping. Both ends disappear under the embedded stone.
  hank(b.tint(flax,4.1),[[.244,-.04,.011],[.247,.085,.015],[.259,.16,.02],
    [.291,.19,.027],[.313,.214,.033],[.323,.24,.036]],mobile?12:18,.0107,sides);
  hank(b.tint(flax,3.85),[[.448,-.045,.04],[.487,.018,.044],[.493,.073,.044],
    [.479,.13,.045],[.447,.152,.046],[.4,.166,.047],[.362,.18,.047],
    [.342,.199,.045],[.336,.223,.041],[.323,.235,.036]],mobile?17:28,.011,sides);
  b.tint(0xffce8b,4.24).pipe(t=>{
    const a=t*tau*2.65;
    return [.323+.022*Math.cos(a),.2+.034*t,.036+.015*Math.sin(a)];
  },mobile?28:42,.0075,.007,5);
  hank(b.tint(flax,3.7),[[.316,.211,.049],[.319,.231,.055],[.342,.239,.044],
    [.358,.226,.034],[.371,.199,.052]],8,.008,5,.004);
  return b;
}

const radius=.076,pitch=.0198,turns=7.0,kept=1.16;
const height=(t:number)=>-.106-t*pitch;
const spiral=(t:number):Point3=>[radius*Math.cos(t*tau),height(t),radius*Math.sin(t*tau)];

// Five pieces of bark around a cane spindle. The notched longitudinal
// seams, softened shoulders and uneven end cuts belong to this prop.
function marker(mobile:boolean){
  const b=new Surface(),sides=mobile?5:6;
  const pieces=[0,.18,.399,.577,.823,1];
  const shape=[
    [-.078,.055,.37],[-.061,.144,.54],[-.042,.178,.68],[.005,.193,.78],
    [.023,.197,.93],[.091,.198,.7],[.165,.195,.97],[.189,.185,1.04],
    [.21,.151,1.16],[.218,.086,1.22],[.211,.03,.74],
  ];
  const steps=mobile?6:9;
  for(let j=0;j<5;j++){
    const start=pieces[j],width=pieces[j+1]-start;
    const crown=.006*Math.sin(1.54*j);
    b.tint([0xffd296,0xffdfa8,0xf4be83,0xffdda6,0xffcf89][j],4.24);
    b.patch(steps,shape.length-1,(u,v)=>{
      const [h,r]=shape[Math.round(v*(shape.length-1))];
      const a=tau*(start+width*u)+.022*Math.sin(29*h);
      const bark=.003*Math.sin(13*a+9*h)+.002*Math.cos(7*a-41*h);
      const edge=u===0||u===1;
      const d=r+(edge?-.012:0)+bark*(h>.02&&h<.17?.51:1);
      const y=h+(h>.155?(edge?-.006:0)+crown+.003*Math.cos(a*17):0);
      return [d*Math.cos(a),y,-d*Math.sin(a)];
    },.44,.96,j*.171,(u,v)=>{
      const k=shape[Math.round(v*(shape.length-1))][2];
      return k*(u===0||u===1?.46:1+.14*Math.sin(u*14+j*21));
    });
  }
  // Cane neck, a dark groove at the lower lip, and a rubbed end.
  b.tint(0xffcf8e,3.36).lathe(0,0,0,[[-.291,.006],[-.29,.054],[-.284,.071],
    [-.276,.072],[-.268,.066],[-.082,.066],[-.069,.074],[.218,.041],
    [.231,.039],[.236,.032],[.236,.004]],mobile?12:18);

  // The same lengths of dyed fibre as on Cedro and the stone. The turns
  // hug the changes of radius rather than floating over a painted stripe.
  for(let j=0;j<9;j++){
    const blue=j===2||j===6;
    b.tint(blue?indigo:saffron,blue?3.65:7.48).pipe(u=>{
      const a=tau*(j+u)+.99;
      const r=.204+.002*Math.sin(13*a+.17*j)+.001*Math.cos(7*a-.7*j);
      return [r*Math.cos(a),.023+.0163*(j+u)+.0027*Math.sin(3*a+.13*j),r*Math.sin(a)];
    },mobile?18:26,blue?.0119:.0095,blue?.0119:.0095,mobile?4:5);
  }
  // Binding under the shoulder and a paired rope handle above it.
  b.tint(flax,3.35).pipe(t=>{
    const a=tau*t*2.35,r=.187+.009*t;
    return [r*Math.cos(a),-.036+.033*t,r*Math.sin(a)];
  },mobile?29:41,.0096,.0095,mobile?4:5);
  for(const side of [-1,1]){
    const p:Point3[]=[];
    for(let j=0;j<=18;j++){
      const a=Math.PI*j/18,twist=4.5*a,offset=.0093*side;
      const r=.11+offset*Math.cos(twist);
      p.push([r*Math.cos(a),.192+1.42*r*Math.sin(a),offset*Math.sin(twist)+.02*Math.cos(a)]);
    }
    hank(b.tint(side>0?flax:0xffca88,4.19),p,mobile?17:25,.0117,sides);
    b.tint(0xffbf64,4.15).pipe(t=>{
      const a=tau*t*2.9;
      return [side*.104+.022*Math.cos(a),.218+.036*t,side*.02+.017*Math.sin(a)];
    },mobile?22:32,.007,.007,4);
  }
  // Two stays run over the turns, gathering under the lower flange.
  for(const sign of [-1,1]){
    const path:Point3[]=[[.1,.217,.02],[.134,.214,.079],[.143,.187,.126],[.136,.149,.171],
      [.122,.103,.18],[.112,.067,.19],[.106,.024,.185],[.093,-.021,.169],
      [.08,-.052,.14],[.042,-.079,.058]];
    hank(b.tint(flax,4.7),path.map(([x,y,z])=>[x*sign,y,z*sign]),mobile?12:18,.0097,sides);
  }
  // Last in the index buffer, so paying out turns only shortens the draw.
  const segments=mobile?98:133,wire=mobile?4:5;
  b.tint(flax,4.15).pipe(u=>spiral(turns*u),segments,.00995,.00995,wire);
  return {b,segments,wire};
}

// The short curved part at the neck follows the last wound turn. The
// much longer free part bows under a light current. Reuse the same tube
// and transported frame across the entire transition, including pauses.
function tether(pin:THREE.Vector3,mat:THREE.Material,mobile:boolean){
  const free=mobile?14:23,n=free+6,sides=mobile?5:7;
  const b=new Surface();
  b.tint(flax,4.15).pipe(t=>[0,4*t,0],n,.01,.01,sides);
  const mesh=b.mesh(mat,'Cabo da boia',false),g=mesh.geometry;
  const pos=g.getAttribute('position') as THREE.BufferAttribute;
  const normal=g.getAttribute('normal') as THREE.BufferAttribute;
  const uv=g.getAttribute('uv') as THREE.BufferAttribute;
  for(const a of [pos,normal,uv])a.setUsage(THREE.DynamicDrawUsage);
  g.boundingSphere=new THREE.Sphere(vec(pin.x,pin.y*.5,pin.z),Math.abs(pin.y)*.5+1);
  const axis=vec(),left=vec(),other=vec(),offset=vec();
  const path=Array.from({length:n+1},()=>vec());
  const circle=Array.from({length:sides+1},(_,i)=>[Math.cos(tau*i/sides),Math.sin(tau*i/sides)]);
  function update(body:THREE.Object3D,wound:number,p:number,t:number){
    function top(i:number,r:number,angle:number,h:number){
      const a=tau*(wound+angle);
      path[n-i].set(r*Math.cos(a),h,r*Math.sin(a)).applyQuaternion(body.quaternion).add(body.position);
    }
    const h=height(wound);
    top(0,radius,0,h);
    top(1,.078,.052,h-.005);
    top(2,.086,.086,h-.018);
    top(3,.093,.108,h-.035);
    top(4,.097,.118,h-.035-(h+.302)*.33);
    top(5,.094,.122,h-.035-(h+.302)*.66);
    top(6,.084,.123,-.337);
    const end=path[free],span=pin.distanceTo(end);
    // Swell takes up the slack before pulling the line straight.
    const slack=Math.max(.004,-pin.y-.245-span);
    const bow=p*p*Math.min(.42,.64*Math.sqrt(span*slack));
    const pull=1-THREE.MathUtils.smoothstep(end.y-pin.y,.21,1.18);
    for(let j=0;j<free;j++){
      const u=j/free,k=Math.sin(Math.PI*u),a=.61+.26*Math.sin(t*.49-u);
      const q=path[j].lerpVectors(pin,end,u);
      // Round the guide on the short initial diagonal. Keep the longer
      // bow outboard of the returning swimmer's arm.
      const ease=u*(1-u)*pull;
      q.x+=ease*(end.x-pin.x)+k*(-bow*Math.cos(a)+.018*Math.sin(8*u-.83*t));
      q.z+=ease*(end.z-pin.z)+k*(bow*Math.sin(a)+.025*(1-p)+.018*Math.cos(9*u-.69*t));
    }
    left.set(1,0,0);
    let d=0;
    for(let i=0;i<=n;i++){
      const q=path[i];
      if(i)d+=path[i-1].distanceTo(q);
      axis.subVectors(path[Math.min(n,i+1)],path[Math.max(0,i-1)]).normalize();
      other.crossVectors(axis,left).normalize();left.crossVectors(other,axis);
      for(let j=0;j<=sides;j++){
        const k=i*(sides+1)+j;
        offset.copy(left).multiplyScalar(circle[j][0]).addScaledVector(other,circle[j][1]);
        normal.setXYZ(k,offset.x,offset.y,offset.z);
        pos.setXYZ(k,q.x+.01*offset.x,q.y+.01*offset.y,q.z+.01*offset.z);
        uv.setXY(k,.134*j/sides-.52*d,d*1.53);
      }
    }
    pos.needsUpdate=normal.needsUpdate=uv.needsUpdate=true;
  }
  return {mesh,update};
}

export function anchorBuoy(floor:Floor,maps:HouseMaps,mobile:boolean){
  const group=new THREE.Group();group.name='Boia do Cedro';group.visible=false;
  const frame=stoneFrame(floor),pin=contact().applyMatrix4(frame);
  const mat=material(maps.reed,.46);
  const tied=hitch(mobile).mesh(mat,'Volta pelo furo da âncora',false);
  tied.applyMatrix4(frame);
  const {b,segments,wire}=marker(mobile);
  const body=b.mesh(mat,'Cortiça e duas voltas de anil');
  const line=tether(pin,mat,mobile);
  group.add(tied,line.mesh,body);
  const point=body.position;
  point.set(pin.x,0,pin.z);
  const fixed=body.geometry.index!.count-segments*wire*6;
  const response=new BuoyContact();
  let disposed=false,last:boolean|undefined,age=0;
  function update(t:number,dt:number,visible:boolean,placed:boolean,wave:WaveSample,contact?:FloatContact){
    if(disposed)return;
    // First observation of a saved marker is already at the surface.
    // A placement during play starts beside the diver's hand instead.
    const start=placed&&last===false;
    if(!placed){if(last)response.reset();age=0;}
    else if(last===undefined)age=rising;
    else if(start)age=0;
    else if(Number.isFinite(dt)&&dt>0)age=age+dt>=rising-1e-8?rising:age+dt;
    last=placed;
    const shown=group.visible;
    group.visible=placed&&(visible||age<rising);
    if(!group.visible||shown&&!start&&!(dt>0&&Number.isFinite(dt)))return;
    if(!Number.isFinite(t))t=0;
    const s=age/rising;
    // Ramp velocity up, coast, then brake as the cork breaks the surface.
    const ease=.17;
    const p=(s<ease?s*s/(2*ease):s>1-ease?1-ease-(1-s)**2/(2*ease):s-ease/2)/(1-ease);
    const q=s*(1-s);
    // Keep the spool beyond the swimmer's recovering forearm until
    // it has risen past shoulder level, then drift toward the vertical.
    const drift=THREE.MathUtils.smoothstep(age,2.1,rising);
    let x=pin.x-.28+drift*(-.119+.052*Math.sin(.53*t))+.18*q*Math.cos(8*s);
    let z=pin.z+1.12+drift*(-.84+.10*Math.cos(.39*t))+.16*q*Math.sin(7*s);
    if(contact&&s>=1){
      response.step(pin,x,z,dt,contact);
      x+=response.x;z+=response.z;
    }
    const y=wave(x,z,t)-response.sink;
    point.set(x,pin.y+.49+(y-pin.y-.49)*p,z);
    const dx=(wave(x+.23,z,t)-wave(x-.23,z,t))/.46;
    const dz=(wave(x,z+.23,t)-wave(x,z-.23,t))/.46;
    body.rotation.set(-dz*p+.02*Math.sin(1.82*t)+q*.35*Math.sin(16*s)+.085*response.vz,
      .42+.24*Math.sin(.44*t)-.83*(1-p),dx*p+.021*Math.sin(1.51*t+.7)+q*.28*Math.cos(13*s)-.085*response.vx,'ZXY');
    // Payout depends on distance to the guide, not height alone. Each
    // freed turn also lengthens the short return along the spindle.
    const reach=Math.hypot(x-pin.x,point.y-.337-pin.y,z-pin.z);
    const extra=Math.max(0,-pin.y-.245-reach-.085*p*p)*(1-THREE.MathUtils.smoothstep(s,.91,1));
    const wound=Math.min(turns,kept+extra/(tau*radius-pitch));
    body.geometry.setDrawRange(0,fixed+Math.ceil(segments*wound/turns)*wire*6);
    line.update(body,wound,p,t);
  }
  function dispose(){
    if(disposed)return;
    disposed=true;group.visible=false;group.removeFromParent();
    for(const part of [tied,line.mesh,body])part.geometry.dispose();
    mat.dispose();group.clear();
  }
  return {group,point,update,dispose,contact:()=>response.report()};
}
