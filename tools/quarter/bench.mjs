// Node 24. No canvas, network, drivers, or real texture payloads. Run with
// node tools/quarter/bench.mjs [mobile] to count submitted geometry directly.
import * as THREE from 'three/webgpu';
import {fixture} from './fixture.ts';
const mobile=process.argv.includes('mobile');
const usage=process.threadCpuUsage??process.cpuUsage;
const begin=usage();
const {town,street,market}=fixture(mobile);
const scene=new THREE.Group();
scene.add(town.group,street.group,market.group);
const cpu=delta=>delta.user+delta.system;
const origin={x:-9.1,z:35.1};
sync(origin,0);
const prepareMs=cpu(usage(begin))/1e3;
const buffers=()=>{
  const countBuffers=new Set();
  scene.traverse(obj=>{
    if(!obj.isMesh)return;
    for(const a of [obj.geometry.index,...Object.values(obj.geometry.attributes),obj.instanceColor,obj.instanceMatrix]){
      if(a)countBuffers.add(a.array.buffer);
    }
  });
  return [...countBuffers].reduce((total,b)=>total+b.byteLength,0);
};
const initialBytes=buffers();
for(let i=0;i<150;i++)town.sync(origin);
const preparedBytes=buffers();
scene.updateMatrixWorld(true);
const point=(x,z)=>({x,z});
const views=[
  ['origin',point(-9.1,35.1),[-9.058,9.812,30.788],[-9.1,9.097,35.1]],
  ['baker',point(-7.49,40.7),[-10.32,9.21,34.88],[-5.73,9,40.81]],
  ['plaza',point(-93,19),[-88.77,11.52,23.45],[-93.17,10.87,19.67]],
  ['lane',point(-8.13,43.65),[-8.13,9.14,43.65],[-6.76,8.24,51.14]],
  ['roof',point(-15,31),[-15,14.2,31],[-6,8,41]],
  ['side',point(-91,-60),[-91,14,-60],[-110,11,-31]],
];
const view=new THREE.PerspectiveCamera(mobile?62:52,mobile?390/844:16/9,.1,60000);
const shadow=new THREE.OrthographicCamera(-18,18,18,-18,1,220);
const projection=new THREE.Matrix4(),frustum=new THREE.Frustum();
function count(camera,shadowPass=false){
  camera.updateMatrixWorld();
  frustum.setFromProjectionMatrix(projection.multiplyMatrices(camera.projectionMatrix,camera.matrixWorldInverse));
  let draws=0,triangles=0;
  scene.traverseVisible(object=>{
    if(!object.isMesh||!object.material.visible||(shadowPass&&!object.castShadow))return;
    if(object.frustumCulled&&!frustum.intersectsObject(object))return;
    const g=object.geometry;
    const available=g.index?.count??g.attributes.position.count;
    const n=Math.min(available-g.drawRange.start,g.drawRange.count)/3;
    const instances=object.isInstancedMesh?object.count:1;
    if(n*instances>0){triangles+=n*instances;draws++;}
  });
  return {draws,triangles};
}
function sync(p,t){
  town.sync(p);market.update(p,null,0,t);street.update(p,t,'morning');
}
const frames=views.map(([name,p,eye,look])=>{
  view.position.set(...eye);view.lookAt(...look);
  const y=town.physics.heightAt(p.x,p.z);
  shadow.position.set(p.x+45,y+92,p.z+70);shadow.lookAt(p.x,y,p.z);
  sync(p,1);scene.updateMatrixWorld(true);
  return {name,...count(view),casters:count(shadow,true).triangles,
    houses:town.diagnostics.sectors.highDetail,props:street.stats.instances};
});
const avg=k=>Math.round(frames.reduce((s,f)=>s+f[k],0)/frames.length);
const route=Array.from({length:1024},(_,i)=>{
  const t=i/16;
  return {x:-93+5.75*Math.sin(t),z:19+4.93*Math.cos(t),t};
});
const physics=town.physics;
function probe(p){
  const {x,z,t}=p;
  const sx=Math.sin(t*.31),sz=Math.cos(t*.31);
  const y=physics.heightAt(x,z);
  const far={x:x+sx*4.77,z:z+sz*4.77,y:y+2.12};
  return +physics.blocked(x,z)+physics.ray({x,z,y:y+1.4},far)+ +physics.cameraSolid(far.x,far.y,far.z)
    +physics.move(p,sx*.082,sz*.082).z;
}
function update(p){
  sync(p,p.t/3.75);
  return town.diagnostics.sectors.highDetail+street.stats.instances;
}
function measure(run){
  let checksum=0;
  const loop=()=>{let n=0;for(const p of route)n+=run(p);return n;};
  for(let i=0;i<2;i++)loop();
  const rounds=Array.from({length:7},()=>{
    const begin=usage();checksum=loop();
    return cpu(usage(begin))/route.length;
  }).sort((a,b)=>a-b);
  return {medianMicroseconds:+rounds[3].toFixed(2),checksum:+checksum.toFixed(9)};
}
function travel(){
  const points=[[-9.1,35.1],[-91,19],[-94,-71],[-16,-71],[-9.1,35.1]];
  const data=[];
  let bytes=0,resident=0;
  for(let i=1;i<points.length;i++){
    const [x,z]=points[i-1],[X,Z]=points[i],n=Math.ceil(Math.hypot(x-X,z-Z)/.08);
    for(let j=0;j<=n;j++){
      const p=point(x+(X-x)*j/n,z+(Z-z)*j/n);
      const start=usage();
      town.sync(p);
      const cost=cpu(usage(start));
      data.push(cost);
      const s=town.diagnostics.sectors;
      bytes=Math.max(bytes,s.bufferBytes||0);resident=Math.max(resident,s.resident||0);
    }
  }
  data.sort((a,b)=>a-b);
  return {syncCalls:data.length,p99us:data[Math.floor(data.length*.99)],peakUs:data.at(-1),
    above5ms:data.filter(t=>t>5000).length,peakShellBytes:bytes,peakCells:resident,
    endFrameBytes:buffers(),evictions:town.diagnostics.sectors.evictions||0};
}
console.log(JSON.stringify({mobile,homes:town.homes.length,stations:town.market.length,
  initialBytes,preparedBytes,prepareMs,frames,mean:{triangles:avg('triangles'),casters:avg('casters'),draws:avg('draws')},
  physics:measure(probe),sync:measure(update),travel:travel()},null,2));
