export type LocalFrame={width:number;height:number;endpoint:string};
// A fragment on the public site cannot activate either private renderer.
export function parseDesktopFrame(host:string,hash:string,inApp=false,resolution:unknown='1080'):LocalFrame|null{
  if(inApp&&host==='cafarnaum.example'&&(hash==='#nr=auto.shared'||hash==='#view=auto.native')){
    const height=resolution==='1440'?1440:resolution==='720'?720:1080;
    return {width:height*16/9,height,endpoint:hash==='#view=auto.native'?'native':'shared'};
  }
  if(inApp&&host==='cafarnaum.example'&&hash==='#nr=1080.shared')return {width:1920,height:1080,endpoint:'shared'};
  if(host!=='127.0.0.1')return null;
  const m=/^#nr=(720|1080|1440)\.([0-9a-f]{48})$/.exec(hash);
  return m?{width:Number(m[1])*16/9,height:Number(m[1]),endpoint:'/__local/frame/'+m[2]}:null;
}

/** r186 gives current - previous in NDC, +Y up. The receiver wants previous
 * minus current in top-down image pixels. The lookup is built once per size,
 * sanitises NaN/Inf and avoids a float conversion per component per frame. */
export function velocityEncoder(width:number,height:number,half:{fromHalfFloat(n:number):number;toHalfFloat(n:number):number}){
  const lut=(scale:number)=>{
    const a=new Uint16Array(65536);
    for(let i=0;i<65536;i++){
      const v=half.fromHalfFloat(i);
      const x=Number.isFinite(v)?Math.min(2,Math.max(-2,v))*scale:0;
      a[i]=x===0?0:half.toHalfFloat(x);
    }
    return a;
  };
  const x=lut(-.5*width),y=lut(.5*height);
  const out=new Uint16Array(width*height*2);
  return (rgba:Uint16Array)=>{
    if(rgba.length!==4*width*height)throw Error('Resolução do movimento incompatível.');
    for(let i=0,j=0;i<rgba.length;i+=4){
      out[j++]=x[rgba[i]];out[j++]=y[rgba[i+1]];
    }
    return out;
  };
}
