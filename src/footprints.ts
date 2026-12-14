import * as THREE from 'three/webgpu';
import {STRIDE_SECONDS} from './foot-gait.ts';
import {VILLAGE_FLOOR} from './ground-village.ts';
import {dustMaterial,imprintMaterial} from './footprints-material.ts';
import type {VillagePhysics} from './village-physics.ts';
import {rng} from './world-layout.ts';

type Floor=Pick<VillagePhysics,'ground'|'heightAt'|'at'|'cameraSolid'|'ray'>;
type Options={
  root:THREE.Group;ground:Floor;field?:THREE.DataTexture;deck:(x:number,z:number)=>number|null;
  sun:THREE.DirectionalLight;sunDir:THREE.Vector3;ultra:boolean;reduced:boolean;wetOnly?:boolean;
};
const smooth=THREE.MathUtils.smoothstep;
const vector=()=>new THREE.Vector3();
const across=4,along=8,stride=(across+1)*(along+1);
const side=(left:boolean)=>left?-1:1;
const lift=.0016;
const waterLimit=(wet:boolean)=>wet?.055:.085;
type Moisture={back:number;front:number};
const charged=(p:Moisture)=>Math.max(p.back,p.front)>.075;
const drying=(p:Moisture)=>p.back>0||p.front>0;

// Sample the same RG8 field used by the ground shader. The red channel
// encodes soil and the compacted lane, green the shelter of walls and trees.
function soil(field:THREE.DataTexture|undefined,x:number,z:number){
  if(!field)return 0;
  const {width,height,data}=field.image,v=VILLAGE_FLOOR;
  if(!data)return 0;
  const i=(x-v.x)/v.width*width-.5,j=(z-v.z)/v.depth*height-.5;
  if(i<0||i>=width-1||j<0||j>=height-1)return 0;
  const a=Math.floor(i),b=Math.floor(j),u=i-a,t=j-b;
  const lerp=(c:number)=>{
    const k=2*(a+width*b)+c,h=k+width*2;
    return ((data[k]*(1-u)+data[k+2]*u)*(1-t)+(data[h]*(1-u)+data[h+2]*u)*t)/255;
  };
  const r=lerp(0),shelter=lerp(1);
  if(r>=.88||shelter>=.55)return null;
  return smooth(r,.39,.50)*(1-smooth(r,.71,.88))*(1-smooth(shelter,.16,.55));
}

export function printSurface(field:THREE.DataTexture|undefined,x:number,y:number,z:number,wet=false){
  // A water film carries onto washed sand. Even its lowest vertex
  // must clear the maximum 4.5 cm lake crest.
  if(!Number.isFinite(x+y+z)||y<=waterLimit(wet))return null;
  const sand=1-smooth(y,.39,.91),damp=1-smooth(y,.19,.42);
  const earth=soil(field,x,z);
  if(earth===null)return null;
  const depth=sand*(.41+.15*damp)+(1-sand)*earth*.285;
  if(depth<.055)return null;
  return {depth,damp,sand};
}

// Stable world-space slots keep previous positions meaningful between
// temporal frames. A single indexed surface handles every recent step.
function batch(name:string,count:number,nx:number,nz:number,material:THREE.Material,key:string){
  const n=count*(nx+1)*(nz+1);
  const position=new THREE.BufferAttribute(new Float32Array(3*n),3).setUsage(THREE.DynamicDrawUsage);
  const load=new THREE.BufferAttribute(new Float32Array(4*n),4).setUsage(THREE.DynamicDrawUsage);
  const uv=new THREE.BufferAttribute(new Float32Array(n*2),2);
  const index:number[]=[];
  for(let s=0,k=0;s<count;s++)for(let j=0;j<=nz;j++)for(let i=0;i<=nx;i++,k++){
    uv.setXY(k,i/nx,j/nz);
    if(i&&j)index.push(k-nx-2,k-nx-1,k-1,k-1,k-nx-1,k);
  }
  const geo=new THREE.BufferGeometry();
  geo.setAttribute('position',position);geo.setAttribute(key,load);geo.setAttribute('uv',uv);geo.setIndex(index);
  const mesh=new THREE.Mesh(geo,material);
  mesh.name=name;mesh.visible=false;mesh.frustumCulled=false;
  mesh.renderOrder=key==='color'?1:-1;
  function draw(first:number,end:number){
    mesh.visible=end>first;
    if(!mesh.visible)return;
    const elements=nx*nz*6;
    geo.setDrawRange(first*elements,(end-first)*elements);
    load.needsUpdate=true;
  }
  return {mesh,geo,load,position,uv,draw};
}

function airborne(group:THREE.Group,ultra:boolean){
  const count=ultra?12:8,random=rng(9538);
  const {mat,map}=dustMaterial();
  const {mesh,geo,load,position,draw}=batch('Dust',count,1,1,mat,'color');
  group.add(mesh);
  const slots=Array.from({length:count},()=>({
    x:0,y:0,z:0,vx:0,vy:0,vz:0,age:1,life:0,drag:0,amplitude:0,turn:0,
  }));
  let next=0,kicks=0,pending=false;
  const horiz=vector(),vertical=vector();
  function emit(x:number,y:number,z:number,dx:number,dz:number,strength:number){
    kicks++;pending=true;
    for(let i=0;i<(ultra?5:3);i++){
      const q=slots[next];
      next=(next+1)%count;
      const drift=.14*(random()-.5),lateral=2.2*(random()-.5),back=2.1+random()*2.2;
      q.x=x+dz*drift;q.z=z-dx*drift;q.y=y+.012;
      q.vx=dz*lateral-dx*back;q.vz=-dx*lateral-dz*back;q.vy=2.78+random()*2.4;
      q.drag=23+31*random();q.life=.29+random()*.19;q.age=-.042-random()*.041;
      q.amplitude=strength*(.086+random()*.099);q.turn=random()*Math.PI;
    }
  }
  function update(dt:number,camera:THREE.Camera,day:number){
    if(!pending)return;
    pending=false;
    camera.updateWorldMatrix(true,false);
    const m=camera.matrixWorld;
    horiz.setFromMatrixColumn(m,0);vertical.setFromMatrixColumn(m,1);
    let first=count,end=0;
    for(let i=0;i<count;i++){
      const q=slots[i],start=i*4;
      if(q.age>q.life)continue;
      q.age+=dt;
      if(q.age<=q.life)pending=true;
      if(q.age<0){load.array.fill(0,start*4,start*4+16);continue;}
      const t=q.age,ratio=t/q.life;
      // Linear air resistance and gravity. Fine particles quickly lose
      // their initial impulse and start to drift with the breeze.
      const u=(1-Math.exp(-q.drag*t))/q.drag;
      const x=q.x+q.vx*u+.24*(t-u),z=q.z+q.vz*u-.06*(t-u);
      const y=q.y+(q.vy+9.81/q.drag)*u-9.81*t/q.drag;
      const a=q.amplitude*day*smooth(t,0,.066)*(1-smooth(ratio,.14,1))*smooth(y-q.y,-.004,.037);
      const radius=.034+.325*t,c=Math.cos(q.turn)*radius,s=Math.sin(q.turn)*radius;
      for(let k=0;k<4;k++){
        const p=(k&1)?1:-1,r=k>1?1:-1;
        const h=p*c-r*s,v=p*s+r*c;
        position.setXYZ(start+k,x+horiz.x*h+vertical.x*v,y+horiz.y*h+vertical.y*v,z+horiz.z*h+vertical.z*v);
        load.setXYZW(start+k,.86,.69,.49,a);
      }
      if(a>.001){first=Math.min(first,i);end=i+1;}
    }
    draw(first,end);
    if(mesh.visible)position.needsUpdate=true;
  }
  return {emit,update,get kicks(){return kicks;},visible:()=>mesh.visible,
    clear(){slots.forEach(q=>{q.age=1;});load.array.fill(0);mesh.visible=pending=false;},
    dispose(){map.dispose();mat.dispose();geo.dispose();}};
}

export function footprints({root,ground,field,deck,sun,sunDir,ultra,reduced,wetOnly=false}:Options){
  const group=new THREE.Group();
  group.name='Sand and earth';
  const feet=[false,true].map(left=>{
    const find=(name:string)=>root.getObjectByName('mixamorig'+(left?'Left':'Right')+name)
      ??root.getObjectByName('mixamorig:'+(left?'Left':'Right')+name);
    return {left,heel:find('Foot'),toe:find('ToeBase'),pressed:false,back:0,front:0};
  });
  const ankle=vector(),ball=vector(),last=vector().set(Infinity,0,0);
  const capacity=wetOnly?9:ultra?26:17;
  const slots=Array.from({length:capacity},()=>({
    age:0,life:0,left:false,x:0,y:0,z:0,dx:0,dz:0,depth:0,shade:false,sand:false,press:0,back:0,front:0,
  }));
  const {mat,map}=imprintMaterial(wetOnly);
  const {mesh,geo,load,position,uv,draw}=batch('Sandal prints',capacity,across,along,mat,'impression');
  const film=new THREE.BufferAttribute(new Float32Array(capacity*stride),1).setUsage(THREE.DynamicDrawUsage);
  geo.setAttribute('soleFilm',film);
  group.add(mesh);
  const dust=reduced||wetOnly?null:airborne(group,ultra);
  const probes=new Float32Array(stride*3);
  const shadowDir=sunDir.clone();
  let next=0,emitted=0,active=0,disposed=false;

  function shaded(x:number,y:number,z:number){
    const a={x,y:y+.045,z},b={x:x+sunDir.x*16,y:y+.045+sunDir.y*16,z:z+sunDir.z*16};
    return ground.ray(a,b,.016)<1;
  }

  function clear(){
    for(const p of slots)p.life=0;
    for(const f of feet){f.pressed=false;f.back=f.front=0;}
    film.array.fill(0);
    dust?.clear();active=0;mesh.visible=false;load.array.fill(0);
    last.set(Infinity,0,0);
  }

  function plant(leg:typeof feet[number],speed:number,day:number){
    // Read the solved matrices after the pose and IK layer. No predicted
    // positions along the path, including when the player turns or slides.
    if(!leg.heel||!leg.toe)return;
    ankle.setFromMatrixPosition(leg.heel.matrixWorld);
    ball.setFromMatrixPosition(leg.toe.matrixWorld);
    const reach=Math.hypot(ball.x-ankle.x,ball.z-ankle.z);
    if(!(reach>.076&&reach<.18))return;
    const h=ankle.y-ground.ground(ankle.x,ankle.z),tip=ball.y-ground.ground(ball.x,ball.z);
    if(!(h>.075&&h<.127&&tip>.001&&tip<.084))return;
    const sign=side(leg.left),dx=(ball.x-ankle.x)/reach,dz=(ball.z-ankle.z)/reach;
    // Both ankle-to-ball axes in the skinned GLB sit about 7 mm to the
    // same side of the leather centreline. Mirror the arch, not this offset.
    const x=ankle.x+dx*.07-dz*.007,z=ankle.z+dz*.07+dx*.007;
    const y=ground.ground(x,z);
    const wet=charged(leg);
    const surface=printSurface(field,x,y,z,wet);
    if(!surface||ground.at(x,z)||deck(x,z)!=null||ground.cameraSolid(x,y+.014,z,.10))return;
    // Height at each vertex comes from the exact rendered DEM triangle.
    // Reject the whole mark at water, steps, threshold or a discontinuity.
    for(let j=0,k=0;j<=along;j++)for(let i=0;i<=across;i++,k++){
      const a=(i/across-.5)*.19,b=(j/along-.5)*.38;
      const px=x-dz*a+dx*b,pz=z+dx*a+dz*b;
      const py=ground.ground(px,pz);
      if(!Number.isFinite(py)||py<=waterLimit(wet)||Math.abs(py-y)>.23*Math.hypot(a,b)+.001)return;
      if((i===0||i===across||i===across/2)&&(j===0||j===along||j===along/2)){
        if(!printSurface(field,px,py,pz,wet)||deck(px,pz)!=null||ground.at(px,pz)||!(Math.abs(ground.heightAt(px,pz)-py)<=.002)||
          ground.cameraSolid(px,py+.011,pz,.025))return;
      }
      // The two triangles meet along this diagonal. Skip a sharp DEM
      // crease instead of bridging it with a floating or buried patch.
      if(wet&&i&&j){
        const a=3*(k-1),b=3*(k-across-1);
        const h=ground.ground(.5*(probes[a]+probes[b]),.5*(probes[a+2]+probes[b+2]));
        if(!(Math.abs(h+lift-.5*(probes[a+1]+probes[b+1]))<.0013))return;
      }
      probes[3*k]=px;probes[3*k+1]=py+lift;probes[3*k+2]=pz;
    }
    const s=slots[next],first=next*stride;
    position.array.set(probes,first*3);position.needsUpdate=true;
    for(let i=0;i<stride;i++)uv.setX(first+i,.5+sign*((i%(across+1))/across-.5));
    uv.needsUpdate=true;
    s.x=x;s.y=y;s.z=z;s.left=leg.left;s.dx=dx;s.dz=dz;s.age=0;s.shade=shaded(x,y,z);s.sand=surface.sand>.5;
    s.press=.12-.059*smooth(speed,2.3,5.2);
    s.back=wet?leg.back:0;s.front=wet?leg.front:0;
    s.depth=wetOnly?0:surface.depth*smooth(y,.055,.085)*(.82+.18*smooth(speed,.28,2.65));
    s.life=s.depth?(ultra?5.84:3.94)*(.81+.18*surface.damp):2.84;
    next=(next+1)%capacity;emitted++;
    const kick=smooth(speed,3.36,4.9)*smooth(y,.41,.59)*smooth(surface.depth,.11,.29);
    if(!wet&&!s.shade&&kick>.01&&day>.25)dust?.emit(ball.x,ground.ground(ball.x,ball.z),ball.z,dx,dz,kick);
    return true;
  }

  function contact(dt:number,clock:number,speed:number,blocked:boolean,day:number,water?:number){
    const travel=last.distanceToSquared(root.position),jump=travel>4;
    if(jump)clear();
    const moved=travel>.0000001;
    last.copy(root.position);
    // Each sandal picks up water only at a submerged heel or ball.
    // A returning step drains it, including a step on an unmarked surface.
    const soak=1-Math.exp(-19*dt),drain=Math.exp(-.24*dt);
    for(const leg of feet){
      leg.back=Math.max(0,(leg.back+.071)*drain-.071);
      leg.front=Math.max(0,(leg.front+.071)*drain-.071);
      if(water!==undefined&&Number.isFinite(water)&&leg.heel&&leg.toe){
        ankle.setFromMatrixPosition(leg.heel.matrixWorld);
        ball.setFromMatrixPosition(leg.toe.matrixWorld);
        leg.back+=Math.max(0,smooth(water-ankle.y+.106,0,.054)-leg.back)*soak;
        leg.front+=Math.max(0,smooth(water-ball.y+.04,0,.054)-leg.front)*soak;
      }
      if(wetOnly&&!charged(leg))continue;
      // Two strides per mixer loop. The first flat portion of stance
      // follows heel strike at t=.256 of the supplied clip.
      const cycle=(clock-.256)/STRIDE_SECONDS+(leg.left?.5:0),phase=cycle-Math.floor(cycle);
      if(phase>.35)leg.pressed=false;
      if(leg.pressed||phase<.044||phase>.225)continue;
      leg.pressed=true;
      if(blocked||jump||!moved||speed<=.22)continue;
      const planted=plant(leg,speed,day);
      // A still-washed shoreline takes less water than exposed sand.
      const retain=!planted&&root.position.y<.06?.93:.61;
      leg.back*=retain;leg.front*=retain;
    }
  }

  function update(dt:number,clock:number,speed:number,blocked:boolean,camera:THREE.Camera,water?:number){
    if(disposed)return;
    if(!Number.isFinite(dt+clock+speed)||dt>.32){clear();return;}
    if(wetOnly&&!active&&water===undefined&&!feet.some(drying))return;
    const day=smooth(sun.intensity,.82,2.8);
    if(dt>0)contact(dt,clock,speed,blocked,day,water);
    // Photo mode can move the camera and sun while time stands still.
    dt=Math.max(0,dt);
    const relight=shadowDir.distanceToSquared(sunDir)>.004;
    if(relight)shadowDir.copy(sunDir);
    let first=capacity,end=0;
    active=0;
    for(let i=0;i<capacity;i++){
      const p=slots[i];
      if(p.age>=p.life)continue;
      p.age+=dt;
      const d2=(p.x-last.x)**2+(p.z-last.z)**2;
      const fade=(1-smooth(p.age,p.life*.56,p.life))*(1-smooth(d2,8**2,13**2));
      const a=fade*p.depth;
      // The film dries before the small depression fills in. The toe
      // beads go first, leaving the darker, more compressed heel last.
      const waterFade=fade*(1-smooth(p.age,.21,2.84));
      if(Math.max(a,waterFade*Math.max(p.back,p.front))>.004){active++;first=Math.min(first,i);end=i+1;}
      if(relight)p.shade=shaded(p.x,p.y,p.z);
      const left=side(p.left)*(p.dx*sunDir.z-p.dz*sunDir.x);
      const fore=p.dx*sunDir.x+p.dz*sunDir.z;
      const light=day*(p.shade?.06:wetOnly?.19:p.sand?.75:.39);
      for(let row=0,k=i*stride;row<=along;row++){
        const t=p.age/p.press-.85*row/along;
        const pressure=smooth(t,-.03,.35);
        const wet=waterFade*pressure*(p.back+(p.front-p.back)*smooth(row/along,.21,.68))*
          (1-.23*smooth(p.age,.2,1.8)*row/along);
        for(let col=0;col<=across;col++,k++){
          load.setXYZW(k,left,fore,light,a*pressure);film.setX(k,wet);
        }
      }
    }
    draw(first,end);
    if(mesh.visible)film.needsUpdate=true;
    dust?.update(dt,camera,day);
  }

  const diagnostics=()=>({capacity,emitted,active,wetOnly,soles:feet.map(({left,back,front})=>({left,back,front})),kicks:dust?.kicks??0,
    batches:Number(mesh.visible)+Number(dust?.visible()??false),
    recent:slots.filter(p=>p.age<p.life).map(p=>({...p}))});
  function dispose(){
    if(disposed)return;
    disposed=true;clear();group.removeFromParent();group.clear();
    geo.dispose();mat.dispose();map.dispose();dust?.dispose();
  }
  return {group,update,clear,dispose,diagnostics};
}
