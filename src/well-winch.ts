/** Metres in the well frame. +Y is up, +Z towards the walker. Rotate
 * around Y by station.rot (+ pi on the back approach). Angles in radians. */
export type WellPoint={x:number;y:number;z:number};
export type WellSide=1|-1;
export const WELL_DRAW={
  duration:6.4,filled:4.64,startFlow:3.50,endFlow:4.46,reach:.75,lift:2.60,
  beam:2.08,water:.473,rim:.92,rest:.40,
  bucketBase:.102,bucketRadius:.132,bucketHeight:.203,bucketInside:.120,bucketBottom:.015,bucketFoot:.090,
  pivot:.159,bailRise:.144,bailWidth:.142,gripX:.060,
  jarRadius:.072,jarHeight:.18,jarNeck:.044,jarInside:.035,jarHandle:.136,jarHandleY:.091,
  ropeRadius:.012,drumRadius:.12,
} as const;
export type WellFrame={
  t:number;floor:number;releaseAt?:number;splashAt?:number;guide:WellPoint;
  bucket:WellPoint;tilt:number;bail:number;pivot:WellPoint;handle:WellPoint;
  jar:WellPoint;jarTilt:number;jarWeight:number;
  left:WellPoint;right:WellPoint;leftGrip:number;rightGrip:number;bailGrip:number;
  rope:WellPoint[];line:WellPoint[];turn:number;
  fill:number;flow:number;level:number;lip:WellPoint;mouth:WellPoint;
};

const D=WELL_DRAW;
const mix=(x:number,y:number,u:number)=>x+(y-x)*u;
const clamp=(x:number,a=0,b=1)=>Math.max(a,Math.min(b,x));
const point=(x:number,y:number,z:number):WellPoint=>({x,y,z});
const blend=(p:WellPoint,q:WellPoint,u:number)=>point(mix(p.x,q.x,u),mix(p.y,q.y,u),mix(p.z,q.z,u));
const step=(a:number,b:number,t:number)=>{
  const u=clamp((t-a)/(b-a));
  return u*u*u*(10+u*(6*u-15));
};
const ease=(a:number,b:number,t:number)=>{
  const u=clamp((t-a)/(b-a));
  return u*u*(3-2*u);
};
const on=(t:number,a:number,b:number,c:number,d:number)=>step(a,b,t)-step(c,d,t);
const ramp=.16;
/** Instantaneous outflow at the lip, normalized to the plateau. */
export function wellFlow(t:number){
  return ease(D.startFlow,D.startFlow+ramp,t)-ease(D.endFlow-ramp,D.endFlow,t);
}
/** Integral of wellFlow normalized to one dose, before its 180 ms flight. */
export function wellTransfer(t:number){
  const x=clamp(t-D.startFlow,0,D.endFlow-D.startFlow),length=D.endFlow-D.startFlow;
  const area=(u:number)=>ramp*u*u*u*(1-u*.5)/(length-ramp);
  return x<ramp?area(x/ramp):x>length-ramp?1-area((length-x)/ramp):(x-.5*ramp)/(length-ramp);
}
function lipAt(base:WellPoint,tilt:number){
  const c=Math.cos(tilt),s=Math.sin(tilt);
  return point(base.x,base.y+D.bucketHeight*c-D.bucketInside*s,base.z+D.bucketHeight*s+D.bucketInside*c);
}
// The paid-out end folds over the curb and hangs inside the shaft.
// Walk along the bends by arc length, keeping both sides of the drum coupled.
const bends=[[.948,.607],[.943,.516],[.933,.460],[.896,.432]];
function lineFor(draw:number){
  const line=[point(.12,2.196,.025),point(.24,2.04,.635)];
  let y=1.08-draw;
  if(y<.985){
    line.push(point(.24,.985,.635));
    let d=.985-y;
    for(const [nextY,nextZ] of bends){
      const p=line[line.length-1],h=Math.hypot(nextY-p.y,nextZ-p.z);
      if(d<=h){
        line.push(point(.24,mix(p.y,nextY,d/h),mix(p.z,nextZ,d/h)));
        return line;
      }
      line.push(point(.24,nextY,nextZ));d-=h;
    }
    y=.896-d;
    line.push(point(.24,y,.432));
  }else line.push(point(.24,y,.635));
  return line;
}
const lengthAtRest=D.beam-.355-(D.rest+D.pivot+D.bailRise);
// The knot slides clear of the fingers as the swivelling guide advances.
// On the centreline at rest the rig is symmetric for both approaches.
const offset=(guide:WellPoint)=>.020*step(.004,.18,guide.z);
function rig(base:WellPoint,tilt:number,bail:number,guide:WellPoint){
  const pivot=point(base.x,base.y+D.pivot*Math.cos(tilt),base.z+D.pivot*Math.sin(tilt));
  const handle=point(base.x,pivot.y+D.bailRise*Math.cos(bail),pivot.z+D.bailRise*Math.sin(bail));
  const knot=point(handle.x-offset(guide),handle.y,handle.z);
  const free=Math.hypot(guide.y-knot.y,guide.z-knot.z,knot.x);
  const draw=lengthAtRest-free;
  return {bucket:base,tilt,bail,pivot,handle,guide,lip:lipAt(base,tilt),
    rope:[point(0,D.beam,0),guide,knot],line:lineFor(draw),turn:draw/D.drumRadius};
}
// Inverse of the tilted frustum's spill volume from .35 to .23 full.
// Keep the lip fixed above the receiving mouth while the fill changes.
const tipAngle=(u:number)=>.77462742+u*(.12378431+u*(.00817343+u*.00419072));
const outlet=(take:number,floor:number)=>{
  const tilt=tipAngle(take);
  const off=lipAt(point(0,0,0),tilt);
  return {tilt,y:1.273+floor*.046-off.y,z:.668-off.z};
};

/** Sample the action clock directly, including assisted draws and pauses.
 * floor is the walker's ground altitude relative to the well origin. */
export function wellFrame(seconds:number,floor=0):WellFrame{
  const t=clamp(Number.isNaN(seconds)?0:seconds,0,D.duration);
  floor=clamp(Number.isFinite(floor)?floor:0,-.33,.03);
  const high=1.49+.56*floor;
  const dip=step(.64,.99,t),first=step(1.00,1.64,t),second=step(1.99,2.59,t);
  const draw=.268*first+.256*second-.175*dip;
  const lower=step(5.13,6.23,t);
  const lift=step(1.69,2.61,t)-step(5.28,6.24,t);
  const a=1.26*lift;
  const guide=point(0,D.beam-.355*Math.cos(a),.355*Math.sin(a));
  const length=mix(lengthAtRest-draw,lengthAtRest,lower)+.051*on(t,5.79,6.20,6.20,6.40);
  const swing=.525*(step(1.84,2.95,t)-step(5.18,6.12,t));
  const upwards=guide.y-Math.sqrt(Math.max(.01,length**2-(swing-guide.z)**2-offset(guide)**2))-D.pivot-D.bailRise;
  const pour=on(t,2.95,3.50,4.66,5.19);
  const take=wellTransfer(t),goal=outlet(take,floor);
  // Let the suspended pail lag the eye before the hand steadies it.
  // Counter-rotate the base about the grip so the rope stays taut.
  const cable=Math.asin(clamp((guide.z-swing)/length,-1,1));
  const drift=.83*cable*(on(t,1.76,2.05,2.38,2.92)+step(5.48,5.78,t));
  const sway=.32*drift,bow=.89*drift;
  const tilt=pour*goal.tilt+sway;
  const bail=pour*goal.tilt+.12*on(t,2.94,3.09,5.12,5.23)+bow;
  const bucket=point(0,
    mix(upwards,goal.y,pour)+D.pivot*(1-Math.cos(sway))+D.bailRise*(1-Math.cos(bow)),
    mix(swing,goal.z,pour)-D.pivot*Math.sin(sway)-D.bailRise*Math.sin(bow));
  const frame=rig(bucket,tilt,bail,guide);
  // Lift the canteen clear of the stone, then cross above the ledge.
  const raise=on(t,.43,1.00,5.48,5.91);
  const place=on(t,1.31,1.97,4.68,5.16);
  const reachRim=on(t,.99,1.45,5.04,5.48);
  const jar=point(-.32*(1-place),mix(mix(.94+floor,.993,raise),.943+.012*floor,place),
    mix(1,.753,reachRim));
  const jarTilt=0,jarWeight=on(t,.30,.43,5.90,6.00);
  const mouth=point(jar.x,jar.y+D.jarHeight,jar.z);
  const leftRest=point(-.309,.76+floor,1.06),rightRest=point(.332,.77+floor,1.068);
  const left=blend(leftRest,point(jar.x-D.jarHandle,jar.y+D.jarHandleY,jar.z),
    on(t,.02,.30,6.08,6.40));
  const leftGrip=on(t,.30,.43,5.91,6.08);
  // Slide back up the same rope between pulls, then transfer to the bow.
  const again=step(1.67,1.99,t),reach=step(.05,.55,t);
  const hold=point(.24,high-.175-draw+.268*again,.635);
  const bailGrip=step(2.62,2.93,t)-step(5.25,5.63,t);
  const grab=point(frame.handle.x+D.gripX,frame.handle.y,frame.handle.z);
  const hand=blend(hold,grab,step(2.62,2.89,t));
  const right=point(
    mix(mix(rightRest.x,hand.x,reach),rightRest.x,step(5.49,6.05,t)),
    mix(mix(rightRest.y,hand.y,step(.015,.495,t)),rightRest.y,step(5.79,6.32,t)),
    mix(mix(rightRest.z,hand.z,step(.19,.55,t)),rightRest.z,step(5.26,5.81,t)));
  right.y+=.21*on(t,5.28,5.72,5.72,6.32);
  const rightGrip=on(t,.55,.69,1.64,1.72)+on(t,1.91,1.99,2.54,2.62)+on(t,2.89,2.95,5.15,5.26);
  const fill=.23+.12*(step(.86,1.20,t)-take);
  return {t,floor,splashAt:5.895,...frame,jar,jarTilt,jarWeight,mouth,left,right,leftGrip,rightGrip,bailGrip,
    flow:wellFlow(t),fill,level:wellTransfer(t-.18)};
}


// Inverse of 3u²-2u³, used once for the descent's crossing of the pool.
const inverseEase=(u:number)=>.5-Math.sin(Math.asin(1-2*clamp(u))/3);

/** Use the exact frame at the instant the player lets go. Elapsed seconds
 * refer to the release, not the original action. No player transform is
 * held. The spout stops immediately, but the last drops remain in flight.
 * lift is the walker's rise in metres from the start of a jump.
 * walk is a grounded release, including a step in the well's XZ plane. */
export function releaseWell(start:WellFrame,seconds:number,lift=0,walk?:{x:number;z:number}):WellFrame|null{
  const elapsed=Math.max(0,Number.isNaN(seconds)?0:seconds),t=start.t+elapsed;
  const keepDrawing=start.t>=5.26;
  if(elapsed>=1.55||keepDrawing&&t>=D.duration)return null;
  const tail=start.t>D.startFlow&&start.t<D.filled?.18:0;
  const letGo=1-step(0,.13,elapsed);
  // Let the fingers open before a rising thigh pushes the canteen
  // away from the belt. Leave the mouth over the curb during a pour.
  const pose=keepDrawing?wellFrame(t,start.floor):start;
  const belt=lift>0&&Number.isFinite(lift)&&elapsed>0&&start.jarWeight>0?
    ease(.84,.96,pose.jar.z)*(1-step(.16,.42,elapsed)):0;
  const sway=belt?belt*ease(.085,.33,lift):0;
  const side=belt?belt*ease(.173,.37,lift):0;
  // Once the fingers clear the handle, allow a second short swing
  // ahead of the knee, including a diagonal step towards the well.
  const knee=belt?belt*ease(.36,.48,lift):0;
  // On foot, unhook the flask before the arm comes back. If a jump
  // follows a sidestep, keep the stride already taken on the ground.
  const walking=!!walk&&elapsed>0&&Number.isFinite(walk.x+walk.z);
  const carry=walking&&start.jarWeight>0?ease(.80,.96,pose.jar.z)*(1-step(.16,.32,elapsed)):0;
  let dx=0,dy=0,dz=0;
  if(carry&&walk){
    const clear=carry*ease(.003,.064,elapsed);
    dx=carry*clamp(walk.x,-.23,.14)+.052*clear;
    dy=.060*clear;
    dz=carry*clamp(walk.z,-.054,.19)-.072*clear;
  }
  const follow=(p:WellPoint)=>point(p.x-.047*side-.023*knee+dx,p.y+.005*sway+dy,p.z-.063*sway-.011*knee+dz);
  if(carry){
    // Stone radius .858 m, flask .072 m and .020 m of room until the base clears.
    const jar=follow(pose.jar);
    const edge=Math.sqrt(Math.max(0,.95**2-jar.x**2));
    dz+=Math.max(0,edge-jar.z)*(1-ease(D.rim+.019,D.rim+.038,jar.y));
  }
  // While the bow is upright the palm travels further past the free
  // strand. The short, tilted grip above the mouth gives it less impulse.
  const jump=lift>0&&Number.isFinite(lift)&&elapsed>0?
    (.19-.122*ease(.06,.62,start.tilt))*on(start.t,2.71,2.815,5.4,5.6)*ease(.025,.225,lift)*(1-step(.10,.37,elapsed)):0;
  const onFoot=walking ? .165*on(start.t,2.71,2.815,5.4,5.6)*(1-ease(.06,.55,start.tilt))*
    ease(.006,.066,elapsed)*(1-step(.10,.37,elapsed)):0;
  const recoil=Math.max(jump,onFoot);
  const release={
    ...(sway||carry?{jar:follow(pose.jar),mouth:follow(pose.mouth),left:follow(pose.left)}:null),
    t,releaseAt:start.t,flow:0,
    level:Math.min(wellTransfer(start.t),wellTransfer(t-.18)),
    leftGrip:start.leftGrip*letGo,rightGrip:start.rightGrip*letGo,bailGrip:start.bailGrip*letGo,
    jarWeight:start.jarWeight*(1-step(tail,tail+.16,elapsed)),
  };
  if(keepDrawing)return {...pose,...release,line:deflect(pose.line,recoil)};
  if(start.t<.64)return elapsed<.18?{...start,...release,splashAt:undefined}:null;
  // Decelerate the draw along the same curve. The integral of a half
  // cosine matches both the velocity and acceleration at release.
  const brake=start.t>=.96&&start.t<2.64?.32:.20;
  const u=clamp(elapsed/brake);
  const hold=wellFrame(start.t+.5*brake,start.floor);
  const coast=.5*brake*(u+Math.sin(Math.PI*u)/Math.PI);
  const moving=u===1?hold:wellFrame(start.t+coast,start.floor);
  const height=Math.max(0,hold.bucket.y-D.rest);
  const delay=brake+(.39-brake)*ease(.28,.45,hold.bucket.z);
  const drop=.36+1.08*Math.sqrt(2*height/9.81);
  const contact=delay+drop,end=contact+.26;
  if(elapsed>=end)return null;
  const plunge=.048*ease(.0,.31,height);
  const y=mix(moving.bucket.y,D.rest-plunge,ease(delay,contact,elapsed))+plunge*ease(contact,end,elapsed);
  const z=moving.bucket.z*(1-step(.025,Math.min(contact,.74),elapsed));
  // The last drop has already left. Never tip further than the liquid
  // left in the pail permits, even if the interrupted draw had momentum.
  const settle=1-step(0,.49,elapsed);
  const tilt=Math.min(moving.tilt,tipAngle(wellTransfer(start.t)))*settle;
  const bail=tilt+(moving.bail-moving.tilt)*settle;
  const angle=Math.atan2(moving.guide.z,D.beam-moving.guide.y)*(1-step(.08,contact,elapsed));
  const guide=point(0,D.beam-.355*Math.cos(angle),.355*Math.sin(angle));
  const splashAt=hold.bucket.y>D.water?start.t+delay+drop*inverseEase((hold.bucket.y-D.water)/(height+plunge)):undefined;
  const frame=rig(point(0,y,z),tilt,bail,guide);
  const fill=mix(start.fill,.23,ease(contact-.07,end,elapsed));
  return {...start,...frame,...release,line:deflect(frame.line,recoil),fill,splashAt};
}

// The loose strand bends in its first transverse mode as the arm leaves.
// Pay for the bow by lifting the end, retaining all eight segment lengths.
function deflect(line:WellPoint[],amplitude:number){
  if(!amplitude)return line;
  const [a,eye,q]=line,neck=point(eye.x,eye.y-.060,eye.z);
  // Keep the first 60 mm straight through the eye. The renderer has
  // room for 16 points, including the four bends below the hand.
  const out=[a,eye,neck],span=(neck.y-q.y)/8;
  const side=.16,forward=Math.sqrt(1-side**2);
  let y=neck.y,prior=0;
  for(let i=1;i<=8;i++){
    const d=amplitude*Math.sin(i*Math.PI/8);
    y-=Math.sqrt(span*span-(d-prior)**2);
    out.push(point(eye.x-side*d,y,eye.z-forward*d));
    prior=d;
  }
  for(let i=3;i<line.length;i++)out.push(point(line[i].x,line[i].y+y-q.y,line[i].z));
  return out;
}
