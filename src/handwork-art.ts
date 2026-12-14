import * as THREE from 'three/webgpu';
import {Faces,block,material,tint,type V} from './village-geometry.ts';
import {softTexture} from './village-furnishings.ts';
import {rng} from './world-layout.ts';
import {BOARD,type Worktop} from './handwork-layout.ts';
import {brokenPottery} from './handwork-debris.ts';
import {MAX_BREAKS,type Breakage} from './handwork-fracture.ts';
import {CLAY_SECTIONS,HANDLE_PATH,MAX_PARTS} from './handwork-clay.ts';
import {TYPES,type Piece,type ItemKind} from './handwork-physics.ts';
import type {HouseMaps} from './facade-materials.ts';

const TAU=Math.PI*2;
const clay=tint(0xc27546,1.17),rouge=tint(0x692e21),cream=tint(0xf3cc92),root=tint(0x57351f);
const wicker=tint(0xd3a260),straw=tint(0xe8cb82),dyed=tint(0x8a482e);
type Colour=THREE.Color;
type Section=readonly [number,number,number?,Colour?];

/** Indexed strips with seams (smoothed only in the angular direction).
 * Distinct profiles for the turned clay, individual wicker canes and cord. */
class Skin{
  p:number[]=[];uv:number[]=[];c:number[]=[];indices:number[]=[];seams:number[]=[];
  point(x:number,y:number,z:number,u:number,v:number,col:Colour,f:number){
    this.p.push(x,y,z);this.uv.push(u,v);this.c.push(col.r*f,col.g*f,col.b*f);
  }
  strip(n:number,rows:number,draw:(i:number,j:number)=>void){
    for(let j=0;j<=rows;j++){
      const offset=this.p.length/3;
      this.seams.push(offset,offset+n);
      for(let i=0;i<=n;i++){
        draw(i,j);if(!i||!j)continue;
        const c=offset+i,a=c-n-2;
        this.indices.push(a,c-1,a+1,a+1,c-1,c);
      }
    }
  }
  lathe(profile:readonly Section[],n:number,colour:Colour,surface=0){
    this.strip(n,profile.length-1,(i,j)=>{
      const [r,h,f=1,col=colour]=profile[j];
      const u=i/n,t=u*TAU,old=1+.002*Math.cos(t*3)+.002*Math.sin(11*t+3*h);
      this.point(Math.cos(t)*r*old,h,Math.sin(t)*r*old,u,surface?h/surface*.85+.08:.01,
        col,f*(.974+.026*Math.sin(5*t+4*h)));
    });
  }
  /** The section need not be round. Wide, flat strands form the weft. */
  cord(at:(s:number)=>V,segments:number,axis:V,r1:number,r2:number,n:number,col:Colour){
    const knot=new THREE.Vector3(),tangent=new THREE.Vector3(),one=new THREE.Vector3(),two=new THREE.Vector3();
    const p=new THREE.Vector3(),up=new THREE.Vector3(...axis);
    this.strip(n,segments,(i,j)=>{
      if(i===0){
        const s=j/segments;
        knot.fromArray(at(s));
        tangent.fromArray(at(Math.min(1,s+.0003))).sub(p.fromArray(at(Math.max(0,s-.0003)))).normalize();
        one.crossVectors(tangent,up).normalize();two.crossVectors(one,tangent);
      }
      const u=i/n,t=u*TAU;
      p.copy(knot).addScaledVector(one,r1*Math.cos(t)).addScaledVector(two,r2*Math.sin(t));
      this.point(p.x,p.y,p.z,u,.02,col,.91+.09*Math.cos(t));
    });
  }
  geometry(){
    const geometry=new THREE.BufferGeometry();
    geometry.setAttribute('position',new THREE.Float32BufferAttribute(this.p,3));
    geometry.setAttribute('uv',new THREE.Float32BufferAttribute(this.uv,2));
    geometry.setAttribute('color',new THREE.Float32BufferAttribute(this.c,3));
    geometry.setIndex(this.indices);geometry.computeVertexNormals();
    const n=geometry.getAttribute('normal'),p=new THREE.Vector3(),q=new THREE.Vector3();
    for(let i=0;i<this.seams.length;i+=2){
      const a=this.seams[i],b=this.seams[i+1];
      p.fromBufferAttribute(n,a).add(q.fromBufferAttribute(n,b)).normalize();
      n.setXYZ(a,p.x,p.y,p.z);n.setXYZ(b,p.x,p.y,p.z);
    }
    geometry.computeBoundingSphere();
    return geometry;
  }
}

function vessel(kind:'jar'|'bowl',detail:boolean){
  const skin=new Skin(),jar=kind==='jar';
  const profile:Section[]=CLAY_SECTIONS[kind].map(([r,y,f,paint])=>[r,y,f,paint==='rim'?rouge:paint==='slip'?cream:clay]);
  skin.lathe(detail?profile:profile.filter((_,j)=>j%2===0||j===profile.length-1),detail?52:16,clay,TYPES[kind].height);
  if(jar)for(const s of [-1,1]){
    const curve=new THREE.CatmullRomCurve3(HANDLE_PATH.map(([x,y])=>new THREE.Vector3(x*s,y,.002*Math.sin(y*42))));
    skin.cord(t=>curve.getPoint(t).toArray(),detail?21:7,[0,0,1],.014,.017,detail?10:5,clay);
    if(detail){
      for(const z of [-.006,.006])skin.cord(t=>{
        const v=curve.getPoint(.11+.75*t),q=curve.getTangent(.11+.75*t);
        return [v.x-s*q.y*.013,v.y+s*q.x*.013,v.z+z];
      },18,[0,0,1],.0025,.0025,4,root);
    }
  }
  return skin.geometry();
}

/** Alternating arch over/under each upright. The bottom is closed and both
 * sides of the lip are present, including when a photo looks down inside. */
function basket(detail:boolean){
  const skin=new Skin(),rand=rng(7403);
  const polar=(t:number,r:number,h:number):V=>[Math.cos(t)*r,h,Math.sin(t)*r];
  const radius=(t:number)=>.142+.078*t-.011*t**4;
  if(detail){
    const uprights=32;
    for(let k=0;k<uprights;k++){
      const a=TAU*k/uprights;
      skin.cord(t=>polar(a+.016*t,radius(t),.012+t*.209),8,[0,0,1],.0049,.0054,5,
        k%5===0?wicker:straw);
    }
    const courses=15;
    for(let k=0;k<courses;k++){
      const v=(k+.5)/courses,h=.012+v*.209;
      const palette=k===4||k===10||k===11?dyed:k===5||k===9?straw:wicker;
      const col=palette.clone().multiplyScalar(.79+rand()*.26);
      skin.cord(u=>{
        const a=TAU*u+.016*v,s=Math.cos(u*Math.PI*uprights+k*Math.PI);
        return polar(a,radius(v)+s*.0076,h+.0004*Math.sin(5*a));
      },uprights*4,[0,1,0],.004,.0087,6,col);
    }
    for(let i=0;i<2;i++){
      const loop=(u:number)=>{
        const a=TAU*u,t=a*36+i*Math.PI;
        return polar(a,.209+.005*Math.cos(t),.221+.005*Math.sin(t));
      };
      skin.cord(loop,216,[0,1,0],.0076,.0076,5,i?wicker:straw);
    }
    skin.cord(u=>polar(TAU*9*u,.012+.134*u,.017),225,[0,1,0],.0075,.006,5,wicker);
  }else{
    skin.lathe([[.136,.01,.52],[.166,.07,.91],[.174,.082,1,dyed],[.184,.099,1,dyed],
      [.195,.16],[.204,.18,1,dyed],[.207,.216],[.218,.226,1,straw],[.196,.232,1,straw],
      [.186,.209,.72],[.132,.024,.43]],16,wicker);
  }
  skin.lathe([[.001,0,.32],[.137,0,.38],[.149,.009,.63],[.144,.018],[.132,.018,.54],[.001,.014,.32]],detail?42:16,wicker);
  return skin.geometry();
}

function yarn(detail:boolean){
  const skin=new Skin();
  const profile:Section[]=[],n=detail?20:9;
  for(let i=0;i<=n;i++){
    const t=i/n*Math.PI,c=Math.cos(t);
    profile.push([Math.max(.0001,Math.sin(t)*.106),.112-c*(.106+.006*c**8),.67]);
  }
  skin.lathe(profile,detail?32:12,dyed);
  const strands=detail?7:2;
  const q=new THREE.Quaternion(),p=new THREE.Vector3();
  for(let i=0;i<(detail?6:3);i++){
    q.setFromEuler(new THREE.Euler(.51*i,2.43*i,.345*i));
    for(let k=0;k<strands;k++){
      const y=(k-(strands-1)/2)*.0088,ring=Math.sqrt(.107**2-y*y);
      skin.cord(u=>{
        const a=u*TAU;
        p.set(Math.cos(a)*ring,y+.002*Math.sin(2*a),Math.sin(a)*ring).applyQuaternion(q);
        return [p.x,p.y+.112,p.z];
      },detail?33:16,[0,1,0],.0044,.0046,detail?5:3,k%3===1?dyed:root);
    }
  }
  return skin.geometry();
}

/** Five boards, pegged cleats and raking braces. Tops line up with the
 * contact plane. Legs extend below the lowest permitted corner of the DEM. */
function trestle(detail:boolean){
  const g=new Faces(.974);
  const sand=tint(0xd7b18c,1.42),dark=tint(0x886745,1.1),cap=tint(0xe8d5a4),sienna=tint(0x714329);
  const y=BOARD.height;
  const w=BOARD.width,depth=BOARD.depth/5;
  for(let i=0;i<5;i++){
    const z=(i-2)*depth,dy=i===0||i===3?-.001:0;
    const len=w-.015*Math.cos(4*i)**2;
    const colour=i===1||i===4?sand:cap;
    if(!detail)g.box(block(0,y-.026+dy,z,len,.052,depth-.004),colour,.76,1);
    else {
      // Worn bevels catch the low sun without a high-resolution normal map.
      g.box(block(0,y-.029+dy,z,len,.046,depth-.004),colour,.69,1);
      const hx=len/2,hz=depth/2-.002;
      const edge=(i:number,j:number,shrink=0):V=>[i*(hx-shrink),y+dy-.006+shrink,z+j*(hz-shrink)];
      g.quad(edge(-1,1,.006),edge(1,1,.006),edge(1,-1,.006),edge(-1,-1,.006),colour,len,depth,-hx,-z);
      for(const s of [-1,1]){
        g.quad(edge(-s,s),edge(s,s),edge(s,s,.006),edge(-s,s,.006),colour,len,.009,-hx,-z);
        g.quad(edge(s,s),edge(s,-s),edge(s,-s,.006),edge(s,s,.006),colour,depth,.009,-z,-hx);
        g.pole([s*.684,y+dy-.013,z],[s*.684,y+dy+.0008,z],.009,sienna,8,.97);
      }
    }
  }
  for(const s of [-1,1]){
    const x=s*.682;
    g.box(block(x,y-.104,0,.114,.111,.764),dark,.83,.72);
    for(const sign of [-1,1]){
      const z=sign*.263;
      g.pole([x+.068*s,-.149,z+.071*sign],[x,y-.078,z],.057,dark,detail?9:5,.93);
      if(detail){
        for(const j of [0,1,2,3]){
          const h=y-.18-.011*j;
          g.lathe(x+.014*s,h,z+.014*sign,[[.056,0,.71],[.06,.005],[.056,.011]],sand,10);
        }
        g.pole([x,y-.109,z],[x+s*.061,y-.109,z],.014,sienna,9);
        g.pole([x*.99,.325,z],[x*.53,y-.082,z],.034,sand,7,.93);
      }
    }
    g.box(block(x*1.038,.231,0,.092,.082,.718),sand,.78,.87);
    g.box(block(0,y-.121,s*.278,1.42,.095,.062),dark,.88,.77);
  }
  g.box(block(0,.252,0,1.593,.071,.084),sand,.74,.88);
  return g.geometry();
}

/** Clay pigment and wheel grooves in vessel UVs. A deterministic slip
 * decoration, entirely generated in memory, independent of camera position. */
function earthenware(small:boolean){
  const n=small?192:384,rand=rng(1011);
  const paint=new Uint8Array(n*n*4),normal=new Uint8Array(n*n*4);
  const put=(array:Uint8Array,i:number,r:number,g:number,b:number)=>{
    array[i]=Math.max(0,Math.min(255,r));array[i+1]=Math.max(0,Math.min(255,g));
    array[i+2]=Math.max(0,Math.min(255,b));array[i+3]=255;
  };
  for(let j=0;j<n;j++){
    const y=j/n;
    const wheel=3.2*Math.cos(284*y+1.2*Math.sin(34*y))+2*Math.sin(452*y);
    for(let i=0;i<n;i++){
      const index=(j*n+i)*4,u=i/n,a=TAU*u;
      const v=y+.0018*Math.sin(4*a+11*y)+.0012*Math.sin(a*7);
      const line=(k:number,w:number)=>Math.abs(v-k)<w;
      const wave=.522+.022*(4*Math.abs((u*24)%1-.5)-1);
      const ink=line(.46,.006)||line(.579,.008)||line(.603,.006)||line(wave,.004)||line(.158,.009);
      const light=line(.478,.005)||line(.558,.004)||line(wave+.013,.004);
      const pitting=rand(),grain=rand()*18+wheel+5*Math.sin(22*v+3*a)-Math.max(0,pitting-.972)*2400;
      const base=ink?132:light?243:205;
      put(paint,index,base+grain,(ink?98:light?251:201)+grain,(ink?87:light?237:191)+grain);
      put(normal,index,124+rand()*8,124+rand()*8+wheel*1.2,254);
    }
  }
  const texture=(bytes:Uint8Array)=>{
    const image=new THREE.DataTexture(bytes,n,n,THREE.RGBAFormat);
    image.minFilter=THREE.LinearMipmapLinearFilter;image.magFilter=THREE.LinearFilter;
    image.generateMipmaps=true;image.wrapS=THREE.RepeatWrapping;image.needsUpdate=true;
    return image;
  };
  const map=texture(paint);map.colorSpace=THREE.SRGBColorSpace;
  return new THREE.MeshStandardMaterial({map,normalMap:texture(normal),normalScale:new THREE.Vector2(.53,.57),
    color:tint(0xfffbef,1.73),vertexColors:true,roughness:.69});
}
type Variant='trestle'|ItemKind;
export function workGeometry(kind:Variant,high:boolean){
  if(kind==='trestle')return trestle(high);
  if(kind==='basket')return basket(high);
  if(kind==='yarn')return yarn(high);
  return vessel(kind,high);
}

type Position=Pick<Piece,'x'|'y'|'z'>;
const d2=(a:{x:number;z:number},b:{x:number;z:number})=>(a.x-b.x)**2+(a.z-b.z)**2;
const clayTones=[0xfff9ed,0xd5a784,0xebb990,0xffdfbf,0xe3d0b2];
/** The same meshes represent a pot on the table, falling or in the hero's
 * hands. Bins are shared among all work sites, including contact shadows. */
export function handworkArt(maps:HouseMaps,tables:Worktop[],mobile:boolean){
  const group=new THREE.Group();group.name='Ofícios de Cafarnaum';
  const capacity=tables.length*2+1,wood=material(maps.wood,.56);
  const pottery=earthenware(mobile);
  const cane=new THREE.MeshStandardMaterial({vertexColors:true,roughness:.92,color:tint(0xfff1e8,1.04)});
  const shade=new THREE.MeshBasicMaterial({map:softTexture(),transparent:true,color:0x261509,opacity:.58,depthWrite:false,polygonOffset:true,polygonOffsetFactor:-1});
  const all:THREE.InstancedMesh[]=[];
  const pool=(geo:THREE.BufferGeometry,mat:THREE.Material,n:number,name:string)=>{
    const mesh=new THREE.InstancedMesh(geo,mat,n);
    mesh.name=name;
    mesh.count=0;mesh.visible=false;mesh.frustumCulled=false;
    mesh.castShadow=mesh.receiveShadow=mat!==shade;
    mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    group.add(mesh);all.push(mesh);
    return mesh;
  };
  const bin=(kind:Variant,mat:THREE.Material)=>({
    close:pool(workGeometry(kind,true),mat,capacity,kind+' próximo'),
    far:pool(workGeometry(kind,false),mat,capacity,kind+' distante'),
  });
  const bins={jar:bin('jar',pottery),basket:bin('basket',cane),yarn:bin('yarn',cane),bowl:bin('bowl',pottery),trestle:bin('trestle',wood)};
  const pads=pool(new THREE.PlaneGeometry(1,1).rotateX(-Math.PI/2),shade,capacity*3+MAX_BREAKS*MAX_PARTS,'Contato');
  const obj=new THREE.Object3D();
  const col=new THREE.Color(),axis=new THREE.Vector3();
  const add=(mesh:THREE.InstancedMesh,colour?:number)=>{
    const index=mesh.count++;
    obj.updateMatrix();mesh.setMatrixAt(index,obj.matrix);
    if(colour)mesh.setColorAt(index,col.setHex(colour));
  };
  const shadow=(x:number,y:number,z:number,diameter:number,ax=0,az=0)=>{
    obj.position.set(x,y+.003,z);obj.scale.setScalar(diameter);obj.rotation.set(ax,0,az);add(pads);
  };
  const near=(mobile?8:14)**2,far=(mobile?34:62)**2;
  function begin(p:{x:number;z:number}){
    for(const batch of all)batch.count=0;
    for(const t of tables){
      const d=d2(t,p);
      if(d>far)continue;
      obj.position.set(t.x,t.y,t.z);obj.rotation.set(0,t.rot,0);obj.scale.setScalar(1);
      add(d<near?bins.trestle.close:bins.trestle.far,clayTones[t.id%5]);
    }
  }
  function draw(p:{x:number;z:number},v:Piece,at:Position,yaw:number,shadows:boolean){
    const d=d2(p,at);
    if(d>far)return;
    const b=bins[v.kind],props=TYPES[v.kind];
    const tiltLift=props.foot*Math.hypot(v.leanX,v.leanZ);
    obj.position.set(at.x,at.y+tiltLift,at.z);
    obj.scale.setScalar(1);
    obj.rotation.set(v.leanX+v.normalX,yaw,v.leanZ+v.normalZ,'XZY');
    if(v.kind==='yarn'){
      obj.position.y+=props.radius;
      axis.set(Math.cos(v.rollAxis),0,-Math.sin(v.rollAxis));
      obj.rotateOnWorldAxis(axis,v.roll);
      obj.translateY(-props.radius);
    }
    add(d<near?b.close:b.far,clayTones[Math.abs(v.id)%5]);
    if(shadows&&d<near*2)shadow(at.x,at.y,at.z,props.radius*3.1,v.normalX,v.normalZ);
  }
  let fragments:ReturnType<typeof brokenPottery>|undefined;
  function debris(p:{x:number;z:number},all:readonly Breakage[]){
    if(!fragments&&all.length){
      fragments=brokenPottery(pottery,clayTones,mobile);
      group.add(fragments.mesh);
    }
    fragments?.draw(all,p,near*3,shadow);
  }
  function end(){
    for(const batch of all){
      batch.visible=batch.count>0;
      if(!batch.visible)continue;
      batch.instanceMatrix.needsUpdate=true;
      if(batch.instanceColor)batch.instanceColor.needsUpdate=true;
    }
  }
  return {group,begin,draw,debris,end};
}
