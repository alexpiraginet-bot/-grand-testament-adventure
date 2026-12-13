// A roof in this plan is a slab in local house coordinates. Keep furnishings
// on that slab, clear of the stone curb and of the well of the open court.
import type {Dwelling} from './dwelling-plan.ts';
import {buildingPoint,rng} from './world-layout.ts';
import type {Frame} from './village-geometry.ts';

export type RoofUse='reeds'|'linen'|'line'|'jars'|'mat';
export type Terrace=Frame&{
  kind:RoofUse;home:number;roof:number;
  sx:number;sy:number;sz:number;dye:number;gain:number;
};
const dyes=[0xfff9eb,0xead7c3,0xffe6bf,0xecd7ba,0xc0d0ca,0xd8b89b,0xfffcf8,0xd8bda5];
const pottery=[0xfff5de,0xeebab1,0xfff7ef,0xebb086,0xfcede2];
const washing=[0xfff7e0,0xb2cccd,0xc99480,0xf2cba5,0xe3ded4,0xa5b2b9,0xd2b78d,0xfffaf0];

// Prototype half-extents include projecting sticks, tassels and the maximum
// travel of the washing in a gust. Secondary jars have their own clear lane.
export const roofBounds:Record<RoofUse,readonly [number,number]>={
  reeds:[1.66,1.075],linen:[1.66,1.075],line:[1.62,.41],jars:[.804,.55],mat:[1.11,.691],
};

export function roofLayout(homes:readonly Dwelling[]){
  const results:Terrace[]=[];
  for(const h of homes){
    const r=rng(289087+h.id*14369),p=h.plan;
    const pick=r();
    if(pick>=.457)continue;
    const kind:RoofUse=pick<.113?'reeds':pick<.202?'linen':pick<.298?'line':pick<.392?'jars':'mat';
    const roofIndex=kind==='jars'&&h.roofs.length>1&&r()<.49?1:0;
    const roof=h.roofs[roofIndex];
    const left=roof.x-roof.w/2+(roofIndex?.145:.405),right=roof.x+roof.w/2-(roofIndex?.145:.405);
    const back=roof.z-roof.d/2+(roofIndex?.32:.421),front=roof.z+roof.d/2-(roofIndex?.51:.159);
    const offset=r()<.5?-1:1;
    const put=(use:RoofUse,x0:number,x1:number,side:number)=>{
      const isPot=use==='jars',rack=use==='line',small=isPot||use==='mat';
      const rotation=(r()<.5?Math.PI:0)+(roofIndex?Math.PI*.5:0)+(r()-.5)*(small?.27:.066);
      const [w,d]=roofBounds[use],c=Math.abs(Math.cos(rotation)),s=Math.abs(Math.sin(rotation));
      let sx=small?.79+r()*.25:.83+r()*.325,sz=small?sx:.834+r()*.252;
      const fit=Math.min(1,(x1-x0)*.5/(w*c*sx+d*s*sz),(front-back)*.5/(w*s*sx+d*c*sz));
      if(fit<.69)return null;
      sx*=fit;sz*=fit;
      const ex=c*w*sx+s*d*sz,ez=s*w*sx+c*d*sz;
      const u=.435+r()*.47;
      const x=(x0+x1)/2+side*((x1-x0)/2-ex)*u;
      const z=back+ez+r()*(front-back-2*ez);
      const palette=isPot?pottery:rack?washing:dyes;
      results.push({...buildingPoint(p,x,z),y:p.y+roof.top,rot:p.rot+rotation,
        home:h.id,roof:roofIndex,kind:use,sx,sz,sy:small?sx:rack?.81+r()*.34:.912+r()*.186,
        dye:palette[Math.floor(r()*palette.length)],gain:.938+.211*r()});
      return {x,ex};
    };
    const main=put(kind,left,right,offset);
    if(!main||roofIndex||kind==='jars'||r()>.42)continue;
    if(offset===1)put('jars',left,main.x-main.ex-.178,-offset);
    else put('jars',main.x+main.ex+.178,right,-offset);
  }
  return results;
}
