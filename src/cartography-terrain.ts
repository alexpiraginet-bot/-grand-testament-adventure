import type {Terrain} from './terrain.ts';
import type {Screen} from './cartography.ts';
import {rng} from './world-layout.ts';

type Isoline=(level:number,x1:number,z1:number,x2:number,z2:number)=>void;

/** Isolines from DEM cells. Intersect each cell edge at the actual target
 * height. In an ambiguous saddle, keep the centre on its own side. */
export function contours(terrain:Terrain,levels:readonly number[],emit:Isoline) {
  const {h,n,step,size}=terrain;
  for(let j=0;j<n-1;j++)for(let i=0;i<n-1;i++){
    const k=j*n+i,a=h[k],b=h[k+1],c=h[k+1+n],d=h[k+n];
    const low=Math.min(a,b,c,d),high=Math.max(a,b,c,d);
    if(low===high)continue;
    const x=i*step-size/2,z=j*step-size/2;
    for(const level of levels){
      if(low>=level||high<level)continue;
      const points:number[]=[];
      if((a<level)!==(b<level))points.push(x+step*(level-a)/(b-a),z);
      if((b<level)!==(c<level))points.push(x+step,z+step*(level-b)/(c-b));
      if((d<level)!==(c<level))points.push(x+step*(level-d)/(c-d),z+step);
      if((a<level)!==(d<level))points.push(x,z+step*(level-a)/(d-a));
      const join=(p:number,q:number)=>{
        if(points[p]!==points[q]||points[p+1]!==points[q+1])emit(level,points[p],points[p+1],points[q],points[q+1]);
      };
      if(points.length===8){
        if((a<level)!==((a+b+c+d)/4<level)){join(0,6);join(2,4);}else{join(0,2);join(4,6);}
      }else if(points.length===4)join(0,2);
    }
  }
}

/** Cache the relief once, on the first visit. Keep shadows and isolines
 * independent so zooming does not thicken the ink or distort the coast. */
export function relief(terrain:Terrain,fallback:HTMLImageElement){
  const {size,step,n,h}=terrain;
  const raster=document.createElement('canvas'),paper=document.createElement('canvas');
  const count=(n-1)*3;
  raster.width=raster.height=count;
  paper.width=paper.height=128;
  const surface=raster.getContext('2d'),grain=paper.getContext('2d');
  const random=rng(675);
  if(surface){
    const pixels=surface.createImageData(count,count);
    for(let j=0;j<count;j++)for(let i=0;i<count;i++){
      const u=(i+.5)/3,v=(j+.5)/3,ix=u|0,iz=v|0,k=iz*n+ix;
      const a=h[k],b=h[k+1],c=h[k+n],d=h[k+n+1];
      const fx=u-ix,fz=v-iz;
      const alt=(a+(b-a)*fx)*(1-fz)+(c+(d-c)*fx)*fz;
      const east=((b-a)*(1-fz)+(d-c)*fz)/step,south=((c-a)*(1-fx)+(d-b)*fx)/step;
      const sun=116*(.56*east+.65*south)/Math.sqrt(1+east*east+south*south);
      const p=(j*count+i)*4;
      const slope=Math.min(1,Math.max(0,alt/220));
      const tint=Math.min(29,Math.max(-62,sun))+(random()-.5)*7;
      if(alt<0){
        const shallows=Math.max(0,1+alt/9);
        pixels.data[p]=58+55*shallows+tint*.25;pixels.data[p+1]=114+39*shallows+tint*.25;
        pixels.data[p+2]=113+28*shallows+tint*.25;
      }else{
        pixels.data[p]=228-44*slope+tint;pixels.data[p+1]=203-43*slope+tint;
        pixels.data[p+2]=158-42*slope+tint;
      }
      pixels.data[p+3]=255;
    }
    surface.putImageData(pixels,0,0);
  }
  if(grain){
    const pixels=grain.createImageData(128,128);
    for(let i=0;i<pixels.data.length;i+=4){
      const white=random()<.52?255:0;
      pixels.data[i]=pixels.data[i+1]=pixels.data[i+2]=white;pixels.data[i+3]=random()*13;
    }
    grain.putImageData(pixels,0,0);
  }
  const coast=new Path2D(),lake=new Path2D(),sea=new Path2D(),major=new Path2D(),minor=new Path2D(),fine=new Path2D();
  contours(terrain,[-8,-6,-4,-2,0,2,4,6,8,12,14,16,18,...Array.from({length:24},(_,i)=>(i+1)*10)],
    (level,x,z,x2,z2)=>{
      const path=level===0?coast:level<0?sea:level%50===0?major:level%10===0?minor:fine;
      path.moveTo(x,z);path.lineTo(x2,z2);
    });
  const shore=terrain.meta.shoreline;
  if(shore.length){
    const start=shore[0],end=shore.at(-1)!;
    lake.moveTo(start[0],size/2);for(const p of shore)lake.lineTo(...p);
    lake.lineTo(end[0],size/2);lake.closePath();
  }
  function paint(ctx:CanvasRenderingContext2D,screen:Screen,ppm:number,width:number,height:number){
    const corner=screen({x:-size/2,z:-size/2}),sizePx=size*ppm;
    const x=Math.max(0,corner.x),y=Math.max(0,corner.y);
    const w=Math.min(width,corner.x+sizePx)-x,h=Math.min(height,corner.y+sizePx)-y;
    if(w<=0||h<=0)return;
    const sheet=surface?raster:fallback,scale=sheet.width/sizePx;
    ctx.drawImage(sheet,(x-corner.x)*scale,(y-corner.y)*scale,w*scale,h*scale,x,y,w,h);
    const anchor=screen({x:0,z:0});
    ctx.save();ctx.translate(anchor.x,anchor.y);ctx.scale(ppm,ppm);
    ctx.lineCap='round';ctx.lineJoin='round';
    if(shore.length&&ppm>.25){
      ctx.fillStyle='#28606139';ctx.fill(lake);
    }
    function ink(path:Path2D,col:string,pixels:number){ctx.lineWidth=pixels/ppm;ctx.strokeStyle=col;ctx.stroke(path);}
    if(ppm>=.1)ink(minor,'#7f59323e',.65);
    if(ppm>=1.15)ink(fine,'#71481728',.8);
    ink(major,'#61412361',.9);
    ink(sea,'#ecd3a668',.75);
    ink(coast,'#f1dca991',3.5);ink(coast,'#23443e',1.25);
    ctx.restore();
    if(grain){
      const texture=ctx.createPattern(paper,'repeat');
      if(texture){ctx.fillStyle=texture;ctx.fillRect(x,y,w,h);}
    }
  }
  return paint;
}
