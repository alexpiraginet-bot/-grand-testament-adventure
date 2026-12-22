import * as THREE from 'three/webgpu';
import {rng} from './world-layout.ts';
import {Faces,material,tint,type V} from './village-geometry.ts';
import {sweep,soften} from './quarter-curves.ts';
import {facadePoint} from './quarter-masonry.ts';
import {renderedGroundHeight} from './village-house-placement.ts';
import type {Terrain} from './terrain.ts';
import {GATE_WIDTH,type Dwelling} from './dwelling-plan.ts';
import type {HouseMaps} from './facade-materials.ts';
import type {QuarterKit} from './quarter-kit.ts';

// Five lobes, a cordate base and serrated margin. The two folded halves of
// each leaf use the same mask. Veins branch outwards from the petiole.
function foliage(small:boolean){
  const n=small?64:128,pixels=new Uint8ClampedArray(n*n*4);
  const rand=rng(83672);
  const half=[[0,.168],[.144,.065],[.332,.031],[.387,.142],[.434,.296],[.308,.379],
    [.461,.408],[.49,.536],[.49,.727],[.344,.683],[.195,.632],[.235,.774],[.115,.826],[0,.989]];
  const points=half.concat(half.slice(1,-1).reverse().map(([x,y])=>[-x,y]));
  const vein=new Float32Array(n*n);
  const trace=(a:number,b:number,x:number,y:number,strength:number)=>{
    const length=Math.ceil(n*Math.hypot(x-a,y-b)*2);
    for(let i=0;i<=length;i++){
      const t=i/length;
      const k=Math.floor(n*(b+(y-b)*t))*n+Math.floor(n*(.5+a+(x-a)*t));
      vein[k]=Math.max(vein[k],strength*(1-t*.64));
    }
  };
  trace(0,.14,0,.97,1);
  for(const s of [-1,1]){
    for(const [dx,dy] of [[.34,.032],[.435,.29],[.49,.712],[.224,.771]]){
      trace(0,.16,s*dx,dy,.836);
      for(const t of [.29,.48,.67,.86]){
        const a=s*t*dx,b=.16+t*(dy-.16);
        trace(a,b,a+s*.019,b+.128,.39);
        trace(a,b,a+s*.077,b-.026,.445);
      }
    }
  }
  for(let j=0;j<n;j++)for(let i=0;i<n;i++){
    const k=j*n+i;
    const x=(i+.5)/n-.5,y=(j+.5)/n;
    const u=x+Math.sin(87*y+3.68)*.012+Math.sin(199*y)*.009;
    const v=y+Math.sin(87*x)*.011+Math.sin(152*x)*.007;
    let inside=false;
    for(let a=0,b=points.length-1;a<points.length;b=a++){
      const [px,py]=points[a],[qx,qy]=points[b];
      if((py>v)!==(qy>v)&&u<px+(qx-px)*(v-py)/(qy-py))inside=!inside;
    }
    const zonal=.087*Math.cos(x*31+y*12)+.078*Math.sin(x*69-y*44)+.026*Math.cos(x*148+y*100);
    const light=(.77+zonal+.144*rand()+.33*vein[k]+.16*y);
    pixels[k*4]=238*light+24*vein[k];
    pixels[k*4+1]=251*light;
    pixels[k*4+2]=212*light;
    pixels[k*4+3]=inside?255:0;
  }
  const map=new THREE.DataTexture(new Uint8Array(pixels.buffer),n,n);
  map.colorSpace=THREE.SRGBColorSpace;map.needsUpdate=true;map.generateMipmaps=true;
  map.minFilter=THREE.LinearMipmapLinearFilter;map.magFilter=THREE.LinearFilter;
  map.name='Parreira / folha lobada';map.anisotropy=small?2:4;
  return new THREE.MeshStandardMaterial({map,side:THREE.DoubleSide,vertexColors:true,
    alphaTest:.48,roughness:.82});
}

function arbor(small:boolean){
  const wood=new Faces(.68),leaves=new Faces(),r=rng(84181);
  const timber=tint(0xbb9167,1.42),bark=tint(0x967458,1.31),twig=tint(0xb0a470,1.14);
  const poles:V[]=[[0,-.20,.082],[.071,.319,.092],[-.014,.706,.104],[-.083,.981,.083],
    [.035,1.269,.102],[.058,1.634,.107],[.008,1.724,.087],[-.065,1.998,.13],[.065,2.152,.184],[.007,2.321,.229]];
  sweep(wood,poles,(t,a)=>.058-.027*t+.0048*Math.sin(2*a+11*t)+.003*Math.cos(37*t-a),
    bark,small?19:34,small?6:8);
  for(let i=1;i<7;i++){
    const [x,y,z]=poles[i];
    wood.pole([x,y,z],[x+Math.sin(i*7.8)*.089,y+r()*.194,z+.017],.022,bark,5,.35);
  }
  for(const x of [-1.27,0,1.27]){
    wood.pole([x,2.262,-.069],[x,2.259,.471],.037,timber,6);
    wood.pole([x,2.002,.025],[x,2.236,.354],.031,timber,5);
  }
  for(const z of [.153,.411])wood.pole([-1.54,2.306,z],[1.591,2.304,z+.018],.039,timber,7);
  const tones=[0x405c37,0x62743d,0x707e48,0x455431,0x727e44,0x858b52,0x475736];
  const leaf=(a:V,orientation:number,length:number)=>{
    const sa=Math.sin(orientation),ca=Math.cos(orientation);
    const depth=(r()-.33)*1.19,co=Math.sqrt(1-depth*depth);
    const edgeBend=.16+r()*.251;
    const hue=tint(tones[Math.floor(r()*tones.length)],.79+r()*.72);
    const at=(u:number,v:number):V=>[
      a[0]+length*(u*ca-v*sa*co),a[1]+length*(u*sa+v*ca*co),
      a[2]+length*(v*depth-Math.abs(u)*edgeBend),
    ];
    leaves.quad(at(-.5,0),at(0,0),at(0,1),at(-.5,1),hue,.5,1,0,0,[.72,.76,1.24,1.14]);
    leaves.quad(at(0,0),at(.5,0),at(.5,1),at(0,1),hue,.5,1,.5,0,[.76,.67,1.08,1.24]);
  };
  for(const side of [-1,1]){
    let anchor=poles.at(-1)!;
    for(let j=0;j<8;j++){
      const x=side*(.112+j*.19),z=.26+r()*.157;
      const end:V=[x,2.34+.048*Math.sin(7.93*x),z];
      wood.pole(anchor,end,.031-j*.0029,bark,5,.81);
      anchor=end;
      const droop=(j===2||j===7)?.317+r()*.203:.138*r();
      const target:V=[x+side*(r()-.36)*.29,2.33-droop,.406+.212*r()];
      wood.pole(end,target,.011,twig,4,.32);
      const shoot:V=[x+side*(r()-.19)*.38,2.406+.243*r(),.182+r()*.42];
      wood.pole(end,shoot,.008,twig,4,.31);
      for(const [to,dir] of [[target,Math.PI],[shoot,0]] as const){
        const num=small?4:8;
        for(let k=0;k<num;k++){
          const f=k/num;
          const base:V=[x+(to[0]-x)*f,end[1]+(to[1]-end[1])*f,z+(to[2]-z)*f+.036];
          const length=(small?.198:.159)+r()*.115;
          const turn=dir+(r()-.5)*4.72;
          // The tips fan sideways under their own weight. Only occasional
          // young leaves stay upright along the latest shoots.
          leaf(base,Math.abs(turn)<1&&k%4?turn+(turn<0?-1:1)*1.19:turn,length);
        }
      }
      if((j===1&&side<0)||j===5){
        const point:V=[x+.071,2.134,z+.069];
        wood.pole(end,point,.006,twig,4);
        for(let i=0;i<(small?8:14);i++){
          const h=i/14,rad=.041*(1-h),a=i*2.39996,xx=point[0]+Math.sin(a)*rad,zz=point[2]+Math.cos(a)*rad;
          wood.lathe(xx,point[1]+.081-h*.133,zz,[[.003,-.024],[.023,-.008],[.021,.014],[.003,.025]],
            tint(i%2?0x756177:0x523e58,1.34),small?4:5);
        }
      }
    }
  }
  return {stems:soften(wood.geometry()),leaves:leaves.geometry()};
}

// Stems reach the actual street grade. The rails are bracketed to masonry,
// so there are no unsupported legs or new obstacles in the walking lane.
export function vines(kit:QuarterKit,terrain:Terrain,homes:Dwelling[],maps:HouseMaps,small:boolean){
  const model=arbor(small);
  const stems=kit.register('Parreiras / ramos e espaldeiras',model.stems,material(maps.wood,.74),27,90);
  const leaves=kit.register('Parreiras / folhas',model.leaves,foliage(small),27,90);
  const blade=model.leaves.getAttribute('position'),r=rng(119836);
  const mounts:{id:number;side:number;x:number;y:number;z:number}[]=[];
  for(const h of homes){
    const b=h.plan,w=b.w/2,d=b.d/2;
    const height=h.walls.find(p=>p.z===h.gate.z)!.top;
    const mount=(side:number,x:number,z:number,sx:number)=>{
      const pose=facadePoint(b,x,0,z,side*Math.PI/2);
      pose.y=renderedGroundHeight(terrain,pose.x,pose.z);
      const sy=(b.y+height-.109-pose.y)/2.306;
      const sz=.752+r()*.379;
      if(side===0){
        // Trim the span on steep streets where a low tendril could reach
        // into the doorway. Keep the same scale for rails and leaves.
        const allowed=Math.abs(x-h.gate.x)-GATE_WIDTH/2-.015;
        const towards=Math.sign(h.gate.x-x);
        for(let i=0;i<blade.count;i++){
          if(pose.y+sy*blade.getY(i)>=b.y+1.94)continue;
          const reach=blade.getX(i)*towards;
          if(reach*sx>allowed)sx=allowed/reach;
        }
      }
      mounts.push({id:h.id,side,x:pose.x,y:pose.y,z:pose.z});
      stems.at(pose,tint(0xfff2d5,1.17),sx,sy,sz);
      const color=[0xe8e6bc,0xe4f4cd,0xffdb9c,0xf4fadc][Math.floor(r()*4)];
      leaves.at(pose,tint(color,1.154),sx,sy,sz);
    };
    if(h.id===5){mount(0,-2.305,d,.929);continue;}
    if(h.id===44){mount(1,w,.278,1.143);continue;}
    if(h.id===46){mount(-1,-w,.607,.975);continue;}
    if(h.id===7){mount(0,1.929,d,.883);continue;}
    if(r()<.71||h.id%9===0&&b.z>=14)continue;
    const sign=r()<.5?-1:1;
    if(r()<.61){
      mount(sign,sign*w,(r()-.5)*(d*.71),.737+r()*.47);
    }else{
      const room=w-sign*h.gate.x;
      if(room<3.2)continue;
      const x=h.gate.x+sign*(1.25+(room-1.25)*.403);
      const crossing=h.openings.some(o=>o.z===h.gate.z&&Math.abs(o.x-x)<o.width/2+.2);
      if(!crossing)mount(0,x,d,Math.min(1.125,(room-1.011)*.329));
    }
  }
  return mounts;
}
