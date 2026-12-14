import * as THREE from 'three/webgpu';
import {positionGeometry,positionLocal,smoothstep,uniform,varying,vec3} from 'three/tsl';
import type {HouseMaps} from './facade-materials.ts';
import {bufferBytes} from './quarter-lod.ts';
import {softTexture} from './village-furnishings.ts';
import {rng} from './world-layout.ts';

type Floor=(x:number,z:number)=>number;
type Layer='basalt'|'pebbles'|'plants'|'sand';
type Kind=Layer|'contact';
const tileSize=4,tau=2*Math.PI;
const layers:Layer[]=['basalt','pebbles','plants','sand'];
const clamp=(x:number)=>Math.max(0,Math.min(1,x));

// Each prototype grows down through its support plane. For small cobbles
// sample a single stone in the wall texture. Larger rocks use the fissures
// of the mineral plaster at a broader scale with the ochre cast removed.
class BedShape {
  xyz:number[]=[];
  rgb:number[]=[];
  uv:number[]=[];
  index:number[]=[];
  vertex(x:number,y:number,z:number,u:number,v:number,r:number,g:number,b:number,alpha?:number){
    this.xyz.push(x,y,z);this.rgb.push(r,g,b);this.uv.push(u,v);
    if(alpha!==undefined)this.rgb.push(alpha);
    return this.xyz.length/3-1;
  }
  quad(a:number,b:number,c:number,d:number){this.index.push(a,b,c,a,c,d);}
  geometry(){
    const g=new THREE.BufferGeometry();
    g.setAttribute('position',new THREE.Float32BufferAttribute(this.xyz,3));
    g.setAttribute('color',new THREE.Float32BufferAttribute(this.rgb,this.rgb.length===this.xyz.length?3:4));
    g.setAttribute('uv',new THREE.Float32BufferAttribute(this.uv,2));
    g.setIndex(this.index);g.computeVertexNormals();g.computeBoundingSphere();
    return g;
  }
}

function mineral(gravel:boolean,mobile:boolean){
  const shape=new BedShape(),random=rng(gravel?31871:8671);
  function stone(x:number,z:number,w:number,d:number,h:number,shade:number){
    const chip=!gravel&&w<.24;
    const n=chip?4:gravel?(mobile||w<.16?5:6):(mobile?8:12);
    const angles=Array.from({length:n},(_,i)=>(i+.32*random())*tau/n);
    const radius=angles.map(()=>.68+.32*random());
    const phase=gravel?random()*.037:0;
    const point=(u:number,y:number,v:number,k:number,film:number)=>{
      const tone=k*shade;
      const scale=chip?.21:.43-.214*y;
      if(!gravel)return shape.vertex(x+u*w,h*y,z+v*d,.46+scale*u,.54-scale*v,
        tone*(1-.43*film),tone*(1.53+.48*film),tone*(2.79-1.56*film));
      return shape.vertex(x+u*w,h*y,z+v*d,.372+.044*u+phase,.79-.032*v+.019*y,
        tone*(.97-.31*film),tone*(1.06+.14*film),tone*(1.18-.47*film));
    };
    // The upper surface of the basalt has a weathered shoulder, dark
    // green biofilm on the quieter side and an off-centre fractured crown.
    const rows=gravel||chip?[[-.51,1,.16],[.62,.75,.98]]:
      [[-.26,.89,.11],[.17,1,.47],[.60,.82,.94],[.89,.43,1.09]];
    let last:number[]=[];
    for(const [y,r,c] of rows){
      const ring=angles.map((a,i)=>{
        const patch=gravel?0:clamp(.37+.59*Math.sin(a*2+y*4.2)+.12*random())*(y<.84?1:.47);
        const scale=r*radius[i]*(.93+.07*random());
        const scar=gravel?0:Math.sin(3*a+1.72*y)*.11;
        return point(Math.cos(a)*scale+.09*y,Math.min(.986,y+(.15*random()-.07)+scar),Math.sin(a)*scale-.105*y,
          c*(.76+.39*random()),patch);
      });
      if(last.length)for(let i=0;i<n;i++){
        const j=(i+1)%n;
        shape.quad(last[i],ring[i],ring[j],last[j]);
      }
      last=ring;
    }
    const top=point(.12,.993,-.07,1.09,.05);
    for(let i=0;i<n;i++)shape.index.push(last[i],top,last[(i+1)%n]);
  }
  if(!gravel){
    stone(0,0,1,.92,1,1);
    stone(-.78,.37,.177,.125,.18,1.27);
    stone(.67,.56,.146,.131,.21,.95);
    if(!mobile){
      stone(-1.06,.33,.082,.066,.102,1.34);
      stone(.86,.42,.078,.053,.105,1.05);
    }
  }else{
    stone(-.13,.14,.31,.27,.83,1.07);
    stone(.29,-.218,.26,.25,1,.62);
    stone(-.56,-.302,.146,.204,.57,.83);
    stone(.45,.136,.178,.131,.45,1.16);
    stone(-.52,.29,.134,.115,.47,.7);
    stone(.18,.307,.107,.118,.32,.93);
    if(!mobile){
      stone(-.33,-.16,.114,.107,.35,.62);
      stone(-.11,-.51,.072,.086,.26,1.31);
      stone(.57,.45,.068,.046,.19,.94);
      stone(.65,-.06,.058,.08,.22,1.28);
    }
  }
  return shape.geometry();
}

// Short freshwater rosettes. New inner leaves are upright. The old ribbons
// twist, bend toward the current and bleach a little near their tips.
function rosette(mobile:boolean){
  const shape=new BedShape(),random=rng(232501);
  const rows=mobile?3:4;
  for(let i=0;i<(mobile?7:11);i++){
    const a=i*2.39996+.38*random(),c=Math.cos(a),s=Math.sin(a);
    const age=.12+.88*random(),height=1.05-.34*age-.18*random();
    const width=.048+.091*random(),curl=.19+.62*age;
    const twist=2.24*random()-1.12,gain=.76+.42*random(),phase=.13*random();
    let left=0,right=0;
    for(let j=0;j<=rows;j++){
      const t=j/rows,q=t*t;
      const w=width*(.56+.47*Math.sin(4.32*t))*(j===rows?.12:1);
      const y=j?height*(t+age*.19*Math.sin(Math.PI*t)-.15*age*q*q):-.134;
      const radius=.08+.145*age+curl*(.59*t+.45*q),drift=twist*q*.33;
      const tone=gain*(.23+.93*Math.sqrt(t));
      const edge=(side:number)=>{
        const angle=t*twist+.65*Math.sin(t*5+a);
        const u=radius+w*side*Math.sin(angle),v=drift+w*side*Math.cos(angle);
        const k=tone*(side<0?.86:1.08);
        return shape.vertex(u*c+v*s,y+side*t*.008,-u*s+v*c+.085*q,
          phase+side*.018,t*.82,k*(.85+.41*age*t),k*1.14,k*.87);
      };
      const A=edge(-1),B=edge(1);
      if(j)shape.quad(left,right,B,A);
      left=A;right=B;
    }
  }
  return shape.geometry();
}

// Shallow, broken crests transmit the existing wet sand between them.
// No second floor, displacement of the DEM, or shadow map is required.
function ripple(mobile:boolean){
  const shape=new BedShape(),cols=mobile?5:7,rows=mobile?10:14;
  for(let j=0;j<=rows;j++)for(let i=0;i<=cols;i++){
    const u=i/cols,v=j/rows,a=u*2-1,b=v*2-1;
    const bend=.057*Math.sin(7*u+3*v)+.042*Math.sin(13*u-4*v);
    const wave=.5+.5*Math.sin(u*17-v*5.2);
    const edge=Math.max(0,(1-a*a)*(1-b*b));
    const crest=j%2===1,k=crest?1.26+.55*wave:.41+.19*wave;
    const y=(crest?.012+.009*wave:.001)*edge;
    const p=shape.vertex(a*(.83+.08*Math.sin(v*12)),y,b*.85+bend,
      .27+u*.19,.53+v*.14,k*.94,k*1.06,k*1.39,edge*(.32+.58*wave));
    if(i&&j)shape.quad(p-cols-2,p-1,p,p-cols-1);
  }
  return shape.geometry();
}

type Site={kind:Layer;x:number;y:number;z:number;dx:number;dz:number;yaw:number;
  w:number;d:number;h:number;tint:number;gain:number};
const stoneColors=[0x7e827c,0x6d777a,0x938d7d,0x788078,0x5f6966];
const gravelColors=[0xe4dfc3,0xaba99f,0xbdb3a6,0x92968e,0xf1dab1];
const greens=[0xb9c477,0x95ba6e,0x91b592,0xc6bc69,0x7f9e61];

// Estimate the tangent of the actual rendered triangle. Reject footprints
// spanning a sharp crease, including terrain seams and steep banks.
function seat(floor:Floor,x:number,z:number,y:number,r:number){
  if(!Number.isFinite(y)||y>-.78||y< -12)return;
  const a=floor(x-r,z-r),b=floor(x+r,z-r),c=floor(x-r,z+r),d=floor(x+r,z+r);
  if(!Number.isFinite(a+b+c+d)||Math.max(a,b,c,d)>-.56)return;
  const dx=(b+d-a-c)/4,dz=(c+d-a-b)/4;
  if(dx*dx+dz*dz>r*r*.39**2)return;
  const error=Math.max(Math.abs(a-y+dx+dz),Math.abs(b-y-dx+dz),
    Math.abs(c-y+dx-dz),Math.abs(d-y-dx-dz));
  if(error>.00155)return;
  return {dx:dx/r,dz:dz/r};
}

function scatter(floor:Floor,ix:number,iz:number){
  const seed=Math.imul(ix,73856093)^Math.imul(iz,19349663)^0x69e5d27;
  const points:Site[]=[];
  // Independent seed per pocket. A missing tuft or a rejected edge must not
  // reshuffle the rest of the bank when the tile is revisited.
  for(let slot=0;slot<10;slot++){
    const kind:Layer=slot<2?'basalt':slot<6?'pebbles':slot<9?'plants':'sand';
    const random=rng(seed^Math.imul(slot+1,2654435761));
    const X=(ix+random())*tileSize,Z=(iz+random())*tileSize;
    const outcrop=clamp(.5+.3*Math.sin(X*.36-Z*.21)+.25*Math.sin(.72*Z+.26*X)+.14*Math.cos(1.17*X+.44*Z));
    const meadow=clamp(.5+.31*Math.cos(.61*X+Z*.35)+.27*Math.sin(.9*Z-.16*X)+.19*Math.cos(1.6*X-.92*Z));
    const chance=kind==='basalt'?.21+.68*outcrop:kind==='pebbles'?.46+.46*outcrop:
      kind==='plants'?.09+.76*meadow:.94-.45*outcrop;
    if(random()>chance)continue;
    const start=floor(X,Z);
    if(!Number.isFinite(start)||start>-.78||start< -12)continue;
    const light=clamp((start+9.8)/5.6);
    if(kind==='plants'&&random()>.36+.64*light)continue;
    const pair=kind==='basalt'?random()<.43:kind==='plants'&&random()<.77;
    const size=random(),heading=tau*random();
    for(let j=0;j<=(pair?1:0);j++){
      const offset=j*(kind==='basalt'?.38+.39*size:.18+.26*size);
      const x=X+offset*Math.cos(heading),z=Z+offset*Math.sin(heading);
      const k=j?.4+.36*random():1;
      let w:number,d:number,h:number,gain:number,colors:number[];
      if(kind==='basalt'){
        w=(.24+.44*size**1.37)*k;d=w*(.43+.54*random());
        h=Math.min(.334,w*(.244+.44*random()));gain=.88+.42*random();colors=stoneColors;
      }else if(kind==='pebbles'){
        w=.26+.393*size;d=w*(.51+.48*random());h=w*(.102+.091*random());
        gain=.82+.5*random();colors=gravelColors;
      }else if(kind==='plants'){
        w=(.213+.171*size)*k;d=w*(.77+.22*random());
        h=(.202+.153*size)*k*(.78+.22*light);gain=2.15+1.18*random();colors=greens;
      }else{
        w=1.17+.88*size;d=.65+.51*random();h=.67+.33*random();gain=1;colors=[0xffffff];
      }
      const y=j?floor(x,z):start;
      // Include the full diagonal of a rotated contact plane in the seam test.
      const span=kind==='basalt'?2.4:kind==='pebbles'?1.68:kind==='sand'?1.32:1.51;
      const support=seat(floor,x,z,y,w*span);
      if(!support)continue;
      const {dx,dz}=support;
      const yaw=kind==='sand'?Math.atan2(dx+.006*Math.sin(X*.31),dz+.025)+(random()-.5)*.44:random()*tau;
      const tint=colors[Math.floor(random()*colors.length)];
      points.push({kind,x,y,z,dx,dz,yaw,w,d,h,tint,gain});
    }
  }
  return points;
}

const move=1.05,spread=.78;
const extent:Record<Kind,number>={basalt:.92,pebbles:.67,plants:.54,sand:2.46,contact:1.68};
const perTile:Record<Kind,number>={basalt:4,pebbles:4,plants:6,sand:1,contact:14};

function batch(group:THREE.Group,kind:Kind,g:THREE.BufferGeometry,mat:THREE.Material,radius:number){
  const reach=radius+move+extent[kind];
  // A strict bound, even with every candidate accepted at both sides of a tile.
  const across=1+Math.ceil(2*(reach+spread)/tileSize);
  const mesh=new THREE.InstancedMesh(g,mat,across*across*perTile[kind]);
  const shadow=kind==='contact',color=new THREE.Color(),matrix=new THREE.Matrix4();
  mesh.name='lake-bed-'+kind;
  mesh.receiveShadow=!shadow;
  mesh.renderOrder=shadow?-2:kind==='sand'?-3:0;
  if(!shadow&&kind!=='sand')mesh.setColorAt(0,color);
  mesh.count=0;mesh.visible=false;group.add(mesh);
  const selected=new Set<Site>(),slots:Site[]=[];
  let first=Infinity,last=-1;
  function write(i:number,p:Site){
    const c=Math.cos(p.yaw),s=Math.sin(p.yaw);
    const factor=!shadow?1:p.kind==='basalt'?3.41:p.kind==='plants'?2.12:2.35;
    const w=p.w*factor,d=p.d*factor;
    // Shift the top of each rock along one of its weathered faces. The
    // tangent component in Y preserves the exact relief above the bed.
    const lean=!shadow&&p.kind==='basalt'?p.h*.71:0;
    const u=lean*Math.sin(3*p.yaw),v=lean*Math.cos(2*p.yaw);
    // The horizontal basis follows the measured slope. Vertical growth stays
    // vertical. This also keeps the skirt and the contact in the same plane.
    matrix.set(w*c,u,d*s,p.x, w*(p.dx*c-p.dz*s),p.h+p.dx*u+p.dz*v,d*(p.dx*s+p.dz*c),p.y+(shadow?.0026:0),
      -w*s,v,d*c,p.z, 0,0,0,1);
    mesh.setMatrixAt(i,matrix);
    if(mesh.instanceColor)mesh.setColorAt(i,color.setHex(p.tint).multiplyScalar(p.gain));
    slots[i]=p;first=Math.min(first,i);last=Math.max(last,i);
  }
  function sync(){
    first=Infinity;last=-1;
    // Leave continuing instances in their previous slots for temporal AA.
    const holes:number[]=[];
    for(let i=0;i<slots.length;i++)if(!selected.delete(slots[i]))holes.push(i);
    for(const p of selected)write(holes.pop()??slots.length,p);
    selected.clear();
    const keep=slots.length-holes.length;
    let tail=slots.length-1,hole=holes.length-1;
    for(const i of holes){
      if(i>=keep)break;
      while(holes[hole]===tail){hole--;tail--;}
      write(i,slots[tail--]);
    }
    slots.length=keep;
    const changed=mesh.count!==slots.length||last>=first;
    mesh.count=slots.length;mesh.visible=mesh.count>0;
    if(!changed||!mesh.visible)return;
    mesh.computeBoundingSphere();
    if(last>=first)for(const a of [mesh.instanceMatrix,mesh.instanceColor]){
      if(!a)continue;
      let start=first*a.itemSize,end=(last+1)*a.itemSize;
      for(const range of a.updateRanges){
        start=Math.min(start,range.start);end=Math.max(end,range.start+range.count);
      }
      a.clearUpdateRanges();a.addUpdateRange(start,end-start);a.needsUpdate=true;
    }
  }
  function dispose(){
    slots.length=0;selected.clear();mesh.dispose();g.dispose();mat.dispose();
  }
  return {mesh,kind,reach:reach**2,selected,sync,dispose,triangles:g.index!.count/3};
}

/** The swimmer only carries a short window of the lake bed. A changed tile
 * is generated once in world coordinates. Motion in the water is a vertex
 * effect and never moves a root or requires a per-frame floor query. */
export function lakeBedLife(floor:Floor,maps:HouseMaps,mobile:boolean){
  const group=new THREE.Group();
  group.name='Fundo do lago da Galileia';group.visible=false;
  const ranges=mobile?{basalt:14,pebbles:8.7,plants:12,sand:12.8,contact:8.1}:
    {basalt:19.7,pebbles:12.4,plants:16.5,sand:17.6,contact:11.6};
  const center=uniform(new THREE.Vector2()),clock=uniform(0);
  const distance=positionLocal.xz.sub(center).length();
  const fade=(r:number)=>smoothstep(r-3.6,r,distance);
  function surface(kind:Layer){
    const plant=kind==='plants',sand=kind==='sand',strength=plant?.18:sand?.12:.48;
    const m=new THREE.MeshStandardNodeMaterial({
      ...maps[plant?'reed':kind==='pebbles'?'stone':'earth'],vertexColors:true,roughness:.96,metalness:0,
      normalScale:new THREE.Vector2(strength,strength),side:plant?THREE.DoubleSide:THREE.FrontSide,
      transparent:sand,depthWrite:!sand,polygonOffset:sand,polygonOffsetFactor:-1,polygonOffsetUnits:-1,
    });
    m.name='lake-bed-'+kind;
    const settle=fade(ranges[kind]);
    if(sand)m.opacityNode=varying(settle.oneMinus()).mul(.53);
    else{
      const position=positionLocal.sub(vec3(0,settle.mul(kind==='pebbles'?.15:.46),0));
      if(plant){
        const phase=positionLocal.x.mul(.57).add(positionLocal.z.mul(.83));
        const swell=phase.add(clock.mul(1.31)).sin(),eddy=phase.mul(3.23).sub(clock.mul(1.87)).sin();
        const stem=positionGeometry.y.max(0);
        const sway=vec3(swell.mul(.043),swell.mul(-.006),swell.mul(.021).add(eddy.mul(.014)));
        m.positionNode=position.add(sway.mul(stem.mul(stem)));
      }else m.positionNode=position;
    }
    return m;
  }
  const contact=new THREE.MeshBasicNodeMaterial({color:0x14201b,map:softTexture(),transparent:true,
    depthWrite:false,polygonOffset:true,polygonOffsetFactor:-1,polygonOffsetUnits:-1});
  contact.opacityNode=varying(fade(ranges.contact).oneMinus()).mul(.66);
  const forms={basalt:mineral(false,mobile),pebbles:mineral(true,mobile),
    plants:rosette(mobile),sand:ripple(mobile)};
  const pools=layers.map(k=>batch(group,k,forms[k],surface(k),ranges[k]));
  const lookup=Object.fromEntries(pools.map(p=>[p.kind,p])) as Record<Layer,typeof pools[number]>;
  const shade=batch(group,'contact',new THREE.PlaneGeometry(1,1).rotateX(-Math.PI/2),contact,ranges.contact);
  pools.push(shade);
  const radius=spread+Math.sqrt(Math.max(...pools.map(p=>p.reach)));
  const cache=new Map<number,{seen:number;points:Site[]}>();
  const stats={profile:mobile?'mobile':'desktop',tiles:0,updates:0,generated:0,draws:0,triangles:0,
    instances:0,basalt:0,pebbles:0,plants:0,sand:0,contact:0,bufferBytes:bufferBytes(group)};
  let lastX=Infinity,lastZ=Infinity,disposed=false;
  function update(player:{x:number;z:number},time:number,active:boolean){
    if(disposed)return;
    if(!active||!Number.isFinite(player.x+player.z+time)){group.visible=false;return;}
    const {x,z}=player;
    group.visible=true;center.value.set(x,z);clock.value=time;
    if((lastX-x)**2+(lastZ-z)**2<move**2)return;
    lastX=x;lastZ=z;stats.updates++;
    const a=Math.floor((x-radius)/tileSize),b=Math.floor((z-radius)/tileSize);
    const A=Math.floor((x+radius)/tileSize),B=Math.floor((z+radius)/tileSize);
    for(let j=b;j<=B;j++)for(let i=a;i<=A;i++){
      const dx=Math.max(0,Math.abs(x-(i+.5)*tileSize)-tileSize/2);
      const dz=Math.max(0,Math.abs(z-(j+.5)*tileSize)-tileSize/2);
      if(dx*dx+dz*dz>radius*radius)continue;
      const key=j*65536+i;
      let tile=cache.get(key);
      if(!tile){
        tile={seen:0,points:scatter(floor,i,j)};
        cache.set(key,tile);stats.generated++;
      }
      tile.seen=stats.updates;
      for(const p of tile.points){
        const d=(x-p.x)**2+(z-p.z)**2,pool=lookup[p.kind];
        if(d>pool.reach)continue;
        pool.selected.add(p);
        if(p.kind!=='sand'&&d<=shade.reach)shade.selected.add(p);
      }
    }
    for(const [key,tile] of cache)if(tile.seen!==stats.updates)cache.delete(key);
    stats.tiles=cache.size;stats.draws=stats.triangles=stats.instances=0;
    for(const p of pools){
      p.sync();stats[p.kind]=p.mesh.count;
      stats.triangles+=p.mesh.count*p.triangles;
      stats.instances+=p.mesh.count;
      if(p.mesh.visible)stats.draws++;
    }
  }
  function dispose(){
    if(disposed)return;
    disposed=true;group.visible=false;group.removeFromParent();cache.clear();
    for(const p of pools)p.dispose();
    contact.map?.dispose();group.clear();
  }
  return {group,stats,update,dispose};
}
