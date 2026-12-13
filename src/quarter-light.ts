import * as THREE from 'three/webgpu';
import {Faces,block,tint,material,type V} from './village-geometry.ts';
import {facadePoint} from './quarter-masonry.ts';
import {softTexture} from './village-furnishings.ts';
import type {Dwelling} from './dwelling-plan.ts';
import type {SunPeriod} from './household.ts';
import type {HouseMaps} from './facade-materials.ts';
import type {QuarterKit} from './quarter-kit.ts';

function niche(){
  const f=new Faces(.41);
  const rock=tint(0x806e56,1.35),body=tint(0xc9794b,1.53),rim=tint(0xd68a52,1.67);
  f.box(block(0,-.031,.061,.318,.062,.214),rock,.51,.85);
  f.box(block(0,-.086,.036,.231,.064,.142),rock,.33,.81);
  f.lathe(.008,0,.087,[[.034,0,.42],[.055,.009,.68],[.079,.035],[.072,.056],[.064,.063],
    [.032,.062],[.026,.074],[.019,.071],[.016,.050,.36],[.001,.046,.09]],body,16);
  f.lathe(.008,0,.087,[[.064,.062],[.056,.068],[.05,.068],[.047,.061]],rim,16);
  const neck:V=[.037,.054,.169];
  f.pole([.008,.032,.113],neck,.031,body,8,.64);
  f.pole(neck,[.039,.067,.174],.008,tint(0x30271a),6);
  return f.geometry();
}

function flame(){
  const f=new Faces();
  f.lathe(.039,.062,.173,[[.004,0,.36],[.013,.012],[.011,.025],[.005,.041],[.0007,.058]],tint(0xffeaac),6);
  return f.geometry();
}

/** Little doorstep oil lamps. The soft spill lies on the opaque face of
 * each wall, and has no effect on room lighting, shadows, or the lamp job. */
export function oilLamps(kit:QuarterKit,homes:Dwelling[],maps:HouseMaps){
  const clay=material(maps.earth,.45);
  const sconce=kit.register('Nicho com lucerna',niche(),clay,24,84);
  const ember=new THREE.MeshBasicMaterial({color:0xffdb88,vertexColors:true,toneMapped:false});
  const radiance=new THREE.MeshBasicMaterial({map:softTexture(),color:0xff9347,
    transparent:true,depthWrite:false,blending:THREE.AdditiveBlending,toneMapped:false});
  const wick=kit.register('Pavios ao entardecer',flame(),ember,24,84,false);
  const light=kit.register('Reflexo nas fachadas',new THREE.PlaneGeometry(1.069,1.246),radiance,24,84,false);
  let total=0;
  for(const h of homes){
    if(h.id%4===2&&h.id!==46)continue;
    const b=h.plan,d=b.d/2,side=h.id%2?-1:1;
    for(const sign of [side,-side]){
      const x=h.gate.x+sign*1.386;
      if(Math.abs(x)>b.w/2-.66)continue;
      if(h.openings.some(o=>o.z===h.gate.z&&o.kind==='window'&&Math.abs(o.x-x)<o.width/2+.56))continue;
      const height=1.366+.076*(h.id%4);
      const frame=facadePoint(b,x,height,d);
      sconce.at(frame);wick.at(frame);
      light.at(facadePoint(b,x+.036,height+.173,d+.019));
      total++;break;
    }
  }
  function update(t:number,period:SunPeriod){
    ember.visible=radiance.visible=period!=='morning';
    if(!ember.visible){clay.emissive.setRGB(0,0,0);return;}
    const wave=1+.056*Math.sin(7.47*t)+.048*Math.sin(13.171*t+.17)+.029*Math.cos(29.429*t);
    radiance.opacity=(period==='sunset'?.21:.35)*wave;
    clay.emissive.setRGB(.039*wave,.011*wave,.002*wave);
    ember.color.set(0xfff4cd).multiplyScalar(wave*1.46);
  }
  update(0,'morning');
  return {total,update};
}
