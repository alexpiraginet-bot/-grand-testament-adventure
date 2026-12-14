// Photograph the water crossing once. Waves affect the swimmer's movement,
// but never interrupt a continuous transition by toggling the lens.
type Point3={x:number;y:number;z:number};
const mix=(a:number,b:number,u:number)=>a+(b-a)*u;
const ease=(n:number)=>{const v=Math.min(1,Math.max(0,n));return v*v*(3-2*v);};
// The surface renderer is one-sided. Let the underwater dome take over
// just before the physical plane so the horizon never shows through it.
export const immersionAt=(y:number)=>ease((.235-y)/.22);

export function diveFrame(offset:number,normalY:number,range:number,pitch:number,portrait:boolean,photo=false){
  if(!(offset>0))return {y:normalY,dist:range,angle:pitch,side:0,aim:0,blend:0};
  const u=ease(offset/.64);
  // The pivot gently follows the upper back. Ignore stroke bob and keep
  // the horizon stable through the hands' fast sweep on each side.
  const y=mix(normalY,-.24-offset,u);
  const normal=portrait?3.74:3.34;
  const photoZoom=range*normal/((portrait?5.2:4.4)*.82);
  const dist=mix(range,photo?photoZoom:Math.min(range,normal),u);
  // Look up to see the moving water surface, or down to study the shore.
  const underwater=.326+(pitch-.275)*(pitch<.275?2.38:1.04);
  const angle=mix(pitch,Math.min(.95,Math.max(-.79,underwater)),u);
  const side=u*(portrait?1.14:1.32)*Math.min(1,dist/3.2);
  const aim=u*Math.min(1,dist/3.2)*Math.max(-.53,Math.min(.43,(.28-angle)*.73));
  return {y,dist,angle,side,aim,blend:u};
}

/** Fit the eye between the underside of the waves and the lake floor.
 * Probe the whole boom in case a sloping bank crosses it before its tip.
 * The regular geometry ray still handles stone, jetties and hulls. */
export function fitUnderwater(eye:Point3,head:Point3,blend:number,bed:(x:number,z:number)=>number){
  if(blend<=0)return;
  const bottom=bed(eye.x,eye.z)+.56;
  const above=Math.max(eye.y,.4);
  const under=Math.max(bottom,Math.min(-.40,eye.y));
  // Keep a steep look from lifting a submerged eye over the surface.
  const projected=mix(above,under,blend);
  eye.y=Math.max(bottom,projected);
  const dx=eye.x-head.x,dy=eye.y-head.y,dz=eye.z-head.z;
  const steps=Math.ceil(Math.hypot(dx,dz)/.32);
  for(let i=1;i<=steps;i++){
    const t=i/steps;
    const floor=bed(head.x+t*dx,head.z+t*dz);
    if(floor+.48>head.y+t*dy||blend>.999&&floor>-.97){
      const u=(i-1)/steps;
      eye.x=head.x+u*dx;eye.y=head.y+u*dy;eye.z=head.z+u*dz;break;
    }
  }
}
