import assert from 'node:assert/strict';
import test from 'node:test';
import {PerspectiveCamera,Vector3} from 'three/webgpu';
import {MarketCamera} from '../src/market-camera.ts';
import type {Resident} from '../src/residents.ts';
import type {VillagePhysics} from '../src/village-physics.ts';

const clear={ray:()=>1} as unknown as VillagePhysics;
function vendor(grade:number,height:number){
  return {x:0,y:-grade,z:-.951,id:1,height,station:{kind:'potter',y:0}} as Resident;
}

test('A câmera enquadra o oleiro em ambos os formatos acima da borda da ânfora',()=>{
  const jarLip=1.479;
  for(const aspect of [390/844,16/9])for(const grade of [0,.15,.33])for(const height of [1.57,1.74,1.89]){
    const vendorModel=vendor(grade,height);
    const dolly=new MarketCamera(),camera=new PerspectiveCamera(62,aspect,.08,190);
    dolly.start(vendorModel,true);
    for(let tick=0;tick<22;tick++){
      camera.position.set(0,1.75,5);
      dolly.update(camera,clear,{x:0,z:1.22},1/45,false);
    }
    camera.updateMatrixWorld();
    assert.ok(camera.position.y>jarLip+.3);
    // Face and lower jaw have a clear line through the full depth of the jar.
    for(const ratio of [.84,.925,.99]){
      const face=new Vector3(0,height*ratio-grade,vendorModel.z);
      const sight=camera.position.clone().sub(face);
      const t=Math.min(1,(-.23-face.z)/sight.z);
      assert.ok(face.y+sight.y*t>jarLip+.04);
      const frame=face.project(camera);
      assert.ok(Math.abs(frame.x)<.85&&Math.abs(frame.y)<.73,'Rosto dentro do quadro');
    }
  }
});
test('Assumir o controle e fechar o caminho cancelam a aproximação da câmera',()=>{
  const dolly=new MarketCamera(),camera=new PerspectiveCamera(62,16/9,.08,190);
  const start=new Vector3(0,1.75,5),person=vendor(.14,1.68);
  for(const interrupted of [true,false]){
    camera.position.copy(start);
    dolly.start(person,true);
    const physics=interrupted?clear:{ray:()=>.7} as unknown as VillagePhysics;
    assert.equal(dolly.update(camera,physics,{x:0,z:1.22},1/45,interrupted),0);
    assert.ok(camera.position.equals(start));
    assert.equal(dolly.actor,null);
  }
});
