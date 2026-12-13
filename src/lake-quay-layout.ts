import type {Vec2} from './missions.ts';
import type {Obstacle} from './world-layout.ts';
import {contact,impact} from './village-physics.ts';
import type {LakeField,Port,ShoreBlocker} from './lake-voyage-ports.ts';

export type Lane={readonly points:readonly Vec2[];readonly width?:number};
type Frame={x:number;y:number;z:number;rot:number};
type Kind='shed'|'shade'|'rack'|'stack'|'palm'|'hoist';
type Item=[Kind,number,number,number,number?,number?,number?];
export type Piece=Frame&{kind:Kind;w:number;d:number;h:number;seed:number};
export type Keeper=Frame&{role:string;palette:number;activity:'serve'|'work';height:number};
export type Box=Obstacle&{walk:boolean};
export type Quay=Frame&{
  port:Port;index:number;ink:number;trim:number;stone:number;pieces:Piece[];boxes:Box[];crew:Keeper[];
  at:(x:number,z:number)=>number;anchor:Vec2;
};

// Facing inland from each jetty, +X is the viewer's right, +Z the lake.
// Shore work areas are independent of the residential and market registries.
// Centres, widths and turns follow the local direction of each access road.
const sites:Item[][]=[
  [
    ['shed',7.85,-10.3,-.29,7.8,4.9,3.22],['shed',-8.13,-16,.16,8.9,5.1,3.67],
    ['shed',11.5,-24.1,-.08,8.8,5,3.35],['shade',-5.8,-5.95,.33],
    ['shade',5.15,-17.6,-.32],['rack',-6.4,-1.78,.13],
    ['stack',-6.93,-10.2,.18],['stack',9.24,-4.1,-.42],['stack',14.63,-11,.6],
    ['palm',-9.37,-3.9,.45,6],['palm',-10.81,-5.7,-.5,4.6],['palm',5.07,-5.71,1.3,6.2],
    ['palm',4.6,-23,.36,7.6],['palm',-7.81,-23.74,-1,7.2],
  ],
  [
    ['shed',1.45,-12.14,-.14,8.1,4.5,3.38],['shed',11.23,-10.41,-.51,8.74,5.3,3.92],
    ['shed',-4.26,-22.2,.17,10.13,5.72,3.62],['shade',-10.4,-2.81,.72],
    ['shade',2.28,-6.26,-.25],['rack',-14.66,-5.03,.7],['rack',9.7,-3.13,-.35],
    ['stack',-6.14,-.53,.79],['stack',-1.3,-18.05,-.22],['stack',6.07,-7.12,.03],
    ['stack',-7.07,-16.1,.95],['palm',6.53,-15.7,0,6.2],['palm',-16.43,-9.45,2,7.4],
    ['palm',-10.56,-22.4,1,6.4],['palm',5.21,-19.32,-1,5.2],
  ],
  [
    ['shed',8.74,-12.21,-.08,10.8,5.1,4.38],['shed',-8.35,-10,.08,9.43,4.75,3.91],
    ['shed',-10.22,-22.62,-.01,10.87,5.61,4.19],['shed',7.62,-24,-.1,8.5,5.45,3.66],
    ['shade',-5.78,-3.67,.25],['shade',6.45,-6.38,-.31],['rack',12.08,-5.81,-.43],
    ['stack',-5.07,-15.62,.53],['stack',4.72,-18.31,-.48],['stack',9.06,-3.22,.1],
    ['palm',-10.74,-5.23,.04,6.7],['palm',13.7,-18.62,-1,7.03],
    ['palm',-4.41,-18,.76,6.85],['palm',5.11,-16.27,.31,5.89],
  ],
  [
    ['shed',3.25,-12.28,-.21,8.72,4.98,3.43],['shed',-13.71,-11.68,.56,7.36,4.25,3.12],
    ['shed',-2.46,-23.18,.11,9.64,5.15,3.91],['shade',-7.31,-3.28,.59],
    ['shade',3.33,-6.51,-.04],['rack',-5.42,-.39,.05],['rack',10.31,-5.73,-.62],
    ['stack',-10.48,-6.59,.57],['stack',.52,-17.35,-.17],['stack',7.08,-6.8,.19],
    ['stack',3.12,-18.31,-.05],['palm',-11.26,-2.11,.17,6.24],
    ['palm',8.71,-11.9,.43,7.33],['palm',8,-8.91,.09,4.93],
    ['palm',-5.58,-17.19,-1,6.68],['palm',-18.5,-15.24,1.89,7.56],
  ],
];
const dyes=[
  [0x687c51,0xc58042,0xa49e89],[0xa5482e,0x556c78,0x938f86],
  [0x853e4d,0xc89145,0xe1ccae],[0x436b78,0xb35736,0x9e9a92],
];

export function pointAt(f:Frame,x:number,z:number){
  const c=Math.cos(f.rot),s=Math.sin(f.rot);
  return {x:f.x+x*c+z*s,z:f.z-x*s+z*c};
}
export function localAt(f:Frame,p:Vec2){
  const c=Math.cos(f.rot),s=Math.sin(f.rot),x=p.x-f.x,z=p.z-f.z;
  return {x:c*x-s*z,z:s*x+c*z};
}
export function where(q:Quay,p:Piece,x:number,z:number){
  const a=pointAt(p,x,z);
  return {...pointAt(q,a.x,a.z),y:q.at(a.x,a.z)};
}

/** Match the rendered diagonal on the regional 12 m near lattice. */
export function surface(field:LakeField,x:number,z:number){
  const a=Math.floor(x/12)*12,b=Math.floor(z/12)*12,u=(x-a)/12,v=(z-b)/12;
  const e=field.heightAt(a+12,b),s=field.heightAt(a,b+12);
  return u+v<=1?field.heightAt(a,b)*(1-u-v)+e*u+s*v:
    field.heightAt(a+12,b+12)*(u+v-1)+e*(1-v)+s*(1-u);
}

export function quayLayout(field:LakeField,port:Port,lanes:readonly Lane[],blocked:ShoreBlocker){
  const index=['port-gennesaret','port-magdala','port-tiberias','port-bethsaida'].indexOf(port.site.id);
  const [ink,trim,stone]=dyes[index],yaw=Math.atan2(port.forward.x,port.forward.z);
  const origin={x:port.site.x,y:0,z:port.site.z,rot:yaw};
  function at(x:number,z:number){
    const p=pointAt(origin,x,z);
    return surface(field,p.x,p.z);
  }
  const q:Quay={...origin,port,at,index,ink,trim,stone,pieces:[],boxes:[],crew:[],anchor:pointAt(origin,4.81,-1.59)};
  // Extract only the short local list once. The fallback for a missing
  // regional road is the already authored clear corridor through each site.
  const paths:{a:Vec2;b:Vec2;pad:number}[]=[];
  for(const {points,width} of lanes)for(let i=1;i<points.length;i++){
    const a=points[i-1],b=points[i];
    if(Math.min(a.x,b.x)>q.x+43||Math.max(a.x,b.x)<q.x-43||
       Math.min(a.z,b.z)>q.z+43||Math.max(a.z,b.z)<q.z-43)continue;
    paths.push({a,b,pad:(width??4.8)/2+.42});
  }
  const onRoad=(box:Obstacle)=>paths.some(({a,b,pad})=>
    impact({...a,y:0},{...b,y:0},{...box,top:undefined,bottom:undefined},pad)<Infinity);
  const pieces:Item[]=[['hoist',4.86,-2.64,0],...sites[index]];
  for(const [i,[kind,x,z,rot,width,depth,height]] of pieces.entries()){
    const h=height??(kind==='palm'?width!:kind==='shade'?2.72:kind==='hoist'?3.66:kind==='rack'?2.28:1.36);
    const w=kind==='palm'?.49:width??(kind==='rack'?3.45:kind==='shade'?4.09:2.21);
    const d=depth??(kind==='shade'?2.71:kind==='rack'?.48:kind==='palm'?.49:1.42);
    const p:Piece={x,z,y:at(x,z),rot,w,d,h,kind,seed:i+index*73};
    const body=(u:number,v:number,w:number,d:number,bottom:number,top:number,walk=true):Box=>{
      const c=where(q,p,u,v);
      return {x:c.x,z:c.z,hx:w/2,hz:d/2,rot:rot+yaw,bottom:p.y+bottom,top:p.y+top,walk};
    };
    const box=body(kind==='hoist'?-.71:0,0,w,d,-.5,h);
    if(onRoad(box)||p.y<.09||blocked(box.x,box.z))continue;
    let safe=true;
    for(const a of [-.5,.5])for(const b of [-.5,.5]){
      const c=where(q,p,a*w-(kind==='hoist'?.71:0),b*d);
      if(c.y<.02||blocked(c.x,c.z))safe=false;
    }
    if(!safe)continue;
    q.pieces.push(p);
    const keeper=(u:number,v:number,role:string,activity:Keeper['activity'])=>{
      const pos=pointAt(p,u,v);
      q.crew.push({...pos,y:at(pos.x,pos.z),rot:rot+(activity==='work'?Math.PI:0),role,activity,
        palette:(i+index+3)%8,height:1.63+(i%4)*.045});
    };
    if(kind==='shed'){
      const a=w*.5,b=d*.5,civic=index===2;
      q.boxes.push(body(0,-b+.21,w,.43,-.43,h),body(0,0,w+.4,d+.4,h-.27,h+.43,false));
      for(const side of [-1,1]){
        q.boxes.push(body(side*(a-.18),-.35,.37,d-.7,-.46,h));
        q.boxes.push(body(side*(a-.25),b-.24,civic?.58:.45,civic?.58:.45,-.39,h));
      }
      for(const u of [-w*.166,w*.166])q.boxes.push(body(u,b-.24,civic?.58:.45,civic?.58:.45,-.39,h));
      q.boxes.push(body(-a+1.69,-b+1.13,2.42,1.18,-.35,1.52));
      q.boxes.push(body(a-1.68,-b+1.11,2.42,1.17,-.35,1.42));
      if(i===1||i===2)keeper(a-1.73,-b+2.18,i===1?'cordoeiro':'oleiro','work');
    }else if(kind==='shade'){
      q.boxes.push(body(0,0,w+.22,d+.23,h-.48,h+.32,false),body(0,.54,2.62,.83,-.39,.9));
      for(const u of [-1,1])for(const v of [-1,1])
        q.boxes.push(body(u*(w*.5-.16),v*(d*.5-.16),.18,.18,-.36,h));
      const vendors=[['hortela','padeira'],['feirante','pescador'],['escriba','tecela'],['pescador','feirante']];
      keeper(0,-.43,vendors[index][q.crew.length%2],'serve');
    }else q.boxes.push(box);
  }
  return q;
}

type Eye=Vec2&{y:number};
export function intersects(q:Quay,x:number,z:number,radius:number,height?:number){
  if(Math.abs(x-q.x)>42||Math.abs(z-q.z)>42)return false;
  for(const b of q.boxes){
    if(height===undefined?!b.walk:height<(b.bottom??0)-radius||height>(b.top??0)+radius)continue;
    if(contact(x,z,b,radius))return true;
  }
  return false;
}
export function quaySight(q:Quay,a:Eye,b:Eye,pad:number){
  if(Math.min(a.x,b.x)>q.x+42||Math.max(a.x,b.x)<q.x-42||
     Math.min(a.z,b.z)>q.z+42||Math.max(a.z,b.z)<q.z-42)return 1;
  let t=1;
  for(const box of q.boxes)t=Math.min(t,impact(a,b,box,pad));
  return t;
}
