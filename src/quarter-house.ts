import * as THREE from 'three/webgpu';
import {Faces,block,tint} from './village-geometry.ts';
import {WALL,type Block,type Dwelling} from './dwelling-plan.ts';
import {rng} from './world-layout.ts';

type Surface='stone'|'earth'|'wood'|'reed'|'paving';
export type CourtMesh={
  material:Surface;name:string;
  position:Float32Array;normal:Float32Array;color:Float32Array;uv:Float32Array;
  index:Uint16Array|Uint32Array;center:[number,number,number];radius:number;
};

// The worker ships just the owned typed arrays. No scene, materials, texture
// maps or physics data are retained in the worker or cloned per response.
function packCourt(f:Faces,material:Surface,name:string):CourtMesh{
  const g=f.geometry(),a=g.attributes,sphere=g.boundingSphere!;
  return {material,name,
    position:a.position.array as Float32Array,normal:a.normal.array as Float32Array,
    color:a.color.array as Float32Array,uv:a.uv.array as Float32Array,
    index:g.index!.array as Uint16Array|Uint32Array,center:sphere.center.toArray(),radius:sphere.radius};
}

export function unpackCourt(part:CourtMesh){
  const g=new THREE.BufferGeometry();
  for(const key of ['position','color','normal','uv'] as const){
    g.setAttribute(key,new THREE.BufferAttribute(part[key],key==='uv'?2:3));
  }
  g.setIndex(new THREE.BufferAttribute(part.index,1));
  g.boundingSphere=new THREE.Sphere(new THREE.Vector3(...part.center),part.radius);
  return g;
}

export function housePalette(h:Dwelling){
  const r=rng(h.id*24571+477);
  const hue=[0x89929d,0x949696,0x7c8894,0x838c95,0xa5a6a4][h.id%5];
  const rock=tint(hue,1.03+r()*.27),plaster=tint(h.id%2?0xdfeaf3:0xf8faf5,1.39+r()*.46);
  return {r,hue,rock,plaster,uniform:.71+r()*.52};
}

/** A ragged plaster edge follows masonry courses. The side faces inherit
 * continuous UVs from the wall, avoiding a separate decal draw per opening. */
function renderPlaster(faces:Faces,p:Block,side:number,color:THREE.Color,seed:number){
  const top=p.top-.015,low=p.bottom+.006;
  if(top-low<.32)return;
  const n=Math.max(2,Math.ceil(p.w/(low>1?.33:.103))),step=p.w/n;
  const border=(x:number)=>{
    const wear=.096*Math.sin(x*3.61+seed)+.061*Math.cos(x*1.92+seed*.85)+.038*Math.sin(x*10.8);
    const ripple=.041*Math.sin(x*20.5+seed*3.721)+.014*Math.sin(x*67.23+seed);
    const peel=.274*Math.max(0,Math.sin(x*1.13+seed))**5+.104*Math.max(0,Math.cos(26.12*x+seed))**6;
    return Math.max(low,Math.min(top-.055,1.047,.29+(seed%4)*.118+wear+ripple+peel));
  };
  const z=p.z+side*(p.d/2+.009);
  // Keep the main PBR projection planar. Only the last few centimetres
  // beside the chipped border are warped to meet the irregular contour.
  const band=low>1?low:Math.min(top-.023,1.104);
  if(top-band>.018){
    const edge=p.x-side*p.w/2,far=p.x+side*p.w/2;
    faces.quad([edge,band,z],[far,band,z],[far,top,z],[edge,top,z],color,p.w,top-band,edge*side,band,[.93,.93,.88,.88]);
  }
  if(band===low)return;
  for(let i=0;i<n;i++){
    const x=p.x-side*(p.w/2-i*step),X=x+side*step,a=border(x),b=border(X);
    const y=Math.min(band-.003,Math.max(a,b)+.035);
    if(y<band)faces.quad([x,y,z],[X,y,z],[X,band,z],[x,band,z],color,step,band-y,x*side,y,[.85,.85,.93,.93]);
    faces.quad([x,a,z],[X,b,z],[X,y,z],[x,y,z],color,step,y-(a+b)*.5,x*side,(a+b)*.5,[.65,.77,.85,.85]);
  }
}

export function* buildCourts(homes:Dwelling[]){
  const stone=new Faces(2.16),wood=new Faces(.96),earth=new Faces(2.05),reed=new Faces(1.6),paving=new Faces(2.42);
  const beams=[0xbf9871,0xc39a72,0x957456,0xad8867].map(c=>tint(c));
  for(const h of homes){
    const b=h.plan,w=b.w/2,d=b.d/2;
    const {r,hue,rock,plaster,uniform}=housePalette(h);
    const beam=beams[h.id%beams.length];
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
    // Yield after each house. The prefetcher can pause work between
    // neighbouring houses without touching visible meshes.
    yield;
  }
  const layers=[packCourt(stone,'stone','Basalto / alvenaria e soleiras')];yield;
  layers.push(packCourt(earth,'earth','Terra batida e reboco'));yield;
  layers.push(packCourt(wood,'wood','Vigas, vergas e ombreiras'));yield;
  layers.push(packCourt(reed,'reed','Ramos e palha'));yield;
  layers.push(packCourt(paving,'paving','Lajes dos pátios'));
  return layers;
}
