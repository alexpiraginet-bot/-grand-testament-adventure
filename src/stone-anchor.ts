import * as THREE from 'three/webgpu';
import {attribute,positionLocal,uniform,vec3} from 'three/tsl';
import type {HouseMaps} from './facade-materials.ts';
import {material,type V} from './village-geometry.ts';

// A fictional lake prop. The pierced stone and its remnant of dyed cord are
// one object. Local +X points toward the narrow, worn end of the slab.
const x=-5,z=403,heading=.31;
const eyeX=.214,eyeZ=-.028,tau=2*Math.PI;
const rim=[
  [.485,-.029],[.479,.052],[.452,.111],[.392,.163],[.31,.188],[.243,.181],
  [.166,.205],[.042,.231],[-.07,.244],[-.207,.264],[-.29,.267],[-.389,.24],
  [-.45,.188],[-.491,.121],[-.482,.057],[-.497,-.025],[-.487,-.131],[-.463,-.205],
  [-.425,-.249],[-.362,-.295],[-.286,-.30],[-.189,-.289],[-.116,-.307],[-.012,-.283],
  [.085,-.266],[.159,-.244],[.235,-.238],[.312,-.225],[.38,-.193],[.443,-.139],[.474,-.081],
];
const crown=(u:number,v:number)=>.179-.052*u+.011*Math.sin(11*u+4*v)+.006*Math.sin(23*v-7*u);

class Skin {
  xyz:number[]=[];uv:number[]=[];rgb:number[]=[];idx:number[]=[];
  flow:number[]=[];
  at(u:number,h:number,v:number,s:number,t:number,r:number,g:number,b:number,flex=0){
    this.xyz.push(u,h,v);this.uv.push(s,t);this.rgb.push(r,g,b);this.flow.push(flex);
    return this.flow.length-1;
  }
  bridge(a:number[],b:number[],closed=true){
    for(let i=0;i<(closed?a.length:a.length-1);i++){
      const j=(i+1)%a.length;
      this.idx.push(a[i],a[j],b[j],a[i],b[j],b[i]);
    }
  }
  geometry(rope=false){
    const g=new THREE.BufferGeometry();
    g.setAttribute('position',new THREE.Float32BufferAttribute(this.xyz,3));
    g.setAttribute('uv',new THREE.Float32BufferAttribute(this.uv,2));
    g.setAttribute('color',new THREE.Float32BufferAttribute(this.rgb,3));
    if(rope)g.setAttribute('flex',new THREE.Float32BufferAttribute(this.flow,1));
    g.setIndex(this.idx);g.computeVertexNormals();g.computeBoundingSphere();
    return g;
  }
}

function slab(mobile:boolean){
  const skin=new Skin(),cols=mobile?1:2,n=rim.length*cols;
  const spokes=Array.from({length:n},(_,i)=>{
    const j=Math.floor(i/cols),A=rim[j],B=rim[(j+1)%rim.length];
    const u=i%cols?(A[0]+B[0])*.5+.0018*Math.sin(i*27):A[0];
    const v=i%cols?(A[1]+B[1])*.5+.0016*Math.cos(i*29):A[1];
    const a=Math.atan2(v-eyeZ,u-eyeX),c=Math.cos(a),s=Math.sin(a);
    const worn=.98+.027*Math.cos(5*a+.3)+.017*Math.sin(11*a)+.013*Math.cos(16*a);
    const notch=.007*Math.sin(17*a)+.004*Math.sin(7*a+.3);
    return {u,v,c,s,worn,notch};
  });
  // A continuous annulus, including the underside. Its narrowest section
  // is inside the bore. The mouth flares and is burnished by the old line.
  let last:number[]=[],foot:number[]=[];
  const ring=(section:(u:number,v:number,c:number,s:number,worn:number,notch:number)=>V,
    gain:number,lichen:number,bore=false)=>{
    const row=spokes.map(({u,v,c,s,worn,notch})=>{
      const [U,H,V]=section(u,v,c,s,worn,notch);
      const weather=.92+.09*Math.cos(18*U+3*V)+.056*Math.sin(59*V-16*U);
      const film=lichen*Math.max(0,Math.min(1,.48+.38*Math.cos(31*V+7*U)+.31*Math.sin(29*U-12*V)));
      const line=Math.max(0,1-Math.abs(V-eyeZ)*14)*Math.max(0,Math.min(1,12*(U-.275)));
      const k=gain*weather*(1-.37*line);
      // Unfold the side faces away from the shoulder and contract the
      // UVs toward the centre down the bore. The polished lip stays continuous.
      const radius=.019+.097*Math.max(0,(H+.031)/.195)**1.61;
      const drop=Math.max(0,crown(U,V)-H-.012);
      const norm=drop/Math.max(.12,Math.hypot(U,1.64*V));
      const a=bore?eyeX+c*radius*worn:U*(1+norm);
      const b=bore?eyeZ+s*radius*.92*worn:V*(1+1.64*norm);
      return skin.at(U,H,V,.477+.937*a,.695-.95*b,
        k*(1.37-.87*film),k*(1.74-.37*film),k*(2.74-1.77*film));
    });
    if(last.length)skin.bridge(last,row);else foot=row;
    last=row;
  };
  for(const [r,y,gain] of [[.109,-.031,.16],[.092,.004,.23],[.086,.065,.48],
    [.09,.11,.69],[.098,.142,.94],[.116,.164,1.28]]){
    ring((_u,_v,c,s,w,t)=>[eyeX+c*r*w,y+t*.22,eyeZ+s*r*.92*w],gain,.11,true);
  }
  const steps=mobile?6:11;
  for(let j=0;j<=steps;j++){
    const t=j/steps;
    ring((u,v,c,s,w,notch)=>{
      const U=(eyeX+.131*c*w)*(1-t)+(u-.044*c)*t;
      const V=(eyeZ+.119*s*w)*(1-t)+(v-.044*s)*t;
      const pits=Math.sin(53*U+31*V)*Math.sin(37*V-9*U);
      const h=crown(U,V)+.0038*pits-.006*Math.max(0,-pits-.44);
      return [U,h*(.91+.09*t)+.016*(1-t)+notch*t*.43,V];
    },j===0?1.25:1,.04+.19*t**3);
  }
  for(const [inset,ratio,shade,film] of [[.021,.968,.96,.31],[0,.796,.87,.44],
    [-.006,.43,.75,.72],[.001,.107,.56,.86],[.031,-.19,.32,.61]]){
    ring((u,v,c,s,_w,t)=>[u-inset*c,crown(u,v)*ratio+t,v-inset*s],shade,film);
  }
  skin.bridge(last,foot);
  return skin.geometry();
}

// Two bights share a short whipping. The dyed turns are an identifying
// detail of this fictional owner. Three raised strands follow the curve.
const tail:V[]=[[.499,.062,-.146],[.496,.023,-.18],[.443,.016,-.246],
  [.357,.016,-.28],[.277,.016,-.297],[.218,.02,-.317]];

function line(mobile:boolean){
  const skin=new Skin();
  const hemp:V=[4.18,3.01,1.73],flax:V=[5.2,4,2.47];
  const saffron:V=[8.16,3.58,.31],indigo:V=[.18,.59,3.54];
  function cord(points:V[],radius:number,color:V,loose=false){
    const curve=new THREE.CatmullRomCurve3(points.map(p=>new THREE.Vector3(...p)));
    const length=curve.getLength(),thin=radius<.008;
    const n=thin?(mobile?4:5):(mobile?9:12);
    const segments=Math.max(5,Math.ceil(length/(mobile?.017:.009)));
    const basis=curve.computeFrenetFrames(segments,false);
    const at=curve.getSpacedPoints(segments);
    let previous:number[]=[];
    for(let j=0;j<=segments;j++){
      const t=j/segments,d=t*length,bare=loose?Math.max(0,(t-.65)/.35):0;
      const row:number[]=[];
      for(let i=0;i<=n;i++){
        const a=i*tau/n,strand=thin?0:Math.cos(a*3-d*194);
        const taper=thin?1-.9*bare**4:1-.62*THREE.MathUtils.smoothstep(t,.98,1);
        const r=radius*(.935+.105*strand)*taper;
        const p=at[j].clone().addScaledVector(basis.normals[j],r*Math.cos(a))
          .addScaledVector(basis.binormals[j],r*Math.sin(a));
        const k=(.86+.21*strand)*(.77+.24*Math.cos(a-.9))*(p.y<.02?.72:1);
        row.push(skin.at(p.x,p.y,p.z,i/n*.27-d*.48,d*2.02,
          k*color[0],k*color[1],k*color[2],.006*bare*bare));
      }
      if(j)skin.bridge(previous,row,false);
      previous=row;
    }
  }
  for(const side of [-1,1]){
    const v=eyeZ+side*.015;
    const path:V[]=[
      [.282,-.042,v],[.282,.078,v],[.288,.13,v],[.305,.161,v],[.327,.176,v],
      [.354,.172,v],[.381,.169,v],[.428,.169,v],
    ];
    if(side>0)path.push([.469,.151,v],[.497,.115,v],[.5,.069,v],[.487,.019,v],[.424,-.041,v]);
    else path.push([.474,.153,-.065],[.495,.119,-.108],...tail);
    cord(path,.0156,side>0?hemp:flax);
  }
  const wraps=9,n=mobile?12:18;
  for(let j=0;j<wraps;j++){
    const dye=j===2||j===6?indigo:saffron;
    let last:number[]=[];
    for(const [step,r,gain] of [[0,.78,.39],[.27,1,.87],[.68,1.05,1.13],[1,.84,.66]]){
      const row:number[]=[];
      for(let i=0;i<n;i++){
        const a=tau*i/n,u=.333+.0119*(j+step)+.002*Math.sin(a+j*.26);
        const y=.17+(r*.021)*Math.cos(a);
        const v=eyeZ+r*.038*Math.sin(a);
        const k=gain*(.93+.12*Math.sin(a*3+.67*j));
        row.push(skin.at(u,y,v,u*1.5,i/n*.62,k*dye[0],k*dye[1],k*dye[2]));
      }
      if(last.length)skin.bridge(last,row);
      last=row;
    }
  }
  // A tucked end at the back of the whipping, and loose fibres on the bed.
  cord([[.421,.168,-.057],[.438,.185,-.054],[.451,.188,-.061],
    [.457,.165,-.078],[.478,.164,-.094],[.476,.156,-.132]],.0059,saffron,true);
  for(let i=0;i<(mobile?4:7);i++){
    const angle=tau*i/7,dy=.009*Math.cos(angle),dv=.011*Math.sin(angle);
    const end=.124+.037*Math.sin(i*3.1+.2);
    cord([[.242,.016+dy,-.308+dv],[.216,.02+dy,-.317+dv],[.18,.025+dy,-.328+dv*2],
      [end,.018+dy+.01*(i%3),-.323+dv*3]],.0054,i%3?flax:hemp,true);
  }
  return skin.geometry(true);
}

// Soft occlusion follows the actual outline and the inside of the eye.
// Even this ground pass has an open centre.
function shade(){
  const xyz:number[]=[],rgba:number[]=[],idx:number[]=[];
  const n=rim.length;
  for(const [j,[scale,alpha]] of [[0,.1],[.09,.76],[.96,.88],[1.09,.43],[1.29,0]].entries()){
    for(let i=0;i<n;i++){
      const [u,v]=rim[i];
      const angle=Math.atan2(v-eyeZ,u-eyeX);
      if(j<2)xyz.push(eyeX+(.02+scale)*Math.cos(angle),.0024,eyeZ+(.02+scale)*Math.sin(angle));
      else xyz.push(u*(1+(scale-1)*.3),.0024,v*scale);
      rgba.push(.009,.015,.012,alpha);
      if(j){
        const a=(j-1)*n+i,b=(j-1)*n+(i+1)%n;
        idx.push(a,b,b+n,a,b+n,a+n);
      }
    }
  }
  const remnant=new THREE.CatmullRomCurve3([...tail.map(p=>new THREE.Vector3(...p)),
    new THREE.Vector3(.124,.021,-.324)]);
  for(let i=0;i<=18;i++){
    const t=i/18,p=remnant.getPointAt(t),d=remnant.getTangentAt(t);
    const end=Math.min(1,t*7,(1-t)*4);
    const a=xyz.length/3;
    for(const side of [-1,-.4,0,.4,1]){
      xyz.push(p.x-.046*side*d.z,.0024,p.z+.046*side*d.x);
      rgba.push(.009,.015,.012,.46*end*(1-Math.abs(side)));
    }
    if(i)for(let k=a;k<a+4;k++)idx.push(k-5,k-4,k+1,k-5,k+1,k);
  }
  const g=new THREE.BufferGeometry();
  g.setAttribute('position',new THREE.Float32BufferAttribute(xyz,3));
  g.setAttribute('color',new THREE.Float32BufferAttribute(rgba,4));g.setIndex(idx);
  g.computeVertexNormals();g.computeBoundingSphere();return g;
}

export function stoneAnchor(floor:(x:number,z:number)=>number,maps:HouseMaps,mobile:boolean){
  const group=new THREE.Group();group.name='Âncora de pedra';group.visible=false;
  const y=floor(x,z);
  const dx=floor(x+.5,z)-floor(x-.5,z),dz=floor(x,z+.5)-floor(x,z-.5);
  const normal=new THREE.Vector3(-dx,1,-dz).normalize();
  const axis=new THREE.Vector3(Math.cos(heading),0,-Math.sin(heading)).projectOnPlane(normal).normalize();
  const across=new THREE.Vector3().crossVectors(axis,normal);
  group.position.set(x,y,z);
  group.quaternion.setFromRotationMatrix(new THREE.Matrix4().makeBasis(axis,normal,across));
  const point={x,y:y+.15,z};
  const clock=uniform(0);
  const cord=new THREE.MeshStandardNodeMaterial({...maps.reed,vertexColors:true,
    roughness:1,metalness:0,normalScale:new THREE.Vector2(.39,.39)});
  const flex=attribute('flex','float');
  cord.positionNode=positionLocal.add(vec3(clock.mul(1.4).sin(),clock.mul(1.7).cos().mul(.46),
    clock.mul(1.11).sin()).mul(flex));
  const rock=new THREE.Mesh(slab(mobile),material(maps.earth,.63));
  const rope=new THREE.Mesh(line(mobile),cord);
  const shadow=new THREE.Mesh(shade(),new THREE.MeshBasicMaterial({vertexColors:true,
    transparent:true,depthWrite:false,polygonOffset:true,polygonOffsetFactor:-1,polygonOffsetUnits:-1}));
  rock.name='Pedra perfurada';rope.name='Amarra de açafrão e anil';shadow.name='Contato com a areia';
  rock.material.name='lake-bed-anchor-stone';cord.name='lake-bed-anchor-cord';
  rock.receiveShadow=rope.receiveShadow=true;
  shadow.renderOrder=-2;
  group.add(rock,rope,shadow);
  let disposed=false;
  function update(t:number,active:boolean){
    if(disposed)return;
    group.visible=active&&Number.isFinite(t);
    if(group.visible)clock.value=t;
  }
  function dispose(){
    if(disposed)return;
    disposed=true;group.visible=false;group.removeFromParent();
    for(const m of [rock,rope,shadow]){m.geometry.dispose();m.material.dispose();}
    group.clear();
  }
  return {group,update,point,dispose};
}
