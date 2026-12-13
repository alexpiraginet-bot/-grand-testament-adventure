import * as THREE from 'three/webgpu';
import type {SunPeriod} from './household.ts';
import {rng} from './world-layout.ts';

const periods={
  morning:{dir:[.68,.81,.45],sun:0xffe8bf,power:3.42,ambient:1.36,env:.74,zenith:0xdce8ff,
    bounce:0x968061,sky:0xfff6ee,haze:0xbbbdbe},
  sunset:{dir:[-.88,.325,.33],sun:0xffb671,power:4.6,ambient:1.07,env:.48,zenith:0xd1c8ef,
    bounce:0xaf6d4c,sky:0xffb386,haze:0xe69d79},
  night:{dir:[-.61,.59,-.34],sun:0xadc9ff,power:.58,ambient:.45,env:.155,zenith:0x9fb8ff,
    bounce:0x6b658a,sky:0x30498b,haze:0x1b2d50},
};

export function lighting(scene:THREE.Scene,sun:THREE.DirectionalLight,dir:THREE.Vector3,
  hemi:THREE.HemisphereLight,sky:THREE.Mesh,reduced:boolean){
  const r=rng(926),positions:number[]=[];
  for(let i=0;i<1100;i++){
    const theta=r()*Math.PI*2,y=.09+.91*r(),len=Math.sqrt(1-y*y);
    positions.push(Math.cos(theta)*len*30000,y*30000,Math.sin(theta)*len*30000);
  }
  const geo=new THREE.BufferGeometry();geo.setAttribute('position',new THREE.Float32BufferAttribute(positions,3));
  const stars=new THREE.Points(geo,new THREE.PointsMaterial({color:0xdbe6ff,transparent:true,opacity:0,fog:false,
    size:1.4,sizeAttenuation:false,toneMapped:false,depthWrite:false}));
  stars.name='Céu noturno';scene.add(stars);
  const temp=new THREE.Color(),target=new THREE.Vector3();
  let previous:SunPeriod|null=null,left=0;
  function update(period:SunPeriod,dt:number){
    if(period!==previous)left=reduced||!previous?0:2.1;
    else if(left===0)return;
    previous=period;left=Math.max(0,left-dt);
    const f=left>0?1-Math.exp(-dt*3.15):1,settings=periods[period];
    dir.lerp(target.fromArray(settings.dir).normalize(),f).normalize();
    const mix=(col:THREE.Color,value:number)=>col.lerp(temp.setHex(value),f);
    mix(sun.color,settings.sun);mix(hemi.color,settings.zenith);mix(hemi.groundColor,settings.bounce);
    mix((sky.material as THREE.MeshBasicMaterial).color,settings.sky);
    if(scene.fog)mix(scene.fog.color,settings.haze);
    sun.intensity+=(settings.power-sun.intensity)*f;
    hemi.intensity+=(settings.ambient-hemi.intensity)*f;
    scene.environmentIntensity+=(settings.env-scene.environmentIntensity)*f;
    const alpha=period==='night'?.79:0;
    stars.material.opacity+=(alpha-stars.material.opacity)*f;
    stars.visible=stars.material.opacity>.003;
  }
  return update;
}
