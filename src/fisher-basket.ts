import * as THREE from 'three/webgpu';
import {VISIT_BOAT,VISIT_RAIL} from './visit-boat.ts';
import {REGIONAL_BOATS,vesselScale} from './regional-boat.ts';
import {BOAT_METRES,SKIFF} from './harbor-fleet.ts';
import {PILOT_BOATS,type PoseReader} from './free-boat-water.ts';
import {FISHER_BOATS} from './fisher-loan.ts';
import {Surface,tau,type HarborMaterials} from './harbor-mesh.ts';
import {creel} from './harbor-pier.ts';
import type {WaveSample} from './lake-surface.ts';
import type {Vec2} from './missions.ts';

// A loose end of a submerged net south of the fishing crew. The entire
// 11 m leash clears both DEMs, the piers and every unsteered drift cycle.
export const BASKET_MOORING={x:-16,z:385} as const;
export const BASKET_HANDLE={x:0,y:.525,z:-.113} as const;
const anchor=BASKET_MOORING,reach=11,pad=.455;
const east=(t:number)=>anchor.x+1.28*Math.sin(.233*t)+.24*Math.sin(.495*t);
const south=(t:number)=>anchor.z+.68*Math.cos(.279*t)+.27*Math.sin(.172*t);
const clamp=(v:number,limit:number)=>Math.min(limit,Math.max(-limit,v));

// The gunwale profile (1-t²)^.66 is inside this circumscribed ellipse.
// Inflate tangent planes by the cork radius, not the two semi-axes. That
// keeps the rounded ends of the boat clear under oblique contact.
const axes=Array.from({length:17},(_,i)=>{
  const x=Math.cos(i*tau/64),z=Math.sin(i*tau/64);
  const support=(sign:number)=>Math.max(...VISIT_RAIL.map(([u,v])=>sign*u*x+v*z));
  return {x,z,aft:support(-1),bow:support(1),r:Math.hypot((BOAT_METRES.length*.5+.082)*x,(BOAT_METRES.beam*.5+.075)*z)};
});
function collider(id:number){
  return {id,scale:vesselScale(id),seen:false,x:0,z:0,yaw:0,dx:0,dz:0,da:0,
    c:1,s:0,ax:0,az:0,vx:0,vz:0,turn:0,side:0,tip:0,nx:0,nz:0,gap:0,bearing:0};
}
type Vessel=ReturnType<typeof collider>;
/** Only the pilotable boats can leave their original lanes. The
 * ordinary drift is analytic so a far-away basket needs no integration. */
export class FisherBasketDrift {
  readonly point:Vec2={...anchor};
  private vessels=[SKIFF,...PILOT_BOATS,...REGIONAL_BOATS,...FISHER_BOATS,VISIT_BOAT].map(collider);
  private nearby:Vessel[]=[];
  private vx=0;
  private vz=0;
  private nx=0;
  private nz=0;
  private ready=false;
  torque=0;
  reset(){
    if(!this.ready)return;
    this.ready=false;
    this.vx=this.vz=this.torque=0;
    for(const b of this.vessels){b.seen=false;b.tip=b.side=0;}
  }
  /** Positive distance means open water. Normals point away from the hull. */
  private gap(b:Vessel,x:number,z:number){
    const dx=x-b.ax,dz=z-b.az;
    if(Math.abs(dx)>7||Math.abs(dz)>7)return Infinity;
    const u=dx*b.c-dz*b.s,v=dx*b.s+dz*b.c,a=Math.abs(u),w=Math.abs(v);
    let d=-Infinity,nx=0,nz=0;
    for(const n of axes){
      const k=a*n.x+w*n.z-b.scale*(b.id===VISIT_BOAT?u<0?n.aft:n.bow:n.r)-pad;
      if(k>1.75)return k;
      if(k>d){d=k;nx=n.x;nz=n.z;}
    }
    if(u<0)nx*=-1;
    if(v<0)nz*=-1;
    this.nx=nx*b.c+nz*b.s;this.nz=nz*b.c-nx*b.s;
    return d;
  }
  private wake(b:Vessel,dt:number){
    const {x,z}=this.point;
    const gap=b.gap=this.gap(b,x,z);
    if(gap>=1.75){b.tip=b.side=0;return;}
    const dx=x-b.ax,dz=z-b.az;
    const vx=b.vx+dz*b.turn,vz=b.vz-dx*b.turn;
    b.nx=this.nx;b.nz=this.nz;
    const closing=b.bearing=Math.max(0,vx*this.nx+vz*this.nz);
    if(closing<.005)return;
    // Bow pressure divides the flow before impact. Keep the same side of
    // the stem until the boat passes, including an exactly head-on hit.
    const across=dx*b.s+dz*b.c,along=dx*b.c-dz*b.s;
    if(!b.side||Math.abs(across)>.18)b.side=across<0?-1:1;
    const force=Math.min(11,closing)*(1-Math.max(0,gap)/1.75)**2*dt;
    const shed=b.side*clamp(Math.max(0,Math.abs(along)-1.4)*.65,1)*2.92;
    this.vx+=force*(this.nx*1.4+shed*b.s);
    this.vz+=force*(this.nz*1.4+shed*b.c);
    this.torque=clamp(this.torque+force*b.side*.8,.58);
    // If a hull bears down sideways, the slack line tightens and draws
    // the floats along the planking toward the nearest open end.
    const r=Math.hypot(x-anchor.x,z-anchor.z);
    if(r>1.65&&gap<.85&&Math.abs(vx*b.s+vz*b.c)>.45*Math.abs(vx*b.c-vz*b.s)){
      if(!b.tip||Math.abs(along)>.29)b.tip=along<0?-1:1;
      const tx=-this.nz,tz=this.nx;
      const sign=b.tip*(tx*b.c-tz*b.s<0?-1:1);
      const k=clamp((r-1.65)/1.4,1)*Math.min(1,dt*12)*(1-Math.max(0,gap)/.85);
      const slip=(vx-this.vx)*tx+(vz-this.vz)*tz+sign*(1.5+Math.min(9,closing*1.45));
      this.vx+=tx*slip*k;this.vz+=tz*slip*k;
    }
  }
  // Opposing sides squeeze water out of the wedge before the gunwales
  // close. Let the cork follow that current, even between moored craft.
  private squeeze(dt:number){
    for(let i=0;i<this.nearby.length;i++){
      const a=this.nearby[i];
      if(a.gap>=1.6)continue;
      for(let j=0;j<i;j++){
        const b=this.nearby[j],d=a.gap+b.gap;
        if(d>=2.7||b.gap>=1.6||a.nx*b.nx+a.nz*b.nz>.7)continue;
        const ax=a.nx+b.nx,az=a.nz+b.nz,r=Math.hypot(ax,az);
        if(r<.02)continue;
        const nx=ax/r,nz=az/r;
        const flow=Math.min(6,1.95+1.52*(a.bearing+b.bearing));
        const gain=Math.min(1,dt*12)*(1-Math.max(0,d)/2.7);
        this.vx+=(nx*flow-this.vx)*gain;this.vz+=(nz*flow-this.vz)*gain;
      }
    }
    // Three nearby hulls can close both ends of one gap. Probe the
    // upcoming third of a second for the opening before it disappears.
    let count=0,speed=0;
    for(const b of this.nearby)if(b.gap<1.55){count++;speed=Math.max(speed,b.bearing);}
    if(count<3||speed<.08)return;
    const {x,z}=this.point,rate=Math.min(6.2,2.25+speed);
    let best=-Infinity,ax=0,az=0;
    for(let i=0;i<16;i++){
      const vx=rate*Math.cos(tau*i/16),vz=rate*Math.sin(tau*i/16);
      let near=1,far=1;
      for(const b of this.nearby){
        const dx=vx-b.vx-(z-b.az)*b.turn,dz=vz-b.vz+(x-b.ax)*b.turn;
        near=Math.min(near,this.gap(b,x+dx*.14,z+dz*.14));
        far=Math.min(far,this.gap(b,x+dx*.36,z+dz*.36));
      }
      const score=near+far+.005*(vx*this.vx+vz*this.vz);
      if(score>best){best=score;ax=vx;az=vz;}
    }
    const gain=Math.min(1,dt*18);
    this.vx+=(ax-this.vx)*gain;this.vz+=(az-this.vz)*gain;
  }
  private solve(){
    const p=this.point;
    for(let i=0;i<7;i++){
      let changed=false;
      const dx=p.x-anchor.x,dz=p.z-anchor.z,r=Math.hypot(dx,dz);
      if(r>reach){
        p.x=anchor.x+dx*reach/r;p.z=anchor.z+dz*reach/r;
        changed=true;
      }
      for(const b of this.nearby){
        const gap=this.gap(b,p.x,p.z);
        if(gap>=0)continue;
        p.x-=this.nx*(gap-.0001);p.z-=this.nz*(gap-.0001);
        const impulse=Math.max(0,(b.vx-this.vx)*this.nx+(b.vz-this.vz)*this.nz);
        this.vx+=this.nx*impulse;this.vz+=this.nz*impulse;changed=true;
      }
      if(!changed)return;
    }
    // A freshly activated encounter can find two boats already moored
    // over the net. Search outward from the squeeze, never past the line.
    for(let i=1;i<=60;i++)for(let j=0;j<32;j++){
      const x=p.x+.18*i*Math.cos(tau*j/32),z=p.z+.18*i*Math.sin(tau*j/32);
      if((x-anchor.x)**2+(z-anchor.z)**2>reach*reach)continue;
      let clear=true;
      for(const b of this.nearby)if(this.gap(b,x,z)<0){clear=false;break;}
      if(clear){p.x=x;p.z=z;this.vx=this.vz=0;return;}
    }
  }
  step(t:number,delta:number,read?:PoseReader){
    const p=this.point;
    if(!Number.isFinite(t+delta)||delta<0||(this.ready&&delta===0))return p;
    const dt=Math.min(.5,delta);
    if(!this.ready){p.x=east(t-dt);p.z=south(t-dt);}
    let steps=Math.max(1,Math.ceil(dt*60));
    this.nearby.length=0;
    for(const b of this.vessels){
      const q=read?.(b.id);
      if(!q||!Number.isFinite(q.x+q.z+q.yaw)||Math.hypot(q.x-anchor.x,q.z-anchor.z)>22){
        b.seen=false;b.tip=b.side=0;continue;
      }
      const travel=Math.hypot(b.x-q.x,b.z-q.z);
      if(!b.seen||travel>dt*32+.2||!dt){
        b.x=q.x;b.z=q.z;b.yaw=q.yaw;b.tip=b.side=0;
      }
      b.seen=true;
      b.dx=q.x-b.x;b.dz=q.z-b.z;
      b.da=Math.atan2(Math.sin(q.yaw-b.yaw),Math.cos(q.yaw-b.yaw));
      const rate=1/Math.max(dt,.0001);
      b.vx=clamp(b.dx*rate,24);b.vz=clamp(b.dz*rate,24);b.turn=clamp(b.da*rate,3);
      steps=Math.max(steps,Math.ceil((Math.hypot(b.dx,b.dz)+4.6*Math.abs(b.da))/.12));
      this.nearby.push(b);
    }
    this.ready=true;
    const step=dt/steps;
    let x=east(t-dt),z=south(t-dt);
    if(!this.nearby.length&&Math.abs(p.x-x)+Math.abs(p.z-z)+Math.abs(this.vx)+Math.abs(this.vz)+Math.abs(this.torque)<1e-5){
      p.x=east(t);p.z=south(t);this.vx=this.vz=this.torque=0;return p;
    }
    for(let i=1;i<=steps;i++){
      for(const b of this.nearby){
        const u=i/steps,a=b.yaw+b.da*u;
        b.ax=b.x+b.dx*u;b.az=b.z+b.dz*u;b.c=Math.cos(a);b.s=Math.sin(a);
        this.wake(b,step);
      }
      if(this.nearby.length>1)this.squeeze(step);
      // Drag absorbs the wake. The net takes up slack progressively.
      const dx=p.x-x,dz=p.z-z,r=Math.hypot(dx,dz);
      const spring=(1.1+Math.max(0,r-2.6)*.42)*step,damp=Math.exp(-1.95*step);
      this.vx=(this.vx-dx*spring)*damp;this.vz=(this.vz-dz*spring)*damp;
      this.torque*=Math.exp(-1.52*step);
      const time=t-dt+i*step;
      x=east(time);z=south(time);
      p.x=x+dx+this.vx*step;p.z=z+dz+this.vz*step;
      this.solve();
    }
    for(const b of this.nearby){b.x+=b.dx;b.z+=b.dz;b.yaw+=b.da;}
    return p;
  }
}

/** The same woven creel as the landing. Two bark floats and their lashings
 * carry the lower hoop. A strip of madder-red cloth marks the handle. */
export function fisherBasketMesh(mats:HarborMaterials,near:boolean){
  const reeds=new Surface(),r=.266,y=-.068,rim=y+1.47*r;
  creel(reeds,reeds,0,y,0,r,near);
  if(!near)reeds.tint(0xffe2a7,2.5).pipe(k=>
    [r*.985*Math.cos(k*Math.PI),rim+r*.76*Math.sin(k*Math.PI),-.113*Math.sin(k*Math.PI)],8,.018,.018,4);
  for(const side of [-1,1]){
    const z=side*.255;
    reeds.tint(0xffc17d,2.53).beam([-.226,.018,z],[.226,.018,z],.067,.076,near?9:6);
    for(const end of [-1,1]){
      const x=end*.142;
      reeds.tint(0xfbe2ad,2.93).pipe(u=>
        [x+.011*Math.cos(tau*u),.018+.077*Math.sin(tau*u),z+.079*Math.cos(tau*u)],near?10:6,.013,.013,near?5:3);
      reeds.tint(0xae8054,2.1).line([x,.079,z],[.96*x,.16,side*.196],.009,.003,near?4:1);
    }
  }
  // Folded marker, including a lighter face on the turn of the knot.
  reeds.tint(0xe8774f,4.25).beam([-.066,.523,-.11],[.062,.523,-.11],.036,.033,near?8:5);
  reeds.tint(0xffe6af,3.9).beam([.04,.523,-.11],[.055,.523,-.11],.036,.036,near?7:5);
  for(const side of [-1,1]){
    reeds.tint(side<0?0xe37952:0xff9b54,3.6).patch(near?5:2,near?6:3,(u,v)=>[
      .094*(u-.5)+side*.059*v+.014*Math.cos(4*v),
      .537-(side<0?.198:.159)*v+.014*Math.cos(4*u)*v,
      -.117-.099*v+.014*Math.sin(5*u+4*v),
    ],.13,.23,0,(u,v)=>1+.22*Math.cos(5*u+4*v));
  }
  return reeds.mesh(mats.wicker,'Cesto de junco e boias de cortiça',near);
}

export function createFisherBasket(group:THREE.Group,mats:HarborMaterials,mobile:boolean,sample:WaveSample){
  const drift=new FisherBasketDrift(),point=drift.point;
  const range=mobile?74:115;
  let far:THREE.Mesh|undefined,near:THREE.Mesh|undefined,live:THREE.Mesh|undefined;
  function hide(){if(live)live.visible=false;live=undefined;}
  // Reuse this same mesh in a carried or returned pose. While off the
  // water its caller owns the transform and can parent it to a socket.
  function model(detail=true){
    const mesh=detail?(near??=fisherBasketMesh(mats,true)):(far??=fisherBasketMesh(mats,false));
    if(mesh!==live){hide();live=mesh;}
    if(!mesh.parent)group.add(mesh);
    mesh.visible=true;
    mesh.castShadow=detail&&!mobile;
    return mesh;
  }
  function update(t:number,dt:number,viewer:Vec2,visible:boolean,read?:PoseReader){
    if(!visible){hide();drift.reset();return;}
    if(!Number.isFinite(t+dt+viewer.x+viewer.z)||dt<0)return;
    const {x,z}=drift.step(t,dt,read);
    const d=Math.hypot(x-viewer.x,z-viewer.z);
    if(d>range){hide();return;}
    const detail=d<(mobile?5:11)+(live&&live===near?2:0);
    const mesh=model(detail);
    if(mesh.parent!==group)group.add(mesh);
    mesh.scale.setScalar(1);
    const yaw=.16+.33*Math.sin(t*.24)+.12*Math.sin(t*.79)+drift.torque;
    const a=.232*Math.cos(yaw),b=.232*Math.sin(yaw);
    const bow=sample(x+a,z-b,t),aft=sample(x-a,z+b,t);
    const left=sample(x-b,z-a,t),right=sample(x+b,z+a,t);
    const roll=Math.atan2(left-right,.464)+.015*Math.cos(1.4*t)+drift.torque*.15;
    const pitch=Math.atan2(bow-aft,.464)+.013*Math.sin(1.8*t);
    mesh.position.set(x,(bow+aft+left+right)*.25,z);
    mesh.rotation.set(roll,yaw,pitch,'YXZ');
  }
  function dispose(){
    for(const m of [far,near])if(m){m.removeFromParent();m.geometry.dispose();}
    live=far=near=undefined;
    drift.reset();
  }
  function diagnostics(){
    // The drift target stays in the lake after pickup. Report the actual
    // carrier attachment while a hand, a tow line or the stern owns it.
    const pos=live?.position??point;
    return {x:pos.x,z:pos.z,y:live?.position.y??null,visible:!!live,
      detail:!!live&&live===near,triangles:(live?.geometry.index?.count??0)/3};
  }
  return {point,update,model,diagnostics,dispose,get afloat(){return live?.position??null;}};
}
