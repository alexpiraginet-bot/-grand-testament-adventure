import * as THREE from 'three/webgpu';
import type { HouseMaps } from './facade-materials.ts';
import { GATE_HEIGHT, GATE_WIDTH, LEAF_DEPTH, LEAF_WIDTH, WALL, type Block, type Dwelling } from './dwelling-plan.ts';
import type { Door, VillagePhysics } from './village-physics.ts';
import type {Vec2} from './missions.ts';
import { rng } from './world-layout.ts';
import { block,Faces,material,tint } from './village-geometry.ts';

function doorGeometry(){
  const wood=new Faces(.91);
  const h=GATE_HEIGHT-.034,w=LEAF_WIDTH,d=LEAF_DEPTH;
  const cuts=[0,.154,.306,.422,.573,.693,.839,1];
  for(let i=1;i<cuts.length;i++){
    const width=w*(cuts[i]-cuts[i-1]),x=w*cuts[i-1]+width/2-w/2;
    const col=tint(i%3?0xecbe95:0xcea782,1.24+.21*Math.cos(i*5.4));
    wood.box(block(x,h/2,0,width-.006,h,d-.002*(i%3)),col,.46,.73,true);
  }
  // The outside face shows pegs and an iron pull, the inside face has rails.
  for(const y of [.24,h-.25]){
    wood.box(block(0,y,-d*.68,w-.035,.118,.065),tint(0xa07953));
    for(let i=0;i<7;i++){
      const x=(cuts[i]+cuts[i+1]-1)*w/2;
      wood.pole([x,y,d*.28],[x,y,d*.67],.021,tint(0x392d23),6,.84);
    }
  }
  wood.box(block(w*.33,1.04,.055,.105,.131,.026),tint(0x523d2a));
  wood.pole([w*.33,1.04,.066],[w*.33,1.04,.135],.025,tint(0x594438),7);
  for(let i=0;i<10;i++){
    const a=i*Math.PI/5,b=(i+1)*Math.PI/5;
    wood.pole([w*.33+.063*Math.cos(a),.985+.073*Math.sin(a),.112],
      [w*.33+.063*Math.cos(b),.985+.073*Math.sin(b),.112],.013,tint(0x69533a),5);
  }
  return wood.geometry();
}

/** A ragged plaster edge follows masonry courses. The side faces inherit
 * continuous UVs from the wall, avoiding a separate decal draw per opening. */
function renderPlaster(faces:Faces,p:Block,side:number,color:THREE.Color,seed:number){
  const top=p.top-.025,low=p.bottom+.01;
  if(top-low<.32)return;
  const n=Math.ceil(p.w/.197),step=p.w/n;
  const border=(x:number)=>{
    const cut=.38+.11*Math.sin(x*5.82+seed)+.08*Math.cos(x*2.7)+.086*Math.sin(x*24.6);
    return Math.max(low,Math.min(top-.05,cut+(seed%4)*.18));
  };
  const z=p.z+side*(p.d/2+.006);
  for(let i=0;i<n;i++){
    const x=p.x-side*(p.w/2-i*step),X=x+side*step,a=border(x),b=border(X);
    faces.quad([x,a,z],[X,b,z],[X,top,z],[x,top,z],color,step,top-(a+b)*.5,x*side,(a+b)*.5,[.74,.78,.9,.9]);
  }
}

function surfaces(maps:HouseMaps){
  return {stone:material(maps.stone,.9),wood:material(maps.wood,.64),earth:material(maps.earth,.45),
    reed:material(maps.reed,.69),paving:material(maps.paving,.83)};
}

function nearSector(homes:Dwelling[],m:ReturnType<typeof surfaces>){
  const group=new THREE.Group();group.name='Pátios próximos';
  const stone=new Faces(2.16),wood=new Faces(.96),earth=new Faces(2.05),reed=new Faces(1.6),paving=new Faces(2.42);
  const beams=[0xbf9871,0xc39a72,0x957456,0xad8867].map(c=>tint(c));
  for(const h of homes){
    const b=h.plan,r=rng(h.id*24571+477),w=b.w/2,d=b.d/2;
    const hue=[0x89929d,0x949696,0x7c8894,0x838c95,0xa5a6a4][h.id%5];
    const rock=tint(hue,1.03+r()*.27),plaster=tint(h.id%2?0xe4d9ca:0xfff4e0,1.42+r()*.45);
    const beam=beams[h.id%beams.length],uniform=.71+r()*.52;
    for(const f of [stone,wood,earth,reed,paving])f.setFrame(b,r());
    // Plinth sunk past both ends of the cross-slope. Top is a separate paved
    // slab so a thin mortar course is visible even from the downhill street.
    stone.box({x:0,z:0,w:b.w+.042,d:b.d+.042,bottom:-b.foundation,top:-.058},tint(hue,.72),.29,.83);
    paving.box({x:0,z:0,w:b.w,d:b.d,bottom:-.06,top:0},tint(0xf3dfc3,1.28));
    for(const part of h.steps)stone.box(part,tint(0xacb1af,1.17),.4,.77);
    for(const wall of h.walls){
      const rear=wall.z<h.partition+.02;
      stone.box(wall,rock.clone().multiplyScalar(rear ? .86 : 1),wall.bottom>0 ? .52 : .35,rear ? .56 : .91,true);
      if(wall.d!==WALL)continue;
      // Light surviving plaster alternates with dark exposed basalt. Openings
      // are cut before plaster, so the material cannot seal a window.
      if(wall.z===h.partition||Math.abs(wall.z+d-WALL/2)<.01){
        renderPlaster(earth,wall,1,plaster.clone().multiplyScalar(.76),h.id+1);
      }
      if(h.id%5===0||h.id%5===3||h.id%5===1&&wall.z>0){
        renderPlaster(earth,wall,wall.z<0?-1:1,plaster,h.id);
      }
    }
    for(const o of h.openings){
      const sill=o.kind==='window',gate=o.kind==='gate';
      const tone=sill?tint(0x93958d):beam,hdr=sill?stone:wood;
      hdr.box(block(o.x,o.top+.073,o.z,o.width+(gate ? .49 : .35),.154,WALL+.105),tone,.69,.94);
      if(sill){
        stone.box(block(o.x,o.bottom-.056,o.z,o.width+.25,.114,WALL+.14),tint(0xb3b4a8));
        // Recess the shutter and leave the centre open to daylight.
        if(h.id%3!==1){
          for(let i=0;i<3;i++){
            wood.box(block(o.x-o.width/2+.082+i*.104,(o.bottom+o.top)/2,o.z-.081,
              .097,o.top-o.bottom,.036),tint(0xb78b67,.71+r()*.3));
          }
          wood.box(block(o.x-o.width/2+.175,1.52,o.z-.053,.35,.06,.037),beam);
        }
      }else{
        for(const side of [-1,1]){
          const x=o.x+side*(o.width/2+.066);
          wood.box(block(x,o.top/2,o.z,.134,o.top,WALL+.049),beam,.46,.77,true);
          stone.box(block(x,.106,o.z,.191,.212,WALL+.086),rock,.6,.86);
        }
      }
    }
    for(const post of h.posts){
      wood.pole([post.x,0,post.z],[post.x,post.top,post.z],.088,beam);
      stone.box(block(post.x,.1,post.z,.22,.2,.22),rock);
    }
    for(const [i,roof] of h.roofs.entries()){
      const band={...roof,top:roof.bottom+.092};
      reed.box(band,tint(0xe3b470,2.8),.64,.9);
      earth.box({...roof,w:roof.w-.06,d:roof.d-.08,bottom:band.top},tint(0xe0c098,uniform));
      const total=Math.max(3,Math.round(roof.w/.67)),spacing=roof.w/total;
      for(let j=0;j<total;j++){
        const x=roof.x-roof.w/2+spacing*(j+.5),z=roof.z;
        const y=roof.bottom-.037;
        wood.pole([x,y,z-roof.d/2-.065],[x+.043*r(),y-.008,z+roof.d/2+.07+r()*.155],
          .071+r()*.024,beam,i?5:7,.88+r()*.12);
      }
      // Short stone parapet caps at the back and sides. No later domes or arches.
      if(!i){
        for(const side of [-1,1]){
          stone.box(block(side*(w-.115),roof.top+.118,roof.z,.24,.24,roof.d-.13),rock,.73,.87);
        }
        stone.box(block(0,roof.top+.118,-d+.132,b.w-.46,.24,.24),rock,.75,.84);
      }
    }
    const front=h.walls.find(p=>p.z===h.gate.z)!.top;
    // A projecting coping shadows the upper courses. Loose variations in stone
    // length prevent a regular train of identical blocks down a long street.
    let left=-w-.035;
    while(left<w){
      const length=Math.min(w+.035-left,.44+r()*.61);
      const height=.084+r()*.042;
      stone.box(block(left+length/2,front+height/2,d-WALL/2,length-.004,height,WALL+.075),
        tint(hue,.96+r()*.38),.68,1);
      left+=length;
    }
  }
  const triangles=stone.triangles+wood.triangles+earth.triangles+reed.triangles+paving.triangles;
  stone.add(group,m.stone,'Basalto / alvenaria e soleiras');
  earth.add(group,m.earth,'Terra batida e reboco');
  wood.add(group,m.wood,'Vigas, vergas e ombreiras');
  reed.add(group,m.reed,'Ramos e palha');
  paving.add(group,m.paving,'Lajes dos pátios',false);

  return {group,triangles};
}

function distantSector(homes:Dwelling[],m:ReturnType<typeof surfaces>){
  const group=new THREE.Group(),faces=new Faces(2.16);
  group.name='Silhuetas distantes';
  for(const h of homes){
    const b=h.plan;
    faces.setFrame(b,h.id*.29);
    const height=h.walls.find(w=>w.z===h.gate.z)!.top;
    faces.box({x:0,z:0,w:b.w,d:b.d,bottom:-b.foundation,top:height+.11},
      tint(h.id%5<2?0x968779:0x808590),.43,1);
    const roof=h.roofs[0];
    faces.box({...roof,bottom:height,top:b.h+.4},tint(0x908981));
    faces.box(block(h.gate.x,GATE_HEIGHT/2,b.d/2,GATE_WIDTH,GATE_HEIGHT,.035),tint(0x372d23));
  }
  faces.add(group,m.stone,'Casas ao longe',false);
  return group;
}

export function dwellingShell(homes:Dwelling[],physics:VillagePhysics,maps:HouseMaps,mobile:boolean){
  const group=new THREE.Group();group.name='Cafarnaum / casas e pátios';
  const m=surfaces(maps),span=37,bins=new Map<string,Dwelling[]>();
  for(const h of homes){
    const key=Math.floor(h.plan.x/span)+','+Math.floor(h.plan.z/span);
    const bin=bins.get(key)??[];bin.push(h);bins.set(key,bin);
  }
  const sectors=[...bins.values()].map(list=>{
    const full=nearSector(list,m),far=distantSector(list,m);
    group.add(full.group,far);
    const minX=Math.min(...list.map(h=>h.plan.x)),maxX=Math.max(...list.map(h=>h.plan.x));
    const minZ=Math.min(...list.map(h=>h.plan.z)),maxZ=Math.max(...list.map(h=>h.plan.z));
    return {list,full,far,minX,maxX,minZ,maxZ};
  });
  const leafGeo=doorGeometry(),doors=new THREE.InstancedMesh(leafGeo,m.wood,homes.length);
  doors.name='Folhas móveis';doors.castShadow=doors.receiveShadow=true;
  doors.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
  doors.frustumCulled=false;
  const pose=new THREE.Object3D(),slots=new Map<number,number>();
  const drawDoor=({home,leaf}:Door)=>{
    const index=slots.get(home.id);if(index===undefined)return;
    pose.position.set(leaf.x,leaf.bottom!,leaf.z);pose.rotation.set(0,leaf.rot,0);
    pose.updateMatrix();doors.setMatrixAt(index,pose.matrix);doors.instanceMatrix.needsUpdate=true;
  };
  group.add(doors);
  let lastX=Infinity,lastZ=Infinity;
  const stats={sectors:sectors.length,near:0,distant:0,highDetail:0};
  function sync(p:Vec2){
    if((lastX-p.x)**2+(lastZ-p.z)**2>3**2){
      lastX=p.x;lastZ=p.z;slots.clear();stats.near=0;stats.distant=0;
      for(const {minX,maxX,minZ,maxZ,full,far,list} of sectors){
        const dx=Math.max(minX-p.x,0,p.x-maxX),dz=Math.max(minZ-p.z,0,p.z-maxZ);
        const distance=Math.hypot(dx,dz);
        full.group.visible=distance<(mobile?32:54);
        far.visible=!full.group.visible&&distance<(mobile?320:670);
        if(far.visible)stats.distant++;
        if(!full.group.visible)continue;
        stats.near++;
        for(const home of list){
          const slot=slots.size;slots.set(home.id,slot);
          drawDoor(physics.doors.get(home.id)!);
          const color=[0xe4dfcd,0xb3b1ab,0xe0c6ab,0xbac0bb,0xffefd4][home.id%5];
          doors.setColorAt(slot,tint(color));
        }
      }
      if(doors.instanceColor)doors.instanceColor.needsUpdate=true;
      doors.count=stats.highDetail=slots.size;
      doors.visible=doors.count>0;
    }
    physics.forChangedDoor(drawDoor);
  }
  return {group,stats,sync,triangles:sectors.reduce((n,s)=>n+s.full.triangles,0)+(leafGeo.index!.count/3)*homes.length};
}
