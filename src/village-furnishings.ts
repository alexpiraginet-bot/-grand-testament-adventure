import * as THREE from 'three/webgpu';
import { type Dwelling,type FixtureKind } from './dwelling-plan.ts';
import { Faces,block,material,tint,type V } from './village-geometry.ts';
import type { HouseMaps } from './facade-materials.ts';
import { fixturePoint, type Household } from './household.ts';
import { rng } from './world-layout.ts';
import type { Vec2 } from './missions.ts';
import {interiors} from './interiores.ts';

const clay=tint(0xf3b889,2.45), ochre=tint(0x7c3920,1.96), linen=tint(0xffe0ba,3.2);
const basalt=tint(0x969eac,1.05),dark=tint(0x583925,1.21);

export function waterJar(){
  const f=new Faces(.75);
  f.lathe(0,0,0,[[.001,0],[.116,0,.36],[.123,.027,.54],[.118,.061,.66],
    [.184,.13,.86],[.256,.31],[.271,.421],[.26,.49],[.232,.554],[.151,.634],
    [.102,.659],[.09,.694],[.091,.727],[.122,.738],[.126,.756],[.111,.767],
    [.083,.76,.58],[.073,.717,.19],[.082,.659,.1],[.167,.577,.07],[.001,.56,.04]],clay,20);
  f.lathe(0,0,0,[[.255,.51],[.25,.526],[.239,.552]],ochre,20);
  f.lathe(0,0,0,[[.225,.565],[.218,.573]],linen,20);
  f.lathe(0,0,0,[[.197,.593],[.183,.607]],ochre,20);
  for(const s of [-1,1]){
    const points:V[]=[[s*.087,.692,0],[s*.151,.715,0],[s*.207,.712,0],
      [s*.235,.671,0],[s*.229,.604,0],[s*.198,.578,0]];
    for(let i=1;i<points.length;i++)f.pole(points[i-1],points[i],.023,clay,7,1);
  }
  return f.geometry();
}

function grain(){
  const f=new Faces(.7),twig=tint(0xeac194,2.08),r=rng(184);
  f.lathe(0,0,0,[[.18,.006,.28],[.191,.02,.66],[.286,.501],[.287,.535],[.245,.531],[.002,.511]],twig);
  for(let j=0;j<15;j++){
    const y=.024+j*.0355,radius=.192+j*.00695;
    f.lathe(0,y,0,[[radius,0,.62],[radius+.007,.019],[radius+.003,.033]],j%6===3?ochre:twig);
  }
  for(let i=0;i<12;i++){
    const a=i*Math.PI/6,x=Math.sin(a),z=Math.cos(a);
    f.pole([x*.199,.02,z*.199],[x*.303,.55,z*.303],.011,dark,4);
  }
  f.lathe(0,0,0,[[.28,.526],[.167,.589],[.008,.628]],linen,16);
  for(let i=0;i<64;i++){
    const a=r()*Math.PI*2,l=Math.sqrt(r())*.247;
    const x=Math.sin(a)*l,z=Math.cos(a)*l,y=.627-l*.33;
    f.pole([x,y,z],[x+.018,y+.003,z-.017],.009,tint(0xf2cf85,2+r()*1.7),4,.82);
  }
  return f.geometry();
}

function oven(){
  const f=new Faces(1.24);
  f.lathe(0,0,0,[[.465,0,.38],[.473,.118,.81],[.451,.275],[.434,.47],
    [.422,.66],[.366,.842],[.269,.93],[.214,.963],[.232,.994],[.238,1.02],
    [.229,1.04],[.169,1.035,.59],[.157,.989,.14],[.192,.87,.09],[.003,.759,.06]],clay,22);
  f.lathe(0,0,0,[[.441,.364],[.451,.389],[.437,.414]],ochre,22);
  // Dark oven mouth, lip and firewood on the court side.
  f.box(block(0,.19,.452,.353,.244,.04),tint(0x241c17));
  f.box(block(0,.053,.458,.55,.082,.194),basalt,.5,1);
  for(const side of [-1,1])f.box(block(side*.213,.218,.466,.09,.28,.097),clay);
  f.box(block(0,.356,.458,.47,.087,.102),clay);
  for(let j=0;j<3;j++)f.pole([j*.093-.086,.115,.4],[j*.095-.086,.135,.59-j*.03],.034,dark,7);
  return f.geometry();
}

function mill(rotor:boolean){
  const f=new Faces(1.25);
  if(rotor){
    f.lathe(0,0,0,[[.304,.302,.47],[.321,.331],[.309,.402],[.244,.431],
      [.096,.447],[.051,.432,.65],[.05,.33,.2],[.002,.317,.2]],basalt,20);
    f.pole([.214,.394,0],[.228,.659,.007],.029,ochre,8,.93);
    f.pole([.216,.579,0],[.231,.659,.007],.038,clay,8,.94);
  }else{
    f.lathe(0,0,0,[[.317,0,.34],[.353,.05,.67],[.344,.193],[.362,.263],
      [.351,.29],[.258,.306,.7],[.001,.302]],basalt,20);
  }
  return f.geometry();
}

function lamp(){
  const f=new Faces(.8);
  f.lathe(0,0,0,[[.202,0,.34],[.211,.07,.74],[.139,.121],[.096,.32],
    [.139,.55],[.205,.631],[.206,.657],[.01,.66]],basalt);
  f.lathe(0,0,0,[[.061,.66,.56],[.149,.694],[.151,.729],[.083,.766],[.047,.789],[.038,.775],
    [.043,.746,.2],[.001,.728,.11]],clay);
  f.pole([0,.722,0],[0,.811,.006],.012,dark,6);
  return f.geometry();
}

function mat(){
  const f=new Faces(1.07);
  f.box(block(0,.023,0,1.27,.035,1.72),tint(0xffcb8b,4.14),.6,.85);
  for(const s of [-1,1]){
    f.box(block(0,.044,s*.71,1.259,.008,.138),tint(0x7b3830,3.52));
    f.box(block(0,.047,s*.72,1.261,.008,.028),tint(0xffd395,4.87));
    f.box(block(0,.047,s*.589,1.261,.008,.023),tint(0x512d23,3.58));
    for(let i=0;i<20;i++){
      const x=(i-9.5)*.062;
      f.quad([x,.037,s*.85],[x+.028,.037,s*.85],[x+.034,.016,s*.941],[x-.006,.018,s*.951],
        tint(0xffe0af,4),.033,.135);
    }
  }
  f.pole([-.51,.142,-.53],[.518,.142,-.53],.113,tint(0xf8eee0,4.25),10,1);
  f.box(block(.327,.065,.176,.492,.064,.657),tint(0x88442c,4.89));
  return f.geometry();
}

type Part=FixtureKind|'rotor'|'flame'|'embers'|'shade';
type Mount={house:number;kind:FixtureKind;x:number;y:number;z:number;rot:number;size:number};

export function softTexture(){
  const w=64,rgba=new Uint8Array(w*w*4);
  for(let j=0;j<w;j++)for(let i=0;i<w;i++){
    const r=Math.hypot((i+.5)*2/w-1,(j+.5)*2/w-1);
    rgba.set([255,255,255,Math.round(255*Math.max(0,1-r*r)**3)],(j*w+i)*4);
  }
  const tex=new THREE.DataTexture(rgba,w,w,THREE.RGBAFormat);
  tex.magFilter=THREE.LinearFilter;tex.minFilter=THREE.LinearFilter;tex.needsUpdate=true;
  return tex;
}

/** Only nearby contents enter the instance buffers. Lamps outside the current
 * courtyard can glow but cannot throw light through a solid wall. */
export function furnishings(homes:Dwelling[],life:Household,maps:HouseMaps,mobile:boolean){
  const group=new THREE.Group();group.name='Ofícios e casas';
  const glaze=material(maps.earth,.26),rock=material(maps.stone,.95),woven=material(maps.reed,.47);
  const flame=new Faces();
  flame.lathe(0,0,0,[[0,0],[.032,.036],[.019,.084],[.002,.156]],tint(0xffc868),7);
  const glow=new THREE.MeshBasicMaterial({color:new THREE.Color(3.1,1.4,.35),toneMapped:false});
  const ember=new THREE.MeshBasicMaterial({color:0xff832f,toneMapped:false});
  const shade=new THREE.MeshBasicMaterial({map:softTexture(),transparent:true,opacity:.64,color:0x1c110a,depthWrite:false});
  const rooms=interiors(homes,maps,mobile,shade.map!);
  group.add(rooms.group);
  const open=(id:number)=>life.physics.doors.get(id)?.open===true;
  const pools=new Map<Part,THREE.InstancedMesh>();
  const add=(key:Part,geo:THREE.BufferGeometry,mat:THREE.Material,shadow=true)=>{
    const im=new THREE.InstancedMesh(geo,mat,homes.length*(key==='shade'?4:1));
    im.name='Casa / '+key;im.castShadow=im.receiveShadow=shadow;
    im.count=0;im.frustumCulled=false;im.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    group.add(im);pools.set(key,im);
  };
  add('water',waterJar(),glaze);add('grain',grain(),glaze);add('oven',oven(),glaze);
  add('mill',mill(false),rock);add('rotor',mill(true),rock);add('lamp',lamp(),glaze);
  add('mat',mat(),woven,false);add('flame',flame.geometry(),glow,false);
  add('embers',new THREE.BoxGeometry(.279,.094,.014),ember,false);
  add('shade',new THREE.PlaneGeometry(1,1).rotateX(-Math.PI/2),shade,false);
  const fixtures:Mount[]=homes.flatMap(h=>h.fixtures.map(f=>({
    house:h.id,kind:f.kind,...fixturePoint(h,f),y:h.plan.y,
    rot:h.plan.rot+(f.kind==='mat'?0:Math.atan2(-f.x,-f.z)),size:f.radius,
  })));
  const light=new THREE.PointLight(0xffa451,0,4.6,1.83);
  light.name='Luz do pátio';group.add(light);
  const halo=new THREE.Sprite(new THREE.SpriteMaterial({map:shade.map,color:0xffb658,opacity:.6,
    transparent:true,blending:THREE.AdditiveBlending,depthWrite:false,toneMapped:false}));
  halo.scale.setScalar(.56);group.add(halo);
  const o=new THREE.Object3D();
  const put=(key:Part,p:Mount,y=0,z=0,rot=p.rot,scale=1)=>{
    const im=pools.get(key)!;
    o.position.set(p.x+Math.sin(p.rot)*z,p.y+y,p.z+Math.cos(p.rot)*z);
    o.rotation.set(0,rot,0);
    o.scale.setScalar(scale);o.updateMatrix();im.setMatrixAt(im.count++,o.matrix);
  };
  const range=mobile?23:39;
  let local:Mount[]=[],lastX=Infinity,lastZ=Infinity;
  function update(p:Vec2,time:number){
    if(Math.hypot(p.x-lastX,p.z-lastZ)>2){
      lastX=p.x;lastZ=p.z;
      local=fixtures.filter(a=>(a.x-p.x)**2+(a.z-p.z)**2<range*range);
    }
    const here=life.physics.at(p.x,p.z)?.id;
    rooms.update(p,here,open);
    let nearest=Infinity;
    light.intensity=0;halo.visible=false;
    for(const im of pools.values())im.count=0;
    for(const a of local){
      if(a.kind==='mat'&&rooms.active.has(a.house))continue;
      put(a.kind,a);
      if(a.size)put('shade',a,.008,0,a.rot,a.size*4.7);
      const active=life.job?.house===a.house&&life.job.kind===a.kind;
      const flicker=.96+.055*Math.sin(time*13+a.x)+.063*Math.sin(time*24.63+a.z);
      if(a.kind==='mill')put('rotor',a,0,0,a.rot+(active?time*5.1:0));
      if(a.kind==='lamp'&&life.lamps.has(a.house)||a.kind==='oven'&&active){
        const wick=a.kind==='lamp',y=wick ? .797:.21,z=wick?0:.48;
        if(wick)put('flame',a,y,0,a.rot,flicker);
        else put('embers',a,y,z);
        const dist=Math.hypot(p.x-a.x,p.z-a.z);
        if(here===a.house&&dist<nearest){
          nearest=dist;
          halo.visible=true;
          halo.position.set(a.x+Math.sin(a.rot)*z,a.y+y+.08,a.z+Math.cos(a.rot)*z);
          light.position.copy(halo.position);light.position.y+=.14;
          light.intensity=(wick?3.4:6)*flicker;
        }
      }
    }
    for(const im of pools.values()){
      im.visible=im.count>0;
      if(im.visible)im.instanceMatrix.needsUpdate=true;
    }
  }
  return {group,update};
}
