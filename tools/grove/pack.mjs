/**
 * Build compact, repeatable game textures for the grove. The plant atlas
 * is drawn from the seeded branching rules below. Bark is the only scan.
 * Run with a folder of the original CC0 JPGs as documented in docs/GROVE.md.
 */
import {readFile, writeFile, mkdir} from 'node:fs/promises';
import path from 'node:path';
import {createHash} from 'node:crypto';
import sharp from 'sharp';
import {rng} from '../../src/world-layout.ts';

const output='public/grove';
const r=rng(19770416),u=(a,b)=>a+r()*(b-a);
const colour=(rgb,amount=1)=>'rgb('+rgb.map(ch=>Math.max(0,Math.min(255,Math.round(ch*amount)))).join(',')+')';
const n=x=>Math.round(x*10)/10;
const xy=(x,y)=>n(x)+' '+n(y);
const offset=(x,y,a,l)=>[x+Math.sin(a)*l,y-Math.cos(a)*l];
let paths=[];
function ink(path,rgb,light=1){paths.push('<path fill="'+colour(rgb,light)+'" d="'+path+'"/>');}
function stalk(x,y,cx,cy,ex,ey,w,rgb,end=0){
  const a=Math.atan2(ex-x,-(ey-y)),dx=w*Math.cos(a)/2,dy=w*Math.sin(a)/2;
  ink('M'+xy(x-dx,y-dy)+'Q'+xy(cx-dx,cy-dy)+' '+xy(ex-dx*end,ey-dy*end)
    +'L'+xy(ex+dx*end,ey+dy*end)+'Q'+xy(cx+dx,cy+dy)+' '+xy(x+dx,y+dy)+'Z',rgb);
}
function leaf(x,y,a,l,w,rgb,light,vein=false,bend=u(-.65,.65)){
  const c=Math.cos(a),s=Math.sin(a);
  const at=(f,d)=>xy(x+s*l*f+c*w*d,y-c*l*f+s*w*d);
  const base=at(0,0),tip=at(1,bend);
  const left=at(.34,-.54)+','+at(.66,-.65+bend),right=at(.66,.56+bend)+','+at(.34,.64);
  ink('M'+base+'C'+left+','+tip+'C'+right+','+base+'Z',rgb,light);
  if(vein){
    ink('M'+base+'C'+left+','+tip+'Q'+at(.62,.1+bend*.32)+','+base+'Z',rgb,light*u(.67,.92));
    ink('M'+base+'Q'+at(.5,bend*.25-.1)+','+at(.86,bend*.75)+'Q'+at(.5,bend*.25+.06)+','+base+'Z',rgb,light*1.38);
  }
}
function sprig(x,y,a,len,width,depth,kind,brightness){
  const olive=kind==='olive',curve=u(-.22,.22);
  const [cx,cy]=offset(x,y,a,len*.5),[ex,ey]=offset(x,y,a+curve,len);
  const p=t=>[x+(cx-x)*2*t*(1-t)+(ex-x)*t*t,y+(cy-y)*2*t*(1-t)+(ey-y)*t*t];
  const wood=olive?[124,108,79]:[151,136,73];
  stalk(x,y,cx,cy,ex,ey,width,wood,.23);
  if(depth>0){
    const nodes=depth===2?6:4;
    for(let i=0;i<nodes;i++){
      const t=.12+(i+.1)*.8/nodes;
      for(const sign of [-1,1]){
        if(r()<.06)continue;
        const [sx,sy]=p(t+u(-.04,.04));
        sprig(sx,sy,a+2*curve*t+sign*u(.34,1.05),len*u(.37,.62)*(1-.48*t),width*.5,depth-1,kind,brightness*u(.79,1.17));
      }
    }
  }
  if(depth>1)return;
  const nodes=depth?6:olive?6:8;
  const length=len/(depth?2.8:1)*(olive?.37:.47);
  for(let i=0;i<nodes;i++){
    const t=.12+i*.86/nodes;
    for(const sign of [-1,1]){
      if(r()<.1)continue;
      const [sx,sy]=p(t+u(-.037,.037));
      const phi=a+2*curve*t+sign*u(.31,1.20)*(1-.28*t);
      const hue=olive?(r()<.34?[159,170,142]:[102,122,81]):(r()<.15?[176,163,97]:[128,141,80]);
      const size=length*u(.73,1.38)*(1-.34*t);
      leaf(sx,sy,phi,size,size*(olive?u(.106,.23):u(.17,.41)),hue,brightness*u(.71,1.2)*(.83+t*.28),size>27);
    }
  }
  if(depth===0&&olive&&r()<.22){
    for(let i=0;i<4;i++){
      const [fx,fy]=p(u(.23,.71)),s=len*.076;
      leaf(fx,fy,Math.PI+u(-.2,.2),s,s*.78,[83,82,51],1.05);
    }
  }
}

function cluster(olive,wide){
  for(let i=0;i<(wide?8:4);i++){
    const a=u(-.82,.82);
    sprig(500+u(-18,18),966,a,u(390,610)*(1-.4*Math.abs(a)),wide?11:16,wide?2:1,olive?'olive':'sage',u(.75,1.1));
  }
  sprig(500,980,u(-.18,.18),wide?602:694,21,wide?2:1,olive?'olive':'sage',1.05);
}
function grass(dry,seeds){
  // Tufts shaped one blade at a time. The strand ends are pointy and vary in height.
  const count=seeds?74:132;
  for(let i=0;i<count;i++){
    const x=u(363,637),a=(x-500)*.0021+u(-.45,.45),h=u(230,875)*(1-Math.abs(a)*.5);
    const [ex,ey]=offset(x,980,a,h);
    const green=dry?[188,165,100]:[140,142,68];
    const hue=i%3===0?[214,185,121]:green;
    stalk(x,980,x+u(-49,49),980-h*u(.52,.93),ex,ey,u(5,20),hue.map(v=>v*u(.71,1.06)),seeds?.33:0);
    if(seeds&&r()<.47){
      for(let j=0;j<15;j++){
        const [xx,yy]=offset(ex,ey,a,j*4);
        const side=j%2?1:-1;
        leaf(xx,yy,a+side*u(.26,.95),u(15,34),u(3,8),[230,193,114],u(.67,1.11));
      }
    }
  }
}
function reeds(){
  for(let i=0;i<31;i++){
    const x=u(345,670),lean=(x-505)*.0006+u(-.2,.2);
    const len=u(565,902)*(1-.46*Math.abs(lean)),shade=u(.58,1.04);
    const [ex,ey]=offset(x,987,lean,len);
    const rgb=(i%5===0?[208,172,90]:[127,143,70]).map(v=>v*shade);
    stalk(x,988,x+u(-30,30),987-.64*len,ex,ey,u(9,17),rgb,.55);
    for(let j=0;j<8;j++){
      const f=u(.09,.89);
      const [bx,by]=offset(x,987,lean,len*f);
      const d=(r()<.5?1:-1)*u(102,225);
      stalk(bx,by,bx+.24*d,by-182,bx+d,by-u(37,153),u(13,32),rgb.map(v=>v*u(.9,1.24)));
    }
    if(i%3===0){
      for(let j=0;j<24;j++){
        const [x,y]=offset(ex,ey,lean,j*2.3);
        leaf(x,y,lean+u(-.94,.94),u(15,41),u(6,12),[192,168,101],u(.66,1.07));
      }
    }
  }
}
function palm(){
  const rachis=t=>[24+t*1945,507+Math.sin(t*Math.PI)*17];
  stalk(18,507,880,546,1973,507,42,[159,151,72],.21);
  for(let i=0;i<103;i++){
    for(const sign of [-1,1]){
      const t=.047+(i+r())*.935/103,[x,y]=rachis(t);
      const a=Math.PI/2+sign*(u(.96,1.54)-t*t*.54);
      const l=60+Math.pow(Math.sin(t**.68*Math.PI),.57)*u(298,417);
      const rgb=i%5===0?[116,139,77]:i%3===0?[154,164,102]:[88,116,66];
      const size=Math.min(l,(1965-x)/Math.sin(a));
      leaf(x,y,a,size,u(11,26),rgb,u(.71,1.18),true,u(-3.2,.35)*sign);
    }
  }
}
const atlas=[];
function tile(x,y,w,h,draw){
  paths=[];draw();
  atlas.push('<svg x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" viewBox="0 0 '+(w===h?1000:2000)+' 1000" overflow="hidden"><g transform="translate('+(w===h?18:36)+' 18) scale(.964)">'+paths.join('')+'</g></svg>');
}
tile(0,0,1024,1024,()=>cluster(true,false));
tile(1024,0,1024,1024,()=>cluster(false,false));
tile(0,1024,512,512,()=>cluster(true,true));
tile(512,1024,512,512,()=>cluster(false,true));
tile(1024,1024,512,512,()=>grass(false,false));
tile(1536,1024,512,512,()=>grass(true,true));
tile(0,1536,1024,512,palm);
tile(1024,1536,512,512,reeds);
tile(1536,1536,512,512,()=>grass(false,true));
const svg=Buffer.from('<svg xmlns="http://www.w3.org/2000/svg" width="2048" height="2048">'+atlas.join('')+'</svg>');

await mkdir(output,{recursive:true});
const metadata={
  scanLicense:'CC0-1.0',licenseVerified:'https://polyhaven.com/license',generated:'tools/grove/pack.mjs',
  foliage:'Original botanical pattern generated from seeded branches, leaves, pinnae and seed heads.',
  scans:[],artifacts:[],
};
const digest=(buf,alg='sha256')=>createHash(alg).update(buf).digest('hex');
async function pack(key,source,width,quality){
  const {data,info}=await sharp(source,{unlimited:true}).resize({width}).webp({quality,alphaQuality:93,smartSubsample:true,effort:5}).toBuffer({resolveWithObject:true});
  const sha256=digest(data),file=key+'-'+width+'-'+sha256.slice(0,10)+'.webp';
  metadata.artifacts.push({key,width,height:info.height,file,sha256,bytes:data.length});
  await writeFile(path.join(output,file),data);
  console.log(file,data.length);
}
// An imperceptible alpha level keeps WebP from replacing the unused border
// with black. GPU mip filtering can then retain the colour of narrow leaves.
const {data,info}=await sharp(svg).ensureAlpha().raw().toBuffer({resolveWithObject:true});
for(let y=0;y<info.height;y++)for(let x=0;x<info.width;x++){
  const i=(x+y*info.width)*4;
  if(data[i+3]===0){
    const straw=y>=1024&&x>=1536;
    data[i]=straw?179:111;data[i+1]=straw?154:124;data[i+2]=straw?99:77;data[i+3]=1;
  }else{
    const light=1+u(-.088,.088)+.042*Math.sin(.6*x+.24*y)*Math.cos(.092*y-.26*x);
    for(let j=i;j<i+3;j++)data[j]=Math.min(255,Math.round(data[j]*light));
  }
}
const pattern=await sharp(data,{raw:info}).png().toBuffer();
for(const size of [1024,2048])await pack('leaf',pattern,size,89);
for(const [key,id,authors,width] of [
  ['olive','bark_willow_02',['Charlotte Baglioni'],1024],
  ['palm','palm_tree_bark',['Dimitrios Savva','Rico Cilliers'],512],
]){
  const source=JSON.parse(await readFile(path.join(process.argv[2],id+'.json'),'utf8'));
  const description={id,authors,url:'https://polyhaven.com/a/'+id,source:[]};
  for(const layer of ['Diffuse','nor_gl']){
    const f=source[layer]['1k'].jpg;
    const b=await readFile(path.join(process.argv[2],id+'-'+layer+'.jpg'));
    if(digest(b,'md5')!==f.md5)throw Error('Source MD5 mismatch: '+id);
    description.source.push({layer,url:f.url,sha256:digest(b),bytes:b.length});
    for(const size of [width/2,width])await pack(key+(layer==='Diffuse'?'-colour':'-normal'),b,size,layer==='Diffuse'?86:82);
  }
  metadata.scans.push(description);
}
await writeFile(path.join(output,'SOURCES.json'),JSON.stringify(metadata,null,2)+'\n');
const files=metadata.artifacts.map(({key,width,file})=>[key,width,file]);
await writeFile('src/grove-textures.ts','// Generated by tools/grove/pack.mjs. Provenance in public/grove/SOURCES.json.\n'
  +'export const textures=[\n  '+files.map(f=>JSON.stringify(f)).join(',\n  ')+',\n] as const;\n');
