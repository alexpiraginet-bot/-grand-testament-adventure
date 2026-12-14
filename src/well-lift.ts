import * as THREE from 'three/webgpu';
import {block,Faces,material,tint,type V} from './village-geometry.ts';
import {soften,sweep} from './quarter-curves.ts';
import type {HouseMaps} from './facade-materials.ts';
import {WELL_DRAW as D,wellFrame,type WellFrame,type WellPoint,type WellSide} from './well-winch.ts';
import {wellWater} from './well-water.ts';

const tau=Math.PI*2,{sin,cos,hypot}=Math;
const oak=tint(0xf4cc96,1.39),grain=tint(0xffdcac,2.12),heart=tint(0xa17652);
const iron=tint(0x443731),brass=tint(0xb57c42),edge=tint(0xd4aa6e);
const hemp=tint(0xf7d295,2.35),clay=tint(0xffad83,1.45),slip=tint(0xfff7cc,1.97),wine=tint(0x982f2a);
const signs=[-1,1];
type Cut=[radius:number,height:number]|[radius:number,height:number,shade:number];
const point=(r:number,h:number,a:number):V=>[cos(a)*r,h,sin(a)*r];

// Arc length UVs keep the grain running along a stave, over the lip
// and down the lining. A separate strip per stone gives a recessed joint.
function strip(f:Faces,section:Cut[],a:number,b:number,color:THREE.Color,u=0,v=0){
  const width=(b-a)*section[0][0];
  for(let j=1;j<section.length;j++){
    const [r,y,k=1]=section[j-1],[R,Y,h=1]=section[j],length=hypot(R-r,Y-y);
    f.quad(point(r,y,b),point(r,y,a),point(R,Y,a),point(R,Y,b),color,width,length,u,v,[k,k,h,h]);
    v+=length;
  }
}
function band(f:Faces,section:Cut[],color:THREE.Color,n:number){
  for(let i=0;i<n;i++)strip(f,section,i*tau/n,(i+1)*tau/n,color,-(i+1)*tau/n*section[0][0]);
}

/** Shared silhouette for the batched stone curb and the selected well.
 * Deep joints slope into a continuous bed, including under the posts. */
export function wellStone(detail:boolean,small=false){
  const f=new Faces(1.48),n=detail?(small?32:48):24;
  band(f,[[.814,-.31,.31],[.814,.068,.55],[.846,.14,.84],[.818,.22],[.798,.728,.83],
    [.817,.782,.56],[.839,.795,.52],[.839,.90,.4],[.593,.90,.46],[.568,.776,.53],
    [.576,.623,.32],[.582,.473,.17],[.585,.268,.12]],tint(0x9bafb7,1.04),n);
  if(!detail)coping(f,false);
  return f.geometry();
}
// Same water line for the whole region. Let the curb cast a soft,
// persistent contact shadow even at distances outside the shadow map.
export function wellPool(){
  const f=new Faces();
  f.lathe(0,0,0,[[.59,0,.16],[.537,0,.42],[.38,0,.86],[.0001,0,1.04]],tint(0x24464a),24);
  return f.geometry();
}
function coping(f:Faces,detail:boolean,small=false){
  const cut=detail?(small?2:4):1;
  for(let i=0;i<16;i++){
    const p=i*tau/16,a=p-.194,b=p+.194;
    const shade=[1.03,.92,1,.97,.87,1,.93,1.04][i%8];
    const y=D.rim-.0022*(i*3%4),r=.858-.0026*(i%3);
    const tone=detail?tint(0xb4c9df,1.61*shade):tint(0xd6d5ca,shade);
    const section:Cut[]=detail?
      [[.815,.777,.36],[r-.009,.791,.71],[r,.802,.89],[r,y-.018],[r-.012,y-.004,1.12],
        [r-.031,y],[.706,y-.001,.98],[.598,y-.002,.97],[.577,y-.011,.9],[.567,y-.031,.85],[.565,.802,.56],[.585,.773,.47]]:
      [[.815,.777,.37],[r,.8],[r,y-.009],[r-.016,y],[.578,y,.87],[.565,.782,.49]];
    for(let j=0;j<cut;j++){
      const worn=detail&&((i===3||i===11)&&j===2);
      strip(f,section,a+(b-a)*j/cut,a+(b-a)*(j+1)/cut,worn?tone.clone().multiplyScalar(.86):tone,
        -.815*(b-a)*j/cut+(.323*i)%1,i*.243);
    }
    if(detail){
      for(const end of [a,b]){
        const x=point(.57,.79,end),X=point(r-.01,.79,end),q=point(.588,y-.002,end),Q=point(r-.017,y-.002,end);
        if(end===a)f.quad(X,x,q,Q,tone,.26,.12,0,0,[.31,.38,.6,.59]);
        else f.quad(x,X,Q,q,tone,.26,.12,0,0,[.34,.32,.61,.55]);
      }
    }
  }
  return f;
}

// Both approaches have their own fairlead. Nothing fixed to the masonry
// changes sides when the player crosses the line between the posts.
function wellStand(detail:boolean,small=false){
  const f=new Faces(.77);
  for(const s of signs){
    const x=.823*s,z=.635*s;
    f.pole([x,-.18,0],[x,2.27,0],.079,oak,detail?(small?9:12):7,.9);
    f.pole([x,2.183,.046*s],[.24*s,2.145,z],.039,oak,detail?9:6,.9);
    f.pole([x,1.902,0],[.51*s,2.152,.351*s],.029,heart,detail?8:5,1);
    f.pole([.24*s,2.144,z],[.20*s,2.048,z+.017*s],.015,heart,8,.87);
    if(!detail)continue;
    for(const y of [.975,1.922,2.212]){
      for(let j=0;j<3;j++){
        f.lathe(x,y+j*.014,0,[[.071,0,.71],[.081,.004],[.081,.011],[.072,.014,.87]],j===1?grain:oak,small?8:12);
      }
    }
    f.pole([x,2.257,0],[x,2.276,0],.072,grain,12,.84);
    f.pole([x,1.868,0],[.48*s,2.028,0],.039,oak,9,.86);
    for(const j of [-1,1])f.box(block(x,2.08,.077*j,.105,.23,.023),heart);
  }
  if(!detail){
    const rest=wellFrame(0);
    for(const s of signs){
      const [a,b,c]=rest.line;
      f.pole([s*a.x,a.y,s*a.z],[s*b.x,b.y,s*b.z],.012,hemp,5,1);
      f.pole([s*b.x,b.y,s*b.z],[s*c.x,c.y,s*c.z],.012,hemp,5,1);
    }
    f.pole([0,D.beam,0],[0,rest.handle.y,0],.012,hemp,5,1);
    for(const s of signs)f.pole([.05*s,D.beam,0],[.05*s,rest.guide.y,0],.017,oak,5,1);
    f.pole([-.963,D.beam,0],[.963,D.beam,0],.082,grain,8,1);
    f.pole([-.18,D.beam,0],[.18,D.beam,0],D.drumRadius,oak,10,1);
    for(const s of signs){
      f.pole([s*D.bailWidth,D.rest+D.pivot,0],[s*.105,rest.handle.y,0],.01,heart,5,1);
    }
    f.pole([-.11,rest.handle.y,0],[.11,rest.handle.y,0],.013,oak,6,1);
    f.setFrame({x:0,y:D.rest,z:0,rot:0});
    bucket(f,false);
    band(f,[[.13,.154],[.135,.176]],heart,12);
  }
  return f.geometry();
}

export function wellIdle(){
  return wellStand(false);
}

function bucket(f:Faces,detail:boolean){
  const staves=detail?16:12;
  const outer:Cut[]=detail?[[.095,0,.44],[D.bucketBase,.006,.63],[.104,.027,.75],
    [.106,.039,.64],[.109,.054,.97],[.126,.156,1.03],[.128,.176,.69],
    [D.bucketRadius,.197,1.04],[.13,D.bucketHeight,1.21],[D.bucketInside,D.bucketHeight]]:
    [[D.bucketBase,0,.53],[D.bucketRadius,D.bucketHeight],[D.bucketInside,D.bucketHeight]];
  for(let i=0;i<staves;i++){
    const a=i*tau/staves,b=(i+1)*tau/staves;
    const tone=tint([0xecbd8a,0xffdfb2,0xe3af7f,0xfacf99,0xeec694][i%8%5],2.12);
    if(detail){
      strip(f,outer,a,b-.024,tone,.071*(i%8),.009*(i%8));
      strip(f,outer,b-.024,b,heart,(i%8)*.05,.04);
    }else strip(f,outer,a,b,tone);
  }
  band(f,[[D.bucketInside,D.bucketHeight,.89],[D.bucketFoot,D.bucketBottom,.41],[.0001,D.bucketBottom,.23]],
    grain,detail?32:12);
  band(f,[[.0001,.001,.54],[.098,.001,.47]],heart,detail?16:8);
  return f;
}

function fittings(small:boolean){
  const f=new Faces(.26);
  for(const [y,r,h] of [[.038,.107,.019],[.167,.128,.021],[.194,.133,.009]]){
    band(f,[[r-.004,y-h/2,.68],[r+.003,y-h/2,.76],[r+.005,y-h/2+.002,1.24],
      [r+.005,y+h/2-.002],[r+.003,y+h/2,1.32],[r-.004,y+h/2,.79]],y>.18?brass:iron,small?16:32);
    if(y>.18)continue;
    for(let i=0;i<8;i++){
      const a=(i+.5)*tau/8;
      f.pole(point(r+.003,y,a),point(r+.008,y,a),.004,edge,6,.68);
    }
  }
  for(const s of signs){
    const x=D.bailWidth*s;
    f.box(block(s*.13,D.pivot-.007,0,.013,.061,.033),iron);
    f.pole([s*.126,D.pivot,0],[s*.155,D.pivot,0],.012,brass,10,.78);
    f.pole([s*.153,D.pivot,0],[s*.159,D.pivot,0],.007,edge,9,.44);
    // The lifting bow stops against these ears as the pail tips.
    for(const d of signs)f.box(block(x,D.pivot+.026,d*.016,.014,.015,.009),brass);
  }
  return f.geometry();
}

function handle(){
  const f=new Faces(.28),y=D.bailRise,x=D.bailWidth;
  for(const s of signs){
    const path:V[]=[[s*x,0,0],[s*x,y-.038,0],[s*.138,y-.015,0],[s*.126,y-.003,0],[s*.114,y,0]];
    sweep(f,path,()=>.0085,iron,10,8);
  }
  f.pole([-.122,y,0],[.122,y,0],.009,brass,10,1);
  for(const a of [-.119,.119])f.pole([a-.003,y,0],[a+.003,y,0],.016,edge,10,1);
  return f.geometry();
}

function grip(){
  const f=new Faces(.31);
  f.pole([-.119,D.bailRise,0],[.119,D.bailRise,0],.015,grain,12,1);
  return f.geometry();
}

function hitch(){
  const f=new Faces(.13);
  for(const x of [-.012,0,.012])f.pole([x-.006,0,0],[x+.006,0,0],.019,hemp,10,.94);
  return f.geometry();
}

function flask(small:boolean){
  const f=new Faces(.47),n=small?20:32;
  const surface:Cut[]=[[.0001,0,.49],[.034,0,.52],[.044,.003,.73],[.047,.009,.84],
    [.044,.012,.77],[.056,.019,.96],[.066,.034],[.071,.054],[D.jarRadius,.071],[.071,.098],
    [.067,.112],[.057,.125],[.045,.134],[.041,.14,.91],[.040,.154,.88],[.04,.16,.76],
    [D.jarNeck,.165,.89],[D.jarNeck,.176,1.08],[.041,D.jarHeight,1.13],[D.jarInside,D.jarHeight,.93],
    [.035,.139,.63],[.043,.129,.53],[.056,.116,.4],[.064,.098,.34],[.064,.070,.28],[.060,.042,.24],
    [.048,.017,.21],[.03,.012,.21],[.0001,.012,.21]];
  f.lathe(0,0,0,surface,clay,n);
  for(const [r,y,h,color] of [[.0678,.033,.004,wine],[.0714,.054,.003,slip],
    [.0724,.065,.005,wine],[.0727,.074,.0025,slip],[.0726,.081,.0025,slip],
    [.072,.092,.004,wine],[.0408,.152,.005,wine]] as const){
    band(f,[[r,y],[r,y+h]],color,n);
  }
  // A comb-painted wave in the band around the shoulder.
  for(let j=0;j<n;j++){
    const a=tau*j/n,b=tau*(j+1)/n;
    const y=.078+.00165*sin(a*n/4),Y=.078+.00165*sin(b*n/4);
    f.quad(point(.0726,Y,b),point(.0726,y,a),point(.0726,y+.0015,a),
      point(.0726,Y+.0015,b),slip,.017,.0015);
  }
  // Keep the straight 12 cm grip exactly cylindrical. The two knees
  // turn only above and below the fingers, tangent to the straight run.
  const x=-D.jarHandle,reach=.0145,count=small?12:16;
  f.lathe(x,0,0,[[.014,.031],[.014,.151]],clay,count);
  for(const s of signs){
    const y=D.jarHandleY+s*.06;
    let last:V[]=[];
    function ring(cx:number,cy:number,a:number,r:number){
      const next:V[]=[];
      for(let j=0;j<=count;j++){
        const angle=tau*j/count;
        next.push([cx+r*cos(a)*cos(angle),cy-s*r*sin(a)*cos(angle),s*r*sin(angle)]);
        if(j&&last.length)f.quad(last[j],last[j-1],next[j-1],next[j],clay,tau*r/count,.021,j*tau*r/count,cy);
      }
      last=next;
    }
    for(let j=0;j<=5;j++){
      const a=j*tau/20;
      ring(x+reach*(1-cos(a)),y+s*reach*sin(a),a,.014-.0025*j/5);
    }
    ring(-.104,y+s*reach,1.68,.012);
    ring(-.079,y+s*.009,1.91,.013);
    ring(s>0?-.038:-.054,s>0?.142:.044,2.05,.015);
  }
  return soften(f.geometry());
}

// A continuous three-ply rope. The seam follows the twist instead of
// advancing over the surface with the number of visible segments.
function rope(sides:number,segments:number,eyeIndex:number){
  const count=(segments+1)*(sides+1);
  const geometry=new THREE.BufferGeometry(),indices:number[]=[];
  const ring=new Float32Array(sides*6),paint=new Float32Array(count*3),tex=new Float32Array(count*2);
  const position=new THREE.BufferAttribute(new Float32Array(count*3),3).setUsage(THREE.DynamicDrawUsage);
  const normal=new THREE.BufferAttribute(new Float32Array(count*3),3).setUsage(THREE.DynamicDrawUsage);
  for(let j=0;j<sides;j++){
    const a=tau*j/sides,slope=.34*sin(3*a),l=hypot(1,slope);
    const r=D.ropeRadius*(.904+.096*cos(3*a));
    ring.set([r*cos(a),r*sin(a),(cos(a)-slope*sin(a))/l,(sin(a)+slope*cos(a))/l,cos(3*a),sin(a)],6*j);
  }
  for(let i=0;i<=segments;i++)for(let j=0;j<=sides;j++){
    const k=i*(sides+1)+j,h=j%sides*6;
    const shade=(2.92+.59*ring[h+4]+.25*ring[h+5])*(i===segments?.64:i===segments-1?.86:1);
    paint.set([shade,shade*.668,shade*.327],k*3);
    tex.set([j/sides*.145,i/segments*2.61],k*2);
    if(i&&j)indices.push(k-sides-2,k-sides-1,k,k-sides-2,k,k-1);
  }
  const end=segments*(sides+1);
  for(let j=1;j<sides-1;j++)indices.push(end,end+j,end+j+1);
  geometry.setIndex(indices);
  geometry.setAttribute('color',new THREE.BufferAttribute(paint,3));
  geometry.setAttribute('uv',new THREE.BufferAttribute(tex,2));
  geometry.setAttribute('position',position);geometry.setAttribute('normal',normal);
  geometry.boundingSphere=new THREE.Sphere(new THREE.Vector3(0,1.3,.32),1.5);
  const lengths=new Float64Array(16),lower=new THREE.Vector3(),upper=new THREE.Vector3();
  function sample(path:WellPoint[],step:number,t:number,target:THREE.Vector3){
    const a=path[step-1],b=path[step],span=lengths[step]-lengths[step-1];
    return target.copy(a).lerp(b,span>1e-7?(t-lengths[step-1])/span:0);
  }
  function update(path:WellPoint[],offset=0,phase=0){
    let total=0;
    for(let i=1;i<path.length;i++){
      const a=path[i-1],b=path[i];
      total+=hypot(b.x-a.x,b.y-a.y,b.z-a.z);lengths[i]=total;
    }
    // The winch works in the YZ plane. Project its X axis on each
    // transverse plane to avoid flipping the braid on vertical pulls.
    let step=1,before=1,after=1,index=0;
    for(let i=0;i<=segments;i++){
      // The first run has a fixed length up to the bronze eye.
      // Keep a complete ring in that eye throughout the draw.
      const t=i<=eyeIndex?lengths[1]*i/eyeIndex:
        lengths[1]+(total-lengths[1])*(i-eyeIndex)/(segments-eyeIndex);
      while(step<path.length-1&&lengths[step]<t)step++;
      const p=path[step-1],q=path[step],d=lengths[step]-lengths[step-1];
      const k=d>1e-7?(t-lengths[step-1])/d:0;
      const x=p.x+k*(q.x-p.x),y=p.y+k*(q.y-p.y),z=p.z+k*(q.z-p.z);
      // Estimate a tangent over a fixed distance. A new short segment
      // crossing the lip must not turn the rope's end cap in a single frame.
      const lo=Math.max(0,t-.022),hi=Math.min(total,t+.022);
      while(before<step&&lengths[before]<lo)before++;
      while(after<path.length-1&&lengths[after]<hi)after++;
      sample(path,before,lo,lower);
      sample(path,after,hi,upper).sub(lower);
      const {x:dx,y:dy,z:dz}=upper;
      const yz=hypot(dy,dz),len=hypot(dx,yz);
      const ux=len?yz/len:1,vy=yz?dz/yz:1,vz=yz?-dy/yz:0;
      const uy=len?dx/len*vz:0,uz=len?-dx/len*vy:0;
      const angle=tau*(t+offset)/.17+phase,c=cos(angle),s=sin(angle);
      for(let j=0;j<=sides;j++,index++){
        const a=j%sides*6;
        const u=c*ring[a]-s*ring[a+1],v=s*ring[a]+c*ring[a+1];
        const n=c*ring[a+2]-s*ring[a+3],r=s*ring[a+2]+c*ring[a+3];
        position.setXYZ(index,x+u*ux,y+u*uy+v*vy,z+u*uz+v*vz);
        normal.setXYZ(index,n*ux,n*uy+r*vy,n*uz+r*vz);
      }
    }
    position.needsUpdate=true;normal.needsUpdate=true;
  }
  return {geometry,update};
}

function wheel(small:boolean){
  const f=new Faces(.68),n=small?12:16;
  f.pole([0,-.95,0],[0,.95,0],.074,grain,12,1);
  f.pole([0,-.186,0],[0,.186,0],.102,oak,n,1);
  for(const s of signs){
    f.pole([0,.176*s,0],[0,.204*s,0],.139,grain,n,.91);
    f.pole([0,.213*s,0],[0,.248*s,0],.088,heart,10,.92);
    f.pole([0,.91*s,0],[0,.961*s,0],.098,oak,12,.86);
    for(let j=0;j<6;j++){
      const a=tau*j/6;
      f.pole([.114*cos(a),.191*s,.114*sin(a)],[.114*cos(a),.208*s,.114*sin(a)],.009,heart,6);
    }
  }
  const turns:Cut[]=[[.114,-.175,.62]];
  for(let j=0;j<14;j++){
    const x=-.175+j*.025;
    turns.push([.120,x+.013,1.13],[.114,x+.025,.57]);
  }
  f.lathe(0,0,0,turns,hemp,n);
  return f.geometry().rotateZ(-Math.PI/2);
}

function eye(small:boolean){
  const f=new Faces(.14);
  band(f,[[.036,-.010,.74],[.043,-.007],[.046,0,1.09],[.043,.007],[.036,.010,1.21],
    [.029,.007],[.028,0,.63],[.029,-.007,.72],[.036,-.010,.74]],brass,small?10:16);
  return soften(f.geometry());
}

function lever(){
  const f=new Faces(.39);
  for(const s of signs){
    f.pole([s*.05,-.082,0],[s*.05,-.351,0],.018,grain,8,.82);
    f.pole([s*.061,-.355,0],[s*.037,-.355,0],.014,heart,8,1);
    f.pole([s*.05,-.303,0],[s*.05,-.33,0],.019,hemp,9,1);
  }
  return f.geometry();
}

function mesh(parent:THREE.Group,name:string,geo:THREE.BufferGeometry,mat:THREE.Material,cast=true){
  const m=new THREE.Mesh(geo,mat);
  m.name='Well / '+name;m.castShadow=cast;m.receiveShadow=true;parent.add(m);
  return m;
}

const origin=(p:WellPoint)=>new THREE.Vector3(p.x,p.y,p.z);
const up=new THREE.Vector3(0,1,0),turnBack=new THREE.Quaternion().setFromAxisAngle(up,Math.PI);
export function wellLift(wood:THREE.Material,stone:THREE.Material,mobile=false,maps?:HouseMaps){
  const group=new THREE.Group(),fixed=new THREE.Group(),drum=new THREE.Group();
  group.name='Well / lift';group.add(fixed);
  const metal=new THREE.MeshStandardMaterial({vertexColors:true,metalness:.36,roughness:.48});
  const jarMaterial=material(maps?.earth,.27),fiber=material(maps?.reed,.39),limestone=material(maps?.earth,.74);
  jarMaterial.transparent=true;
  mesh(fixed,'stone',wellStone(true,mobile),stone);
  mesh(fixed,'coping',coping(new Faces(.64),true,mobile).geometry(),limestone);
  mesh(fixed,'posts',wellStand(true,mobile),wood);
  fixed.add(drum);drum.position.y=D.beam;
  mesh(drum,'spindle',wheel(mobile),wood);
  const rest=wellFrame(0),outlet=rest.line[1];
  const eyeGeometry=eye(mobile),axis=origin(outlet).sub(origin(rest.line[0])).normalize();
  axis.add(origin(rest.line[2]).sub(origin(outlet)).normalize()).normalize();
  for(const s of signs){
    const m=mesh(fixed,'fairlead',eyeGeometry,metal,false);
    m.position.set(s*outlet.x,outlet.y,s*outlet.z);
    m.quaternion.setFromUnitVectors(up,new THREE.Vector3(s*axis.x,axis.y,s*axis.z));
  }
  const arm=mesh(group,'lever',lever(),wood),guide=mesh(group,'guide',eyeGeometry,metal,false);
  arm.position.y=D.beam;
  const pail=new THREE.Group(),bow=new THREE.Group();group.add(pail,bow);
  mesh(pail,'pail',bucket(new Faces(.44),true).geometry(),wood);
  mesh(pail,'rivets',fittings(mobile),metal,false);
  mesh(bow,'bow',handle(),metal);
  mesh(bow,'grip',grip(),wood,false);
  const knot=mesh(bow,'knot',hitch(),wood,false);knot.position.y=D.bailRise;
  const jar=mesh(group,'jar',flask(mobile),jarMaterial);
  const main=mobile?rope(9,80,20):rope(12,120,30);
  const loose=()=>mobile?rope(9,80,27):rope(9,94,31);
  const free=loose(),back=loose();
  mesh(group,'tether',main.geometry,fiber);
  mesh(group,'line',free.geometry,fiber);
  mesh(group,'return',back.geometry,fiber).rotation.y=Math.PI;
  back.update(rest.line);
  const water=wellWater();group.add(water.group);
  const a=new THREE.Vector3(),b=new THREE.Vector3();
  function update(f:WellFrame,side:WellSide=1){
    // Preserve the orientation of the individual staves, rope strands
    // and timber when the walker returns on the opposite approach.
    const yaw=side<0?Math.PI:0;
    fixed.rotation.y=arm.rotation.y=pail.rotation.y=bow.rotation.y=yaw;
    drum.rotation.x=f.turn*side;
    arm.rotation.x=Math.atan2(-f.guide.z,D.beam-f.guide.y);
    guide.position.copy(f.guide);
    a.copy(f.guide).sub(f.rope[0]).normalize();
    b.copy(f.rope[2]).sub(f.guide).normalize();
    guide.quaternion.setFromUnitVectors(up,a.add(b).negate().normalize());
    if(side<0)guide.quaternion.multiply(turnBack);
    pail.position.copy(f.bucket);pail.rotation.x=f.tilt;
    bow.position.copy(f.pivot);bow.rotation.x=f.bail;
    knot.position.x=(f.rope[2].x-f.pivot.x)*side;
    jar.position.copy(f.jar);jar.rotation.x=f.jarTilt;
    jar.visible=f.jarWeight>0;jar.castShadow=f.jarWeight>.5;jarMaterial.opacity=f.jarWeight;
    main.update(f.rope,f.turn*D.drumRadius,yaw);
    free.update(f.line,-f.turn*D.drumRadius);
    water.update(f);
  }
  let disposed=false;
  function dispose(){
    if(disposed)return;
    disposed=true;
    water.group.removeFromParent();water.dispose();
    const owned=new Set<THREE.BufferGeometry>();
    group.traverse(o=>{if(o instanceof THREE.Mesh)owned.add(o.geometry);});
    owned.forEach(g=>g.dispose());
    metal.dispose();jarMaterial.dispose();fiber.dispose();limestone.dispose();
    group.removeFromParent();
  }
  update(rest);
  return {group,update,dispose};
}
