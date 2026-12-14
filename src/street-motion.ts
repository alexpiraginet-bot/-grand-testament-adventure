import {headingTo} from './interactions.ts';
import type {Vec2} from './missions.ts';
import type {Resident,StreetPlan} from './residents.ts';
import {PEDESTRIAN_RADIUS,StreetSpace,squared,segmentDistance2} from './street-space.ts';
import type {StreetNeighbours} from './street-neighbours.ts';
import {BRUSH_END,BRUSH_YIELD,HERO_RADIUS,SHORT_STEP,STEP_AHEAD,type StreetPass} from './street-contact.ts';

export type Other=Vec2&{radius?:number;kind?:string};
const angle=(x:number)=>Math.atan2(Math.sin(x),Math.cos(x));
const clamp=(x:number,a:number,b:number)=>Math.max(a,Math.min(b,x));
const range=(a:Vec2,b:Vec2)=>Math.sqrt(squared(a,b));
const copy=(p:Vec2)=>({x:p.x,z:p.z});
// Match the swept tests on a proposed detour to the contact test used
// on each step. Even a centimetre of difference can select a path that
// the person cannot walk, then repeat the same blocked turn indefinitely.
const HERO_GAP=.79,PERSON_GAP=.745,VIEW_GAP=.62;
const otherGap=(p:Other)=>PEDESTRIAN_RADIUS+(p.radius??.35)+.055;

// On a short yield, step back if going forwards would turn the chest
// more than about 55° away from its current facing. Choose once for the
// whole segment, even if the passer-by leaves earshot halfway through.
function backstep(r:Resident,q:Vec2,yaw=headingTo(r,q)){
  return squared(r,q)<1.44**2&&Math.cos(yaw-r.heading)<.58;
}

function pause(r:Resident,index:number){
  if(index===0){
    if(r.partner!==null)return 7.2+(r.phase+r.time*.33)%6.8;
    if(r.purpose==='shopper')return 3.3+(r.phase+r.time*.25)%4.1;
    if(r.purpose==='shore')return 2.3+(r.phase+r.time*.16)%3.7;
  }
  if(index>0&&index<r.route.length-1)return (r.phase+index)%3<.45?.84:0;
  return .7+(r.phase+r.time*.17)%2.9;
}

function arrive(r:Resident){
  if(r.detour){
    r.detour=null;
    r.retry=.28;
    if(!r.speed||r.wait>0||r.route.length===1)r.wait=Math.max(r.wait,1.35);
    return;
  }
  if(r.loop){
    r.next=(r.next+r.direction+r.route.length)%r.route.length;
    return;
  }
  r.wait=pause(r,r.next);
  if(r.route.length===1){r.wait=0;return;}
  if(r.next===0)r.direction=1;
  if(r.next===r.route.length-1)r.direction=-1;
  r.next+=r.direction;
}

/** No player simulation or rendering here. The camera is only a soft keep-
 * clear line. The hero, animals, merchants, the follower and other walkers
 * remain physical obstacles on both the direct and the passing path. */
export class StreetMotion {
  private space:StreetSpace;
  private bodies:StreetNeighbours;
  private people:Resident[];
  private harbor:StreetPlan['harbor'];
  private player:Vec2={x:0,z:0};
  private inLane=true;
  private last:Vec2|null=null;
  private ahead:Vec2|null=null;
  private eye:Vec2|null=null;
  private friends:readonly Other[]=[];
  private near:Resident[]=[];
  private touching:Resident[]=[];
  private others:Other[]=[];
  private pace=0;
  constructor(space:StreetSpace,bodies:StreetNeighbours,people:Resident[],harbor:StreetPlan['harbor']){
    this.space=space;this.bodies=bodies;this.people=people;this.harbor=harbor;
  }
  frame(p:Vec2,dt:number,others:readonly Other[],eye?:Vec2,inLane=true){
    this.inLane=inLane;this.player=p;this.friends=others;
    this.eye=inLane&&eye&&squared(eye,p)<9**2&&squared(eye,p)>.65**2?eye:null;
    this.ahead=null;this.pace=0;
    if(inLane&&this.last&&dt>0){
      const d=range(this.last,p);
      if(d>.0005&&d<dt*12){
        this.pace=d/dt;
        const k=Math.min(1.75,.46*this.pace)/d;
        this.ahead={x:p.x+(p.x-this.last.x)*k,z:p.z+(p.z-this.last.z)*k};
      }
    }
    this.last=inLane?copy(p):null;
    // Optional actors can finish loading in either order. A restored
    // traveller or animal may already occupy an otherwise valid stop.
    if(dt>0){
      if(inLane)this.separate(p,HERO_RADIUS);
      for(const other of others)if(other.kind!=='fish')this.separate(other,other.radius??.35);
    }
  }

  private separate(body:Vec2,radius:number){
    const gap=radius+PEDESTRIAN_RADIUS;
    this.bodies.collect(body,gap,this.touching);
    for(const r of this.touching){
      if(r.station||r.deck||r.detour||r.retry||r.attention)continue;
      this.proximity(r,true);
      const d=range(body,r),away=d?headingTo(body,r):r.heading;
      for(const delta of [0,.73,-.73,1.37,-1.37]){
        const offset=gap-d+.42;
        const q={x:r.x+Math.sin(away+delta)*offset,z:r.z-Math.cos(away+delta)*offset};
        if(squared(q,body)<(gap+.07)**2||!this.safeSide(r,q))continue;
        r.detour=q;break;
      }
      r.retry=.23;
    }
  }
  private proximity(r:Resident,planning:boolean){
    // A normal step covers at most .165 m. Only a new decision needs
    // the wider search for side paths and arrivals at the next stop.
    this.bodies.collect(r,planning?3.45:1.04,this.near);
    this.others.length=0;
    for(const other of this.friends){
      if(other.kind==='fish')continue;
      const span=(planning?3.08:.62)+(other.radius??.35);
      if(Math.abs(other.x-r.x)<span&&squared(r,other)<span**2)this.others.push(other);
    }
  }
  private collision(r:Resident,q:Vec2,hero=this.player){
    // A reset/restore may start in contact. Always allow separating motion.
    if((this.inLane||hero!==this.player)&&squared(q,hero)<HERO_GAP**2&&squared(q,hero)<squared(r,hero))return true;
    for(const a of this.near)if(squared(q,a)<PERSON_GAP**2&&squared(q,a)<squared(r,a))return true;
    for(const a of this.others){
      const radius=otherGap(a);
      if(squared(q,a)<radius*radius&&squared(q,a)<squared(r,a))return true;
    }
    return false;
  }
  private nearest(r:Resident,target:Vec2){
    const d=range(r,target),look=Math.min(1.47,d);
    if(d<.05)return null;
    const f={x:r.x+(target.x-r.x)*look/d,z:r.z+(target.z-r.z)*look/d};
    let blocker:Vec2|null=null,closest=Infinity,room=0;
    const check=(p:Vec2,radius:number)=>{
      const dist=squared(r,p);
      if(dist>closest||dist>(look+radius)**2)return;
      if((f.x-r.x)*(p.x-r.x)+(f.z-r.z)*(p.z-r.z)<=0)return;
      if(segmentDistance2(p,r,f)>=radius*radius)return;
      closest=dist;blocker=p;room=radius;
    };
    // The inner lane lies 97 cm from the centreline. Keep a 7 cm
    // avoidance margin without steering away from every centreline crossing.
    if(this.inLane)check(this.player,r.loop ? .86 : .98);
    for(const p of this.near)check(p,.85);
    for(const p of this.others)check(p,(p.radius??.35)+.48);
    return blocker?{at:blocker as Vec2,room}:null;
  }

  private safeSide(r:Resident,q:Vec2,narrow=false,hero=this.player){
    if(this.collision(r,q,hero))return false;
    if(r.loop){
      if(!this.space.roadClear(r,q)||!this.space.roadClear(q,r.route[r.next]))return false;
    }else if(!this.space.clear(r,q)||!this.space.clear(q,r.route[r.next]))return false;
    if((this.inLane||hero!==this.player)&&segmentDistance2(hero,r,q)<Math.min(HERO_GAP**2,squared(hero,r)))return false;
    if(!narrow&&this.ahead&&segmentDistance2(q,this.player,this.ahead)<.91**2)return false;
    if(this.eye&&segmentDistance2(q,this.player,this.eye)<.59**2)return false;
    for(const p of this.near)if(segmentDistance2(p,r,q)<PERSON_GAP**2)return false;
    for(const p of this.others)if(segmentDistance2(p,r,q)<
      Math.min(squared(p,r),otherGap(p)**2))return false;
    return true;
  }
  /** Only offer the request if a sidestep can free a continuous strip
   * past this walker. The hero may cross reserved stops, the walker may
   * not. Check companions, animals and the walker's way back as well. */
  passage(r:Resident,p:Vec2,dx:number,dz:number){
    const lateral=(r.z-p.z)*dx-(r.x-p.x)*dz;
    // Leave space for one more stride and braking past the two shoulders.
    const end={x:r.x+dz*lateral+1.4*dx,z:r.z-dx*lateral+1.4*dz};
    if(!this.space.clear(p,end,true))return null;
    this.proximity(r,true);
    for(const a of this.near)if(segmentDistance2(a,p,end)<.69**2)return null;
    for(const a of this.others)if(segmentDistance2(a,p,end)<otherGap(a)**2)return null;
    const side=lateral<0?-1:1;
    for(const rest of [.98,.83])for(const sign of [side,-side]){
      const shift=sign*rest-lateral;
      if(Math.abs(shift)>1.24)continue;
      for(const advance of [.17,.47,.02]){
        const q={x:r.x+dx*advance-dz*shift,z:r.z+dz*advance+dx*shift};
        if(this.safeSide(r,q,true,p))return {q,side:sign>0?-1 as const:1 as const};
      }
    }
    return null;
  }
  private stopBusy(target:Vec2){
    // An occupied destination needs a pause, not a passing manoeuvre.
    // This also lets someone who stepped out of a shot stay off to one
    // side until the camera actually moves away from their usual post.
    if(this.inLane&&squared(target,this.player)<.96**2)return true;
    if(this.eye&&segmentDistance2(target,this.player,this.eye)<VIEW_GAP**2)return true;
    for(const a of this.near)if(squared(target,a)<.8**2)return true;
    for(const a of this.others)if(squared(target,a)<(.44+(a.radius??.35))**2)return true;
    return false;
  }
  private giveWay(r:Resident){
    const eye=this.eye,hero=this.player,front=this.ahead;
    let axis:Vec2|null=null;
    if(front&&segmentDistance2(r,hero,front)<.93**2&&squared(r,front)<squared(r,hero)+squared(hero,front)){
      axis=front;
    }else if(eye&&(!r.loop||r.wait>0)&&segmentDistance2(r,hero,eye)<VIEW_GAP**2){
      // A moving traveller can cross the shot. A camera cut should never
      // send a single member of a travelling pair back along the highway.
      axis=eye;
    }
    if(!axis)return;
    const d=range(hero,axis);
    if(!d)return;
    const dx=(axis.x-hero.x)/d,dz=(axis.z-hero.z)/d;
    const side=(r.z-hero.z)*dx-(r.x-hero.x)*dz;
    // A walker crossing a stationary shot would otherwise keep stepping
    // away and instantly heading back to the other side of the same line.
    if(axis===eye&&r.route.length>1&&r.wait===0){
      const target=r.route[r.next],to=(target.z-hero.z)*dx-(target.x-hero.x)*dz;
      if(side*to<0){
        this.turnBack(r);
        if(r.detour)return;
      }
    }
    for(const sign of [side<0?-1:1,side<0?1:-1]){
      const offset=sign*1.13-side;
      for(const forward of [.12,.67,-.46]){
        const q={x:r.x-dz*offset+dx*forward,z:r.z+dx*offset+dz*forward};
        if(this.safeSide(r,q)){
          r.detour=q;
          // Someone just starting to yield can still choose which foot
          // leads. A person already walking or leaving a shot goes on.
          if(axis===front&&r.speed<.72)r.detour.backstep=backstep(r,q);
          r.retry=.78;
          return;
        }
      }
    }
    r.retry=.32;
  }
  private makeRoom(r:Resident,contact:StreetPass){
    // A counter or a narrow pier gives no room to sidestep. Acknowledge
    // from there, then resume work. Never displace a resident by impulse.
    if(r.station||r.deck)return false;
    if(r.detour&&this.safeSide(r,r.detour))return true;
    const {dx,dz,side}=contact;
    const lateral=(r.z-this.player.z)*dx-(r.x-this.player.x)*dz;
    // Keep the hero's path open on the side where the contact occurred.
    // Check both the short step and the return to the original waypoint.
    for(const sign of [-side,side]){
      for(const ahead of [.17,.52,.03]){
        const shift=sign*.99-lateral;
        if(Math.abs(shift)>1.16)continue;
        const target={x:r.x+dx*ahead-dz*shift,z:r.z+dz*ahead+dx*shift};
        if(!this.safeSide(r,target))continue;
        r.detour=target;
        r.retry=.58;
        return true;
      }
    }
    // Two travellers sometimes have to share an aisle narrower than two
    // arm spans. Keep the normal collision checks but, when no wide step
    // fits, allow the resident to offer just their half of the passage.
    // Even a previously clear detour may now be occupied. Try the
    // smaller intervals before deciding to wait for the reply to end.
    for(const offset of [.63,.42,.30,SHORT_STEP,.16]){
      const shift=-side*offset;
      const ahead=lateral*shift<0?STEP_AHEAD:.045;
      const q={x:r.x+dx*ahead-dz*shift,z:r.z+dz*ahead+dx*shift};
      if((lateral+shift)*shift<=0||!this.safeSide(r,q,true))continue;
      r.detour=q;
      r.retry=.58;
      return true;
    }
    return false;
  }
  private pass(r:Resident,stop:Vec2,body:Vec2,room:number){
    // Two people approaching head-on both keep to their right. For
    // off-axis obstructions continue on the side already favoured.
    const d=range(r,stop),dx=(stop.x-r.x)/d,dz=(stop.z-r.z)/d;
    const side=(body.z-r.z)*dx-(body.x-r.x)*dz;
    const along=(body.x-r.x)*dx+(body.z-r.z)*dz;
    const pick=side>.16?-1:1;
    for(const dir of [pick,-pick]){
      const lateral=side+dir*(room+.28);
      for(const step of [.34,.76,.04]){
        const advance=Math.min(d,Math.max(.02,along*step));
        const q={x:r.x+dx*advance-dz*lateral,z:r.z+dz*advance+dx*lateral};
        if(this.safeSide(r,q)){r.detour=q;return;}
      }
    }
  }
  // A side path can leave the old stop hidden behind a corner. Return
  // via a short, inspected link onto the original route in that case.
  private rejoin(r:Resident,previous:Vec2){
    const next=r.route[r.next],x=previous.x-next.x,z=previous.z-next.z;
    const d=Math.hypot(x,z);
    if(d<.01)return null;
    const along=((r.x-next.x)*x+(r.z-next.z)*z)/d;
    this.proximity(r,true);
    for(const offset of [.76,1.32,.24,-.34]){
      const t=clamp((along+offset)/d,0,1);
      const q={x:next.x+x*t,z:next.z+z*t},d2=squared(r,q);
      if(d2<.21**2||d2>2.52**2)continue;
      if(this.safeSide(r,q)&&this.space.clear(q,previous))return q;
    }
    return null;
  }
  private turnBack(r:Resident){
    if(r.loop){
      // Turning a single member of a travelling pair back onto the previous
      // leg would split the party. Yield, check the shoulder and retry.
      if(r.detour&&this.space.roadClear(r,r.route[r.next]))r.detour=null;
      r.stuck=0;r.wait=.17+r.phase*.062;r.retry=.21;
      return;
    }
    const idx=r.next-r.direction;
    const previous=r.route[idx],direct=previous&&(r.deck||this.space.clear(r,previous));
    const link=previous&&!direct?this.rejoin(r,previous):null;
    if(direct||link){
      r.next=idx;r.direction=-r.direction;
      r.detour=link;
    }else if(r.detour&&this.space.clear(r,r.route[r.next])){
      // When the detour itself gets blocked, cutting back towards either
      // endpoint could clip a corner. Resume only on a tested segment.
      r.detour=null;
    }
    // When two walkers have sidestepped into contact, the return leg
    // can be as blocked as the outward one. Make shoulder room first.
    if(!r.deck&&!r.detour){
      this.proximity(r,true);
      const target=r.route[r.next];
      for(const p of this.near){
        if(squared(p,r)>.88**2||segmentDistance2(p,r,target)>=PERSON_GAP**2)continue;
        const away=headingTo(p,r);
        for(const delta of [0,.76,-.76,1.26,-1.26]){
          const q={x:r.x+Math.sin(away+delta)*.58,z:r.z-Math.cos(away+delta)*.58};
          if(this.safeSide(r,q)){r.detour=q;break;}
        }
        if(r.detour)break;
      }
    }
    r.stuck=0;r.wait=.26+r.phase*.086;r.retry=.57;
  }
  update(r:Resident,dt:number,d2:number){
    // Keep the same activation range and detail from above. Only the
    // close interactions, line of sight and avoidance use body height.
    if(!this.inLane&&d2<10**2)d2=10**2;
    r.time+=dt;r.wait=Math.max(0,r.wait-dt);
    r.attention=Math.max(0,r.attention-dt);r.retry=Math.max(0,r.retry-dt);
    const focused=r.attention>0&&d2<4.5**2;
    const anchor=squared(r,r.route[0])<.22**2;
    const guest=r.partner!==null?this.people[r.partner]:null;
    const talking=!!(guest&&anchor&&squared(guest,guest.route[0])<.25**2&&guest.attention<=0&&!guest.reaction);
    const notice=!focused?r.reaction:undefined;
    const exchange=d2<3.6**2?notice:undefined;
    if(r.passing){
      r.passing.elapsed+=dt;
      // Speaking again must not strand the resident halfway through an
      // agreed sidestep. Keep their safe detour as the greeting begins.
      const asked=r.passing.requested;
      if(d2>(asked?3.6:1.02)**2||r.passing.elapsed>(asked?BRUSH_END:BRUSH_YIELD))r.passing=undefined;
    }
    // The actor can finish a reply while walking back to their errand.
    const reaction=exchange&&(exchange.requested||exchange.elapsed<BRUSH_YIELD)?exchange:r.passing;
    const walker=r.route.length>1||squared(r,r.route[0])>1e-8;
    let yielding=false;
    if(reaction){
      this.proximity(r,reaction.motion==='pending');
      if(reaction.motion==='pending')reaction.motion=this.makeRoom(r,reaction)?'step':'wait';
      // At the end of a narrow sidestep the two shoulders can still be
      // touching. If the next leg separates them, finish the exchange on
      // the walk rather than turning back across the hero's camera.
      const mayLeave=!reaction.requested&&(!r.wait||!r.loop&&r.partner===null);
      if(reaction.motion==='step'&&!r.detour&&mayLeave&&r.route.length>1&&d2<.87**2){
        const x=this.player.x-r.x,z=this.player.z-r.z,target=r.route[r.next];
        if(x*(target.x-r.x)+z*(target.z-r.z)<-.02){
          // A shopper can cut a stop short. Never split a travelling party.
          r.wait=0;
          reaction.motion='resume';
        }
      }
      yielding=reaction.motion==='wait'||reaction.motion==='step'&&!r.detour;
    }else if(!r.station&&!focused&&(r.detour||walker&&!r.wait||d2<9**2)){
      // Waiting at a distant occupied stop could freeze an entire short
      // errand. Approach first and queue only in the final metre. Someone
      // who made way for the camera should still stay beside their post.
      // A waypoint on a through road is not a destination. If the hero is
      // standing on it, aim at the next visible leg and let normal steering
      // walk around the hero. Never cut across a blocked corner.
      if(r.loop&&!r.detour&&d2<3**2&&squared(this.player,r.route[r.next])<.96**2){
        const next=(r.next+r.direction+r.route.length)%r.route.length;
        if(this.space.roadClear(r,r.route[next]))r.next=next;
      }
      const arriving=squared(r,r.route[r.next])<(r.route.length===1?2.55:1.09)**2;
      const viewRisk=!r.loop&&this.eye&&r.speed>0&&d2<9**2&&segmentDistance2(r,this.player,this.eye)<VIEW_GAP**2;
      const plan=!r.retry||!!viewRisk;
      this.proximity(r,!r.detour&&(plan||arriving));
      if(!r.deck&&!r.detour&&plan&&d2<9**2)this.giveWay(r);
      if(!r.detour&&walker&&!r.wait){
        const target=r.route[r.next];
        if(arriving&&!r.loop&&this.stopBusy(target)){
          yielding=true;
          if(r.route.length>1){
            r.stuck+=dt;
            if(r.stuck>1.1+r.phase*.16)this.turnBack(r);
          }
        }else if((!arriving||r.loop)&&!r.deck&&!r.retry){
          const other=this.nearest(r,target);
          if(other&&(r.loop||squared(other.at,target)>=.8**2))this.pass(r,target,other.at,other.room);
          // Stagger decisions by distance. Motion and collision detection
          // still run every step, including at the far limit of Ultra.
          r.retry=(d2<18**2?.21:d2<43**2?.33:.49)+(r.id%6)*.013;
        }
      }
    }
    const walking=(!focused||!!r.passing)&&!yielding&&!r.station&&!!(r.detour||walker&&!r.wait);
    const target=r.detour??r.route[r.next];
    let face=(focused||exchange)&&!walking?this.player:walking||yielding?target:talking?guest:anchor?r.watch:null;
    if(!face&&r.wait>0&&r.route.length>2&&r.wait<.48)face=target;
    let yaw=face?headingTo(r,face):r.heading;
    // The same choice is available after a brush or a requested passage.
    if(walking&&r.detour&&reaction?.motion==='step')r.detour.backstep??=backstep(r,target,yaw);
    const retreat=walking&&r.detour?.backstep;
    if(retreat)yaw+=Math.PI;
    // At rest, give the neck and shoulders the first part of the turn.
    if(!walking&&exchange)yaw-=clamp(angle(yaw-r.heading),-.64,.64);
    const prevYaw=r.heading;
    const turn=dt*(notice&&!walking?1.72:3.86);
    r.heading+=clamp(angle(yaw-r.heading),-turn,turn);
    const bearing=d2<3.6**2?angle(headingTo(r,this.player)-r.heading):Math.PI;
    let look=0;
    if(exchange)look=Math.abs(bearing)>2.68&&Math.abs(r.look)>.18?
      Math.sign(r.look)*1.06:clamp(bearing,-1.06,1.06);
    else if(notice?.spoken)look=0;
    else if(focused||Math.abs(bearing)<1.26&&!talking)look=clamp(bearing,-.76,.76);
    else if(r.wait>0||r.station)look=.23*Math.sin(r.phase+r.time*.79);
    // A glance trails the passer-by briefly. Do not follow them with the
    // body or prolong a stop just because the reply is still playing.
    const ease=notice?.spoken&&!exchange&&notice.elapsed<BRUSH_YIELD?1.35:6;
    // Crossing behind a walker can flip the desired glance between
    // both limits in one frame. Bound the combined turn in world space,
    // including the first frame after the exchange fades.
    const track=(look-r.look)*(1-Math.exp(-dt*ease));
    const swivel=r.heading-prevYaw,limit=dt*4.15;
    r.look+=clamp(track,-limit-swivel,limit-swivel);

    if(walking){
      const d=range(r,target);
      let pace=r.pace;
      if(reaction?.requested)pace=1.26;
      else if(retreat)pace=d<.27?.79:1.26;
      else if(r.detour&&this.pace>1&&d2<1.9**2)pace=1.57;
      const desired=(r.loop&&!r.detour?pace:Math.min(pace,Math.sqrt(5.6*d)))*Math.max(0,Math.cos(yaw-r.heading));
      r.speed+=clamp(desired-r.speed,-dt*6,dt*3.55);
      const distance=Math.min(d,r.speed*dt);
      if(d<.0001){r.speed=0;arrive(r);}
      else if(distance>.00001){
        const q=distance===d?target:{x:r.x+(target.x-r.x)*distance/d,z:r.z+(target.z-r.z)*distance/d};
        if(this.collision(r,q)){
          r.speed=0;r.stuck+=dt;
          if(r.stuck>.67+(r.phase%1.12))this.turnBack(r);
        }else{
          this.bodies.move(r,q);r.stuck=0;
          r.stride+=(retreat?-distance:distance)*(Math.PI*2)/(1.03*r.height/1.73);
          r.y=r.deck?this.harbor!.deckHeight(r.x,r.z)!:this.space.height(r);
          if(distance===d)arrive(r);
        }
      }
    }else r.speed=0;
    if(focused)r.gesture='greet';
    else if(exchange||notice?.spoken)r.gesture='pardon';
    else if(r.station)r.gesture=(r.time+r.phase)%6<3.8?'work':'serve';
    else if(talking&&!walking){
      const phase=r.phase+guest!.phase;
      const turn=Math.floor((r.time+guest!.time)*(.23+phase*.014)+phase);
      const speaker=turn%5!==4&&turn%2===Number(r.id>guest!.id);
      r.gesture=speaker?(r.model<4?'greet':'serve'):'idle';
    }else if(!walking&&r.purpose==='shore'&&(r.time+r.phase)%6<2.3)r.gesture='work';
    else if(!walking&&anchor&&r.purpose==='shopper'&&(r.time+r.phase)%5<1.5)r.gesture='serve';
    else r.gesture='idle';
  }
}
