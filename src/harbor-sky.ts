import * as THREE from 'three/webgpu';
import {cameraPosition,float,mix,positionGeometry,positionLocal,uniform,uv,vec2,vec3,texture} from 'three/tsl';
import type {SunPeriod} from './household.ts';

// Azimuth of the source highlight and the scene light direction. The world
// axes are east (+X), up (+Y), and south (+Z). These are artistic times,
// independent of a specific historic date or astronomical ephemeris.
export const CELESTIAL={
  morning:{u:.6,dir:[.68,.86,.45]},
  sunset:{u:.607,dir:[-.88,.231,.33]},
  night:{u:.6,dir:[.58,.234,.71]},
} as const;
const TAU=Math.PI*2;
export const skyPhase=(period:SunPeriod)=>{
  const {dir,u}=CELESTIAL[period];
  return u-.5+Math.atan2(dir[2],dir[0])/TAU;
};

/** One atlas, one request. The smaller mobile version reduces decoded storage
 * to 12 MiB before mipmaps. Fall back to the reviewed single panorama if the
 * new pack cannot load, e.g. during a partially cached site update. */
export async function skyPhotos(loader:THREE.TextureLoader,base:string,mobile:boolean){
  try{
    const profile=mobile?'mobile':'desktop';
    const map=await loader.loadAsync(base+'harbor/sky/galilee-'+profile+'.webp');
    if(map.image.width!==(mobile?2048:4096)||map.image.height*4!==map.image.width*3){
      map.dispose();throw Error('Invalid sky atlas');
    }
    map.colorSpace=THREE.SRGBColorSpace;map.wrapS=THREE.RepeatWrapping;
    map.userData.galileeSky=profile;map.needsUpdate=true;
    return map;
  }catch{
    // Reuse the 1K panorama already requested for environmental lighting
    // on phones, avoiding a late 4K decode in a partial installation.
    return loader.loadAsync(base+'textures/sky/'+(mobile?'clouds-environment':'clouds-background')+'.webp');
  }
}

type SkyBlend={weights:THREE.Vector3;step:(period:SunPeriod,f:number)=>void};
const blends=new WeakMap<THREE.Mesh,SkyBlend>();
export const skyBlend=(dome:THREE.Mesh)=>blends.get(dome);

export function panoramicSky(geo:THREE.SphereGeometry,atlas:THREE.Texture){
  const m=new THREE.MeshBasicNodeMaterial({side:THREE.BackSide,fog:false,depthWrite:false,toneMapped:false});
  m.name='Panoramas do lago · três períodos';
  // Remain centred for both the main camera and its reflection in the lake.
  m.positionNode=positionLocal.add(cameraPosition);
  const direction=positionGeometry.normalize();
  const y=direction.y.clamp(0,1),edge=y.oneMinus().pow(7);
  const latitude=uv().y.mul(2).sub(1).clamp(.004,.996);
  const coordinate=(period:SunPeriod,offset:number)=>{
    const horizontal=uv().x.add(skyPhase(period));
    return vec2(horizontal,latitude.add(offset).div(3));
  };
  const light=(period:SunPeriod)=>direction.dot(vec3(...CELESTIAL[period].dir).normalize()).clamp(0,1);
  const day=texture(atlas,coordinate('morning',2)).rgb,dusk=texture(atlas,coordinate('sunset',1)).rgb;
  const moonUV=coordinate('night',0),night=texture(atlas,moonUV).rgb;
  const sunlight=light('morning'),sunset=light('sunset'),moon=light('night');
  const morningSky=mix(day.pow(1.14).mul(vec3(.975,1,1.03)),vec3(.49,.59,.68),edge.mul(.13))
    .add(vec3(.092,.076,.047).mul(sunlight.pow(86)));
  const duskTint=mix(vec3(1.22,.62,.41),vec3(.77,.55,.81),y.smoothstep(.07,.83));
  const glow=sunset.pow(8).mul(.24).add(sunset.pow(105).mul(.36));
  const eveningSky=dusk.mul(duskTint).add(vec3(1,.365,.085).mul(glow))
    .add(vec3(.72,.28,.06).mul(edge).mul(.27))
    .add(vec3(1,.63,.29).mul(sunset.pow(2800).mul(.32)))
    .add(vec3(1,.84,.64).mul(sunset.smoothstep(.99998,.999995)));
  // The actual photographic moon and sky share the same azimuth as the
  // moonlight. Keep the disc while reducing the LDR glow on the horizon.
  const halo=moon.pow(376).mul(.108).add(moon.pow(2180).mul(.052))
    .add(moon.smoothstep(.99998,.999995).mul(.86));
  // Keep the real high-frequency stars dimmed by the moon and horizon.
  const stars=night.r.sub(texture(atlas,moonUV).bias(float(1.85)).r).sub(.002).max(0)
    .mul(moon.smoothstep(.94,.993).oneMinus()).mul(y.smoothstep(.11,.54));
  const lunarSky=night.mul(vec3(.063,.092,.155)).add(vec3(.77,.85,.97).mul(halo.add(stars)));
  const phase=uniform(new THREE.Vector3(1,0,0));
  m.colorNode=morningSky.mul(phase.x).add(eveningSky.mul(phase.y)).add(lunarSky.mul(phase.z));
  const dome=new THREE.Mesh(geo,m);
  dome.name='Céu de Cafarnaum';dome.renderOrder=60;
  const target=new THREE.Vector3();
  blends.set(dome,{
    weights:phase.value,
    step(period,f){
      target.set(Number(period==='morning'),Number(period==='sunset'),Number(period==='night'));
      phase.value.lerp(target,f);
    },
  });
  // The custom node owns an atlas outside the standard material.map slot.
  m.addEventListener('dispose',()=>atlas.dispose());
  return dome;
}
