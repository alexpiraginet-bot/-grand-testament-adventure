/** The same metric profile drives the intact wheel-thrown vessel and the
 * angular sectors separated by a fracture. Y=0 is the contact plane. */
export type ClayKind='jar'|'bowl';
export type ClaySection=readonly [radius:number,height:number,shade?:number,colour?:'rim'|'slip'];
export const CLAY_SECTIONS:Record<ClayKind,readonly ClaySection[]>={jar:[
    [.0004,0,.32],[.091,0,.45],[.096,.006,.67],[.096,.014,.79],[.089,.02,.55],[.095,.026,.8],
    [.116,.055,.95],[.146,.105],[.158,.139],[.162,.167],[.162,.191],[.157,.221],[.149,.244],
    [.143,.258],[.131,.271],[.105,.29],[.081,.302],[.062,.316],[.058,.324],[.058,.349],
    [.062,.36],[.079,.366,.86,'rim'],[.081,.372,1,'rim'],[.081,.386,1,'rim'],
    [.077,.392,1,'rim'],[.068,.394,1,'rim'],[.054,.394,1,'rim'],[.05,.39,.75,'rim'],
    [.048,.363,.56],[.047,.332,.21],[.054,.318,.12],[.081,.29,.065],[.002,.235,.023],
  ],bowl:[
    [.001,0,.4],[.077,0,.65],[.081,.005,.7],[.081,.016],[.079,.02,.61],[.101,.03,.82],
    [.132,.055],[.148,.077],[.161,.104],[.164,.117],[.17,.123,1,'rim'],[.171,.13,1,'rim'],
    [.168,.134,1,'rim'],[.156,.134,1,'rim'],[.152,.128,1,'rim'],[.145,.109,1,'slip'],
    [.136,.086,.95,'slip'],[.112,.059,.85,'slip'],[.079,.044,.78,'slip'],[.054,.041,.77,'rim'],
    [.05,.041,.77,'rim'],[.047,.041,.77,'slip'],[.001,.041,.77,'slip'],
  ]};
export const HANDLE_PATH=[
  [.054,.34],[.098,.351],[.156,.352],[.178,.334],[.181,.31],[.173,.277],[.149,.238],[.14,.227],
] as const;

type Vertex=[x:number,y:number,z:number,u:number,v:number];
type Triangle=[a:Vertex,b:Vertex,c:Vertex,side:'outside'|'inside'|'edge'];
export type ShardShape={
  x:number;y:number;z:number;yaw:number;tilt:number;radius:number;
  triangles:Triangle[];supports:readonly Vertex[];
};
const TAU=Math.PI*2;
const lerp=(a:number,b:number,t:number)=>a+t*(b-a);
function radiusAt(kind:ClayKind,h:number){
  const profile=CLAY_SECTIONS[kind];
  for(let i=1;i<profile.length;i++){
    const [r,y]=profile[i];
    if(y<h)continue;
    const [p,z]=profile[i-1];
    return y>z?lerp(p,r,(h-z)/(y-z)):r;
  }
  return .05;
}

/** The two handles pull away at their joints. Bake the profile in an XZ
 * plane so the same vertical support solver lets it fall flat. */
function handle(sign:number):ShardShape{
  const x=.126*sign,y=.298;
  const supports:Vertex[]=[],triangles:Triangle[]=[];
  const count=8;
  let radius=0;
  const rings=HANDLE_PATH.map(([u,v],i)=>{
    const [x1,y1]=HANDLE_PATH[Math.max(0,i-1)];
    const [x2,y2]=HANDLE_PATH[Math.min(HANDLE_PATH.length-1,i+1)];
    const dx=(x2-x1)*sign,dy=y2-y1,len=Math.hypot(dx,dy);
    return Array.from({length:count},(_,j)=>{
      const angle=j*TAU/count,side=.014*Math.cos(angle)/len;
      const a=sign*u-x-dy*side,b=-(.002*Math.sin(v*42)+.017*Math.sin(angle)),c=v-y+dx*side;
      const corner:Vertex=[a,b,c,j/count,.02];
      supports.push(corner);
      radius=Math.max(radius,Math.hypot(a,b,c));
      return corner;
    });
  });
  for(let i=0;i<rings.length;i++){
    const first=i===0,last=i===rings.length-1;
    const [px,py]=HANDLE_PATH[i];
    const center:Vertex=[sign*px-x,-.002*Math.sin(py*42),py-y,.5,.02];
    for(let j=0;j<count;j++){
      const k=(j+1)%count,a=rings[i][j],b=rings[i][k];
      if(first)triangles.push([center,b,a,'edge']);
      if(last)triangles.push([center,a,b,'edge']);
      else{
        const c=rings[i+1][k],d=rings[i+1][j];
        triangles.push([a,b,c,'outside'],[c,d,a,'outside']);
      }
    }
  }
  return {x,y,z:0,yaw:0,tilt:-Math.PI/2,radius,triangles,supports};
}

const plan={
  jar:{columns:6,levels:[.004,.138,.266,.344,.394]},
  bowl:{columns:7,levels:[.004,.075,.134]},
};
// Each column has one piece of the foot plus one for each height band.
export const MAX_PARTS=Math.max(plan.jar.columns*plan.jar.levels.length+2,plan.bowl.columns*plan.bowl.levels.length);

/** Cut along shared staggered seams in angle/height coordinates. Each
 * sector retains UVs of the decoration, an inner surface and exposed edges.
 * A local Y axis normal to the clay lets a piece settle wide side down.
 */
function cuts(kind:ClayKind){
  const jar=kind==='jar',{columns,levels}=plan[kind];
  const shapes:ShardShape[]=[];
  const rim=levels.at(-1)!;
  function knot(i:number,j:number){
    const a=i*TAU/columns;
    const t=a+(.145*Math.cos(a*2+j*5)+.115*Math.sin(a+2.4*j));
    const s=j===0||j===levels.length-1?0:.22*Math.min(levels[j+1]-levels[j],levels[j]-levels[j-1]);
    return {t,h:levels[j]+s*Math.sin(a*3+4*j)};
  }
  function sector(i:number,j:number,foot:boolean){
    const a=knot(i,j),b=knot(i+1,j),c=knot(i,j+1),d=knot(i+1,j+1);
    const at=(u:number,v:number)=>{
      const t=lerp(lerp(a.t,b.t,u),lerp(c.t,d.t,u),v);
      const h=lerp(lerp(a.h,b.h,u),lerp(c.h,d.h,u),v);
      if(foot)return {t:lerp(a.t,b.t,u),h:.005,r:lerp(.0003,jar?.094:.079,v)};
      return {t,h,r:radiusAt(kind,h)-.005};
    };
    const {t,h,r}=at(.5,.5),start=at(.5,0),end=at(.5,1);
    const dr=end.r-start.r,dh=end.h-start.h;
    const tilt=-Math.atan2(dh,-dr);
    const yaw=-Math.PI*.5-t;
    const x=r*Math.cos(t),z=r*Math.sin(t);
    const supports:Vertex[]=[],triangles:Triangle[]=[];
    let radius=0;
    const local=(u:number,v:number,side:1|-1):Vertex=>{
      const p=at(u,v);
      const rad=p.r+(foot?0:.005*side),height=p.h-(foot?.005*side:0);
      const dx=rad*Math.cos(p.t)-x,dz=rad*Math.sin(p.t)-z,dy=height-h;
      const radial=dx*Math.cos(t)+dz*Math.sin(t);
      const value:Vertex=[
        dz*Math.cos(t)-dx*Math.sin(t),
        dy*Math.cos(tilt)-radial*Math.sin(tilt),
        -dy*Math.sin(tilt)-radial*Math.cos(tilt),
        p.t/TAU,p.h/rim*.85+.08,
      ];
      radius=Math.max(radius,Math.hypot(dx,dy,dz));
      supports.push(value);
      return value;
    };
    const cells=(side:1|-1)=>Array.from({length:3},(_,j)=>Array.from({length:3},(_,i)=>local(i*.5,j*.5,side)));
    const outer=cells(1),inner=cells(-1);
    const quad=(u:Vertex,v:Vertex,w:Vertex,x:Vertex,y:Triangle[3])=>{
      triangles.push([u,v,w,y],[w,x,u,y]);
    };
    for(let j=0;j<2;j++)for(let k=0;k<2;k++){
      quad(outer[j][k],outer[j+1][k],outer[j+1][k+1],outer[j][k+1],'outside');
      quad(inner[j][k],inner[j][k+1],inner[j+1][k+1],inner[j+1][k],'inside');
    }
    for(let k=0;k<2;k++){
      quad(outer[0][k],outer[0][k+1],inner[0][k+1],inner[0][k],'edge');
      quad(outer[2][k],inner[2][k],inner[2][k+1],outer[2][k+1],'edge');
      quad(outer[k][0],inner[k][0],inner[k+1][0],outer[k+1][0],'edge');
      quad(outer[k][2],outer[k+1][2],inner[k+1][2],inner[k][2],'edge');
    }
    return {x,y:h,z,yaw,tilt,radius,triangles,supports};
  }
  for(let i=0;i<columns;i++){
    for(let j=0;j<levels.length-1;j++)shapes.push(sector(i,j,false));
    shapes.push(sector(i,0,true));
  }
  if(jar)shapes.push(handle(-1),handle(1));
  return shapes;
}
const kit:Partial<Record<ClayKind,ShardShape[]>>={};
export function fractureKit(kind:ClayKind){
  return kit[kind]??=cuts(kind);
}
