// Signed bathymetry at the two native DEM spacings, packed into one RG8
// texture. Decoding after linear filtering preserves sub-texel shorelines.
import {GalileeField} from './galilee-field.ts';
import type {Terrain} from './terrain.ts';

export const DEPTH_LIMIT=9;

export function lakeDepthField(terrain:Terrain){
  const region=terrain.region instanceof GalileeField?terrain.region:null;
  // Include one 24 m cell around the town. GalileeField uses its 12 m edge
  // samples to join the two surfaces, including odd half-cell midpoints.
  const half=terrain.size/2+(region?.step??0);
  const coreSize=1+2*half/terrain.step;
  let left=0,top=0,width=coreSize,rows=0;
  if(region){
    // Discard inland hills beyond the final wet cell. Keep one neighbour
    // outside it for hardware interpolation at the last shoreline.
    const {n,h}=region;
    let right=0,bottom=0;
    left=n;top=n;
    for(let z=0;z<n;z++){
      const row=z*n;
      for(let x=0;x<n;x++)if(h[row+x]<=0){
        left=Math.min(left,x);right=Math.max(right,x);
        top=Math.min(top,z);bottom=z;
      }
    }
    left=Math.max(0,left-1);top=Math.max(0,top-1);
    width=Math.max(coreSize,Math.min(n-1,right+1)-left+1);
    left=Math.min(left,n-width);
    rows=Math.max(0,Math.min(n-1,bottom+1)-top+1);
  }
  const pixels=new Uint8Array(width*(rows+coreSize)*2);
  const write=(i:number,h:number)=>{
    const v=Math.round(Math.max(0,Math.min(1,.5-h/(2*DEPTH_LIMIT)))*65535);
    pixels[2*i]=v>>>8;pixels[2*i+1]=v&255;
  };
  if(region){
    for(let z=0;z<rows;z++){
      const row=(z+top)*region.n+left;
      for(let x=0;x<width;x++)write(z*width+x,region.h[row+x]);
    }
  }
  for(let z=0;z<coreSize;z++)for(let x=0;x<coreSize;x++){
    const h=region?terrain.heightAt(x*terrain.step-half,z*terrain.step-half):terrain.h[z*coreSize+x];
    write((z+rows)*width+x,h);
  }
  const outer=region&&rows?{
    x:left*region.step-region.size/2,z:top*region.step-region.size/2,step:region.step,
  }:null;
  return {pixels,width,height:rows+coreSize,rows,half,outer};
}

/** Camera-local shore test. A bilinear cell cannot reach the water without
 * at least one wet corner. The diagonal covers both that corner and rounding
 * the eye to the 12 m grid. Search once per grid change, never per fragment. */
export function regionalShore(terrain:Terrain,range:number){
  const step=terrain.step,margin=range+Math.SQRT2*step*1.5;
  const cells=Math.ceil(margin/step);
  let lastX=NaN,lastZ=NaN,wet=false;
  return (x:number,z:number)=>{
    const cx=Math.round(x/step),cz=Math.round(z/step);
    if(cx===lastX&&cz===lastZ)return wet;
    lastX=cx;lastZ=cz;
    if(terrain.heightAt(cx*step,cz*step)<=0)return wet=true;
    for(let j=-cells;j<=cells;j++)for(let i=-cells;i<=cells;i++){
      if((i*i+j*j)*step*step<=margin*margin&&terrain.heightAt((cx+i)*step,(cz+j)*step)<=0)return wet=true;
    }
    return wet=false;
  };
}
