import {contact,BODY_RADIUS} from '../village-physics.ts';
import type {Vec2} from '../missions.ts';
import {anchored,yaw,type Point,type Prop,type PropPool} from './props.ts';
import {GOODS} from './materials.ts';

type Sway={x:number;z:number;vx:number;vz:number};
type Nudge={prop:Prop;speed:number;direction:Vec2;mass:number};
const clamp=(v:number,r:number)=>Math.max(-r,Math.min(r,v));

/** Resolve only compressing contact. Travelling parallel to a stall or
 * walking out of an overlap must not impart energy. */
export class FootContact {
  private props:PropPool;
  private cooldown=new Map<Prop,number>();
  private spring=new Map<Prop,Sway>();
  private last:Nudge|null=null;
  hits=0;
  onContact?:(hit:Nudge)=>void;
  constructor(pool:PropPool){this.props=pool;}
  touch(at:Vec2,y:number,vx:number,vz:number){
    const speed=Math.hypot(vx,vz);
    if(speed<.22)return;
    for(const p of this.props.current.values()){
      if(this.cooldown.has(p)||!p.body!.isEnabled()||p.kind==='stone'&&speed<2.8)continue;
      const h=p.half,q=p.position;
      const dx=q.x-at.x,dz=q.z-at.z,r=BODY_RADIUS+.068;
      if(Math.abs(dx)>h.x+h.z+r||Math.abs(dz)>h.x+h.z+r||
        (p.box?.bottom??q.y-h.y)>y+.68||(p.box?.top??q.y+h.y)<y+.012)continue;
      let nx=dx,nz=dz;
      if(p.box){
        const n=contact(at.x,at.z,p.box,r);
        if(!n)continue;
        nx=-n.x;nz=-n.z;
      }else if(dx*dx+dz*dz>(r+h.x)**2)continue;
      const d=Math.hypot(nx,nz);
      if(d<1e-5)continue;
      nx/=d;nz/=d;
      const approach=nx*vx+nz*vz;
      if(approach<.18||approach/speed<.2)continue;
      const amount=Math.min(5.6,approach),u=nx*.72+.28*vx/speed,v=nz*.72+.28*vz/speed;
      const hit={prop:p,speed:amount,mass:GOODS[p.kind].mass,direction:{x:u,z:v}};
      this.last=hit;this.hits++;
      this.cooldown.set(p,anchored(p)?.44:.18);
      if(anchored(p)){
        let s=this.spring.get(p);
        if(!s)this.spring.set(p,s={x:0,z:0,vx:0,vz:0});
        const strength=amount*GOODS[p.kind].push;
        s.vx+=u*strength;s.vz+=v*strength;
      }else{
        const body=p.body!,velocity=body.linvel();
        const delta=amount*GOODS[p.kind].push-Math.max(0,velocity.x*nx+velocity.z*nz);
        if(delta<=0)continue;
        this.props.activate(p);
        const impulse=delta*body.mass();
        const offset=p.kind==='bench'?.57:.35;
        const point:Point={x:q.x+clamp(-dx*.63,h.x*offset),y:q.y+h.y*(p.kind==='bench'?.04+.156*amount:.3+.108*amount),
          z:q.z+clamp(-dz*.63,h.z*offset)};
        body.applyImpulseAtPoint({x:u*impulse,y:impulse*.052,z:v*impulse},point,true);
      }
      this.onContact?.(hit);
    }
  }

  step(dt:number){
    for(const [p,left] of this.cooldown){
      if(left<=dt)this.cooldown.delete(p);else this.cooldown.set(p,left-dt);
    }
    for(const [p,s] of this.spring){
      const k=p.kind==='stall'?330:238;
      s.vx-=(k*s.x+11*s.vx)*dt;s.vz-=(k*s.z+11*s.vz)*dt;
      s.x=clamp(s.x+s.vx*dt,.085);s.z=clamp(s.z+s.vz*dt,.085);
      const angle=Math.hypot(s.x,s.z);
      const end=angle<.00018&&Math.hypot(s.vx,s.vz)<.003;
      const a=end?0:angle,r=a?Math.sin(a/2)/a:0,w=Math.cos(a/2);
      // Swing around the footprint. Compose the world tilt with local yaw.
      const tilt=yaw(p.angle??0),x=r*s.z,z=-r*s.x;
      p.rotation={x:x*tilt.w-z*tilt.y,y:w*tilt.y,z:z*tilt.w+x*tilt.y,w:w*tilt.w};
      const h=p.half.y;
      p.position={x:p.center.x-2*h*z*w,z:p.center.z+2*h*x*w,y:p.center.y+h*(Math.cos(a)-1)};
      p.paint?.(p);
      if(end)this.spring.delete(p);
    }
  }
  diagnostics(){
    return {hits:this.hits,last:this.last?.prop.id,speed:this.last?.speed,rocking:this.spring.size};
  }
}
