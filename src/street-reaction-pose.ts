import type {Bone} from 'three/webgpu';
import {BRUSH_REPLY,BRUSH_END,type BrushReaction} from './street-contact.ts';

function ease(x:number){
  return x<=0?0:x>=1?1:x*x*(3-2*x);
}

/** Add to a freshly evaluated walk pose. Hips, feet and stride stay in the
 * movement solver. A carried load is fitted to the resulting shoulder line
 * by Portage, so its two hand contacts remain in charge of the arm chains.
 */
export function acknowledge(b:Bone[],reaction:BrushReaction){
  const {elapsed:t,lean,spoken,strength}=reaction;
  const detailed=b.length===31;
  // The flank gives first. A glance and one small nod arrive later, as the
  // other person passes. Only the resident answering moves their jaw.
  const fold=strength*ease(t/.135)*ease((.65-t)/.515);
  const nod=ease((t-.48)/.23)*ease((1.14-t)/.37);
  const response=t-BRUSH_REPLY;
  const answer=spoken?ease((response+.17)/.34)*ease((1.13-response)/.46):0;
  const voice=spoken?ease(response/.09)*ease((BRUSH_END-.29-t)/.29):0;
  const tip=fold*lean;
  const head=b[detailed?5:2].rotation;
  const torso=b[1].rotation;
  torso.x-=.046*fold-.028*nod;
  torso.y-=.106*tip;
  torso.z-=(detailed?.098:.143)*tip;
  if(detailed){
    b[2].rotation.z-=.073*tip;
    b[3].rotation.y-=.086*tip;
    b[4].rotation.z+=.051*tip;
    b[6].rotation.x+=voice*(.022+.018*Math.sin(17*t)*Math.sin(5.3*t));
  }
  head.x+=.145*nod+.036*fold+.058*voice*Math.sin(6.6*response);
  head.y+=.108*tip;
  head.z+=.077*tip;
  // Tuck the touched arm in and lift the other hand slightly in reply.
  for(const sign of [1,-1]){
    const near=sign!==lean;
    const arm=detailed?(sign>0?12:24):(sign>0?6:11);
    if(detailed&&near)b[arm-1].rotation.z+=sign*.107*fold;
    if(near){
      b[arm].rotation.x+=.21*fold;
      b[arm+1].rotation.x-=.47*fold;
    }else{
      b[arm].rotation.x-=.27*answer;
      b[arm].rotation.z+=sign*(.061*fold+.049*answer);
      b[arm+1].rotation.x-=.96*answer;
      b[arm+1].rotation.y-=sign*.29*answer;
      if(detailed)b[arm+2].rotation.x+=.13*answer;
    }
  }
}
