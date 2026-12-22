// The game keeps the geocoded site, episode waypoints and original lots.
// Back-to-back clusters extend the orthogonal insulae around open yards,
// interspersed with workshops. Coordinates here are artistic choices.
import type {Terrain} from './terrain.ts';
import {buildingPoint,buildingsOverlap,pathIntersects,rng,type Building,type Segment} from './world-layout.ts';
import {footprintHeightRange} from './village-house-placement.ts';

export const yards=[
  {name:'Mercado das oliveiras',x:-93,z:19,radius:12},
  {name:'Praça do poço',x:92,z:47,radius:12},
  {name:'Pátio dos oleiros',x:2,z:-90,radius:12},
  {name:'Pátio do trigo',x:-55,z:245,radius:11},
  {name:'Feira dos pescadores',x:-95,z:305,radius:11},
] as const;
export const districtStreets:Segment[]=[
  // Preserve the approach to the teaching courtyard.
  {ax:-10,az:39,bx:-21,bz:52,r:2.1},
  {ax:-21,az:52,bx:-39,bz:86,r:2.1},
  {ax:-39,az:86,bx:-39,bz:86,r:10.8},
  {ax:-42,az:84,bx:-102,bz:87,r:1.62},
  {ax:-98,az:88,bx:-93,bz:19,r:1.65},
  {ax:66,az:47,bx:122,bz:47,r:1.56},
  {ax:-75,az:-94,bx:82,bz:-90,r:1.5},
  {ax:-53,az:248,bx:-17,bz:241,r:1.68},
  {ax:-96,az:301,bx:-6,bz:291,r:1.57},
];

export function districts(t:Terrain,original:readonly Building[],routes:readonly Segment[]):Building[]{
  const all=[...original],r=rng(2977);
  const clear=[...routes,...districtStreets,...yards.map(y=>({ax:y.x,az:y.z,bx:y.x,bz:y.z,r:y.radius}))];
  function add(x:number,z:number,rot:number,w:number,d:number){
    if(t.heightAt(x,z)<.35||t.slopeAt(x,z)>.125||!t.inside(x,z,60))return;
    if(clear.some(s=>pathIntersects(s,{x,z,hx:w/2+.55,hz:d/2+.65,rot})))return;
    const size=(w+d)*.68;
    const lot={x,z,rot,w,d,h:2.71+r()*.87,variant:Math.floor(r()*3),y:0,foundation:0};
    if(all.some(b=>Math.abs(b.x-x)<size+9&&Math.abs(b.z-z)<size+9&&
      buildingsOverlap(b,{...lot,w:w+.7,d:d+1.1})))return;
    const {min,max}=footprintHeightRange(t,lot);
    if(min<.05||max-min>1.15)return;
    lot.y=max+.045;lot.foundation=max-min+.165;
    all.push(lot);
  }
  function block(x:number,z:number,rot:number,rows:number,cols:number,probability:number){
    const offset=r()*.54;
    for(let j=0;j<rows;j++){
      const cell=j-(rows-1)/2;
      for(let i=0;i<cols;i++){
        const edge=i===0||i===cols-1;
        if(r()>probability+(edge?-.11:0))continue;
        const side=j%2?-1:1;
        const base=buildingPoint({x,z,rot},(i-(cols-1)/2)*11.68+(j%3)*.41+r()*.42,cell*11.1+side*(.76+r()*.28)+offset);
        add(base.x,base.z,rot+(side===1?Math.PI:0)+(r()-.5)*.096,
          7.28+r()*1.96,5.94+r()*1.91);
      }
    }
  }
  block(-95,6,.055,15,5,.96);
  block(94,5,-.041,16,5,.96);
  block(1,-103,-.059,6,19,.96);
  block(66,104,.09,5,11,.87);
  block(-67,106,.07,5,9,.84);
  block(-52,236,-.14,8,5,.84);
  block(32,252,-.026,9,5,.78);
  block(-92,301,-.06,5,10,.89);
  block(-191,374,.34,4,6,.88);
  return all;
}
