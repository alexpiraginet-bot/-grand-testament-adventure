// Photograph the water crossing once. Waves affect the swimmer's movement,
// but never interrupt a continuous transition by toggling the lens.
type Point3={x:number;y:number;z:number};
const mix=(a:number,b:number,u:number)=>a+(b-a)*u;
const ease=(n:number)=>{const v=Math.min(1,Math.max(0,n));return v*v*(3-2*v);};
// The surface renderer is one-sided. Let the underwater dome take over
// just before the physical plane so the horizon never shows through it.
export const immersionAt=(y:number)=>ease((.235-y)/.22);

export function diveFrame(offset:number,normalY:number,range:number,pitch:number,portrait:boolean,photo=false,aspect=portrait?.5625:16/9,fov=portrait?62:52){
  if(!(offset>0))return {y:normalY,dist:range,angle:pitch,side:0,aim:0,blend:0};
  const u=ease(offset/.64);
  // The pivot gently follows the upper back. Ignore stroke bob and keep
  // the horizon stable through the hands' fast sweep on each side.
  const y=mix(normalY,-.24-offset,u);
  const normal=portrait?3.74:3.34;
  const photoZoom=range*normal/((portrait?5.2:4.4)*.82);
  // A 1.2 m horizontal half-frame also fits a sideways stroke. Portrait
  // desktop windows have a narrower lens than touch screens.
  const halfWidth=aspect*Math.tan(fov*Math.PI/360);
  const room=portrait?Math.min(4.85,Math.max(normal,1.22/Math.max(.1,halfWidth))):0;
  const dist=mix(range,photo?photoZoom:Math.max(room,Math.min(range,normal)),u);
  // Look up to see the moving water surface, or down to study the shore.
  const underwater=.326+(pitch-.275)*(pitch<.275?2.38:1.04);
  const angle=mix(pitch,Math.min(.95,Math.max(-.79,underwater)),u);
  // Looking up in a tall viewport pushes the feet out at the left edge.
  // Gradually return towards the spine on narrow screens. Keep the manual
  // photo orbit and the wider three-quarter composition untouched.
  const narrow=photo?0:1-ease((aspect-.56)/.37);
  const upward=ease((.13-angle)/.72);
  const side=u*(portrait?1.14:1.32)*Math.min(1,dist/3.2)*(1-narrow*(.12+.27*upward));
  const aim=u*Math.min(1,dist/3.2)*Math.max(-.53,Math.min(.43-.115*narrow*upward,(.28-angle)*.73));
  return {y,dist,angle,side,aim,blend:u};
}

/** Fit the eye between the underside of the waves and the lake floor.
 * Probe the whole boom in case a sloping bank crosses it before its tip.
 * The regular geometry ray still handles stone, jetties and hulls. */
export function fitUnderwater(eye:Point3,head:Point3,blend:number,bed:(x:number,z:number)=>number,minRange=0){
  if(blend<=0)return;
  const bottom=bed(eye.x,eye.z)+.56;
  const above=Math.max(eye.y,.4);
  const under=Math.max(bottom,Math.min(-.40,eye.y));
  // Keep a steep look from lifting a submerged eye over the surface.
  const projected=mix(above,under,blend);
  eye.y=Math.max(bottom,projected);
  // A tilted boom against the bed or the underside of a wave used to
  // fold into the back of the swimmer. Recover the lost range by sliding
  // away in the horizontal plane, then check the entire new segment.
  if(minRange>0){
    const dx=eye.x-head.x,dy=eye.y-head.y,dz=eye.z-head.z;
    const planar=Math.hypot(dx,dz),goal=Math.sqrt(Math.max(0,minRange*minRange-dy*dy));
    if(goal>planar+.001&&planar>.1){
      const k=mix(1,goal/planar,blend);
      eye.x=head.x+dx*k;eye.z=head.z+dz*k;
      eye.y=Math.max(eye.y,Math.min(-.4,bed(eye.x,eye.z)+.56));
    }
  }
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
