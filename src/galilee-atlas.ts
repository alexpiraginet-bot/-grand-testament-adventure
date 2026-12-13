// Single north-up projection for the regional chart, minimap and walking guide.
// The image comes from the same decoded heights used by the boat and avatar.
import {GalileeField} from './galilee-field.ts';
import {marketSquare} from './galilee-access.ts';
import {GALILEE_SITES} from './galilee-sites.ts';
import type {GalileeRoad} from './galilee-roads.ts';
import type {Trail} from './galilee-grove-trails.ts';
import type {Terrain} from './terrain.ts';
import type {MapPin,Screen} from './cartography.ts';
import type {Vec2} from './missions.ts';

export const squares:readonly MapPin[]=[
  {...marketSquare,label:'Cafarnaum'},
  ...GALILEE_SITES.map(s=>({...s.square,label:s.name})),
];

/** Surface of the projected square (water included) and the horizontal
 * distance along guided paths, independent of draw distance or quality. */
export function regionMeasures(size:number,network:readonly Pick<GalileeRoad,'points'>[]){
  let metres=0;
  for(const {points} of network)for(let i=1;i<points.length;i++){
    metres+=Math.hypot(points[i].x-points[i-1].x,points[i].z-points[i-1].z);
  }
  return {km2:size*size/1e6,metres};
}

export function trailPrefix(route:readonly Vec2[],at:Vec2,radius:number){
  // Only the initial stretch belongs on the radar. Preserve its last crossing
  // segment so a long straight road reaches all the way to the clipping edge.
  const r2=radius*radius;
  for(let i=1;i<route.length;i++){
    const p=route[i];
    if((p.x-at.x)**2+(p.z-at.z)**2>r2)return route.slice(0,i+1);
  }
  return route;
}

export function galileeRaster({h,n,step}:Pick<GalileeField,'h'|'n'|'step'>){
  const side=n-1;
  const rgba=new Uint8ClampedArray(4*side*side);
  for(let j=0;j<side;j++)for(let i=0;i<side;i++){
    const k=j*n+i,at=(j*side+i)*4;
    const a=h[k],b=h[k+1],c=h[k+n],d=h[k+n+1];
    const y=.25*(a+b+c+d);
    const east=(b-a+d-c)/step*.5,south=(c-a+d-b)/step*.5;
    const sun=134*(.59*east+.65*south)/Math.sqrt(1+east*east+south*south);
    const shade=Math.max(-67,Math.min(42,sun));
    if(y>=0){
      const slope=Math.min(1,y/560);
      const line=Math.floor(Math.min(a,b,c,d)/50)!==Math.floor(Math.max(a,b,c,d)/50)?10:0;
      const v=shade-line;
      rgba[at]=229-51*slope+v;rgba[at+1]=207-53*slope+v;rgba[at+2]=165-54*slope+v;
    }else{
      const shallows=Math.max(0,1+y/11),edge=Math.max(a,b,c,d)>=0?26:0;
      const u=shade*.35+edge;
      rgba[at]=48+65*shallows+u;rgba[at+1]=102+51*shallows+u;rgba[at+2]=105+39*shallows+u;
    }
    rgba[at+3]=255;
  }
  return rgba;
}

function reliefSheet(field:GalileeField){
  const canvas=document.createElement('canvas');
  canvas.width=canvas.height=field.n-1;
  canvas.getContext('2d')?.putImageData(new ImageData(galileeRaster(field),canvas.width),0,0);
  return canvas;
}

type Ink=CanvasRenderingContext2D;
function inkChunks(trails:readonly Trail[]){
  const chunks:{x0:number;z0:number;x1:number;z1:number;path:Path2D;width:number}[]=[];
  for(const {points,width=2.5} of trails){
    for(let i=0;i<points.length-1;i+=24){
      const path=new Path2D(),anchor=points[i];
      path.moveTo(anchor.x,anchor.z);
      let x0=anchor.x,x1=x0,z0=anchor.z,z1=z0;
      for(let k=i+1;k<points.length&&k<=i+24;k++){
        const {x,z}=points[k];
        x0=Math.min(x,x0);x1=Math.max(x,x1);z0=Math.min(z,z0);z1=Math.max(z,z1);
        path.lineTo(x,z);
      }
      chunks.push({x0,z0,x1,z1,path,width});
    }
  }
  return chunks;
}

export function galileeAtlas(terrain:Terrain,network:readonly GalileeRoad[],lanes:readonly Trail[]){
  const field=terrain.region;
  if(!(field instanceof GalileeField))return null;
  const routes=inkChunks(lanes),half=field.size/2;
  const makeSheet=()=>reliefSheet(field);
  // The local HUD does not need the regional relief until the first map
  // opening or the edge of town. Keep its pixel buffers out of boot.
  let sheet:HTMLCanvasElement|undefined;
  function relief(ctx:Ink,screen:Screen,ppm:number,width:number,height:number){
    const a=screen({x:-half,z:-half}),side=half*2*ppm;
    const x=Math.max(a.x,0),y=Math.max(a.y,0);
    const w=Math.min(width,a.x+side)-x,h=Math.min(height,a.y+side)-y;
    if(w<=0||h<=0)return;
    sheet??=makeSheet();
    const m=sheet.width/side;
    ctx.drawImage(sheet,(x-a.x)*m,(y-a.y)*m,w*m,h*m,x,y,w,h);
  }
  function paths(ctx:Ink,screen:Screen,ppm:number,width:number,height:number){
    const origin=screen({x:0,z:0}),gap=6+2/ppm;
    const left=-origin.x/ppm-gap,top=-origin.y/ppm-gap;
    const right=(width-origin.x)/ppm+gap,bottom=(height-origin.y)/ppm+gap;
    ctx.save();ctx.translate(origin.x,origin.y);ctx.scale(ppm,ppm);
    ctx.lineCap=ctx.lineJoin='round';
    for(const border of [true,false]){
      ctx.strokeStyle=border?'#6e4a2a99':ppm<.4?'#ffebc4':'#f8e6c2ce';
      for(const s of routes){
        if(s.x0>right||s.z0>bottom||s.x1<left||s.z1<top||ppm<.14&&s.width<3)continue;
        ctx.lineWidth=Math.max(s.width,(ppm<.14?.94:1.66)/ppm)+(border?1.45/ppm:0);
        ctx.stroke(s.path);
      }
    }
    ctx.restore();
  }
  return {squares,relief,paths,network};
}
export type GalileeAtlas=NonNullable<ReturnType<typeof galileeAtlas>>;
