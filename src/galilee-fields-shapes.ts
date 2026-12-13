import * as THREE from 'three/webgpu';
import {attribute,diffuseColor,positionLocal,uniform,vec3} from 'three/tsl';
import {mergeGeometries} from 'three/addons/utils/BufferGeometryUtils.js';
import {smallPlant} from './grove-shapes.ts';
import {rng} from './world-layout.ts';
import type {Crop} from './galilee-fields-layout.ts';

type Shared={close:THREE.Material;stone:THREE.Material};
type Part=[THREE.BufferGeometry,THREE.Material];
const TAU=Math.PI*2;

/** A repeating four-metre stand of stalks, individual leaves, awns and ears.
 * The plot contributes its own base colour and ripeness via instanceColor. */
function ears(){
  const w=1024,h=256,data=new Uint8Array(w*h*4),draw=rng(517013);
  for(let i=0;i<data.length;i+=4){data[i]=187;data[i+1]=172;data[i+2]=129;}
  function stroke(x:number,y:number,X:number,Y:number,r:number,g:number,b:number){
    const n=Math.max(1,Math.ceil(2*Math.max(Math.abs(X-x),Math.abs(Y-y))));
    for(let i=0;i<=n;i++){
      const j=Math.round(2*(y+(Y-y)*i/n));
      if(j<0||j>=h)continue;
      const k=(j*w+(Math.round(2*(x+(X-x)*i/n))&(w-1)))*4;
      data[k]=r;data[k+1]=g;data[k+2]=b;data[k+3]=255;
    }
  }
  for(let i=0;i<147;i++){
    const x=draw()*w/2,y=65+draw()*39,lean=draw()*36-14;
    const light=.51+draw()*.46,tip=x+lean;
    stroke(x,0,tip,y,191*light,187*light,134*light);
    if(i%2===0)stroke(x+.5,0,tip+.5,y,235*light,222*light,166*light);
    for(let k=0;k<2;k++){
      const h=.18+draw()*.53,px=x+h*lean,py=y*h;
      const side=k===1?-1:1,L=4+draw()*13,H=9+draw()*11;
      for(let j=0;j<3;j++){
        stroke(px+j*.54,py,px+side*L+j*.28,py+H,167*light,198*light,107*light);
        stroke(px+side*L+j*.28,py+H,px+side*(L+4),py+H-3,198*light,206*light,135*light);
      }
    }
    for(let j=0;j<6;j++){
      const u=tip+.38*j,v=y+1.7*j;
      for(const side of [-1,1]){
        const edge=u+side*1.45;
        stroke(u,v,edge,v+2,218*light,182*light,123*light);
        stroke(u,v+.55,edge,v+2.55,253*light,227*light,140*light);
        stroke(u,v+1.05,edge,v+3.05,255*light,248*light,204*light);
        if(j>2)stroke(edge,v+3,edge+side*1.82,v+6+draw()*5,246*light,225*light,162*light);
      }
    }
  }
  const tex=new THREE.DataTexture(data,w,h);
  tex.name='Espigas e folhas';
  tex.wrapS=THREE.RepeatWrapping;tex.anisotropy=2;
  tex.magFilter=THREE.LinearFilter;tex.minFilter=THREE.LinearMipmapLinearFilter;
  tex.generateMipmaps=true;tex.needsUpdate=true;
  return tex;
}

/** Two rows share a transform. The near canopy has backing sprays perpendicular
 * to the drills so walking lengthwise through the field also reveals volume. */
function cereal(tier:number){
  const pos:number[]=[],uv:number[]=[],color:number[]=[],sway:number[]=[],indices:number[]=[];
  const r=rng(53818),steps=[8,4,1][tier];
  function strip(ax:number,az:number,bx:number,bz:number,gain:number,n:number){
    const start=pos.length/3,offset=r(),run=Math.hypot(bx-ax,bz-az);
    for(let i=0;i<=n;i++){
      const u=i/n,x=ax+u*(bx-ax)+(r()-.5)*.03,z=az+u*(bz-az)+(r()-.5)*.044;
      const lift=(.88+.24*r())*gain,tone=.81+r()*.25;
      pos.push(x,-.17,z,x+(r()-.4)*.042,lift,z+(r()-.44)*.051);
      color.push(.23,.24,.18,tone,tone,tone);
      const s=offset+u*run;
      uv.push(s,0,s,1);sway.push(0,.059+lift*.05);
      const a=start+2*i;
      if(i)indices.push(a-2,a-1,a,a-1,a+1,a);
    }
  }
  for(const z of [-.25,.25]){
    // Keep stalks upright. Introduce small changes in bearing to avoid the
    // hard triangular ridges of two converging sheets seen from the end.
    for(const side of [-1,1]){
      const offset=z+side*.104;
      strip(-.5,offset,.5,offset,.94,steps);
      if(!tier)strip(-.48,z+side*.044,.48,z+side*.061,1.03,steps);
    }
    if(tier<2)strip(-.5,z,.5,z,1.05,steps);
    if(tier===2)strip(-.5,z+.078,.5,z-.079,1.1,1);
    const count=[12,6,2][tier];
    for(let i=0;i<count;i++){
      const x=-.42+(i+r()*.82)*.84/count,d=(r()-.5)*.176,half=.071+r()*.076;
      const z0=z+(r()-.5)*.068;
      strip(x-d,z0-half,x+d,z0+half,.8+r()*.31,tier?1:2);
    }
  }
  const g=new THREE.BufferGeometry();
  g.setAttribute('position',new THREE.Float32BufferAttribute(pos,3));
  g.setAttribute('uv',new THREE.Float32BufferAttribute(uv,2));
  g.setAttribute('color',new THREE.Float32BufferAttribute(color,3));
  g.setAttribute('sway',new THREE.Float32BufferAttribute(sway,1));
  g.setIndex(indices);g.computeVertexNormals();g.computeBoundingSphere();
  return g;
}

function edgePlant(reed:boolean){
  const r=rng(reed?38185:38291),source=smallPlant(reed?'reed':'grass','lane');
  const clump=[source];
  for(let i=0;i<(reed?3:5);i++){
    const a=i*2.39996,d=.24+r()*.29,s=.35+r()*.43;
    clump.push(source.clone().scale(s,s,s).rotateY(r()*TAU)
      .translate(d*Math.cos(a),-.01,d*Math.sin(a)));
  }
  if(reed){
    const shoots=smallPlant('herb','lane');
    for(let i=0;i<5;i++){
      const a=i*2.39996+.67,d=.53+r()*.27,w=.81+r()*.63;
      clump.push(shoots.clone().scale(w,.66+r()*.75,w).rotateY(a+.42)
        .translate(d*Math.cos(a),-.02,d*Math.sin(a)));
    }
    shoots.dispose();
  }
  const out=mergeGeometries(clump);
  for(const g of clump)g.dispose();
  out.computeBoundingSphere();return out;
}

function shingle(){
  const pos:number[]=[],uv:number[]=[],tint:number[]=[],r=rng(15479);
  for(let i=0;i<8;i++){
    const angle=i*2.39996,d=i===0?0:.16+r()*.62;
    const x=d*Math.cos(angle),z=d*Math.sin(angle);
    const size=i===0?.168:.032+r()*.064;
    const light=.18+r()*.24;
    function vertex(a:number,s:number,t:number,tone:number){
      const px=x+Math.cos(a)*size*s,pz=z+Math.sin(a)*size*s*.7;
      const l=light*tone;
      pos.push(px,t*size,pz);uv.push(px*2,pz*2);tint.push(l,l,l*.95);
    }
    const cols=i===0?8:5;
    for(let k=0;k<cols;k++){
      const a=TAU*k/cols,b=TAU*(k+1)/cols;
      vertex(a,1,-.39,.28);vertex(b,.71,.43,.92);vertex(b,1,-.39,.28);
      vertex(a,1,-.39,.28);vertex(a,.71,.43,.92);vertex(b,.71,.43,.92);
      vertex(a,.71,.43,.92);vertex(0,.04,.67,1.27);vertex(b,.71,.43,.92);
    }
  }
  const g=new THREE.BufferGeometry();
  g.setAttribute('position',new THREE.Float32BufferAttribute(pos,3));
  g.setAttribute('uv',new THREE.Float32BufferAttribute(uv,2));
  g.setAttribute('color',new THREE.Float32BufferAttribute(tint,3));
  g.computeVertexNormals();g.computeBoundingSphere();return g;
}

export function fieldShapes(shared:Shared){
  const grain=ears(),clock=uniform(0),pieces:THREE.BufferGeometry[]=[];
  const material=new THREE.MeshStandardNodeMaterial({map:grain,roughness:.92,vertexColors:true,
    side:THREE.DoubleSide,alphaTest:.235});
  const x=positionLocal.x,z=positionLocal.z;
  const wind=x.mul(.27).add(z.mul(.31)).add(clock.mul(1.34)).sin().mul(.55)
    .add(x.mul(1.44).sub(z.mul(2.82)).add(clock.mul(3.32)).sin().mul(.26));
  material.positionNode=positionLocal.add(vec3(wind,0,wind.mul(.45)).mul(attribute('sway','float')));
  material.emissiveNode=diffuseColor.rgb.mul(.105);
  function parts(kind:Crop,tier:number):Part[]{
    const g=kind==='grain'?cereal(tier):kind==='shingle'?shingle():edgePlant(kind==='rush');
    pieces.push(g);
    return [[g,kind==='grain'?material:kind==='shingle'?shared.stone:shared.close]];
  }
  return {parts,update(t:number){clock.value=t;},dispose(){
    for(const g of pieces)g.dispose();
    grain.dispose();material.dispose();
  }};
}
