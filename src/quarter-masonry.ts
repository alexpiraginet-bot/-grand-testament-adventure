import * as THREE from 'three/webgpu';
import {buildingPoint,rng} from './world-layout.ts';
import {Faces,material,tint,block,type Frame,type V} from './village-geometry.ts';
import {WALL,type Dwelling} from './dwelling-plan.ts';
import type {HouseMaps} from './facade-materials.ts';
import type {QuarterKit} from './quarter-kit.ts';

/** A dressed basalt block with chipped bevels. Each corner is cut by a
 * different amount, avoiding the black razor edges of a perfect box. */
function ashlar(f:Faces,x:number,y:number,z:number,w:number,h:number,d:number,col:THREE.Color,r:()=>number,side=false){
  const width=w/2,height=h/2;
  const a=.093+r()*.109,b=.059+r()*.137,c=.06+r()*.128,e=.084+r()*.103;
  const points=[[-1+a,-1],[1-b,-.95],[1,-1+b],[.98,1-c],[1-c,1],[-1+e,.965],[-1,1-e],[-.98,-1+a]];
  const layer=(scale:number,offset:number):V[]=>points.map(([cx,cy])=>{
    const p=x+cx*width*scale,q=y+cy*height*scale+.006*(r()-.5);
    const o=z+offset+(r()-.5)*.016;
    return side?[o,q,-p]:[p,q,o];
  });
  const back=layer(1.07,-d*.5),mid=layer(1.017,z<-.012?.012:d*.23),front=layer(.817+.13*r(),d*.5);
  const center:V=side?[z+d*.5+.005,y,-x]:[x,y,z+d*.5+.005];
  for(let j=0;j<points.length;j++){
    const n=(j+1)%points.length;
    const span=Math.hypot(points[j][0]-points[n][0],points[j][1]-points[n][1])*width;
    // Omit concealed backs buried in the wall. Keep exposed corner returns.
    const open=z>-.012||side&&(j>=5)||!side&&x<0&&x+w*.5>.014&&j>=1&&j<=3;
    if(open)f.quad(back[j],back[n],mid[n],mid[j],col,span,d*.73,j*.19,0,[.52,.56,.87,.81]);
    f.quad(mid[j],mid[n],front[n],front[j],col,span,d*.27,j*.19,d*.73,[.76,.84,.91,.92]);
    if(j%2===0)f.quad(front[j],front[n],front[(j+2)%points.length],center,col,w*.5,h*.5,j*.13,j*.28);
  }
}

// Project continuous metric UVs across the cut faces and the bevel. Reusing
// the same tiny UV island on every block produces mirrored pinwheel patterns.
function basaltUV(f:Faces,physicalLength=1){
  const geometry=f.geometry();
  const {position,uv,normal}=geometry.attributes;
  for(let i=0;i<position.count;i++){
    const x=position.getX(i)*physicalLength,y=position.getY(i),z=position.getZ(i);
    const side=Math.abs(normal.getX(i)),top=Math.abs(normal.getY(i)),front=Math.abs(normal.getZ(i));
    const u=side>Math.max(front,top)?-z:x;
    const v=top>Math.max(side,front)?-z:y;
    uv.setXY(i,u*.57+.36,v*.57+.29);
  }
  return geometry;
}

function quoin(){
  const f=new Faces(2.8),r=rng(2791);
  let y=-.095;
  for(let i=0;i<9;i++){
    const h=i===8?2.64-y:.236+r()*.138;
    const w=.35+r()*.097;
    if(h>.053){
      const shade=tint(0xb6b7b5,.75+r()*.52),rear=tint(0xb1aea4,.74+r()*.6);
      const x=.035-w*.5;
      ashlar(f,x,y+h*.51,-.026,w,h*1.018,.127,shade,r);
      ashlar(f,-x,y+h*.49,-.03,w,h*1.011,.125,rear,r,true);
    }
    y+=h;
  }
  return basaltUV(f);
}

// Irregular stone footings cover the light line where wall meets foundation.
function footings(){
  const f=new Faces(2.8),r=rng(6646);
  const cuts=[-.5,-.332,-.125,.035,.274,.5];
  for(let i=1;i<cuts.length;i++){
    const x=(cuts[i]+cuts[i-1])/2,h=.243+r()*.066;
    ashlar(f,x,-.024+r()*.023,-.023,cuts[i]-cuts[i-1]-.001,h,.176,
      tint(0xa3a19e,.84+r()*.33),r);
  }
  return basaltUV(f,2.6);
}

function latticeShutter(){
  const f=new Faces(.85),r=rng(74112),beam=tint(0xad8966,1.36);
  for(let i=0;i<4;i++){
    const x=i*.084-.126;
    f.box(block(x,.325,.033,.079,.624,.05),tint(0xbe9268,.85+r()*.53),.83,1);
  }
  for(const y of [.112,.53]){
    f.box(block(0,y,.069,.373,.049,.043),beam);
    for(const s of [-1,1])
      f.pole([s*.12,y,.068],[s*.12,y,.101],.012,tint(0x493a2a),6);
  }
  f.pole([-.14,.125,.084],[.14,.519,.084],.032,beam,6,.87);
  return f.geometry();
}
function chiseledLintel(){
  const f=new Faces(2.7),r=rng(3105);
  for(const side of [-1,1]){
    let foot=.207;
    for(let i=0;i<6;i++){
      const h=i===5?2.175-foot:.29+.072*r();
      if(h>.035)ashlar(f,side*.951,foot+h*.5,.009,.298+r()*.037,h*1.02,.156,tint(0xa29f98,.81+.41*r()),r);
      foot+=h;
    }
  }
  return basaltUV(f);
}

export const facadePoint=(b:Frame,x:number,y:number,z:number,rotation=0):Frame=>({
  ...buildingPoint(b,x,z),y:b.y+y,rot:b.rot+rotation,
});

export function masonry(kit:QuarterKit,homes:Dwelling[],maps:HouseMaps,mobile:boolean){
  const basalt=material(maps.stone,.52);
  const corner=kit.register('Cantos de basalto avivado',quoin(),basalt,19,520);
  const base=kit.register('Embasamento de pedra',footings(),basalt,17,620);
  const lintels=kit.register('Umbreiras talhadas',chiseledLintel(),basalt,21,140);
  const shade=kit.register('Postigos abertos',latticeShutter(),material(maps.wood,.52),29,300);
  for(const h of homes){
    const b=h.plan,w=b.w/2,d=b.d/2,front=h.walls.find(v=>v.z===h.gate.z)!.top;
    const r=rng(11863+h.id),tone=tint(0xb1bcc4,.93+r()*.4);
    const z=d-WALL/2;
    const jambs=h.openings.filter(o=>o.kind==='window'&&o.z===z);
    if(jambs.every(o=>Math.abs(o.x-h.gate.x)>1.6)&&h.id%3!==1)
      lintels.at(facadePoint(b,h.gate.x,0,d),tone);
    for(const s of [-1,1]){
      for(const k of [-1,1]){
        const yaw=k===1?s===1?0:-Math.PI/2:s===1?Math.PI/2:Math.PI;
        const height=k===1?front:b.h;
        if(k===1||!mobile||h.id%2===0)
          corner.at(facadePoint(b,s*w,0,k*d,yaw),tone,1,height/2.64,1);
      }
      const shift=h.gate.x+s*(1.018+(w-1.018-s*h.gate.x)/2);
      base.at(facadePoint(b,shift,0,d),tone,w-1.018-s*h.gate.x,.92+r()*.21,1);
      // Side courses stop before the corner stones.
      const side=s*Math.PI/2;
      for(const k of [-1,1])
        base.at(facadePoint(b,s*w,0,k*(d-.24)/2,side),tone,d-.24,.91+r()*.34,1);
      if(!mobile)base.at(facadePoint(b,s*(w-.24)/2,0,-d,Math.PI),tone,w-.24,1,1);
    }
    for(const o of h.openings){
      if(o.kind!=='window'||o.z===h.partition||r()<.28)continue;
      const sign=o.z>0?1:-1;
      const side=o.x<0?-1:1;
      const x=o.x+side*(o.width*.5+.207),y=o.bottom-.01;
      if(Math.abs(x)>w-.30)continue;
      const tone=tint([0xf8dfcf,0xd1c8b8,0xb3b6ad,0xecceac][h.id%4],1.5);
      shade.at(facadePoint(b,x,y,sign*(d+.015),sign>0?0:Math.PI),tone);
    }
  }
}
