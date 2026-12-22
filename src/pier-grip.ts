import type {Vec2} from './missions.ts';
import type {Pier} from './harbor-pier.ts';
import {pierCoords,pierPoint,pierTop,PIER_END,PIER_WIDTH,type Port} from './lake-voyage-ports.ts';
import {regionalGap} from './regional-pier-access.ts';
import {BOATS,SKIFF} from './harbor-fleet.ts';
import {BODY_RADIUS,type VillagePhysics} from './village-physics.ts';
import {MOTION,type Grip} from './traversal.ts';

type Post={u:number;v:number;line:number;sag:number};
type Plank={u:number;v:number;radius:number;raised:()=>boolean;top:number};
export type Dock={origin:Vec2;forward:Vec2;right:Vec2;end:number;half:number;lip:number;
  curb:number;lean:number;posts:Post[][];plank?:Plank};
type Ride={readonly secured:boolean;readonly landedPier:Port|null};
const clamp=(n:number,a:number,b:number)=>Math.max(a,Math.min(b,n));
const sides=[-1,1];
// Leave room for the releasing hand as the knee comes over the edge.
// Plank clearance is measured from its side, post clearance from its axis.
const postMargin=.665,plankMargin=.57;

/** The side ropes open only during an assisted crossing. Raised boarding
 * planks on the skiff side remain solid for a walker or returning swimmer. */
export function dockProfiles(physics:Pick<VillagePhysics,'addBody'>,piers:readonly Pier[],ports:readonly Port[],ride:Ride){
  const skiff=BOATS[SKIFF];
  const docks:Dock[]=piers.map((p,index)=>{
    const posts=p.knots.map((row,j)=>row.map(([x,line,z],i)=>{
      const opening=index===1&&j===0&&i>0&&row[i-1][2]<skiff.z&&z>skiff.z;
      const top=line+.107;
      physics.addBody({x:x+sides[j]*.048,z,rot:0,hx:.185,hz:.15,top,bottom:-2});
      return {u:z-p.z,v:x-p.x,line,sag:opening?0:.135};
    }));
    const plank=index===1?{u:skiff.z+.44-p.z,v:23.51-p.x,radius:.43,top:1.785,raised:()=>!ride.secured}:undefined;
    return {origin:p,forward:{x:0,z:1},right:{x:1,z:0},half:p.half,end:p.length,lip:.153,curb:.088,lean:.095,posts,plank};
  });
  for(const p of ports){
    const end=p.length+PIER_END-.14,half=PIER_WIDTH/2,n=Math.round((end+.14)/3.36),step=(end-.28)/n;
    const rot=Math.atan2(-p.forward.z,p.forward.x);
    const part=(u:number,v:number,hx:number,hz:number,top:number)=>{
      physics.addBody({...pierPoint(p,u,v),hx,hz,bottom:-2.43,top,rot});
    };
    const posts=sides.map(side=>Array.from({length:n+1},(_,i)=>{
      const u=.28+i*step,v=side*(half+.03),h=pierTop(p,u),open=i===n||side===1&&i===n-1;
      const top=h+(open?.22:.79),sag=open?0:regionalGap(p,side,u-step,u)?.135:.113;
      part(u,v+side*.034,.13,.154,top);
      if(i)part(u-step*.5,v,step*.5,.046,pierTop(p,u-step*.5)+(open?.09:.56));
      return {u,v,line:h+.61,sag};
    }));
    part(end+.043,0,.065,half,.718);
    const plank={u:pierCoords(p,p.gate.x,p.gate.z).u,v:.83,radius:.413,top:1.258,raised:()=>ride.landedPier!==p};
    docks.push({origin:p.site,forward:p.forward,right:p.right,half,end,lip:.118,curb:0,lean:0,posts,plank});
  }
  for(const d of docks){
    const b=d.plank;if(!b)continue;
    const rot=Math.atan2(-d.forward.z,d.forward.x);
    physics.addBody({...point(d,b.u,b.v),hx:b.radius,hz:.057,rot,bottom:.53,
      get top(){return b.raised()?b.top:-Infinity;}});
  }
  return docks;
}
function point(d:Dock,u:number,v:number){
  return {x:d.origin.x+u*d.forward.x+v*d.right.x,z:d.origin.z+u*d.forward.z+v*d.right.z};
}

// Projection onto a swept horizontal capsule segment, in along/across coordinates.
function crosses(u:number,v:number,f:number,l:number,x:number,z:number,r:number){
  const a=f-u,b=l-v;
  const k=clamp(((x-u)*a+(z-v)*b)/(a*a+b*b||1),0,1);
  return (u+k*a-x)**2+(v+k*b-z)**2<r*r;
}
function lip(posts:Post[],u:number,floor:number,curb:number){
  for(let i=1;i<posts.length;i++){
    const a=posts[i-1],b=posts[i];
    if(!b.sag||u<a.u||u>b.u)continue;
    const k=(u-a.u)/(b.u-a.u);
    return a.line+(b.line-a.line)*k-4*k*(1-k)*b.sag+.022;
  }
  return floor+curb;
}

/** Check both legs of Traversal.rise, not just the planks under the final
 * footprint. Shift along the edge only far enough to find a clear span. */
export function pierHold(d:Dock,p:Vec2,y:number,heading:number,best:number,
  deck:(x:number,z:number)=>number|null,busy:(x:number,z:number)=>boolean){
  const {origin:o,forward:a,right:b,half,end,plank}=d;
  const u=(p.x-o.x)*a.x+(p.z-o.z)*a.z,v=(p.x-o.x)*b.x+(p.z-o.z)*b.z;
  if(u<2||u>end+1.25||Math.abs(v)>half+1.25)return null;
  const front=u>=end-.05&&u-end>=Math.abs(v)-half;
  if(!front&&Math.abs(v)<half-.055)return null;
  const side=Math.sign(v)||1,posts=d.posts[side<0?0:1],last=posts.at(-1);
  if(!last)return null;
  const angle=front?Math.atan2(-a.x,a.z):Math.atan2(-side*b.x,side*b.z);
  const cost=.13*(1-Math.cos(angle-heading));
  const raised=plank&&plank.raised();
  let grip:Grip|null=null;
  const attempt=(along:number)=>{
    const f=front?end:clamp(along,1.5,end-.62);
    const rail=f<posts[0].u-.13?side*half:last.v;
    const l=front?clamp(along,-half+.72,half-.72):rail;
    const gap=Math.hypot(f-u,l-v),score=gap+cost;
    if(score>=best||gap>1.14)return;
    const reach=Math.min(MOTION.climbReach,gap),x=f+(front?reach:0),z=l+(front?0:reach*side);
    for(const pole of posts){
      if(Math.abs(pole.u-f)>1.7)continue;
      // The pull runs perpendicular to the edge once the shoulders square up.
      if(front?pole===last&&Math.abs(pole.v-l)<postMargin-1e-5:Math.abs(pole.u-f)<postMargin-1e-5)return;
      // The piles at home lean outwards below the waterline. Test both
      // ends of that projection, including the submerged foot of the pile.
      if(crosses(u,v,x,z,pole.u,pole.v,BODY_RADIUS+(d.lean?.135:.125)))return;
      if(d.lean&&crosses(u,v,x,z,pole.u,pole.v+d.lean*side,BODY_RADIUS+.131))return;
    }
    if(raised&&(front?Math.abs(l-plank.v)<.43&&Math.abs(f-plank.u)<1.52:
      Math.abs(f-plank.u)<plank.radius+plankMargin-1e-5&&Math.abs(l-plank.v)<1))return;
    const q=point(d,front?f-.69:f,front?l:side*(half-.67));
    const floor=deck(q.x,q.z);
    if(floor===null||floor-y<.15||busy(q.x,q.z))return;
    const top=front?floor+d.lip:lip(posts,f,floor,d.curb);
    // Finish sliding into the bay before reaching forward. Long offsets
    // cost time instead of accelerating the swimmer through the post.
    const alignment=Math.max(0,Math.hypot(x-u,z-v)*.42-.04);
    grip={edge:point(d,f,l),point:q,floor,top,heading:angle,alignment};
    best=score;
  };
  const along=front?v:u;
  attempt(along);
  if(!grip){
    if(!front){
      for(const pole of posts)if(Math.abs(u-pole.u)<1.66){
        attempt(pole.u-postMargin);attempt(pole.u+postMargin);
      }
      if(raised){attempt(plank.u-plank.radius-plankMargin);attempt(plank.u+plank.radius+plankMargin);}
    }
    for(const offset of [.34,-.34,.62,-.62,.96,-.96,1.1,-1.1])attempt(along+offset);
  }
  return grip?{grip,score:best}:null;
}
