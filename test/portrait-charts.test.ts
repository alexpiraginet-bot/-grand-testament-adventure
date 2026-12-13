import {test} from 'node:test';
import {readFileSync} from 'node:fs';
import assert from 'node:assert/strict';
import {PORTRAITS,decodePortrait} from '../src/portrait-geometry.ts';

test('distant clothing retains usable UV triangles without long jumps across the atlas',()=>{
  for(const spec of PORTRAITS){
    const data=readFileSync(new URL('../public/'+spec.street.url,import.meta.url));
    const [,mid,far]=decodePortrait(data,spec,spec.street);
    for(const [cloth] of [mid,far]){
      const {uv,position:p}=cloth.attributes;
      const indices=cloth.index!.array;
      for(let i=0;i<indices.length;i+=3){
        const a=indices[i],b=indices[i+1],c=indices[i+2];
        const area=(uv.getX(b)-uv.getX(a))*(uv.getY(c)-uv.getY(a))-
                   (uv.getX(c)-uv.getX(a))*(uv.getY(b)-uv.getY(a));
        assert.ok(Math.abs(area)>1e-11,spec.id+' has collapsed UVs');
        for(let j=0;j<3;j++){
          const x=indices[i+j],y=indices[i+(j+1)%3];
          // A local edge spanning 12% of an atlas and exceeding the
          // observed texel density is a symptom of a lost seam.
          const distance=Math.hypot(uv.getX(x)-uv.getX(y),uv.getY(x)-uv.getY(y));
          if(distance<=.12)continue;
          const length=Math.hypot(p.getX(x)-p.getX(y),p.getY(x)-p.getY(y),p.getZ(x)-p.getZ(y));
          assert.ok(distance<=1.82*length,spec.id+' has a broken UV seam');
        }
      }
    }
  }
});
