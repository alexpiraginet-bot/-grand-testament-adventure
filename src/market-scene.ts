import * as THREE from 'three/webgpu';
import {hangPanel} from './fabric-source.ts';
import {block,Faces,material,tint} from './village-geometry.ts';
import {buildingPoint} from './world-layout.ts';
import type {Station,Service} from './market-layout.ts';
import {loom,marketShade,tableRunner} from './quarter-cloth.ts';
import {pantryMaterial} from './quarter-pantry.ts';
import type {Pose} from './physics/props.ts';
import {provisions,lots,tabletop} from './quarter-goods.ts';
import type {HouseMaps} from './facade-materials.ts';
import type {Vec2} from './missions.ts';
import {wellIdle,wellLift,wellPool,wellStone} from './well-lift.ts';
import {WELL_DRAW,wellFrame,type WellFrame,type WellSide} from './well-winch.ts';

export type WellAction={station:Station;side:WellSide;frame:WellFrame};

const light=tint(0xefcf9c,1.14),dark=tint(0xad8363);
function bench(table:boolean){
  const f=new Faces(.79),height=table?.855:.462,x=table?.965:.684,z=table?.354:.162;
  for(const i of [-1,1]){
    for(const j of [-1,1]){
      f.pole([x*i,table?-.37:0,z*j],[x*i,height-.032,z*j],.064,dark,7,.84);
    }
    f.box(block(x*i,height-.102,0,.094,.109,z*2+.085),light);
    f.box(block(0,height*.42,z*i,2*x,.061,.058),dark);
  }
  const boards=table?6:3;
  for(let k=0;k<boards;k++){
    const depth=table?.153:.154;
    f.box(block(0,height-.026+Math.sin(k)*.002,(k-(boards-1)/2)*depth,table?2.21:1.708,
      .057,depth-.006),k%3===2?dark:light,.79,1);
  }
  if(!table){
    f.box(block(-.26,height+.016,.004,.58,.024,.425),tint(0xe4c289));
    f.box(block(-.26,height+.034,.004,.565,.021,.374),tint(0x9a5130));
  }
  if(table){
    for(const i of [-1,1])for(const j of [-1,1]){
      for(let k=0;k<3;k++)f.lathe(i*x,.682+k*.027,j*z,[[.065,0],[.076,.009],[.07,.024]],light,9);
      f.pole([i*x,.34,j*z],[i*(x-.385),.795,j*z],.033,dark,6);
    }
  }
  return f.geometry();
}

function frame(){
  const f=new Faces(.92);
  for(const side of [-1,1]){
    for(const d of [-1,1]){
      const x=side*1.236,z=d*.94;
      f.pole([x,-.33,z],[x,2.387-d*.113,z],.055,dark,7,.89);
      f.pole([x,1.874,z],[x-side*.416,2.284-d*.113,z],.034,light,6);
      for(let i=0;i<3;i++){
        f.lathe(x,2.184+i*.021-d*.113,z,[[.059,0],[.066,.008],[.059,.019]],light,9);
      }
    }
    f.pole([-1.359,2.293-side*.113,side*.94],[1.359,2.293-side*.113,side*.94],.069,light);
    f.pole([side*1.236,2.416,-1.115],[side*1.236,2.177,1.15],.046,dark);
  }
  return f.geometry();
}

function wellStand(){
  const f=new Faces(.86);
  for(const sign of [-1,1])f.pole([.823*sign,-.14,0],[.823*sign,2.27,0],.079,dark,7);
  f.pole([-.98,2.08,0],[.956,2.08,0],.095,light);
  for(let i=0;i<12;i++)f.pole([-.19+i*.031,2.08,0],[-.164+i*.031,2.08,0],.121,dark,9);

  f.pole([.954,2.08,0],[.954,1.82,.041],.045,dark,7);
  f.pole([.961,1.82,.041],[1.11,1.82,.041],.034,light);
  return f.geometry();
}
function bucket(){
  const f=new Faces(.625);
  f.lathe(0,0,0,[[.001,0,.35],[.111,.004,.55],[.151,.238],[.14,.256],[.125,.247,.89],[.011,.184,.38]],light,14);
  for(const s of [-1,1])f.pole([s*.139,.225,0],[0,.421,0],.013,dark,6);
  return f.geometry();
}

function hoist(){
  const f=new Faces(.39);
  f.pole([0,0,0],[0,1,0],.014,light,6,1);
  return f.geometry();
}

// Beyond the courtyard a single batch carries the counter, legs, linen and
// three vessels. Canopies keep their footprint and drape at this level too.
function farCounter(){
  const f=new Faces(.91),timber=tint(0x563323);
  f.box(block(0,.808,0,2.21,.092,.92),timber);
  for(const x of [-.965,.965])for(const z of [-.354,.354])
    f.box(block(x,.213,z,.114,1.16,.114),timber);
  f.box(block(0,.842,.035,1.93,.034,.872),light);
  f.quad([-.965,.542,.476],[.965,.542,.476],[.965,.863,.476],[-.965,.863,.476],light,1.93,.32);
  for(const x of [-.666,0,.672])
    f.lathe(x,.864,0,[[.203,0,.42],[.275,.113],[.201,.184],[.01,.21]],tint(0xb2784e),8);
  return f.geometry();
}

function farPitch(){
  const f=new Faces(.85),timber=tint(0x523729);
  for(const k of [-1,1])for(const i of [-1,1]){
    const h=2.38-i*.117;
    f.box(block(k*1.236,(h-.33)/2,i*.94,.108,h+.33,.108),timber);
  }
  const n=14;
  const at=(x:number,z:number):[number,number,number]=>
    [(x/n-.5)*2.79,2.395-.278*(z-.5)-.154*Math.sin(z*Math.PI)*Math.sin(x*Math.PI/n),(z-.5)*2.31];
  for(let i=0;i<n;i++){
    const color=i===1||i===n-2?tint(0x99684a):tint(0xffefdc,1.13);
    for(let j=0;j<4;j++)f.quad(at(i,(j+1)/4),at(i+1,(j+1)/4),at(i+1,j/4),at(i,j/4),color,.199,.577);
    for(const k of [0,1]){
      const a=at(i,k),b=at(i+1,k);
      f.quad([a[0],a[1]-.14,a[2]],[b[0],b[1]-.14,b[2]],b,a,color,.199,.14);
    }
  }
  return f.geometry();
}

function flush(mesh:THREE.InstancedMesh){
  mesh.visible=mesh.count>0;
  if(!mesh.visible)return;
  // Compute the live bound after compaction. In particular a single market
  // across town need not submit its ceramics in the opposite direction.
  mesh.computeBoundingSphere();
  for(const a of [mesh.instanceMatrix,mesh.instanceColor]){
    if(!a)continue;
    a.clearUpdateRanges();a.addUpdateRange(0,mesh.count*a.itemSize);a.needsUpdate=true;
  }
}

export function marketScene(stations:Station[],maps:HouseMaps,mobile:boolean){
  const group=new THREE.Group();group.name='Mercado e ofícios';
  const wood=material(maps.wood,.62),stone=material(maps.stone,.79);
  const canvas=loom(mobile),roof=marketShade(mobile);
  const stock=pantryMaterial(mobile);
  const water=new THREE.MeshStandardMaterial({vertexColors:true,roughness:.12,metalness:.16});
  const pools=new Map<string,THREE.InstancedMesh>();
  const add=(key:string,geometry:THREE.BufferGeometry,mat:THREE.Material,casts=true)=>{
    const mesh=new THREE.InstancedMesh(geometry,mat,stations.length);
    mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    mesh.count=0;mesh.name='Mercado / '+key;mesh.castShadow=casts;mesh.receiveShadow=casts;
    group.add(mesh);pools.set(key,mesh);
  };
  add('table',bench(true),wood);add('seat',bench(false),wood);
  add('canopy',roof.geometry,canvas);add('frame',frame(),wood);add('well',wellStone(false),stone);
  add('waiting',wellIdle(),wood);
  add('stand',wellStand(),wood);add('rope',hoist(),wood);add('bucket',bucket(),wood);
  add('water',wellPool(),water,false);
  pools.get('water')!.receiveShadow=true;
  add('cloth',tableRunner(mobile),canvas);add('trays',farCounter(),canvas);add('shade',farPitch(),canvas);
  for(const k of ['fruit','bakery','potter','fish','grains'] as Service[])add(k,provisions(k,mobile),stock);
  const canopies=hangPanel(group,pools.get('canopy')!,'awning');
  const colors=[0xfbe7bc,0xc5c3b1,0xe7c293,0xd39872,0xb8c69d,0xfff7dd];
  const obj=new THREE.Object3D();
  const furniture=new Map<Station,Pose>(),separate=new Map<Station,THREE.Mesh[]>();
  const pieces=new Map<string,THREE.BufferGeometry>();
  // Keep one draw per service until a player actually moves a tray. Split
  // just that station, reusing the original seed, UVs and atlas.
  function moveLot(s:Station,i:number,pose:Pose,hy:number){
    let children=separate.get(s);
    if(!children){
      children=lots.map(({x,z},slot)=>{
        const key=s.kind+slot;
        let geo=pieces.get(key);
        if(!geo){
          geo=provisions(s.kind,mobile,slot).translate(-x,-tabletop,-z);
          pieces.set(key,geo);
        }
        const a=buildingPoint(s,x,z),m=new THREE.Mesh(geo,stock);
        m.name=s.name+' · '+(slot+1);m.castShadow=m.receiveShadow=true;
        m.position.set(a.x,s.y+tabletop,a.z);m.rotation.y=s.rot;
        group.add(m);return m;
      });
      separate.set(s,children);lastX=Infinity;
    }
    const m=children[i];
    m.position.copy(pose.position);m.quaternion.copy(pose.rotation);m.translateY(-hy);
  }
  function moveFurniture(s:Station,pose:Pose){
    furniture.set(s,pose);lastX=Infinity;
  }
  const put=(key:string,s:Station,x=0,y=0,z=0,scale=1)=>{
    const im=pools.get(key)!,p=buildingPoint(s,x,z);
    obj.position.set(p.x,s.y+y,p.z);obj.rotation.set(0,s.rot,0);obj.scale.set(1,scale,1);obj.updateMatrix();
    const moved=furniture.get(s);
    if(moved&&key!=='canopy'&&key!=='frame'&&key!=='shade'){
      obj.position.copy(moved.position);obj.quaternion.copy(moved.rotation);
      obj.translateY(s.kind==='seat'?-.237:-tabletop/2);obj.updateMatrix();
    }
    if(key==='canopy'||key==='cloth'||key==='shade')im.setColorAt(im.count,tint(colors[(s.id+(key==='cloth'?1:0))%colors.length]));
    im.setMatrixAt(im.count++,obj.matrix);
  };
  const range=mobile?42:68,close=mobile?16:22;
  const high=new Set<number>();
  const nearby:Station[]=[];
  let lastX=Infinity,lastZ=Infinity,lastDraw:number|null=null,lastPull=-1;
  let visiting=false,selected:Station|null=null,drawing=false;
  let lift:ReturnType<typeof wellLift>|undefined,side:WellSide=1;
  const rest=wellFrame(0);
  // Only one close well gets moving parts. Use the same equipment at
  // rest on either side of a draw, including the first frame of release.
  function closest(p:Vec2){
    let best:Station|null=null,limit=6.4**2;
    for(const s of stations)if(s.kind==='well'){
      const d=(p.x-s.x)**2+(p.z-s.z)**2;
      if(s===selected&&d<8**2)return s;
      if(d<limit){best=s;limit=d;}
    }
    return best;
  }
  // Omitting the fifth argument preserves the short campaign gesture.
  // In exploration a null action still shows the winch at rest.
  function update(p:Vec2,draw:number|null,pull:number,time=0,action?:WellAction|null){
    // Starting or ending a draw at the same well never invalidates
    // the rest of the town's instance buffers.
    for(const list of separate.values())for(const m of list){
      m.visible=(p.x-m.position.x)**2+(p.z-m.position.z)**2<range*range;
    }
    const moved=(lastX-p.x)**2+(lastZ-p.z)**2>2.1**2;
    const changed=moved||visiting!==(action!==undefined);
    visiting=action!==undefined;
    const choice=visiting?(action?.station??(changed||drawing?closest(p):selected)):null;
    const switched=choice?.id!==selected?.id;
    if(choice&&(switched||drawing!==!!action||action&&side!==action.side)){
      if(!lift){lift=wellLift(wood,stone,mobile,maps);group.add(lift.group);}
      if(switched){
        const z=(p.x-choice.x)*Math.sin(choice.rot)+(p.z-choice.z)*Math.cos(choice.rot);
        side=z<0?-1:1;
      }
      side=action?.side??side;
      lift.group.position.set(choice.x,choice.y,choice.z);
      lift.group.rotation.y=choice.rot+(side<0?Math.PI:0);
      if(!action)lift.update(rest,side);
    }
    selected=choice;drawing=!!action;
    if(changed||switched){
      lastX=p.x;lastZ=p.z;
      if(lift)lift.group.visible=!!selected;
      for(const im of pools.values())im.count=0;
      nearby.length=0;
      for(const s of stations){
        const distance2=(p.x-s.x)**2+(p.z-s.z)**2;
        if(distance2>range*range){high.delete(s.id);continue;}

        if(s.kind==='well'){
          put('water',s,0,WELL_DRAW.water);
          if(s.id!==selected?.id){
            put('well',s);
            if(visiting)put('waiting',s);
            else{put('stand',s);nearby.push(s);}
          }
        }else if(s.kind==='seat')put('seat',s);
        else{
          if(separate.has(s)||distance2<(close+(high.has(s.id)?3:0))**2){
            high.add(s.id);
            put('table',s);put('cloth',s);if(!separate.has(s))put(s.kind,s);
            if(s.canopy){put('canopy',s);put('frame',s);}
          }else{
            high.delete(s.id);put('trays',s);
            if(s.canopy)put('shade',s);
          }
        }
      }
      canopies();
      for(const im of pools.values())flush(im);
    }
    if(pools.get('canopy')!.visible)roof.breeze(time);
    if(visiting){
      if(action&&lift)lift.update(action.frame,action.side);
      return;
    }
    if(!changed&&lastDraw===draw&&(draw===null||lastPull===pull))return;
    lastDraw=draw;lastPull=pull;
    const buckets=pools.get('bucket')!,ropes=pools.get('rope')!;
    buckets.count=ropes.count=0;
    for(const s of nearby){
      const y=.412+(s.id===draw?.95*Math.sin(pull*Math.PI):0);
      put('bucket',s,.16,y,.118);
      put('rope',s,.16,y+.415,.118,2.08-y-.415);
    }
    flush(buckets);flush(ropes);
  }
  let disposed=false;
  function dispose(){
    if(disposed)return;
    disposed=true;
    lift?.dispose();
    for(const geo of pieces.values())geo.dispose();
    for(const mesh of pools.values()){mesh.geometry.dispose();mesh.dispose();}
    // House maps are owned by the town. Only the two small procedural
    // atlases and the market's own materials belong to this renderer.
    for(const mat of [canvas,stock]){mat.map?.dispose();mat.normalMap?.dispose();}
    for(const mat of [wood,stone,water,canvas,stock])mat.dispose();
    group.clear();group.removeFromParent();
  }
  return {group,update,dispose,moveLot,moveFurniture};
}
