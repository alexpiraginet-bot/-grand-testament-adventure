import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {GalileeField} from '../src/galilee-field.ts';
import {DEPTH_LIMIT,lakeDepthField} from '../src/lake-ripple-depth.ts';
import {lakeSampler,lakeElevation,water} from '../src/lake-surface.ts';
import {pierPlans,pierPoint} from '../src/lake-voyage-ports.ts';

const read=(file:string)=>readFileSync(new URL('../public/world/'+file,import.meta.url));
const json=(file:string)=>JSON.parse(read(file+'.json').toString());
const field=new Terrain(json('cafarnaum'),decodeHeights(json('cafarnaum-heights')));
field.extend(new GalileeField(read('galilee-r17.bin'),field));
const ports=pierPlans(field,()=>false,.452);

test('one filtered bathymetry sample resolves the four quays and both seams of the town',()=>{
  const {outer,rows,pixels,width,height,half}=lakeDepthField(field);
  assert.ok(outer);assert.equal(ports.length,4);
  function value(i:number,j:number){
    const k=(Math.min(j,height-1)*width+Math.min(i,width-1))*2;
    return ((pixels[k]*256+pixels[k+1])/65535*2-1)*DEPTH_LIMIT;
  }
  const check=(x:number,z:number)=>{
    const town=Math.max(Math.abs(x),Math.abs(z))<=half;
    const u=town?(x+half)/field.step:(x-outer.x)/outer.step;
    const v=town?(z+half)/field.step+rows:(z-outer.z)/outer.step;
    const i=Math.floor(u),j=Math.floor(v),a=u-i,b=v-j;
    const depth=(value(i,j)*(1-a)+value(i+1,j)*a)*(1-b)
      +(value(i,j+1)*(1-a)+value(i+1,j+1)*a)*b;
    assert.ok(Math.abs(depth+field.heightAt(x,z))<.0003,`depth at ${x}, ${z}`);
  };
  for(const port of ports){
    for(let u=0;u<=port.length;u+=.25){
      const {x,z}=pierPoint(port,u);check(x,z);
    }
  }
  for(const x of [-193,-12,101])for(const z of [1535,1536,1537,1547,1559.99,1560,1560.01])check(x,z);
});

test('regional boat samples match both water triangles across patch changes at both budgets',()=>{
  for(const mobile of [false,true]){
    const sample=lakeSampler(field,mobile);
    const {mesh,update}=water(36864,field,{mobile,reflection:true});
    const info=mesh.userData.lakeSurface,position=mesh.geometry.getAttribute('position') as THREE.BufferAttribute;
    const indices=mesh.geometry.index!,t=6.8;
    assert.ok(info.triangles<(mobile?9000:35000));
    assert.ok(info.textureBytes<1250000);
    assert.equal(mesh.children.length,mobile?0:1);
    for(const {berth} of ports){
      update(t,berth);const version=position.version;
      const atBerth=sample(berth.x,berth.z,t);
      assert.notEqual(atBerth,0);
      let count=0;
      for(let i=0;i<indices.count;i+=3){
        const id=indices.getX(i);
        if(Math.abs(position.getX(id)-berth.x)>9||Math.abs(position.getZ(id)-berth.z)>9)continue;
        let x=0,z=0,y=0;
        for(let k=0;k<3;k++){
          const v=indices.getX(i+k),px=position.getX(v),pz=position.getZ(v);
          x+=px/3;z+=pz/3;y+=lakeElevation(px,pz,t)/3;
        }
        assert.ok(Math.abs(sample(x,z,t)-y)<1e-6);
        count++;
      }
      assert.ok(count>10);
      update(t+.01,berth);assert.equal(position.version,version);
      update(t+.02,{x:berth.x+48,z:berth.z-24});
      assert.equal(position.version,version+1);
      assert.ok(Math.abs(sample(berth.x,berth.z,t)-atBerth)<1e-8);
      assert.equal(position.getX(0),-18432);assert.equal(position.getZ(position.count-1),18432);
    }
    mesh.material.dispose();mesh.geometry.dispose();
    assert.equal(sample(ports[0].berth.x,ports[0].berth.z,t),0);
  }
});

test('a camera on dry land near each regional jetty keeps the single mirror awake',()=>{
  const {mesh}=water(36864,field,{reflection:true});
  const scene=new THREE.Scene(),camera=new THREE.PerspectiveCamera(),group=new THREE.Group();
  const visible=(x:number,z:number,y=3)=>{
    camera.position.set(x,y,z);camera.updateMatrixWorld();
    mesh.onBeforeRender({} as Parameters<typeof mesh.onBeforeRender>[0],scene,camera,mesh.geometry,mesh.material,group);
    return mesh.userData.lakeSurface.mirrorActive;
  };
  for(const {site,berth} of ports){
    assert.ok(field.heightAt(site.x,site.z)>0);
    assert.equal(visible(-10000,5000),false);
    assert.equal(visible(site.x,site.z),true);
    assert.equal(visible(berth.x,berth.z),true);
    assert.equal(visible(berth.x,berth.z,145),false);
  }
  mesh.material.dispose();mesh.geometry.dispose();
});
