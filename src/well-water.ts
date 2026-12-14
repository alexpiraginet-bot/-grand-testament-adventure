import * as THREE from 'three/webgpu';
import {WELL_DRAW as W,wellFlow,wellFrame,wellTransfer,type WellFrame} from './well-winch.ts';

const gravity=9.81,tau=2*Math.PI,smooth=THREE.MathUtils.smoothstep;
const floor=W.bucketBottom,foot=W.bucketFoot,top=W.bucketHeight,brim=W.bucketInside;
const taper=(brim-foot)/(top-floor);
const capacity=Math.PI*(top-floor)*(foot*foot+foot*brim+brim*brim)/3;
const segment=(v:number)=>v<=-1?Math.PI:v>=1?0:Math.acos(v)-v*Math.sqrt(1-v*v);

/** Height in the unrotated well axes. Extend the frustum to its virtual
 * apex and subtract the little cone under the floor. At steep angles
 * both the free ellipse and the bottom disk become circular segments.
 * The cone wall contributes zero flux from the apex, so 3V = hA - h'A'.
 * dV/dY is exactly A. This also handles the partial bucket on the way back. */
function waterline(fraction:number,c:number,s:number){
  s=Math.abs(s);
  const h=foot/taper,base=(floor-h)*c,depth=Math.sqrt(c*c-(s*taper)**2);
  const spill=top*c-brim*s;
  let y=base+depth*Math.cbrt(foot**3+fraction*(brim**3-foot**3))/taper;
  if(y>=floor*c+foot*s||s<1e-7)return Math.min(spill,y);
  const m=taper*s/c;
  for(let i=0;i<4;i++){
    const cut=(floor*c-y)/s,q=y-base;
    const radius=taper*q/depth;
    const area=radius*radius/depth*segment(cut*depth/(radius*c)-m);
    const bottom=foot*foot*segment(cut/foot);
    const volume=(q*area-h*bottom)/3;
    if(area<1e-9)break;
    y-=(volume-capacity*fraction)/area;
  }
  return Math.min(spill,y);
}

// Rings are reused by the two free surfaces, the falling sheet and the
// concentric low waves. Gradients across neighbouring rings perturb the
// reflected sky, including at the seam. No scene copy or refraction pass.
function skin(group:THREE.Group,name:string,steps:number,rows:number,order:number,roughness:number){
  const geo=new THREE.BufferGeometry(),count=steps*(rows+1);
  const xyz=new THREE.BufferAttribute(new Float32Array(count*3),3).setUsage(THREE.DynamicDrawUsage);
  const normals=new THREE.BufferAttribute(new Float32Array(count*3),3).setUsage(THREE.DynamicDrawUsage);
  const rgba=new THREE.BufferAttribute(new Float32Array(count*4),4).setUsage(THREE.DynamicDrawUsage);
  geo.setAttribute('position',xyz);geo.setAttribute('normal',normals);geo.setAttribute('color',rgba);
  const indices=new Uint16Array(steps*rows*6);
  const sin=new Float64Array(steps),cos=new Float64Array(steps);
  for(let i=0;i<steps;i++){
    sin[i]=Math.sin(tau*i/steps);cos[i]=Math.cos(tau*i/steps);
    for(let j=0;j<rows;j++){
      const a=j*steps+i,b=j*steps+(i+1)%steps;
      indices.set([a,a+steps,b,b,a+steps,b+steps],a*6);
    }
  }
  geo.setIndex(new THREE.BufferAttribute(indices,1));
  const mat=new THREE.MeshStandardMaterial({vertexColors:true,roughness,metalness:.12,
    envMapIntensity:1.85,transparent:true,depthWrite:false,alphaTest:.005});
  const mesh=new THREE.Mesh(geo,mat);
  mesh.name=name;mesh.visible=false;mesh.renderOrder=order;mesh.frustumCulled=false;
  group.add(mesh);
  function finish(){
    const p=xyz.array;
    for(let i=0;i<count;i++){
      const u=i%steps;
      const a=3*(u===0?i+steps-1:i-1),b=3*(u===steps-1?i-steps+1:i+1);
      const l=3*(i<steps?i:i-steps),r=3*(i+steps>=count?i:i+steps);
      const x=p[b]-p[a],y=p[b+1]-p[a+1],z=p[b+2]-p[a+2];
      const dx=p[r]-p[l],dy=p[r+1]-p[l+1],dz=p[r+2]-p[l+2];
      const nx=dy*z-dz*y,ny=dz*x-dx*z,nz=dx*y-dy*x,len=Math.sqrt(nx*nx+ny*ny+nz*nz);
      if(len>1e-12)normals.setXYZ(i,nx/len,ny/len,nz/len);
      else normals.setXYZ(i,0,1,0);
    }
    mesh.visible=xyz.needsUpdate=normals.needsUpdate=rgba.needsUpdate=true;
  }
  return {mesh,steps,rows,sin,cos,xyz,rgba,finish,dispose(){geo.dispose();mat.dispose();}};
}
type Skin=ReturnType<typeof skin>;

const bands=[0,.31,.59,.79,.94,1];

function bucketWater(sheet:Skin,f:WellFrame){
  const c=Math.cos(f.tilt),s=Math.sin(f.tilt),p=f.bucket;
  const y=waterline(f.fill,c,s);
  if(f.fill<.001||p.y+y<W.water-.004){sheet.mesh.visible=false;return;}
  const {steps,sin,cos,xyz,rgba}=sheet;
  // Intersect each of the 32 inner stave edges with the level plane. The
  // clipping line across the foot becomes a chord rather than an ellipse.
  const motion=smooth(f.t,.55,1)*(1-smooth(f.t,6.05,W.duration));
  for(let i=0;i<steps;i++){
    const v=s*cos[i];
    const wall=(y+v*(foot-taper*floor))/(c-v*taper);
    const r=wall<floor?(floor*c-y)/v:foot+taper*(wall-floor);
    const edge=Math.min(.0012*(.7+.3*cos[i]),top*c-brim*v-y);
    const rim=wall+edge/(c-v*taper);
    const wet=rim<floor?(floor*c-y-edge)/v:foot+taper*(rim-floor);
    for(let j=0;j<bands.length;j++){
      const a=bands[j],k=j*steps+i;
      const height=j===bands.length-1?edge:0;
      const radius=j===bands.length-1?wet:r*a;
      const x=radius*sin[i],z=((y+height)*s+radius*cos[i])/c;
      const crest=Math.sin(x*48+z*51-f.t*12)+.48*Math.sin(z*106-x*25+f.t*17.4);
      const rise=.0015*motion*crest*(1-a*a);
      const tint=.75+.093*crest*motion+.13*cos[i]*a-.18*a*a;
      const wood=a**3*(.5+.5*Math.sin(i*Math.PI/4));
      xyz.setXYZ(k,p.x+x,p.y+y+rise+height,p.z+z);
      rgba.setXYZW(k,.135*tint+.081*wood,.302*tint+.036*wood,.345*tint,.81-.22*a**4);
    }
  }
  sheet.finish();
}

// Measured inner profile of the thrown jar, up to the reserve below the
// mouth. Invert each frustum by volume so the rising level slows in the belly.
const jarY=[.012,.017,.042,.070,.098,.116,.129,.139,.154];
const jarR=[.030,.048,.060,.064,.064,.056,.043,W.jarInside,W.jarInside];
const jarVolume=[0];
for(let i=1;i<jarY.length;i++){
  const a=jarR[i-1],b=jarR[i];
  jarVolume.push(jarVolume[i-1]+(jarY[i]-jarY[i-1])*(a*a+a*b+b*b));
}
function jarHeight(level:number){
  const amount=3/Math.PI*capacity*.12*Math.min(1,level);
  let i=1;
  while(amount>jarVolume[i])i++;
  const a=jarR[i-1],b=jarR[i],u=(amount-jarVolume[i-1])/(jarVolume[i]-jarVolume[i-1]);
  const t=b===a?u:(Math.cbrt(a**3+u*(b**3-a**3))-a)/(b-a);
  return jarY[i-1]+(jarY[i]-jarY[i-1])*t;
}
function jarWater(sheet:Skin,f:WellFrame,impact:number){
  const c=Math.cos(f.jarTilt),s=Math.sin(f.jarTilt),p=f.jar;
  const h=jarHeight(f.level),y=p.y+c*h;
  if(f.level<.001||f.jarWeight<.01){sheet.mesh.visible=false;return y;}
  const {steps,rows,sin,cos,xyz,rgba}=sheet;
  for(let i=0;i<steps;i++){
    const k=s*cos[i]/c;
    let j=1;
    while(j<jarY.length-1&&h+k*jarR[j]>jarY[j])j++;
    const m=(jarR[j]-jarR[j-1])/(jarY[j]-jarY[j-1]);
    const r=(jarR[j-1]+(h-jarY[j-1])*m)/(1-k*m);
    for(let l=0;l<=rows;l++){
      const u=l/rows,n=l*steps+i;
      const wave=Math.cos(u*11-f.t*38+sin[i]*.75*u)*(.003*impact+.00035);
      const rise=(1-u)*(wave-.008*impact*(1-u)**4)+u**8*.0011;
      const light=.81+.17*cos[i]+wave*41;
      xyz.setXYZ(n,p.x+r*u*sin[i],Math.max(p.y+.012,y+rise),p.z+h*s+r*u*cos[i]/c);
      rgba.setXYZW(n,.105*light,.249*light,.267*light,.93*f.jarWeight);
    }
  }
  sheet.finish();
  return y;
}

const flight=W.filled-W.endFlow;
const peakAt=(W.startFlow+W.endFlow)*.5;
const rate=capacity*.12*(wellTransfer(peakAt+.001)-wellTransfer(peakAt-.001))/.002;
// The last fraction of a millilitre beads up at the lip.
const apron=3,breakup=W.endFlow-.025;

/** Material launched at time t-age reaches the mouth exactly one flight
 * later. Each cross section carries the same flux Q = pi*a*b*speed as it
 * accelerates. The flattened sheet at the rim rounds into a narrower jet. */
function pour(sheet:Skin,f:WellFrame,aim:WellFrame,jarLine:number){
  const lip=aim.lip,mouth=aim.mouth;
  const first=Math.max(0,f.t-Math.min(breakup,f.releaseAt??Infinity));
  const depth=Math.min(.145,Math.max(.025,mouth.y-jarLine+.004));
  const terminal=(lip.y-mouth.y)/flight+gravity*flight*.5;
  const last=Math.min(f.t-W.startFlow,flight+2*depth/(terminal+Math.sqrt(terminal**2+2*gravity*depth)));
  if(last-first<.0001){sheet.mesh.visible=false;return;}
  const {steps,rows,sin,cos,xyz,rgba}=sheet;
  const vx=(mouth.x-lip.x)/flight,vz=(mouth.z-lip.z)/flight;
  const hSpeed=Math.hypot(vx,vz),ux=vx/hSpeed,uz=vz/hSpeed;
  const sine=Math.sin(f.tilt),cosine=Math.cos(f.tilt);
  for(let j=0;j<=rows;j++){
    const age=first+(last-first)*Math.max(0,j-apron)/(rows-apron);
    const feed=f.t-age;
    const flow=wellFlow(feed);
    const flux=flow*rate;
    const spread=1+.67*(1-smooth(age,0,.083));
    const head=Math.sqrt(flux/(Math.PI*hSpeed))/1.67;
    const vy0=(mouth.y-lip.y-head)/flight+gravity*flight*.5;
    const vy=vy0-gravity*age,speed=Math.sqrt(hSpeed*hSpeed+vy*vy);
    const x=lip.x+vx*age,z=lip.z+vz*age;
    const y=lip.y+head+age*(vy0-gravity*age*.5);
    const neck=first>0?smooth(age-first,0,.011):1;
    const radius=neck*Math.sqrt(flux/(Math.PI*speed));
    const rim=1-smooth(age,0,.058);
    const into=first>0?1:Math.min(1,j/apron);
    const pitch=-vy/speed*(1-rim),vertical=1+(hSpeed/speed-1)*(1-rim);
    const wave=feed*58+.77*Math.sin(feed*35);
    const twist=.63*Math.sin(2.1+feed*19)+.44*Math.sin(4.2+feed*34);
    for(let i=0;i<steps;i++){
      const k=j*steps+i;
      const phi=i*tau/steps;
      const fine=Math.sin(wave+phi*3)+.55*Math.sin(1.61*wave-phi);
      const a=radius*spread*sin[i]*(1+.055*fine);
      const b=radius/spread*cos[i]*(1+.071*fine);
      // The wooden lip curves away on both sides of the low point.
      const sag=rim*(brim-Math.sqrt(brim*brim-a*a));
      const along=b*pitch-sag*cosine-.039*(1-into);
      const high=Math.max(y+b*vertical,lip.y-.5*gravity*age*age)+sine*sag;
      const yy=into===1?high:lip.y-.002+(high-lip.y+.002)*smooth(into,0,1);
      const ridge=Math.max(0,Math.cos(6*phi+twist))**3;
      const bead=Math.max(0,Math.cos(wave*.57-phi*2))**9;
      const pulse=.45+.112*fine+.125*cos[i]+.43*ridge+.41*bead;
      xyz.setXYZ(k,x+uz*a+ux*along,yy,z-ux*a+uz*along);
      rgba.setXYZW(k,.55*pulse,.827*pulse,.894*pulse,(.44+.061*fine+.285*ridge+.115*bead)*into);
    }
  }
  sheet.finish();
}
const emerge=1.499,plunge=5.895;
const impactZ=(f:WellFrame)=>f.splashAt===plunge?.039:0;
function pulse(age:number,r:number,velocity:number){
  if(age<=0||age>.85)return 0;
  const d=r-.122-velocity*age;
  if(d<-.235||d>.118)return 0;
  return smooth(age,0,.093)*(1-smooth(age,.25,.85))*
    Math.exp(-d*d*102)*(1+.78*Math.cos(54*d))*.56;
}

/** A shallow moving patch over the existing water disk. The first dip
 * displaces water, the pail clears it, then a steeper wave travels out
 * from the foot on re-entry. Both edges dissolve into the static mirror. */
function wellWaves(sheet:Skin,f:WellFrame,hit:number){
  const {t}=f,until=f.releaseAt??Infinity;
  const dip=until>.69?t-.69:-1;
  const lift=until>1.19?t-1.19:-1;
  const up=until>emerge?t-emerge:-1;
  if(!(dip>0&&dip<.85||lift>0&&lift<.85||up>0&&up<.85||hit>0&&hit<.85)){
    sheet.mesh.visible=false;return;
  }
  const {steps,rows,sin,cos,xyz,rgba}=sheet;
  const strength=1-smooth(t,W.duration-.135,W.duration);
  if(!strength){sheet.mesh.visible=false;return;}
  const center=hit>0?impactZ(f):0;
  for(let j=0;j<=rows;j++){
    const u=j/rows,r=.084+.423*u;
    const wave=strength*(.69*pulse(dip,r,.754)+.5*pulse(lift,r,.62)+
      .33*pulse(up,r,.51)+pulse(hit,r,.86)+.56*pulse(hit-.135,r,.675));
    const fade=smooth(r,.086,.131)*(1-smooth(r,.465,.52));
    for(let i=0;i<steps;i++){
      const k=j*steps+i,a=i/steps*tau;
      const shimmer=.87+.171*Math.sin(4*a+t*6+r*21)+.122*Math.sin(7*a-t*8);
      const e=wave*shimmer,light=.46+.58*e;
      const radius=r+.021*(shimmer-1)+.007*Math.sin(3*a+t*4);
      xyz.setXYZ(k,radius*sin[i],W.water+.0008+.013*e,center+radius*cos[i]);
      rgba.setXYZW(k,.126*light,.267*light,.292*light,fade*Math.min(.92,1.38*e));
    }
  }
  sheet.finish();
}

// Tiny ballistic drops always follow action time, including on a seek or
// during a pause. Their long axis follows velocity and keeps equal volume.
function droplets(group:THREE.Group){
  const geo=new THREE.IcosahedronGeometry(1);
  const mat=new THREE.MeshStandardMaterial({color:0xb3d4d5,roughness:.117,metalness:.14,
    envMapIntensity:2,transparent:true,opacity:.8,depthWrite:false});
  const mesh=new THREE.InstancedMesh(geo,mat,14);
  mesh.name='Gotas do poço';mesh.renderOrder=4;mesh.visible=false;mesh.frustumCulled=false;
  mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);mesh.count=0;group.add(mesh);
  const obj=new THREE.Object3D(),up=new THREE.Vector3(0,1,0),axis=new THREE.Vector3();
  function drop(x:number,y:number,z:number,dx:number,dy:number,dz:number,age:number,r:number,limit:number){
    const h=y+age*(dy-.5*gravity*age);
    if(h<limit)return;
    axis.set(dx,dy-gravity*age,dz);
    const stretch=1+axis.length()*.4;
    obj.position.set(x+dx*age,h,z+dz*age);
    obj.quaternion.setFromUnitVectors(up,axis.normalize());
    obj.scale.set(r/Math.sqrt(stretch),r*stretch,r/Math.sqrt(stretch));obj.updateMatrix();
    mesh.setMatrixAt(mesh.count++,obj.matrix);
  }
  // Water leaves the damp foot in small beads on the second pull.
  const births=[1.536,1.628,1.99,2.09,2.177,2.21,2.376];
  const points=births.map((t,i)=>{
    const {bucket,tilt}=wellFrame(t),a=i*2.39996;
    const dx=Math.sin(a),dz=Math.cos(a);
    return {x:bucket.x+.087*dx,y:bucket.y-.087*dz*Math.sin(tilt)-.002,
      z:bucket.z+.087*dz*Math.cos(tilt),dx,dz};
  });
  function update(f:WellFrame,hit:number,jarLine:number,aim?:WellFrame){
    const until=f.releaseAt??Infinity;
    mesh.count=0;
    if(f.t>emerge&&f.t<2.8){
      for(let i=0;i<births.length;i++){
        const age=f.t-births[i];
        if(age<0||age>.38||births[i]>until)continue;
        const p=points[i];
        drop(p.x,p.y,p.z,.042*p.dx,-.04,.028+.033*p.dz,age,.0028+.00065*(i%3),W.water);
      }
    }
    if(hit>0&&hit<.43){
      for(let i=0;i<12;i++){
        const age=hit-.006*(i%7)-.046*(i%2);
        if(age<0)continue;
        const a=i*2.39996,dx=Math.sin(a),dz=Math.cos(a);
        const r=.134+.003*(i%4),speed=.205+.084*(i%4);
        drop(r*dx,W.water+.003,impactZ(f)+r*dz,dx*speed,.52+.166*(i%5),dz*speed,age,.0024+.00083*(i%4),W.water);
      }
    }
    if(aim&&f.t>=breakup&&f.t<W.filled+.06){
      const {mouth,lip}=aim;
      for(let i=0;i<2;i++){
        const birth=breakup+.008+i*.016,age=f.t-birth;
        if(birth>until||age<0)continue;
        const r=i?.0026:.0038;
        drop(lip.x+(i?.002:-.003),lip.y+r,lip.z,(mouth.x-lip.x)/flight,
          (mouth.y-lip.y-r)/flight+.5*gravity*flight,(mouth.z-lip.z)/flight,age,r,jarLine);
      }
    }
    if(f.t>4&&f.t<4.68&&f.jarWeight>.01){
      for(let i=0;i<5;i++){
        const birth=4.013+i*.082,age=f.t-birth;
        if(age<0||age>.35||birth-flight>until)continue;
        const p=f.mouth,a=i*2.39996;
        const h=jarHeight(wellTransfer(birth-flight));
        const dy=Math.sqrt(2*gravity*(W.jarHeight-h+.006+.004*(i%3)));
        drop(p.x+.014*Math.sin(a),f.jar.y+h,p.z+.014*Math.cos(a),.043*Math.sin(a),dy,
          .043*Math.cos(a),age,.0018+.0003*(i%3),jarLine);
      }
    }
    mesh.visible=mesh.count>0;
    if(mesh.visible)mesh.instanceMatrix.needsUpdate=true;
  }
  return {update,dispose(){mesh.dispose();geo.dispose();mat.dispose();}};
}

/** One short-lived local assembly, owned by the active lift. */
export function wellWater(){
  const group=new THREE.Group();group.name='Água do poço';
  const bucket=skin(group,'Espelho no balde',32,bands.length-1,2,.129);
  const jar=skin(group,'Água no cantil',20,4,2,.136);
  const stream=skin(group,'Água vertida',18,apron+22,3,.109);
  const waves=skin(group,'Ondas no poço',28,14,1,.104),drops=droplets(group);
  let aim:WellFrame|undefined;
  function update(frame:WellFrame){
    const hit=frame.t-(frame.splashAt??(frame.releaseAt===undefined?plunge:Infinity));
    const pouring=frame.t>W.startFlow&&frame.t<W.filled+.09;
    const emitted=frame.t-flight;
    const impact=emitted>(frame.releaseAt??Infinity)?0:wellFlow(emitted);
    bucketWater(bucket,frame);
    const line=jarWater(jar,frame,impact);
    wellWaves(waves,frame,hit);
    if(pouring){
      if(!aim||frame.floor!==aim.floor)aim=wellFrame(W.startFlow,frame.floor);
      pour(stream,frame,aim,line);
    }else stream.mesh.visible=false;
    drops.update(frame,hit,line,aim);
  }
  function dispose(){
    group.removeFromParent();bucket.dispose();jar.dispose();stream.dispose();waves.dispose();drops.dispose();group.clear();
  }
  return {group,update,dispose};
}
