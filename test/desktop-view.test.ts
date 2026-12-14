import {test} from 'node:test';
import assert from 'node:assert/strict';
import {desktopBuffer,viewAspect} from '../src/desktop-view.ts';
import {parseDesktopFrame} from '../src/neural-format.ts';

test('ultrawide shows the sides without clipping the top or distorting a circle in either mode',()=>{
  for(const v of ['720','1080','1440'])for(const [w,h] of [[3440,1369],[3440,1440],[2560,1080],[5120,1440],[1920,1080],[1024,768],[480,854]]){
    const aspect=viewAspect(w,h);
    const format=parseDesktopFrame('cafarnaum.example','#nr=auto.shared',true,v)!;
    for(const nr of [false,true]){
      const b=desktopBuffer(format,aspect,nr);
      assert.equal(b.height,Number(v));
      assert.equal(b.width,nr?format.width:Math.round(aspect*Number(v)));
      const vertical=Math.tan(52*Math.PI/360),horizontal=vertical*aspect;
      const dx=b.width/(2*horizontal)*(w/b.width),dy=b.height/(2*vertical)*(h/b.height);
      assert.ok(Math.abs(dx-dy)<1e-8);
      if(w===3440)assert.ok(horizontal>vertical*16/9*1.34);
    }
  }
});
test('minimized windows are safe and panoramic buffers stay within the texture budget',()=>{
  assert.equal(viewAspect(0,0),16/9);
  assert.equal(viewAspect(1,0),16/9);
  const wide=desktopBuffer({width:2560,height:1440,endpoint:'native'},6,false);
  assert.equal(wide.width,6144);assert.equal(wide.height,1024);
});

import {DisplayCamera} from "../src/display-camera.ts";

test("temporal jitter cannot reset an ultrawide lens to the local processor's 16:9 buffer",()=>{
  const camera=new DisplayCamera(52,16/9,.1,60000);
  for(const [w,h] of [[3440,1369],[3440,1440],[5120,1440],[1920,1080],[390,844],[3440,1369]]){
    camera.aspect=w/h;camera.updateProjectionMatrix();
    const initial=camera.projectionMatrix.clone();
    for(const [rw,rh] of [[2560,1440],[Math.round(1440*w/h),1440],[1280,720]]){
      for(const x of [-.49,.25,0,.375]) {
        camera.setViewOffset(rw,rh,x,.25,rw,rh);
        const matrix=camera.projectionMatrix.elements;
        assert.equal(camera.aspect,w/h);
        assert.ok(Math.abs(matrix[0]*w-matrix[5]*h)<1e-6,"square pixels on the monitor");
        assert.ok(Math.abs(matrix[8]*rw/2-x)<1e-7,"subpixel jitter measured on the source");
        camera.clearViewOffset();
        assert.ok(initial.equals(camera.projectionMatrix));
      }
    }
  }
});
