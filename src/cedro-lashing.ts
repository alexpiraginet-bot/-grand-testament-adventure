import {CatmullRomCurve3,Vector3} from 'three/webgpu';
import {Surface,tau,type Point3} from './harbor-mesh.ts';

/** Cedro's after post, its belayed line and the return to the existing
 * stern coil. All dimensions are local to the hull, including its rake.
 * The shared wood map also supplies longitudinal grain for the line. */
export function cedroLashing(b:Surface,[x,y]:Point3,ink:number){
  const c=Math.cos(.178),s=Math.sin(.178);
  const local=(u:number,h:number,z:number):Point3=>[x+u*c-h*s,y+u*s+h*c,z];
  const polar=(h:number,r:number,a:number)=>local(r*Math.cos(a),h,-r*Math.sin(a));

  // A gently shouldered hardwood head keeps the turns on the post.
  const profile=[[-.042,.065],[.016,.073],[.031,.066],[.278,.066],
    [.287,.076],[.292,.073],[.299,.083],[.317,.082],[.326,.069],[.329,.012]];
  b.tint(ink,2.4).patch(12,profile.length-1,(u,v)=>{
    const [h,r]=profile[Math.round(v*(profile.length-1))];
    return polar(h,r*(1+.018*Math.sin(3*tau*u)),u*tau);
  },.63,.65,.13,(_u,v)=>(v<.12||v>.48&&v<.6)?.52:v>.85?1.55:1);
  b.tint(0xc58954,1.3).beam(local(0,.323,0),local(0,.329,0),.017,.014,8);

  // One continuous helix. A slight three-strand lay and darker valleys
  // separate individual turns, including the two dyed lengths of indigo.
  const helix=(t:number,dr=0,dh=0)=>
    polar(.052+.0237*t+dh,.077+dr,tau*(t+.25));
  // The back of the rope beds into timber. Only the outer arc needs
  // triangles. Both lips terminate inside the post.
  const arc=[-2.85,-1.08,-.37,.37,1.08,2.85],sides=arc.length-1,segments=14;
  for(let j=0;j<9;j++){
    // Match the saffron and indigo on the anchor after the difference
    // between the wood and reed base colours of the two shared maps.
    if(j===2||j===6)b.tint(0x426fff,2.48);
    else b.tint(0xffb543,5.05);
    for(let i=0;i<=segments;i++)for(let k=0;k<=sides;k++){
      const t=j+i/segments,a=arc[k];
      const lay=Math.cos(3*a-3.8*tau*t+.34*Math.sin(t*6));
      const r=.01485*(.98+.048*lay);
      const gain=(.92+.16*lay)*(.48+.56*Math.max(0,Math.cos(a)))*(1+.082*Math.sin(3*t));
      const p=helix(t,k===0||k===sides?-.016:r*Math.cos(a),-r*Math.sin(a));
      b.point(p,.024*a-.25*t,.815*t,gain);
      if(i&&k){
        const last=b.count-1;
        b.face(last-sides-2,last-sides-1,last,last-1);
      }
    }
  }

  const lead=(points:Point3[],count:number,width:number,end:number)=>{
    const curve=new CatmullRomCurve3(points.map(p=>new Vector3(...p)));
    b.pipe(t=>curve.getPointAt(t).toArray(),count,width,end,6,true);
  };
  // Follow the rise of the planks under the existing six-loop coil.
  // Continue inside the port rail, opposite the steering sweep.
  const turn=(t:number):Point3=>{
    const r=.084+.0333*t,a=tau*t,u=r*Math.cos(a);
    return [-3.29+u,.7075-.057*u+.0015*Math.sin(6.5*t),r*Math.sin(a)*.86];
  };
  b.tint(0xe4c890,1.64).pipe(t=>turn(6*t),90,.018,.018,5);
  const line=Array.from({length:10},(_,i)=>turn(6+i/18));
  b.tint(0xffdd9a,1.89);
  lead([...line,[-3.62,.727,-.084],[-3.725,.736,-.139],[-3.84,.807,-.138],
    [-3.944,.954,-.122],[-4.022,.994,-.105],local(.057,.055,-.081),helix(.008)],32,.0175,.013);
  // Tuck the bitter end down across the seam. No slack hangs outside.
  b.tint(0xffce80,2.45);
  lead([helix(8.987),local(-.04,.27,-.091),local(-.054,.252,-.105),local(-.041,.216,-.106),
    local(.007,.147,-.103),local(.028,.106,-.096),local(.026,.077,-.081),
    local(.026,.069,-.068)],11,.013,.008);
}
