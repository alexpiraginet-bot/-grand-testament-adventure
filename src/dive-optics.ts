import * as THREE from 'three/webgpu';
import {Fn,If,cameraPosition,densityFogFactor,equirectUV,fog,mix,output,positionGeometry,positionWorld,
  rangeFogFactor,reference,renderGroup,smoothstep,texture,uniform,uv,vec2,vec3,vec4} from 'three/tsl';
import {lakeNormalPixels} from './lake-surface.ts';
import {bedLight} from './dive-caustics.ts';
import {rng} from './world-layout.ts';

const ior=1.333,range=38;
const clamp=THREE.MathUtils.clamp;

// Reproduce r186's regular fog branch, including live changes of period.
// The optional atmospheric node already contains its own height integral.
function airFog(scene:THREE.Scene){
  if(scene.fogNode)return scene.fogNode as THREE.Node<'vec4'>;
  const f=scene.fog;
  if(!f)return output;
  return fog(reference('color','color',f),f instanceof THREE.Fog?
    rangeFogFactor(reference('near','float',f),reference('far','float',f)):
    densityFogFactor(reference('density','float',f)));
}

/** One continuous fog graph avoids recompiling every material at the
 * waterline. At zero immersion the original air branch is unchanged.
 * Only the moving ceiling and the suspended grains add draw calls. */
export function diveOptics(scene:THREE.Scene,camera:THREE.PerspectiveCamera,mobile:boolean,atlas:THREE.Texture|null=null){
  const reduced=typeof matchMedia==='function'&&matchMedia('(prefers-reduced-motion: reduce)').matches;
  const group=new THREE.Group();group.name='Sob as águas da Galileia';group.visible=false;
  const hadFogNode=Object.hasOwn(scene,'fogNode'),previous=scene.fogNode,air=airFog(scene);
  const light=scene.children.find((o):o is THREE.DirectionalLight=>o instanceof THREE.DirectionalLight);
  const sun=uniform(new THREE.Vector3(.5,.8,.3).normalize()),source=uniform(new THREE.Color());
  const water=uniform(new THREE.Color()),sky=uniform(new THREE.Color()),clock=uniform(0),wet=uniform(0);
  const minimum=uniform(.25);
  for(const u of [sun,source,water,sky,clock,wet,minimum])u.setGroup(renderGroup);
  // Beer-Lambert attenuation in linear RGB, tuned for a green, inland
  // lake. Separate the path from the surface from the path to the eye.
  // Leave the swimmer legible at chase distance. Let the last trace of
  // distant geometry vanish into the same water colour as the skirt.
  const clarity=(d:THREE.Node<'float'>)=>{
    const path=d.mul(smoothstep(1,10,d).mul(.76).add(.42));
    return vec3(.197,.117,.099).mul(path.negate()).exp().mul(smoothstep(21,range,d).oneMinus());
  };
  // Match the tint at infinity whether the ray hits the slope or sky.
  // Light reaching the observer from above has crossed a shorter column.
  const column=(ray:THREE.Node<'vec3'>)=>{
    const beam=ray.dot(sun).max(0).pow(6);
    const slope=smoothstep(-.54,.65,ray.y);
    const gradient=mix(vec3(.42,.45,.57),vec3(2.05,1.73,1.32),slope);
    const light=vec3(.102,.25,.20).mul(beam).mul(sky.g);
    return gradient.mul(water.rgb).add(light);
  };
  const optics=Fn(()=>{
    const result=vec4(air).toVar();
    If(wet.greaterThan(0),()=>{
      const ray=positionWorld.sub(cameraPosition),d=ray.length().max(.001);
      const depth=positionWorld.y.negate().clamp(0,12);
      const transmission=clarity(d);
      const filtered=vec3(.110,.049,.058).mul(depth.negate()).exp();
      const mist=column(ray.div(d));
      const direct=bedLight(atlas,clock,sun,sky.g,depth,d);
      const lit=output.rgb.mul(filtered).mul(direct).mul(sky.g.mul(.58).add(1));
      // At the crossing, the dome itself covers dry objects. Do not
      // tint a sail a second time as if its entire path were under water.
      const dry=smoothstep(.05,.22,positionWorld.y).mul(smoothstep(-.32,0,cameraPosition.y));
      result.rgb.assign(mix(result.rgb,mix(mist,lit,transmission),wet.mul(dry.oneMinus())));
    });
    return result;
  })();
  scene.fogNode=optics;

  const size=mobile?96:192;
  const ripple=new THREE.DataTexture(lakeNormalPixels(size),size,size);
  ripple.wrapS=ripple.wrapT=THREE.RepeatWrapping;
  ripple.magFilter=THREE.LinearFilter;ripple.minFilter=THREE.LinearMipmapLinearFilter;
  ripple.generateMipmaps=true;ripple.needsUpdate=true;
  const material=new THREE.MeshBasicNodeMaterial({side:THREE.BackSide,transparent:true,fog:false,depthWrite:false});
  const dome=new THREE.Mesh(new THREE.SphereGeometry(1,mobile?40:72,mobile?22:40),material);
  dome.name='Janela de Snell';dome.frustumCulled=false;dome.renderOrder=-2;group.add(dome);

  // Project a sphere onto the moving interface, closing its skirt at the
  // extinction distance. This also masks the air sky below the horizon.
  const dir=positionGeometry,depth=cameraPosition.y.negate().max(minimum);
  const up=dir.y.max(.001);
  const hit=dir.xz.mul(depth.div(up).min(range)).add(cameraPosition.xz);
  const swell=hit.x.mul(.54).add(hit.y.mul(.21)).sub(clock.mul(1.1)).sin().mul(.028)
    .add(hit.x.mul(-.29).add(hit.y.mul(.41)).sub(clock.mul(.77)).sin().mul(.017));
  material.positionNode=dir.mul(depth.add(swell).max(minimum).div(up).min(range));

  const ray=positionWorld.sub(cameraPosition),distance=ray.length(),view=ray.normalize();
  const plane=vec2(positionWorld.x,positionWorld.z.negate());
  const a=texture(ripple,plane.div(18).add(vec2(.005,.0018).mul(clock))).xy.mul(2).sub(1);
  const rotated=vec2(plane.x.mul(.61).add(plane.y.mul(.7924)),plane.y.mul(.61).sub(plane.x.mul(.7924)));
  const b=texture(ripple,rotated.div(4.6).add(vec2(-.008,.0031).mul(clock))).xy.mul(2).sub(1);
  const cross=vec2(b.x.mul(.61).sub(b.y.mul(.7924)),b.x.mul(.7924).add(b.y.mul(.61)));
  // Recover the surface's crosswind detail at grazing angles. Keep the
  // tighter original slopes around Snell's cone to avoid a flashing edge.
  const detail=reduced ? .74 : mix(1.39,1,smoothstep(.38,.61,view.y));
  const slope=a.mul(.44).add(cross.mul(.26)).mul(detail);
  const normal=vec3(slope.x,1,slope.y.negate()).normalize();
  const cosine=view.dot(normal).clamp(0,1);
  // Water -> air. Clamp the discriminant before sqrt on both shader
  // backends. Outside the critical cone only the underwater lobe remains.
  const k=cosine.mul(cosine).sub(1).mul(ior*ior).add(1);
  const transmitted=k.max(0).sqrt();
  const refracted=view.mul(ior).add(normal.mul(transmitted.sub(cosine.mul(ior)))).normalize();
  const r=cosine.mul(ior),s=transmitted.mul(ior);
  const rs=r.sub(transmitted).div(r.add(transmitted).max(.001));
  const rp=cosine.sub(s).div(cosine.add(s).max(.001));
  const window=smoothstep(0,.042,k).mul(rs.mul(rs).add(rp.mul(rp)).mul(.5).oneMinus());
  const map=scene.environment;
  const clouds=map&&map.mapping===THREE.EquirectangularReflectionMapping?
    texture(map,equirectUV(refracted)).rgb:vec3(.58,.71,.8);
  const facing=refracted.dot(sun).clamp(0,1);
  const glow=facing.pow(28).mul(.34).add(facing.pow(440).mul(1.9));
  const daylight=clouds.mul(.78).add(.22).mul(sky).add(source.mul(glow));
  const mirror=view.sub(normal.mul(cosine.mul(2)));
  // Approximate reflected radiance with a bright grazing band, a dim
  // water column and a warmer bounce at steep angles. Waves steer the
  // reflection with the same normal that bends the sky.
  const down=mirror.y.negate(),horizon=smoothstep(-.02,.45,down).oneMinus();
  const bounce=vec3(1.28,.41,.22).mul(smoothstep(.29,.94,down));
  const indirect=water.rgb.mul(mix(vec3(.64,.74,.84),vec3(1.43,1.24,1.14),horizon).add(bounce));
  const scatter=mirror.dot(sun).clamp(0,1).pow(3).mul(.75).add(.25);
  const reflected=indirect.add(sky.rgb.mul(vec3(.092,.122,.138)).mul(horizon.mul(horizon)).mul(scatter));
  const through=mix(reflected,daylight,window);
  material.colorNode=mix(column(view),through,clarity(distance).mul(smoothstep(-.015,.08,view.y)));
  // Upper rays clear first. Both endpoints stay exact, including when
  // reduced motion is requested or the time step skips the transition.
  material.opacityNode=mix(wet,wet.mul(wet),smoothstep(-.1,.42,view.y));

  // World-anchored motes in a wrapping cell. Their soft rim, range
  // falloff and waterline fade cost one instanced draw and no textures.
  const count=mobile?60:148,random=rng(4921);
  const dust=new THREE.MeshBasicNodeMaterial({transparent:true,depthWrite:false,fog:false,alphaTest:1/255});
  const motes=new THREE.InstancedMesh(new THREE.PlaneGeometry(),dust,count);
  motes.name='Partículas em suspensão';motes.frustumCulled=false;motes.renderOrder=3;
  motes.instanceMatrix.setUsage(THREE.DynamicDrawUsage);group.add(motes);
  const seeds=Array.from({length:count},()=>({x:random()*10,y:random()*10,z:random()*10,r:.007+.018*random()}));
  const radius=uv().sub(.5).length(),d=positionWorld.sub(cameraPosition).length();
  const visible=smoothstep(.35,1.17,d).mul(smoothstep(3.2,4.95,d).oneMinus())
    .mul(smoothstep(.05,.42,positionWorld.y.negate()));
  dust.colorNode=sky.mul(.76).add(water);
  dust.opacityNode=smoothstep(.03,.5,radius).oneMinus().mul(visible).mul(wet).mul(.26);

  const centre=new THREE.Vector3(),p=new THREE.Vector3(),q=new THREE.Quaternion(),scale=new THREE.Vector3(),matrix=new THREE.Matrix4();
  const wrap=(x:number)=>x-10*Math.floor((x+5)/10);
  const stats={immersion:0,depth:0,light:0,particles:0,draws:0,textureBytes:0,disposed:false};
  for(let w=size;w;w>>=1)stats.textureBytes+=4*w*w;
  function update(_dt:number,time:number,immersion:number){
    if(stats.disposed)return;
    wet.value=stats.immersion=Number.isFinite(immersion)?clamp(immersion,0,1):0;
    group.visible=wet.value>0;
    stats.draws=group.visible?2:0;stats.particles=group.visible?count:0;
    if(!group.visible){stats.depth=stats.light=0;return;}
    if(Number.isFinite(time))clock.value=time;
    camera.getWorldPosition(centre);camera.getWorldQuaternion(q);
    group.position.copy(centre);minimum.value=Math.max(.22,camera.near*3);
    const z=stats.depth=Math.max(0,-centre.y);
    const day=stats.light=clamp((scene.environmentIntensity-.145)/.595,0,1);
    if(light){
      sun.value.subVectors(light.position,light.target.position).normalize();
      source.value.copy(light.color).multiplyScalar(light.intensity*.41);
    }else source.value.setScalar(.12+day);
    const fade=Math.exp(-.078*z);
    water.value.setRGB(.003+.026*day,.012+.145*day,.024+.188*day).multiplyScalar(fade);
    sky.value.setRGB(.045+.84*day,.087+.92*day,.175+.84*day);
    if(light)sky.value.multiply(light.color);
    const t=clock.value;
    for(let i=0;i<count;i++){
      const f=seeds[i];
      p.set(wrap(f.x+.031*t+.11*Math.sin(.43*t+f.z)-centre.x),
        wrap(f.y+.019*t+.08*Math.cos(.37*t+f.x)-centre.y),wrap(f.z-.017*t-centre.z));
      motes.setMatrixAt(i,matrix.compose(p,q,scale.setScalar(f.r)));
    }
    motes.instanceMatrix.needsUpdate=true;
  }
  function dispose(){
    if(stats.disposed)return;
    update(0,0,0);stats.disposed=true;
    if(scene.fogNode===optics){
      if(hadFogNode)scene.fogNode=previous;
      else delete scene.fogNode;
    }
    stats.textureBytes=0;
    group.removeFromParent();
    dome.geometry.dispose();material.dispose();ripple.dispose();
    motes.geometry.dispose();dust.dispose();motes.dispose();
  }
  return {group,update,dispose,stats};
}
