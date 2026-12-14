import type {Vec2} from './missions.ts';

// Pier entrances are authored points on dry 24 m lattice vertices. Place
// names come from the regional catalogue. These are not historical quays.
export const PORT_SITES=[
  {id:'port-gennesaret',x:-4296,z:3768,label:'Porto de Genesaré'},
  {id:'port-magdala',x:-5256,z:5952,label:'Porto de Magdala'},
  {id:'port-tiberias',x:-2544,z:11760,label:'Porto de Tibérias'},
  {id:'port-bethsaida',x:3384,z:-840,label:'Porto de Betsaida'},
] as const;

export type PortSite=typeof PORT_SITES[number];
export type LakeField={
  readonly extent?:number;
  readonly meta?:{points?:{barco?:readonly [number,number]}};
  heightAt(x:number,z:number):number;
};
export type ShoreBlocker=(x:number,z:number)=>boolean;
export type Port={
  site:PortSite;start:number;forward:Vec2;right:Vec2;heading:number;length:number;
  gate:Vec2;berth:Vec2;approach:Vec2;
};

export const CARGO_SCALE=.79;
export const PIER_WIDTH=1.86;
export const PIER_END=1.28;
export const BERTH_OFFSET=2.35;
export const CHANNEL=12;
type Axes=Pick<Port,'site'|'forward'|'right'>;
export function pierPoint(p:Axes,u:number,v=0):Vec2 {
  return {x:p.site.x+u*p.forward.x+v*p.right.x,z:p.site.z+u*p.forward.z+v*p.right.z};
}
/** Moor a second, smaller fishing hull opposite the player's boarding side.
 * Both navigation and the mooring lines are derived from this one plan. */
export function mooring(p:Port){
  const u=p.length-9,v=-2.58;
  return {...pierPoint(p,u,v),scale:CARGO_SCALE,rot:Math.PI/2-p.heading,u,v};
}
export function pierCoords(p:Axes,x:number,z:number){
  const dx=x-p.site.x,dz=z-p.site.z;
  return {u:dx*p.forward.x+dz*p.forward.z,v:dx*p.right.x+dz*p.right.z};
}
export const pierTop=(p:Port,u:number)=>p.start+(.60-p.start)*Math.min(1,Math.max(0,u/7));
export function deckHeight(ports:readonly Port[],x:number,z:number){
  for(const port of ports){
    const r=port.length+PIER_END+1;
    if(Math.abs(x-port.site.x)>r||Math.abs(z-port.site.z)>r)continue;
    const {u,v}=pierCoords(port,x,z);
    if(u>=0&&u<=port.length+PIER_END-.14&&Math.abs(v)<=PIER_WIDTH/2-.14)return pierTop(port,u);
  }
  return null;
}

export function pierBlocked(ports:readonly Port[],x:number,z:number){
  for(const port of ports){
    const r=port.length+PIER_END+1;
    if(Math.abs(x-port.site.x)>r||Math.abs(z-port.site.z)>r)continue;
    const {u,v}=pierCoords(port,x,z),side=Math.abs(v);
    // A dry entrance at u=0. The side ropes continue over the part of
    // the beach where the wading test alone would admit a walk-through.
    if(u>.25&&u<port.length+PIER_END+.3&&side<PIER_WIDTH/2+.37&&
      (side>PIER_WIDTH/2-.27||u>port.length+PIER_END-.28))return true;
  }
  return false;
}

/** All geometry and the pilot use the same shore normal. At the end of
 * the plank the centreline of the hull is to starboard of the walkway. */
export function pierPlans(field:LakeField,blocked:ShoreBlocker,seatOffset:number):Port[]{
  const ports:Port[]=[];
  for(const [i,site] of PORT_SITES.entries()){
    const a=[1,0,-1,2][i]*Math.PI/4,length=[38,44,38,44][i];
    const forward={x:Math.cos(a),z:Math.sin(a)},right={x:-forward.z,z:forward.x};
    const heading=Math.atan2(forward.x,-forward.z);
    const axes={site,forward,right};
    const h=field.heightAt(site.x,site.z);
    if(!(h>.10&&h<.55)||blocked(site.x,site.z)||blocked(site.x-forward.x,site.z-forward.z))continue;
    // The pier can cross shallow water, never a rise in the bank. Check
    // both sides of a full turning circle along the final stern-first leg.
    const safe=(u:number,v:number,max:number)=>{
      const p=pierPoint(axes,u,v);
      return field.heightAt(p.x,p.z)<max;
    };
    let clear=true;
    for(let u=0;u<=length+1;u++)clear&&=safe(u,0,.60);
    for(let u=length-5;u<=length+CHANNEL+5;u+=1)
      for(let v=-5;v<=5;v+=1)clear&&=safe(u,BERTH_OFFSET+v,-.88);
    if(!clear)continue;
    ports.push({...axes,heading,length,start:h+.035,gate:pierPoint(axes,length+seatOffset),
      berth:pierPoint(axes,length,BERTH_OFFSET),approach:pierPoint(axes,length+CHANNEL,BERTH_OFFSET)});
  }
  return ports;
}
