import * as THREE from 'three/webgpu';
import {rng,type Obstacle} from './world-layout.ts';
import {renderedGroundHeight} from './village-house-placement.ts';
import type {Terrain} from './terrain.ts';
import type {Vec2} from './missions.ts';
import type {HarborLayout} from './harbor-pier.ts';
import {Surface,tau,type HarborMaterials,type Point3} from './harbor-mesh.ts';

// Centre, radius, exposed height and yaw of the few rocks tall enough to
// impede movement. The damp shore and supporting bed are left untouched.
const outcrops=[
  [-7.79,335.68,.69,.42,-.41],[-8.63,336.04,.39,.28,-.84],[-7.44,336.58,.48,.34,.5],
  [-16.84,339.19,.46,.31,1.13],[-17.47,339.56,.4,.26,1.08],
  [-20.85,332.51,.63,.33,.28],[-21.52,332.91,.47,.36,.24],
  [-31.73,339.85,.89,.51,.5],[-32.49,340.65,.48,.29,.44],
  [-40.18,331.54,.67,.41,.66],[6.44,336.03,.73,.51,-.44],[7.17,336.5,.57,.34,-.45],
  [18.5,338.72,.92,.49,-.14],[30.37,336.4,.8,.43,.18],[42.28,340.2,1.08,.66,-.64],
  [43.54,341.4,.7,.52,-.51],[56.15,336.8,.8,.41,-1.4],[76.74,337.5,.83,.54,-1.19],
] as const;

export function bankRocks(terrain:Terrain):Obstacle[]{
  return outcrops.map(([x,z,r,h,rot])=>{
    const y=renderedGroundHeight(terrain,x,z);
    return {x,z,rot,hx:r*.83,hz:r*.61,bottom:y-.2,top:y+h};
  });
}

function basalt(detail:number){
  const geo=new THREE.IcosahedronGeometry(1,detail),positions=geo.attributes.position;
  const colors=new THREE.Float32BufferAttribute(new Float32Array(positions.count*3),3);
  const uv=geo.attributes.uv;
  for(let i=0;i<positions.count;i++){
    const a=positions.getX(i),b=positions.getY(i),c=positions.getZ(i);
    const f=1+.136*Math.cos(3.6*a+2.1*c+b)+.063*Math.sin(5.4*c-3.2*b);
    const weather=.81+.17*Math.sin(3.6*c-3.8*b)+b*.16;
    const x=(a*f+b*.083)*.91,y=b*(1-.14*a)+Math.sin(4*c-2*b)*.055,z=c*f;
    positions.setXYZ(i,x,y,z);
    colors.setXYZ(i,weather,weather*.991,weather*.96);
    // A small crop of the existing basalt texture, avoiding entire paving
    // blocks wrapped around a single stone.
    uv.setXY(i,.6+x*.073+y*.03,.28+z*.082-y*.04);
  }
  geo.setAttribute('color',colors);geo.computeVertexNormals();return geo;
}

type Stone={x:number;y:number;z:number;r:number;h:number;rot:number;scale:number};
function stoneInstances(stones:Stone[],material:THREE.Material,detail:number){
  const mesh=new THREE.InstancedMesh(basalt(detail),material,stones.length),guide=new THREE.Object3D();
  const col=new THREE.Color();
  mesh.name=detail?'Blocos da margem':'Seixos de basalto';
  mesh.castShadow=detail>0;mesh.receiveShadow=true;
  stones.forEach(({x,y,z,r,h,rot,scale},i)=>{
    guide.position.set(x,y-h*.085,z);guide.scale.set(r,h*1.08,r*.735);
    guide.rotation.y=rot;guide.updateMatrix();mesh.setMatrixAt(i,guide.matrix);
    col.setHex(i%4===2?0xb2987c:i%4===1?0x9a9b98:0xb0b1ae).multiplyScalar(scale);
    mesh.setColorAt(i,col);
  });
  mesh.computeBoundingSphere();return mesh;
}

/** Deterministic shore dressing. Pebbles and short blades use a single draw
 * per material. Larger outcrops get individual physics and camera tests. */
export function strand(group:THREE.Group,terrain:Terrain,layout:HarborLayout,mats:HarborMaterials,mobile:boolean,footing?:(mesh:THREE.Mesh)=>void){
  const rnd=rng(51166),small:Stone[]=[],large:Stone[]=[];
  const twigs=new Surface(),leaves=new Surface(),ground=(x:number,z:number)=>renderedGroundHeight(terrain,x,z);
  const add=(x:number,z:number,r:number,h:number,rot:number,scale:number,bedrock=false)=>{
    const y=ground(x,z);
    (bedrock?large:small).push({x,y,z,r,h,rot,scale:scale*(y<.018?.74:1)});
  };
  const pebble=(x:number,z:number,r:number)=>{
    if(layout.deckHeight(x,z)!==null)return;
    add(x,z,r,.25*r+.33*r*rnd(),rnd()*tau,.59+2.7*rnd());
  };
  const gravel=(x:number,z:number,wide:number,deep:number,count:number,radius:number)=>{
    for(let i=0;i<count;i++){
      const a=rnd()*tau,t=Math.sqrt(rnd());
      const u=x+wide*t*Math.cos(a),v=z+deep*t*Math.sin(a);
      const r=(.024+radius*rnd()**2.5)*(1-.5*t);
      if(!mobile||r>.045)pebble(u,v,r);
    }
  };
  for(const [x,z,r,h,rot] of outcrops){
    add(x,z,r,h,rot,.83+rnd(),true);
    gravel(x,z,r*2.86,r*1.84,29,.27);
  }
  // Rubble toe against each side of the built-up stone landing. The timber
  // sections and all three entrances remain free of deposits.
  for(const p of layout.piers){
    for(const side of [-1,1]){
      for(let u=1.06;u<p.masonry;u+=.21+rnd()*.33){
        const x=p.x+side*(p.half+.028+rnd()*.19),z=p.z+u;
        const r=.159+.256*rnd();
        add(x,z,r,Math.min(.19,r*(.35+.34*rnd())),rnd()*tau,.78+1.36*rnd(),true);
        if(!mobile)pebble(x+side*.39,z,.032+rnd()*.12);
      }
    }
  }
  for(const [x,z,w,d,n,r] of [
    [-16.55,331.1,1.71,.93,38,.16],[-14.53,334.44,1.6,.52,23,.076],
    [-11.28,336.7,2.3,.93,42,.128],[-9.41,332.7,1.04,1.4,23,.13],
    [-6.83,331.57,1.37,.62,23,.16],[-1.07,333.8,.74,1.21,24,.12],
    [-5.75,339.2,.98,1.8,27,.185],[-8.84,341.2,2.6,1.93,49,.286],
    [-14.47,342.79,3.8,2.44,43,.29],[2.12,340.4,2.33,3.4,35,.22],
    [14,332.4,3.42,.97,39,.18],[-23.1,335.57,3.3,.88,27,.125],
  ])gravel(x,z,w,d,n,r);

  // Split, bent blades of rushes growing at the wet edge. Dark bases sit
  // below the sand, so each patch can tolerate the local tide.
  const rush=(x:number,z:number,height:number)=>{
    const base=ground(x,z)-.048;
    for(let j=0;j<(mobile?8:17);j++){
      const a=tau*rnd(),h=height*(.68+.49*rnd()),w=.012+rnd()*.019;
      const dx=Math.cos(a),dz=Math.sin(a),gap=.112*rnd(),slump=rnd()**1.86;
      leaves.tint(j%4===0?0xc29353:j%3===0?0x887335:0x798046,.67+rnd()*.69).patch(1,4,(u,v)=>{
        const reach=gap+v*v*h*(.15+.76*slump),lateral=w*(1-.965*v**1.8)*(u*2-1);
        return [x+dx*reach+dz*lateral,base+h*v*(1-.68*v*v*slump),z+dz*reach-dx*lateral];
      },.05,.68,rnd(),(u,v)=>.49+v*.61+u*.12);
    }
    if(rnd()<.56){
      const a:Point3=[x,base,z],b:Point3=[x+.088,base+height*1.24,z+.053];
      leaves.tint(0x90844c).beam(a,b,.009,.004,4);
      leaves.tint(0x89613d).beam([b[0]-.011,b[1]-.099,b[2]-.006],b,.018,.014,5);
    }
  };
  for(const [x,z,count,h] of [
    [-7.37,335.18,6,.54],[-8.91,336.2,3,.42],[-16.8,339.32,4,.56],[-20.41,332.33,4,.46],
    [-30.82,339.78,7,.72],[-6.05,336.75,6,.68],[-5.51,338.27,3,.49],[-1.82,334.87,3,.63],
    [6.07,335.39,7,.72],[7.26,336.41,5,.54],[18.42,338.35,5,.67],[29.5,337.01,6,.65],
    [43.01,340.84,8,.84],[55.16,336.07,5,.72],[75.79,336.9,4,.63],
  ]){
    for(let i=0;i<count;i++)rush(x+(rnd()-.5)*.92,z+(rnd()-.5)*.65,h*(.54+.48*rnd()));
  }
  for(const [x,z,angle,length] of [
    [-7.89,333.13,-.4,1.71],[-14.95,332.81,.5,1.44],[-11.34,337.07,.22,.84],
    [-18.22,334.56,1.21,1.32],[5.74,334.2,.37,1.85],[29.43,333.33,-1.71,1.57],
  ]){
    const point=(u:number,bend=0):Point3=>{
      const a=x+length*u*Math.cos(angle)-Math.sin(angle)*bend,b=z+length*u*Math.sin(angle)+Math.cos(angle)*bend;
      return [a,ground(a,b)+.018+.039*Math.sin(5.7*u+.6),b];
    };
    twigs.tint(0xc8b9a2,1.65).pipe(u=>point(u,.07*Math.sin(u*tau)),8,.062,.02,6,true);
    twigs.tint(0xcdbaa3,1.45).beam(point(.21,.067),point(.53,.32),.035,.008,5);
  }
  const rock=stoneInstances(large,mats.rock,1),grains=stoneInstances(small,mats.rock,0);
  const reeds=leaves.mesh(mats.fabric,'Juncos da enseada'),sticks=twigs.mesh(mats.wood,'Madeira trazida pelas ondas');
  footing?.(rock);
  group.add(rock,grains,reeds,sticks);
  return (p:Vec2)=>{
    const d=Math.hypot(Math.max(0,p.x-76,-40-p.x),p.z-336);
    grains.visible=sticks.visible=d<(mobile?27:53);
    reeds.visible=d<(mobile?42:79);
    rock.visible=d<(mobile?65:112);
  };
}
