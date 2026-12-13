import {Surface,tau,type Point3} from './harbor-mesh.ts';

export type ShorePlane={
  ground:(x:number,z:number)=>number;
  clear:(x:number,z:number,r:number)=>boolean;
  shade:(x:number,z:number,rx:number,rz:number,angle:number,kind:'trace'|'damp'|'shadow')=>void;
  low:boolean;
  ultra:boolean;
};

type Place=(u:number,v:number,h:number)=>Point3;

// Metres along the shoreline, across it, and above the rendered sand.
// Long lines and edges can cross the diagonal inside a terrain cell.
function frame({ground}:ShorePlane,x:number,z:number,yaw:number):Place{
  const c=Math.cos(yaw),s=Math.sin(yaw);
  return (u,v,h)=>{
    const a=x+c*u+s*v,b=z-s*u+c*v;
    return [a,ground(a,b)+h,b];
  };
}

// A length of flax net laid out for repairs. The second selvedge is
// gathered: the mesh narrows, rises and folds back onto the sand.
function mendingNet(surface:Surface,place:Place,low:boolean,ultra:boolean){
  const weave=(u:number,v:number):Point3=>{
    const k=Math.sin(Math.PI*u),a=tau*(4.33*v+.12*Math.sin(4.2*u)+.29*u);
    const fold=.5+.5*Math.sin(a),bunch=v*(.16+.84*k);
    return place((u-.5)*(2.37-.42*v)+.114*Math.sin(6.1*v+2.1*u),
      (v-.5)*1.31-.153*Math.sin(5.4*u)+.049*Math.cos(a)*bunch,
      .005+.057*fold*fold*bunch*(1-.89*v**8)+.015*v**10+.011*k*v*(1-v)*Math.sin(15*u)**2);
  };
  // Interlaced diamonds, clipped to the four edges. A separate continuous
  // strand per diagonal keeps the knots aligned on both sides of a fold.
  const across=low?11:ultra?18:15,down=low?6:ultra?10:8;
  for(const sign of [-1,1])for(let i=1-down;i<across;i++){
    const from=Math.max(0,-i),to=Math.min(down,across-i);
    surface.tint(sign===1?0xdfb582:0xb18b62,2.18).pipe(k=>{
      const j=from+(to-from)*k,u=(i+j)/across;
      return weave(sign===1?u:1-u,j/down);
    },(to-from)*2,low?.008:.006,.005,3);
  }
  for(const end of [0,1]){
    surface.tint(0xd4a269,2.16).pipe(u=>weave(u,end),low?18:38,.012,.014,5);
    surface.tint(0xbb9368,2.11).pipe(v=>weave(end,v),low?15:28,.014,.013,5);
  }
  // Smooth stones sink one edge, light wood floats on the opposite line.
  for(let j=0;j<=8;j++){
    const u=.06+.11*j;
    const [x,y,z]=weave(u,0);
    surface.tint(0x85837c,1.14).patch(8,4,(a,b)=>{
      const w=.043*(1-.82*(2*b-1)**2);
      return [x+w*Math.cos(a*tau),y+.051*b-.011,z-w*.9*Math.sin(a*tau)];
    },.26,.075);
    surface.tint(j%3?0xdeb983:0x995f35,2.92).pipe(k=>weave(u+.038*(k-.5),1),4,.029,.027,7,true);
    if(!low)surface.tint(0x986735,2.21).pipe(k=>weave(u+.006*(k-.5),1),2,.032,.032,6);
  }
}

// Low open reed trays. The baskets are not solids across the walkway.
// The foot and rim follow a gently sloped beach rather than a fixed Y.
function tray(surface:Surface,p:ShorePlane,x:number,z:number,yaw:number,r:number){
  const place=frame(p,x,z,yaw),n=p.low?16:32;
  const wall=(u:number,v:number,lip=0):Point3=>{
    const a=u*tau,d=r*(.64+.35*Math.sqrt(v)+.017*Math.sin(3*a)+.011*Math.cos(5*a))+lip;
    return place(d*Math.cos(a),-d*.89*Math.sin(a),r*(.428*v-.022+.014*Math.sin(2*a)));
  };
  p.shade(x,z,r*1.33,r*1.19,yaw,'shadow');
  surface.tint(0xaf814d,2.63).patch(n,1,(u,v)=>
    place(r*(.01+.662*v)*Math.cos(u*tau),-r*(.01+.662*v)*.89*Math.sin(u*tau),.004),1,.37);
  const strands=p.low?12:24;
  // Alternating crossings of the horizontal weft and upright ribs.
  const twill=(u:number,v:number)=>Math.cos(u*strands*Math.PI)*Math.cos(v*8*Math.PI);
  surface.tint(0xdbab73,2.51).patch(strands*2,8,(u,v)=>wall(u,v,.004*twill(u,v)),1.17,.27,.1,
    (u,v)=>(v===.625?.53:.67+.4*v)+.23*twill(u,v));
  for(let i=0;i<strands;i++){
    surface.tint(0xe9be86,2.37).pipe(v=>wall(i/strands+.007*v,v,.004),3,.006,.005,3);
  }
  for(const v of p.low?[.48,1]:[.22,.44,.68,.84,1]){
    surface.tint(v===.68?0x9c6239:0xe7b677,2.64).pipe(u=>wall(u,v,.006+.003*twill(u,v)),n,
      v===1?.012:.005,v===1?.012:.005,4);
  }
  // A short length of cord stored inside each tray.
  surface.tint(0xb0906c,2.35).pipe(k=>{
    const a=k*4*tau,d=r*(.32+.35*k);
    return place(Math.cos(a)*d,Math.sin(a)*d*.8,.018+.003*k);
  },p.low?44:76,.018,.018,5,true);
}

function line(surface:Surface,p:ShorePlane,x:number,z:number,yaw:number){
  const place=frame(p,x,z,yaw);
  p.shade(x,z,.49,.385,yaw,'shadow');
  surface.tint(0xd3a371,2.24).pipe(k=>{
    const a=k*tau*6,d=.099+.224*k+.018*Math.sin(3*a)+.009*k*Math.sin(27*k);
    return place(Math.cos(a)*d,Math.sin(a)*d*.78,.012+.008*Math.sin(a+2*k)**2);
  },p.low?84:134,.016,.016,5,true);
  surface.tint(0xd1a270,2.24).pipe(k=>place(.331+.68*k-.089*Math.sin(6*k),.125*Math.sin(7*k),.012),
    p.low?10:22,.016,.013,5,true);
}

/** The existing stowed net by the first two fishermen stays in place.
 * Spare line here and the repair spread by the second crew are artistic
 * staging, not extra objectives or a claim about a specific find. */
export function tackle(p:ShorePlane,boat:boolean){
  const s=new Surface();
  let trays=0,coils=0,nets=0;
  const putTray=(x:number,z:number,yaw:number,r:number)=>{
    if(!p.clear(x,z,r*1.08)||p.ground(x,z)<.022)return;
    tray(s,p,x,z,yaw,r);trays++;
  };
  if(boat){
    const x=-363.43,z=534.34,yaw=1.96;
    if(p.clear(x,z,1.475)&&p.ground(x,z)>.017){
      mendingNet(s,frame(p,x,z,yaw),p.low,p.ultra);nets++;
      p.shade(x,z,1.48,.94,yaw,'damp');
    }
    putTray(-362.55,532.78,.84,.313);
    if(p.clear(-365.51,526.56,1.09)){
      line(s,p,-365.51,526.56,1.32);coils++;
    }
  }else{
    putTray(-205.09,439.51,.37,.337);
    putTray(-205.54,439.89,1.51,.225);
    if(p.clear(-205.58,438.94,1.09)){
      line(s,p,-205.58,438.94,1.81);coils++;
    }
  }
  return {surface:s,trays,coils,nets};
}
