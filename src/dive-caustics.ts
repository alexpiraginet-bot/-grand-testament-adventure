import * as THREE from 'three/webgpu';
import {Fn,float,mix,positionWorld,smoothstep,texture,vec2,vec3} from 'three/tsl';

type Scalar=THREE.Node<'float'>;
type Plane=THREE.Node<'vec2'>;

/** Linear data, top row first. A single atlas is shared by the lake bed
 * and both terrain meshes. Ownership stays with the texture loader. */
export function prepareCaustics(map:THREE.Texture){
  map.colorSpace=THREE.NoColorSpace;map.flipY=false;map.generateMipmaps=false;
  map.minFilter=map.magFilter=THREE.LinearFilter;
  map.wrapS=map.wrapT=THREE.ClampToEdgeWrapping;map.needsUpdate=true;
  return map;
}

// If the optional texture is unavailable, approximate focusing by the
// determinant of a refracted wavefront, with a finite sun disc.
function analytic(p:Plane,t:Scalar){
  const wave=(x:number,z:number,s:number,a:number)=>{
    const f=p.dot(vec2(x,z)).sub(t.mul(s)).sin().mul(a/(x*x+z*z));
    return vec3(x*x,x*z,z*z).mul(f);
  };
  const h=wave(4.28,1.75,1.19,.34).add(wave(5.49,-2.1,1.61,.31))
    .add(wave(1.81,5.26,1.38,.32)).add(wave(-3.12,6.42,-1.53,.35))
    .add(wave(7.16,3.45,1.66,.29)).add(wave(2.7,-7.21,1.21,.24))
    .add(wave(9.35,1.04,1.78,.19)).add(wave(8.34,11.08,2.24,.19));
  const jac=h.x.oneMinus().mul(h.z.oneMinus()).sub(h.y.mul(h.y));
  return float(.53).div(jac.mul(jac).add(.16).sqrt()).add(.44);
}

// 8 x 6 cyclic frames in a 1280 x 960 WebP. Four wrapped pixels at
// each edge keep bilinear taps and compression blocks inside the tile.
function sample(map:THREE.Texture,p:Plane,t:Scalar){
  const drift=vec2(p.dot(vec2(.53,.39)),p.dot(vec2(-.42,.65))).add(vec2(.16,-.13).mul(t)).sin();
  const local=p.add(drift.mul(.19)).div(8).fract().mul(152).add(4.5);
  const frame=t.mul(7.5).add(drift.y.mul(1.2)).div(48).fract().mul(48);
  const read=(i:Scalar)=>{
    const origin=vec2(i.mod(8),i.div(8).floor()).mul(160);
    return texture(map,local.add(origin).div(vec2(1280,960))).level(float(0)).r;
  };
  const index=frame.floor();
  return mix(read(index),read(index.add(1).mod(48)),frame.fract()).mul(2).add(.60);
}

/** Call inside the wet branch of the fog node. Select receivers while
 * building TSL, so unrelated materials never bind the extra texture. */
export function bedLight(atlas:THREE.Texture|null,clock:Scalar,sun:THREE.Node<'vec3'>,
    daylight:Scalar,depth:Scalar,distance:Scalar){
  return Fn(builder=>{
    const m=builder.material;
    if(!m?.userData?.groundSurface&&!m?.name?.startsWith('lake-bed-'))return float(1);
    const eta=1/1.333;
    const cosine=sun.y.mul(sun.y).sub(1).mul(eta*eta).add(1).sqrt();
    const p=positionWorld.xz.add(sun.xz.mul(depth.mul(eta).div(cosine)));
    const gain=atlas?sample(atlas,p,clock):analytic(p,clock);
    const strength=smoothstep(.08,1.8,depth).mul(smoothstep(4.2,9.6,depth).oneMinus())
      .mul(smoothstep(6.5,18,distance).oneMinus()).mul(daylight.clamp(0,1));
    return gain.sub(1).mul(strength).mul(.85).add(1);
  })();
}
