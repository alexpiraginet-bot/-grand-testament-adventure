import * as THREE from 'three/webgpu';
import {rng} from './world-layout.ts';

export type TreeKind='olive'|'wild'|'palm';
export type Understory='bush'|'reed'|'grass'|'herb';
export type GroveTier='detail'|'lane'|'ridge';
const TAU=Math.PI*2;
const v=(x:number,y:number,z:number)=>new THREE.Vector3(x,y,z);
const UP=v(0,1,0);
type V=THREE.Vector3;
const radial=(angle:number,reach:number,lift:number)=>v(Math.cos(angle)*reach,lift,Math.sin(angle)*reach);
const towards=(a:V,b:V,t:number)=>a.clone().lerp(b,t);
const tint=(color:number,light=1)=>new THREE.Color(color).multiplyScalar(light);
const level=(tier:GroveTier,a:number,b:number,c:number)=>tier==='detail'?a:tier==='lane'?b:c;

/** One indexed mesh per plant material and tier, shared by all its instances. */
class Surface {
  private pos:number[]=[];
  private nrm:number[]=[];
  private uv:number[]=[];
  private colour:number[]=[];
  private flex:number[]=[];
  private indices:number[]=[];
  get count(){return this.flex.length;}
  vertex(p:V,n:V,u:number,t:number,c:THREE.Color,sway=0){
    this.pos.push(p.x,p.y,p.z);this.nrm.push(n.x,n.y,n.z);
    this.uv.push(u,t);this.colour.push(c.r,c.g,c.b);this.flex.push(sway);
  }
  strip(i:number,stride:number){
    this.indices.push(i,i+1,i+stride+1,i,i+stride+1,i+stride);
  }
  build(name:string){
    const geo=new THREE.BufferGeometry();
    geo.setAttribute('position',new THREE.Float32BufferAttribute(this.pos,3));
    geo.setAttribute('normal',new THREE.Float32BufferAttribute(this.nrm,3));
    geo.setAttribute('color',new THREE.Float32BufferAttribute(this.colour,3));
    geo.setAttribute('uv',new THREE.Float32BufferAttribute(this.uv,2));
    geo.setAttribute('sway',new THREE.Float32BufferAttribute(this.flex,1));
    geo.setIndex(this.indices);
    geo.name=name;geo.computeBoundingBox();geo.computeBoundingSphere();
    return geo;
  }
}

type Section=[position:V,radius:number];
/** Cut back corners of a limb with quadratic arcs. Keep the two end rings
 * fixed so the junction of each daughter branch stays inside the parent. */
function soften(path:Section[],steps:number):Section[]{
  const knots:Section[]=[path[0]];
  for(let i=1;i<path.length-1;i++){
    const [a,ra]=path[i-1],[b,rb]=path[i],[c,rc]=path[i+1];
    for(let k=0;k<steps;k++){
      const t=(k+.5)/steps;
      const left=.5*(1-t)**2,right=.5*t*t,middle=1-left-right;
      knots.push([a.clone().multiplyScalar(left).addScaledVector(b,middle).addScaledVector(c,right),
        left*ra+middle*rb+right*rc]);
    }
  }
  knots.push(path[path.length-1]);
  return knots;
}
/** Lobed cross sections carried along the centreline. Successive rings use the
 * previous radial direction so bark seams do not flip at bends. V is measured
 * along the path. The last ring closes down to a point inside the leaf sprays. */
function branch(mesh:Surface,knots:Section[],sides:number,phase:number,bark=0xffffff,irregularity=.12,ratio=1){
  const start=mesh.count,base=knots[0][1];
  const uRepeat=Math.max(1,Math.round(TAU*base/1.6)),scale=uRepeat/(TAU*base*ratio);
  let radial=phase%1>.5?v(1,0,0):v(0,0,1),length=0;
  knots.forEach(([p,r],i)=>{
    if(i>0)length+=p.distanceTo(knots[i-1][0]);
    const axis=knots[Math.min(i+1,knots.length-1)][0].clone().sub(knots[Math.max(0,i-1)][0]).normalize();
    if(Math.abs(radial.dot(axis))>.99)radial=Math.abs(axis.y)>.9?v(0,0,1):UP.clone();
    const side=axis.clone().cross(radial).normalize();
    radial=side.clone().cross(axis);
    const turn=phase+length*.55;
    for(let k=0;k<=sides;k++){
      const u=k/sides,theta=TAU*u+length*.24,fold=Math.sin(theta*5+turn)*.62+Math.cos(theta*3-turn)*.64+Math.sin(theta*9-phase)*.51;
      const ridge=1+irregularity*fold;
      const normal=radial.clone().multiplyScalar(Math.cos(theta)).addScaledVector(side,Math.sin(theta));
      const position=p.clone().addScaledVector(normal,r*ridge);
      const fade=i===0?.54:i===1?.85:1;
      mesh.vertex(position,normal,u*uRepeat+phase,length*scale+phase,tint(bark,fade*Math.max(.48,ridge*ridge)));
      if(i&&k)mesh.strip(start+(i-1)*(sides+1)+k-1,sides+1);
    }
  });
}

// Atlas windows are in quarters of the texture, UV origin at the lower left.
// The few-percent margin between instances is also kept on lower mip levels.
const PATCH={
  olive:[0,2,2],sage:[2,2,2],crown:[0,1,1],dense:[1,1,1],green:[2,1,1],straw:[3,1,1],
  reeds:[2,0,1],grain:[3,0,1],
} as const;
type Patch=keyof typeof PATCH;
/** Bend each spray into a slight arch. Sprays grow in world-space branch
 * directions and stay in place when the camera moves around them. */
function spray(mesh:Surface,id:Patch,root:V,stretch:V,turn:number,width:number,light:THREE.Color,
    arc:number,flex:number,steps=2,mirror=false){
  const [tileX,tileY,size]=PATCH[id],axis=stretch.clone().normalize();
  const right=(Math.abs(axis.y)>.95?v(1,0,0):UP.clone().cross(axis).normalize()).applyAxisAngle(axis,turn);
  const front=right.clone().cross(axis).normalize();
  const first=mesh.count;
  for(let j=0;j<=steps;j++){
    const t=j/steps,bend=Math.sin(t*Math.PI)*arc;
    const centre=root.clone().addScaledVector(stretch,t).addScaledVector(front,bend);
    if(id==='olive'||id==='sage')centre.y+=arc*(Math.sin(Math.PI*t)*.65-t*t*.64);
    const normal=front.clone().addScaledVector(axis,-arc*Math.PI*Math.cos(t*Math.PI)).normalize();
    const col=light.clone().multiplyScalar(.57+.64*t);
    for(let i=0;i<=1;i++){
      const side=i-.5;
      const p=centre.clone().addScaledVector(right,width*side);
      const n=normal.clone().addScaledVector(right,side*.75).normalize();
      mesh.vertex(p,n,(tileX+size*((mirror?1-i:i)*.978+.011))*.25,(tileY+size*(.024+.964*t))*.25,col,flex*t*t);
    }
    if(j)mesh.strip(first+(j-1)*2,2);
  }
}

function olive(wild:boolean,tier:GroveTier){
  const r=rng(wild?125312:7531),bark=new Surface(),leaves=new Surface();
  const cs=wild?.75:1,offset=wild?2.06:.18;
  const trunk:Section[]=[
    [v(0,-.30,0),.51*cs],[v(.025,.04,-.02),.47*cs],
    [v(.09,.31,.01),.385*cs],[v(.11,.68,.04),.32*cs],
    [v(-.015,1.06,.105),.29*cs],[v(-.05,1.28,.09),.30*cs],
    [v(.065,1.5,.015),.255*cs],[v(.14,1.65,0),.05*cs],
  ];
  const smooth=(path:Section[],n=2)=>tier==='detail'?soften(path,n):path;
  branch(bark,tier==='ridge'?[trunk[0],trunk[3],trunk[6]]:smooth(trunk),level(tier,25,11,5),1.43,0xfef8ef,.19);
  if(tier==='detail'){
    // Buttress roots pass back below ground within a metre of the stem.
    for(let i=0;i<8;i++){
      const angle=i*TAU/8+r()*.47,spread=(.66+r()*.36)*cs;
      branch(bark,smooth([[trunk[3][0].clone().add(radial(angle,.15*cs,.07)),.12*cs],
        [radial(angle+.17,.32*cs,.19),.178*cs],[radial(angle+.07,.51*cs,.035),.13*cs],
        [radial(angle,spread,-.155),.04*cs]]),8,r()*TAU,0xddd6c2,.125);
    }
  }
  // Bud positions are independent of the LOD. The silhouette survives swaps.
  const buds=rng(wild?11667:23174);
  const n=wild?5:6;
  for(let i=0;i<n;i++){
    const angle=offset+TAU*i/n+buds()*.49;
    const inside=i===0;
    const reach=inside?.57:(1.18+buds()*.48)*cs;
    const lift=inside?3.33:2.28+buds()*.59;
    const shoulder=trunk[4+i%3][0];
    const gain=lift-shoulder.y;
    const joint=radial(angle+.31,reach*.42,shoulder.y+gain*(.32+buds()*.2));
    const fork=radial(angle+.21,reach*.78,lift-gain*.34);
    const tip=radial(angle,reach,lift);
    const limb:Section[]=[[shoulder,.19*cs],[joint,.131*cs],[fork,.083*cs],[tip,.045*cs]];
    if(tier==='detail'){
      limb.splice(1,0,[towards(shoulder,joint,.6).add(radial(angle-.67,.12,-.065)),.173*cs]);
      limb.splice(3,0,[towards(joint,fork,.55).add(radial(angle+2.8,.066,.086)),.111*cs]);
    }
    branch(bark,tier==='ridge'?[[shoulder,.15],[tip,.052]]:smooth(limb),
      level(tier,10,6,3),angle,0xf7eee1,.13);
    if(tier==='detail'){
      const side=radial(angle-.22,reach*.83,lift-.39);
      const stub=side.clone().add(radial(angle-.9,.32,.11));
      branch(bark,smooth([[joint,.076],[side,.048],[stub,.009]],3),6,r()*TAU);
      for(let k=0;k<5;k++){
        const sprayTip=radial(angle-.8+(r()-.5)*1.65,(.54+r()*.52)*cs,.08+r()*.77);
        spray(leaves,'olive',k%2===0?stub:side,sprayTip,k*1.83,.9,tint(0xe9f7e1),.12,.036,2);
      }
    }
    for(let j=0;j<4;j++){
      const a=angle+(j-1.4)*.92+buds()*.34;
      const ex=tip.clone().add(radial(a,.33+buds()*.43,.04+buds()*.57+(j===3?.23:0)));
      const knee=towards(tip,ex,.56).add(radial(a-.77,.134,.024));
      if(tier==='ridge'){
        if(j<3||inside){
          const shoot=ex.clone().sub(fork).add(radial(a,.59,.78));
          spray(leaves,'crown',fork,shoot,j*1.9+angle,2.42*cs,tint(0xe1ece1,1.11),0,0,1,j%2===0);
        }
        continue;
      }
      if(tier==='lane'){
        branch(bark,[[tip,.05],[ex,.014]],3,r()*TAU);
        for(let m=0;m<2;m++){
          const shoot=ex.clone().sub(tip).add(radial(a-.5+1.4*m,.64,m===0?.28:.8));
          spray(leaves,'crown',tip,shoot,a+m*1.37,1.71*cs,tint(wild?0xf5edc3:0xf1f6de,1+r()*.31),.071,.032,2,m===1);
        }
        continue;
      }
      branch(bark,smooth([[tip,.054],[knee,.034],[ex,.015]],3),5,r()*TAU);
      for(let m=0;m<8;m++){
        const sweep=a+TAU*m/8+(r()-.5)*.65;
        const len=.61+r()*.46;
        const y=-.29+r()*.98+(m%3===0?.44:0);
        const twig=radial(sweep,len*cs,y);
        const begin=m%3===0?knee:ex;
        const shoot=begin.clone().addScaledVector(twig,.25);
        branch(bark,[[begin,.015],[shoot,.006]],3,r()*TAU);
        const exposure=1.07+r()*.56;
        const c=tint(wild?0xf2e6c2:r()>.68?0xfaf3cd:0xe1ece1,exposure);
        spray(leaves,'olive',begin,twig,r()*TAU,(.81+r()*.37)*cs,c,.054+r()*.137,.024+r()*.038,3,r()>.5);
      }
    }
  }
  return {bark:bark.build('olive-wood-'+tier),leaves:leaves.build('olive-buds-'+tier)};
}

/** Phoenix-like crown. Each feather follows a curved rachis. Older fronds
 * start lower, droop progressively and have a muted straw tint. */
function palm(tier:GroveTier){
  const bark=new Surface(),leaves=new Surface(),r=rng(724516);
  const knots:Section[]=[];
  const rings=level(tier,32,12,5);
  for(let i=0;i<=rings;i++){
    const t=i/rings,h=-.28+7.45*t;
    const base=.19+.13*Math.exp(-t*25)+.059*Math.pow(t,8);
    knots.push([v(.51*Math.sin(t*1.98),h,.31*t),base*(i%2?.992:1.014)]);
  }
  branch(bark,knots,level(tier,16,8,4),.35,0xe7decb,.037,2);
  const top=knots[rings][0];
  if(tier!=='ridge'){
    for(let i=0;i<level(tier,46,14,0);i++){
      const a=i*2.39996;
      const p=top.clone().add(radial(a,.15,-.19-i*(tier==='detail'?.025:.077)));
      branch(bark,[[p,.095],[p.clone().add(radial(a,.14,.17)),.078],
        [p.clone().add(radial(a,.19,.26)),.038]],tier==='detail'?6:3,r()*TAU,0xc5b69a,.052,2);
    }
  }
  const count=level(tier,40,29,16),steps=level(tier,8,5,3),sections=tier==='detail'?2:1;
  const f=rng(4488);
  for(let i=0;i<count;i++){
    const phase=i/(count-1),a=i*2.39996+.39*f(),reach=(1.1+2.03*Math.sin(phase*2.74))*(.92+f()*.21),
      up=2.98-2.03*phase+f()*.62,down=1.08+phase*2.21+f()*.36;
    const lateral=radial(a+Math.PI/2,1,0),origin=top.clone().add(radial(a,.11,.13-.67*phase));
    const bank=(f()-.5)*.71,curve=(f()-.5)*.69,width=(1.15+f()*.46)*(tier==='ridge'?1.33:1);
    const color=phase>.82?tint(0xffca7a,.83):tint(phase>.65?0xdbde95:0xeaf3d9,.84+f()*.29);
    const first=leaves.count;
    for(let j=0;j<=steps;j++){
      const t=j/steps;
      const p=origin.clone().add(radial(a,t*reach,t*up-t*t*down)).addScaledVector(lateral,curve*t*t);
      const direction=radial(a,reach,up-2*down*t).normalize();
      if(tier==='detail'&&j<steps/2){
        const u=t+1/steps;
        const next=origin.clone().add(radial(a,u*reach,u*up-u*u*down)).addScaledVector(lateral,curve*u*u);
        branch(bark,[[p,.048-.047*t],[next,.048-.047*u]],4,i*.13,0xc4c396);
      }
      for(let k=0;k<=sections;k++){
        const u=k/sections,s=u-.5;
        const side=lateral.clone().applyAxisAngle(direction,bank+Math.sin(t*3)*.21);
        const normal=side.clone().cross(direction).normalize();
        const point=p.clone().addScaledVector(side,width*s).addScaledVector(normal,-.29*Math.abs(s));
        const n=normal.clone().addScaledVector(side,s*1.6).normalize();
        leaves.vertex(point,n,.006+.487*t,.004+.242*u,color.clone().multiplyScalar(.43+.84*t),t*t*.116);
        if(k&&j)leaves.strip(first+(j-1)*(sections+1)+k-1,sections+1);
      }
    }
  }
  return {bark:bark.build('palm-wood-'+tier),leaves:leaves.build('palm-fronds-'+tier)};
}

export function treeMeshes(kind:TreeKind,tier:GroveTier){
  return kind==='palm'?palm(tier):olive(kind==='wild',tier);
}
export function smallPlant(kind:Understory,tier:Exclude<GroveTier,'ridge'>){
  const blades=new Surface(),r=rng(58340),detail=tier==='detail';
  if(kind==='bush'){
    const n=detail?22:5;
    for(let i=0;i<n;i++){
      const a=i*2.39996,reach=.21+r()*.42,rise=.36+r()*.53;
      const root=radial(a,.082,-.122);
      const light=tint(i%2===0?0xe7f1dc:0xdfd392,.81+r()*.24);
      spray(blades,detail?'sage':'dense',root,radial(a,reach,rise),a*.43,.68+r()*.31,light,.09,.032,detail?3:1,r()>.5);
    }
  }else if(kind==='reed'){
    for(let i=0;i<(detail?8:3);i++){
      const a=i*2.39996;
      spray(blades,'reeds',radial(a,.14,-.155),radial(a,.23,1.24+r()*.52),a,.99,
        tint(0xe3eee0,.79+r()*.36),.04,.106,detail?4:1,r()>.5);
    }
  }else{
    for(let i=0;i<(detail?5:2);i++){
      const a=i*2.39996,low=kind==='herb';
      const patch=low?'green':i%2===0?'straw':'grain';
      spray(blades,patch,radial(a,.05,-.064),radial(a,.089,(low?.28:.49)*(.82+r()*.46)),a,.48,
        tint(low?0xbac598:0xe7d69b,.87+r()*.28),.022,.043,detail?2:1,r()>.5);
    }
  }
  return blades.build(kind+'-'+tier);
}
