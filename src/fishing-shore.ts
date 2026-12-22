import * as THREE from 'three/webgpu';
import {attribute,positionLocal,smoothstep,uniform,vec3} from 'three/tsl';
import type {HouseMaps} from './facade-materials.ts';
import type {CoverOptions} from './ground-cover-layout.ts';
import {Surface} from './harbor-mesh.ts';
import type {Terrain} from './terrain.ts';
import {renderedGroundHeight} from './village-house-placement.ts';
import {distanceToSegment,insideObstacle,rng} from './world-layout.ts';
import {banks} from './fishing-shore-bank.ts';
import {tackle,type ShorePlane} from './fishing-shore-tackle.ts';

// Three feathered masks share a texture. Damp deposits on the sand
// have a broken edge. The shorter shadows immediately under the gear
// and the roots are denser. Sunlight still casts the directional shadows.
function contactMask(){
  const size=64,bytes=new Uint8Array(size*size*12),noise=rng(332);
  for(let y=0;y<3*size;y++)for(let x=0;x<size;x++){
    const a=(x+.5)/size*2-1,b=(y%size+.5)/size*2-1;
    const trace=y<size,rough=y<2*size;
    const d=Math.hypot(a,b)*(1+(trace?.21:rough?.068:.024)*Math.cos(6*a+9*b)*Math.sin(11*a-4*b));
    const opacity=(1-THREE.MathUtils.smoothstep(d,.19,trace?.8:.974))*(trace?.23:rough?.31:.59)
      *(trace?.46+.54*noise():.83+.17*noise());
    bytes.set([255,255,255,Math.round(255*opacity)],4*(x+y*size));
  }
  const mask=new THREE.DataTexture(bytes,size,3*size);
  mask.magFilter=THREE.LinearFilter;mask.minFilter=THREE.LinearMipmapLinearFilter;
  mask.generateMipmaps=true;mask.needsUpdate=true;return mask;
}

function materials(maps:HouseMaps,low:boolean){
  const surface=(name:string,key:keyof HouseMaps,strength:number,roughness:number)=>{
    const m=new THREE.MeshStandardMaterial({vertexColors:true,side:THREE.DoubleSide,roughness,metalness:0,
      ...(low?{map:maps[key]?.map??null}:maps[key]),normalScale:new THREE.Vector2(strength,strength)});
    m.name=name;return m;
  };
  const rock=surface('Basalto da margem','paving',.72,.83);
  const wood=surface('Fibras e madeira da pesca','wood',.46,.94);
  const contact=new THREE.MeshBasicMaterial({color:0x21160b,map:contactMask(),transparent:true,
    depthWrite:false,polygonOffset:true,polygonOffsetFactor:-1,polygonOffsetUnits:-1,toneMapped:false});
  const clock=uniform(0),centre=uniform(new THREE.Vector2());
  const leaf=new THREE.MeshStandardNodeMaterial({side:THREE.DoubleSide,vertexColors:true,roughness:.9});
  leaf.name='Juncos da margem';
  if(!low){
    const x=positionLocal.x,z=positionLocal.z;
    const swell=x.mul(.27).add(z.mul(.31)).add(clock.mul(1.34)).sin();
    const wave=x.mul(1.44).sub(z.mul(2.82)).add(clock.mul(3.32)).sin();
    const gust=swell.mul(.55).add(wave.mul(.29)).add(.45);
    const delta=positionLocal.xz.sub(centre);
    const press=smoothstep(.06,.53,delta.length()).oneMinus();
    const flow=vec3(gust.mul(.061),wave.mul(.007),gust.mul(.032).add(wave.mul(.02)));
    const give=vec3(delta.x.mul(1.75),-.27,delta.y.mul(1.75)).mul(press);
    leaf.positionNode=positionLocal.add(flow.add(give).mul(attribute('flex','float')));
  }
  return {rock,wood,contact,leaf,clock,centre};
}

function prepare(terrain:Terrain,options:CoverOptions,boat:boolean){
  const {simao,barco,barco_margem:shore}=terrain.meta.points;
  const [ax,az]=boat?shore:simao;
  const bodies=[...options.obstacles,...options.doors].filter(o=>
    Math.hypot(o.x-ax,o.z-az)<64+Math.hypot(o.hx,o.hz));
  const roots=options.trees.filter(o=>Math.hypot(o.x-ax,o.z-az)<64+o.r);
  const routes=options.routes.filter(s=>distanceToSegment(ax,az,s)<64+s.r);
  const ground=(x:number,z:number)=>renderedGroundHeight(terrain,x,z);
  const shoreLength=Math.hypot(barco[0]-ax,barco[1]-az)||1;
  const dx=(barco[0]-ax)/shoreLength,dz=(barco[1]-az)/shoreLength;
  // Keep a clear apron for both crews, including the landward side of
  // the landing. Reserve the same space when the optional cast is absent.
  function clear(x:number,z:number,r:number){
    if(!terrain.inside(x,z,1+r)||ground(x,z)>.235)return false;
    if(boat){
      const along=(x-ax)*dz-(z-az)*dx,depth=(x-ax)*dx+(z-az)*dz;
      if(Math.abs(along)<2.19+r&&depth>-5-r&&depth<.2+r)return false;
      if(Math.abs(along)<4.64+r&&Math.abs(depth-2.65)<1.47+r)return false;
    }else if(Math.hypot(x-ax,z-az)<3.37+r||Math.hypot(x-ax-3.2,z-az+.31)<2.22+r)return false;
    return !routes.some(s=>distanceToSegment(x,z,s)<s.r+.24+r)
      &&!bodies.some(o=>insideObstacle(x,z,o,.27+r))
      &&!roots.some(o=>Math.hypot(o.x-x,o.z-z)<o.r+.24+r);
  }
  const low=options.low,ultra=!low&&options.ultra;
  const contact=new Surface();
  const shade:ShorePlane['shade']=(x,z,rx,rz,angle,kind)=>{
    if(low&&kind!=='shadow')return;
    let reach=Math.hypot(rx,rz);
    for(const path of routes)reach=Math.min(reach,distanceToSegment(x,z,path)-path.r-.25);
    if(reach<.05)return;
    const fit=reach/Math.hypot(rx,rz);
    rx*=fit;rz*=fit;
    const c=Math.cos(angle),s=Math.sin(angle);
    contact.patch(Math.ceil(rx*2.84),Math.ceil(rz*2.84),(u,v)=>{
      const a=rx*(2*u-1),b=rz*(1-2*v),px=x+c*a+s*b,pz=z-s*a+c*b;
      return [px,ground(px,pz)+.0018,pz];
    },1,1/3,kind==='shadow'?2/3:kind==='damp'?1/3:0);
  };
  return {ax,az,ground,clear,shade,low,ultra,contact};
}

/** Both fishing encounters share the terrain, weather, photographed maps
 * and sun. Only soft growth and objects below a step are added, never
 * colliders, elevations, routes, text, targets or changes to the episode. */
export function fishingShore(terrain:Terrain,maps:HouseMaps,options:CoverOptions){
  const group=new THREE.Group(),low=options.low,ultra=options.ultra&&!low;
  const m=materials(maps,low);
  const stats={profile:low?'light':ultra?'ultra':'high',trays:0,nets:0,coils:0,clumps:0,plates:0,canes:0,shells:0,
    draws:0,triangles:0,totalTriangles:0};
  const batches:{mesh:THREE.Mesh;range:number;triangles:number;ax:number;az:number}[]=[];
  group.name='Margens da pesca';
  for(const boat of [false,true]){
    const site=prepare(terrain,options,boat),{ax,az}=site;
    const {plant,rock,drift,plates,clumps,canes,shells}=banks(site,boat);
    const {surface,trays,coils,nets}=tackle(site,boat);
    stats.trays+=trays;stats.coils+=coils;stats.nets+=nets;
    stats.plates+=plates;stats.clumps+=clumps;stats.canes+=canes;stats.shells+=shells;
    function add(s:Surface,material:THREE.Material,name:string,metres:number){
      if(!s.count)return;
      const mesh=s.mesh(material,name,material!==m.contact&&(!low||material!==m.wood));
      if(material===m.contact){mesh.renderOrder=-2;mesh.receiveShadow=false;}
      if(material===m.leaf&&!low){
        const pos=mesh.geometry.attributes.position;
        const flex=Float32Array.from({length:pos.count},(_,i)=>
          Math.max(0,pos.getY(i)-site.ground(pos.getX(i),pos.getZ(i)))**1.64);
        mesh.geometry.setAttribute('flex',new THREE.BufferAttribute(flex,1));
        mesh.geometry.boundingSphere!.radius+=1.25;
      }
      const triangles=mesh.geometry.index!.count/3;
      mesh.visible=false;group.add(mesh);stats.totalTriangles+=triangles;
      batches.push({mesh,range:metres**2,triangles,ax,az});
    }
    add(plant,m.leaf,'Juncos e espigas',low?79:ultra?121:102);
    add(rock,m.rock,'Lajes da praia',low?64:ultra?89:76);
    add(drift,m.wood,'Canas trazidas pelo lago',low?39:ultra?64:55);
    add(surface,m.wood,boat?'Conserto da rede':'Cestos e cordame',low?22:ultra?42:33);
    add(site.contact,m.contact,'Areia úmida',low?46:ultra?73:62);
  }
  let disposed=false;
  function update(x:number,z:number,t=0){
    if(disposed||!Number.isFinite(x+z+t))return;
    m.centre.value.set(x,z);m.clock.value=t;stats.draws=stats.triangles=0;
    for(const b of batches){
      b.mesh.visible=(b.ax-x)**2+(b.az-z)**2<b.range;
      if(b.mesh.visible){stats.draws++;stats.triangles+=b.triangles;}
    }
    group.visible=stats.draws>0;
  }
  function dispose(){
    if(disposed)return;
    disposed=true;group.removeFromParent();group.clear();
    for(const b of batches)b.mesh.geometry.dispose();
    m.contact.map?.dispose();
    for(const mat of [m.contact,m.wood,m.leaf,m.rock])mat.dispose();
    batches.length=stats.draws=stats.triangles=0;
  }
  return {group,update,stats,dispose};
}
