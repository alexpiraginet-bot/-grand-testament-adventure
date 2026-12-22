import * as THREE from 'three/webgpu';
import {attribute,varying} from 'three/tsl';

const tau=Math.PI*2;
const {clamp,smoothstep}=THREE.MathUtils;

// Small, original Galilee cichlids. Local +X is the snout, +Y dorsal.
// Countershading is carried by the mesh; this small shared swatch adds
// overlapping scales, faint bars, a lateral line and the gill cover.
function scales(mobile:boolean){
  const w=mobile?128:256,h=w/2,pixels=new Uint8Array(w*h*4);
  for(let j=0;j<h;j++)for(let i=0;i<w;i++){
    const u=(i+.5)/w,v=(j+.5)/h,x=(u-.05)/.73,y=(v-.5)/.84;
    const row=Math.floor(12*v),a=(x*23+row*.5)%1-.5,b=v*12-row-.5;
    const arc=a+1.18*b*b;
    const shine=1+.162*Math.exp(-64*(arc-.07)**2)-.23*Math.exp(-112*(arc-.28)**2);
    const bar=(.5+.5*Math.cos(tau*(7.2*x+.12*Math.sin(11*y)+.08*Math.sin(x*34))))**2;
    const lateral=.09*Math.exp(-760*(y-.046+.031*Math.sin(6*x))**2);
    const cover=Math.exp(-4600*(x-.284+.69*y*y)**2);
    const pigment=(1-.24*bar-lateral)*shine;
    const body=1+(pigment-1)*smoothstep(x,.25,.36)-.37*cover;
    const value=u>.84?255:clamp(Math.round(225*body),58,255);
    const k=4*(j*w+i);
    pixels[k]=pixels[k+1]=pixels[k+2]=value;pixels[k+3]=255;
  }
  const map=new THREE.DataTexture(pixels,w,h);
  map.name='Escamas · Genesaré';
  map.generateMipmaps=true;map.minFilter=THREE.LinearMipmapLinearFilter;
  map.magFilter=THREE.LinearFilter;map.needsUpdate=true;
  return map;
}

// Each station gives X, back, belly and half breadth as fractions of
// total length. A compressed oval narrows into a short caudal peduncle.
const profile=[
  [-.315,.044,-.042,.012],[-.26,.060,-.049,.021],[-.203,.072,-.064,.031],
  [-.13,.114,-.095,.048],[-.066,.139,-.129,.061],[.015,.155,-.151,.076],
  [.097,.16,-.157,.082],[.18,.154,-.151,.08],[.25,.14,-.132,.072],
  [.31,.118,-.108,.062],[.37,.088,-.087,.052],[.43,.051,-.064,.036],
  [.478,.011,-.038,.023],[.499,-.008,-.029,.013],
];

function body(mobile:boolean){
  const geometry=new THREE.BufferGeometry();
  const positions:number[]=[],colours:number[]=[],uvs:number[]=[],indices:number[]=[],fins:number[]=[];
  const shade=new THREE.Color();
  function vertex(x:number,y:number,z:number,hex:number,k=1,fin=0,u=.94,v=.5){
    positions.push(x,y,z);fins.push(fin);uvs.push(u,v);
    shade.setHex(hex).multiplyScalar(k);
    colours.push(shade.r,shade.g,shade.b);
    return fins.length-1;
  }
  const quad=(a:number,b:number,c:number,d:number)=>indices.push(a,b,c,c,d,a);
  const around=mobile?10:16;
  for(const [x,back,belly,width] of profile){
    for(let i=0;i<around;i++){
      const p=i*tau/around,s=Math.cos(p),y=(back+belly+s*(back-belly))*.5;
      const colour=s>.82?0x435754:s>.40?0x829883:s>.01?0xb4bc91:s>-.54?0xb7c8b1:0xe3e1c1;
      const j=vertex(x,y,width*Math.sin(p),colour,1.14,0,.05+.73*(.5-x)/.815,.5+y*2.15);
      const next=i===around-1?j-i:j+1;
      if(j>=around)quad(j-around,next-around,next,j);
    }
  }
  const nose=fins.length-around;
  for(let i=1;i<around-1;i++)indices.push(0,i+1,i,nose,nose+i,nose+i+1);

  // Fan membranes are double sided. Rays and scalloped edges share the
  // same vertices, including the point at which each pectoral hinges.
  const rays=mobile?8:16;
  for(let i=0;i<=rays;i++){
    const t=i/rays*2-1,k=i%2?.88:1.12;
    for(const r of [0,.65,1]){
      const j=vertex(-.289-r*(.211-.018*t*t),t*(.034+.078*r),.002*t*r,
        r===1?0xb98462:0x869476,k*(r===.65?.74:1));
      if(i&&r)quad(j-4,j-1,j,j-3);
    }
  }
  for(const sign of [-1,1]){
    const dorsal=sign===1,n=dorsal?rays+4:rays/2;
    for(let i=0;i<=n;i++){
      const t=i/n,x=(dorsal?.274:.012)-(dorsal?.496:.247)*t;
      const edge=dorsal?.158-.09*((x-.09)/.33)**2:.145+.424*x;
      const h=(dorsal?.042:.060)*Math.sin(Math.PI*t)**.54+.012+(i%2?-.005:.004);
      const y=sign*edge;
      vertex(x,y*.73,0,0x657862);
      const j=vertex(x-.056-.039*t,y+sign*h,0,dorsal?0x889467:0xb08a65,i%2?.8:1.19);
      if(i)quad(j-3,j-2,j,j-1);
    }
    for(const pelvic of [false,true]){
      for(let i=0;i<=6;i++){
        const u=i/6,r=.76+.24*Math.sin(Math.PI*u);
        const x=pelvic?.141:.242,y=pelvic?-.11:-.006,z=pelvic?.031:.065;
        vertex(x-u*.022,y-u*.035,sign*z,0x687963);
        const j=vertex(x-(pelvic?.105:.17)*r,y-u*(pelvic?.068:.105)+.01,
          sign*(z+(pelvic?.034:.071)*r),pelvic?0xb58c6b:0xb4b787,i%2?.78:1.14,pelvic?0:sign*r);
        if(i)quad(j-3,j-2,j,j-1);
      }
    }

    // Small convex amber iris, pupil and a restrained glint on both sides.
    const eyeX=.378,eyeY=.024,eyeZ=.052,steps=mobile?7:10;
    const pupil=vertex(eyeX,eyeY,sign*(eyeZ+.008),0x142127);
    for(const [r,depth,hex] of [[.013,.007,0x0d171a],[.017,.006,0xe1bd6f],[.024,.004,0xd39e4d],[.028,-.009,0x374937]]){
      for(let i=0;i<steps;i++){
        const a=tau*i/steps,dx=Math.cos(a)*r;
        const j=vertex(eyeX+dx,eyeY+Math.sin(a)*r,sign*(eyeZ+depth-.23*dx),hex);
        const next=i===steps-1?j-i:j+1;
        if(j===pupil+i+1)indices.push(pupil,j,next);
        else quad(j-steps,next-steps,next,j);
      }
    }
    const g=vertex(eyeX+.002,eyeY+.004,sign*(eyeZ+.009),0xe2ebd5);
    vertex(eyeX+.011,eyeY+.006,sign*(eyeZ+.008),0xe2ebd5);
    vertex(eyeX+.006,eyeY+.012,sign*(eyeZ+.008),0xe2ebd5);
    indices.push(g,g+1,g+2);
    const lip=vertex(.5,-.015,0,0x443530);
    vertex(.49,-.018,sign*.022,0x514237);vertex(.448,-.024,sign*.036,0x514237);
    vertex(.49,-.024,sign*.022,0x443530);quad(lip,lip+1,lip+2,lip+3);
  }
  geometry.setIndex(indices);
  const rest=new THREE.Float32BufferAttribute(positions,3);
  geometry.setAttribute('position',rest);
  geometry.setAttribute('color',new THREE.Float32BufferAttribute(colours,3));
  geometry.setAttribute('uv',new THREE.Float32BufferAttribute(uvs,2));
  geometry.computeVertexNormals();
  const normals=geometry.getAttribute('normal');
  geometry.morphTargetsRelative=true;
  geometry.morphAttributes.position=[];geometry.morphAttributes.normal=[];
  // A travelling wave is the weighted sum of two quadrature shapes.
  // Its derivative rotates each cross-section. Fins have their own beat.
  for(let mode=0;mode<3;mode++){
    const pose=rest.clone();
    for(let i=0;i<pose.count;i++){
      const x=rest.getX(i),y=rest.getY(i),z=rest.getZ(i),f=fins[i];
      if(mode===2){
        pose.setXYZ(i,x+.022*Math.abs(f),y+.026*Math.abs(f),z+.036*f);
      }else{
        const s=.5-x,phase=mode*Math.PI/2-5.1*s;
        const a=.006+.089*s**2.7,b=.089*2.7*s**1.7;
        pose.setXYZ(i,x+z*(b*Math.sin(phase)-5.1*a*Math.cos(phase)),y,z+a*Math.sin(phase));
      }
    }
    geometry.setAttribute('position',pose);geometry.deleteAttribute('normal');geometry.computeVertexNormals();
    const bent=geometry.getAttribute('normal');
    for(let i=0;i<positions.length;i++){
      pose.array[i]-=rest.array[i];bent.array[i]-=normals.array[i];
    }
    geometry.morphAttributes.position.push(pose);
    geometry.morphAttributes.normal.push(bent);
  }
  geometry.setAttribute('position',rest);geometry.setAttribute('normal',normals);
  geometry.computeBoundingSphere();
  return geometry;
}

export function tilapiaBatch(mobile:boolean,count:number){
  const geometry=body(mobile),map=scales(mobile);
  const fade=new THREE.InstancedBufferAttribute(new Float32Array(count),1);
  geometry.setAttribute('visibility',fade);
  // Dithered coverage avoids sorting one translucent fish against another.
  const mat=new THREE.MeshStandardNodeMaterial({map,vertexColors:true,roughness:.39,metalness:.09,
    side:THREE.DoubleSide,alphaHash:true,alphaTest:.002});
  mat.opacityNode=varying(attribute('visibility','float'));
  const mesh=new THREE.InstancedMesh(geometry,mat,count),sample=new THREE.Mesh(geometry,mat);
  mesh.name='Tilápias · Lago de Genesaré';
  mesh.frustumCulled=false;
  mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
  const weights=sample.morphTargetInfluences!;
  // Even a hidden batch can be precompiled before its first visible frame.
  mesh.setMorphAt(0,sample);
  function animate(i:number,phase:number,amplitude:number,flutter:number,opacity:number){
    weights[0]=amplitude*Math.sin(phase);weights[1]=amplitude*Math.cos(phase);weights[2]=flutter;
    mesh.setMorphAt(i,sample);fade.setX(i,opacity);
  }
  function upload(){
    mesh.instanceMatrix.needsUpdate=true;mesh.morphTexture!.needsUpdate=true;fade.needsUpdate=true;
  }
  function dispose(){mesh.dispose();geometry.dispose();map.dispose();mat.dispose();}
  return {mesh,fade,animate,upload,dispose};
}
