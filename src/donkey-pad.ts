import * as THREE from 'three/webgpu';

const cx=.089,cy=.693,scale=1.6224251,pi=Math.PI;
const {sin,cos,abs}=Math;
const {lerp,smoothstep}=THREE.MathUtils;
const v=(x=0,y=0,z=0)=>new THREE.Vector3(x,y,z);
// R8 has the same body and skin in both profiles. The zero-time idle
// transform includes the asset's axis correction and a 43.5mm drop.
const rest=new THREE.Matrix4().makeRotationY(-pi/2).scale(v(scale,scale,scale)).setPosition(0,-.0435,0);
const bind=rest.clone().invert();

type Fit={p:THREE.Vector3;weights:number[]};

// Read the original skin in bind space. Index faces once by azimuth
// and length so a fitting ray tests only its own patch of the coat.
function tailor(mesh:THREE.SkinnedMesh){
  const {position,skinIndex,skinWeight}=mesh.geometry.attributes,index=mesh.geometry.index!;
  const points:THREE.Vector3[]=[],angles:number[]=[];
  const az=64,len=44,bin=(z:number)=>Math.floor((z+.20)*len/.60);
  const bins=Array.from({length:az*len},()=>[] as number[]);
  for(let i=0;i<position.count;i++){
    const p=v().fromBufferAttribute(position,i).applyMatrix4(rest);
    points.push(p);angles.push(Math.atan2(p.x-cx,p.y-cy)*az/(2*pi));
  }
  for(let i=0;i<index.count;i+=3){
    const a=index.getX(i),b=index.getX(i+1),c=index.getX(i+2);
    const from=Math.max(0,bin(Math.min(points[a].z,points[b].z,points[c].z)));
    const to=Math.min(len-1,bin(Math.max(points[a].z,points[b].z,points[c].z)));
    if(to<from)continue;
    const A=angles[a],B=angles[b]+az*Math.round((A-angles[b])/az),C=angles[c]+az*Math.round((A-angles[c])/az);
    const lo=Math.floor(Math.min(A,B,C)),hi=Math.floor(Math.max(A,B,C));
    for(let j=from;j<=to;j++)for(let k=lo;k<=hi;k++)bins[j*az+(k+az)%az].push(i);
  }
  const ray=new THREE.Ray(v(cx,cy,0)),hit=v(),bary=v(),weights=new Float64Array(mesh.skeleton.bones.length);
  return (angle:number,z:number,offset:number):Fit=>{
    ray.origin.z=z;ray.direction.set(sin(angle),cos(angle),0);
    let nearest=Infinity,face=-1;
    for(const i of bins[bin(z)*az+(Math.floor(angle*az/(2*pi))+az)%az]){
      if(!ray.intersectTriangle(points[index.getX(i)],points[index.getX(i+1)],points[index.getX(i+2)],false,hit))continue;
      const r=hit.distanceTo(ray.origin);
      if(r<nearest){nearest=r;face=i;}
    }
    if(face<0)throw Error('Missing R8 flank at '+angle+' / '+z);
    ray.at(nearest,hit);
    THREE.Triangle.getBarycoord(hit,points[index.getX(face)],points[index.getX(face+1)],points[index.getX(face+2)],bary);
    weights.fill(0);
    for(let k=0;k<3;k++)for(let j=0;j<4;j++){
      const i=index.getX(face+k);
      weights[skinIndex.getComponent(i,j)]+=skinWeight.getComponent(i,j)*bary.getComponent(k);
    }
    return {p:hit.clone().addScaledVector(ray.direction,offset),weights:Array.from(weights)};
  };
}

// One small mipmapped atlas. Irregular weft under madder and indigo
// borders, undyed warp, a leather band and bias-laid strands of flax.
function weave(){
  const w=512,h=256,pixels=new Uint8ClampedArray(w*h*4);
  const wool=0xb08961,indigo=0x33414a,madder=0x86392d,flax=0xe1bc85,earth=0x5f3728;
  const warp=Array.from({length:w},(_,x)=>.018*sin(x*.7));
  const fleck=Array.from({length:w+2*h},(_,x)=>.044*sin(x*.036));
  const weft=Array.from({length:h},(_,y)=>.96+.023*sin(y*3.2));
  let seed=1531;
  for(let y=0;y<h;y++)for(let x=0;x<w;x++){
    const n=4*(y*w+x),thread=x%2===y%2;
    seed=Math.imul(seed,1664525)+1013904223|0;
    let c=wool,light=weft[y]+(seed>>>24)*.00042+(thread ? .063 : -.063)+warp[x];
    if(y<208){
      const u=Math.min(x,511-x),t=Math.min(y,207-y);
      const border=Math.min(u,t);
      if(border<3)c=earth;
      else if(border<5)c=flax;
      else if(border<9)c=madder;
      else if(border<11)c=indigo;
      else if(border<13)c=flax;
      else if(u<32){
        const diamond=abs((y+3)%20-10)+abs(u-22);
        c=diamond<3?madder:diamond<5?flax:diamond<8?indigo:diamond<10?flax:indigo;
      }else if(u<34)c=flax;
      else if(u<38||t<21)c=madder;
      else if(u<40||t<23)c=flax;
      else if(u<43||t<25||t===29)c=indigo;
      else if(u===47||u===52||t===32)c=madder;
      else if(u>91&&u<99)c=u===93||u===96?flax:madder;
      else light+=fleck[x+y*2];
    }else if(y<232){
      const k=abs(y-219.5);
      c=k>9?0x44281f:k>6&&k<8&&x%8<6?flax:0x885237;
    }else{
      const twist=sin((x/12-(y-232)/8)*pi*2);
      c=flax;light*=.84+.17*twist-.23*Math.max(0,-twist)**5;
    }
    pixels[n]=(c>>16)*light;pixels[n+1]=(c>>8&255)*light;pixels[n+2]=(c&255)*light;pixels[n+3]=255;
  }
  const map=new THREE.DataTexture(new Uint8Array(pixels.buffer),w,h);
  map.colorSpace=THREE.SRGBColorSpace;map.generateMipmaps=true;map.anisotropy=4;
  map.magFilter=THREE.LinearFilter;map.minFilter=THREE.LinearMipmapLinearFilter;map.needsUpdate=true;
  return map;
}

function pattern(mesh:THREE.SkinnedMesh){
  const fit=tailor(mesh),pos:number[]=[],ids:number[]=[],weights:number[]=[],uv:number[]=[],shade:number[]=[],index:number[]=[];
  const vertex=({p,weights:w}:Fit,u:number,t:number,light=1)=>{
    const idx=pos.length/3;
    pos.push(p.x,p.y,p.z);uv.push(u,t);shade.push(light,light,light);
    // Keep the four largest influences of the triangle, as on the coat.
    const used:number[]=[];
    for(let i=0;i<w.length;i++)if(w[i]>1e-7)used.push(i);
    used.sort((a,b)=>w[b]-w[a]);
    let total=0;
    for(let i=0;i<4;i++)total+=w[used[i]]??0;
    for(let i=0;i<4;i++){ids.push(used[i]??0);weights.push((w[used[i]]??0)/total);}
    return idx;
  };
  const quad=(a:number,b:number,c:number,d:number)=>index.push(a,b,c,c,b,d);
  const U=44,V=26;
  const blanket=(i:number,j:number,inset=0)=>{
    const u=i*2/U-1,t=j/V,k=abs(u);
    const angle=u*(1.58+.116*sin(t*pi)-.106*(1-t)**3);
    const z=-.16+.52*t+.033*smoothstep(k,.78,1)*(1-2*t)**5;
    const edge=Math.min(i,U-i,j,V-j);
    const loft=.021+.010*(1-smoothstep(k,.04,.72))-.004*Number(!edge);
    const fold=k*k*(.0022*sin(j*1.72+i*.17)+.0018*cos(j*2.63-i*.23));
    const s=fit(angle,z,lerp(loft+fold,.007,inset));
    return vertex(s,(i/U*509+1.5)/512,(t*205+1.5)/256,(1-inset*.63)*(1-.065*k));
  };
  for(let j=0;j<=V;j++)for(let i=0;i<=U;i++){
    const a=blanket(i,j);
    if(i&&j)quad(a-U-2,a-1,a-U-1,a);
  }
  // Roll all four edges into the darker underside.
  const rim:number[]=[];
  for(let i=0;i<U;i++)rim.push(i);
  for(let j=0;j<V;j++)rim.push(j*(U+1)+U);
  for(let i=U;i>0;i--)rim.push(V*(U+1)+i);
  for(let j=V;j>0;j--)rim.push(j*(U+1));
  const under=rim.map(a=>blanket(a%(U+1),Math.floor(a/(U+1)),1));
  rim.forEach((a,i)=>{const j=(i+1)%rim.length;quad(a,rim[j],under[i],under[j]);});

  // The cinch lies behind the elbows. Bring it over the blanket on
  // both flanks, with a small return of leather around the handhold.
  const end=.92,anchor=(side:number)=>fit(side*end,-.083,.049);
  for(let j=0;j<=64;j++)for(let i=0;i<=4;i++){
    const angle=lerp(end,2*pi-end,j/64),depth=Math.min(angle,2*pi-angle);
    const z=-.083+.142*smoothstep(depth,end,2.23)+(i-2)*.014;
    const d=.033-.020*smoothstep(depth,1.68,1.91)+.009*(1-smoothstep(depth,end,end+.17));
    const a=vertex(fit(angle,z,d-.003*abs(i-2)),.05+.9*j/64,(208.5+23*i/4)/256);
    if(i&&j)quad(a-6,a-5,a-1,a);
  }

  // Twine lashings close the leather tabs. Short bundles of warp
  // finish the lower selvedge, well clear of both legs and cinch.
  for(const side of [-1,1]){
    const {p,weights}=anchor(side);
    const radial=v(side*sin(end),cos(end),0),across=v(side*cos(end),-sin(end),0);
    for(let k=0;k<=10;k++)for(let j=0;j<=10;j++){
      const a=j*pi/5,b=pi*(k/10-.5),r=(.0225+.0025*cos(k*3.14))*cos(b);
      const q=p.clone().addScaledVector(radial,.004+r*cos(a)).addScaledVector(across,.022*sin(b));
      q.z+=r*sin(a);
      const i=vertex({p:q,weights},.34+.17*j/10,(232.5+23*k/10)/256,.79);
      if(j&&k)quad(i-12,i-11,i-1,i);
    }
    for(let k=1;k<V;k++){
      const t=k/V,z=-.16+.52*t+.033*(1-2*t)**5;
      if(z>-.067&&z<.028)continue;
      const at=fit(side*(1.58+.116*sin(t*pi)-.106*(1-t)**3),z,.013);
      for(let j=0;j<4;j++)for(let h=0;h<=5;h++){
        const a=h*2*pi/5,r=[.0034,.005,.003,.0054][j],q=at.p.clone();
        q.y+=.004-[0,.007,.012,.024+.006*sin(13.2*k)][j];
        q.x+=side*(r*cos(a)+j*.0013);q.z+=r*sin(a)+.001*j*cos(k);
        const i=vertex({p:q,weights:at.weights},.1+k*.021+h*.001,(233+j*7)/256,j===1 ? .4 : .78);
        if(j&&h)quad(i-7,i-6,i-1,i);
      }
    }
  }

  // The grip is transverse. On release its centre rests at the
  // withers and spare length hangs on either side of the neck.
  const start=pos.length/3,N=80,S=10;
  // Extra falls on the two cheeks while the rider gathers the slack.
  // These measured poses keep the loop within a few mm of one length.
  const drops=[.012,.0215,.03,.037,.042,.045,.0475,.043,0];
  const line=(t:number,drop:number)=>{
    const half=(s:number)=>{
      const p=(x:number,y:number,z:number)=>v(cx+s*x,y,z),h=lerp(1.026,1.187,t);
      const low=[p(.211,.801,-.139),p(.219,.816,-.221),p(.157,.915,-.23),p(.127,.994,-.213)];
      const high=[p(.213,.903,-.102),p(.198,1.029,-.16),p(.174,1.14,-.197),p(.148,1.181,-.207)];
      low.forEach((q,i)=>q.lerp(high[i],t));
      low[0].addScaledVector(v(s*.13,-.86,0),drop);
      low[1].addScaledVector(v(s*.14,-1,-.28),drop);
      return [anchor(s).p,...low,p(.105,h,-.207),p(.05,h,-.207)];
    };
    return new THREE.CatmullRomCurve3([...half(-1),v(cx,lerp(1.021,1.184,t),-.207),...half(1).reverse()]);
  };
  const frames=(path:THREE.CatmullRomCurve3)=>{
    let out=v(0,0,1);
    return Array.from({length:N+1},(_,i)=>{
      const t=i/N,tangent=path.getTangentAt(t);
      out=out.clone().projectOnPlane(tangent).normalize();
      return {p:path.getPointAt(t),n:out,b:v().crossVectors(tangent,out)};
    });
  };
  const curves=drops.map((d,i)=>frames(line(i/(drops.length-1),d)));
  const lifts=drops.map(()=>({points:[] as number[],normals:[] as number[]}));
  for(let i=0;i<=N;i++){
    const t=i/N,k=Math.min(i,N-i),a=anchor(i<N/2?-1:1);
    const w=a.weights.map((x,id)=>lerp(x,Number(id===0),smoothstep(k,0,11)));
    for(let j=0;j<=S;j++){
      const angle=2*pi*j/S;
      const r=(k<4 ? .018 : k===4 ? .016 : .014)+.0008*cos(3*angle-3*i);
      const point=({p,n,b}:typeof curves[number][number])=>p.clone().addScaledVector(n,r*cos(angle)).addScaledVector(b,r*sin(angle));
      const at=vertex({p:point(curves[0][i]),weights:w},.01+.98*t,(232.5+23*j/S)/256,k<5 ? .59 : 1);
      curves.forEach((curve,k)=>{
        const {p,n,b}=curve[i],q=n.clone().multiplyScalar(cos(angle)).addScaledVector(b,sin(angle));
        lifts[k].normals.push(q.x,q.y,q.z);
        q.multiplyScalar(r).add(p);lifts[k].points.push(q.x,q.y,q.z);
      });
      if(i&&j)quad(at-S-2,at-S-1,at-1,at);
    }
  }
  const geometry=new THREE.BufferGeometry();
  geometry.setAttribute('position',new THREE.Float32BufferAttribute(pos,3));
  geometry.setAttribute('uv',new THREE.Float32BufferAttribute(uv,2));
  geometry.setAttribute('color',new THREE.Float32BufferAttribute(shade,3));
  geometry.setAttribute('skinIndex',new THREE.Uint16BufferAttribute(ids,4));
  geometry.setAttribute('skinWeight',new THREE.Float32BufferAttribute(weights,4));
  geometry.setIndex(index);geometry.computeVertexNormals();
  return {geometry,atlas:weave(),start:start*3,lifts:lifts.map(l=>({
    points:Float32Array.from(l.points),normals:Float32Array.from(l.normals)}))};
}

// Cache the cut, never an actor's animated positions or skeleton.
const patterns=new WeakMap<THREE.BufferGeometry,ReturnType<typeof pattern>>();

function mountable(scene:THREE.Object3D){
  const body=scene.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh|undefined;
  if(body?.geometry.index?.count!==53064||body.geometry.attributes.position.count!==11073||
    body.skeleton?.bones[0]?.name.replace('::','')!=='tripoRoot')return null;
  const shape=patterns.get(body.geometry)??pattern(body);
  patterns.set(body.geometry,shape);
  return {body,shape};
}

/** Optional warm-up on the approved GLB before making any clones. */
export function prepareDonkeyPad(scene:THREE.Object3D){mountable(scene);}

/** Points are in the actor's unscaled local frame (forward -Z). Call
 * after mixing the gait. Lift 0 for a free rope, 1 when held. */
export function donkeyPad(root:THREE.Group,scene:THREE.Object3D){
  const ready=mountable(scene);if(!ready)return null;
  const {body,shape}=ready,geometry=shape.geometry.clone();
  const position=geometry.getAttribute('position') as THREE.BufferAttribute;
  const normal=geometry.getAttribute('normal') as THREE.BufferAttribute;
  position.setUsage(THREE.DynamicDrawUsage);normal.setUsage(THREE.DynamicDrawUsage);
  const material=new THREE.MeshStandardMaterial({map:shape.atlas.clone(),roughness:.91,vertexColors:true,side:THREE.DoubleSide});
  const cloth=new THREE.SkinnedMesh(geometry,material),group=new THREE.Group();
  cloth.bind(body.skeleton,bind);
  cloth.frustumCulled=false;cloth.castShadow=cloth.receiveShadow=true;
  cloth.name='Manta de lã e corda';group.name='Arreio do jumento';group.add(cloth);root.add(group);
  const seat=v(),leftHand=v(),rightHand=v(),leftKnee=v(),rightKnee=v(),change=new THREE.Matrix4();
  let previous=-1,disposed=false;
  const interpolate=(attr:THREE.BufferAttribute,a:Float32Array,b:Float32Array,t:number)=>{
    for(let i=0;i<a.length;i++)attr.array[shape.start+i]=lerp(a[i],b[i],t);
    attr.clearUpdateRanges();attr.addUpdateRange(shape.start,a.length);attr.needsUpdate=true;
  };
  function update(motion?:THREE.Matrix4,lift=1){
    if(disposed)return;
    const t=Number.isFinite(lift)?THREE.MathUtils.clamp(lift,0,1):0;
    if(t!==previous){
      const {lifts}=shape;
      const phase=t*(lifts.length-1),k=Math.min(lifts.length-2,Math.floor(phase));
      const low=lifts[k],high=lifts[k+1];
      interpolate(position,low.points,high.points,phase-k);
      interpolate(normal,low.normals,high.normals,phase-k);
      previous=t;
    }
    if(motion)change.copy(motion);
    else{
      const bone=body.skeleton.bones[0];bone.updateWorldMatrix(true,false);
      change.copy(root.matrixWorld).invert().multiply(bone.matrixWorld).multiply(body.skeleton.boneInverses[0]).multiply(bind);
    }
    seat.set(cx,1.002,.08).applyMatrix4(change);
    leftKnee.set(cx-.308,.8,-.156).applyMatrix4(change);
    rightKnee.set(cx+.308,.8,-.156).applyMatrix4(change);
    const h=lerp(1.026,1.187,t);
    leftHand.set(cx-.105,h,-.207).applyMatrix4(change);
    rightHand.set(cx+.105,h,-.207).applyMatrix4(change);
  }
  function dispose(){
    if(disposed)return;
    disposed=true;group.removeFromParent();geometry.dispose();material.map!.dispose();material.dispose();
  }
  update();
  return {group,seat,leftHand,rightHand,leftKnee,rightKnee,update,dispose};
}
