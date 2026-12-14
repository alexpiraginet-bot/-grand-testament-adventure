import * as THREE from 'three/webgpu';
import type {HouseMaps} from './facade-materials.ts';
import type {Vec2} from './missions.ts';
import {soften,sweep} from './quarter-curves.ts';
import {bufferBytes} from './quarter-lod.ts';
import {Faces,material,tint,type V} from './village-geometry.ts';
import {rng} from './world-layout.ts';
import {BRACE_HALF,HAND_POST,LEAN,RAIL_BURY,RAIL_HALF,RAIL_RADIUS,RUNG_HALF,RUNG_RADIUS,
  WALL_GAP,rung,type RoofLadder} from './roof-access.ts';

const sides=[-1,1];
const stock=3.6;
const bark=tint(0xe0b489,1.58),cut=tint(0xffd4a0,2.13),honey=tint(0xefc699,1.74);
const fibre=tint(0xffe1ab,3.34),twist=tint(0xffd688,2.48),split=tint(0x573522);
type Section=readonly [distance:number,radius:number,gain:number];
type Axis=(u:number,h:number,v:number)=>V;

// The existing rough wood runs along V. Keep it lengthwise even on the treads.
// A slightly irregular cross-section and short bevels leave the cut faces flat.
function turn(f:Faces,axis:Axis,profile:Section[],color:THREE.Color,n:number,phase:number,
  cord=false,polish=false){
  const step=2*Math.PI/n;
  const rings=profile.map(([h,r])=>Array.from({length:n},(_,i)=>{
    const a=(i+.5)*step;
    const k=cord||polish?1:1+.041*Math.cos(3*a+phase*11)+.027*Math.sin(2*a-h*4);
    return axis(r*k*Math.cos(a),h,r*k*Math.sin(a));
  }));
  for(let j=1;j<rings.length;j++){
    const [h,r,g]=profile[j-1],[H,,G]=profile[j],lo=rings[j-1],hi=rings[j];
    for(let i=0;i<n;i++){
      const k=(i+1)%n;
      const width=step*r;
      if(cord){
        f.quad(lo[i],hi[i],hi[k],lo[k],color,H-h,width,phase+h,i*width,[g,G,G,g]);
        continue;
      }
      const side=.966+.062*Math.sin((i+.5)*step*3+phase*11);
      const gain=(a:number,x:number,b:number)=>{
        if(!polish)return b*side;
        const foot=Math.max(0,Math.min(1,(.325-Math.abs(x))*7));
        const wear=Math.max(0,-Math.cos((a+.5)*step));
        return b*side*(1+foot*(.09+.54*wear));
      };
      f.quad(lo[k],lo[i],hi[i],hi[k],color,width,H-h,phase-(i+1)*width,h+phase,
        [gain(k,h,g),gain(i,h,g),gain(i,H,G),gain(k,H,G)]);
    }
  }
  if(cord)return;
  for(const ring of [rings[0],rings.at(-1)!.slice().reverse()]){
    for(let i=0,k=n-1;i<k-1;i++,k--){
      f.quad(ring[i],ring[i+1],ring[k-1],ring[k],cut,.035,.072,phase+.018*i,.17,
        [.69,1.03,.93,.62]);
    }
  }
}

function rails(mobile:boolean){
  const f=new Faces(.62),r=RAIL_RADIUS;
  for(const s of sides){
    const x=s*RAIL_HALF;
    const along:Axis=(u,h,v)=>[x+u-.0028*Math.sin(Math.PI*h/stock)*s,h,v];
    turn(f,along,[
      [0,r*.95,.26],[.046,r*1.05,.4],[.157,r*1.07,.64],[.33,r,1],
      [.82,r*.984,1.02],[1.18,r,1],[1.65,r*.98,1.06],[2.1,r,1.01],
      [2.57,r*1.008,.98],[3.07,r*.991,1],[stock,r*.98,.58],
    ],bark,mobile?8:12,.29*s);
  }
  return soften(f.geometry());
}

// The rungs pass through the stiles. Two turns under the joint and an oblique
// binding across it seat the wood. The light bands catch the sun on each crest.
function binding(f:Faces,x:number,mobile:boolean){
  const along:Axis=(u,h,v)=>[x+u,h,v+h*LEAN];
  const band:Section[]=mobile?
    [[-.066,.042,.29],[-.056,.056,1.14],[-.042,.055,.88],[-.032,.049,.19],
     [.035,.049,.22],[.052,.054,1.12],[.063,.042,.31]]:
    [[-.067,.043,.19],[-.061,.053,1.15],[-.054,.054,.87],[-.051,.049,.41],
     [-.045,.055,1.06],[-.038,.053,.87],[-.034,.048,.21],[.033,.048,.17],
     [.039,.052,.92],[.046,.053,1.2],[.052,.043,.26]];
  turn(f,along,band,fibre,mobile?8:10,.36+.06*x,true);
  for(const side of sides){
    const path:V[]=[];
    for(let j=0;j<=4;j++){
      const t=j/4,a=(t-.5)*2.32;
      path.push(along(Math.sign(x)*.048*Math.sin(a),-.056+.102*t,side*.054*Math.cos(a)));
    }
    sweep(f,path,()=>.0078,side<0?fibre:twist,mobile?4:6,mobile?3:5);
  }
}

function tread(mobile:boolean){
  const f=new Faces(.49),n=mobile?8:12,r=RUNG_RADIUS;
  const across:Axis=(u,h,v)=>[h,-u/Math.cos(Math.PI/n),v];
  turn(f,across,[
    [-RUNG_HALF,r*.81,.93],[-RUNG_HALF+.007,r,.89],[-RAIL_HALF,r,.34],
    [-.308,r,.87],[-.167,r,1],[.121,r,1.07],[.304,r,.94],
    [RAIL_HALF,r,.37],[RUNG_HALF-.01,r,.88],[RUNG_HALF-.003,r*.83,1],
  ],honey,n,.447,false,true);
  for(const side of sides)binding(f,RAIL_HALF*side,mobile);
  return soften(f.geometry());
}

// Above the last tread the two handles stand upright. The broad timber behind
// the rails bears on the stone parapet, just below the player's landing plane.
const braceZ=WALL_GAP-.058,braceY=-.12;
function crown(mobile:boolean){
  const f=new Faces(.55),r=RAIL_RADIUS;
  const width=BRACE_HALF;
  turn(f,(u,h,v)=>[h,braceY-u*.72,braceZ+v],
    [[-width,.068,.75],[-width+.01,.082,.9],[-RAIL_HALF,.083,.57],[-.251,.081,.93],
     [.21,.08,.92],[RAIL_HALF,.083,.56],[width-.012,.082,.83],[width,.069,.98]],
    bark,mobile?8:10,.362);
  for(const s of sides){
    const x=s*RAIL_HALF;
    const along:Axis=(u,h,v)=>[x+u,h,v];
    turn(f,along,[
      [-.026,r*.98,.45],[.063,r,.75],[.127,r,1],[.371,r*.97,1.27],[.684,r*.944,1.21],
      [.788,r,.86],[.855,r*.98,.85],[HAND_POST-.027,r*.95,1.05],[HAND_POST,r*.77,1.21],
    ],bark,mobile?8:12,.69*s);
    // End checking and a narrow patch of raised bark, on opposite sides.
    const top=HAND_POST+.0006;
    f.quad([x-.028,top,.006],[x-.015,top,.01],[x+.017,top,-.015],[x-.016,top,-.004],
      split,.011,.042);
    f.quad([x-.002,.114,-.043],[x-.008,.207,-.049],[x+.004,.221,-.048],[x+.006,.168,-.044],
      cut,.015,.092,.31,.108,[.4,.8,1,.58]);
    // Hide the end of the whipping under the last turn.
    for(let i=0;i<(mobile?2:3);i++){
      const h=.796+i*.017+.014*s;
      turn(f,(u,y,v)=>along(u,h+y+s*.035*u,v),
        [[-.011,.042,.35],[0,.052,1.13],[.01,.043,.54]],i===1?twist:fibre,mobile?8:10,.02*i,true);
    }
    sweep(f,[[x+s*.035,.832,-.018],[x+s*.046,.793,-.029],[x+s*.042,.764,-.034],
      [x+s*.061,.714,-.027]],t=>.007-.003*t**3,twist,5,mobile?3:5);
    // The lashing wraps over the brace, with its back hidden in the stone.
    for(const offset of [-.012,.012]){
      const X=x+offset;
      sweep(f,[[X,braceY+.014,.134],[X,braceY+.055,.08],[X,braceY+.048,.026],
        [X,braceY+.028,-.057],[X,braceY,-.088],[X,braceY-.04,-.082],
        [X,braceY-.058,.04],[X,braceY-.057,.096],[X,braceY-.022,.131]],
        ()=>.009,offset<0?twist:fibre,mobile?9:14,mobile?3:5);
    }
  }
  return soften(f.geometry());
}

/** Three shared near meshes and a single distant silhouette batch for the
 * entire world. Moving inside an unchanged selection never uploads buffers. */
export function roofLadderArt(ladders:readonly RoofLadder[],maps:HouseMaps,mobile:boolean){
  const group=new THREE.Group();
  group.name='Escadas dos terraços';
  const stats={ladders:ladders.length,batches:0,bufferBytes:0,drawn:0,instances:0,
    triangles:0,near:0,far:0,updates:0};
  const finish=material(maps.wood,.54);
  const distant=new THREE.MeshStandardMaterial({roughness:1,metalness:0});
  function batch(name:string,g:THREE.BufferGeometry,n:number,far=false){
    const m=new THREE.InstancedMesh(g,far?distant:finish,Math.max(1,n));
    m.name=name;m.castShadow=!far;m.receiveShadow=true;m.visible=false;
    m.setColorAt(0,new THREE.Color(1,1,1));m.count=0;
    m.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    m.instanceColor!.setUsage(THREE.DynamicDrawUsage);
    group.add(m);return m;
  }
  const entries=ladders.map(l=>{
    const h=l.step*l.count,lean=l.run/h;
    return {l,lean,yaw:Math.atan2(l.dx,l.dz),tilt:Math.atan(lean),
      len:(h+RAIL_BURY)*Math.hypot(1,lean),level:0};
  });
  const count=ladders.reduce((n,l)=>n+l.count,0);
  const long=batch('Montantes',rails(mobile),ladders.length);
  const handles=batch('Apoio no parapeito',crown(mobile),ladders.length);
  const bars=batch('Degraus e amarras',tread(mobile),count);
  const stick=new THREE.CylinderGeometry(1,1,1,5,1,true).translate(0,.5,0);
  const silhouette=batch('Escadas distantes',stick,count+5*ladders.length,true);
  const batches=[long,handles,bars,silhouette];
  stats.batches=batches.length;stats.bufferBytes=bufferBytes(group);
  const pose=new THREE.Object3D(),color=new THREE.Color();
  function add(mesh:typeof long,r=1,length=1,d=r){
    pose.scale.set(r,length,d);pose.updateMatrix();
    mesh.setMatrixAt(mesh.count,pose.matrix);mesh.setColorAt(mesh.count,color);mesh.count++;
  }
  function draw({l,level,lean,yaw,tilt,len}:typeof entries[number]){
    const random=rng(7102+l.home*19);
    const light=.87+.25*random(),warm=.89+.11*random();
    const head=rung(l,l.count);
    const base=(x:number)=>{
      pose.position.set(l.x+x*l.dz-RAIL_BURY*lean*l.dx,l.y-RAIL_BURY,l.z-x*l.dx-RAIL_BURY*lean*l.dz);
    };
    if(level===2){
      color.setRGB(light,light*warm,light*warm*warm);
      base(0);pose.rotation.set(tilt,yaw,0,'YXZ');add(long,1,len/stock);
      pose.position.copy(head);pose.rotation.set(0,yaw,0,'YXZ');add(handles);
    }else{
      color.setHex(0x684b36).multiplyScalar(light);
      for(const s of sides){
        const x=s*RAIL_HALF;
        base(x);pose.rotation.set(tilt,yaw,0,'YXZ');add(silhouette,RAIL_RADIUS,len);
        pose.position.set(head.x+x*l.dz,head.y,head.z-x*l.dx);
        pose.rotation.set(0,yaw,0,'YXZ');add(silhouette,RAIL_RADIUS,HAND_POST);
      }
      pose.rotation.set(0,yaw,-Math.PI/2,'YXZ');
      pose.position.set(head.x-BRACE_HALF*l.dz+braceZ*l.dx,head.y+braceY,head.z+BRACE_HALF*l.dx+braceZ*l.dz);
      add(silhouette,.055,2*BRACE_HALF,.079);
      color.setHex(0x805e43).multiplyScalar(light);
    }
    for(let i=1;i<=l.count;i++){
      const p=rung(l,i);
      if(level===2){
        const k=light*(.91+.18*random());
        color.setRGB(k,k*warm,k*warm*warm);
        pose.position.copy(p);add(bars,.995+.005*random(),1,1);
      }else{
        pose.position.set(p.x-RUNG_HALF*l.dz,p.y,p.z+RUNG_HALF*l.dx);
        add(silhouette,RUNG_RADIUS,2*RUNG_HALF);
      }
    }
  }
  const enter=mobile?10:16,reach=mobile?76:116;
  let lastX=Infinity,lastZ=Infinity,disposed=false;
  function update(p:Vec2){
    if(disposed||!Number.isFinite(p.x+p.z)||(p.x-lastX)**2+(p.z-lastZ)**2<.81)return;
    lastX=p.x;lastZ=p.z;
    let changed=false;
    for(const e of entries){
      const d=(p.x-e.l.x)**2+(p.z-e.l.z)**2;
      const close=enter+(e.level===2?2.5:0),limit=reach+(e.level?6:0);
      const next=d<close*close?2:d<limit*limit?1:0;
      if(e.level!==next){e.level=next;changed=true;}
    }
    if(!changed)return;
    stats.drawn=stats.instances=stats.triangles=stats.near=stats.far=0;
    for(const m of batches)m.count=0;
    for(const e of entries)if(e.level){
      if(e.level===2)stats.near++;else stats.far++;
      draw(e);
    }
    for(const m of batches){
      m.visible=m.count>0;
      if(!m.visible)continue;
      m.computeBoundingSphere();
      for(const a of [m.instanceMatrix,m.instanceColor!]){
        a.clearUpdateRanges();a.addUpdateRange(0,m.count*a.itemSize);a.needsUpdate=true;
      }
      stats.drawn++;stats.instances+=m.count;stats.triangles+=m.count*m.geometry.index!.count/3;
    }
    stats.updates++;
  }
  function dispose(){
    if(disposed)return;
    disposed=true;group.removeFromParent();
    for(const m of batches){m.geometry.dispose();m.dispose();}
    finish.dispose();distant.dispose(); // Maps are shared with the dwellings.
    group.clear();entries.length=0;batches.length=0;
  }
  return {group,stats,update,dispose};
}
