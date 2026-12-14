import * as THREE from 'three/webgpu';
import {block,Faces,tint,type V} from './village-geometry.ts';
import {rng} from './world-layout.ts';
import {sweep} from './quarter-curves.ts';
import {provisions} from './quarter-goods.ts';
import type {stock} from './interiores-layout.ts';

const tau=Math.PI*2;
const oak=tint(0xe3bb8f,1.56),olive=tint(0xf1dbc1,1.8),dark=tint(0x5d3f2f);
const flax=tint(0xf7c785,1.54),madder=tint(0xa15039,1.71),ivory=tint(0xffedc9,1.62);

export function wallShelf(){
  const f=new Faces(.88);
  // Projected depth includes the lip and the heads of the retaining pegs.
  f.box(block(0,-.022,.123,.996,.044,.222),oak,.63,1);
  f.box(block(0,-.022,.235,.994,.024,.013),olive,.72,.86);
  for(const s of [-1,1]){
    const x=s*.385;
    f.box(block(x,-.151,.038,.048,.252,.049),oak,.54,.74,true);
    f.pole([x,-.24,.052],[x,-.052,.207],.025,olive,7,.95);
    f.pole([x,-.033,.217],[x,-.033,.247],.009,dark,7);
    f.pole([x,-.092,.057],[x,-.092,.071],.012,dark,7);
  }
  return f.geometry();
}

/** Reuse market contents, with separate spacing between the three baskets
 * on the narrow ledge. Keep the shape of each vessel round. */
export function shelfGoods(kind:typeof stock[number]){
  const g=provisions(kind,true),p=g.getAttribute('position');
  const size=kind==='potter'?.42:kind==='grains'?.327:.29;
  const spread=kind==='potter'?.052:.128;
  g.computeBoundingBox();
  const center=g.boundingBox!.getCenter(new THREE.Vector3());
  const bottom=g.boundingBox!.min.y;
  for(let i=0;i<p.count;i++){
    const x=p.getX(i),column=x<-.333?-1:x>.333?1:0;
    p.setXYZ(i,x*size+column*spread,(p.getY(i)-bottom)*size,.123+(p.getZ(i)-center.z)*size);
  }
  g.computeBoundingBox();g.computeBoundingSphere();
  return g;
}

export function pins(){
  const f=new Faces(.76);
  for(const s of [-1,1]){
    const x=s*.478;
    f.pole([x,-.007,.011],[x,.002,.143],.018,olive,7,.83);
    f.pole([x,-.094,.017],[x,-.018,.076],.012,oak,5);
  }
  f.pole([-.568,0,.081],[.568,.002,.081],.017,oak,8,.82);
  return f.geometry();
}

/** Drying lines. A seed head, strings of garlic and date-like fruits and
 * two bunches of narrow leaves hang from the same timber pegs. */
export function dryingRack(mobile:boolean){
  const f=new Faces(.43),r=rng(2668);
  const twine=tint(0xe7bd81),stem=tint(0xab8a3f),shadow=tint(0x563d27);
  const greens=[0x636535,0x949755,0xa6a15a,0x757842,0x9b9157];
  function tie(x:number,y:number,z:number){
    f.pole([x,.016,z-.016],[x,y,z],.0054,twine,4);
    for(let j=0;j<3;j++)f.lathe(x,y-.004*j,z,[[.026,0,.52],[.028,.004],[.026,.008]],twine,6);
  }
  for(const [j,x] of [-.412,-.228,-.006,.205,.398].entries()){
    const h=-.122-r()*.081,z=.097+.014*r();
    tie(x,h,z);
    if(j===0||j===2||j===4){
      const count=mobile?7:10;
      for(let i=0;i<count;i++){
        const dx=(r()-.5)*.147,dz=(r()-.5)*.081;
        const X=x+dx,Y=h-.28-r()*.198,Z=z+dz;
        f.pole([x-dx*.15,h+.069,z-dz*.11],[X,Y,Z],.0037,stem,3,.65);
        const top=[X,Y,Z] as V;
        const color=tint(greens[Math.floor(r()*greens.length)],1.27);
        for(let k=0;k<5;k++){
          const u=.24+k*.161,A=r()*tau;
          const start=[x+dx*u,h+(Y-h)*u,z+dz*u] as V;
          const side=k%2===0?1:-1;
          const width=j===2?.009:.016,length=.05+r()*.036;
          const middle=[start[0]+side*.021,start[1]-length*.37,start[2]+.013*Math.sin(A)] as V;
          const end=[middle[0]+side*.016,start[1]-length,middle[2]-.021*Math.cos(A)] as V;
          const edge:V=[middle[0]-width,middle[1]-.002,middle[2]+.006];
          const far:V=[middle[0]+width,middle[1]+.002,middle[2]-.006];
          if(j===2){
            f.pole(start,end,.0074,tint(0xe6b25a,1.04+r()*.37),4,.27);
          }else f.quad(start,edge,end,far,color,.032,.081,0,k*.021,[.61,.97,.77,1]);
        }
        if(j===2)f.pole(top,[X,Y-.046,Z],.004,flax,3,.25);
      }
    }else{
      const onion=j===1;
      const count=onion?9:13;
      const length=onion?.364:.31;
      f.pole([x,h,z],[x,h-length,z],.008,shadow,4);
      for(let i=0;i<count;i++){
        const a=i*2.399,d=.033+.006*Math.sin(i);
        const cx=x+Math.sin(a)*d,cy=h-.023-i*length/count,cz=z+d*Math.cos(a);
        const col=onion?tint(i%2?0xe4c185:0xf4dca5,1.16):tint(i%2?0xac6537:0x933c27,1.37);
        const radius=(onion?.033:.024)*(.86+r()*.28);
        f.pole([x,cy+.025,z],[cx,cy,cz],.0048,stem,4);
        f.lathe(cx,cy,cz,[[.001,-radius,.46],[radius*.76,-radius*.72,.8],
          [radius,.002],[radius*.75,radius*.68,.97],[radius*.27,radius*1.25,.76],[.003,radius*1.58,.6]],col,mobile?5:7);
      }
    }
  }
  return f.geometry();
}

export function sleepingMat(mobile:boolean){
  const f=new Faces(.38),r=rng(920);
  const straw=tint(0xe2b777,1.56),brown=tint(0x775339,1.23),rust=tint(0x973b28,1.78);
  // A low, gathered perimeter keeps the fringe inside the smallest room.
  f.box(block(0,.018,0,1.22,.026,1.571),straw,.62,1);
  const bands=[-.786,-.755,-.72,-.694,-.612,-.596,-.48,.48,.596,.612,.694,.72,.755,.786];
  const rows=[brown,ivory,madder,rust,ivory,brown,straw,brown,ivory,rust,madder,ivory,brown];
  const w=[-.61,-.568,-.543,-.51,.51,.543,.568,.61];
  const bed=(x:number,z:number):V=>[x,.033+.002*Math.sin(27*x+z*4),z];
  for(let i=1;i<w.length;i++)for(let j=1;j<bands.length;j++){
    const a=w[i-1],b=w[i],z=bands[j-1],Z=bands[j];
    const col=i===2||i===6?brown:i===3||i===5?ivory:rows[j-1];
    f.quad(bed(a,Z),bed(b,Z),bed(b,z),bed(a,z),col,b-a,Z-z,a,-Z);
  }
  for(const s of [-1,1])for(let j=0;j<38;j++){
    const x=(j-19)*.0319;
    f.quad([x,.029,s*.784],[x+.019,.029,s*.784],[x+.021,.009,s*(.813+r()*.026)],
      [x-.003,.011,s*(.813+r()*.026)],j%4?flax:ivory,.022,.047);
  }
  // Rolled linen bolster, gathered at each end.
  const ends=[-.533,-.502,-.482,-.461,-.411,-.21,0,.21,.411,.461,.482,.502,.533];
  const radii=[.009,.059,.047,.086,.115,.123,.118,.126,.114,.086,.047,.059,.009];
  const bolster=(i:number,a:number):V=>{
    const radius=radii[i]*(1+.026*Math.cos(a*7+ends[i]*9)+.017*Math.sin(a*3));
    return [ends[i],.133+Math.cos(a)*radius*.765,-.513-Math.sin(a)*radius];
  };
  for(let i=1;i<ends.length;i++)for(let k=0;k<13;k++){
    const a=tau*k/13,b=tau*(k+1)/13;
    const dye=i===2||i===11?brown:i===4||i===9?madder:ivory;
    f.quad(bolster(i-1,a),bolster(i,a),bolster(i,b),bolster(i-1,b),dye,
      ends[i]-ends[i-1],.055,ends[i-1],k*.055);
  }
  // A folded wool cover, loose enough to catch side light.
  const nx=mobile?9:16;
  const fold=(u:number,v:number):V=>[
    -.421+u*.98-.071*v+.006*Math.sin(13*v+3*u),
    .063+.007*Math.sin(3*v+19*u)+.008*Math.cos(6*v-u*7)+.009*Math.sin(29*u)+.008*Math.sin(v*21-u),
    -.19+v*.724+.009*Math.sin(16*u)+.054*u,
  ];
  const row=[0,.048,.08,.18,.29,.44,.58,.71,.747,.77,.808,.848,.897,.965,1];
  const trim=[brown,rust,flax,rust,rust,madder,madder,ivory,brown,madder,ivory,rust,rust,brown];
  const hem=(a:V,b:V,color:THREE.Color)=>{
    f.quad(a,b,[b[0],.037,b[2]],[a[0],.037,a[2]],color,.06,.029,0,0,[.84,.84,.51,.51]);
  };
  for(let i=0;i<nx;i++)for(let j=1;j<row.length;j++){
    const u=i/nx,U=(i+1)/nx,v=row[j-1],V=row[j];
    const a=fold(u,V),b=fold(U,V),c=fold(U,v),d=fold(u,v);
    const col=i===0||i===nx-1?madder:trim[j-1];
    f.quad(a,b,c,d,col,U-u,.72*(V-v),u,-V*.72);
    if(i===0)hem(d,a,col);
    if(i===nx-1)hem(b,c,col);
    if(j===1)hem(c,d,col);
    if(j===row.length-1)hem(a,b,col);
  }
  return f.geometry();
}

/** A shallow coiled winnowing tray and a hank of fibre. Each course turns
 * into the rim and the radial stitch runs over the raised centre of a coil. */
export function winnowingTray(mobile:boolean){
  const f=new Faces(.32),seed=rng(691);
  const straw=tint(0xe2b06c,1.75),rope=tint(0xc39c66,1.33),rush=tint(0x814524,1.43);
  const cx=-.142,cy=-.391,R=.266,levels=mobile?13:17,n=mobile?18:30;
  const point=(u:number,a:number,v:number):V=>{
    const r=Math.max(.0005,u*R);
    return [cx+r*Math.sin(a),cy+r*Math.cos(a),.056+.063*u**3+v];
  };
  for(let i=0;i<levels;i++){
    const u=i/levels,U=(i+1)/levels,mid=(u+U)/2;
    const dyed=i===3||i===4||i===levels-4||i===levels-2;
    for(let k=0;k<n;k++){
      const a=tau*k/n,b=tau*(k+1)/n;
      const base=dyed?rush:i%3===0?flax:straw;
      const col=base.clone().multiplyScalar(.81+seed()*.29);
      for(const [s,t,x,y] of [[u,mid,0,.006],[mid,U,.006,0]]){
        f.quad(point(s,a,x),point(s,b,x),point(t,b,y),point(t,a,y),col,
          Math.PI*R*(s+t)/n,R*(t-s),a*R,s*R,[.88,.94,1,.94]);
      }
      if(i>2&&k%2===0){
        const offset=i*.0035;
        f.quad(point(u,a+offset,.004),point(u,a+offset+.024,.004),
          point(U,a+offset+.034,.008),point(U,a+offset+.012,.008),ivory,.007,.017);
      }
    }
  }
  for(const side of [-1,1])f.pole([cx+side*.08,cy+.252,.112],[cx,0,.093],.0054,rope,4);
  for(let i=0;i<5;i++){
    const path:V[]=[];
    for(let j=0;j<=16;j++){
      const a=tau*j/16+i*.31;
      path.push([.301+(.115+i*.007)*Math.sin(a)+.013*Math.sin(3*a+i*.26),
        -.327+(.224+i*.016)*Math.cos(a),.087+i*.014+.012*Math.cos(2*a+i)]);
    }
    sweep(f,path,()=>.0082,i%2?rope:flax,mobile?20:32,mobile?4:5);
  }
  for(let k=0;k<4;k++)f.pole([.288+k*.011,.014,.079],[.293+k*.011,-.126,.159],.0065,rush,5);
  return f.geometry();
}
