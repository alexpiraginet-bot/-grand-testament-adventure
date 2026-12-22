// The permissive simplifier may merge several UV islands. Project the
// collapsed corners onto a common source chart before compacting the LOD.
export function restoreCharts(source){
  const {idx,pos,uv}=source;
  const n=pos.length/3,charts=Uint32Array.from({length:n},(_,i)=>i);
  function root(i){
    while(charts[i]!==i){charts[i]=charts[charts[i]];i=charts[i];}
    return i;
  }
  for(let i=0;i<idx.length;i+=3){
    const a=root(idx[i]);
    charts[root(idx[i+1])]=a;charts[root(idx[i+2])]=a;
  }
  // Search each corner within 65 mm, the span of a typical distant face.
  const cell=.065,key=(x,y,z)=>(x*1024+y)*1024+z;
  const cells=new Map(),lookup=new Map();
  // Meshopt only collapses edges onto existing vertices. Distinguish
  // duplicated positions at the seams by their original UV coordinates.
  const tag=({uv,pos},i)=>[uv[2*i],uv[2*i+1],pos[3*i],pos[3*i+1],pos[3*i+2]].join(',');
  for(let i=0;i<n;i++){
    charts[i]=root(i);
    lookup.set(tag(source,i),i);
    const a=key(Math.floor(pos[3*i]/cell),Math.floor(pos[3*i+1]/cell),Math.floor(pos[3*i+2]/cell));
    if(!cells.has(a))cells.set(a,[]);
    cells.get(a).push(i);
  }
  // Test signed area after the same 16-bit quantization as pack.mjs.
  const texel=Uint16Array.from(uv,(value,i)=>Math.round((i%2?1-value:value)*65535));
  function area(a,b,c){
    const u=texel[2*a],v=texel[2*a+1];
    return (texel[2*b]-u)*(texel[2*c+1]-v)-(texel[2*b+1]-v)*(texel[2*c]-u);
  }

  // Verify interpolation on concave islands, where even corners from
  // the same connected component may enclose unrelated atlas texels.
  const side=2048,field=new Int32Array(side*side).fill(-1);
  const around=new Int32Array(n).fill(-1),sizeByVertex=new Float32Array(n);
  for(let i=0;i<idx.length;i+=3){
    const a=idx[i],b=idx[i+1],c=idx[i+2];
    const u=uv[a*2]*side,v=uv[a*2+1]*side;
    const X=uv[b*2]*side-u,Y=uv[b*2+1]*side-v,U=uv[c*2]*side-u,V=uv[c*2+1]*side-v;
    const det=X*V-Y*U;
    if(!area(a,b,c))continue;
    for(const j of [a,b,c])if(Math.abs(det)>sizeByVertex[j]){
      sizeByVertex[j]=Math.abs(det);around[j]=i;
    }
    if(Math.abs(det)<1e-9)continue;
    const left=Math.floor(u+Math.min(0,X,U)),right=Math.ceil(u+Math.max(0,X,U));
    const top=Math.floor(v+Math.min(0,Y,V)),bottom=Math.ceil(v+Math.max(0,Y,V));
    for(let y=Math.max(0,top);y<Math.min(side,bottom);y++)for(let x=Math.max(0,left);x<Math.min(side,right);x++){
      const dx=x+.5-u,dy=y+.5-v;
      const q=(dx*V-dy*U)/det,r=(X*dy-Y*dx)/det;
      if(q>=0&&r>=0&&q+r<=1)field[x+y*side]=a;
    }
  }
  const grid=[[1/3,1/3],[.45,.45],[.45,.1],[.1,.45],[.17,.17],[.66,.17],[.17,.66]];
  function valid([a,b,c],original){
    // A collapsed UV triangle would also lose its normal-map tangents.
    if(!area(a,b,c))return false;
    for(const [u,v] of grid){
      const w=1-u-v;
      const x=Math.floor(side*(u*uv[2*a]+v*uv[2*b]+w*uv[2*c]));
      const y=Math.floor(side*(u*uv[2*a+1]+v*uv[2*b+1]+w*uv[2*c+1]));
      if(x<0||x>=side||y<0||y>=side)return false;
      let p=field[x+y*side];
      if(p===-1){
        for(const offset of [-1,1,-side,side]){
          const q=field[x+y*side+offset];
          if(q>=0&&charts[q]===charts[a]){p=q;break;}
        }
        if(p===-1)return false;
      }
      if(charts[p]!==charts[a])return false;
      let d=0;
      for(let k=0;k<3;k++)d+=(u*pos[3*original[0]+k]+v*pos[3*original[1]+k]+w*pos[3*original[2]+k]-pos[3*p+k])**2;
      // Reject islands sampling fabric or skin over 32 mm away.
      if(d>.032**2)return false;
    }
    return true;
  }
  // A low-poly triangle can span many tiny islands. Use a nearby
  // source triangle with ample texel coverage instead of crossing seams.
  function fallback(refs){
    const centroid=k=>(pos[3*refs[0]+k]+pos[3*refs[1]+k]+pos[3*refs[2]+k])/3;
    const x=centroid(0),y=centroid(1),z=centroid(2);
    let min=Infinity,hit=refs[0];
    for(let i=-1;i<=1;i++)for(let j=-1;j<=1;j++)for(let k=-1;k<=1;k++){
      const bin=cells.get(key(Math.floor(x/cell)+i,Math.floor(y/cell)+j,Math.floor(z/cell)+k));
      if(!bin)continue;
      for(const p of bin){
        const d=(x-pos[p*3])**2+(y-pos[p*3+1])**2+(z-pos[p*3+2])**2;
        if(d<min&&around[p]>=0){min=d;hit=p;}
      }
    }
    const h=around[hit];
    if(h<0)throw Error('Missing source chart');
    // Keep the fabric orientation by rotating the source corners in
    // winding order to match the simplified face as closely as possible.
    let best=Infinity,offset=0;
    for(let r=0;r<3;r++){
      let error=0;
      for(let j=0;j<3;j++)for(let k=0;k<3;k++){
        error+=(pos[3*refs[j]+k]-pos[3*idx[h+(r+j)%3]+k])**2;
      }
      if(error<best){best=error;offset=r;}
    }
    return [idx[h+offset],idx[h+(offset+1)%3],idx[h+(offset+2)%3]];
  }

  const cache=new Map();
  function local(id){
    if(cache.has(id))return cache.get(id);
    const x=pos[3*id],y=pos[3*id+1],z=pos[3*id+2];
    const options=new Map();
    options.set(charts[id],{id,d:0});
    for(let i=-1;i<=1;i++)for(let j=-1;j<=1;j++)for(let k=-1;k<=1;k++){
      const bin=cells.get(key(Math.floor(x/cell)+i,Math.floor(y/cell)+j,Math.floor(z/cell)+k));
      if(!bin)continue;
      for(const b of bin){
        const d=(x-pos[b*3])**2+(y-pos[b*3+1])**2+(z-pos[b*3+2])**2;
        if(d<(options.get(charts[b])?.d??cell*cell))options.set(charts[b],{id:b,d});
      }
    }
    cache.set(id,options);return options;
  }
  function restore(level){
    const refs=Array.from({length:level.pos.length/3},(_,i)=>lookup.get(tag(level,i)));
    if(refs.some(id=>id===undefined))throw Error('Simplified vertex has no source');
    const index=[],vertices=[],coord=[],seen=new Map();
    const add=(i,j)=>{
      const mark=i*n+j;
      let k=seen.get(mark);
      if(k===undefined){k=vertices.length;seen.set(mark,k);vertices.push(i);coord.push(uv[j*2],uv[j*2+1]);}
      index.push(k);
    };
    const l=level.idx;
    for(let i=0;i<l.length;i+=3){
      const a=refs[l[i]],b=refs[l[i+1]],c=refs[l[i+2]];
      if(charts[a]===charts[b]&&charts[b]===charts[c]&&valid([a,b,c],[a,b,c])){
        add(l[i],a);add(l[i+1],b);add(l[i+2],c);continue;
      }
      const A=local(a),B=local(b),C=local(c);
      let best=Infinity,copy;
      for(const [tag,x] of A){
        const y=B.get(tag),z=C.get(tag);
        if(!y||!z)continue;
        const cost=x.d+y.d+z.d;
        if(cost<best){best=cost;copy=[x.id,y.id,z.id];}
      }
      if(!copy||!valid(copy,[a,b,c])){
        copy=fallback([a,b,c]);
      }
      for(let j=0;j<3;j++)add(l[i+j],copy[j]);
    }
    const Index=vertices.length>=65535?Uint32Array:Uint16Array;
    const out={idx:Index.from(index),uv:Float32Array.from(coord)};
    for(const k of ['pos','normal','weights','joints']){
      const v=level[k],s=k==='pos'||k==='normal'?3:4;
      const dst=out[k]=new v.constructor(vertices.length*s);
      vertices.forEach((id,i)=>dst.set(v.subarray(id*s,id*s+s),i*s));
    }
    return out;
  }
  return restore;
}
