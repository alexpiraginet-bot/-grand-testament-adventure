import type {CineShot,ShotWorld,Subject,V3} from './cinematic.ts';
import type {Vec2} from './missions.ts';

function lineOfSight(eye:V3,p:Subject,world:ShotWorld){
  const dx=p.x-eye.x,dz=p.z-eye.z,dy=Math.max(0,p.ground)+1.5-eye.y;
  const steps=Math.ceil(Math.hypot(dx,dz)/.22);
  for(let i=0;i<steps;i++){
    const t=i/steps,x=eye.x+dx*t,y=eye.y+dy*t,z=eye.z+dz*t;
    if(world.solid(x,y,z)||world.heightAt(x,z)+.2>y)return false;
  }
  return true;
}

/** Three people do not necessarily line up. Choose an eye once, on the
 * existing camera orbit, considering silhouette separation, facing and the
 * boat in the background. Keep the standard central aim and exit controls. */
export function companionShot(people:readonly Subject[],hfov:number,aspect:number,
  world:ShotWorld,from:Vec2,boat?:Vec2):CineShot|null{
  if(people.length!==3||!Number.isFinite(hfov)||!(aspect>0)||hfov<=0||hfov>=Math.PI)return null;
  const [hero,a,b]=people;
  const look={x:(hero.x+a.x+b.x)/3,z:(hero.z+a.z+b.z)/3,
    y:1.45+people.reduce((sum,p)=>sum+Math.max(0,p.ground),0)/3};
  const lens=Math.tan(hfov*.5),height=lens/aspect,anchor=Math.atan2(from.z-look.z,from.x-look.x);
  const targets=[{x:(a.x+b.x)*.5,z:(a.z+b.z)*.5},hero,hero];
  const ranked:{shot:CineShot;score:number}[]=[];
  for(let i=0;i<36;i++){
    const angle=anchor+Math.PI*i/18,c=Math.cos(angle),s=Math.sin(angle);
    const projected=(p:Vec2)=>({x:(p.x-look.x)*s-(p.z-look.z)*c,z:(p.x-look.x)*c+(p.z-look.z)*s});
    const subjects=people.map(projected);
    // Reserve the horizontal margins for shoulders, and headroom above the bars.
    const d=Math.max(3.75,...subjects.map(p=>p.z+Math.max((Math.abs(p.x)+.36)/(.84*lens),1.34/(.81*height))));
    if(d>46)continue;
    const ex=look.x+d*c,ez=look.z+d*s;
    const eye={x:ex,z:ez,y:Math.max(0,world.heightAt(ex,ez))+1.68};
    const normalized=(p:Vec2)=>p.x/(lens*(d-p.z));
    const xs=subjects.map(normalized).sort((a,b)=>a-b);
    const separation=Math.min(xs[1]-xs[0],xs[2]-xs[1]);
    if(separation<.15)continue;
    const width=xs[2]-xs[0];
    let score=2.4*Math.min(.58,separation)+.52*width-.078*d+.28*Math.cos(angle-anchor);
    for(let j=0;j<3;j++){
      const p=people[j],dx=targets[j].x-p.x,dz=targets[j].z-p.z;
      const facing=((ex-p.x)*dx+(ez-p.z)*dz)/(Math.hypot(dx,dz)*Math.hypot(ex-p.x,ez-p.z)||1);
      if(facing<-.22)score-=(-.22-facing)*(j===0?2.1:1.35);
    }
    if(boat){
      const ship=projected(boat);
      score+=ship.z<-.5 ? 1.15*Math.max(-1,1-Math.abs(normalized(ship))):-.8;
    }
    ranked.push({shot:{eye,look},score});
  }
  ranked.sort((a,b)=>b.score-a.score);
  for(const {shot} of ranked)if(people.every(p=>lineOfSight(shot.eye,p,world)))return shot;
  return null;
}
