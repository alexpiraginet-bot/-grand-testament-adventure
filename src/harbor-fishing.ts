import * as THREE from 'three/webgpu';
import type {Target} from './interactions.ts';
import type {Vec2} from './missions.ts';
import {FISHING_SPOT,PIER_SITES} from './harbor-pier.ts';
import {Surface,tau,ThreadMesh,type Point3} from './harbor-mesh.ts';
import type {WaveSample} from './lake-surface.ts';

const pier=PIER_SITES[0],edge=pier.z+pier.length-.16;
const clamp=(v:number)=>Math.max(0,Math.min(1,v));
const ease=(v:number)=>v*v*(3-2*v);
const aim={x:pier.x-2.17,z:edge+5.12};
const inReach=(p:Vec2)=>Math.abs(p.x-pier.x)<pier.half-.32&&p.z>=edge-1.48&&p.z<=edge+.03;
export const NET_TIMING={swing:.31,cast:.91,bite:2.35,bonus:1.1,haul:1.2,escape:3.63} as const;
const flightEnd=NET_TIMING.swing+NET_TIMING.cast;
type Stage='idle'|'throw'|'wait'|'strike'|'full'|'haul'|'empty';
const labels:Record<Stage,string>={
  idle:'Lançar a rede',throw:'Lançando…',wait:'Aguarde o peixe',strike:'Puxar a rede',
  full:'Puxar agora!',haul:'Recolhendo…',empty:'Tentar de novo',
};

/** The entire catch runs on simulation time. A pause, lost focus or a modal
 * cannot consume the window. A reward is issued once, on the haul edge. */
export class Fishing {
  phase:Stage='idle';
  elapsed=0;
  casts=0;
  fish=0;
  catchCount=0;
  biteAt=NET_TIMING.bite as number;
  hand:Vec2={x:pier.x,z:FISHING_SPOT.z};
  private last=0;
  private begins=0;
  private pullAt=0;
  get hauling(){return this.phase==='haul';}
  get active(){return this.phase!=='idle'&&this.phase!=='empty';}
  get recovery(){return this.hauling?clamp((this.elapsed-this.pullAt)/NET_TIMING.haul):0;}
  get gesture(){
    if(!this.active)return undefined;
    const u=clamp(this.elapsed/NET_TIMING.swing);
    if(u<1)return {reach:.78*u,lift:.98*Math.sin(u*1.62)};
    if(this.hauling){
      const r=this.recovery;
      return {reach:.58+.26*Math.cos(4*Math.PI*r),lift:.12+.59*Math.sin(Math.PI*r)**2};
    }
    const k=clamp((this.elapsed-NET_TIMING.swing)/.46);
    return {reach:1-.36*k,lift:.94-.79*k};
  }
  targets(p:Vec2):Target[]{
    if(!inReach(p))return [];
    return [{id:'harbor:net',kind:'act',height:pier.top,anchor:{x:p.x,z:edge},available:true,label:labels[this.phase]}];
  }
  use(p:Vec2){
    if(!inReach(p))return {message:'Vá até a ponta do cais.',coins:0};
    if(!this.active){
      this.casts++;this.elapsed=0;this.begins=this.last;this.catchCount=0;this.phase='throw';
      this.hand={...p};
      this.biteAt=NET_TIMING.bite+.36*Math.sin((this.casts-1)*2.32);
      return {message:'Espere os peixes. Puxe a rede quando a água mexer.',coins:0};
    }
    if(this.hauling)return {message:'A rede já está voltando.',coins:0};
    if(this.phase==='throw'||this.phase==='wait')return {message:'Ainda não. Observe as ondulações.',coins:0};
    const bonus=this.phase==='full';
    this.catchCount=bonus?3:1;
    this.fish+=this.catchCount;
    this.pullAt=this.elapsed;
    this.phase='haul';
    return bonus?{message:'Três peixes na rede! Você recebeu duas moedas.',coins:2}
      :{message:'Você pescou um peixe e recebeu uma moeda.',coins:1};
  }
  update(t:number,p:Vec2){
    if(!Number.isFinite(t))return;
    if(t<this.last||!inReach(p)){this.phase='idle';this.catchCount=0;this.elapsed=0;}
    this.last=t;
    if(!this.active)return;
    this.elapsed=t-this.begins;
    const bite=this.elapsed-this.biteAt;
    if(!this.hauling){
      if(this.elapsed<flightEnd)this.phase='throw';
      else if(bite<0)this.phase='wait';
      else if(bite<NET_TIMING.escape){
        this.phase=bite>=.78&&bite<.78+NET_TIMING.bonus?'full':'strike';
      }else{this.pullAt=this.biteAt+NET_TIMING.escape;this.phase='haul';}
    }
    if(this.hauling&&this.recovery>=1)this.phase=this.catchCount?'idle':'empty';
  }
  snapshot(){return {phase:this.phase,fish:this.fish,casts:this.casts,elapsed:this.elapsed,bite:this.biteAt};}
}

function catchModel(){
  const s=new Surface(),segments=14;
  // A laterally compressed, striped cichlid. Only a short-lived catch prop,
  // separate from the reviewed wildlife population and locomotion clips.
  for(let i=0;i<8;i++){
    const colour=[0x455849,0x79997e,0xb4bd96,0xd3d0b0,0xd3d0b0,0xb4bd96,0x79997e,0x455849][i];
    s.tint(colour).patch(segments,2,(u,v)=>{
      const x=u*.338-.166,a=(i+v)*tau/8;
      const belly=Math.sin(Math.PI*(u*.95+.05))**.69;
      return [x,.086*belly*Math.cos(a),.045*belly*Math.sin(a)];
    },1,1,0,(u,v)=>.91+.24*Math.cos(u*8*tau+v*.24));
  }
  for(const side of [-1,1]){
    s.tint(0xc6a457,1.4).beam([.111,.021,0],[.108,.021,side*.034],.014,.013,8);
    s.tint(0x141511).beam([.111,.021,side*.034],[.107,.021,side*.037],.008,.007,8);
    s.tint(0x859766).quad([.06,.007,side*.036],[-.061,-.052,side*.074],
      [-.038,-.057,side*.066],[.051,-.015,side*.032]);
  }
  s.tint(0x8b8c66).quad([-.134,.037,0],[-.092,.103,0],[.02,.101,0],[.099,.045,0]);
  s.tint(0x8e7457).quad([-.152,.028,0],[-.226,.075,0],[-.235,-.064,0],[-.152,-.015,0]);
  return s.mesh(new THREE.MeshStandardMaterial({vertexColors:true,roughness:.24,side:THREE.DoubleSide}),'Captura da rede');
}

const netRadius=1.65;
function splash(i:number){
  const geometry=new THREE.RingGeometry(.948,1,54,1);
  const position=geometry.attributes.position;
  for(let j=0;j<position.count;j++){
    const mul=1+.037*Math.sin(j*.792+i);
    position.setXYZ(j,position.getX(j)*mul,position.getY(j)*mul,0);
  }
  geometry.rotateX(-Math.PI/2);
  const mesh=new THREE.Mesh(geometry,new THREE.MeshBasicMaterial({color:0xdceceb,transparent:true,opacity:0,depthWrite:false,side:THREE.DoubleSide}));
  mesh.name='Ondas da pesca';mesh.renderOrder=3;return mesh;
}
export function fishingNet(group:THREE.Group,mobile:boolean,sample:WaveSample){
  const act=new Fishing();
  const net=new THREE.Group();net.name='Pesca no cais';group.add(net);net.visible=false;
  const rows=mobile?8:12,spokes=mobile?32:48;
  const threads=new ThreadMesh(rows*spokes*2+13,'Trama e cordões da tarrafa');
  net.add(threads.obj);
  const floats=new THREE.InstancedMesh(new THREE.SphereGeometry(1,8,5),
    new THREE.MeshStandardMaterial({color:0xc49761,roughness:.86}),spokes/2);
  floats.frustumCulled=false;floats.name='Flutuadores de cortiça';net.add(floats);
  const fish=catchModel(),catchProps=[fish,fish.clone(),fish.clone()];
  net.add(...catchProps);
  const rings=[splash(0),splash(1),splash(2)];
  net.add(...rings);
  const guide=new THREE.Object3D();
  const vertices=Array.from({length:spokes*(rows+1)},():Point3=>[0,0,0]);
  function animate(t:number,hero:Vec2){
    act.update(t,hero);net.visible=act.active;
    if(!net.visible)return;
    const elapsed=act.elapsed,pull=act.recovery,gather=ease(clamp(pull*1.45));
    const launch=clamp((elapsed-NET_TIMING.swing)/NET_TIMING.cast);
    const released=elapsed>=NET_TIMING.swing;
    const placed=elapsed>=flightEnd;
    const bite=elapsed-act.biteAt,active=bite>0&&(!act.hauling||pull<.53);
    const f=act.hand;
    const lift=.416*Math.sin(Math.PI*.58*clamp(elapsed/NET_TIMING.swing));
    const depart:Point3=[f.x-.31,pier.top+.94+lift,f.z+.43];
    const home:Point3=[pier.x+.79,pier.top+.69,pier.z+29.24];
    const rise=ease(clamp((pull-.19)/.81));
    const x=depart[0]+(aim.x-depart[0])*launch+(home[0]-aim.x)*rise;
    const z=depart[2]+(aim.z-depart[2])*launch+(home[2]-aim.z)*rise;
    const wave=sample(x,z,t);
    // Projectile's vertical component with endpoints pinned to the hands
    // and the current water surface. The rim sinks before the centre.
    const airborne=depart[1]*(1-launch)+.5*9.81*NET_TIMING.cast**2*launch*(1-launch);
    const cy=airborne+.07+wave*launch+rise*home[1]+.46*Math.sin(rise*Math.PI);
    const extension=released?ease(clamp(launch*1.09)):0;
    const radius=(.138+(netRadius-.138)*extension)*(1-.914*gather);
    const sag=placed?.047:.19*(1-extension)+.27*Math.sin(launch*Math.PI);
    threads.reset();
    for(let row=0;row<=rows;row++){
      const percent=row/rows;
      for(let col=0;col<spokes;col++){
        const p=vertices[row*spokes+col],angle=tau*(col+.5*(row%2))/spokes+launch*1.72;
        const r=radius*percent*(1+.017*Math.cos(angle*5+t));
        p[0]=x+r*Math.cos(angle);p[2]=z+r*Math.sin(angle);
        p[1]=cy+percent*(.019*Math.sin(angle*4+2*t)-sag+.015*Math.sin(2*angle+t))
          -.35*(1-percent*percent)*gather;
        if(row===0)continue;
        const prev=(row-1)*spokes;
        const root=vertices[prev+col],other=vertices[prev+(col+spokes+(row%2?1:-1))%spokes];
        threads.draw(root,p,col%6===0?.009:.0055);
        if(row<rows)threads.draw(p,other,.0055);
        if(row===rows&&col%2===0){
          guide.position.set(...p);guide.scale.set(.032,.043,.071);guide.rotation.y=-angle;guide.updateMatrix();
          floats.setMatrixAt(col/2,guide.matrix);
        }
      }
    }
    const ringStart=rows*spokes;
    for(let i=0;i<spokes;i++)threads.draw(vertices[ringStart+i],vertices[ringStart+(i+1)%spokes],.015);
    floats.instanceMatrix.needsUpdate=true;
    const hand:Point3=[hero.x-.16,pier.top+1.02,hero.z+.364];
    let from=hand;
    for(let i=1;i<=12;i++){
      const k=i/12,to:Point3=[hand[0]+(x-hand[0])*k,hand[1]+(cy-.345*gather-hand[1])*k-.156*Math.sin(k*Math.PI),hand[2]+(z-hand[2])*k];
      threads.draw(from,to,.013);from=to;
    }
    threads.upload();
    catchProps.forEach((obj,i)=>{
      obj.visible=act.hauling?i<act.catchCount&&pull<.975:active&&(act.phase==='full'||i===0);
      if(!obj.visible)return;
      const a=i*tau/3+t*3.2;
      obj.position.set(x+radius*.49*Math.cos(a),cy-.047+.081*Math.sin(t*12+i*2)-gather*.167,z+radius*.49*Math.sin(a));
      obj.rotation.set(.56*Math.sin(t*11+i),-a-1.57,.51*Math.sin(t*9+i*4));
    });
    rings.forEach((ring,i)=>{
      const phase=elapsed-flightEnd-i*.198;
      const k=active?(Math.max(0,bite+1-i*.28)%1):phase/1.6;
      ring.visible=placed&&k>=0&&k<1&&pull<.38;
      if(!ring.visible)return;
      const d=active?.3+1.81*k:netRadius*(1+.91*k);
      ring.position.set(aim.x+(active?.51*Math.cos(i*2):0),.049,aim.z+(active?.53*Math.sin(i*2):0));
      ring.scale.set(d,1,d);ring.material.opacity=(1-k)*(active?.74:.45);
    });
  }
  return {act,animate};
}
