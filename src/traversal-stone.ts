import type {Vec2} from './missions.ts';
import {runningVault} from './traversal-vault.ts';
import {MOTION,type Drive,type Grip} from './traversal.ts';
import type {Obstacle} from './world-layout.ts';
import {localPoint} from './dwelling-plan.ts';
import {BODY_HEIGHT,BODY_RADIUS,type VillagePhysics} from './village-physics.ts';

type StoneGrip=Grip&{stone:number};
type Busy=(x:number,z:number)=>boolean;
const FACING=Math.cos(24*Math.PI/180);
const REACH=.615,MIN_RISE=.60,MAX_RISE=1.60;

/** Use only the authored stone tops in settlementDetails. A square collision
 * shape alone says nothing about load-bearing ability (jars, crates, stalls). */
export function stoneAccess(physics:VillagePhysics,stones:readonly Obstacle[],busy:Busy){
  const ledges=stones.filter((b):b is Required<Obstacle>=>b.hx>=.40&&b.hz>=.195&&b.top!==undefined&&b.bottom!==undefined&&
    Number.isFinite(b.x+b.z+b.hx+b.hz+b.rot+b.top+b.bottom)&&b.top>b.bottom);
  function ledge(p:Vec2,y:number,heading:number,drive:Drive,speed:number):StoneGrip|null {
    if(y<0||drive.run||drive.loaded||drive.walkSpeed!=null||speed>1.28||
      !Number.isFinite(p.x+p.z+y+heading+speed+drive.x+drive.z))return null;
    for(const b of ledges){
      const radius=b.hx+b.hz+REACH;
      if(Math.abs(p.x-b.x)>radius||Math.abs(p.z-b.z)>radius)continue;
      const top=b.top,rise=top-y;
      if(rise<MIN_RISE||rise>MAX_RISE||b.bottom>y+.24)continue;
      const local=localPoint(b,p.x,p.z);
      const gap=Math.abs(local.z)-b.hz;
      // Two hands 51 cm apart, with room for the palms and the nearer elbow.
      if(gap<BODY_RADIUS-.001||gap>REACH||Math.abs(local.x)>b.hx-.395)continue;
      const sign=local.z>0?-1:1,dx=sign*Math.sin(b.rot),dz=sign*Math.cos(b.rot);
      const face=Math.atan2(dx,-dz),amount=Math.hypot(drive.x,drive.z);
      if(Math.cos(face-heading)<FACING||amount>.08&&drive.x*dx+drive.z*dz<amount*.79)continue;
      const step=(d:number)=>({x:p.x+dx*d,z:p.z+dz*d});
      const edge=step(gap);
      // Vertical projection of the hero's planted soles spans 19.7 cm ahead
      // and 13.4 cm behind the root. Bias the root towards the near lip.
      const inside=Math.min(.46,b.hz-.03);
      const point=step(gap+inside);
      if(Math.abs(physics.supportAt(p.x,p.z,y,false)-y)>.028||physics.at(p.x,p.z)||
        physics.blocked(p.x,p.z,BODY_RADIUS-.002)||busy(p.x,p.z))continue;
      const advance=gap-BODY_RADIUS-.004;
      if(advance>0){
        const wall=step(advance);
        const foot=physics.moveBody(p,dx*advance,dz*advance,y,true,busy);
        if(Math.hypot(foot.x-wall.x,foot.z-wall.z)>.001)continue;
      }
      if(physics.at(point.x,point.z)||Math.abs(physics.supportAt(point.x,point.z,top,false)-top)>.001)continue;
      // Sweep the full upright capsule across the crest, including the
      // hidden manual-only colliders. The source block is below the soles.
      const hit=physics.moveBody(p,point.x-p.x,point.z-p.z,top,false,busy);
      if(Math.hypot(hit.x-point.x,hit.z-point.z)>.0001)continue;
      let clear=true;
      for(const d of [0,gap*.5,gap,gap+inside]){
        const q=step(d);
        if(physics.ceilingAt(q.x,q.z,top)<top+BODY_HEIGHT+.085||
          physics.ray({...q,y:top+.332},{...q,y:top+BODY_HEIGHT-.24},.326)<1){clear=false;break;}
      }
      if(!clear)continue;
      // A narrow wall is only useful if the far side has a real dry exit.
      if(b.hz<.36){
        const back=step(gap+2*b.hz+BODY_RADIUS+.15),floor=physics.heightAt(back.x,back.z);
        if(floor<0||top-floor>MAX_RISE||floor>top||physics.at(back.x,back.z)||
          physics.blocked(back.x,back.z)||physics.supportAt(back.x,back.z,top,false)>floor+.04||
          physics.ceilingAt(back.x,back.z,floor)<floor+BODY_HEIGHT||
          busy(back.x,back.z))continue;
      }
      return {edge,point,heading:face,top,floor:top,stone:rise};
    }
    return null;
  }
  return {ledge,vault:runningVault(physics,ledges,busy,MOTION)};
}
